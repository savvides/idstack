#!/usr/bin/env python3
"""Check each doi: in evidence/references.md against Crossref (network).

For each entry with a doi:, GET https://api.crossref.org/works/<doi>. On a
Crossref 404, try https://api.openalex.org/works/doi:<doi>. The entry fails when:
  - the first author's surname is not the record's first author
  - the year is not one of the record's issued, online or print years
  - the title is not the start of the record's title and subtitle
  - the record is retracted or has an expression of concern
A correction (corrigendum, erratum) does not fail the entry. isbn: and url:
entries are printed as not checked.

This is not a PR check: it needs the network. CI runs it weekly
(.github/workflows/test.yml), and you run it before you merge a change to
references.md. test/test-verify-references.py tests it with recorded responses.

Usage: verify-references.py <repo-root>
Exit: 0 clean, 1 an entry does not match its record, 3 a lookup failed (no problem found).
Runs on Python 3.9. No email or other personal detail goes in a request.
"""

import concurrent.futures
import datetime
import difflib
import email.utils
import http.client
import json
import os
import re
import sys
import threading
import time
import unicodedata
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "lib"))
from citations import parse_entries  # noqa: E402

USER_AGENT = "idstack-verify-references"
BAD_UPDATES = {"retraction", "expression_of_concern", "removal", "withdrawal"}
HTTP_TIMEOUT = 30
MAX_REDIRECTS = 5
REDIRECT_STATUSES = frozenset((301, 302, 303, 307, 308))
RETRY_STATUSES = frozenset((429, 500, 502, 503, 504))

_thread_local = threading.local()


def _get_thread_conns():
    conns = getattr(_thread_local, "conns", None)
    if conns is None:
        conns = {}
        _thread_local.conns = conns
    return conns


def _drop_conn(conns, key):
    conn = conns.pop(key, None)
    if conn is not None:
        try:
            conn.close()
        except OSError:
            pass


def _close_conns(conns):
    for key in list(conns):
        _drop_conn(conns, key)


def close_http_connections():
    """Close and clear all pooled HTTP/HTTPS connections for the current thread."""
    conns = getattr(_thread_local, "conns", None)
    if conns:
        _close_conns(conns)


def _parse_retry_after(header_value, default=5.0):
    if not header_value:
        return default
    value = header_value.strip()
    try:
        return max(0.0, float(value))
    except ValueError:
        pass
    try:
        dt = email.utils.parsedate_to_datetime(value)
        if dt is not None:
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=datetime.timezone.utc)
            return max(0.0, dt.timestamp() - time.time())
    except (TypeError, ValueError, OverflowError):
        pass
    return default


def _send_once(url):
    """Send one HTTP/1.1 GET (following up to MAX_REDIRECTS hops) with thread-local keep-alive."""
    current_url = url
    status = 0
    for hop in range(MAX_REDIRECTS + 1):
        parsed = urllib.parse.urlsplit(current_url)
        scheme = parsed.scheme.lower()
        host = parsed.hostname
        if scheme not in ("http", "https") or not host:
            return 0, None, None
        port = parsed.port or (443 if scheme == "https" else 80)
        target = parsed.path or "/"
        if parsed.query:
            target = target + "?" + parsed.query
        key = (scheme, host, port)
        conns = _get_thread_conns()

        resp = None
        raw = None
        for reconnect in (False, True):
            conn = conns.get(key)
            reused = conn is not None
            if conn is None:
                cls = http.client.HTTPSConnection if scheme == "https" else http.client.HTTPConnection
                conn = cls(host, port, timeout=HTTP_TIMEOUT)
                conns[key] = conn
            try:
                conn.request("GET", target, headers={
                    "User-Agent": USER_AGENT,
                    "Accept": "application/json",
                    "Connection": "keep-alive",
                })
                resp = conn.getresponse()
                raw = resp.read()
                break
            except (http.client.RemoteDisconnected, http.client.HTTPException, OSError):
                _drop_conn(conns, key)
                if reused and not reconnect:
                    continue
                raise

        status = resp.status
        retry_after = resp.getheader("Retry-After")
        conn_header = (resp.getheader("Connection") or "").lower()
        if resp.will_close or "close" in conn_header:
            _drop_conn(conns, key)

        if status in REDIRECT_STATUSES:
            location = resp.getheader("Location")
            if hop == MAX_REDIRECTS or not location:
                return status, None, retry_after
            current_url = urllib.parse.urljoin(current_url, location)
            continue

        return status, raw, retry_after
    return status, None, None


class _HostRateLimiter:
    """Thread-safe per-host spacing limiter."""

    def __init__(self, interval):
        self._interval = interval
        self._lock = threading.Lock()
        self._next_allowed = {}

    def wait(self, host):
        if self._interval <= 0:
            return
        with self._lock:
            now = time.monotonic()
            scheduled = self._next_allowed.get(host, now)
            if scheduled < now:
                scheduled = now
            self._next_allowed[host] = scheduled + self._interval
        delay = scheduled - now
        if delay > 0:
            time.sleep(delay)


def fold(text):
    """Lowercase ASCII words: NFKD, accents and punctuation removed, tags removed."""
    text = re.sub(r"<[^>]+>", " ", text)
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode("ascii")
    return " ".join(re.sub(r"[^a-z0-9]+", " ", text.lower()).split())


