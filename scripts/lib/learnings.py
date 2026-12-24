"""Learnings reader shared by scripts/idstack-learnings and scripts/idstack-status.

Runs on Python 3.9 and later.
"""

import json


def read_lines(path):
    """Lines of a learnings file. A byte that is not UTF-8 spoils its own line, not the file."""
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.readlines()


def matching(lines, type_filter="", keyword=""):
    """Records (dicts) that match, in file order. Skips a line that is not a JSON object."""
    keyword = keyword.lower()
    records = []
    for line in lines:
        try:
            record = json.loads(line)
        except ValueError:
            continue
        if not isinstance(record, dict):
            continue
        if type_filter and record.get("type") != type_filter:
            continue
        if keyword and keyword not in "{} {}".format(record.get("insight") or "", record.get("key") or "").lower():
            continue
        records.append(record)
    return records
