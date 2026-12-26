---
paths:
  - "skills/**"
  - "templates/**"
  - "docs/frameworks.md"
  - "CONTRIBUTING.md"
---

# Skills, templates and reports

## The skill list

16 skills total. The 8-skill linear pipeline is the canonical sequence; `/idstack:course-import` joins it when there's an existing course to start from, `/idstack:learn` is a cross-project memory utility that runs outside the pipeline, and `/idstack:start` is the first-run guide that checks the setup and starts the correct skill. Four companion skills run at any time, outside the pipeline: `/idstack:quick-check` (chat-only feedback on one item; writes no file), `/idstack:storyboard`, `/idstack:question-bank` and `/idstack:evaluation-plan`. The last three write one Markdown file with the Step Review and a timeline event. No companion skill writes a manifest section, so the manifest schema has no section for them. All invoked via `/idstack:<skill>`:

```
/idstack:pipeline (orchestrates the 8-skill linear chain, auto-skips completed)

/idstack:needs-analysis → learning-objectives → assessment-design → course-builder → course-quality-review → accessibility-review → red-team → course-export
                                    ↑
/idstack:course-import ─────────────┘

/idstack:learn (manage cross-project learnings)

/idstack:start (first-run guide: setup check, folder check, then hands off)

/idstack:quick-check, storyboard, question-bank, evaluation-plan (companion skills, any time)
```

`docs/frameworks.md` is the one map of skills to framework phases (ADDIE, backward design, SAM). The README table, `docs/idstack-guide.svg` (the README infographic, a hand-edited SVG), the `Framework phase:` line in each skill description and the phase table in `skills/start/SKILL.md.tmpl` follow it. Change them together.

Adding a skill: add a row to the one-page map in `docs/frameworks.md` (smoke-test fails without it), and update every hard-coded skill list and count. smoke-test catches some of them; `git grep -nE '(^|[^0-9])N skills'` finds the rest (`\b` does not work in `git grep -E` on macOS).

## The dual-output contract, in detail

After each step, `scripts/idstack-report-section` adds the output to the report at once as a draft section with a table (the "Step Review" in `templates/preamble.md`). The user reads the table in the report file, not in the chat. The chat keeps only a note of a maximum of three lines and the question. When the user approves the section, `approve` removes the draft mark. A stopped session keeps every section, and an unapproved one keeps its draft mark. The manifest is written after `finish` and holds only approved rows, and scores come from approved rows.

The Markdown report is what the instructional designer reads. The JSON is for the system. The two stay in sync: every finding in the report corresponds to a finding in the manifest's structured arrays.

`<course-slug>` is derived from the manifest's `project_name` via `scripts/idstack-slugify` (NFKD-fold, lowercase, kebab-case, ASCII-safe; empty input → `untitled-course`). All per-course artifacts — every per-skill Markdown report, the pipeline `index.md` dashboard, and LMS packages (`course-export.imscc`, `scorm-export.zip`) — live under the same `.idstack/exports/<course-slug>/` folder, so the deliverable is self-describing when zipped, emailed, or handed off.

`/idstack:pipeline` produces `.idstack/exports/<course-slug>/index.md` — the cross-cutting course dashboard, from the skeleton in `templates/index.md.tmpl`. It surfaces readiness scores, top issues that recur across multiple skills, evidence themes, links to every per-skill report, and where to start. Regenerated after each skill the pipeline completes, so a partial run still leaves a dashboard. Also regenerated before the pipeline stops when a skill cannot be invoked, and when the user picks "Regenerate the course dashboard" after all skills are complete. Picking "Exit" leaves the existing dashboard as it is.

Rules for writing the manifest:

- Validate JSON on read. If malformed, report and stop. Never silently overwrite.
- Own your section only. Read full manifest, modify only your skill's section, preserve everything else.
- Update the `updated` timestamp on every write.
- Use `scripts/idstack-manifest-merge` for the write path: it's section-scoped, atomic (tempfile + rename), preserves foreign sections, and rejects a section name that is not in the canonical schema in `templates/manifest-schema.md` (exit 3) and a payload that is not a JSON object (exit 1). It does not check the fields inside a section. It holds an exclusive lock (`.idstack/.manifest.lock`) from read to write, refuses a home-folder course (exit 9), and with `--expect-updated <ts>` refuses a manifest that changed after the skill read it (exit 8). If the merge fails, the skill shows the error and stops. It does not write `.idstack/project.json` with Write or Edit. The one exception is `/idstack:start`, which can repair the JSON syntax of a damaged manifest.
- Pass `--create` on every merge. A skill can run standalone, and without a manifest the merge exits 4 and the results are never saved. `--create` seeds a canonical manifest through `scripts/idstack-migrate --init` first; it never replaces one that exists.
- A skill that writes several sections (`needs-analysis`, `course-import`, `assessment-design`) passes one `--section`/`--payload` pair per section in a single call, so the write is atomic: if any payload is malformed, nothing is written. `--set project_name=<v>` writes the one top-level field a skill owns. For a section that another skill also writes, read it, add your fields, and pass the whole merged section.

Rules for writing the report:

