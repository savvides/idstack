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

import difflib
import json
import os
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "lib"))
from citations import parse_entries  # noqa: E402

USER_AGENT = "idstack-verify-references"
BAD_UPDATES = {"retraction", "expression_of_concern", "removal", "withdrawal"}


def fold(text):
    """Lowercase ASCII words: NFKD, accents and punctuation removed, tags removed."""
    text = re.sub(r"<[^>]+>", " ", text)
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode("ascii")
    return " ".join(re.sub(r"[^a-z0-9]+", " ", text.lower()).split())


def http_fetch(url):
    """Return (status, parsed JSON or None). status 0 means the request did not complete."""
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "application/json"})
    for attempt in (1, 2):
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504) and attempt == 1:
                time.sleep(5)
                continue
            return e.code, None
        except (urllib.error.URLError, OSError, ValueError):
            if attempt == 1:
                time.sleep(5)
                continue
            return 0, None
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


def verify(root, fetch=http_fetch, pause=1.0):
    """Return (problems, lookup_errors, skipped) as lists of strings."""
    problems, errors, skipped = [], [], []
    entries = parse_entries(os.path.join(root, "evidence", "references.md"))
    for n, line, m in entries:
        if not m:
            problems.append("references.md:%d: entry is not in the full form (run check-references.py)" % n)
            continue
        ident = m.group("id")
        where = "references.md:%d [%s]" % (n, m.group("code"))
        if not ident.startswith("doi:"):
            skipped.append("%s %s" % (where, ident))
            continue
        rec, err = lookup(ident[4:], fetch)
        if pause:
            time.sleep(pause)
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
