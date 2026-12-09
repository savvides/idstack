#!/usr/bin/env bash
# Mutation test: reintroduce each fixed defect into a throwaway copy
# of the repo and confirm the guarding test FAILS. A test that still passes
# with its bug reintroduced is not guarding anything — that is exactly how the
# v3.3.0.0 defects survived (the version-classifier suite tested a local copy
# of the classifier, and gen-skills counted a missing-placeholder template as
# neither generated nor failed).
#
# Slower than the gate suites (it copies the repo for each mutation and runs
# that mutation's guarding suite, often smoke-test), so it is NOT wired into
# smoke-test.sh. Run it after touching a
# test, a guard, or scripts/lib/. CI runs it as a separate job.
#
# Usage: test/mutation-test.sh [--from <id>] [--anchors-only] [path-to-repo]
#   (the repo defaults to this checkout)
#   --from <id>      Run only the cases from the one whose comment starts "# <id>. "
#                    on. The header, both baselines and the no-op control still run.
#   --anchors-only   Run no suite. Each case checks that its mutation changes the
#                    copy and prints STALE when it does not. Takes a few minutes:
#                    each case copies the repo. Use it after you rename text that
#                    a case quotes.
set -u
FROM=""; FROM_SET=0; ANCHORS_ONLY=0; SRC=""
while [ $# -gt 0 ]; do
  case "$1" in
    --from)
      [ $# -ge 2 ] || { echo "mutation-test: give a case id after --from." >&2; exit 2; }
      [ "$FROM_SET" = 0 ] || { echo "mutation-test: give --from one time only." >&2; exit 2; }
      FROM="$2"; FROM_SET=1; shift 2 ;;
    --anchors-only) ANCHORS_ONLY=1; shift ;;
    -*) echo "mutation-test: unknown option: $1" >&2; exit 2 ;;
    *) SRC="$1"; shift ;;
  esac
done
SRC="${SRC:-$(cd "$(dirname "$0")/.." && pwd -P)}"

# --from: run a copy of this file that has the header, then the cases from <id>
# on. The helpers are in the header, so this works for every case. The copy gets
# the repo path, so the default path does not come from the copy's own folder.
if [ "$FROM_SET" = 1 ]; then
  case "$FROM" in
    ''|*[!0-9a-z]*) echo "mutation-test: a case id has digits, then letters, as in 61a." >&2; exit 2 ;;
  esac
  if [ "$(grep -c "^# ${FROM}\. " "$0")" -ne 1 ]; then
    echo "mutation-test: exactly one comment must start with \"# ${FROM}. \"." >&2
    exit 2
  fi
  PART=$(mktemp "${TMPDIR:-/tmp}/idstack-mutation.XXXXXX")
  trap 'rm -f "$PART"' EXIT
  { sed '/^# 1\. /,$d' "$0"; sed -n "/^# ${FROM}\. /,\$p" "$0"; } > "$PART"
  rc=0
  if [ "$ANCHORS_ONLY" = 1 ]; then bash "$PART" --anchors-only "$SRC" || rc=$?
  else bash "$PART" "$SRC" || rc=$?; fi
  exit "$rc"
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

pass=0; fail=0; skip=0; anchored=0; stale=0
expect_fail() { # <name> <cmd...>
  local name="$1"; shift
  # A mutation that edits nothing proves nothing, whatever the suite then does.
  # Cases 16 and 17 went stale twice this way: their anchor stopped matching,
  # python's assert exited nonzero, nothing checked it, and both kept reporting
  # GUARDED. *.bak is excluded because sed -i.bak writes one even on no match.
  local d=0
  diff -rq -x '*.bak' "$WORK/base" "$WORK/r" >/dev/null 2>&1 || d=$?
  if [ "$d" -ne 1 ]; then
    if [ "$ANCHORS_ONLY" = 1 ]; then
      echo "  STALE: $name (the mutation did not change the copy; stale anchor?)"
      stale=$((stale+1))
      return 0
    fi
    echo "  ERROR: $name: the mutation did not change the copy (diff exit $d; stale anchor?) — fix the case; no result is trustworthy until then" >&2
    exit 1
  fi
  if [ "$ANCHORS_ONLY" = 1 ]; then
    echo "  ANCHOR-OK: $name"
    anchored=$((anchored+1))
    return 0
  fi
  if "$@" >/dev/null 2>&1; then
    echo "  NOT-GUARDED: $name (test still passed with the bug reintroduced)"
    fail=$((fail+1))
  else
    echo "  GUARDED: $name (test failed as it should)"
    pass=$((pass+1))
  fi
}

skip_case() { # <name> <why>
  echo "  SKIPPED: $1 ($2)"
  skip=$((skip+1))
}

# Some defects only manifest on specific interpreters. PEP 701 (Python 3.12)
# legalized reusing a quote character inside an f-string replacement field, so
# the preamble f-string bug is a SyntaxError on 3.9-3.11 and valid code on
# 3.12+. Mutating it under 3.12 would report a false NOT-GUARDED.
PY_LT_312=$(python3 -c 'import sys; print(1 if sys.version_info < (3,12) else 0)' 2>/dev/null || echo 0)

# Every case starts from one pristine snapshot, taken once. It is the tree the
# baseline below vouches for and the tree expect_fail diffs each mutation
# against, so all three agree by construction even if $SRC is edited mid-run.
# Copy only what the suites need; skip .git and any nested worktrees.
mkdir -p "$WORK/base"
for item in scripts skills templates test evidence docs extension .claude-plugin \
            VERSION CHANGELOG.md README.md PRIVACY.md CONTRIBUTING.md \
            DESIGN.md ROADMAP.md CLAUDE.md setup; do
  [ -e "$SRC/$item" ] && cp -R "$SRC/$item" "$WORK/base/"
done

fresh() {
  rm -rf "$WORK/r"
  cp -R "$WORK/base" "$WORK/r"
}

# Regenerate after mutating a .tmpl or a spliced template. Without this, the
# generated files go stale and smoke-test's `gen-skills --dry-run` gate fires —
# which means the mutation is caught by the staleness check rather than by the
# assertion it is meant to exercise, and GUARDED proves nothing about that
# assertion. Regenerating makes the specific guard the only thing that can fail.
# Failure is fatal, not swallowed. A `|| true` here is how the --target
# removal could have silently no-opped every regeneration: the mutation then
# trips the staleness gate instead of its own assertion, and GUARDED means
# nothing. No mutation in this file is supposed to break generation.
regen() {
  # --anchors-only runs no suite, so the generated files cannot cause a wrong result.
  [ "$ANCHORS_ONLY" = 1 ] && return 0
  if ! "$WORK/r/scripts/idstack-gen-skills" >/dev/null 2>&1; then
    echo "  ERROR: regen failed — a mutation broke generation; the GUARDED results below are meaningless" >&2
    exit 1
  fi
}

# Two helpers for a case that is one plain text replacement in one file. Each
# replaces <old> with <new> in <file> (a path in the repo), regenerates, and runs
# the suite that must fail. A mutation of a SKILL.md.tmpl or of a spliced template
# needs the regeneration; the other cases need it only to keep the copy current.
# A missing anchor leaves the copy unchanged, and expect_fail then stops the run.
# shell_mutation replaces the first match and runs all of smoke-test.
shell_mutation() { # <name> <file> <old> <new>
  fresh
  python3 - "$WORK/r/$2" "$3" "$4" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding='utf-8').read()
assert s.count(old) >= 1, 'anchor missing: %r' % old
open(p, 'w', encoding='utf-8').write(s.replace(old, new, 1))
PY
  regen
  expect_fail "$1" "$WORK/r/test/smoke-test.sh" "$WORK/r"
}
# suite_mutation replaces every match and runs the named suite (<suite> is a file
# in test/; a .py file runs under python3).
suite_mutation() { # <name> <file> <old> <new> <suite>
  fresh
  python3 - "$WORK/r/$2" "$3" "$4" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding='utf-8').read()
assert s.count(old) >= 1, 'anchor missing: %r' % old
open(p, 'w', encoding='utf-8').write(s.replace(old, new))
PY
  regen
  case "$5" in *.py) expect_fail "$1" python3 "$WORK/r/test/$5" ;; *) expect_fail "$1" "$WORK/r/test/$5" ;; esac
}

# Baseline: the unmutated copy must pass, or every expect_fail below reports
# GUARDED for the wrong reason. fresh() once omitted extension/, so smoke-test
# failed on every copy and each smoke-guarded case "passed" while guarding
# nothing. smoke-test runs every other guarding suite except integration-test.sh,
# so integration-test.sh has its own baseline: the cases that it guards would
# report GUARDED for any failure of the unmutated copy.
# --anchors-only runs no suite, so it has no baseline.
fresh
if [ "$ANCHORS_ONLY" = 0 ]; then
  if ! "$WORK/r/test/smoke-test.sh" "$WORK/r" >"$WORK/baseline.log" 2>&1; then
    echo "  ERROR: the unmutated copy fails smoke-test; every GUARDED result would be meaningless" >&2
    grep -A5 'FAIL:' "$WORK/baseline.log" >&2
    exit 1
  fi
  if ! "$WORK/r/test/integration-test.sh" >"$WORK/baseline-integration.log" 2>&1; then
    echo "  ERROR: the unmutated copy fails integration-test; every GUARDED result of its cases would be meaningless" >&2
    grep -A5 'FAIL:' "$WORK/baseline-integration.log" >&2
    exit 1
  fi
fi

# 0. expect_fail must refuse a mutation that changed nothing. Run in a subshell
# so its exit is observable; bash does not run the parent's EXIT trap there.
fresh
if [ "$ANCHORS_ONLY" = 1 ]; then
  # --anchors-only does not exit on a no-op. It must report STALE for one.
  if ! ( expect_fail "no-op mutation" false ) 2>&1 | grep -q 'STALE: no-op mutation'; then
    echo "  ERROR: a mutation that changed nothing was not reported as STALE" >&2
    exit 1
  fi
elif ( expect_fail "no-op mutation" false ) >/dev/null 2>&1; then
  echo "  ERROR: a mutation that changed nothing was counted as GUARDED" >&2
  exit 1
fi

# 1. f-string bug in the context-recovery Python (scripts/idstack-status --context)
# -> test-preamble-python must fail. Only meaningful on Python < 3.12; see
# PY_LT_312 above.
if [ "$PY_LT_312" = "1" ]; then
  fresh
  python3 - "$WORK/r/scripts/idstack-status" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "print('SKILLS_COMPLETED: ' + ','.join(sorted(completed)))"
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, "print(f'SKILLS_COMPLETED: {','.join(sorted(completed))}')")
open(p,'w').write(s)
PY
  expect_fail "preamble f-string regression" "$WORK/r/test/test-preamble-python.sh"
else
  skip_case "preamble f-string regression" \
    "needs python < 3.12; PEP 701 makes the mutated form valid on $(python3 -V 2>&1)"
fi

# 2. course-import dropped from SUGGESTED_NEXT -> test-preamble-python must fail
fresh
python3 - "$WORK/r/scripts/idstack-status" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "    ('course-import', 'learning-objectives'),\n"
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, "")
open(p,'w').write(s)
PY
expect_fail "course-import suggestion regression" "$WORK/r/test/test-preamble-python.sh"

# 3. non-canonical manifest section name returns -> smoke-test must fail
fresh
sed -i.bak 's/manifest `assessments` section/manifest `assessment_design` section/' \
  "$WORK/r/skills/assessment-design/SKILL.md.tmpl"
regen
expect_fail "non-canonical section name regression" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 4. bare /skill reference returns -> smoke-test must fail
fresh
sed -i.bak 's|`/idstack:learning-objectives`|`/learning-objectives`|' \
  "$WORK/r/skills/needs-analysis/SKILL.md.tmpl"
regen
expect_fail "bare /skill reference regression" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 4b. UNBACKTICKED bare /skill in the preamble returns -> smoke-test must fail.
# The guard above matched only backticked refs until v3.3.0.1, so three plain-prose
# examples sat in the preamble's context-recovery section telling the model to say
# "/assessment-design is the natural next step" — a command that does nothing. The
# preamble was spliced into every skill file (22 at the time), so this reached every user.
fresh
sed -i.bak 's|the next skill is /idstack:assessment-design|the next skill is /assessment-design|' \
  "$WORK/r/templates/preamble.md"
regen
expect_fail "unbackticked bare /skill in preamble regression" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 5. pipeline unnamespaced Skill invocation returns -> smoke-test must fail
fresh
sed -i.bak 's|skill: "idstack:needs-analysis"|skill: "needs-analysis"|' \
  "$WORK/r/skills/pipeline/SKILL.md.tmpl"
regen
expect_fail "pipeline namespace regression" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 6. hand-rolled _IDSTACK with the legacy path returns -> smoke-test must fail
fresh
python3 - "$WORK/r/skills/learn/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace("{{IDSTACK_RESOLVE}}",
  'for _p in "$CLAUDE_PLUGIN_ROOT" "$HOME/.claude/plugins/idstack"; do [ -d "$_p" ] && _IDSTACK="$_p" && break; done', 1)
open(p,'w').write(s)
PY
regen
expect_fail "hand-rolled _IDSTACK regression" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 7. plugin-status fixed-window regression -> test-plugin-status must fail
fresh
python3 - "$WORK/r/scripts/lib/plugin-status.sh" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace('''plugin_entry_window() {
  awk -v id="$1" '
    index($0, id) && !f { f = 1; print; next }
    f {
      if ($0 ~ /^[[:space:]]*$/ || $0 ~ /[A-Za-z0-9._-]+@[A-Za-z0-9._-]+/) { f = 0 }
      else { print }
    }'
}''', '''plugin_entry_window() {
  grep -A4 "$1"
}''')
open(p,'w').write(s)
PY
expect_fail "plugin-status fixed-window regression" "$WORK/r/test/test-plugin-status.sh"

# 7b. doctor stops flagging a disabled install -> test-doctor must fail.
# doctor exists to explain why /idstack:<skill> is missing; a branch that stops
# reporting turns it into a script that always says everything is fine.
fresh
sed -i.bak 's|echo "  PROBLEM: idstack@idstack is installed but not enabled."|echo "  OK: installed"|' \
  "$WORK/r/scripts/idstack-doctor"
expect_fail "doctor silently passes a disabled install" "$WORK/r/test/test-doctor.sh"

# 7c. readiness threshold drifts by one -> test-status must fail.
# A fixture failing every threshold at once cannot catch this: some other
# unmet condition keeps the verdict NOT-READY either way. The boundary cases
# in test-status.sh hold the other two dimensions passing so the constant is
# the only thing that can flip the verdict.
fresh
sed -i.bak 's|^READY_QUALITY_MIN=70|READY_QUALITY_MIN=69|' "$WORK/r/scripts/idstack-status"
expect_fail "readiness quality threshold off by one" "$WORK/r/test/test-status.sh"

# 7d. WCAG Level-A override removed from the verdict -> test-status must fail.
# The override exists in access_tier() and again in verdict(); deleting either
# alone leaves the other reporting, so both are pinned.
fresh
python3 - "$WORK/r/scripts/idstack-status" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace("    if level_a_violations:\n        issues.append(f'{len(level_a_violations)} WCAG Level-A violation(s)')\n", "")
open(p, 'w').write(s)
PY
expect_fail "WCAG Level-A override dropped from verdict" "$WORK/r/test/test-status.sh"

# 7e. a suite regrows its own counters -> smoke-test must fail.
# This is how the nine copies of check() drifted apart in the first place: each
# suite kept a private PASS=0 and its own body, and one of them ended up
# swallowing failure output entirely.
fresh
python3 - "$WORK/r/test/test-doctor.sh" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace('. "$(dirname "$0")/test-helper.sh"',
              'PASS=0\nFAIL=0\nTOTAL=0\ncheck() { TOTAL=$((TOTAL+1)); eval "$2" >/dev/null 2>&1 && PASS=$((PASS+1)) || FAIL=$((FAIL+1)); }', 1)