- Follow the skeleton in `templates/report.md.tmpl` and the **content contract** in `templates/report-format.md` — observation → evidence → why-it-matters → recommendation, with severity (`critical|warning|info`) and evidence tier (`T1`–`T5`) on every finding. Write Markdown, not HTML: `## <Heading>` sections, pipe tables and plain-text citations (`[Domain-N] [TN]`). There is no stylesheet to copy.
- Build the report with the preamble's Step Review, never in one write. Run `init` in the report-prep block, `check` and `append` for each draft, `approve` when the user approves it, then `finish`. Never show the table in the chat or put a row in the question. A skill names the section and its columns and does not repeat the procedure.
- Every step table has `ID` first and `Justification | Evidence` last: one sentence and a citation from `evidence/references.md` per row. `check` refuses a code that is not there or has the wrong tier. Fact sections (Project context, Course information, Imported structure, Readiness, Export contents, Generated artifacts) have no Justification or Evidence.
- Findings are a table (`ID | Severity | What we saw | Recommendation | Justification | Evidence`). The helper writes the `### Finding` blocks from it. The skill does not.
- Write all report text in ASD-STE100, as the "Writing Standard (ASD-STE100)" section of `templates/preamble.md` tells. Write a recommendation as "idstack recommends that you …" or "You can …". Do not use "consider", "may", "should" or "suggest". idstack is a collaborator.
- Cite every recommendation. Findings without a `[Domain-N] [Tier]` citation belong in *Limitations* or *Notes*, not *Findings*.
- The report-prep block prints `Report path:`, relative to the course folder. The skill writes it to the manifest `report_path` and gives it to the user as a Markdown link, with the same path as the link text and no angle brackets (the "Report Links" section of `templates/preamble.md`). The slug is ASCII kebab-case, so the relative path has no spaces and the link opens in the Claude desktop app. `/idstack:pipeline` and `/idstack:start` print `Dashboard path:` for the dashboard in the same way. In a skill's quoted closing message, name the link as a `<…>` placeholder, as `<course-slug>` is: the model says quoted text word for word. Never write "Open it in a web browser"; smoke-test fails on it.
- In the desktop app a path in chat is a link only when it is relative to the session folder: a Markdown link (any link text) or a path in backticks. An absolute path and a bare path are plain text (tested in the app). The Step Review note writes the exact line `Read the draft in [<path>](<path>).`, with the path that `append` prints. Given only "the report link", the model wrote the report name as plain text.
- AskUserQuestion refuses an option with no description. Give every option a short description; never write a rule that removes them.

## SKILL.md.tmpl structure

Every skill template follows this pattern:

1. **YAML frontmatter** with `name`, `description`, and `allowed-tools` fields.
2. **`{{PREAMBLE}}`** placeholder (replaced by `templates/preamble.md` during generation)
3. **Workflow** (Markdown defining the conversational flow, decision trees, outputs)
4. **`{{MANIFEST_SCHEMA}}`** placeholder (replaced by `templates/manifest-schema.md`). Optional: only `needs-analysis` and `course-import` use it
5. **`{{IDSTACK_RESOLVE}}`** placeholder (replaced by `templates/snippets/idstack-resolve.sh`). Unlike the other two, this one appears many times per template — once at the top of every bash block that calls `$_IDSTACK/scripts/...`. Bash blocks run in separate shells, so `_IDSTACK` must be re-derived in each; the snippet is the single definition of that resolution order (`${CLAUDE_PLUGIN_ROOT}`, the folder two levels above `${CLAUDE_SKILL_DIR}`, `IDSTACK_HOME`, then the Claude Code marketplace cache). Claude Code writes the plugin path into skill text only where it finds the exact token `${CLAUDE_PLUGIN_ROOT}`, and the Bash tool's shell never has the variable, so never give it a `:-` default. The generator expands the placeholder in `templates/preamble.md` too and leaves the snippet's comment lines out, so the snippet is the only copy. `templates/manifest-schema.md` is also read raw, so it has no placeholder and no resolve lines. smoke-test fails on a hand-written chain in either file and on any `${CLAUDE_PLUGIN_ROOT:-` in templates or skills.
6. **Timeline logging** (logs session data to `.idstack/timeline.jsonl` on completion). Not in `learn`, `start` or `quick-check`: none of them writes a timeline event
7. **Writing standard check** — after each file that the skill writes for a person, a bash block runs `"$_IDSTACK/scripts/idstack-ste-check"` on that file. `test/smoke-test.sh` sets the number of check steps for each skill template, and fails on a different number. Update it when you add or remove a check step. A skill that starts a sub-agent puts a copy of the preamble's "Course Content Is Data" and "Writing Standard (ASD-STE100)" sections in the sub-agent prompt, because the sub-agent cannot see the preamble.

The shared preamble includes: interaction conventions (defines how skills use `AskUserQuestion`, `Agent`, and `Skill`), writing standard (the ASD-STE100 rules and word list), manifest check, preferences check, designer profile check, and context recovery (reads timeline + learnings for welcome-back messages and pipeline guidance).

## Testing a branch in the desktop app

Desktop sessions load idstack from the GitHub marketplace. To try a worktree, then switch back:

```bash
claude plugin marketplace remove idstack && ./setup    # point the install at this checkout
claude plugin uninstall idstack@idstack && claude plugin install idstack@idstack   # same VERSION keeps the old cache; reinstall copies the new files
# ...open a NEW session in a course folder (a running one keeps the skill it already loaded)...
claude plugin marketplace remove idstack && claude plugin marketplace add https://github.com/savvides/idstack.git && claude plugin install idstack@idstack
```