def http_fetch(url):
    """Return (status, parsed JSON or None). status 0 means the request did not complete."""
    for attempt in (1, 2):
        try:
            status, raw, retry_after = _send_once(url)
        except (http.client.HTTPException, OSError):
            if attempt == 1:
                time.sleep(5)
                continue
            return 0, None
        if status in RETRY_STATUSES:
            if attempt == 1:
                time.sleep(_parse_retry_after(retry_after, default=5.0))
                continue
            return status, None
        if 200 <= status < 300 and raw is not None:
            try:
                return status, json.loads(raw.decode("utf-8"))
            except (ValueError, UnicodeDecodeError):
                if attempt == 1:
                    time.sleep(5)
                    continue
                return 0, None
        return status, None
    return 0, None


def from_crossref(msg):
    years = set()
    for key in ("issued", "published-online", "published-print", "published"):
        parts = (msg.get(key) or {}).get("date-parts") or [[]]
        if parts[0] and parts[0][0]:
            years.add(int(parts[0][0]))
    title = " ".join((msg.get("title") or [""])[:1] + (msg.get("subtitle") or [])[:1])
    authors = msg.get("author") or []
    first = ""
    if authors:
        first = authors[0].get("family") or authors[0].get("name") or ""
    updates = {u.get("type", "").lower().replace("-", "_") for u in msg.get("updated-by") or []}
    return {"years": years, "title": title, "first": first, "bad": sorted(updates & BAD_UPDATES)}


def from_openalex(work):
    authors = work.get("authorships") or []
    first = authors[0].get("author", {}).get("display_name", "") if authors else ""
    year = work.get("publication_year")
    return {"years": {int(year)} if year else set(), "title": work.get("display_name") or "",
            "first": first, "bad": ["retraction"] if work.get("is_retracted") else []}


def lookup(doi, fetch):
    """Return (record or None, error or None)."""
    status, body = fetch("https://api.crossref.org/works/" + urllib.parse.quote(doi, safe="/"))
    if status == 200 and body and "message" in body:
        return from_crossref(body["message"]), None
    if status == 404:
        status, body = fetch("https://api.openalex.org/works/doi:" + urllib.parse.quote(doi, safe="/"))
        if status == 200 and body:
            return from_openalex(body), None
        if status == 404:
            return None, "not found in Crossref or OpenAlex"
    return None, "lookup failed (HTTP %s)" % status


def compare(m, rec):
    """Return a list of problems for one parsed entry against its record."""
    problems = []
    surname = fold(m.group("authors").split(",")[0])
    first = fold(rec["first"])
    if not first or (surname not in first and first not in surname):
        problems.append("first author is %r in the record, not %r" % (rec["first"], m.group("authors").split(",")[0]))
    if int(m.group("year")) not in rec["years"]:
        problems.append("year %s is not a record year %s" % (m.group("year"), sorted(rec["years"])))
    ours, theirs = fold(m.group("title")), fold(rec["title"])
    head = theirs[:len(ours)]
    if not theirs.startswith(ours) and difflib.SequenceMatcher(None, ours, head).ratio() < 0.9:
        problems.append("title does not match the record title %r" % rec["title"])
    for kind in rec["bad"]:
        problems.append("the record has a %s notice" % kind.replace("_", " "))
    return problems


def verify(root, fetch=http_fetch, pause=1.0, max_workers=6):
    """Return (problems, lookup_errors, skipped) as lists of strings."""
    problems, errors, skipped = [], [], []
    entries = parse_entries(os.path.join(root, "evidence", "references.md"))
    unique_dois = []
    seen_dois = set()
    for _, _, m in entries:
        if not m:
            continue
        ident = m.group("id")
        if ident.startswith("doi:"):
            doi = ident[4:]
            if doi not in seen_dois:
                seen_dois.add(doi)
                unique_dois.append(doi)

    results = {}
    if unique_dois:
        workers = max(1, int(max_workers))
        if pause and pause > 0:
            limiter = _HostRateLimiter(pause / workers)

            def call_fetch(url):
                limiter.wait(urllib.parse.urlsplit(url).netloc)
                return fetch(url)
        else:
            call_fetch = fetch

        pool_lock = threading.Lock()
        worker_pools = {}

        def run_lookup(doi):
            try:
                return doi, lookup(doi, call_fetch)
            finally:
                conns = getattr(_thread_local, "conns", None)
                if conns:
                    with pool_lock:
                        worker_pools[id(conns)] = conns

        try:
            with concurrent.futures.ThreadPoolExecutor(max_workers=min(workers, len(unique_dois))) as executor:
                for doi, outcome in executor.map(run_lookup, unique_dois):
                    results[doi] = outcome
        finally:
            for conns in worker_pools.values():
                _close_conns(conns)

    for n, line, m in entries:
        if not m:
            problems.append("references.md:%d: entry is not in the full form (run check-references.py)" % n)
            continue
        ident = m.group("id")
        where = "references.md:%d [%s]" % (n, m.group("code"))
        if not ident.startswith("doi:"):
            skipped.append("%s %s" % (where, ident))
            continue
        rec, err = results[ident[4:]]
        if err:
            (problems if err.startswith("not found") else errors).append("%s: %s %s" % (where, ident, err))
            continue
        for p in compare(m, rec):
            problems.append("%s: %s" % (where, p))
    if not entries:
        problems.append("no '- [Code-N]' entries found in evidence/references.md")
    return problems, errors, skipped


def main():
    if len(sys.argv) != 2:
        print("usage: verify-references.py <repo-root>")
        return 2
    problems, errors, skipped = verify(sys.argv[1])
    for s in skipped:
        print("not checked (no DOI): %s" % s)
    for line in errors + problems:
        print(line)
    if problems:
        return 1
    return 3 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
