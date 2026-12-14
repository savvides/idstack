#!/usr/bin/env python3
"""Assert each evidence/references.md entry has the full form and an identifier.

Form: "- [Code-N] Authors (YYYY). Title. *Venue*. <id>. Tn", where <id> is one of
  doi:10.NNNN/...                      (most entries)
  isbn:<13 digits, with hyphens>       (a book; the check digit must be valid)
  url:https://<host>/...               (only the hosts in URL_HOSTS: standards and ERIC)
The identifier lets test/verify-references.py check the entry against Crossref.

Also fails on a duplicate code, a code whose prefix differs from the other codes
in its "## Domain N:" section, a year outside 1900 to next year, and one
identifier under two codes with different tiers (a paper listed in two domains).

Offline. smoke-test runs it. Usage: check-references.py <repo-root>
Prints one line per problem and exits 1; prints nothing and exits 0 when clean.
Runs on Python 3.9.
"""

import datetime
import io
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "lib"))
from citations import parse_entries  # noqa: E402  (the shared parser)

DOI_RE = re.compile(r"^doi:10\.\d{4,9}/\S+$")
URL_HOSTS = ("www.w3.org", "udlguidelines.cast.org", "eric.ed.gov")


def isbn13_ok(isbn):
    digits = isbn.replace("-", "")
    if not re.match(r"^\d{13}$", digits):
        return False
    total = sum(int(d) * (1 if i % 2 == 0 else 3) for i, d in enumerate(digits[:12]))
    return (10 - total % 10) % 10 == int(digits[12])


def id_problem(ident):
    if ident.startswith("doi:"):
        return None if DOI_RE.match(ident) else "malformed DOI %r" % ident
    if ident.startswith("isbn:"):
        return None if isbn13_ok(ident[5:]) else "invalid ISBN-13 %r" % ident
    m = re.match(r"^url:https://([^/]+)/?", ident)
    if m and m.group(1) in URL_HOSTS:
        return None
    return "a url: identifier must be https on %s, not %r" % (", ".join(URL_HOSTS), ident)


def main():
    if len(sys.argv) != 2:
        print("usage: check-references.py <repo-root>")
        return 2
    path = os.path.join(sys.argv[1], "evidence", "references.md")
    if not os.path.isfile(path):
        print("missing file: %s" % path)
        return 1

    domain_of = {}
    domain = None
    for n, line in enumerate(io.open(path, encoding="utf-8"), 1):
        if line.startswith("## "):
            domain = line.strip() if line.startswith("## Domain ") else None
        domain_of[n] = domain

    problems = []
    entries = parse_entries(path)
    seen, prefixes, by_id = {}, {}, {}
    last_year = datetime.date.today().year + 1
    for n, line, m in entries:
        where = "references.md:%d" % n
        if domain_of.get(n) is None:
            problems.append("%s: entry is outside a '## Domain N:' section" % where)
        if not m:
            problems.append("%s: not in the form '- [Code-N] Authors (YYYY). Title. *Venue*. "
                            "doi:10.x/y. Tn': %s" % (where, line[:80]))
            continue
        code = m.group("code")
        if code in seen:
            problems.append("%s: [%s] is also on line %d" % (where, code, seen[code]))
        seen[code] = n
        prefix = code.split("-")[0]
        first = prefixes.setdefault(domain_of[n], (prefix, code))
        if first[0] != prefix:
            problems.append("%s: [%s] is in the section of [%s]" % (where, code, first[1]))
        if not 1900 <= int(m.group("year")) <= last_year:
            problems.append("%s: [%s] year %s is out of range" % (where, code, m.group("year")))
        bad = id_problem(m.group("id"))
        if bad:
            problems.append("%s: [%s] %s" % (where, code, bad))
        other = by_id.setdefault(m.group("id").lower(), (code, m.group("tier")))
        if other[0] != code and other[1] != m.group("tier"):
            problems.append("%s: [%s] is %s, but [%s] is the same paper at %s"
                            % (where, code, m.group("tier"), other[0], other[1]))

    # A pattern that stops matching would make every check above vacuous.
    if not entries:
        problems.append("no '- [Code-N]' entries found in evidence/references.md")

    for line in problems:
        print(line)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
