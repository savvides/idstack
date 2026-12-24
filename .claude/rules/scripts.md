---
paths:
  - "scripts/**"
  - "setup"
  - "templates/**"
  - "docs/cli-reference.md"
---

# Scripts

## Commands

```bash
./setup              # Install idstack — registers the plugin with Claude Code
./setup --local      # Install at project scope (./.claude/) instead of user scope
scripts/idstack-gen-skills                     # Regenerate skills/<name>/SKILL.md from the .tmpl sources, and the extension's
                                           # ste-rules.js (from the preamble)
scripts/idstack-gen-skills --dry-run           # Check if generated files are up to date
scripts/idstack-doctor                         # Diagnose plugin install (python3, presence, manifest version)
scripts/idstack-doctor --quick                 # One python3 code for /idstack:start: OK, PYTHON_MISSING, PYTHON_OLD, PYTHON_STUB or PYTHON_WINSTUB
scripts/idstack-status                         # Course health dashboard (run in a project dir)
scripts/idstack-status --readiness             # Pre-export readiness check only
scripts/idstack-status --context               # Context-recovery lines the preamble reads
scripts/idstack-migrate                        # Migrate an existing .idstack/project.json to the latest schema
scripts/idstack-migrate --init                 # Also create a canonical manifest when none exists (standalone skill runs)
scripts/idstack-manifest-merge --create --section <s> --payload <f>   # Canonical manifest write path (atomic, section-scoped; repeat the pair for several sections)
scripts/idstack-slugify "<project name>"       # Derive the <course-slug> used for .idstack/exports/
scripts/idstack-slugify --from-manifest        # Same, from the manifest's project_name (what skills call)
scripts/idstack-ste-check <file|dir|->          # Find some ASD-STE100 writing-rule problems in idstack output
scripts/idstack-ste-check --format markdown <f> # Use for .tmpl/.md: skips frontmatter and code fences. Reports a paragraph's problems on its first line
scripts/idstack-report-section init <report> --skill <s> --title <t>   # Start a report: header, status line, placeholders (--reserve, --mode); keeps a finished earlier report in .idstack/prev-reports/
scripts/idstack-report-section check <draft>   # Check a draft section: table shape, citation tiers, ASD-STE100
scripts/idstack-report-section append <report> <draft>   # Check, then add the section to the report as a draft (atomic)
scripts/idstack-report-section approve <report> [--draft <f>]  # Remove each draft mark; print SECTION_APPROVED: <heading>; delete the draft
scripts/idstack-report-section finish <report> # Fail on a placeholder or a draft that remains; remove the status line.
                                           # --stopped (skill stopped early) leaves a stopped status line and fills each empty reserved section
scripts/idstack-canvas-api setup|validate|check-course|get|push-*  # Canvas LMS API helper for course-import (Path C) and course-export (Path B); parses .idstack/canvas.env without shell execution
scripts/idstack-canvas-diff snapshot           # Canvas sync dry run (#132), GET only: record a hash baseline of pages, assignments, outcomes
scripts/idstack-canvas-diff diff <proposal>    # Write .idstack/exports/<course-slug>/canvas-sync-dry-run.md: what a push changes, conflicts marked. Design: docs/lms-sync.md
scripts/package-extension.sh                   # Package Chrome extension into build/ for Web Store distribution
scripts/idstack-moodle-import [--env <f>]      # Read a Moodle course through the web services (read only); token from .idstack/moodle.env, sent only in the POST body
scripts/idstack-timeline-log '<json>'          # Append one event to .idstack/timeline.jsonl (adds "ts"; never fails the skill)
scripts/idstack-learnings log|search|delete|promote   # Project learnings in .idstack/learnings.jsonl; promote copies to ~/.idstack/global/
```

## Python and Windows

Python that the preamble runs must parse on Python 3.9 — the version macOS ships. Context Recovery calls `scripts/idstack-status --context`, which reads the timeline with the same code as the dashboard; `test/test-preamble-python.sh` runs the preamble block against it on the local python3, and the CI matrix runs it on 3.9 and 3.12. A syntax error there dies silently at runtime, which is how context recovery stayed broken for several releases. On Windows the Bash tool runs Git Bash with the native Windows python3: it has no `fcntl`, cannot run a script by its shebang (start a bash script with an absolute `bash.exe`), writes a pipe in the ANSI code page (bash wrappers export `PYTHONUTF8=1`, Python entry points call `sys.stdout.reconfigure(encoding="utf-8")`), ends each printed line with `\r\n` (Git Bash's `$( )` drops only the last `\r`, so a one-line value is safe and a multi-line one keeps `\r` on its inner lines), and gets a `/c/...` path unconverted when the path has a quote. Git Bash has no `zip`, and some runner images have no `unzip`: skills make, list and extract packages with `python3 -m zipfile`. Skills get the course slug from `scripts/idstack-slugify`, never from inline Python. Most call it with `--from-manifest`. needs-analysis and course-import write `project_name` themselves, so they pass the name as an argument.

## Shared libraries

Logic used by more than one script — or that deserves a unit test — lives in `scripts/lib/` and is loaded by its callers rather than inlined:

- `scripts/lib/plugin-status.sh` — parses `claude plugin list` output into idstack's own entry
- `scripts/lib/manifest_lock.py` — the `.manifest.lock` lock. Imported by `scripts/idstack-manifest-merge` and `scripts/idstack-migrate`, so both hold the same lock from read to write
- `scripts/lib/citations.py` — parses `[Code-N] [Tn]` citations, the tiers in `evidence/references.md` and its full entries. Imported by `scripts/idstack-report-section`, `test/check-citation-tiers.py`, `test/check-references.py` and `test/verify-references.py`
- `scripts/lib/ste_check.py` — the ASD-STE100 checker: word list, Markdown/HTML/text parsers, `check_text`. Imported by `scripts/idstack-ste-check` and `scripts/idstack-report-section`
- `scripts/lib/canvas_settings.py` — non-executing parser, validator, and writer for `.idstack/canvas.env`. Imported by `scripts/idstack-canvas-api` and `scripts/idstack-canvas-diff`
- `scripts/lib/slugify.py` — the course-slug rule and the manifest project-name lookup. Imported by `scripts/idstack-slugify`, `scripts/idstack-status` and `scripts/idstack-canvas-diff`
- `scripts/lib/learnings.py` — reads and selects learnings records. Imported by `scripts/idstack-learnings` (`search`) and `scripts/idstack-status`, so `--context` shows what `search` shows

Atomic file writes (manifest, reports, learnings): `mkstemp` in the directory of `os.path.realpath(target)`, then `shutil.copymode`, then `os.replace` onto the real path. Create the tempfile inside the `try`; on failure exit non-zero with the target unchanged.

Test the shipped file, never a copy. The version classifier drifted across three PRs while a mirrored copy in its test passed green.
