"""Course slug derivation shared by scripts/idstack-slugify and scripts/idstack-status.

Rule:
  1. Unicode NFKD-fold; drop combining marks; strip non-ASCII residue.
  2. Lowercase.
  3. Replace runs of anything-but-[a-z0-9] with a single '-'.
  4. Strip leading/trailing '-'.
  5. Empty result -> 'untitled-course'.

Runs on Python 3.9 and later.
"""

import json
import re
import unicodedata


def slugify(raw):
    """Derive a filesystem-safe ASCII kebab-case slug from a string."""
    if not isinstance(raw, str):
        raw = "" if raw is None else str(raw)
    s = unicodedata.normalize("NFKD", raw)
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = s.encode("ascii", "ignore").decode("ascii")
    s = s.lower()
    s = re.sub(r"[^a-z0-9]+", "-", s)
    s = s.strip("-")
    return s if s else "untitled-course"


def manifest_project_name(manifest, default=""):
    """Extract project_name from a parsed manifest dict, with needs_analysis fallback."""
    if not isinstance(manifest, dict):
        return default
    na = manifest.get("needs_analysis")
    name = manifest.get("project_name") or (na.get("project_name") if isinstance(na, dict) else "")
    return name if isinstance(name, str) and name else default


def slug_from_manifest_data(manifest):
    """Derive the course slug from an already-parsed manifest dict."""
    return slugify(manifest_project_name(manifest, ""))


def slug_from_manifest(path=".idstack/project.json"):
    """Read a manifest JSON file and return its course slug."""
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except Exception:
        data = {}
    return slug_from_manifest_data(data)
