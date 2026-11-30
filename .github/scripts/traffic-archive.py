#!/usr/bin/env python3
"""Archive GitHub traffic for savvides/idstack into one JSON file.

GitHub keeps traffic for 14 days only. The traffic-archive workflow runs this
daily and commits the file to the traffic-data branch.

Usage: traffic-archive.py <archive.json>   (token in TRAFFIC_TOKEN)
       traffic-archive.py --self-test
"""
import datetime
import json
import os
import sys
import tempfile
import urllib.request

REPO = "savvides/idstack"


def fetch(path, token):
    req = urllib.request.Request(
        f"https://api.github.com/repos/{REPO}{path}",
        headers={"Authorization": f"Bearer {token}",
                 "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.load(resp)


def merge(archive, views, clones, repo, referrers, paths, today):
    """Fold one API fetch into the archive. The API is the truth for the days it
    returns (the newest day is partial until the next run); older days are kept."""
    daily = archive.setdefault("daily", {})
    for key, rows in (("views", views["views"]), ("clones", clones["clones"])):
        for row in rows:
            day = daily.setdefault(row["timestamp"][:10], {})
            day[key] = row["count"]
            day[key + "_uniques"] = row["uniques"]
    # Unique counts cannot be summed across days, so keep GitHub's own 14-day figures.
    archive.setdefault("snapshots", {})[today] = {
        "stars": repo["stargazers_count"],
        "forks": repo["forks_count"],
        "views_14d": views["count"], "views_14d_uniques": views["uniques"],
        "clones_14d": clones["count"], "clones_14d_uniques": clones["uniques"],
        "referrers": referrers,
        "paths": [{k: p[k] for k in ("path", "count", "uniques")} for p in paths],
    }
    archive["daily"] = dict(sorted(daily.items()))
    return archive


def write_atomic(target, data):
    target = os.path.realpath(target)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(target))
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(data, f, indent=1, sort_keys=False)
            f.write("\n")
        os.replace(tmp, target)
    except BaseException:
        os.unlink(tmp)
        raise


def self_test():
    v = {"count": 3, "uniques": 2, "views": [
        {"timestamp": "2026-11-28T00:00:00Z", "count": 1, "uniques": 1},
        {"timestamp": "2026-11-29T00:00:00Z", "count": 2, "uniques": 1}]}
    c = {"count": 5, "uniques": 4, "clones": [
        {"timestamp": "2026-11-29T00:00:00Z", "count": 5, "uniques": 4}]}
    repo = {"stargazers_count": 29, "forks_count": 10}
    paths = [{"path": "/x", "title": "X", "count": 1, "uniques": 1}]
    old = {"daily": {"2026-11-01": {"views": 9, "views_uniques": 9},
                     "2026-11-29": {"views": 1, "views_uniques": 1}}}
    a = merge(old, v, c, repo, [], paths, "2026-11-30")
    assert list(a["daily"]) == ["2026-11-01", "2026-11-28", "2026-11-29"], a["daily"]
    assert a["daily"]["2026-11-01"]["views"] == 9            # outside the window: kept
    assert a["daily"]["2026-11-29"] == {"views": 2, "views_uniques": 1,
                                        "clones": 5, "clones_uniques": 4}  # partial day updated
    s = a["snapshots"]["2026-11-30"]
    assert s["stars"] == 29 and s["clones_14d_uniques"] == 4
    assert s["paths"] == [{"path": "/x", "count": 1, "uniques": 1}]
    print("traffic-archive self-test: OK")


def main():
    if sys.argv[1:] == ["--self-test"]:
        return self_test()
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    token = os.environ.get("TRAFFIC_TOKEN")
    if not token:
        sys.exit("TRAFFIC_TOKEN is not set. Add a repo secret with a fine-grained token "
                 "that has Administration: read on " + REPO)
    target = sys.argv[1]
    archive = {}
    if os.path.exists(target):
        with open(target) as f:
            archive = json.load(f)  # a malformed archive stops the run; never overwrite it
    today = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
    merge(archive,
          fetch("/traffic/views", token), fetch("/traffic/clones", token),
          fetch("", token), fetch("/traffic/popular/referrers", token),
          fetch("/traffic/popular/paths", token), today)
    write_atomic(target, archive)


if __name__ == "__main__":
    main()