open(p, 'w').write(s)
PY
expect_fail "suite regrows private test counters" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 8. version disagreement -> smoke-test must fail
fresh
printf '9.9.9.9\n' > "$WORK/r/VERSION"
expect_fail "VERSION/plugin.json disagreement" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 9. stale generated file -> smoke-test must fail (gen-skills dry-run gate)
fresh
echo 'drift' >> "$WORK/r/skills/red-team/SKILL.md"
expect_fail "stale generated SKILL.md" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 10. missing Top recommendations -> smoke-test must fail. The closing Step
# Review of each report skill names the section.
fresh
python3 - "$WORK/r/skills/learning-objectives/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Section: `## Summary`, `## Top recommendations`, `## Limitations` and `## Next steps`"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "Section: `## Summary`, `## Limitations` and `## Next steps`", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "missing Top recommendations" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 13. silent failure when `claude` exits nonzero -> test-setup must fail
fresh
python3 - "$WORK/r/setup" <<'PY'
import sys, re
p = sys.argv[1]; s = open(p).read()
s = re.sub(r'  if ! claude plugin marketplace add "\$IDSTACK_DIR"; then\n(?:.*\n)*?  fi\n',
           '  claude plugin marketplace add "$IDSTACK_DIR" || true\n', s, count=1)
s = re.sub(r'  if ! claude plugin install idstack@idstack --scope "\$CLAUDE_SCOPE"; then\n(?:.*\n)*?  fi\n',
           '  claude plugin install idstack@idstack --scope "$CLAUDE_SCOPE" || true\n', s, count=1)
open(p,'w').write(s)
PY
expect_fail "silent 'claude' failure" "$WORK/r/test/test-setup.sh" "$WORK/r"

# 14. a retired-CLI reference creeps back into a doc -> smoke-test must fail.
# This is the mutation that matters for the v3.4.0.0 removal: the 47 assertions
# that used to name the second target are gone, so a green suite proves nothing
# unless the repo-wide sweep that replaced them actually bites. Mutating README
# rather than a code file also proves the sweep is not narrowed to scripts/.
fresh
python3 - "$WORK/r/README.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace("**Requirements:** [Claude Code](https://claude.ai/code)",
              "**Requirements:** [Claude Code](https://claude.ai/code) or OpenAI Codex CLI", 1)  # IDSTACK_CLI_LEAK_ALLOW
open(p,'w').write(s)
PY
expect_fail "retired-CLI reference back in README" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 15. the second-CLI output bundle returns -> smoke-test must fail.
# A directory, not a string: the sweep greps file *contents*, so an empty
# bundle directory would slip past it. The explicit -e check is what catches it.
fresh
mkdir -p "$WORK/r/dist/skills"
expect_fail "second-CLI dist/ bundle returns" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 16. an untagged reference inside a file that legitimately carries tagged lines
# -> smoke-test must fail. docs/index.html holds an IDSTACK_CLI_LEAK_ALLOW
# line (the unsupported-fork pointer in Install). The tag has to exempt tagged
# *lines* and nothing else; the
# obvious "simplification" is to exclude the whole file, which would silently
# reopen the landing page — the single most user-visible surface — to stale
# capability claims. This is the mutation that catches that rewrite.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '<h2 id="install-title">'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '<p>Also runs in OpenAI Codex CLI.</p>\n        ' + old, 1)  # IDSTACK_CLI_LEAK_ALLOW
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "untagged reference in a file with tagged lines" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 17. a capability claim that happens to contain the PR-review bot's name ->
# smoke-test must fail. The first draft of the sweep filtered the bot's name as
# a bare string across the whole repo, so this exact line passed: it names the
# retired CLI, it is untagged, and it sat on the landing page. The exemption is
# a line tag now, and this mutation is what keeps it from regressing to a
# string filter.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '<h2 id="install-title">'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '<p>Reviewed by Gemini Code Assist. Also runs in Codex CLI.</p>\n        ' + old, 1)  # IDSTACK_CLI_LEAK_ALLOW
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "claim carrying the bot's name is not exempt" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 18. an evidence card overstates its domain's tier strength -> smoke-test must
# fail. Three cards had drifted this way before v3.4.0.1, two of them claiming
# T2 for domains whose strongest reference is T3. idstack's whole claim is that
# it labels evidence honestly, so a card advertising better evidence than the
# repo holds is the most expensive inaccuracy it can ship. Mutating toward
# OVERSTATES rather than a harmless typo pins the direction that matters.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import io, sys
p = sys.argv[1]; s = io.open(p, encoding='utf-8').read()
old = '<span class="evidence-row-tiers">T2–T5</span>'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
io.open(p, 'w', encoding='utf-8').write(s.replace(old, '<span class="evidence-row-tiers">T1–T5</span>'))
PY
expect_fail "evidence card overstates its tier range" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 18b. the tier-mix bar's data-tiers attribute moves a study to a stronger tier
# while the range stays right -> smoke-test must fail. The aria-label moves with
# it, so only the comparison of data-tiers with evidence/references.md in
# check-evidence-cards.py can catch it. Nothing renders data-tiers: the visible
# bar comes from the inline segment widths, which no check compares.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import io, sys
p = sys.argv[1]; s = io.open(p, encoding='utf-8').read()
old = 'aria-label="Tier mix: 25% at T1, 0% at T2, 31% at T3, 6% at T4, 38% at T5" data-tiers="4,0,5,1,6"'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
io.open(p, 'w', encoding='utf-8').write(s.replace(old, 'aria-label="Tier mix: 31% at T1, 0% at T2, 25% at T3, 6% at T4, 38% at T5" data-tiers="5,0,4,1,6"'))
PY
expect_fail "tier-mix bar overstates a domain's T1 share" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 18c. the tier-mix bar's aria-label gives T1 a larger share than data-tiers
# -> smoke-test must fail. A screen reader reads the label, not data-tiers, so
# check-evidence-cards.py computes each share from data-tiers and compares.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import io, sys
p = sys.argv[1]; s = io.open(p, encoding='utf-8').read()
old = 'aria-label="Tier mix: 76% at T1,'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
io.open(p, 'w', encoding='utf-8').write(s.replace(old, 'aria-label="Tier mix: 81% at T1,'))
PY
expect_fail "tier-mix label overstates a domain's T1 share" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 18d. a number of studies comes back outside the evidence cards -> the
# visible-text assertion in check-doc-accuracy.py must fail. The page gives no
# number of studies, because a literature review changes the numbers. The lede
# is outside the cards, so check-evidence-cards.py cannot see it.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import io, sys
p = sys.argv[1]; s = io.open(p, encoding='utf-8').read()
old = 'All the references are in'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
io.open(p, 'w', encoding='utf-8').write(s.replace(old, 'All 168 references are in'))
PY
expect_fail "a number of studies comes back in the Evidence lede" python3 "$WORK/r/test/check-doc-accuracy.py" "$WORK/r"

# 19. a domain loses a reference while the cards keep the old tier mix
# -> smoke-test must fail. The cards show no number of studies, so the
# data-tiers comparison in check-evidence-cards.py is what catches the drift.
fresh
python3 - "$WORK/r/evidence/references.md" <<'PY'
import io, sys
p = sys.argv[1]; s = io.open(p, encoding='utf-8').read()
lines = s.split('\n')
for i, line in enumerate(lines):
    if line.startswith('## Domain 3: '):
        # Drop the first citation line under this heading.
        for j in range(i + 1, len(lines)):
            if '[Needs-' in lines[j]:
                del lines[j]
                break
        break
io.open(p, 'w', encoding='utf-8').write('\n'.join(lines))
PY
expect_fail "domain reference count drifts from the cards" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 20. version string in README mutated -> smoke-test must fail
fresh
python3 - "$WORK/r" <<'PY'
import sys, os
root = sys.argv[1]
with open(os.path.join(root, "VERSION")) as vf:
    v = vf.read().strip()
p = os.path.join(root, "README.md")
s = open(p).read()
s = s.replace(f"v{v}", "v9.9.9.9")
open(p, 'w').write(s)
PY
expect_fail "version string in README mutated" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 21. non-existent binary reference in README -> smoke-test must fail
fresh
python3 - "$WORK/r/README.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace("scripts/idstack-doctor", "scripts/idstack-fake-binary", 1)
open(p,'w').write(s)
PY
expect_fail "non-existent binary reference in README" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 22. dateModified reintroduced into the landing page -> smoke-test must fail.
# The field was deleted rather than corrected (spec D2); this proves the
# absence assertion in check-doc-accuracy.py actually guards that decision.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace('"datePublished": "2026-03-30",',
              '"datePublished": "2026-03-30",\n    "dateModified": "2026-08-06",', 1)
open(p, 'w').write(s)
PY
expect_fail "dateModified reintroduced into docs/index.html" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 23. an untagged claim in a committed doc under docs/superpowers/ -> smoke-test
# must fail. 2b36bea added --exclude-dir=superpowers to the sweep to hide the
# extension's design docs; grep matches that name at any depth, so it exempted
# every committed spec and plan under docs/superpowers/ and superpowers/.
fresh
mkdir -p "$WORK/r/docs/superpowers"
printf 'idstack also runs in OpenAI Codex CLI.\n' > "$WORK/r/docs/superpowers/leak.md"  # IDSTACK_CLI_LEAK_ALLOW
expect_fail "committed docs/superpowers is not sweep-exempt" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 24a/24b/24f. The extension suite must exercise the SHIPPED files. Every
# extension test used to load a hand-maintained .cjs twin, so a bug planted in
# the .js that Chrome actually runs stayed green.

# 24a. shipped renderer stops escaping '<' -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/renderer-helper.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    .replace(/</g, '&lt;')\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "shipped renderer stops escaping '<'" "$WORK/r/test/test-extension.sh"

# 24b. the course-root detector the side panel imports treats every course page
# as the root -> test-extension must fail. The old suite tested extractor.js's
# copy (via a .cjs twin); sidepanel.js imports content/extractor-core.js.
fresh
python3 - "$WORK/r/extension/content/extractor-core.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "isCourseRoot: !!match,"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "isCourseRoot: !!anyCourseMatch,", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "side panel course-root detector matches every course page" "$WORK/r/test/test-extension.sh"

# 24f. a hand-copied .cjs twin comes back -> test-extension must fail.
fresh
cp "$WORK/r/extension/sidepanel/renderer-helper.js" "$WORK/r/extension/sidepanel/renderer-helper.cjs"
expect_fail "hand-copied .cjs twin back in extension/" "$WORK/r/test/test-extension.sh"

# 24c/24d/24e. service-worker.js, storage.js and sidepanel.js never ran under
# the old suite (no chrome or DOM stub), so a bug planted in any of them stayed
# green. Each case now trips a test that executes the shipped module.

# 24c. RUN_AUDIT stops holding the reply channel open -> test-extension must
# fail. Without `return true` Chrome closes the port and the panel gets undefined.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "      return true; // async reply\n    }\n\n    if (request.action === 'CRAWL_AND_AUDIT_COURSE')"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    }\n\n    if (request.action === 'CRAWL_AND_AUDIT_COURSE')", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "service worker drops return true for RUN_AUDIT" "$WORK/r/test/test-extension.sh"

# 24d. re-auditing a page appends a duplicate dossier entry -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/shared/storage.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "if (existingIdx >= 0) {"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "if (existingIdx > 0) {", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "dossier replace-by-url off by one" "$WORK/r/test/test-extension.sh"

# 24e. side panel hides the course-audit button on a course root -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "isCourseRoot ? 'block' : 'none'"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "isCourseRoot ? 'none' : 'block'", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course-audit button hidden on a course root" "$WORK/r/test/test-extension.sh"

# 25a-25d. The full-course audit read one page of 50 assignments and turned any
# fetch failure into an empty list, and the prompt then cut that list at 20,000
# characters mid-assignment under a header that still counted every item.

# 25a. the crawler stops following Link rel="next" -> test-crawler must fail.
# Canvas pages assignments 50 at a time; reading only page 1 audited the first
# 50 of an 80-assignment course without saying so.
fresh
python3 - "$WORK/r/extension/background/canvas-crawler.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "assignmentsUrl = next ? next[1] : null;"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "assignmentsUrl = null;", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "canvas crawler ignores Link rel=next" node "$WORK/r/test/test-crawler.mjs"

