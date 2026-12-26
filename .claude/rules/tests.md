---
paths:
  - "test/**"
  - ".github/workflows/**"
---

# Tests

Tests (run in CI on every PR and every push to main — see `.github/workflows/test.yml`. CI starts `smoke-test.sh` and `integration-test.sh`; smoke-test runs the other bash, node and python suites, but not `mutation-test.sh`, which CI runs in its own job):

```bash
./test/smoke-test.sh              # Install, SKILL.md freshness, frontmatter, version agreement,
                                  # canonical section names, /idstack: namespacing, resolve-snippet single source, bash -n,
                                  # Claude-Code-only invariant (no dist/, no AGENTS.md, no retired-CLI references)
./test/integration-test.sh        # Behavioral tests across the scripts/ scripts; also proves the suite
                                  # leaves the working tree untouched
./test/test-setup.sh              # Behavioral tests for ./setup (flags, scope, failure handling, regeneration)
./test/test-doctor.sh             # Behavioral tests for scripts/idstack-doctor's PROBLEM/WARNING branches, --quick and --help
./test/test-status.sh             # Tests for scripts/idstack-status, incl. the --readiness export gate and the arguments
./test/test-manifest-merge.sh     # scripts/idstack-manifest-merge unit tests
./test/test-plugin-status.sh      # scripts/lib/plugin-status.sh unit tests
./test/test-preamble-python.sh    # Runs the preamble's Context Recovery (idstack-status --context) on the local python3; CI covers 3.9 and 3.12
./test/test-skill-shell-zsh.sh    # Runs real skill bash blocks in bash AND zsh (the Bash tool runs the
                                  # user's shell, zsh on macOS; a new shell per call). smoke-test runs it
./test/test-extension.sh          # Chrome extension unit tests; import the shipped extension/ modules directly
                                  # (test/extension-harness.mjs stubs browser globals for the ones that need them)
                                  # (Node >= 20.19 or 22.7; never add .cjs twins)
./test/test-responsive-landing.js # Responsive/mobile invariants for docs/index.html, as CSS text (node; via smoke-test)
./test/test-rendered-landing.js   # Renders docs/index.html in headless Chrome and asserts the outcome:
                                  # no sideways scroll, 44px touch targets, column counts (node + Chrome)
python3 test/test-ste-check.py          # scripts/idstack-ste-check unit tests (smoke-test also runs them)
python3 test/test-canvas-api.py         # Tests for scripts/idstack-canvas-api with a fake curl: setup, validate, get, push-*, shell-metacharacter rejection (smoke-test also runs them)
python3 test/test-canvas-diff.py        # Tests for scripts/idstack-canvas-diff on the fixtures in test/fixtures/canvas/ with a fake curl: each state,
                                        # every request a GET, the token only on stdin (smoke-test also runs them)
python3 test/test-report-section.py     # Tests for scripts/idstack-report-section: init, check, append, approve, finish (smoke-test also runs them)
python3 test/test-moodle-import.py      # Tests for scripts/idstack-moodle-import against a fake Moodle that sends the responses
                                        # recorded from Moodle 4.5 in test/fixtures/moodle/ (see its README). smoke-test also runs them
python3 test/check-evidence-cards.py . # Verifies landing page evidence cards match evidence/references.md: titles, data-tiers,
                                       # the aria-label shares and tier ranges. Fails on a card that shows a number of studies
python3 test/check-citation-tiers.py . # Verifies each [Code-N] [Tn] in skills, templates, README, landing page and docs/*.md has its references.md tier
python3 test/test-citation-tiers.py   # check-citation-tiers.py unit tests: comma lists, line-split citations (smoke-test also runs them)
python3 test/check-references.py .    # Verifies each references.md entry has the full form and an identifier (doi:, isbn:, or url: on an
                                      # allowed host), unique codes, and one tier for a paper listed in two domains (smoke-test runs it)
python3 test/test-verify-references.py # verify-references.py unit tests on recorded Crossref responses in test/fixtures/crossref/ (smoke-test runs them)
python3 test/verify-references.py .   # NETWORK: checks each doi: against Crossref (OpenAlex when Crossref has none): first author,
                                      # year, title, retraction. Exit 1 = a wrong entry, 3 = a lookup failed. Not a PR check:
                                      # .github/workflows/verify-references.yml runs it weekly and on demand
python3 test/check-doc-accuracy.py .   # Verifies version strings, the schema version, that each scripts/ path in README exists and,
                                       # outside scripts/lib/, is executable, and that each test/*.sh, *.py and *.js file named in CLAUDE.md, .claude/rules/ and CONTRIBUTING.md exists
                                       # Also checks the landing page: one h1, title and description length, equal titles, no keywords tag,
                                       # no number of studies in the visible text or meta tags, no font below 12px, Install before Skills,
                                       # 404.html and llms.txt
./test/mutation-test.sh           # Reintroduces each fixed defect and asserts its guarding test fails.
                                  # The full run takes ~2.5 h: run it in the background.
                                  # Run a frozen copy (cp test/mutation-test.sh "$S/m.sh"; bash "$S/m.sh" "$(pwd -P)"):
                                  # bash reads the script as it runs, so editing it mid-run breaks the run
                                  # A case whose anchor text no longer matches prints ERROR, and no result counts until
                                  # it is fixed (--anchors-only prints STALE for each one and goes on).
                                  # When you rename or move text, grep this file for it and update the anchor
                                  # A smoke grep -qF that guards a case must match text found only at the mutated site,
                                  # or the case reports NOT-GUARDED. Before you number a new case, grep '^# <id>\.': IDs are unique
                                  # To run only cases from <id> on (the header, both baselines and the no-op control
                                  # still run): test/mutation-test.sh --from 61a. <id> is the id that starts one case
                                  # comment, as in "# 61a. "; a range comment such as "# 63a-63f." has no id of its own
                                  # To check only that every anchor still matches: test/mutation-test.sh --anchors-only
                                  # (runs no suite and no baseline; each case prints ANCHOR-OK or STALE; a few minutes).
                                  # The two options combine: --from 76a --anchors-only
```

