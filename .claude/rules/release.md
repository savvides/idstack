---
paths:
  - "VERSION"
  - "CHANGELOG.md"
  - ".claude-plugin/**"
  - "extension/manifest.json"
  - ".github/workflows/release.yml"
---

# Releases

## Releasing

`VERSION` is the source of truth. A bump must also update `.claude-plugin/plugin.json`, a `## vX.Y.Z.W` entry in `CHANGELOG.md`, `README.md`, and `docs/index.html` (`vX.Y.Z.W` plus the same 4-part `softwareVersion`). smoke-test and `check-doc-accuracy.py` fail on any mismatch. Pushing a `v*` tag runs `release.yml`, which checks the tag against these files and then creates the GitHub release.

Changes that are not released yet go under `## Unreleased` at the top of `CHANGELOG.md`; the version checks look only for `## vX.Y.Z.W`. At a bump, move its sections into the new `## vX.Y.Z.W` entry (and its summary). Do not leave both headings.

Two versions move on their own schedule. The Chrome extension has its own version in `extension/manifest.json`, and `scripts/package-extension.sh` names the zip from it. The manifest schema version (`1.4`) is hard-coded in `templates/manifest-schema.md` and in `check-doc-accuracy.py`, so a schema bump also needs a `scripts/idstack-migrate` step.