# 25b. the original try/catch returns around the assignments fetch -> test-crawler
# must fail. That catch turned a 403 or a dropped connection into an empty list,
# and the audit then told the instructor the course had no assessments.
fresh
python3 - "$WORK/r/extension/background/canvas-crawler.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
for old, new in [
    ("  for (let page = 1; assignmentsUrl; page++) {\n",
     "  try {\n  for (let page = 1; assignmentsUrl; page++) {\n"),
    ("    assignmentsUrl = next ? next[1] : null;\n  }\n",
     "    assignmentsUrl = next ? next[1] : null;\n  }\n  } catch (e) {\n    console.warn('Could not fetch assignments list:', e);\n  }\n"),
]:
    assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
    s = s.replace(old, new, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "canvas crawler swallows assignment-fetch failures" node "$WORK/r/test/test-crawler.mjs"

# 25c. pagination page cap removed -> test-crawler must fail. The loop follows
# server-supplied links; without the cap a Link cycle crawls until OOM. The test
# fake is finite (12 pages) so this fails in milliseconds instead of hanging.
fresh
python3 - "$WORK/r/extension/background/canvas-crawler.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "if (page > MAX_ASSIGNMENT_PAGES) {"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "if (false) {", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "canvas crawler page cap removed" node "$WORK/r/test/test-crawler.mjs"

# 25d. the course prompt goes back to a plain 20,000-char slice of every
# assignment -> test-prompts must fail. The slice ended mid-assignment while the
# header counted every item. Reverting needs both edits: the whole-block budget
# already fits in 20,000 chars, so the slice alone would change nothing.
fresh
python3 - "$WORK/r/extension/shared/prompts.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
for old, new in [
    ("    if (next.length > 20000) break;\n", ""),
    ("${assignmentsSummary}\n", "${assignmentsSummary.slice(0, 20000)}\n"),
]:
    assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
    s = s.replace(old, new, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course prompt cuts the assignment list mid-block" node "$WORK/r/test/test-prompts.mjs"

# 26a-26g. The extension shipped a tier scale that put randomized trials in T2,
# demo findings citing Biggs as [Alignment-3] [T2] and a nonexistent
# [Cognitive-2], uncoded prompt citations, and a page prompt asking for a
# 'suggestion' severity. test-evidence-labels.mjs checks every label against
# evidence/references.md and CLAUDE.md; each case reverts one defect.

# 26a. TIER_METADATA relabels T2 as randomized trials -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/shared/evidence-base.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "T2: { label: 'Quasi-experimental with controls', description: 'Quasi-experimental with appropriate controls'"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "T2: { label: 'Controlled trial', description: 'Peer-reviewed empirical randomized or quasi-experimental studies'", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "tier scale puts randomized trials in T2" "$WORK/r/test/test-extension.sh"

# 26b. the demo cites Biggs as [Alignment-3] [T2] again -> test-extension must
# fail. references.md files Biggs as [Alignment-1] T5; [Alignment-3] is Pereira, T5.
fresh
python3 - "$WORK/r/extension/background/parser-helper.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "tier: 'T5',\n        citation: '[Alignment-1] Direct Constructive Alignment',\n        observation: 'Learning objectives"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "tier: 'T2',\n        citation: '[Alignment-3] Direct Constructive Alignment',\n        observation: 'Learning objectives", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "demo cites Biggs as [Alignment-3] T2" "$WORK/r/test/test-extension.sh"

# 26c. the demo cites the nonexistent [Cognitive-2] again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/background/parser-helper.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "'[CogLoad-1] Cognitive Load & Chunking'"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "'[Cognitive-2] Cognitive Load & Chunking'", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "demo cites nonexistent [Cognitive-2]" "$WORK/r/test/test-extension.sh"

# 26d. the course prompt cites Biggs uncoded at T2 again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/shared/prompts.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "([Alignment-1] Biggs (1996) [T5])."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "(Biggs 1996 [T2], Liou et al. 2023 [T2]).", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course prompt cites Biggs uncoded at T2" "$WORK/r/test/test-extension.sh"

# 26e. the page prompt asks for a 'suggestion' severity again -> test-extension
# must fail. The course prompt, the reports and the side panel use critical|warning|info.
fresh
python3 - "$WORK/r/extension/shared/prompts.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '"severity": "critical | warning | info",'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '"severity": "critical | warning | suggestion",', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "page prompt asks for a suggestion severity" "$WORK/r/test/test-extension.sh"

# 26f. the course prompt drops the canonical tier scale -> test-extension must
# fail. Without it the model rates tiers on whatever scale it assumes.
fresh
python3 - "$WORK/r/extension/shared/prompts.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Rate each finding's evidence tier on this scale:\n${TIER_SCALE}\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course prompt drops the tier scale" "$WORK/r/test/test-extension.sh"

# 26g. the side panel styles a 'suggestion' finding card again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.css" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ".finding-card.severity-info {"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, ".finding-card.severity-suggestion {\n  border-left-color: #2f7a4a;\n}\n\n.finding-card.severity-info {", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "side panel styles a suggestion severity" "$WORK/r/test/test-extension.sh"

# 27a-27f. The service worker audited whatever it was sent: a restricted tab's
# empty fallback, a lone Modules item title or an empty course came back as an
# invented audit and was saved. Malformed model JSON was saved and stuck the
# panel, and the model fetch had no timeout and carried the API key in its URL.
# test-service-worker.mjs drives the shipped worker through each case.

# 27a. RUN_AUDIT audits a page with no readable text again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "if (wordCount < MIN_AUDIT_WORDS) {"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "if (false) {", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "RUN_AUDIT audits a page with no text" "$WORK/r/test/test-extension.sh"

# 27b. malformed model JSON is saved and handed to the panel again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "throw new Error('The AI response is not in the audit format. Try the audit again.');"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "malformed model JSON saved to history" "$WORK/r/test/test-extension.sh"

# 27c. the API key goes back into the URL query string -> test-extension must
# fail. A query-string key lands in proxy, gateway and crash logs.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
for old, new in [
    (":generateContent';", ":generateContent?key=' + apiKey;"),
    (", 'x-goog-api-key': apiKey", ""),
]:
    assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
    s = s.replace(old, new, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "API key sent in the URL query string" "$WORK/r/test/test-extension.sh"

# 27d. the model fetch loses its timeout -> test-extension must fail. Chrome
# kills a service worker whose fetch response takes over 30 s, and the panel
# then gets a closed message port instead of an explanation.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "const signal = AbortSignal.timeout(LLM_TIMEOUT_MS);"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "const signal = new AbortController().signal;", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "model fetch without a timeout" "$WORK/r/test/test-extension.sh"

# 27e. the worker drops the reason the extractor or panel gave for an unread
# page -> test-extension must fail. The user would see a generic word count.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "request.payload?.emptyReason || "
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "refusal reason from the extractor/panel dropped" "$WORK/r/test/test-extension.sh"

# 27f. a course with no syllabus and no assignments is audited again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "if (!courseData.syllabus.trim() && courseData.assignments.length === 0) {"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "if (false) {", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "empty course audited" "$WORK/r/test/test-extension.sh"

# 28a-28n. The extension declared an <all_urls> content script (install prompt:
# "all your data on all websites"), yet custom-domain Canvas hosts could not be
# crawled; and the service worker answered any sender, splicing the raw origin
# and courseId into credentialed Canvas fetches. Now the panel reads tabs through
# activeTab (the icon click reaches action.onClicked), requests a Canvas host per
# site, and the worker serves only its own pages and validated course targets.

# 28a. the worker gates on sender.id, which a content script shares -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "if (!String(sender.url || '').startsWith(chrome.runtime.getURL(''))) return;"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "if (sender.id !== chrome.runtime.id) return;", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "service worker trusts content-script senders" "$WORK/r/test/test-extension.sh"

# 28b. the course origin may carry a path or query again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "target.origin !== origin || "
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course origin smuggles a path" "$WORK/r/test/test-extension.sh"

# 28c. the course id may carry a path again -> test-extension must fail. fetch
# normalizes '../' segments, so '../../users/self' is any credentialed GET on the host.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = " || !/^\\d+$/.test(courseId)"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course id smuggles a path" "$WORK/r/test/test-extension.sh"

# 28d. the <all_urls> content script comes back -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/manifest.json" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '  "permissions": [\n'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '  "content_scripts": [\n    {\n      "matches": ["<all_urls>"],\n      "js": ["content/extractor.js"],\n      "run_at": "document_idle"\n    }\n  ],\n' + old, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "<all_urls> content script back" "$WORK/r/test/test-extension.sh"

# 28e. the per-site optional host permission is dropped -> test-extension must
# fail. Canvas outside instructure.com could then never be crawled.
fresh
python3 - "$WORK/r/extension/manifest.json" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '  ],\n  "optional_host_permissions": [\n    "https://*/*"\n  ]\n'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '  ]\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "custom-domain permission dropped" "$WORK/r/test/test-extension.sh"

# 28f. the icon click toggles the panel directly again -> test-extension must
# fail. Chrome's side-panel toggle path skips the activeTab grant.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "setPanelBehavior({ openPanelOnActionClick: false })"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "setPanelBehavior({ openPanelOnActionClick: true })", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "icon click no longer grants activeTab" "$WORK/r/test/test-extension.sh"

# 28g. the site permission is requested after an await -> test-extension must
# fail. Chrome rejects permissions.request once the click's user gesture is gone.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    let granted = false;\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    await refreshActiveTab();\n" + old, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "site permission requested after an await" "$WORK/r/test/test-extension.sh"

# 28h. the extractor's final statement no longer yields the payload -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "} else {\n  extractPageContent();\n}\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "}\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "extractor no longer returns its payload" "$WORK/r/test/test-extension.sh"

# 28i. a top-level const in the extractor -> test-extension must fail. The panel
# re-injects into the same isolated world, where a redeclaration throws.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "function detectPageType("
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "const EXTRACTOR_READY = true;\n" + old, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "extractor breaks on re-injection" "$WORK/r/test/test-extension.sh"

# 28j. an unreadable tab is sent with no explanation -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "      emptyReason: 'idstack cannot read this tab. If you moved to this tab from a different tab, click the idstack toolbar icon. Then audit again. idstack cannot read browser pages, for example chrome:// pages and the Chrome Web Store.'\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "unreadable tab sent with no explanation" "$WORK/r/test/test-extension.sh"

# 28k. the Chrome floor for sidePanel.open is dropped -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/manifest.json" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '  "minimum_chrome_version": "116",\n'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "Chrome floor for sidePanel.open dropped" "$WORK/r/test/test-extension.sh"

# 28l. the course crawl ignores a denied site permission -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    if (!granted) {"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    if (false) {", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course crawl runs after the site permission is denied" "$WORK/r/test/test-extension.sh"

# 28m. the icon click no longer opens the panel -> test-extension must fail.
# With openPanelOnActionClick off, onClicked is the only way the panel opens.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "  chrome.sidePanel.open({ windowId: tab.windowId });\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "icon click no longer opens the panel" "$WORK/r/test/test-extension.sh"

# 28n. the panel ignores the worker's TAB_ACCESS_GRANTED -> test-extension must
# fail. After a tab switch and an icon click the header would stay stale.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "  if (msg && msg.action === 'TAB_ACCESS_GRANTED') refreshActiveTab();\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "panel ignores newly granted tab access" "$WORK/r/test/test-extension.sh"

# 29a-29i. The extractor sent a Modules page's first item title only, read the
# whole page on any Canvas view it did not recognize (Gradebook, People, Inbox,
# discussions), treated any /courses/ URL as Canvas, and read Google Docs from
# the editor DOM, which holds no document text. test-extractor.mjs runs the
# shipped extractor on each page.

# 29a. a Modules page reads only the first item title -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Array.from(document.querySelectorAll('.module-item-title'))"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "[document.querySelector('.module-item-title')]", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "Modules page reads only the first item title" "$WORK/r/test/test-extension.sh"

# 29b. a course home in Modules view is not detected -> test-extension must fail.
# Canvas's modules container is #context_modules, and the course home URL has no /modules.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "'#context_modules, #modules'"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "'#modules'", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course home in Modules view not detected" "$WORK/r/test/test-extension.sh"

# 29c. an unrecognized Canvas view falls back to the whole page -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "content = mainBody ? (mainBody.innerText || mainBody.textContent || '').trim() : '';"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "content = mainBody ? (mainBody.innerText || mainBody.textContent || '').trim() : (document.body ? (document.body.innerText || document.body.textContent || '').trim() : '');", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "Canvas page falls back to the whole document body" "$WORK/r/test/test-extension.sh"

# 29d. the student-record guard is disabled -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "if (studentRecordUrl.test(url.replace("
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "if (false && studentRecordUrl.test(url.replace(", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "student-record page guard disabled" "$WORK/r/test/test-extension.sh"

# 29e. custom-domain Canvas course pages are not detected as Canvas -> test-extension
# must fail. They would go through the generic reader, which reads [role=main].
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = r" || /\/courses\/\d+(?:[/?#]|$)/.test(url)"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "custom-domain Canvas course page not detected as Canvas" "$WORK/r/test/test-extension.sh"

# 29f. any /courses/<slug> site is treated as Canvas again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = r"/\/courses\/\d+(?:[/?#]|$)/.test(url)"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "url.includes('/courses/')", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "non-Canvas /courses/<slug> site treated as Canvas" "$WORK/r/test/test-extension.sh"

# 29g. rubric pages lose their text without the body fallback -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ", #rubrics'"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "'", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "rubric text lost with the body fallback" "$WORK/r/test/test-extension.sh"

# 29h. Google Docs are read from the editor DOM again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "  if (!doc) return data;\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "  return data;\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "Google Docs read from the canvas-rendered DOM" "$WORK/r/test/test-extension.sh"

# 29i. the Docs export accepts any content type -> test-extension must fail. A
# signed-out export answers 200 with an HTML sign-in page, audited as the document.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = " || !(res.headers.get('content-type') || '').startsWith('text/plain')"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "HTML sign-in page audited as the Google Doc" "$WORK/r/test/test-extension.sh"

# 30a-30m. The side panel labelled a result with whatever tab was active when
# the reply landed, let a slow tab refresh overwrite a newer one, left the last
# result behind Add to Dossier after an error, retried the single-page audit
# whatever had failed, wiped Audit a Different Page on a vote, and said "Copied!"
# when the clipboard write failed. The renderer threw on malformed findings,
# inside the sendMessage callback, so the spinner stayed up.
# test-sidepanel-state.mjs drives the shipped sidepanel.js through 30a-30h and 30m;
# test-renderer-helper.mjs covers the renderer cases, 30i-30l.

# 30a. a page audit is labelled with the tab active when the reply lands ->
# test-sidepanel-state must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "renderResults(response.data, sent);"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "renderResults(response.data, activePayload);", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "page audit labelled with the tab active when the reply lands" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30b. a course audit is labelled with the current page, not the course the
# worker crawled -> test-sidepanel-state must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ("renderResults(response.data, {\n"
       "              // Not the course home's URL: a course-home page audit has that id in the dossier.\n"
       "              url: `${origin}/courses/${courseId}#full-course`,\n"
       "              title: response.courseData?.title || 'Canvas Course',\n"
       "              courseTitle: response.courseData?.title || null,\n"
       "              pageType: FULL_AUDIT_PAGE_TYPE\n"
       "            });")
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "renderResults(response.data, activePayload);", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course audit label ignores the crawled course" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30c. every refresh passes the sequence check -> test-sidepanel-state must
# fail. A slow injection for a tab the user already left overwrites the newer
# tab's title and payload, and the next audit sends the wrong page.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "const seq = ++refreshSeq;"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "const seq = refreshSeq;", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "stale tab refresh overwrites a newer tab" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30d. an error leaves the previous result actionable -> test-sidepanel-state
# must fail. Add to Dossier would save the last success under the failed page.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "\n  activeAuditItem = null;\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "error leaves the previous result actionable" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30e. the action bar hidden by an error never comes back -> test-sidepanel-state must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "  if (actionsBar) actionsBar.style.display = '';\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "action bar never returns after an error" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30f. Copy to Clipboard says "Copied!" whether or not the write worked ->
# test-sidepanel-state must fail. The .catch keeps the failure on the label.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "copyWithFeedback(copyBtn, contentToCopy, '📋 Copy to Clipboard');"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "navigator.clipboard.writeText(contentToCopy).catch(() => {}); copyBtn.textContent = '✓ Copied!';", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "copy button claims success on a rejected write" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30g. Copy Markdown lets a rejected write escape the click handler ->
# test-sidepanel-state must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "await copyWithFeedback(copyDossierMdBtn, md, '📋 Copy Markdown');"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "await navigator.clipboard.writeText(md); copyDossierMdBtn.textContent = '✓ Copied!';", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "dossier copy leaks an unhandled rejection" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30h. Retry always runs the single-page audit -> test-sidepanel-state must
# fail. A failed course audit was retried as an audit of the current page.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "if (lastAuditBtn) lastAuditBtn.click();"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "document.getElementById('audit-btn').click();", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "Retry always runs the single-page audit" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30m. Retry re-clicks the course button after a tab switch -> test-sidepanel-state
# must fail. The button reads the active course when clicked, so Retry would crawl,
# and ask for access to, the course or site now active. Both switch scenarios (to a
# non-course tab, and to another course root, which keeps the button visible) fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "      if (lastCourseTarget && lastCourseTarget !== `${ctx.origin}/courses/${ctx.courseId}`) return;\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "Retry audits the course or site now active, not the one that failed" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30i. the vote buttons that send nothing come back -> test-renderer-helper must
# fail. They said "Thank you for your feedback!", but the panel has no telemetry,
# so no vote went anywhere (#152). Feedback goes to the form instead.
fresh
python3 - "$WORK/r/extension/sidepanel/renderer-helper.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '>Tell us about this audit</a>'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, old + '\n      <button class="feedback-btn" data-vote="up">Yes</button>', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "vote buttons that send nothing come back" node "$WORK/r/test/test-renderer-helper.mjs"

# 30j. the renderer trusts a non-array findings value -> test-renderer-helper must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/renderer-helper.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Array.isArray(data.findings) ? data.findings.filter((f) => f && typeof f === 'object') : []"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "data.findings || []", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "renderer trusts non-array findings" node "$WORK/r/test/test-renderer-helper.mjs"

# 30k. the renderer keeps null and non-object findings -> test-renderer-helper must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/renderer-helper.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ".filter((f) => f && typeof f === 'object')"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "renderer crashes on a null finding entry" node "$WORK/r/test/test-renderer-helper.mjs"

# 30l. the renderer calls toLowerCase on a non-string tier -> test-renderer-helper must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/renderer-helper.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "String(f.tier || 'T1')"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "(f.tier || 'T1')", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "renderer calls toLowerCase on a non-string tier" node "$WORK/r/test/test-renderer-helper.mjs"

# 30n-30p. The dossier export took its course label from the active tab (#155).
# test-dossier-compiler.mjs covers the label helper (30n); test-sidepanel-state.mjs
# covers the side panel that stores each item's course and calls it (30o, 30p).
# 30n. the dossier label ignores the course of the audited items -> test-dossier-compiler
# must fail. The export took its label from the active tab, so a dossier
# exported from another tab named the wrong course (#155).
fresh
python3 - "$WORK/r/extension/shared/dossier-compiler.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "  if (keys.length > 1) return 'Several courses';\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "  return fallback;\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "dossier label ignores the audited course" node "$WORK/r/test/test-dossier-compiler.mjs"

# 30o. the side panel stops storing each item's course -> test-sidepanel-state must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    courseId: detectCourseContext(source?.url).courseId,\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "dossier items do not keep their course" node "$WORK/r/test/test-sidepanel-state.mjs"

# 30p. Copy Markdown takes the label from the active tab again -> test-sidepanel-state must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    const courseTitle = dossierCourseLabel(dossier);\n    const md = compileDossierToMarkdown(dossier, courseTitle);\n    await copyWithFeedback"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    const courseTitle = activeCourseContext && activeCourseContext.courseId ? `Course ${activeCourseContext.courseId}` : 'Canvas Course';\n    const md = compileDossierToMarkdown(dossier, courseTitle);\n    await copyWithFeedback", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "Copy Markdown labels the dossier from the active tab" node "$WORK/r/test/test-sidepanel-state.mjs"

# 31a-31j. The docs made promises the code did not keep. The side panel said
# no student data was "ever collected, retained, or used for model training"
# while the extractor read whole Canvas pages and the panel pointed at a free
# API tier whose terms allow that use. The settings called canned demo output
# a "free demo tier". PRIVACY.md put the API key in chrome.storage.local and
# called the design FERPA-compliant. README said the course crawler reads
# modules, discussions and quizzes. test-disclosures.mjs checks each doc claim
# against the shipped code.

# 31a. the side panel's absolute no-PII promise returns -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "<h4>Privacy & Student Data</h4>"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, old + "\n          <p>No student PII is ever collected, retained, or used for model training.</p>", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "absolute no-PII promise back in the side panel" "$WORK/r/test/test-extension.sh"

# 31b. the free-tier data-use disclosure is dropped from the side panel -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = " On Google's free tier, Google can use this content to improve its products."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "free-tier data-use disclosure dropped from the side panel" "$WORK/r/test/test-extension.sh"

# 31c. demo mode advertised as a service tier again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Without a key, idstack runs in demo mode. Each audit then shows the same sample findings for all pages. In demo mode, idstack does not send the page text out of your browser."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "Leave blank to use the built-in free demo tier.", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "demo advertised as a service tier again" "$WORK/r/test/test-extension.sh"

# 31d. the privacy policy names the wrong storage area for the API key -> test-extension must fail.
fresh
python3 - "$WORK/r/PRIVACY.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Your Google API key is saved in `chrome.storage.local`, on this device only."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "Your Google API key is saved in `chrome.storage.sync`.", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "privacy policy names the wrong storage area for the API key" "$WORK/r/test/test-extension.sh"

# 31e. the never-accesses-PII claim is back in the privacy policy -> test-extension must fail.
fresh
python3 - "$WORK/r/PRIVACY.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "- **No tracking.**"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "- **Curriculum-Only Processing:** The extension only reads public or instructor-accessible course materials (syllabi, module structures, assignment guidelines, and rubrics). It never accesses student rosters, student submissions, student grades, or any Personally Identifiable Information (PII).\n" + old, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "never-accesses-PII claim back in the privacy policy" "$WORK/r/test/test-extension.sh"

# 31f. PRIVACY.md promises an audit history again, which the extension no
# longer keeps -> test-extension must fail.
fresh
python3 - "$WORK/r/PRIVACY.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "The extension keeps no audit history."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "The last 20 audit results are kept in `chrome.storage.local` too.", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "audit history promised again" "$WORK/r/test/test-extension.sh"

# 31g. the README crawler bullet overclaims again -> test-extension must fail.
fresh
python3 - "$WORK/r/README.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Reads the course syllabus and assignment descriptions through Canvas's API using your active browser session."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "Crawls published syllabus items, modules, assignments, discussions, and quizzes in the background using your active browser session.", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "README crawler bullet overclaims again" "$WORK/r/test/test-extension.sh"

# 31h. the docs say Inbox is refused but the extractor reads it -> test-disclosures
# must fail. Run directly: test-extractor.mjs would also fail under test-extension.sh,
# leaving GUARDED ambiguous about which assertion caught it.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "|conversations"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "docs say Inbox is refused but the extractor reads it" node "$WORK/r/test/test-disclosures.mjs"

# 31i. the FERPA-compliance claim is back in the privacy policy -> test-extension must fail.
# idstack cannot certify FERPA compliance; that determination is the institution's.
fresh
python3 - "$WORK/r/PRIVACY.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "The extension is built to audit course materials, not student records."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "The idstack Chrome Extension is designed with a strict privacy-first and FERPA-compliant architecture.", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "FERPA-compliance claim back in the privacy policy" "$WORK/r/test/test-extension.sh"

# 31j. the policy stops naming a host the manifest can reach -> test-extension must fail.
# #89 added a host to host_permissions without a word in PRIVACY.md.
fresh
python3 - "$WORK/r/PRIVACY.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Generative Language API (`generativelanguage.googleapis.com`)"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "Generative Language API", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "privacy policy omits a host the manifest can reach" "$WORK/r/test/test-extension.sh"

# 32. the side panel stops filling its version badge from the manifest -> test-extension
# must fail. A hand-written badge once kept the old version after a manifest bump.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '  versionBadge.textContent = `v${major}.${minor}`;\n'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "side panel version badge drifts from the manifest" "$WORK/r/test/test-extension.sh"

# 33. The notch-safe gutter drops back to a plain var(--pad-x), leaving .section
# (which wraps every content region) under the notch once viewport-fit=cover is
# set. This is the defect the shared container rule fixed.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = """    .nav, .section, .hero, .footer {
      max-width: var(--max);
      margin-inline: auto;
      padding-inline:
        max(var(--pad-x), env(safe-area-inset-left))
        max(var(--pad-x), env(safe-area-inset-right));
    }"""
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
new = """    .nav, .section, .hero, .footer {
      max-width: var(--max);
      margin-inline: auto;
      padding-inline: var(--pad-x);
    }"""
open(p, 'w').write(s.replace(old, new, 1))
PY
expect_fail "notch-safe gutter loses its env() inset" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 34. A later :root override ships 30px touch targets below 480px while the 44px
# declaration is still present, so an existence check on --tap-min would pass.
# Proves the assertion requires exactly one declaration, not merely the string.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "  </style>"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    @media (max-width: 480px) { :root { --tap-min: 30px; } }\n" + old, 1)
open(p, 'w').write(s)
PY
expect_fail "a later override shrinks the 44px touch target" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 35. The viewport clip returns. It hides horizontal overflow instead of
# preventing it, so a regression becomes unreachable content rather than a
# visible bug -- measured in Chrome as 305px of the install command unreachable
# when an element does overflow.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "    html { scroll-behavior: smooth; }"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    html { scroll-behavior: smooth; overflow-x: clip; }", 1)
open(p, 'w').write(s)
PY
expect_fail "root overflow-x clip masks page overflow" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 36. The 44px floor is hoisted out of the unconditional cascade into a
# min-width query, so phones get no floor at all while the token and the
# declaration both still exist. This is the original scoping bug in mirror
# image, and an assertion that scans the whole sheet cannot see it.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "      min-height: var(--tap-min);\n      color: var(--ink-soft);"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "      color: var(--ink-soft);", 1)
s = s.replace("  </style>",
              "    @media (min-width: 900px) { .copy-btn { min-height: var(--tap-min); } }\n  </style>", 1)
open(p, 'w').write(s)
PY
expect_fail "touch-target floor hoisted into a desktop-only query" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 37. A second <style> block overrides the token. Every assertion reads the
# stylesheet, so a scanner that stops at the first block is blind to it --
# and that blindness would also defeat mutation 34.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "</head>"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "<style>:root{--tap-min:30px}</style>\n</head>", 1)
open(p, 'w').write(s)
PY
expect_fail "a second <style> block overrides the touch-target token" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 38. The breakpoint rule moves into `@media not all and (max-width: 480px)`,
# which applies ABOVE 480px. The prelude still contains the breakpoint string,
# so a substring match counts it as scoped when it is inverted.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = """    @media (max-width: 480px) {
      .pipeline-flow { grid-template-columns: 1fr; }
    }"""
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, """    @media not all and (max-width: 480px) {
      .pipeline-flow { grid-template-columns: 1fr; }
    }""", 1)
open(p, 'w').write(s)
PY
expect_fail "an inverted @media prelude passes as breakpoint-scoped" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 39. A later base rule at equal specificity re-declares the touch-target floor
# in px. The token is untouched and the first .copy-btn block still reads
# var(--tap-min), so a positive check that stops at the first match cannot see
# it -- only counting the declarations sheet-wide can.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "  </style>"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    .copy-btn { min-height: 30px; }\n" + old, 1)
open(p, 'w').write(s)
PY
expect_fail "a later base rule outranks the touch-target token" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 40. The viewport clip returns as the `overflow` shorthand rather than the
# `overflow-x` longhand. Same rendered effect, different spelling.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "    html { scroll-behavior: smooth; }"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    html { scroll-behavior: smooth; overflow: clip; }", 1)
open(p, 'w').write(s)
PY
expect_fail "root overflow shorthand masks page overflow" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 41. The mobile breakpoint stops collapsing to one column. `1fr 1fr` still
# contains `1fr`, so an unanchored match treats the two-column regression as
# satisfying the single-column assertion.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "      .pipeline-flow { grid-template-columns: 1fr; }"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "      .pipeline-flow { grid-template-columns: 1fr 1fr; }", 1)
open(p, 'w').write(s)
PY
expect_fail "pipeline stays two-column at the mobile breakpoint" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 42. A selector LIST shrinks the touch target below 480px. The text suite anchors every
# touch-target guard on the single-selector spelling `.copy-btn {`, so `.copy-btn, .btn-badge {`
# is invisible to all three of its checks at once and it exits 0. Only the rendered suite
# catches this, by measuring the button at 375px. This mutation is the reason
# test-rendered-landing.js exists: it forbids the outcome, not the spelling.
fresh
python3 - "$WORK/r/docs/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "  </style>"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    @media (max-width: 480px) { .copy-btn, .btn-badge { min-height: 30px; } }\n" + old, 1)
open(p, 'w').write(s)
PY
expect_fail "a selector list shrinks the touch target past the text guard" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 43a-43e. The ASD-STE100 checker. Skills trust its exit code to end their rewrite
# loop, so a checker that stops finding a problem lets non-STE text ship silently.
# 43a. The word list in the preamble loses its rows -> test-ste-check must fail.
# An empty list must stop the checker, not turn the word rule off.
fresh
python3 - "$WORK/r/templates/preamble.md" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
new = re.sub(r'(?m)^\| "[^"]+" \|.*\n', '', s)
assert new != s, 'no word-list rows found'
open(p, 'w', encoding='utf-8').write(new)
PY
expect_fail "the checker runs with an empty word list" python3 "$WORK/r/test/test-ste-check.py"

# 43b. The checker stops finding semicolons -> test-ste-check must fail.
fresh
python3 - "$WORK/r/scripts/idstack-ste-check" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "        if ';' in part:\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "        if '\\x00' in part:\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the checker misses a semicolon" python3 "$WORK/r/test/test-ste-check.py"

# 43c. The description limit drifts from 25 to 26 words -> test-ste-check must fail.
fresh
sed -i.bak 's/^DESCRIPTIVE_MAX = 25$/DESCRIPTIVE_MAX = 26/' "$WORK/r/scripts/idstack-ste-check"
expect_fail "the checker accepts a 26-word description" python3 "$WORK/r/test/test-ste-check.py"

# 43d. The checker loses its no-text guard -> test-ste-check must fail.
# An empty input must give exit 2, not "no problems".
fresh
python3 - "$WORK/r/scripts/idstack-ste-check" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    if not files or (read and not units):\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    if False:\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the checker accepts input that has no text" python3 "$WORK/r/test/test-ste-check.py"

# 43e. The checker stops reporting an inline element that has no end tag -> test-ste-check
# must fail. The text in that element is not examined, so a silent recovery lets it pass.
fresh
python3 - "$WORK/r/scripts/idstack-ste-check" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "            self.problems.append(Problem(self.skip_line, 'html', "
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "            (lambda *a: None)(Problem(self.skip_line, 'html', ", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the checker misses an inline element that has no end tag" python3 "$WORK/r/test/test-ste-check.py"

# 48a-48c. The writing standard reaches a report only through the skill steps and
# the report template. A skill without the check step ships text that no check
# has seen, and a bad template label goes into every report.
# 48a. A skill loses its writing standard check step -> smoke-test must fail.
# learn has one check step only, so removing it leaves no other call to match.
fresh
python3 - "$WORK/r/skills/learn/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ('**Writing standard check.** Run this command on the export file. This check only shows '
       'problems. Do not change the learnings in the export. Other sessions wrote them, many '
       'before the writing standard.\n\n'
       '```bash\n{{IDSTACK_RESOLVE}}\n'
       'if [ ! -x "$_IDSTACK/scripts/idstack-ste-check" ]; then echo "STE_CHECK_MISSING: $_IDSTACK"; '
       'elif ! command -v python3 >/dev/null 2>&1; then echo "STE_CHECK_UNAVAILABLE"; '
       'else "$_IDSTACK/scripts/idstack-ste-check" ".idstack/learnings-export.md"; fi\n```\n\n'
       'If the output is `STE_CHECK_UNAVAILABLE` or starts with `STE_CHECK_MISSING:`, do step 5 or step 6 '
       'of "How to use the standard" in the preamble. '
       'If the checker shows problems, show them to the user. Do not change the export file.\n\n')
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "a skill drops its writing standard check" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 48b. The report template labels a recommendation "Consider" again -> smoke-test
# must fail. The template is not spliced into a skill, so no regen.
fresh
python3 - "$WORK/r/templates/report.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "**Recommendation:** {{suggestion}}\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "**Consider:** {{suggestion}}\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the report template labels a recommendation Consider" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 48c. course-builder loses its course-content check step but keeps the report check ->
# smoke-test must fail. A guard that only asks "is the call present" passes here.
fresh
python3 - "$WORK/r/skills/course-builder/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ('```bash\n{{IDSTACK_RESOLVE}}\n'
       'if [ ! -x "$_IDSTACK/scripts/idstack-ste-check" ]; then echo "STE_CHECK_MISSING: $_IDSTACK"; '
       'elif ! command -v python3 >/dev/null 2>&1; then echo "STE_CHECK_UNAVAILABLE"; '
       'else "$_IDSTACK/scripts/idstack-ste-check" ".idstack/course-content"; fi\n```\n')
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "course-builder drops its course-content check step" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 49a. The two learning_preferences_note copies drift apart -> smoke-test must fail.
# The schema default and the needs-analysis step carry the same fixed STE sentence.
# Changing one copy without the other makes the manifest and the skill disagree.
fresh
python3 - "$WORK/r/skills/needs-analysis/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "because the evidence does\nnot support them."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "because the evidence does\nnot support it.", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "the learning_preferences_note copies drift apart" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 44a-44c. The CLI text checks. setup, doctor and status print text that a person
# reads. Each case puts back one non-STE message that no older pin matches, so
# only the writing-standard check of the suite can catch it.
# 44a. A semicolon returns to a doctor PROBLEM explanation -> test-doctor must fail.
fresh
python3 - "$WORK/r/scripts/idstack-doctor" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = 'echo "  Claude Code installs plugins through a marketplace manifest."'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, 'echo "  Claude Code installs plugins through a marketplace manifest;"', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "a semicolon in a doctor PROBLEM explanation" "$WORK/r/test/test-doctor.sh"

# 44b. "should" returns to the --readiness text -> test-status must fail.
# course-export reads this output. No pin matches the empty-state line, so only
# the --readiness text check sees it.
fresh
python3 - "$WORK/r/scripts/idstack-status" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = 'echo "No timeline data. Run the pipeline skills first."'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, 'echo "No timeline data. You should run the pipeline skills first."', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "a word-list word in the --readiness text" "$WORK/r/test/test-status.sh"

# 44c. A contraction returns to the closing text of setup -> test-setup must fail.
fresh
python3 - "$WORK/r/setup" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = 'echo "  Claude Code reads plugins only when a session starts."'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, 'echo "  Claude Code doesn\'t read plugins until a session starts."', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "a contraction in the setup closing text" "$WORK/r/test/test-setup.sh" "$WORK/r"

# 47a-47b. The extension's model prompts carry the preamble's ASD-STE100 rules.
# gen-skills writes extension/shared/ste-rules.js from the ste-core block, and
# test-ste-rules.mjs checks that both prompts carry it.
# 47a. A hand edit makes the generated copy drift by one word -> smoke-test must
# fail on the stale file.
fresh
python3 - "$WORK/r/extension/shared/ste-rules.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '| "utilize" | "use" | |'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '| "utilize" | "employ" | |', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the extension copy of the STE rules drifts" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 47b. The course prompt drops the STE rules -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/shared/prompts.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = 'revised assessment scaffolding."\n  }\n}\n\n${WRITING_STANDARD}`;'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, 'revised assessment scaffolding."\n  }\n}`;', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "course prompt drops the STE rules" "$WORK/r/test/test-extension.sh"

# 46a-46d. The extension's fixed text obeys ASD-STE100. smoke-test sends the printed
# extension output and the side-panel page through scripts/idstack-ste-check. Only the
# STE checks catch 46a and 46b: every other suite still passes.
# 46a. The Markdown export labels a recommendation in non-STE text again -> smoke-test must fail.
fresh
python3 - "$WORK/r/extension/shared/dossier-compiler.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "      md += `- **Recommendation:** ${oneLine(f.recommendation || '')}\\n\\n`;\n    });"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "      md += `- **Actionable Recommendation:** ${oneLine(f.recommendation || '')}; consider it before you publish.\\n\\n`;\n    });", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the Markdown export writes non-STE text" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 46b. The side-panel privacy note says "may" again -> smoke-test must fail.
fresh
python3 - "$WORK/r/extension/sidepanel/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Google can use this content to improve its products."
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "Google may use this content to improve its products.", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the side-panel privacy note says may" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 46c. An STE rewording drops a refused page from the side-panel privacy note ->
# test-extension must fail. test-disclosures checks the extractor only for the pages
# that the note names, so without its name check the dropped page passes silently.
fresh
python3 - "$WORK/r/extension/sidepanel/index.html" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "Gradebook, SpeedGrader, People"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "Gradebook, People", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the privacy note drops SpeedGrader" "$WORK/r/test/test-extension.sh"

# 46d. A side-panel loader step that no test runs gets non-STE text again ->
# smoke-test must fail. The printer also prints the fixed string literals of the
# side panel and the service worker, so text on a path that it does not run is checked.
fresh
python3 - "$WORK/r/extension/sidepanel/sidepanel.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "'idstack reads the assignments...'"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "'Fetching assignments; please wait...'", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "a side-panel loader step writes non-STE text" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 50. The rendered landing test stops watching for a Chrome that stops at startup ->
# smoke-test must fail. Then that Chrome costs the full startup wait and the error
# does not give its exit code. Two CI failures left no clue in this way.
fresh
python3 - "$WORK/r/test/test-rendered-landing.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    chrome.on('exit', (code, signal) => {\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    chrome.on('no-such-event', (code, signal) => {\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the rendered landing test ignores a Chrome that stops at startup" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 51a-51c. Claude Code writes the plugin root into skill text only where it finds
# the exact token ${CLAUDE_PLUGIN_ROOT}. The Bash tool's shell does not have the
# variable. With a ":-" default the chain fell through to an old cache install that
# had no checker, and the check step said only that the check did not run.
# 51a. The chain gives the plugin root a ":-" default again -> smoke-test must
# fail. The snippet is the only copy, so every generated chain still matches it
# and only the substitution checks can see it.
fresh
python3 - "$WORK/r/templates/snippets/idstack-resolve.sh" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '"${CLAUDE_PLUGIN_ROOT}"'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '"${CLAUDE_PLUGIN_ROOT:-}"')
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "the resolve chain gives the plugin root a default again" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 51b. A hand-written chain comes back into the preamble's context-recovery
# block, as the "for _dir in" copy once drifted into a preamble block unseen ->
# smoke-test must fail.
fresh
python3 - "$WORK/r/templates/preamble.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '# Context recovery: timeline + learnings\n{{IDSTACK_RESOLVE}}\n'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '# Context recovery: timeline + learnings\n_IDSTACK=""\n'
  'for _dir in "${CLAUDE_PLUGIN_ROOT}" "${IDSTACK_HOME:-}"; do\n'
  '  if [ -n "$_dir" ] && [ -d "$_dir" ]; then _IDSTACK="${_dir%/}"; break; fi\n'
  'done\n')
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "a hand-written resolve chain returns to the preamble" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 51c. learn's check step folds a missing checker into the python3 token again ->
# smoke-test must fail. The step still calls the checker, so the count of check
# steps passes, and only the missing-checker run sees it.
fresh
python3 - "$WORK/r/skills/learn/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ('if [ ! -x "$_IDSTACK/scripts/idstack-ste-check" ]; then echo "STE_CHECK_MISSING: $_IDSTACK"; '
       'elif ! command -v python3 >/dev/null 2>&1; then echo "STE_CHECK_UNAVAILABLE"; '
       'else "$_IDSTACK/scripts/idstack-ste-check" ".idstack/learnings-export.md"; fi')
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, 'if [ -x "$_IDSTACK/scripts/idstack-ste-check" ] && command -v python3 >/dev/null 2>&1; '
                   'then "$_IDSTACK/scripts/idstack-ste-check" ".idstack/learnings-export.md"; '
                   'else echo "STE_CHECK_UNAVAILABLE"; fi', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "a check step folds a missing checker into the python3 token" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 52a-52b. needs-analysis and course-import write project_name, and they write the
# report before the manifest. A slug that comes from the manifest is empty on a
# first run, so the report goes to exports/untitled-course/ and each later skill
# writes to exports/<real-slug>/. Each skill has its own case, so a check that
# only reads the first skill cannot report GUARDED.
# 52a. needs-analysis reads the report slug from the manifest again -> smoke-test must fail.
fresh
python3 - "$WORK/r/skills/needs-analysis/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "IFS= read -r _PROJECT_NAME <<'IDSTACK_PROJECT_NAME'\n<project name>\nIDSTACK_PROJECT_NAME\n_SLUG="
new = '''_PROJECT_NAME=$(python3 -c "import json; print(json.load(open('.idstack/project.json')).get('project_name',''))" 2>/dev/null || echo "")\n_SLUG='''
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, new, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "needs-analysis reads the report slug from the manifest" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 52b. course-import reads the report slug from the manifest again -> smoke-test must fail.
fresh
python3 - "$WORK/r/skills/course-import/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "IFS= read -r _PROJECT_NAME <<'IDSTACK_PROJECT_NAME'\n<project name>\nIDSTACK_PROJECT_NAME\n_SLUG="
new = '''_PROJECT_NAME=$(python3 -c "import json; print(json.load(open('.idstack/project.json')).get('project_name',''))" 2>/dev/null || echo "")\n_SLUG='''
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, new, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "course-import reads the report slug from the manifest" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 53a-53c. Skills cite evidence as "[Code-N] [Tn]" and the reports copy the
# citations. Four skills cited the two Sweller papers ([CogLoad-4], [CogLoad-19])
# as T1, but references.md files both as T5. check-citation-tiers.py reads each
# tier from references.md; each case puts back one wrong form.
# 53a. needs-analysis cites [CogLoad-19] as T1 again -> smoke-test must fail.
fresh
python3 - "$WORK/r/skills/needs-analysis/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "(expertise reversal effect) [CogLoad-19] [T5].\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "(expertise reversal effect) [CogLoad-19] [T1].\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "needs-analysis cites [CogLoad-19] as T1" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 53b. A group of codes with one tier claims T1 for two T5 papers -> smoke-test
# must fail. Each code in the group must be at the tier of the group.
fresh
python3 - "$WORK/r/skills/course-builder/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "**Novice learners** [CogLoad-4] [CogLoad-19] [T5]:\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "**Novice learners** [CogLoad-4] [CogLoad-19] [T1]:\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "course-builder cites a group of T5 papers as T1" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 53c. Two codes are followed by two tiers in the wrong order again -> smoke-test
# must fail. The checker refuses this form, because the order of the tiers does
# not show which tier belongs to which code.
fresh
python3 - "$WORK/r/skills/course-builder/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "**Segmenting and spacing** [Multimedia-6] [T5] [CogLoad-6] [T2]:\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "**Segmenting and spacing** [Multimedia-6] [CogLoad-6] [T2] [T5]:\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "course-builder gives two codes two tiers in one group" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 54a-54d. Small defects that the review of the follow-up fixes found.
# 54a. needs-analysis only warns about an unreplaced course title again -> smoke-test
# must fail. A warning alone left an empty exports/project-name/ folder.
fresh
python3 - "$WORK/r/skills/needs-analysis/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ('[ "$_SLUG" = "project-name" ] && { echo "PROJECT_NAME_NOT_SET: replace <project name> '
       'with the course title and run this command again."; exit 1; }\n')
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '[ "$_SLUG" = "project-name" ] && echo "PROJECT_NAME_NOT_SET: replace <project name> '
                   'with the course title and run this command again."\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "needs-analysis makes a folder for an unreplaced course title" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 54b. course-import only warns about an unreplaced course title again -> smoke-test
# must fail. Each skill has its own case, as in 52a-52b.
fresh
python3 - "$WORK/r/skills/course-import/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ('[ "$_SLUG" = "project-name" ] && { echo "PROJECT_NAME_NOT_SET: replace <project name> '
       'with the course title and run this command again."; exit 1; }\n')
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '[ "$_SLUG" = "project-name" ] && echo "PROJECT_NAME_NOT_SET: replace <project name> '
                   'with the course title and run this command again."\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "course-import makes a folder for an unreplaced course title" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 54c. The citation-tier parser matches only codes in one line with spaces between
# them again -> test-citation-tiers must fail. Then a code before a comma, or a
# citation that a line break splits, gets no check. The parser is in
# scripts/lib/citations.py, which the checker and scripts/idstack-report-section share.
fresh
python3 - "$WORK/r/scripts/lib/citations.py" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = 'SEP = r"[^\\S\\n]*(?:,[^\\S\\n]*)?(?:\\n[^\\S\\n]*)?"\n'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, 'SEP = r"[^\\S\\n]*"\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the citation-tier checker misses commas and line breaks" python3 "$WORK/r/test/test-citation-tiers.py"

# 54d. The rendered landing test reports a stopped Chrome before stderr closes again ->
# smoke-test must fail. Then output that Chrome's helpers write after the main
# process exits is lost from the message.
fresh
python3 - "$WORK/r/test/test-rendered-landing.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "      if (chrome.stderr.readableEnded) return fail();\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "      return fail();\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the rendered landing test loses output that Chrome writes after it exits" "$WORK/r/test/smoke-test.sh" "$WORK/r"


# 63a-63f. Skill shell that breaks only in Claude Code's Bash tool (zsh, BSD
# tools, a new shell for each call) comes back -> smoke-test must fail. Each
# case puts back one form that the v3.7.0.1 fixes removed.
shell_mutation "GNU-only head -n -1 returns to the Canvas push" \
  skills/course-export/SKILL.md.tmpl "BODY=\$(printf '%s\\n' \"\$RESPONSE\" | sed '\$d')" 'BODY=$(printf '"'"'%s\n'"'"' "$RESPONSE" | head -n -1)'
shell_mutation "the SCO loop word-splits an unquoted variable again" \
  skills/course-import/SKILL.md.tmpl "printf '%s\\n' \"\$SCO_HREFS\" | while IFS= read -r sco_href; do" 'for sco_href in $SCO_HREFS; do'
# A cartridge symlink can make the manifest read print any local file. Guarded
# only where unzip restores symlinks (Info-ZIP on Linux, as in the CI job).
shell_mutation "course-import keeps the symlinks in an extracted cartridge" \
  skills/course-import/SKILL.md.tmpl 'find "$IMPORT_DIR" -type l -delete' 'true'
shell_mutation "course-quality-review lists files with bare globs again" \
  skills/course-quality-review/SKILL.md.tmpl "_FILES=\$(find . -maxdepth 1" 'ls -la *.md *.docx 2>/dev/null; _FILES=$(find . -maxdepth 1'
shell_mutation "the manifest-merge example writes a /tmp payload again" \
  templates/manifest-schema.md "--payload - <<'PAYLOAD'" "--payload /tmp/payload.json <<'PAYLOAD'"
shell_mutation "a Canvas block forgets to load canvas.env" \
  skills/course-import/SKILL.md.tmpl ". ./.idstack/canvas.env || { echo \"CANVAS_ENV_MISSING\"; exit 1; }
printf 'header = \"Authorization: Bearer %s\"" "printf 'header = \"Authorization: Bearer %s\""
shell_mutation "a report block stops printing the plugin template path" \
  skills/needs-analysis/SKILL.md.tmpl 'echo "Report template: $_IDSTACK/templates/report.md.tmpl"
' ''


# 64a-64c. Claude-Code-only guards (v3.8.0.0) -> smoke-test must fail.
shell_mutation "an untagged support claim for another agent enters the README" \
  README.md '**Requirements:** [Claude Code](https://claude.ai/code)' '**Requirements:** [Claude Code](https://claude.ai/code) or Antigravity'  # IDSTACK_CLI_LEAK_ALLOW
shell_mutation "a skill description names a bare /skill again" \
  skills/needs-analysis/SKILL.md.tmpl '/idstack:learning-objectives, /idstack:course-quality-review' '/learning-objectives, /idstack:course-quality-review'
shell_mutation "a skill description loses its Use-when trigger" \
  skills/red-team/SKILL.md.tmpl 'Use when asked to' 'It works when asked to'

# 55a-55c. The manifest write path. A standalone skill run has no manifest, and
# a merge without one exits 4, so the run's results are never saved.
# 55a. course-builder's merge call loses --create again, as when it ran a bare
# migrate that made nothing -> smoke-test must fail.
fresh
python3 - "$WORK/r/skills/course-builder/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = 'idstack-manifest-merge" --create --section course_content'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, 'idstack-manifest-merge" --section course_content', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "a skill merges without --create again" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 55b. The merge tool ignores --create -> test-manifest-merge must fail.
fresh
python3 - "$WORK/r/scripts/idstack-manifest-merge" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '    if args.create and not os.path.isfile(args.manifest):\n'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '    if False:\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the merge tool ignores --create" "$WORK/r/test/test-manifest-merge.sh"

# 55c. The merge tool makes the manifest before it checks the payloads -> the
# test-manifest-merge suite must fail. A bad payload then leaves a seeded
# manifest behind.
fresh
python3 - "$WORK/r/scripts/idstack-manifest-merge" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '    payloads = [load_payload(path) for path in args.payload]\n\n'
new_pos = '    manifest = load_manifest(args.manifest)\n'
assert s.count(old) == 1 and s.count(new_pos) == 1, 'anchor count'
s = s.replace(old, '', 1)
s = s.replace(new_pos, '    payloads = [load_payload(path) for path in args.payload]\n' + new_pos, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the merge tool makes the manifest before it checks the payloads" "$WORK/r/test/test-manifest-merge.sh"

# 56a-56b. The course slug. Skills and the dashboard each read project_name
# with their own code once, and the copies disagreed on the fallback.
# 56a. A skill reads project_name with inline Python again -> smoke-test must fail.
fresh
python3 - "$WORK/r/skills/red-team/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '_SLUG=$("$_IDSTACK/scripts/idstack-slugify" --from-manifest 2>/dev/null || echo "untitled-course")'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '_PROJECT_NAME=$(python3 -c "import json; print(json.load(open(\'.idstack/project.json\')).get(\'project_name\',\'\'))")\n'
  '_SLUG=$("$_IDSTACK/scripts/idstack-slugify" "$_PROJECT_NAME" 2>/dev/null || echo "untitled-course")', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "a skill reads project_name with inline Python again" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 56b. slugify --from-manifest drops the needs_analysis.project_name fallback,
# so skills and the dashboard disagree again -> smoke-test must fail.
fresh
python3 - "$WORK/r/scripts/idstack-slugify" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = ' or (d.get("needs_analysis") or {}).get("project_name")'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "slugify --from-manifest drops the needs_analysis fallback" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 57. learnings promote splices the global path into its python source again,
# so a quote in $HOME is a syntax error -> integration-test must fail.
fresh
python3 - "$WORK/r/scripts/idstack-learnings" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = 'GLOBAL = os.environ["GLOBAL"]'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, "GLOBAL = '$GLOBAL'", 1)
old = "python3 - \"$@\" <<'PY'"
assert s.count(old) == 1, 'heredoc anchor count %d' % s.count(old)
s = s.replace(old, 'python3 - "$@" <<PY', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "learnings promote splices \$HOME into its python source" "$WORK/r/test/integration-test.sh"

# 58. migrate falls back to cat without python3 again: it prints the manifest
# unmigrated and exits 0 -> integration-test must fail.
fresh
python3 - "$WORK/r/scripts/idstack-migrate" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = 'command -v python3 &>/dev/null || { echo "idstack-migrate: python3 is necessary" >&2; exit 3; }\n'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '', 1)
old = '[ -f "$MANIFEST" ] || exit 0\n'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, old + 'command -v python3 &>/dev/null || { cat "$MANIFEST"; exit 0; }\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "migrate prints the unmigrated manifest without python3" "$WORK/r/test/integration-test.sh"

# 59. the service worker stops deleting the audit history that extension 1.2.0
# and earlier kept -> test-extension must fail. Without it, PRIVACY.md's "keeps
# no audit history" is false for every upgraded install.
fresh
python3 - "$WORK/r/extension/background/service-worker.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    chrome.storage.local.remove('auditHistory').catch((err) => console.error(err));\n"
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "an update keeps the old audit history" "$WORK/r/test/test-extension.sh"

# 60. learnings delete stops copying the file mode onto the tempfile and widens
# it instead, so a mode-600 log comes back 644 -> integration-test must fail.
# PR #35 shipped exactly this.
fresh
python3 - "$WORK/r/scripts/idstack-learnings" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '        shutil.copymode(real, tmp_path)\n'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '        os.chmod(tmp_path, 0o644)\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "learnings delete drops the file mode" "$WORK/r/test/integration-test.sh"

# 61a. doctor --quick checks for the macOS stub before the python3 version ->
# test-doctor must fail. A python.org python3 on a Mac with no Command Line
# Tools would then be told to install the developer tools every time.
fresh
python3 - "$WORK/r/scripts/idstack-doctor" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '  if command -v python3 >/dev/null 2>&1 && python3 -c'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '  if [ "$(uname -s 2>/dev/null)" = "Darwin" ] && ! xcode-select -p >/dev/null 2>&1; then echo "PYTHON_STUB"; exit 1; fi\n' + old, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "doctor --quick reports the stub before it tries python3" "$WORK/r/test/test-doctor.sh"

# 61b. doctor --quick stops telling the stub apart from an old python3 ->
# test-doctor must fail.
fresh
python3 - "$WORK/r/scripts/idstack-doctor" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = '    echo "PYTHON_STUB"\n'
assert s.count(old) == 1, 'anchor count %d' % s.count(old)
s = s.replace(old, '    echo "PYTHON_OLD"\n', 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "doctor --quick no longer reports the macOS stub" "$WORK/r/test/test-doctor.sh"

# 61c. A report block stops printing its relative report path -> smoke-test
# must fail. The desktop user then has no link to click.
shell_mutation "a report block stops printing its relative report path" \
  skills/learning-objectives/SKILL.md.tmpl 'echo "Report path: $_REPORT_PATH"
' ''

# 61d. A closing message sends the user to a web browser again -> smoke-test
# must fail. That text names a relative path, and the model follows it over
# the preamble's Report Links rule.
shell_mutation "a closing message tells the user to open the report in a web browser" \
  skills/learning-objectives/SKILL.md.tmpl 'Click the link to open it.' 'Open it in a web browser.'

# 61e. /idstack:start stops refusing the home folder -> smoke-test must fail
# (through test-skill-shell-zsh). A desktop session starts in the home folder,
# and the next skill would write .idstack/ there.
shell_mutation "start no longer refuses the home folder" \
  skills/start/SKILL.md.tmpl '/|"$_HOME_DIR"|"$_HOME_DIR/Documents"' '/|"$_HOME_DIR/Documents"'

# 61f. /idstack:start's no-write rule outlives the handoff again -> smoke-test
# must fail. The child skill would then not save its manifest or report.
shell_mutation "start does not release its limits at the handoff" \
  skills/start/SKILL.md.tmpl 'When Step 4 starts a different skill with the Skill tool, the limits of this
skill stop.' ''

# 61g. A report block prints an absolute report link again -> smoke-test must
# fail. The full path had a space (Application Support), and the Claude desktop
# app did not make it a link.
shell_mutation "a report block prints an absolute report link again" \
  skills/learning-objectives/SKILL.md.tmpl 'echo "Report path: $_REPORT_PATH"
' 'echo "Report path: $_REPORT_PATH"
echo "Report link: $(pwd -P)/$_REPORT_PATH"
'

# 61h. The preamble's link example puts the path in angle brackets again ->
# smoke-test must fail. The model copies the example form.
shell_mutation "the Report Links example uses an angle-bracket link again" \
  templates/preamble.md '[.idstack/exports/bio-101/course-import.md](.idstack/exports/bio-101/course-import.md)' '[Open the report](</Users/x/Library/Application Support/c/.idstack/exports/bio-101/course-import.md>)'

# 61i. /idstack:start stops refusing a Claude app scratch workspace -> smoke-test
# must fail (through test-skill-shell-zsh). The desktop app can start a session
# in a temporary folder, and the next skill would write .idstack/ there.
shell_mutation "start no longer refuses a Claude app scratch workspace" \
  skills/start/SKILL.md.tmpl '  "$_HOME_DIR/Library/Application Support/Claude/scratch-workspaces/"*) echo "NOT_A_COURSE_FOLDER: $_HERE" ;;
' ''

# 62a-62n. The Step Review. Each report skill writes each step as a table, with a
# citation in each row except in the fact sections. scripts/idstack-report-section
# adds it to the report as a draft, the user reads it in the report file, and
# when the user approves it, `approve` removes the draft mark.
# 62a. The helper stops comparing a tier with evidence/references.md ->
# test-report-section must fail. A row could then claim T1 for a T5 paper.
fresh
python3 - "$WORK/r/scripts/lib/citations.py" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "            elif refs[code] != tier:\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "            elif False:\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the report helper skips the tier comparison" python3 "$WORK/r/test/test-report-section.py"

# 62b. The helper accepts a row with an empty Justification -> test-report-section
# must fail. Each row must tell why it is correct for the course.
fresh
python3 - "$WORK/r/scripts/idstack-report-section" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "            if not row[-2].strip(' -'):\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "            if False:\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "the report helper accepts an empty Justification" python3 "$WORK/r/test/test-report-section.py"

# 62c. append drops the footer when it replaces a section -> test-report-section
# must fail. A second Step Review of one section would delete the footer.
fresh
python3 - "$WORK/r/scripts/idstack-report-section" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "                sections[index] = (heading, section_lines)\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, old + "                footer = []\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "report append drops the footer on replace" python3 "$WORK/r/test/test-report-section.py"

# 62d. A skill loses one Step review line -> smoke-test must fail. That step
# then goes into the report with no approval.
shell_mutation "a skill loses one Step review line" \
  skills/learning-objectives/SKILL.md.tmpl '**Step review:** do the Step Review' 'Do the Step Review'

# 62e. course-quality-review writes the manifest before the report is finished
# -> smoke-test must fail. Its scores must come from the approved rows.
fresh
python3 - "$WORK/r/skills/course-quality-review/SKILL.md.tmpl" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "\n## Write Manifest\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "\n## Save the results\n", 1)
old = "\n## Report Sections\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "\n## Write Manifest\n\nSave the scores now.\n" + old, 1)
open(p, 'w', encoding='utf-8').write(s)
PY
regen
expect_fail "course-quality-review writes the manifest before the report" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 62f. The concise setting tells skills to skip citations again -> smoke-test
# must fail. Each Step Review row needs its citation at every verbosity.
shell_mutation "the preamble tells concise skills to skip citations again" \
  templates/preamble.md 'Keep explanations brief. Do not cite evidence in chat prose.
Always cite evidence in Step Review tables and in reports.' "Keep explanations brief. Skip evidence citations inline
(still follow evidence-based recommendations, just don't cite tier codes in output)."

# 62g. A skill init line loses its guard -> smoke-test must fail. An old
# install with no helper would then stop with "No such file" and no
# REPORT_SECTION_MISSING, so the skill could not use the fallback.
shell_mutation "a skill init line loses its REPORT_SECTION_MISSING guard" \
  skills/course-export/SKILL.md.tmpl 'if [ -x "$_IDSTACK/scripts/idstack-report-section" ] && command -v python3 >/dev/null 2>&1; then "$_IDSTACK/scripts/idstack-report-section" init "$_REPORT_PATH" --skill course-export --title "Course Export Report"; else echo "REPORT_SECTION_MISSING: $_IDSTACK"; fi' '"$_IDSTACK/scripts/idstack-report-section" init "$_REPORT_PATH" --skill course-export --title "Course Export Report"'

# 62h. approve does not remove the draft mark -> test-report-section must fail.
# The report would then show an approved section as a draft.
fresh
python3 - "$WORK/r/scripts/idstack-report-section" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    lines, _ = drop_marks(lines, DRAFT_LINE)\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "report approve keeps the draft mark" python3 "$WORK/r/test/test-report-section.py"

# 62i. finish accepts a draft section -> test-report-section must fail. A
# section that the user did not approve would go into a complete report.
fresh
python3 - "$WORK/r/scripts/idstack-report-section" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    if empty or drafts:\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "    if empty:\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "report finish accepts a draft section" python3 "$WORK/r/test/test-report-section.py"

# 62j. The preamble stops telling the model to keep the table out of the chat
# -> smoke-test must fail. The model then pastes each table into the chat.
shell_mutation "the preamble lets the model show the table in the chat" \
  templates/preamble.md 'Do not show the table in the chat. ' ''

# 62k. append deletes the draft file again -> test-report-section must fail.
# The draft must stay until approve: if the user asks for a change, the model
# edits the draft and appends it again.
fresh
python3 - "$WORK/r/scripts/idstack-report-section" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    write_atomic(report, render(head, sections, footer))\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, old + "    os.remove(draft)\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "report append deletes the draft file" python3 "$WORK/r/test/test-report-section.py"

# 62n. finish --stopped leaves the reserved placeholder -> test-report-section
# must fail. A skill that stopped early could then never finish a report that
# has a score section (accessibility-review, course-quality-review, red-team).
fresh
python3 - "$WORK/r/scripts/idstack-report-section" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "                lines[i] = STOPPED_TEXT\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "                pass\n", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "finish --stopped leaves the reserved placeholder" python3 "$WORK/r/test/test-report-section.py"

# 62o-62r. Import-mode detection and Mode 2 ILOs (#153, #154). After an import,
# assessment-design and course-builder start in audit or gap-fill mode, and
# assessment-design saves the ILOs that it classifies.
# 62o. assessment-design Mode 3 ignores the import's assessment count again
# -> smoke-test must fail. Audit mode then never started after an import (#153).
shell_mutation "assessment-design Mode 3 ignores the imported assessments" \
  skills/assessment-design/SKILL.md.tmpl '`import_metadata.items_imported.assessments` is more than 0 (the import found assessments), OR ' ''

# 62p. course-builder gap-fill ignores the import's module count again
# -> smoke-test must fail (#153).
shell_mutation "course-builder gap-fill ignores the imported modules" \
  skills/course-builder/SKILL.md.tmpl '`import_metadata.items_imported.modules` is more than 0 (the import found modules), or ' ''

# 62q. assessment-design Mode 2 stops saving its ILOs -> smoke-test must fail (#154).
shell_mutation "assessment-design Mode 2 stops saving its ILOs" \
  skills/assessment-design/SKILL.md.tmpl 'In Mode 2, also put each approved `## Learning objectives` row in' 'In Mode 2, the approved `## Learning objectives` rows go in'

# 62r. assessment-design Mode 3 stops asking for ILOs when the import found none
# -> smoke-test must fail. Mode 3 then audits against no objectives (#153).
shell_mutation "assessment-design Mode 3 audits with no ILOs" \
  skills/assessment-design/SKILL.md.tmpl 'If `learning_objectives.ilos` is empty (an import can find assessments but no objectives), first do the objectives step of Mode 2' 'Use the objectives in `learning_objectives.ilos`'

# 62m. The Step Review chat note loses its exact link line -> smoke-test must
# fail. The model then names the report as text, which is not a link in the app.
shell_mutation "the Step Review chat note loses its exact link line" \
  templates/preamble.md 'Read the draft in [<path>](<path>).' 'Read the draft in the report.'

# 62l. The Step Review question loses its option descriptions -> smoke-test must
# fail. AskUserQuestion refuses an option with no description, so every Step
# Review question failed in the app.
shell_mutation "the Step Review question loses its option descriptions" \
  templates/preamble.md '   - "Approve", with the description "Keep this section as it is."' '   - "Approve"'

# 65a. A red-team section with no critical count counts as 0 again -> test-status
# must fail. The export gate then said READY for an audit with no count.
fresh
python3 - "$WORK/r/scripts/idstack-status" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = "(red_team.get('findings_summary') or {}).get('critical')\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "(red_team.get('findings_summary') or {}).get('critical', 0)\n", 1)
open(p, 'w').write(s)
PY
expect_fail "red-team missing critical count passes the gate as 0" "$WORK/r/test/test-status.sh"

# 65b. The extension reads Classic Quizzes pages that show student answers again
# -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = r"|quizzes\/\d+\/(?:history|submissions|moderate|managed_quiz_data|submission_versions|submission_html)"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "quiz answer pages not blocked" "$WORK/r/test/test-extension.sh"

# 66a. Setup exits 0 with the banner when `claude` is missing -> test-setup must fail.
fresh
python3 - "$WORK/r/setup" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = '--scope $CLAUDE_SCOPE" >&2\n  exit 1\nfi'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '--scope $CLAUDE_SCOPE" >&2\nfi', 1)
open(p, 'w').write(s)
PY
expect_fail "setup exits 0 when claude is missing" "$WORK/r/test/test-setup.sh" "$WORK/r"

# 66b. Setup skips the python3 check -> test-setup must fail.
fresh
python3 - "$WORK/r/setup" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = '_py=$("$IDSTACK_DIR/scripts/idstack-doctor" --quick) ||'
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, '_py=$("$IDSTACK_DIR/scripts/idstack-doctor" --quick) || true ||', 1)
open(p, 'w').write(s)
PY
expect_fail "setup ignores a bad python3" "$WORK/r/test/test-setup.sh" "$WORK/r"

# 69a. The API key goes back to chrome.storage.sync -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/shared/storage.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "await area('local', 'set', settings);"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "await area('sync', 'set', settings);", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "API key saved in chrome.storage.sync" "$WORK/r/test/test-extension.sh"

# 69b. The migration leaves the old key in sync -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/shared/storage.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = "    await area('sync', 'remove', 'apiKey');\n"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "old API key not deleted from sync" "$WORK/r/test/test-extension.sh"

# 69c. Only the named pages under an assignment are refused again, so New Quizzes taking,
# observing and exports are read -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = r"(?!(?:edit|build)\/?(?:[?#]|$))[^/?#][^?#]*"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "(?:submissions|anonymous_submissions|moderate|moderation|reporting)", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "New Quizzes student pages not blocked" "$WORK/r/test/test-extension.sh"

# 69d. The New Quizzes host (quiz-lti) is read again -> test-extension must fail.
fresh
python3 - "$WORK/r/extension/content/extractor.js" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
old = r"(?:[^/?#]*quiz-lti|"
assert s.count(old) == 1, 'anchor not unique: %d' % s.count(old)
s = s.replace(old, "(?:", 1)
open(p, 'w', encoding='utf-8').write(s)
PY
expect_fail "New Quizzes host not blocked" "$WORK/r/test/test-extension.sh"

# 70a-70i. Script bugs (#173, #172, #171, #190, #178, #179). Each case puts
# back one defect -> the named suite must fail.
# 70a. A folder scan skips .markdown files again.
suite_mutation "ste-check skips .markdown files in a folder" \
  scripts/idstack-ste-check "'.md', '.markdown')" "'.md')" test-ste-check.py
# 70b. A completed review with a 0 score in the manifest has no reason again.
suite_mutation "readiness counts a 0 manifest score as a score" \
  scripts/idstack-status "quality_known = type(quality_score) is int and quality_score > 0" "quality_known = True" test-status.sh
# 70c. learnings log replaces a ts from the caller again.
suite_mutation "learnings log replaces the caller's ts" \
  scripts/idstack-learnings 'd.setdefault("ts", ts)' 'd["ts"] = ts' integration-test.sh
# 70d. migrate --init writes its seed at mode 0600 again.
suite_mutation "migrate --init seed ignores the umask" \
  scripts/idstack-migrate 'os.chmod(tmp, 0o666 & ~umask)' 'pass' test-manifest-merge.sh
# 70e. merge writes a manifest in the home folder again.
suite_mutation "merge writes in the home folder" \
  scripts/idstack-manifest-merge 'if manifest_in_home(args.manifest):' 'if False:' test-manifest-merge.sh
# 70f. migrate --init makes a manifest in the home folder again.
suite_mutation "migrate --init makes a manifest in the home folder" \
  scripts/idstack-migrate "sys.exit(0 if home and" "sys.exit(1 if home and" test-manifest-merge.sh
# 70g. The merge takes no lock again.
suite_mutation "merge takes no lock" \
  scripts/idstack-manifest-merge 'lock_exclusive(lock)  # held until the process exits' 'pass' test-manifest-merge.sh
# 70h. --expect-updated stops checking.
suite_mutation "--expect-updated does not check" \
  scripts/idstack-manifest-merge 'args.expect_updated is not None and manifest.get("updated") != args.expect_updated' 'False' test-manifest-merge.sh
# 70i. The draft goes back to the one scratch name for all skills.
suite_mutation "the report draft uses one scratch name for every skill" \
  templates/preamble.md ' .idstack/.report-section.<skill>.md;' ' .idstack/.report-section.md;' test-skill-shell-zsh.sh

# 68a-66m. Skill shell hardening (through test-skill-shell-zsh, which smoke-test runs).
# 68a. The .docx block parses a DOCTYPE again -> smoke-test must fail (#182).
shell_mutation "the .docx block parses a document with a DOCTYPE again" \
  skills/course-import/SKILL.md.tmpl 'b"<!DOCTYPE" in x or b"<!ENTITY" in x' 'b"<!XDOCTYPE" in x'

# 68b. A report block puts the model's --mode in a double-quoted string again (#183).
shell_mutation "a report block puts --mode in a quoted shell string again" \
  skills/course-quality-review/SKILL.md.tmpl '--mode "$_MODE" --reserve' '--mode "<mode>" --reserve'

# 68c. /idstack:start writes any experience level to the profile again (#183).
shell_mutation "start writes an experience level that it does not check" \
  skills/start/SKILL.md.tmpl 'case "$_LEVEL" in novice|intermediate|expert) ;; *) echo "LEVEL_BAD: $_LEVEL"; exit 1 ;; esac
' ''

# 68d. The Canvas assignment block accepts any points value again (#183).
shell_mutation "the Canvas assignment block accepts text as points" \
  skills/course-export/SKILL.md.tmpl "''|*[!0-9.]*) echo \"PUSH_VALUE_BAD: points" "''|NOPE) echo \"PUSH_VALUE_BAD: points"

# 68e. The Canvas module block accepts any position again (#183).
shell_mutation "the Canvas module block accepts text as the position" \
  skills/course-export/SKILL.md.tmpl "''|*[!0-9]*) echo \"PUSH_VALUE_BAD: position" "''|NOPE) echo \"PUSH_VALUE_BAD: position"

# 68f. A Canvas push call has no time limit again (#180).
shell_mutation "a Canvas push call has no --max-time again" \
  skills/course-export/SKILL.md.tmpl 'curl -q -K - -s -g --max-time 60 -w "\n%{http_code}" "$@"' 'curl -q -K - -s -g -w "\n%{http_code}" "$@"'

# 68g. A Canvas push call goes on after an HTTP error again (#180).
shell_mutation "a Canvas push call goes on after a non-2xx code" \
  skills/course-export/SKILL.md.tmpl '    0:2??) ;;
' '    0:*) ;;
'

# 68h. A Canvas push call that times out gets no plain message again (#180).
shell_mutation "a Canvas push timeout has no plain message" \
  skills/course-export/SKILL.md.tmpl '    28:*) echo "PUSH_FAILED: $_WHAT: Canvas did not answer in 60 seconds"; rm -rf .idstack/canvas-push; exit 1 ;;
' ''

# 68i. The Canvas module block makes a new module on a re-run again (#180).
shell_mutation "the Canvas module block does not look for an existing module" \
  skills/course-export/SKILL.md.tmpl 'if [ -n "$_FOUND" ]; then
  MODULE_ID=$_FOUND;' 'if false; then
  MODULE_ID=$_FOUND;'

# 68j. The Canvas page block adds a second module item on a re-run again (#180).
shell_mutation "the Canvas page block does not look for an existing module item" \
  skills/course-export/SKILL.md.tmpl 'if [ -n "$_FOUND" ]; then
  echo "ITEM_EXISTS: $_NAME"' 'if false; then
  echo "ITEM_EXISTS: $_NAME"'

# 68k. assessment-design stops passing the manifest stamp to the merge (#179).
shell_mutation "assessment-design does not pass --expect-updated to the merge" \
  skills/assessment-design/SKILL.md.tmpl '--create "$@" \' '--create \'

# 68l. course-import stops passing the manifest stamp to the merge (#179).
shell_mutation "course-import does not pass --expect-updated to the merge" \
  skills/course-import/SKILL.md.tmpl '--create "$@" --set' '--create --set'

# 71a. init stops keeping a finished report (#181) -> test-report-section must fail.
suite_mutation "report init does not keep a finished report" \
  scripts/idstack-report-section "if not any(line.strip() in (STATUS_LINE, STOPPED_STATUS_LINE) for line in earlier.split('\\n')):" 'if False:' test-report-section.py

# 71b. idstack-status takes an unknown argument as the dashboard again (#170) -> test-status must fail.
suite_mutation "idstack-status does not refuse an unknown argument" \
  scripts/idstack-status 'if [ -n "$BAD_ARG" ] || [' 'if false || [' test-status.sh

# 71c. idstack-doctor takes --help as an unknown argument again (#170) -> test-doctor must fail.
suite_mutation "idstack-doctor does not accept --help" \
  scripts/idstack-doctor '-h|--help) sed -n' '--xhelp) sed -n' test-doctor.sh

# 71d. idstack-learnings search ignores an unknown option again (#170) -> integration-test must fail.
suite_mutation "idstack-learnings search does not refuse an unknown option" \
  scripts/idstack-learnings '*) [ -n "$BAD_OPT" ] || BAD_OPT="$1"; shift ;;' '*) shift ;;' integration-test.sh

# 71e. idstack-doctor stops finding the Microsoft Store python3 shortcut (#185) -> test-doctor must fail.
suite_mutation "idstack-doctor does not find the Microsoft Store stub" \
  scripts/idstack-doctor '*/WindowsApps/*|*\\WindowsApps\\*) return 0 ;;' '*/NoSuchFolder/*) return 0 ;;' test-doctor.sh

# 71f. idstack-doctor does not know that it runs in the plugin cache (#186) -> test-doctor must fail.
suite_mutation "idstack-doctor does not know that it runs in the plugin cache" \
  scripts/idstack-doctor '*/plugins/cache/*) IN_PLUGIN_CACHE=1 ;;' '*/no-such-folder/*) IN_PLUGIN_CACHE=1 ;;' test-doctor.sh

# 71g. A python3 that does not run gives a second PROBLEM again (#201) -> test-doctor must fail.
suite_mutation "idstack-doctor prints a second PROBLEM for a python3 that does not run" \
  scripts/idstack-doctor 'if [ "$PY_OK" = 1 ]; then' 'if command -v python3 >/dev/null 2>&1; then' test-doctor.sh

# 71h. A project-scope install gets only the enable fix again (#201) -> test-doctor must fail.
suite_mutation "idstack-doctor gives only the enable fix for a project-scope install" \
  scripts/lib/plugin-status.sh 'match(l, /scope: (project|local)/)' 'match(l, /scope: (no-such-scope)/)' test-doctor.sh

# 71i. setup --help prints ./setup again (#201) -> test-setup must fail.
suite_mutation "setup --help prints ./setup" \
  setup 'echo "Command: $SETUP_CMD [--local]"' 'echo "Command: ./setup [--local]"' test-setup.sh

# 71j. A disabled user-scope entry next to a disabled project entry gets the one-folder fix again (#206) -> test-doctor must fail.
suite_mutation "idstack-doctor ignores a disabled user-scope entry" \
  scripts/lib/plugin-status.sh 'l ~ /scope: user/ { u = 1 }' 'l ~ /no-such-scope/ { u = 1 }' test-doctor.sh

# 71k. setup drops --local from its "run again" lines again (#206) -> test-setup must fail.
suite_mutation "setup drops --local from the run-again lines" \
  setup 'SETUP_CMD="$SETUP_CMD --local"' 'SETUP_CMD="$SETUP_CMD"' test-setup.sh

# 71l. setup prints the clone path in double quotes again (#206) -> test-setup must fail.
suite_mutation "setup prints the clone path without shell quoting" \
  setup "shell_quote() { printf \"'%s'\"" "shell_quote() { printf '\"%s\"' \"\$1\"; return; printf \"'%s'\"" test-setup.sh

# 71m. idstack-doctor prints the clone path in double quotes again (#206) -> test-doctor must fail.
suite_mutation "idstack-doctor prints the clone path without shell quoting" \
  scripts/idstack-doctor "marketplace add '\$(printf" "marketplace add \\\"\$IDSTACK_DIR\\\" '\$(printf" test-doctor.sh

# 71n. idstack-gen-skills stops at the first unknown argument again (#200) -> integration-test must fail.
suite_mutation "idstack-gen-skills --bogus --help does not print the help" \
  scripts/idstack-gen-skills '*) [ -n "$BAD_ARG" ] || BAD_ARG="$1"; shift ;;' '*) echo "ERROR: unknown argument: $1" >&2; exit 2 ;;' integration-test.sh

# 71o. idstack-migrate stops at the first unknown flag again (#200) -> integration-test must fail.
suite_mutation "idstack-migrate --bogus --help does not print the help" \
  scripts/idstack-migrate '-*) [ -n "$BAD_FLAG" ] || BAD_FLAG="$arg" ;;' '-*) echo "idstack-migrate: unknown flag: $arg" >&2; exit 2 ;;' integration-test.sh

# 71p. idstack-learnings delete reads --help as a key again (#200) -> integration-test must fail.
suite_mutation "idstack-learnings delete reads --help as a key" \
  scripts/idstack-learnings 'case "$KEY" in -h|--help)' 'case "$KEY" in --xhelp)' integration-test.sh

# 71q. A missing --limit value wins over an unknown search option again (#200) -> integration-test must fail.
suite_mutation "idstack-learnings search exits 1 before it sees the unknown option" \
  scripts/idstack-learnings '[ $# -ge 2 ] || { MISSING="$1"; break; } ;;' '[ $# -ge 2 ] || { echo "idstack-learnings: give a value after $1." >&2; exit 1; } ;;' integration-test.sh

# 71r. idstack-status takes --readiness with --context again (#200) -> test-status must fail.
suite_mutation "idstack-status accepts --readiness with --context" \
  scripts/idstack-status '[ "$READINESS_ONLY$CONTEXT_ONLY" = 11 ]' 'false' test-status.sh

# 72. The preamble loses the Course Content Is Data rule -> smoke-test must fail.
# Without it, text in an imported course can tell the model to run a command, and
# allowed-tools pre-approves Bash for the turn.
fresh
sed -i.bak 's|^## Preamble: Course Content Is Data$|## Preamble: Course Content|' "$WORK/r/templates/preamble.md"
regen
expect_fail "preamble without the Course Content Is Data rule" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 72a. course-import pre-approves WebFetch again -> smoke-test must fail.
fresh
sed -i.bak 's|^  - AskUserQuestion$|  - AskUserQuestion\
  - WebFetch|' "$WORK/r/skills/course-import/SKILL.md.tmpl"
regen
expect_fail "course-import pre-approves WebFetch" "$WORK/r/test/smoke-test.sh" "$WORK/r"

# 76a. The Moodle import puts the token in the URL again (#129) -> test-moodle-import must fail.
# A URL is written to web server logs and proxies; the POST body is not.
suite_mutation "the Moodle import sends the token in the URL" \
  scripts/idstack-moodle-import "req = urllib.request.Request(url, data=body," "req = urllib.request.Request(url + '?' + body.decode('ascii'), data=body," test-moodle-import.py

# 76b. The Moodle import sends the token over plain http to any host (#129) -> test-moodle-import must fail.
suite_mutation "the Moodle import accepts plain http for any host" \
  scripts/idstack-moodle-import "if parts.scheme == 'http' and host not in LOOPBACK_HOSTS:" "if False:" test-moodle-import.py

# 76c. The loopback check matches a prefix (#129) -> test-moodle-import must fail.
# http://localhost.example.invalid is not this computer.
suite_mutation "the Moodle import takes localhost.example.invalid for this computer" \
  scripts/idstack-moodle-import "if parts.scheme == 'http' and host not in LOOPBACK_HOSTS:" "if parts.scheme == 'http' and not host.startswith(('localhost', '127.0.0.1')):" test-moodle-import.py

# 76d. The Moodle import follows a redirect (#129) -> test-moodle-import must fail.
suite_mutation "the Moodle import follows redirects" \
  scripts/idstack-moodle-import "class NoRedirect(urllib.request.HTTPRedirectHandler):" "class NoRedirect(urllib.request.BaseHandler):" test-moodle-import.py

# 76e. The Moodle import copies the quiz password (#129) -> test-moodle-import must fail.
suite_mutation "the Moodle import copies the quiz password" \
  scripts/idstack-moodle-import "'has_overall_feedback': bool(q.get('hasfeedback'))})" "'has_overall_feedback': bool(q.get('hasfeedback')), 'password': q.get('password')})" test-moodle-import.py

# 76f. The grading call asks for active definitions only again (#129) -> test-moodle-import must fail.
# Moodle 4.5 then answers invalid_method_name when one assignment uses simple grading.
suite_mutation "the Moodle grading call sends activeonly=1" \
  scripts/idstack-moodle-import "('activeonly', '0')" "('activeonly', '1')" test-moodle-import.py

# 76g. A Moodle error in an HTTP 200 body is read as data (#129) -> test-moodle-import must fail.
suite_mutation "the Moodle import ignores an error in a 200 response" \
  scripts/idstack-moodle-import "    return isinstance(data, dict) and 'exception' in data" "    return False" test-moodle-import.py

# 76k. Plain http to this computer goes through a proxy again (#129) -> test-moodle-import must fail.
# The proxy would get the token as clear text.
suite_mutation "the Moodle import uses a proxy for plain http" \
  scripts/idstack-moodle-import "return urllib.request.build_opener(NoRedirect, urllib.request.ProxyHandler({}))" "return urllib.request.build_opener(NoRedirect)" test-moodle-import.py

# 76l. A response with only a warning is read as empty data again (#129) -> test-moodle-import must fail.
suite_mutation "the Moodle import drops the warnings of a response" \
  scripts/idstack-moodle-import "for w in (data.get('warnings') or []) if isinstance(data, dict) else []:" "for w in []:" test-moodle-import.py

# 76h. A course-import block reads .idstack/moodle.env in the shell (#129) -> smoke-test must fail.
shell_mutation "a course-import block sources moodle.env" \
  skills/course-import/SKILL.md.tmpl '"$_IDSTACK/scripts/idstack-moodle-import"' '. ./.idstack/moodle.env
"$_IDSTACK/scripts/idstack-moodle-import"'

# 76i. The Moodle settings block stops adding moodle.env to .gitignore (#129) -> smoke-test
# must fail (through test-skill-shell-zsh).
shell_mutation "the Moodle settings block does not git-ignore moodle.env" \
  skills/course-import/SKILL.md.tmpl "grep -qx 'moodle.env' .idstack/.gitignore 2>/dev/null || echo 'moodle.env' >> .idstack/.gitignore" 'true'

# 76j. A mode trigger loses moodle-api (#129) -> smoke-test must fail.
# needs-analysis would then run a Moodle import as a new course.
shell_mutation "needs-analysis mode trigger loses moodle-api" \
  skills/needs-analysis/SKILL.md.tmpl '`canvas-api`, `moodle-api`' '`canvas-api`'

# 73a. init keeps a report that a stopped skill finished again (#199) -> test-report-section must fail.
suite_mutation "report init keeps a stopped report" \
  scripts/idstack-report-section '(STATUS_LINE, STOPPED_STATUS_LINE) for line in earlier' '(STATUS_LINE,) for line in earlier' test-report-section.py

# 73b. A report directly in .idstack/exports/ keeps its copy inside the export tree again (#199).
suite_mutation "report init keeps an exports/ report inside the export tree" \
  scripts/idstack-report-section "            elif os.path.basename(folder) == 'exports' and os.path.basename(exports) == '.idstack':" "            elif False:" test-report-section.py

# 73g. A report.md in a course folder keeps its copy outside .idstack/ again (#199).
suite_mutation "report init keeps a course-folder report outside .idstack" \
  scripts/idstack-report-section "            elif os.path.isdir(os.path.join(folder, '.idstack')):" "            elif False:" test-report-section.py

# 73c. An earlier report that is not UTF-8 gives a traceback again (#199).
suite_mutation "report init gives a traceback for a report that is not UTF-8" \
  scripts/idstack-report-section '    except UnicodeDecodeError:' '    except ZeroDivisionError:' test-report-section.py

# 73d. check accepts a draft with the stopped status line again (#199).
suite_mutation "report check accepts the stopped status line" \
  scripts/idstack-report-section '(STATUS_LINE, STOPPED_STATUS_LINE, PLACEHOLDER, DRAFT_LINE)' '(STATUS_LINE, PLACEHOLDER, DRAFT_LINE)' test-report-section.py

# 73e. finish --stopped adds no stopped line to a report with no status line again (#199).
suite_mutation "report finish --stopped skips a report with no status line" \
  scripts/idstack-report-section '        if first is None:' '        if first is None and False:' test-report-section.py

# 73f. idstack-status shows a stopped report as a plain report again (#199) -> test-status must fail.
suite_mutation "idstack-status does not mark a stopped report" \
  scripts/idstack-status 'echo "  $f (stopped)"' 'echo "  $f"' test-status.sh

# 74a. The plugin-cache fix installs from a stale marketplace again (#205) -> test-doctor must fail.
suite_mutation "idstack-doctor does not update the marketplace before the install" \
  scripts/idstack-doctor 'echo "    claude plugin marketplace update idstack"' ':' test-doctor.sh
# 77a. The merge reads stdin in the ANSI code page again, as a Windows python3 does (#136).
suite_mutation "merge reads a cp1252 stdin as cp1252" \
  scripts/idstack-manifest-merge 'for _stream in (sys.stdin, sys.stdout):' 'for _stream in ():' test-manifest-merge.sh
# 77b. ste-check reads and writes a cp1252 pipe as cp1252 again (#136).
suite_mutation "ste-check reads a cp1252 pipe as cp1252" \
  scripts/idstack-ste-check 'for _stream in (sys.stdin, sys.stdout):' 'for _stream in ():' test-ste-check.py
# 77c. course-export lets a zipfile.py in the staging folder replace the zipfile module again (#136).
suite_mutation "course-export imports zipfile from the staging folder" \
  skills/course-export/SKILL.md.tmpl 'python3 -I -m zipfile -c ../course-export.imscc' 'python3 -m zipfile -c ../course-export.imscc' test-skill-shell-zsh.sh
# 77d. The Moodle import writes its JSON in the ANSI code page again, as a Windows python3 does (#136).
suite_mutation "moodle import writes a cp1252 stdout" \
  scripts/idstack-moodle-import "    sys.stdout.reconfigure(encoding='utf-8')" '    pass' test-moodle-import.py

# 75a. The preamble stops printing EXPORT_FORMAT (#130) -> test-skill-shell-zsh (through smoke-test) must fail.
shell_mutation "the preamble does not print EXPORT_FORMAT" \
  templates/preamble.md "        print('EXPORT_FORMAT:' + f)" "        pass"

# 75b. The preamble prints a preference value that is not in the list (#130).
shell_mutation "the preamble prints any export_format value" \
  templates/preamble.md "    if f in ('imscc', 'canvas', 'scorm'):" "    if f:"

# 75c. course-export ignores the preferences again (#130) -> smoke-test must fail.
shell_mutation "course-export does not read EXPORT_FORMAT" \
  skills/course-export/SKILL.md.tmpl "- \`EXPORT_FORMAT:imscc\`, \`EXPORT_FORMAT:canvas\` or \`EXPORT_FORMAT:scorm\`: put A, B" "- Put A, B"

# 75d. pipeline asks its first question with AUTO_ADVANCE:true again (#130) -> smoke-test must fail.
shell_mutation "pipeline does not read AUTO_ADVANCE" \
  skills/pipeline/SKILL.md.tmpl "If the preamble printed \`AUTO_ADVANCE:true\`, do not ask this question." "Ask this question."

# 80a. The Canvas dry run sends a write method again (#132) -> test-canvas-diff must fail.
suite_mutation "idstack-canvas-diff sends a non-GET request" \
  scripts/idstack-canvas-diff "argv = ['curl', '-q', '-K', '-', '-s'," "argv = ['curl', '-q', '-K', '-', '-X', 'PATCH', '-s'," test-canvas-diff.py

# 80b. The Canvas dry run puts the token in an argument (#132) -> test-canvas-diff must fail.
suite_mutation "idstack-canvas-diff puts the token in curl argv" \
  scripts/idstack-canvas-diff "'-w', '\\n%{http_code}', url]" "'-w', '\\n%{http_code}', '-H', 'Authorization: Bearer ' + token, url]" test-canvas-diff.py

# 80c. The Canvas dry run stops finding conflicts (#132) -> test-canvas-diff must fail.
suite_mutation "idstack-canvas-diff misses a change made in Canvas after the snapshot" \
  scripts/idstack-canvas-diff "if base_hash != sha(current):" "if False:" test-canvas-diff.py

# 80d. The Canvas dry run lets the proposal steer the URL (#132) -> test-canvas-diff must fail.
suite_mutation "idstack-canvas-diff accepts any canvas_id" \
  scripts/idstack-canvas-diff "if not re.fullmatch(KINDS[kind]['id_re'], canvas_id):" "if not canvas_id:" test-canvas-diff.py

# 80f. curl reads ~/.curlrc again, which can set a method or -L (#132) -> test-canvas-diff must fail.
suite_mutation "idstack-canvas-diff lets ~/.curlrc change the request" \
  scripts/idstack-canvas-diff "argv = ['curl', '-q', '-K'," "argv = ['curl', '-K'," test-canvas-diff.py

# 80g. diff no longer reads the course first, so a wrong course ID gives NOT FOUND rows (#132).
suite_mutation "idstack-canvas-diff takes a wrong course for an empty course" \
  scripts/idstack-canvas-diff "    check_course(settings)
    cache = {}" "    cache = {}" test-canvas-diff.py

# 80h. A list that answers 404 gives an empty baseline that looks complete again (#132).
suite_mutation "idstack-canvas-diff takes a list 404 for an empty list" \
  scripts/idstack-canvas-diff "    if not isinstance(items, list) or not all(" "    if items is None:
        return []
    if not isinstance(items, list) or not all(" test-canvas-diff.py

# 80i. A joined write flag in the curl argv (-dx=1 is a POST) is not seen again (#132).
suite_mutation "idstack-canvas-diff sends a joined -d flag" \
  scripts/idstack-canvas-diff "argv = ['curl', '-q', '-K', '-', '-s'," "argv = ['curl', '-q', '-K', '-', '-dx=1', '-s'," test-canvas-diff.py

# 80j. A bare URL in a Canvas title is a live link in the report again (#132).
suite_mutation "idstack-canvas-diff lets a bare URL become a link" \
  scripts/idstack-canvas-diff "    t = re.sub(r'(?i)(https?|ftp|mailto|www)([:.])'," "    t = t or re.sub(r'(?i)(https?|ftp|mailto|www)([:.])'," test-canvas-diff.py

# 80k. A copy of canvas.env (an editor backup) puts the token in the report again (#132).
suite_mutation "idstack-canvas-diff reads a copy of the token file" \
  scripts/idstack-canvas-diff "        if token in text:" "        if False:" test-canvas-diff.py

# 80l. A failed Canvas dry run leaves the report of an earlier run again (#132).
suite_mutation "idstack-canvas-diff keeps an old report after a failed run" \
  scripts/idstack-canvas-diff "    for old in glob.glob(os.path.join('.idstack', 'exports', '*', REPORT_NAME)):" "    for old in []:" test-canvas-diff.py

# 80m. The .idstack/ rule compares names again: a linked .idstack/ (any disk) or .IDSTACK (macOS) gets past it (#132).
suite_mutation "idstack-canvas-diff compares the .idstack folder by name" \
  scripts/idstack-canvas-diff "        if same(top, '.idstack') and" "        if inner[0] == '.idstack' and" test-canvas-diff.py

# 80n. The script imports a network module, so a request can go around curl again (#132).
suite_mutation "idstack-canvas-diff imports urllib.request" \
  scripts/idstack-canvas-diff "import urllib.parse
" "import urllib.parse
import urllib.request
" test-canvas-diff.py

# 81a. The home-profile rule compares real paths by name again: a .idstack linked
# to ~/.IDSTACK gets past it (#235). Only a case-insensitive disk (macOS) shows it.
_CI_DISK=$(mktemp -d) && mkdir "$_CI_DISK/a"
if [ -d "$_CI_DISK/A" ]; then
  suite_mutation "merge compares the home profile by name" \
    scripts/idstack-manifest-merge "        return os.path.samefile(a, b)" "        return os.path.realpath(a) == os.path.realpath(b)" test-manifest-merge.sh
  suite_mutation "migrate --init compares the home profile by name" \
    scripts/idstack-migrate "        return os.path.samefile(a, b)" "        return os.path.realpath(a) == os.path.realpath(b)" test-manifest-merge.sh
else
  skip_case "merge and migrate --init compare the home profile by name" "the disk is case-sensitive"
fi
rm -rf "$_CI_DISK"

# 81b. A section that is not an object gives a python traceback again (#227).
suite_mutation "migrate prints a traceback for a list import_metadata" \
  scripts/idstack-migrate "except Exception as exc:
    print(f'idstack-migrate: cannot migrate the manifest" "except ZeroDivisionError as exc:
    print(f'idstack-migrate: cannot migrate the manifest" test-manifest-merge.sh

# 81c. A section or other block wrapper ends a numbered step again (#229).
suite_mutation "ste-check ends a numbered step at a section" \
  scripts/idstack-ste-check "        if tag in STEP_END_TAGS:" "        if tag in STEP_END_TAGS or tag == 'section':" test-ste-check.py

# 81d. The writing check pastes the path into a double-quoted string again (#233).
shell_mutation "the writing-check block pastes the path into a double-quoted string" \
  skills/needs-analysis/SKILL.md.tmpl 'idstack-ste-check" "$_STE_PATH"; fi' 'idstack-ste-check" "<path>"; fi'

# 81e. The Canvas settings take a URL with a user name again (#222).
shell_mutation "the course-import Canvas settings take a URL with a user name" \
  skills/course-import/SKILL.md.tmpl 'case "$_URL" in *\'"'"'*|*@*)' 'case "$_URL" in *\'"'"'*)'
# 81f. A course-import Canvas read has no time limit again (#224).
shell_mutation "a course-import Canvas read has no --max-time" \
  skills/course-import/SKILL.md.tmpl 'curl -q -K - -s -g --max-time 60 \
  "$CANVAS_BASE_URL/api/v1/courses/$CANVAS_COURSE_ID" | head -200' 'curl -q -K - -s -g \
  "$CANVAS_BASE_URL/api/v1/courses/$CANVAS_COURSE_ID" | head -200'
# 81g. A Canvas read lets ~/.curlrc in again: -q is not first (#222).
shell_mutation "a course-export Canvas call does not start with -q" \
  skills/course-export/SKILL.md.tmpl 'curl -q -K - -s -g --max-time 60 -w "\n%{http_code}" "$@"' 'curl -K - -s -g --max-time 60 -w "\n%{http_code}" "$@"'

echo ""
if [ "$ANCHORS_ONLY" = 1 ]; then
  echo "anchors ok: $anchored   STALE: $stale   skipped: $skip"
  [ "$stale" -eq 0 ]
else
  echo "guarded: $pass   NOT guarded: $fail   skipped: $skip"
  [ "$fail" -eq 0 ]
fi

