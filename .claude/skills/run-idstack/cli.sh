#!/usr/bin/env bash
# Runs the scripts/ tools the way a skill does: manifest write, report draft, approve, finish,
# dashboard. Leaves the course folder for inspection; set COURSE to choose where.
set -euo pipefail
S="$(cd "$(dirname "$0")/../../.." && pwd -P)/scripts"
COURSE="${COURSE:-$(mktemp -d /tmp/idstack-course-XXXXXX)}"
# Some tools read or write ~/.idstack; keep the real one out of the run.
export HOME="$COURSE/home"
mkdir -p "$HOME" "$COURSE/.idstack"
cd "$COURSE"
run() { echo "\$ $(basename "$1") ${*:2}"; "$@"; }

echo '{"task_analysis":{"job_tasks":["Write a lab report"]}}' > payload.json
run "$S/idstack-manifest-merge" --create --section needs_analysis --payload payload.json --set project_name="Bio 101"
SLUG="$("$S/idstack-slugify" --from-manifest)"
REPORT=".idstack/exports/$SLUG/needs-analysis.md"
DRAFT=".idstack/.report-section.needs-analysis.md"

run "$S/idstack-report-section" init "$REPORT" --skill needs-analysis --title "Needs Analysis Report"
cat > "$DRAFT" <<'MD'
## Task analysis

| ID | Task | Priority | Justification | Evidence |
|----|------|----------|---------------|----------|
| T-1 | Write a lab report | High | Learners do this task each week. | [Needs-8] [T3] |
MD
run "$S/idstack-report-section" check "$DRAFT"
run "$S/idstack-report-section" append "$REPORT" "$DRAFT"
run "$S/idstack-report-section" approve "$REPORT" --draft "$DRAFT"
cat > "$DRAFT" <<'MD'
## Summary

The course teaches one task.

## Limitations

idstack did not read the videos.
MD
run "$S/idstack-report-section" append "$REPORT" "$DRAFT"
run "$S/idstack-report-section" approve "$REPORT" --draft "$DRAFT"
run "$S/idstack-report-section" finish "$REPORT"
run "$S/idstack-ste-check" "$REPORT"
run "$S/idstack-timeline-log" '{"skill":"needs-analysis","event":"completed"}'
run "$S/idstack-status"
echo "COURSE: $COURSE"
echo "REPORT: $COURSE/$REPORT"
