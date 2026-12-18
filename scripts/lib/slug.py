"""Shared course-slug derivation for idstack scripts.

Rule:
  1. Unicode NFKD-fold; drop combining marks; strip non-ASCII residue.
  2. Lowercase.
  3. Replace runs of anything-but-[a-z0-9] with a single '-'.
  4. Strip leading/trailing '-'.
  5. Empty result -> 'untitled-course'.
"""

import json
import re
import unicodedata

DEFAULT_SLUG = "untitled-course"


def slugify(raw):
    """Derive a filesystem-safe ASCII kebab-case slug from a string."""
    s = unicodedata.normalize("NFKD", raw or "")
    s = "".join(c for c in s if not unicodedata.combining(c))
    s = s.encode("ascii", "ignore").decode("ascii")
    s = s.lower()
    s = re.sub(r"[^a-z0-9]+", "-", s)
    s = s.strip("-")
    return s if s else DEFAULT_SLUG


def project_name_from_manifest(manifest):
    """Return the course name from a parsed manifest dict, or empty string."""
    if not isinstance(manifest, dict):
        return ""
    na = manifest.get("needs_analysis")
    fallback = na.get("project_name") if isinstance(na, dict) else ""
    name = manifest.get("project_name") or fallback or ""
    return name if isinstance(name, str) else str(name)


def slug_from_manifest(path=".idstack/project.json"):
    """Read a manifest JSON file and return its course slug."""
    try:
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
    except Exception:
        return DEFAULT_SLUG
    return slugify(project_name_from_manifest(data))