The python `test-*.py` suites take no argument; only the `check-*.py` scripts take the repo path (`.`).

`test/test-helper.sh` is not a suite — it is sourced by every **bash** suite that runs assertions itself and owns the shared `PASS`/`FAIL`/`TOTAL` counters and the `check()` assertion. There are two exceptions: `test-extension.sh` delegates to node, and `mutation-test.sh` keeps its own `pass`/`fail`/`skip` tally of GUARDED, NOT-GUARDED and SKIPPED cases. Do not add a local counter block to a bash suite. smoke-test fails on one in `smoke-test.sh`, `integration-test.sh` and every `test/test-*.sh` except `test-helper.sh` and `test-extension.sh` (the `test-helper.sh` loop in `test/smoke-test.sh`), and a mutation proves that guard works. A new bash suite needs no list edit if it sources `test-helper.sh` and keeps no counters of its own. A wrapper that cannot source the helper, as `test-extension.sh` cannot, needs an entry in the exclusion in that loop. The node suites (`test-extension.sh`'s unit tests, `test/test-responsive-landing.js`, and `test/test-rendered-landing.js`) cannot source it. The two landing-page suites collect their problems and report a count, which is the same contract in another language. The extension unit tests use `node:assert` and stop at the first failure. Three of them (`test-disclosures.mjs`, `test-evidence-labels.mjs`, `test-ste-rules.mjs`) collect their problems first and list them all in one failed assertion.

CI matrix: ubuntu (Python 3.9 + 3.12) and macOS (3.12). 3.9 is the leg that catches modern-only Python syntax reaching the preamble's embedded scripts — it is what macOS ships. `mutation-test.sh` runs once, pinned to 3.9. The test, mutation and release jobs pin Node 22 for the extension and rendered-landing tests. A `windows` job (Git Bash, Python 3.12) prints `uname -s` and where `python3` points, checks `idstack-doctor --quick` for `OK` and `PYTHON_WINSTUB`, and runs the unit suites that need no POSIX harness. The comment above its suite step names the suites it does not run and why. In a suite that it runs, a check that needs POSIX file modes, symlinks or read-only folders is skipped on Windows (`posix_check` in `test-manifest-merge.sh`, `ON_WINDOWS` in `test-skill-shell-zsh.sh`, which runs only its bash leg there).
