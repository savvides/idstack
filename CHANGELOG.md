# Changelog

## Unreleased

### Added

- **Each reference in `evidence/references.md` has a DOI.** A book has an ISBN, and a standard or an ERIC record has a URL. The identifier comes before the tier. A script can now find each paper and compare the entry with the publisher's record.
- **New references, from a search of each domain for what the skills need.** Each one has a DOI that Crossref has, and a second reviewer checked each one. Many are meta-analyses of learning styles (the matching hypothesis), feedback and multimedia design. Others are about active learning, discovery learning, online learning and captions. Domain 9 has its first T1 reference. The skills, the extension and the docs now cite them where they fit (#250).

- **The manifest preferences `export_format`, `preferred_lms` and `auto_advance_pipeline` have an effect (#130).** Before, `scripts/idstack-migrate` wrote them, but no skill read them. Now `/idstack:course-export` puts the preferred format or LMS first in its question, as "(Recommended)". With `auto_advance_pipeline: true`, `/idstack:pipeline` starts from the next skill and does not ask "Ready to continue". The preamble prints only the values that it knows, because the manifest is course data. Set the section with `scripts/idstack-manifest-merge --create --section preferences --payload <file>`.
- **A dry run for LMS sync: `scripts/idstack-canvas-diff` shows what a push to Canvas changes (#132).** `snapshot` records a hash of each page, assignment and course outcome right after an import. `diff <proposal>` compares the improved text (an ILO from the manifest, or a fixed page) with Canvas now, and writes `canvas-sync-dry-run.md` with a diff for each change. A text that someone changed in Canvas after the snapshot is marked `CONFLICT`. The script sends only GET requests, and a test fails if it gets a write call or puts the token in an argument. The design, the open questions and the write path (not built yet) are in `docs/lms-sync.md`.
- **CI runs idstack on Windows (#136).** A `windows-latest` job runs Git Bash with the native Windows python3, as Claude Code does on Windows. It checks that `scripts/idstack-doctor --quick` prints `OK` when Python is on PATH, and `PYTHON_WINSTUB` when the Microsoft Store shortcut is first on PATH. It also runs the unit suites that do not need POSIX file modes or symlinks. The suites skip their few checks that need them on Windows.
- **`/idstack:course-import` reads a course from Moodle through the Moodle web services (#129).** The fourth import option is now "LMS API (Canvas or Moodle)". The new Path F reads the sections and activities, the assignments with their rubrics and marking guides, the quizzes, forums, pages and course competencies. It only reads: it changes nothing in Moodle. The new script `scripts/idstack-moodle-import` does the calls. It sends the token only in the body of each POST request, never in a URL or a command line. It refuses plain http (except for a Moodle on this computer) and redirects. You paste the token into `.idstack/moodle.env`, not into the chat. A teacher can use the key for the Moodle mobile web service (Preferences → Security keys). That key cannot read rubrics and marking guides, and the report then says so. `test/test-moodle-import.py` runs the script against responses recorded from Moodle 4.5 in Docker. D2L and Blackboard are still to do.
- **A Moodle import starts the same modes as a Canvas import.** `/idstack:needs-analysis`, `/idstack:assessment-design` and `/idstack:course-builder` treat `import_metadata.source` `moodle-api` as they treat `canvas-api`. The manifest schema stays 1.4: `moodle-api` is a new value of an existing field.

### Changed

- **The skills agree with Claude Code 2.1 and Opus 5.6.** After Claude Code compacts a long conversation, a skill reads its own file again and continues from the last completed step. Before, only the start of the skill stayed, and the workflow steps were lost. The skills now wait for the completion message of a sub-agent that runs in the background. They no longer say that a sub-agent cannot start its own sub-agents. Most rules in capital letters are now normal sentences, some with the reason. The token rules have the same limits as before.
- **`CLAUDE.md` is shorter.** The details for skills, scripts, tests, evidence and releases are now in `.claude/rules/`. Claude Code loads each file only when it works on the related files.
- **You can type `/reload-plugins` after an install.** Claude Code then loads the skills in the open session. `./setup` and the README now tell this.
- **The Canvas API steps no longer run `.idstack/canvas.env` as a shell script (#260).** `/idstack:course-import` and `/idstack:course-export` call `scripts/idstack-canvas-api`, which reads the file as text. A course folder from another person can no longer run commands through that file. The token still goes to curl only on stdin. `setup` removes a token that has a space, a quotation mark or a shell character, and prints `CANVAS_TOKEN_BAD`. `scripts/idstack-canvas-diff` uses the same reader, so the two tools refuse the same tokens.
- **The buttons, the email field and the frameworks switch on idstack.org and in the Chrome extension have darker borders (#255).** The borders have a contrast of 3:1 or more (WCAG 1.4.11). Before, the contrast was approximately 1.6:1.
- **A meta-analysis of correlations is T3, not T1.** T1 is an RCT, or a meta-analysis of intervention studies with learning outcome measures. A meta-analysis that pools correlations or test data shows an association, not that a design change causes learning. Each tier table in the skills, the docs and the extension has this rule. [Assessment-4], [Assessment-23], [Needs-13], [Learner-21], [Evaluation-23], [Evaluation-24] and [Online-18] move from T1 to T3, and each citation of them changes.
- **[Access-5] is T5, not T3.** It is an edited book of practice, not a systematic review. **[Multimedia-20] is T1, not T2**, because the students were randomized.

- **idstack no longer needs `unzip` (#246, #248).** `/idstack:course-export` lists its packages with `python3 -m zipfile`, as its packaging does. `/idstack:course-import` extracts a cartridge or a SCORM package with `python3 -m zipfile`. Git Bash on Windows can have no `unzip`, and then these steps failed. Python makes no symlinks from the file, so the import no longer needs to delete them.
- **The code comments and `CLAUDE.md` no longer name Cowork (#160).** idstack supports Claude Code only. The tools stay in `scripts/`, because claude.ai refuses a plugin with a top-level `bin/` folder. The resolve snippet still tries `${CLAUDE_SKILL_DIR}`, because Claude Code writes that token too.

### Fixed

- **Skills no longer lose approved work.** A question bank or a storyboard with several groups keeps each group in the report. Before, each group replaced the group before it. "Add questions" and "Change the storyboard" now read the earlier file. When `/idstack:course-builder` adds a file to a course, the manifest keeps the files of the earlier runs.
- **`/idstack:course-import` can tell a Canvas error from an empty course.** `scripts/idstack-canvas-api get` now prints `HTTP: <code>` as its last line. Before, a 404 or a 429 looked like a course with no items.
- **`/idstack:pipeline` skips each completed skill, also after the starting point.** It also no longer gives the welcome-back message in each skill.
- **An accessibility report has no guessed `Met` rows.** The WCAG sub-agent now gives a status for each criterion that it examined. The other criteria go in Limitations.
- **A stopped export is marked as stopped.** `/idstack:course-export` used the normal finish command, so a failed export looked complete.
- **Instructions in the skills agree with each other.** Examples: no text permits a direct edit of the manifest, except the repair in `/idstack:start`. The alignment questions come before the sub-agents start. The red-team sub-agents get the course inputs and the evidence list.
- **The Chrome extension explains a Canvas request that fails (#261).** When Canvas redirects or the connection fails, the side panel tells you what occurred and what you can do. Before, it showed `Failed to fetch`.
- **`scripts/idstack-canvas-diff` can make the report folder name on Windows (#262).** It started a bash script from Python, which Windows cannot do. It now uses `scripts/lib/slugify.py`.
- **`scripts/idstack-status --context` and `scripts/idstack-learnings search` give the same learnings (#263).** The two now use `scripts/lib/learnings.py`. A line that is not a JSON object is not a learning. A byte that is not UTF-8 no longer makes `search` skip the full file.
- **Small text and border corrections (#264).** `docs/frameworks.md` says that the evidence for rapid prototyping is mixed. The border of a button on idstack.org and in the Chrome extension is clearly darker when you point at it.
- **The Chrome extension sends Canvas requests only to the course that it audits (#253).** A redirect or a next-page link to a different host or a different course stops the audit. Before, the extension followed it with the Canvas cookies of the user.
- **`idstack-report-section check` gives the correct line for a writing-standard problem (#259).** For example, a line with the time `10:30:` moved the problem to line 30. The check now runs in the same process (`scripts/lib/ste_check.py`).
- **Claims now agree with their cited papers.** An audit compared each claim in the skills, the extension, the README and the landing page with the paper that it cites. Claims that said more than the paper now say only what it shows. Claims with the wrong paper now cite the correct one. A claim that no paper supports is removed, or idstack now calls it a working threshold. Examples: the modality and redundancy rules now give the conditions where they apply, and the advice against learning styles now cites the meta-analyses (#250).

- **`evidence/references.md` agrees with the publishers' records.** Each entry was compared with Crossref or OpenAlex, and a second reviewer checked each difference. Some entries gave "et al." for two authors or left out an author. Others had wrong initials, a wrong title, a wrong year or a short journal name. These entries are correct now. No reference is retracted.
- **Five references are removed, and their numbers are not used again.** [CogLoad-17] is not in Crossref, ERIC or PubMed, or in the journal that it named. [ID-3], [ID-7], [Needs-6] and [Needs-10] come from publishers on a list of possibly predatory publishers. Each sentence that cited one cites a peer-reviewed reference now, or has no citation.

- **A timeline line with an unexpected shape no longer turns off context recovery.** A line in `.idstack/timeline.jsonl` that is JSON but not an object (for example `[1]` or `null`), or a completed review with `"dimensions": null`, stopped the reader in `scripts/idstack-status`. `--context` hides its errors, so each skill showed no welcome-back message and no next step, with no error. The dashboard showed "idstack cannot read the timeline", and the readiness table showed an error. The readers now skip such a line, and read a `dimensions` or `cross_domain` that is not an object as empty.
- **`scripts/idstack-migrate` holds the manifest lock while it migrates.** Before, a migration read the manifest, and a merge from a second session could write a section before the migration wrote the manifest again. The migration then removed that section. Now the migration holds `.manifest.lock` from its read to its write, as `scripts/idstack-manifest-merge` does. The two scripts get the lock code from `scripts/lib/manifest_lock.py`. A merge with `--create` tells the `idstack-migrate --init` that it starts that it holds the lock already. migrate also lists `.manifest.lock` in `.idstack/.gitignore`, as the merge does, so a course that runs only the companion skills does not show the lock file in `git status`. A test now fails in 30 seconds if `--create` waits for its own lock, and the `test` and `mutation` CI jobs have a time limit.
- **Skills read the manifest as UTF-8.** Before, four inline reads of `.idstack/project.json` used the encoding of the locale. If that encoding could not hold the course name, the read failed and the skill showed no error. The preamble then ignored `verbosity`, `export_format`, `preferred_lms` and `auto_advance_pipeline`. `/idstack:start` said that a valid manifest was not valid. `/idstack:course-import` and `/idstack:assessment-design` did not get the `updated` time, so the merge did not use `--expect-updated`.
- **`/idstack:course-import` and `/idstack:course-export` read pasted paths and ids with a quoted heredoc (#220).** Before, the import folder, the export folder, the Canvas module id and the Canvas outcome group id went into the shell text, so a value with `$( )` ran as a command. A module id or group id that is not a number now stops with `PUSH_VALUE_BAD` or `GROUP_ID_BAD` before curl starts.
- **`scripts/idstack-canvas-diff` does not send the token to a different host.** A Canvas URL with a user name, such as `https://canvas.example.edu@other.example`, is an `https://` address, and curl connects to the host after `@`. The script now stops with `CANVAS_URL_NOT_HTTPS` and sends no request.
- **`scripts/idstack-moodle-import` keeps the token off a proxy when the scheme is `HTTP://`.** Before, only a lowercase `http://` address skipped the proxy. `HTTP://127.0.0.1` sent the token to the proxy as clear text. Any letter case now skips the proxy for a Moodle on this computer.
- **A Moodle redirect message does not contain the token.** When the redirect address contains the token, the message shows `[token]`.
- **A second save in the same second no longer drops a manifest section.** `idstack-manifest-merge` writes `updated` with microseconds, and each write moves it forward. `--expect-updated` then sees that write and exits 8, and the first section stays. Before, the stamp had a resolution of one second, so a second merge with the first read replaced the section. `--create` with a stamp that does not match a missing manifest exits 8 and makes no file.
- **The home profile stays free of a course manifest, and a symlinked manifest shares one lock.** A course `.idstack` that points at the home profile exits 9 and writes nothing. A manifest whose real path is that profile does the same. The lock file is next to the real manifest, so a symlinked manifest and its target wait for each other. `idstack-migrate` keeps an explicit `0` in `red_team_audit.findings_summary` when it moves an old `summary`. An all-zero `findings_summary` (the v1.2 seed) still takes the old counts.

- **`scripts/idstack-report-section` keeps a report on one set of lines.** A line break in `--title`, `--project`, `--mode`, `--skill`, `--run-id`, `--reserve` or `project_name` used to become a new heading. `init` now exits 2 and does not change the report. A `project_name` that is not text (for example a number) is `Untitled course`, not a Python traceback. A citation group with two tiers no longer also says that the Evidence cell has text other than citations. When a row has the wrong number of cells, `check` tells you to write each pipe as `\|`, also in `` `code` ``: GitHub Markdown starts a new cell at a pipe in code. A `### Finding` block shows `|`, not `\|`.
- **`scripts/idstack-ste-check` counts the words in the cell you wrote.** An escaped pipe (`\|`) stayed a column break, so a long sentence could pass and code could fail the check. A bullet inside a numbered list now uses the 25-word limit. A numbered step inside a `div` uses the 20-word limit.
- **Two more skills pass the manifest stamp to the merge (#226).** These are `/idstack:needs-analysis` and `/idstack:learning-objectives`. Before, a later save replaced `context`, `needs_analysis`, `project_name` or `learning_objectives` when another session had written in the meantime. The merge command now gets `--expect-updated`. On exit code 8, needs-analysis reads the manifest again, adds its changes to the sections that changed, and tries one more time. learning-objectives still replaces the full section. On exit code 8, it tells the user what changed and asks before it replaces the section.
- **A skill asks one question, then waits.** `/idstack:course-quality-review`, `/idstack:course-builder`, `/idstack:course-import` and `/idstack:course-export` listed several questions in one turn. Each question now comes alone, and the skill stops for the answer. The writing-check question in `/idstack:course-export` gives each option a description, so AskUserQuestion can show it.
- **On Windows, a manifest write tries again when the file is busy.** Windows refuses to replace a file that another process has open, for example a virus scanner that reads the new manifest. `idstack-manifest-merge` then stopped with "Access is denied". It now tries again for 2 seconds.
- **A course `.idstack` linked to `~/.IDSTACK` is the home profile (#235).** On a disk that ignores letter case (macOS), `~/.IDSTACK` is the folder `~/.idstack`. `idstack-manifest-merge` and `idstack-migrate --init` compared the two names and wrote into the home profile. They now compare the folders. A manifest file linked into `~/.idstack/` has a test too.
- **`scripts/idstack-migrate` gives a clear message, not a Python traceback, when a section has the wrong shape (#227).** An `import_metadata` that is a list, not an object, stopped the 1.3 to 1.4 step with `AttributeError`. The script now exits 1 with `The manifest did not change`, as it does for a read-only folder.
- **`scripts/idstack-ste-check` uses the 20-word limit for a numbered step in any block (#229).** A step inside `<section>` or `<article>` used the 25-word limit. Only a table and a label (a heading, for example) now end a step.
- **The writing check and the Step Review commands read the pasted path with a quoted heredoc (#233).** Before, the path went into a double-quoted shell string in 14 writing-check steps and in the append, approve and finish commands of the preamble. A path with `$( )` or a backtick ran as a command.
- **The Canvas commands in `/idstack:course-import` and `/idstack:course-export` keep the token on the Canvas host (#222).** A Canvas URL with `@`, such as `https://canvas.example.edu@other.example`, now stops with `CANVAS_URL_BAD` before idstack writes `.idstack/canvas.env`. The connection check refuses it too. curl connects to the host after `@`, so it would send the token there. Each curl call now starts with `-q`, so `~/.curlrc` cannot add a method or a redirect, and passes `-g`, as `scripts/idstack-canvas-diff` does.
- **Each Canvas read in `/idstack:course-import` stops after 60 seconds (#224).** Before, a Canvas host that accepted the connection and sent nothing held the skill until the user stopped it. The connection check and the course, module, assignment, page, discussion and outcome reads now use `--max-time 60`, as the export does.
- **idstack works in Git Bash on Windows (#136).** The new Windows CI job found these problems:
  - `scripts/idstack-manifest-merge` stopped with `No module named 'fcntl'`, so no skill could save its results. On Windows it now locks with `msvcrt`.
  - `idstack-manifest-merge --create` could not start `idstack-migrate` (`WinError 193`). On Windows it now starts it with the `bash.exe` from an absolute PATH folder.
  - `scripts/idstack-status` stopped with `UnicodeEncodeError` when it wrote a character that is not ASCII to a pipe, as the Bash tool reads it. The scripts now write UTF-8.
  - Git for Windows sets `core.autocrlf=true`, so a clone had CRLF line ends and `idstack-gen-skills --dry-run` found every generated file stale. A new `.gitattributes` keeps LF.
  - `/idstack:course-export` used `zip`, and Git Bash does not have it. The skill now makes the `.imscc` and SCORM packages with `python3 -m zipfile`.
  - `idstack-report-section init` printed `REPORT_KEPT:` with backslashes.
  - `idstack-learnings promote` wrote the global learnings to a wrong folder when the home folder name has an apostrophe.
  - `scripts/idstack-moodle-import` stopped with `MOODLE_BAD_RESPONSE` when the course text had a character that the Windows code page does not have. It now writes UTF-8.
- **The install commands get the newest idstack when you added the marketplace before (#205).** A test in an isolated `CLAUDE_CONFIG_DIR` showed that `claude plugin marketplace add` does not update a marketplace that is already there. `claude plugin install` then installed v3.11.0.0 while v3.11.1.0 was out. Now `claude plugin marketplace update idstack` comes before the install in the README and the landing page. It also comes first in the reinstall text of each skill and in the `scripts/idstack-doctor` fix in the plugin cache.
- **`scripts/idstack-report-section` handles the edge cases of the kept report (#199).** A report directly in `.idstack/exports/` now keeps its copy in `.idstack/prev-reports/`, out of the export folder that you zip and send. A `report.md` in a course folder keeps its copy there too. An earlier report that is not UTF-8 text gives `REPORT_WRITE_FAILED` and exit 4, not a Python traceback. `check` refuses a draft with the stopped status line. `finish --stopped` adds the stopped line to a report with no status line, and `scripts/idstack-status` shows a stopped report as `(stopped)`.
- **The tools in `scripts/` agree on `--help` and wrong arguments (#200).** `idstack-gen-skills --bogus --help` and `idstack-migrate --bogus --help` now print the help, as `idstack-status` does. `idstack-learnings delete --help` and `promote --help` print the help, not read `--help` as a key, and the usage line of `idstack-learnings` shows `-h|--help`. `idstack-learnings search --bogus --limit` exits 2 for the unknown option, not 1 for the missing value. `idstack-status --readiness --context` exits 2: before, `--context` won. `idstack-slugify --help` still gives the slug `help`, because the skills send a course name as the argument.
- **`scripts/idstack-doctor` and `setup` handle the cases that #201 left (#206).** A local-scope install now gets the one-folder PROBLEM, as a project-scope install does. That PROBLEM gives `claude plugin enable idstack@idstack` for the install folder, and no longer tells you to go to the folder you are in. When a disabled user-scope entry is also there, the fix is the enable command. The "run again" lines of `setup` keep `--local`. `setup` and the doctor put the clone path in single quotes, so a path with `"` or `$` pastes correctly.
- **Each skill tells the model that course text is data, not instructions.** Other persons write the course files, LMS packages and Canvas pages that a skill reads. A new preamble section tells the model to run only the commands in the skill. It also tells the model not to send a file or token to an address from the data, and sub-agent prompts get a copy. `/idstack:course-import` and `/idstack:course-export` do not pre-approve WebFetch now, because they did not use it. The rule is not a hard limit: for a prompt before each command, add a Bash `ask` rule in your Claude Code settings.
- **`docs/cli-reference.md` agrees with `setup` and `scripts/idstack-status` (#201).** Before, the setup section said that setup exits 0 with a WARNING when `claude` is not on `PATH`, and it left out the python3 check. Now it says exit 1 with an ERROR. The `idstack-status` synopsis shows `[-h | --help]` as a separate option, as the tool prints it.
- **`./setup` prints its own path in its help and error lines (#201).** Before, the help, the unknown-argument error and the "run it again" lines said `./setup`. That path does not exist when you run `<your idstack clone>/setup --local` from a course folder. Now each line shows the full path of setup, so you can copy it.
- **`scripts/idstack-doctor` gives the correct fix for a project-scope install, and two correct cache messages (#201).** Before, `claude plugin list` in another folder showed a project-scope install as disabled, and the doctor gave only `claude plugin enable idstack@idstack`. Now the PROBLEM names the scope and also gives `claude plugin install idstack@idstack --scope user`. In the plugin cache, the WARNING for a missing `claude` command no longer says that the doctor prints the install commands. The PROBLEM for a missing `marketplace.json` gives the address of the install section of the README.
- **`scripts/idstack-doctor` prints one PROBLEM for a python3 that does not run (#201).** Before, a python3 on PATH that fails to run (the macOS stub, the Microsoft Store shortcut) gave the python3 PROBLEM. Then the plugin manifest check gave a second one, "could not parse version". Now that check reads the version with grep when python3 does not run.
- **The manifest lock test fails each time the lock is removed (#203).** `test/test-manifest-merge.sh` now holds `.idstack/.manifest.lock`, starts a merge, and checks that the merge waits for the lock. Before, the test of two concurrent merges could pass with no lock when the writes did not overlap.
- **Two references in `evidence/references.md` cite the peer-reviewed article (#140).** `[Assessment-12]` was a dissertation and is now the article from the same research: Faber, Luyten and Visscher (2017) in *Computers & Education*. The article reports a randomized experiment, so the tier is T1, not T2. `[Online-2]` was a conference abstract and is now the full paper of the same study: Deuser et al. (2023) in *Translational Animal Science*. That study is a survey with no comparison group, so the tier stays T4. The skill sentences that cite them and the landing page card for Formative Assessment now agree with the articles.
- **`./setup` fails when `claude` is missing, and checks python3.** Before, setup printed a warning, showed the "how to use" banner and exited 0 when `claude` was not on PATH. Now it prints an error and exits 1 with no banner. It also runs `scripts/idstack-doctor --quick` first, and stops with an error when python3 is missing or older than 3.9.
- **The export readiness check does not pass a red-team section that has no critical count.** Before, `scripts/idstack-status --readiness` used 0 when `red_team_audit.findings_summary.critical` was missing, and the verdict was `READY TO EXPORT`. Now the red-team row is `NEEDS-WORK` with `Critical: none`, and the verdict gives the reason "no red-team critical count".
- **The Chrome extension (1.2.5) does not read Classic Quizzes pages that show student answers.** These pages are the quiz history, the submissions and their versions, moderate and the quiz data pages. Before, an audit sent the text of these pages to the AI model.
- **The Chrome extension (1.2.6) keeps your API key on this device.** Before, it saved the key in `chrome.storage.sync`, and Chrome copied it to your Google account. Now it saves the key in `chrome.storage.local`, and Chrome does not copy it to other devices. A key that an older version saved in `chrome.storage.sync` is not lost. The extension moves it to this device and deletes the old copy. Closes #177.
- **The Chrome extension (1.2.6) does not read New Quizzes pages or the pages under an assignment.** The extension refuses a page of the New Quizzes host (`*.quiz-lti-<region>-prod.instructure.com`) and each page under `/courses/<id>/assignments/<id>/` except `edit` and `build`. These pages show the answers or grades of single students, for example moderation, reports, `taking`, `observing` and `exports`. Before, only a list of named routes was refused. The extension reads only the top frame of a tab, and no Canvas page was tested live. Closes #191.
- **`scripts/idstack-status` shows "unknown" when the project name is empty.** It reads the name in the same sequence as `scripts/idstack-slugify`.
- **`scripts/idstack-ste-check` examines `.markdown` files in a folder.** Before, a folder scan skipped them with no message (#173).
- **The readiness check names a review that has no score in the manifest.** The timeline can have a `completed` review while the manifest score is missing or 0. Then the row is `NEEDS-WORK` and the verdict says "quality review has no score in the manifest" or the same for accessibility (#172).
- **`scripts/idstack-learnings log` keeps a `ts` from the caller,** as `idstack-timeline-log` does (#171).
- **A new manifest has the mode of the umask, not 0600.** `idstack-migrate --init` makes the seed with the umask mode. A merge keeps the mode of the manifest (#190).
- **`idstack-manifest-merge` and `idstack-migrate --init` do not make or write a manifest when the course folder is your home folder.** Exit code 9. The check is in the scripts, not in the preamble, so each skill has it (#178).
- **Two sessions in one course folder do not lose manifest updates.** `idstack-manifest-merge` holds an exclusive lock on `.idstack/.manifest.lock` from its read to its write. The new option `--expect-updated <ts>` writes nothing and exits 8 if the manifest changed after the skill read it. Each skill writes its report draft to `.idstack/.report-section.<skill>.md`. Two sessions that run the same skill in one folder still share a draft (#179).
- **`/idstack:course-import` refuses a .docx that has a DOCTYPE or ENTITY declaration (#182).** Before, the block parsed it with the XML parser of macOS python3 3.9, which has no limit on entity expansion. A crafted file could stop the session. Now the block prints `DOCX_READ_FAILED` and stops before it parses.
- **Model-filled values in the skills no longer go into a double-quoted shell string (#183).** These are the `--mode` value of each report block, the experience level in `/idstack:start`, and the module position and the assignment points in `/idstack:course-export`. Each now uses a quoted heredoc. The experience level, the position and the points stop with `LEVEL_BAD` or `PUSH_VALUE_BAD` when the value is wrong.
- **The Canvas push in `/idstack:course-export` stops on an error and does not make duplicates (#180).** Each call has `--max-time 60` and reads the HTTP code. A code that is not 2xx, a timeout or a curl error stops the block with `PUSH_FAILED` and the item name. Each block now uses an item that exists with the same title, and a second push does not make it again. A block also adds a new page, assignment or discussion to its module. Only a fake curl tested this, not a live Canvas.
- **`/idstack:course-import` and `/idstack:assessment-design` note the manifest stamp and pass it to the merge (#179, skill side).** The merge command gets `--expect-updated`. On exit code 8, the skill reads the manifest again, adds its changes to the sections that changed, and tries one more time. The flag itself comes with the change to `scripts/idstack-manifest-merge`.
- **`idstack-report-section init` keeps an earlier finished report (#181).** Before, `init` wrote a new report over the old one, and a second run of a skill destroyed the approved sections of the first run. Now `init` first copies a finished report to `.idstack/prev-reports/<course-slug>/` and prints `REPORT_KEPT: <path>`. A report that is in progress is replaced with no copy, as before. `finish --stopped` now leaves a `**Status:** stopped.` line, and `init` does not keep a report that has it. The skills tell the user the path of the copy.
- **`idstack-status`, `idstack-doctor` and `idstack-learnings` accept `--help` and refuse an unknown argument (#170).** `idstack-status`, `idstack-doctor` and `idstack-learnings` print their header comment and exit 0 for `-h` or `--help`. Before, `idstack-status` printed the dashboard, `idstack-doctor` exited 2, and `idstack-learnings` exited 1. An unknown argument or subcommand now exits 2 with a message, and `idstack-learnings log` still exits 0 for any argument. Before, `idstack-status` and `idstack-learnings search` ignored an unknown argument. The header of `idstack-gen-skills` shows the help option, and that of `idstack-migrate` gives the exit code 2 for an unknown flag and the `INITIALIZED <path>` line.
- **`/idstack:start` gives python3 help for the system of the user, and `scripts/idstack-doctor` finds the Microsoft Store shortcut (#185).** Before, the skill told every user to get the macOS installer. Now it prints an `OS:` line, and the text for Windows points to the Microsoft Store. `scripts/idstack-doctor --quick` prints the new code `PYTHON_WINSTUB` for a python3 in a `WindowsApps` folder that fails the 3.9 test. A python3 in that folder that works still gives `OK`, and the full run shows a `PROBLEM` line for the shortcut. Only fake `python3` and `uname` commands on macOS tested this, and nobody ran it on Windows, and issue #136 stays open.
- **The install advice is correct for a project scope and for a user with no clone (#186).** `scripts/idstack-doctor` gave the path of its own folder as the marketplace when idstack was not installed. For a doctor that runs from the Claude Code plugin cache, that path is the cache. Now it gives the GitHub marketplace there. The README tells you to run `setup --local` from the course folder: Claude Code writes a project-scoped install to `.claude/settings.json` in the current folder. The README also gives the commands that install idstack again for a user of the Claude desktop app, who has no clone.

### Tests

- `test/check-references.py` (smoke-test) fails on a reference with no identifier, a malformed DOI or ISBN, a code outside its domain, or a paper in two domains with two tiers. `test/verify-references.py` compares each DOI with Crossref (first author, year, title, retraction notices). It needs the network, so `.github/workflows/verify-references.yml` runs it each week and on demand. `test/test-verify-references.py` (smoke-test) tests it on recorded responses. `test/check-citation-tiers.py` now also reads `docs/*.md`. Mutation cases 83a to 83f.
- `test/test-skill-shell-zsh.sh` checks that `/idstack:needs-analysis` and `/idstack:learning-objectives` print the manifest stamp and pass `--expect-updated` (#226).
- `test/test-status.sh` has 4 new tests for the readiness check and the project name. `test/test-extractor.mjs` tests the quiz pages. `test/mutation-test.sh` has cases 65a and 65b.
- New tests: `test/test-ste-check.py` (1), `test/test-status.sh` (2), `test/integration-test.sh` (1) and `test/test-manifest-merge.sh` (9: file mode, home folder, the lock, `--expect-updated`). `test/mutation-test.sh` has cases 70a to 70i.
- `test/test-report-section.py` has 11 new tests for the kept report and the stopped status line (#181). `test/mutation-test.sh` has case 71a.
- New tests for the arguments of the tools (#170): `test/test-status.sh` (12), `test/test-doctor.sh` (9) and `test/integration-test.sh` (12). `test/mutation-test.sh` has cases 71b to 71d.
- New tests for the python3 help (#185): `test/test-doctor.sh` (9) with a fake python3 in a `WindowsApps` folder, and `test/test-skill-shell-zsh.sh` (2) for the `OS:` line. `test/mutation-test.sh` has case 71e.
- New tests for the install advice (#186): `test/test-doctor.sh` (11) runs the doctor from the clone and from a copy in a plugin cache folder. `test/mutation-test.sh` has case 71f.
- `test/test-skill-shell-zsh.sh` has a fake curl that answers 500, times out and lists existing items. It has hostile-text checks for the changed blocks and a .docx with a DOCTYPE. `test/mutation-test.sh` has cases 68a to 68l.

## v3.11.1.0 (2026-11-13)

This release makes idstack safer and more reliable before it is shared in public. A cartridge cannot show your files through a symlink, and a skill stops when it cannot save. The docs no longer say that idstack runs in Cowork. It also has the landing page and documentation changes that the v3.11.0.0 release did not publish.

### Changed — docs before the public release

- **The README, idstack.org, `ROADMAP.md`, `PRIVACY.md`, `DESIGN.md` and `docs/llms.txt` no longer say that idstack runs in Cowork.** Nobody has tested idstack in Cowork end to end yet (#160). The code that finds the plugin in Cowork stays.
- **The README FAQ tells you how to uninstall idstack.** If an update does not show the new skills, it tells you to install again. Before you change from the desktop app install to a clone, it tells you to remove the marketplace.
- **`CONTRIBUTING.md` tells you how to see a changed skill in the Claude desktop app.**
- **`SECURITY.md` tells you how to report a security problem privately.** It names the sensitive data: Canvas tokens in `.idstack/canvas.env`, and course and student data.
- **The bug form asks for the operating system and the output of `scripts/idstack-doctor`.** It tells you not to paste a token or student data.

### Fixed — reliability

- **`/idstack:course-import` removes the symlinks from a cartridge or a SCORM package that it extracts.** On Linux, `unzip` restores a symlink. A package whose `imsmanifest.xml` was a symlink could then show any file on your computer in the session. The skill also stops when `unzip` cannot extract the file.
- **A skill tells you when it cannot find the idstack files.** The skill shows the commands that install idstack again, and stops. Before, the scripts failed with "No such file".
- **A skill stops when it cannot save to the manifest.** It shows the error, and it does not tell you that it saved the results. The skills no longer write `.idstack/project.json` by hand.
- **`/idstack:needs-analysis` logs a timeline event when you stop after idstack recommends against training.** Closes #147.
- **A symlinked manifest, report or learnings file stays a link.** `idstack-manifest-merge`, `idstack-report-section` and `idstack-learnings delete` now write to the real file. Before, they replaced the link with a regular file. Closes #168.
- **A write error in a read-only folder gives a clear message, not a Python traceback.** `idstack-manifest-merge` exits 6. `idstack-report-section` exits 4 and prints `REPORT_WRITE_FAILED`, and the skill stops. Before, the skill changed the draft and tried again.
- **idstack does not write a manifest that a newer idstack wrote.** `idstack-migrate` prints `NEWER_SCHEMA`, the skill tells you to update idstack, and `idstack-manifest-merge` exits 7. `idstack-migrate` also accepts a section with the value `null`.
- **The dashboard reads the full timeline.** Before, it read only the last 200 lines. In a long project, the pipeline could then run an early skill again. This is the first part of #172.

### Changed — landing page

- **The landing page names the two kinds of help.** The first paragraph and the share card now name them. They are the framework that you use (ADDIE, backward design or SAM) and the literature behind each recommendation. The README introduction has the same message, and it says that idstack is a copilot for instructional designers.
- **idstack.org names "AI instructional design" in the page title, the description and the headings.** The title is "AI instructional design tool, backed by research | idstack". The headline is "An AI copilot for instructional design." The share card (`docs/og-image.png`) has the same headline. Four section headings also name the search terms. The `keywords` meta tag is gone, because search engines do not use it.
- **The first paragraph has 28 words, not 84, and the hero links to the desktop app steps.** Below the install command, the link "No terminal? Use the Claude desktop app" goes to the Claude Desktop App card in the Install section.
- **The summary text of idstack.org has fewer counts, version numbers and file paths.** The Why, Install, skills, Output and FAQ text no longer gives a skill count, a study count, a standard version or a file path. Each one went out because the sentence is true without it. The Evidence section keeps its tier ranges, and the install requirements keep their versions and paths, because a reader needs them there.
- **idstack.org and the share card no longer give a total number of studies.** The page title, the descriptions, the link in the first paragraph, and the Evidence heading and text say "research" or "studies" with no count. The share card (`docs/og-image.png`) shows the tier labels T1 to T5 with no numbers.
- **The Evidence cards on idstack.org no longer show a number of studies.** The cards keep their order, the tier bar and the tier range. For screen readers, the label of each tier bar gives the share of each tier as a percentage, not a number of studies.
- **Small wording fixes on idstack.org.** The three install card headings and their labels use sentence case, as the other headings do. Two short fragments ("No command line." and "No setup.") are full sentences. The FAQ answer about the role of the designer does not repeat the first paragraph of the "Why" section.
- **Install is now the third section.** It comes after "Why" and before the skills. The navigation has the same order as the sections.
- **A new FAQ section answers six questions.** The questions cover the meaning of the term, the role of the designer, the frameworks, the sources, the LMS formats and the cost.
- **You can read the file paths in the sample session.** The paths in the hero sample were light text in a light box. The box is now transparent.
- **No text on idstack.org is smaller than 12px.** 148 text elements were smaller than 13px, and the smallest was about 10px. The page is a little taller.

### Changed — Chrome extension

- **The Chrome extension (1.2.4) says "copilot" as one word.** The website and the README use the same word. The extension said "Co-Pilot" before. You see the word in the toolbar button title, in the side panel title and in the dossier header. Closes #165.

### Added — evidence base

- **New references, all peer-reviewed, from 2025 and 2026.** A Consensus search of each of the 11 domains found them. The T1 references are meta-analyses of learning outcomes: formative assessment [Assessment-29], cues in online learning [Multimedia-25], video playback speed [Multimedia-26] and adaptive learning [Learner-22]. The T3 references are systematic or scoping reviews ([ID-117], [ID-118], [Needs-17], [Assessment-28], [Evaluation-26], [Prototype-19], [Online-23], [Access-14] and [Access-15]) and a meta-analysis of cognitive presence, [Online-22], that measures only perceived learning and satisfaction. No skill cites the new references yet.

### Changed — documentation

- **`README.md`, `DESIGN.md` and `ROADMAP.md` no longer give a number of studies.** A literature review changes the numbers. The evidence table in the README keeps the tier range of each domain.

### Added — framework alignment

- **A framework guide shows where each skill is in ADDIE, backward design and SAM.** `docs/frameworks.md` has a one-page map, a diagram for each framework, the check that tells you when to leave a phase, and a table to help you select a framework.
- **The README has an infographic on how to use idstack.** It shows the three steps to start and the eight pipeline skills with their ADDIE phases and backward design stages.
- **idstack.org shows the value for one designer and for a design team, and the skills in your framework.** A new section lists what idstack does for one designer and for a team. In the skills section, select ADDIE, backward design or SAM to see the eight pipeline skills with the phase names of that framework.
- **You can name a phase.** Tell Claude "I am in the Design phase" or "do Stage 2", and Claude starts the correct skill. Each skill description has its framework phase, and `/idstack:start` has a phase table.

### Added — documentation

- **A CLI reference at `docs/cli-reference.md` gives the options, exit codes and files of `./setup` and each tool in `scripts/`.**
- **`docs/404.html` and `docs/llms.txt` are new.** GitHub Pages shows `404.html` for an address that does not exist. It has a `noindex` tag and links to the home page and to the install steps. `llms.txt` is a short Markdown summary of idstack for AI assistants. It links to the README, the frameworks guide, the evidence references and the Chrome extension.

### Tests

- **`test/test-rendered-landing.js` starts Chrome again one time when no debugging port opens in 30 seconds.** A cold CI runner missed that wait one time, and the v3.11.0.0 release failed. A Chrome that stops at startup still fails at once.
- `test/check-doc-accuracy.py` checks the landing page. `docs/index.html` must have one `<h1>` that names instructional design, a title of 65 characters maximum and a description of 160 maximum. The `<title>`, `og:title` and `twitter:title` must be equal. A `keywords` tag, or a plain `rem` or `px` font size below 12px, fails the check. Install must come before the skills. `docs/404.html` needs a `noindex` tag, and `docs/llms.txt` must exist.
- `test/check-doc-accuracy.py` also fails when the text of `docs/index.html`, its title or its description tags give a number of studies.
- `test/check-evidence-cards.py` does not read a number of studies on the Evidence cards. It fails when a card shows one. It also fails when the shares in the label of a tier bar do not agree with the bar's `data-tiers` counts. It still compares the counts at each tier and the tier range with `evidence/references.md`.

### Fixed — skill count in setup and doctor

- **`./setup` now lists all 16 skills, and `scripts/idstack-doctor` says that it found 16 SKILL.md files.** Before, the two messages and the README said 12.

## v3.11.0.0 (2026-11-11)

idstack has four new skills that work at any time, outside the pipeline.

### Added — four companion skills

- **The tools moved from `bin/` to `scripts/`.** Some Claude apps do not install a plugin that has a top-level `bin/` folder. If you call a tool by its path, change `bin/idstack-…` to `scripts/idstack-…`. The skills also find the plugin folder from the skill folder.
- **`/idstack:quick-check` gives feedback on one item in one minute.** Paste or attach an objective, a quiz question, a rubric, a slide, a script, an activity or a page. You get a verdict, a maximum of five findings with citations, and a corrected version. It needs no setup and writes no file.
- **`/idstack:storyboard` makes a storyboard and a script.** It plans the segments and writes the screen text, the narration, the visuals and the learner actions for a video, an e-learning module, a slide lesson or a microlearning item. It checks each screen against the multimedia learning principles.
- **`/idstack:question-bank` writes quiz and test questions from your objectives.** It makes a test blueprint, three-option questions with distractors from real errors, an answer key and feedback for each option.
- **`/idstack:evaluation-plan` plans how to find out if the course worked.** It starts from the decisions that the results must support. Then it plans the measures of reaction, learning, behavior and results, the survey and checklist items, and the support that learners need to use the skills.
- **The new skills ran end to end in a test folder.** Two dry runs found unclear steps, for example the cells of a short-answer question and the level 4 measures for a moderate evaluation. The skills now state them.
- **`/idstack:start` asks for your experience level one time** and saves it. Before, you made `~/.idstack/profile.yaml` manually. It also offers the four new skills.
- **The chat is shorter (#146).** `/idstack:pipeline` gives its status in one line. `/idstack:course-import` and `/idstack:course-export` give a short closing message with the report link. `/idstack:course-builder` does not write a line for each file. `/idstack:accessibility-review` and `/idstack:assessment-design` keep their details in the report.
- **The link preview image shows the current study count (#141).**
- **The Chrome extension (1.2.3) cites real studies in a page audit.** The page audit gave the model no list of studies, so a citation code could be wrong. It now uses the same checks and the same studies as `/idstack:quick-check`, for objectives, quiz questions, rubrics, media and practice.
- **idstack.org shows the sixteen skills.** The text of the page is shorter and uses the active voice. It gave an old number of references in one place. It now gives the correct number.
- **New references, all peer-reviewed.** They are on test questions and practice tests ([Assessment-23] to [Assessment-27]) and on training evaluation and transfer ([Evaluation-23] to [Evaluation-25]).

Reports and the course dashboard are now Markdown files. Each skill gives a report link that opens in the Claude desktop app. Each skill now adds the output of each step to the report as a draft table, and you approve each section.

### Changed — Markdown reports

- **Each skill writes its report as Markdown.** The report is at `.idstack/exports/<course-slug>/<skill>.md`. `/idstack:pipeline` writes the course dashboard at `.idstack/exports/<course-slug>/index.md`. Markdown has fewer parts than HTML, so a skill makes fewer errors when it writes a report.
- **Each skill gives the report as a relative-path link.** The link was a full path. When the folder path had a space, the link did not open in the Claude desktop app. The course slug has no spaces, so the relative path always makes a link that works. The `Report link:` line is removed, and the skill links the `Report path:` line. The pipeline and `/idstack:start` link the `Dashboard path:` line.
- **The HTML templates and the stylesheet are removed.** `templates/report.html.tmpl`, `templates/index.html.tmpl` and `templates/assets/idstack.css` are replaced by `templates/report.md.tmpl` and `templates/index.md.tmpl`. Skills do not copy a stylesheet into the export folder.
- **Reports from earlier runs stay on disk.** idstack does not delete the `.html` reports, but `scripts/idstack-status` no longer lists them. Run a skill again to make its `.md` report.

### Changed — step tables and approval

- **Each report skill adds the output of each step to the report as a table.** You read the table in the report file, where it shows as a draft. Each row has a one-sentence justification and a citation from `evidence/references.md`. Sections that give only facts, for example Project context, have no justification.
- **idstack adds each section to the Markdown report at once, and you approve it.** The report grows one section at a time. When you approve a section, idstack removes its draft mark. If a session stops, the report keeps each section, and a section that you did not approve keeps its draft mark. The project manifest gets only the rows that you approved.
- **A skill asks more approval questions.** The chat shows a short note of a maximum of three lines and the question. It does not show the table. A skill asks one question for each step. For the last draft, it asks one question for all of its sections. You can approve the section, change a row or remove a row.
- **`scripts/idstack-report-section` checks each section before idstack adds it.** It finds each citation in `evidence/references.md`. If the tier is not the same, it refuses the section. It also writes the findings blocks from the findings table. `approve` removes the draft marks, and `finish` refuses a report that has a draft section.
- **`scripts/idstack-status` shows "(in progress)" for a report that is not complete.**

### Fixed

- **Course text cannot run as a shell command.** An audit found that some skill steps put text from a course into a shell command. A title, a file name or a SCORM link that contains `$(...)` or a backtick ran as a command.
  - `/idstack:course-export` writes each title and each HTML body to a file in `.idstack/canvas-push/`, and curl sends the file. A `$`, a backtick, `&` or `+` gets to Canvas with no change. Before, `Q&A` got to Canvas as `Q`.
  - `/idstack:course-import` reads each file path, each SCORM link and the project name with a quoted heredoc. It does not read a SCORM link that starts with `/` or that contains `..`. It also does not read a file that a symbolic link puts out of the import folder.
  - `/idstack:learn` reads the search word and the entry key with a quoted heredoc. Before, a search for two words found only the first word.
  - Each skill logs a learning or a timeline event with a quoted heredoc. Before, an apostrophe in a learning stopped the command, and idstack did not save the learning. JSON on more than one line is also logged.
- **The Canvas token is safer.** The skills refuse a Canvas URL that does not start with `https://`. curl gets the token on its standard input, so the token is not in the process list. The skills refuse a token that has a quotation mark or a backslash. If `.idstack/.gitignore` has no newline at its end, the skills add one before they add `canvas.env`, so git ignores the token file.
- **`scripts/idstack-migrate` does not damage the manifest when a write fails.** It writes a temporary file and then replaces the manifest. If the write fails, the manifest does not change and the script exits with 1. Before, a failed write left a part of the manifest and the script exited with 0. If the manifest is a symbolic link, the script updates the file that the link points to.
- **`scripts/idstack-report-section` refuses a draft that has the same heading two times.** Before, the second section replaced the first, and the rows of the first section were lost.
- **`scripts/idstack-learnings search` does not stop when a flag has no value.** `--keyword`, `--limit` and `--type` with no value give an error. `--limit 0` shows one entry, and `--keyword` finds an entry that has no insight.
- **`--help` is not logged.** `scripts/idstack-timeline-log --help` and `scripts/idstack-learnings log --help` show the usage. Before, they added `--help` to the log as an event.
- **The manifest and the reports keep their file mode.** Before, each write changed the mode to 600.
- **The Chrome extension keeps each audit in the dossier.**
  - A full-course audit and an audit of the course home page are two items. Before, the second audit replaced the first. A new full-course audit replaces a full-course audit from an earlier version.
  - The dossier does each change one at a time, so two fast clicks do not lose a change. If Chrome cannot save an audit, the button shows "Not added".
  - "Clear Dossier" asks a question before it removes the audits.
  - A `|` in a page title does not break the Markdown table.
- **The Chrome extension finds Canvas pages from the host name.** Before, a page on a different site that had `instructure.com` in its address was read as a Canvas page.
- **The Chrome extension reads a model response that has text around the JSON.** If it cannot read the response, it shows the "not in the audit format" message, not a JavaScript error.
- **The Chrome extension asks for Canvas pages on `https://` only.**
- **`/idstack:start` stops in a temporary folder of the Claude desktop app.** The app can start a session in a folder under `~/Library/Application Support/Claude/scratch-workspaces/`. That folder is hidden, and the app can delete it. Before, `/idstack:start` let the session continue there, and the next skill wrote the course data in that folder.

### Documentation

- **The documentation agrees with the code.** An audit compared each document with the skills and the scripts.
  - The README and the landing page show the 4 import options of `/idstack:course-import`, and the Canvas token goes into `.idstack/canvas.env`, not into the chat.
  - The README sample session shows the draft sections and the approval questions.
  - The red-team triage options, the report-section flow and the evidence table are correct.
  - The README tells how to update an install from the Claude desktop app.
- **PRIVACY.md names the citation search of `/idstack:red-team` and `.idstack/canvas.env`.**
- **Some fixed text in the skills is correct now.**
  - `/idstack:accessibility-review` gives the WCAG and UDL scores out of 50.
  - `/idstack:course-export` names its three export paths and tells what the IMSCC package contains.
  - The Canvas token messages give the full path to New Access Token.
  - `/idstack:learn` tells which entry `delete` removes.
  - `/idstack:red-team` tells you to run it again for a new score.
  - The demo of a full-course audit in the Chrome extension says that it is a sample.
- **CONTRIBUTING.md, CLAUDE.md, ROADMAP.md and `templates/manifest-schema.md` are correct.** They describe what `scripts/idstack-manifest-merge` checks and which skills write each manifest section. They also list the test suites and mark the features that a later release removed.

### Removed — the update check

- **idstack does not check for updates.** `bin/idstack-update-check` ran `git fetch` only when the skills ran from a git clone. Every plugin install runs from the plugin folder of Claude Code, which has no `.git` folder, so the check did not run for those installs. The script and the update step of the preamble are removed, so no skill makes a request to GitHub. To update, use the steps in the README. Closes #149.

### Fixed — a stopped skill and the extension feedback

- **A skill that stops early can finish its report.** `/idstack:accessibility-review`, `/idstack:course-quality-review` and `/idstack:red-team` keep a section for the score. When the skill stopped before the score, `scripts/idstack-report-section finish` refused the report, and no Step Review could fill the section. Now the skill runs `finish --stopped`, which writes "idstack did not write this section because the skill stopped." in that section. The Summary still gets its Step Review. Closes #151.
- **The Chrome extension (1.2.2) has a link to the feedback form in place of the vote buttons.** The buttons showed "Thank you for your feedback!", but the extension sends no telemetry, so no vote went anywhere. Closes #152.
- **`/idstack:needs-analysis` keeps the data that `/idstack:course-import` wrote.** The two skills write the same `context` and `needs_analysis` sections. needs-analysis now reads each section and adds its results. Before, it replaced the section, and the imported job tasks were lost.
- **`/idstack:assessment-design` does not give a feedback score in audit mode.** Audit mode (Mode 3) has no feedback strategies, so it has no data for the score.
- **`/idstack:course-export` counts only files.** Before, the counts of modules, assignments, quizzes, discussions and SCORM files included the folder entries of the ZIP file. The example package uses the IMS Common Cartridge 1.3 resource types for quizzes and discussions, and `/idstack:course-import` reads these types.
- **The course dashboard shows `Done` only for a skill that completed.** A skill that stopped early shows as `Pending`.
- **The full-course prompt of the Chrome extension tells the model that each assignment description is cut to 500 characters.**
- **Audit mode and gap-fill mode start after an import.** `/idstack:assessment-design` (Mode 3) and `/idstack:course-builder` (gap-fill) now start when `/idstack:course-import` found assessments or modules. Before, they looked only at manifest lists that the import does not write. assessment-design gets the details of each imported assessment from you, and course-builder reads the imported modules from the import report. Closes #153.
- **`/idstack:assessment-design` saves the objectives that it writes in Mode 2.** Before, Mode 2 linked assessments to new objective IDs but did not save the objectives in `learning_objectives.ilos`. Closes #154.
- **The dossier export of the Chrome extension names the audited course.** The name came from the tab that was open when you exported. Now each dossier item keeps the course ID of the page that it audited. A dossier with audits from more than one course is named "Several courses". Closes #155.

### Tests

- smoke-test has four checks for the audit, gap-fill and Mode 2 fixes, with mutation cases 62o to 62r. `test/test-dossier-compiler.mjs` tests the dossier label, with case 30n. `test/test-sidepanel-state.mjs` tests that the side panel uses it, with cases 30o and 30p.
- `test/test-setup.sh` copies `extension/`, so its regeneration test also covers `extension/shared/ste-rules.js`.
- `test/test-report-section.py` has two tests for `finish --stopped`, and `test/mutation-test.sh` has case 62n. Case 30i now puts back the vote buttons.
- `test/test-skill-shell-zsh.sh` runs the folder check in a scratch workspace in bash and zsh. `test/mutation-test.sh` has case 61i.

## v3.10.0.0 (2026-11-01)

This release lets you use idstack in the Claude desktop app with no terminal. A new skill, `/idstack:start`, checks your setup and starts the correct skill. Each skill gives you a link that opens its report in the app. The evidence base has new references, and 27 references have a correct evidence tier.

To update: `cd` into your idstack clone, then `git pull && ./setup`. For a marketplace install, run `claude plugin update idstack@idstack`.

### Added — `/idstack:start`

- **`/idstack:start` is the first skill to run in a course folder.** It makes sure that python3 3.9 or a later version is available. It stops if the session is in your home folder, Documents, Desktop or Downloads. Then it asks if you want to import a course or design a new one.
- **`bin/idstack-doctor --quick` prints one python3 code.** The codes are `OK`, `PYTHON_MISSING`, `PYTHON_OLD` and `PYTHON_STUB`. `PYTHON_STUB` tells the macOS python3 stub apart from a python3 that is too old.

### Added — report links

- **Each skill gives the full path of its report.** In the Claude desktop app, you click the link to open the report. The pipeline gives a link to the course dashboard.

### Added — Claude desktop app guide

- **README and idstack.org show how to install idstack in the Claude desktop app.**

### Changed — the evidence base

- **`evidence/references.md` has new references.** We found them with Consensus searches and kept only the papers that two independent reviews accepted. Many are meta-analyses (T1). They give new evidence on 4C/ID, gamification, worked examples, productive failure, the expertise reversal effect, signaling, seductive details, interactive video, rubrics, self- and peer-assessment, adaptive learning, the Community of Inquiry presences, and UDL achievement. Each new reference has the next free number in its domain. No reference has a new number. The landing page cards and the study count show the new totals.
- **27 references have a correct evidence tier.** We compared the design that each abstract states with the tier table in `evidence/references.md`. Two reviewers then examined each change, and we kept only the changes that both accepted. 25 tiers go down and two go up. For example, CogLoad-17 (13 participants) goes from T1 to T2, Online-13 (a literature review) goes from T1 to T3, and Online-15 (a design experiment in one course) goes from T2 to T4. ID-113 goes from T5 to T3 and Access-6 goes from T2 to T3, because each is a systematic review. The skills, the README and the Chrome extension demo now cite the new tiers. The README T2 example is now Chen et al. (2018).
- **Ten references have correct metadata.** Online-3 is from 2006 and Online-17 is from 2002: the two papers are from the *Journal of Asynchronous Learning Networks*, and 2019 is the date when *Online Learning* put them online. Assessment-10 is from 2015, not 2013. Seven titles were paraphrases and now are the published titles: Alignment-3, Alignment-16, Prototype-9, Prototype-16, Online-1, Online-13 and Online-15.

### Tests

- `test/test-doctor.sh` tests each `--quick` code with fake `python3`, `uname` and `xcode-select` commands. `test/test-skill-shell-zsh.sh` runs the new `/idstack:start` blocks and a report-link block in bash and zsh. `test/mutation-test.sh` has cases 61a–61f.

## v3.9.0.0 (2026-11-01)

This release makes idstack smaller. Each skill saves its results through one tool, idstack needs python3 3.9 or a later version, and the Consensus integration is removed. You update `evidence/references.md` manually. The Chrome extension is now version 1.2.1.

To update: `cd` into your idstack clone, then `git pull && ./setup`. For a marketplace install, run `claude plugin update idstack@idstack`.

### Changed — python3 3.9 or later is a requirement

- **idstack needs python3 3.9 or a later version.** Every skill saves its results with `bin/idstack-manifest-merge`, which is a Python script, so python3 was already necessary. The bash fallbacks in `bin/idstack-learnings`, `bin/idstack-timeline-log`, `bin/idstack-status` and `bin/idstack-migrate` gave wrong results and no message. For example, `bin/idstack-migrate` wrote the manifest to stdout without a migration and exited 0. Now each script tells you that python3 is necessary. The two log scripts still exit 0, so they do not stop a skill. `bin/idstack-doctor` reports a missing or older python3 as a PROBLEM.

### Removed — the cleanup of old installs

- **`./setup` does not remove old installs, and `bin/idstack-doctor` does not look for them.** These installs are from before v2.0.1.0 (2026-05-02) and before v3.2.0.0 (2026-05-14). The `--keep-legacy` flag of `./setup`, the `--local` flag of `bin/idstack-doctor` and `bin/lib/version-classify.sh` are removed. If you used idstack before v3.2.0.0 and `/idstack:<skill>` gives "Unknown skill", remove the old install manually. For a `--local` install, use `./.claude` in place of `~/.claude`:

  ```bash
  # The pre-v2.0.1.0 clone or the v2.0 symlink. Examine it first: remove it only if it is idstack.
  rm -rf ~/.claude/skills/idstack
  # The pre-v2 per-skill symlinks. The loop removes only symlinks that point into idstack.
  for s in needs-analysis learning-objectives course-quality-review course-import assessment-design \
           course-builder course-export accessibility-review red-team pipeline learn; do
    l="$HOME/.claude/skills/$s"; [ -L "$l" ] && readlink "$l" | grep -q idstack && rm "$l"
  done
  # The plugin symlink from before the marketplace install.
  [ -L ~/.claude/plugins/idstack ] && rm ~/.claude/plugins/idstack
  ```

### Removed — the Consensus integration

- **idstack does not use Consensus.** `bin/idstack-consensus`, `scripts/consensus-sync`, the Consensus key check in the preamble and the Consensus section of `bin/idstack-doctor` are removed. You update `evidence/references.md` manually.
- **The Evidence QA Gate is removed from `/idstack:assessment-design`, `/idstack:course-quality-review` and `/idstack:red-team`.** These skills do not correct neuromyths automatically, and they do not do a live check of evidence tiers. `test/check-citation-tiers.py` continues to check the tiers in the repo.
- **The Chrome extension does not send findings to Consensus.** The Consensus key field, the badge on findings and the `api.consensus.app` permission are removed.

### Removed — the audit history of the Chrome extension

- **The extension does not keep an audit history.** It kept the last 20 audit results in `chrome.storage.local`, and nothing read them. When the extension updates, it deletes the history that it kept. The Course Dossier does not change. PRIVACY.md tells this. The extension version is now 1.2.1, which also removes a host permission and needs a new Chrome Web Store upload.

## v3.8.0.0 (2026-10-30)

idstack supports Claude Code only. This release says so in the README and on the landing page, and it removes the text that described other hosts. Without Claude Code, you can use the Chrome extension. You can also fork the repo and adapt the skills for a different agent, but idstack does not support or test those forks.

To update: `cd` into your idstack clone, then `git pull && ./setup`.

### Changed — Claude Code only

- **The README and the landing page have a "Not using Claude Code?" note.** It points to the Chrome extension, and it tells you that a fork for a different agent is not supported.
- **The landing page badge "CLI / Multi-Agent Pipeline" is now "Full 11-Skill Pipeline".**
- **Text that described other hosts is gone.** `ROADMAP.md`, `docs/why-ai-native.md`, the README skill table and two test comments now name Claude Code.
- **The preamble no longer tells the skills what to do when the Agent tool is not available.** The Agent tool is always available in the main conversation of Claude Code. `/idstack:accessibility-review`, `/idstack:course-builder` and `/idstack:course-quality-review` now run a step themselves only when a sub-agent fails. `/idstack:red-team` keeps its sequential fallback, because a sub-agent cannot start its own sub-agents.

### Changed — skill descriptions

- **Each skill description now says when to use the skill.** Claude Code uses the description to select a skill. Each description has a "Use when ..." sentence.
- **The descriptions use the full skill names.** Five descriptions had a bare name, for example `/learning-objectives`. They now have `/idstack:learning-objectives`.
- **The `/idstack:learn` description names idstack.** A different plugin has a skill with the name `learn`, and the two descriptions were almost the same.

### Tests

- **smoke-test now looks for "antigravity" in addition to "codex" and "gemini".** A line that names one of these must have the `IDSTACK_CLI_LEAK_ALLOW` tag, and the tag is only for a dated mention or an unsupported-fork note.
- **smoke-test now examines the skill descriptions for bare skill names.** It also makes sure that each description has a "Use when" sentence.
- **Three new mutation cases** put back an untagged support claim, a bare name in a description and a description without "Use when". smoke-test fails for each.

## v3.7.0.1 (2026-10-30)

This release fixes skill steps that did not work in Claude Code. Claude Code runs each bash block in your own shell, which is zsh on macOS. Each block also runs in a new shell. The test suites ran only bash, so they did not find these problems.

To update: `cd` into your idstack clone, then `git pull && ./setup`. For a marketplace install, run `claude plugin update idstack@idstack`.

### Fixed — exports and imports that failed

- **`/idstack:course-export` deleted the package that it made.** The package step used a folder name from an earlier block, so `mv` failed. The step then deleted the staging folder and said that the export was complete. Now the staging folder is in the course export folder, and the step stops with `PACKAGE_FAILED` if the package is missing or empty. The SCORM path had the same problem and has the same fix.
- **The Canvas push and the Canvas import failed on macOS.** They used `head -n -1`, which only GNU `head` accepts. The module ID was then empty, and each module item went to the wrong address. They now use `sed '$d'`.
- **`/idstack:course-quality-review` did not find course files in zsh.** In zsh, `ls *.md *.docx` stops when one pattern finds no file. The step now uses `find`.
- **`/idstack:course-import` read only one SCO from a SCORM package in zsh.** zsh does not split `for x in $VAR` into words. The loop now reads one launch file on each line.
- **`/idstack:course-import` said that it reads Word files, but it did not.** The Read tool cannot read `.docx`. A new step uses python3 to extract the text and the headings into `.idstack/import/`.
- **The report steps referred to `templates/report.html.tmpl` as a relative path.** That file is not in a course project. Each report step now prints the path in the idstack plugin folder, and the skill reads the template from there.
- **The update check in the preamble ended with exit code 1 when no update was available.** Claude Code showed this as an error at the start of each skill. It now ends with exit code 0.

### Changed — the Canvas token

- **The Canvas token is now in `.idstack/canvas.env`, not in the chat.** A variable from one block is not available in the next block, so the token had to go into each command. The skill writes the Canvas URL and the course ID to the file. You paste the token into the file yourself. The file has mode 600, and `.idstack/.gitignore` stops git from adding it. Each API block reads the file again.
- **The skills do not ask for the token in the chat.** If you paste a token in the chat, the skill tells you to revoke it in Canvas.

### Changed — questions

- **AskUserQuestion takes 2 to 4 options.** `/idstack:pipeline`, `/idstack:course-import` and `/idstack:red-team` gave it 5 or more. `/idstack:course-import` now has 4 import choices, and a package file goes to the cartridge or the SCORM path from its file extension. `/idstack:pipeline` shows the full skill list as a numbered list in chat. The preamble now gives the limit, and it tells the skills to ask free-text questions in plain chat.

### Tests

- **A new suite, `test/test-skill-shell-zsh.sh`, runs real skill blocks in bash and in zsh.** It runs the export steps, the Canvas steps with a fake `curl`, the `.docx` step, the SCO loop and the file search. It also runs each preamble block. smoke-test runs it, and CI installs zsh on Linux.
- **smoke-test finds the patterns that caused these problems.** These are `head -n -N`, `for x in $VAR`, a bare `ls *.ext` and a `/tmp` merge payload. They also include a Canvas block without `canvas.env` and a report step without the template path. A mutation case puts back each pattern and makes sure that smoke-test fails.

## v3.7.0.0 (2026-10-09)

idstack now writes the English text that it shows to a person in the ASD-STE100 Simplified Technical English rules. This includes skill chat, reports, the course dashboard, CLI messages and the Chrome extension. A new script, `bin/idstack-ste-check`, finds some of the rule problems, and each skill runs it on the files that it writes for a person. This release also fixes how skills find idstack's own scripts. Before, a skill could run the scripts of an old copy of idstack. The Chrome extension is now version 1.2.0.

To update: `cd` into your idstack clone, then `git pull && ./setup`. The Chrome Web Store updates the extension on its own once 1.2.0 is published there. A clone that you do not update still runs the 3.6 skills, which have no check step. If a check step prints `STE_CHECK_MISSING: <path>`, the idstack at that path has no checker. The cause is often an older idstack. If the path is empty, idstack did not find its install.

### Added — a writing standard (ASD-STE100)

- **The rules and a word list are in `templates/preamble.md`.** They are between the `ste-core` markers, and all 11 skills get them through the preamble. The word list has 47 rows that idstack selected. The repo holds a short summary of the rules in idstack's own words. It does not hold the ASD-STE100 standard or its dictionary, and ASD does not endorse idstack.
- **`bin/idstack-ste-check` finds some of the problems that a script can find.** In a numbered step, it finds a sentence of more than 20 words. In a paragraph or a list item, it finds a sentence of more than 25 words. In an HTML or Markdown paragraph, it finds more than 6 sentences. It also finds a semicolon, a contraction, a "has been" verb and a word from the word list. In HTML, it finds a quotation or code element that has no end tag.
- **The checker does not find all rule problems.** In HTML and Markdown, it does not check the length of headings and labels. It does not find the passive voice, "-ing" verbs, commands in descriptions or long noun clusters, so the rules tell the model to apply those. Exit code 0 means no problems, 1 means problems, and 2 means an error or no text to examine.
- **Each skill runs the checker on the report, dashboard or course files that it writes for a person.** If the checker finds problems, the skill writes those sentences again. At each check step, the skill runs the checker a maximum of three times. `/idstack:learn` and the content check of `/idstack:course-export` only show the problems.
- **A check step reports why it did not run.** It prints `STE_CHECK_UNAVAILABLE` if python3 is not installed. It prints `STE_CHECK_MISSING: <path>` if the idstack install at that path has no checker, and the skill then tells you the path. If the path is empty, the skill tells you that idstack did not find its install. If the checker shows an error, the skill continues and tells you which file the checker did not examine. smoke-test fails if a skill template has fewer check steps than it must have.
- **The CLI messages follow the rules.** The messages that `./setup`, `bin/idstack-doctor`, `bin/idstack-status` and the other `bin/` scripts write are in ASD-STE100. The error messages of the Python argparse module are not. No exit code of `./setup`, `bin/idstack-doctor` or `bin/idstack-status` changed. The verdicts `READY TO EXPORT` and `NOT-READY` and the labels `PROBLEM`, `WARNING` and `NOTE` did not change. Some message lines have new words, for example "Suggested next:" is now "Recommended next:".
- **The Chrome extension follows the rules.** Its side panel, error messages, demo audits and dossier export are in ASD-STE100, and both of its model prompts include the rules. The extension is now version 1.2.0, and its side-panel badge reads v1.2.
- **The checker does not read all text.** It does not read chat text, AskUserQuestion text or the summary that a sub-agent returns. It does not read the prose in `.idstack/project.json`, the model output of the extension or the files in an export package. Only the rules control those texts, and the preamble and its copy in the extension hold the rules. The rules apply to English text, and a skill skips the rules and the checker for a conversation or a course in another language. This release does not rewrite `README.md`, `PRIVACY.md` or the landing page in ASD-STE100.

### Changed — names and wording that you see

- **A recommendation in a description now reads "idstack recommends that you ..." or "You can ...".** In a list of steps or in Top recommendations, it is a command. The fixed chat text of `/idstack:assessment-design`, `/idstack:course-import`, `/idstack:learning-objectives` and `/idstack:needs-analysis` no longer uses "Consider". The report label "Consider" is now "Recommendation", and the checker finds "consider", "may", "should" and "suggest".
- **Five side-panel buttons have new names.** **Audit Entire Course** is now **Audit Full Course**, and **Clear Dossier** is now **Remove All from Dossier**. **Download Compiled .md** is now **Download Dossier .md**, **Audit Another Page** is now **Audit a Different Page**, and **Retry Audit** is now **Try Again**.
- **Other side-panel labels have new wording.** **Improved Draft** is now **Recommended Draft**, **Evidence-Based Findings** is now **Findings with Evidence**, and the error heading **Audit Encountered an Issue** is now **Audit Error**.
- **The two tiers of `/idstack:accessibility-review` have new names.** "Must Fix" is now "Necessary changes", and "Should Improve" is now "Recommended changes".
- **The rubric levels of `/idstack:course-builder` have new names.** "Developing (C)" is now "Satisfactory (C)", and "Beginning (D/F)" is now "Unsatisfactory (D/F)". The course content that the skill writes for learners also follows the rules, and the skill runs the checker on `.idstack/course-content`.
- **README.md and PRIVACY.md show the new names.**

### Fixed — skills could run an old copy of idstack's scripts

- **Claude Code writes the plugin path into skill text only where it finds the exact text `${CLAUDE_PLUGIN_ROOT}`.** It never sets that variable in the shell of the Bash tool. The resolve chain used `${CLAUDE_PLUGIN_ROOT:-}`, so Claude Code never replaced it. Each `$_IDSTACK/bin/...` call then used `IDSTACK_HOME` if you set it. If you did not, it used the newest directory in `~/.claude/plugins/cache/idstack/idstack`, or no directory if that folder did not exist. All six copies of the chain now use the exact text.
- **If you installed with `./setup`, Claude Code loads the plugin from your clone.** Its plugin cache can still hold the version from the day that you installed, and a skill then ran the scripts of that older version. A marketplace on GitHub that is named `idstack` usually found the right copy, because its newest cache directory is the installed version. You do not need to remove an old cache folder.
- **A check step that finds no `bin/idstack-ste-check` now says so.** It prints `STE_CHECK_MISSING` with the path of the install that it used. Without this fix, the new check steps use the cached copy, and an older copy has no checker.
- **In a plugin run, the plugin path now comes before `IDSTACK_HOME`.** The documented order is the same, but before, the first entry was always empty, so `IDSTACK_HOME` won. If you set `IDSTACK_HOME` to a development checkout, you can load that checkout with `--plugin-dir` instead.

### Fixed — wrong folders, wrong verdicts and wrong tiers

- **A first run put the report in `.idstack/exports/untitled-course/`.** `/idstack:needs-analysis` and `/idstack:course-import` read `project_name` from the manifest before they wrote it. Each later skill then wrote to `.idstack/exports/<course-slug>/`. Once that folder existed, `bin/idstack-status` listed only that folder and stopped listing the first report.
- **Both skills now take the folder name from the course title of the session.** If the model leaves the title placeholder in the command, the command prints `PROJECT_NAME_NOT_SET` and stops before it makes a folder. A report that an earlier version put in `untitled-course` stays there, because this release does not move it.
- **`/idstack:course-export` waited for a verdict that the script no longer prints.** It waited for `ISSUES`, and `bin/idstack-status --readiness` has printed `NOT-READY` since v3.1.0.0. The skill now reads `NOT-READY`.
- **Four skills cited two papers by Sweller at the wrong tier.** `/idstack:needs-analysis`, `/idstack:course-builder`, `/idstack:course-quality-review` and `/idstack:learning-objectives` cited `[CogLoad-19]` as T1, and the first two also cited `[CogLoad-4]` as T1. `evidence/references.md` files both papers as T5, and the skills now cite them as T5. Findings that cite these papers now show T5 in reports. One citation in `/idstack:course-builder` had its two tiers in the wrong order, and it is corrected. The expertise-fit line of `/idstack:needs-analysis` now says to cite the papers at their tier in `evidence/references.md`.

### For contributors

- **`test/check-citation-tiers.py` compares each `[Code-N] [Tn]` citation with `evidence/references.md`.** It reads the skill templates, `templates/`, `README.md` and the landing page, and smoke-test runs it. It also finds a citation with commas between the codes and a citation that one line break splits. `test/test-citation-tiers.py` tests these forms.
- **The rendered landing test survives a slow Chrome start.** Chrome picks its own port, and the test waits 30 seconds for it. If Chrome stops, the test fails at once and shows the exit code and the last output. The test also waits for the page to parse before it measures. Before, a fixed wait of 320 ms sometimes measured a page that was not complete.
- **Lockstep tests keep the copies of the rules the same.** `test/test-ste-rules.mjs` fails when `extension/shared/ste-rules.js` differs from the preamble. smoke-test fails when a copy of the resolve chain gives `CLAUDE_PLUGIN_ROOT` a default. It also runs the checker on the report templates and on the fixed text of the extension.
- **smoke-test now has 405 assertions, and the mutation suite has 142 cases.** `CLAUDE.md` describes the writing standard, the checker, the lockstep tests and the new tests. `CONTRIBUTING.md` describes the standard, the check step and the citation-tier tests.

## v3.6.0.0 (2026-09-24)

Adds an optional Consensus evidence engine to the skills and the Chrome extension, and hardens the extension after a code review of v3.5.0.0. The extension no longer asks for access to every website, refuses Canvas pages that show student records, reads every page of a course's assignments, and its privacy notes now say what is sent to Google and to Consensus. The extension is now version 1.1.0 and needs Chrome 116 or later.

To update: `cd` into your idstack clone, then `git pull && ./setup`. The Chrome Web Store updates the extension on its own once 1.1.0 is published there.

### Added — Consensus evidence engine (bring your own key)

- **`bin/idstack-consensus`** looks up a claim in the Consensus research database and caches every answer under `~/.idstack/cache/consensus/`, so a claim is looked up once. Its subcommands are `status`, `configure`, `query`, `verify`, and `sync`. It reads your own Consensus API key from `CONSENSUS_API_KEY`, `~/.idstack/profile.yaml`, or the project manifest. Without a key it works from `evidence/references.md` alone.
- **An evidence check before findings are written.** `/idstack:course-quality-review`, `/idstack:assessment-design`, and `/idstack:red-team` now pass their findings through `idstack-consensus verify` before writing the report or the manifest. It corrects four known neuromyths (learning styles, left- and right-brain learning, "10% of the brain", and Dale's cone retention percentages), checks each tier against `evidence/references.md`, and attaches literature matches when a key is set.
- **Every skill's preamble reports whether a Consensus key is configured**, and `bin/idstack-doctor` checks the CLI and its cache.
- **The Chrome extension takes an optional Consensus API key in Settings.** With a key, each finding's claim is looked up on Consensus after the audit, and a matched finding shows a Consensus badge and a link to the top paper. The neuromyth corrections apply with or without a key. PRIVACY.md says what is sent and where results are kept.

### Fixed — the extension could read every website

- **v3.5.0.0 injected its page reader into every site you visited.** Chrome's install prompt therefore said it could read your data on all websites, and the same match let the extension's background worker make logged-in requests to any site and read the replies. The reader is now injected only into the tab you are looking at, after you click the idstack toolbar icon. Canvas at `instructure.com` needs no click. A Canvas site on its own domain is requested for that site only, when you first click **Audit Entire Course** there, and Chrome asks you before granting it. The toolbar icon now opens the panel and no longer closes it.
- **The background worker took course-audit requests from any part of the extension, including the page reader it injected into every site, and fetched whatever course address it was given.** Web pages themselves could not message it. It now ignores messages that don't come from the extension's own pages. The course audit accepts only a bare `https` site address and a numeric course id before it requests anything with your Canvas login.

### Fixed — student-record pages, Modules pages, and Google Docs

- **Canvas pages that show student records were read like any other page.** Gradebook and SpeedGrader, grades, People (in a course or the whole account), groups, discussions, submissions, and Inbox are now refused, and the panel says why instead of auditing them. Other Canvas pages no longer fall back to reading the whole page body, and rubric text is now included. On a Canvas site outside `instructure.com`, only numeric `/courses/<n>` pages are read as Canvas; its other pages, such as the dashboard, are read like any web page.
- **A Modules page audited only its first item.** Every module item title is now read, including a course home shown in Modules view.
- **Google Docs were read from the editor's rendered page.** The extension now downloads the document's plain-text export with your Google login, waits at most 10 seconds, accepts only plain text, and says so when a document can't be exported. Published (`/d/e/`) documents are not fetched.

### Fixed — the course audit read at most 50 assignments and hid failures

- **Courses with more than 50 assignments were silently cut short.** The crawler now follows Canvas's pagination to the end, up to 10 pages (500 assignments), and says so when a course has more. A failed request or an unexpected response now stops the audit with an error. It used to become an empty assignment list, so the audit ran as if the course had no assessments.
- **The course prompt could cut an assignment off partway through.** It keeps its 20,000-character budget but fills it with whole assignments, and its header now states how many of the course's items are shown in full.

### Fixed — empty pages, malformed answers, slow requests, and the API key in the URL

- **An empty or unreadable page was still audited.** Pages with fewer than 10 words are refused before anything is sent, with the reason when the extension knows it (for example, a tab it cannot read). A course with no syllabus text and no assignments is refused too. Both checks also apply in demo mode.
- **A malformed answer from the model was saved and could crash the results view.** An answer must contain a list of findings before it is saved or shown.
- **A slow model request had no limit of its own.** It now stops after 25 seconds with a message that says so.
- **Your API key travelled in the request URL.** It is now sent in a request header.

### Fixed — the side panel labelled, kept, or retried the wrong result

- **A result could carry the wrong page's name.** A page audit is now labelled with the page that was sent, not whichever tab is active when the answer arrives, and a course audit is labelled with the course. A slow tab read can no longer overwrite a newer one.
- **After an error, the previous result stayed actionable.** The error card now clears it and hides **Add to Dossier** and **Export .md** until the next successful audit. **Retry** re-runs the audit you started, page or course, instead of always running a page audit. If the tab now shows a different course, or no course, Retry goes back to the ready screen instead of auditing it.
- **A thumbs-up or thumbs-down vote also removed Audit Another Page.** Now only the vote buttons go.
- **The copy buttons did not report a refused clipboard.** One said "Copied!" anyway and the other failed silently. Both now say "Copy failed".
- **The results view crashed on findings that were not a list, on empty entries, or on a tier that was not text.** It now handles all three.

### Fixed — evidence labels disagreed with `evidence/references.md`

- **The extension's tier scale put randomized trials in T2 and called T3 observational.** Its labels now match idstack's scale, T1 meta-analyses and RCTs through T5 expert opinion, and both prompts give the model that scale.
- **Demo findings and the course prompt cited studies idstack does not hold, or held them at the wrong tier.** Biggs (1996) is now `[Alignment-1] [T5]`, not `[Alignment-3]` at T2. The non-existent `[Cognitive-2]` is replaced by `[CogLoad-1]` and `[CogLoad-6]`, which exist. Carpenter (2022), Sweller (2011), and Wood (1976), none of which are in `evidence/references.md`, are replaced by studies that are. An unused list of evidence domains that cited unreferenced studies is removed.
- **The page prompt asked for a `suggestion` severity, which idstack does not use.** It now asks for `critical`, `warning`, or `info`.

### Fixed — the Chrome extension's privacy promises did not match what it does

- **The Settings panel promised that no student data is "ever collected, retained, or used for model training."** None of that held. On a Canvas page the extractor did not recognize, such as Gradebook, People, Inbox, or a discussion, it read the whole page. The panel also points you to a free Google AI Studio key, whose terms let Google use submitted content to improve its products and let human reviewers read it. The extractor now refuses those pages (see above), and the panel says what is sent, to whom, and what Google's free tier allows.
- **"Leave blank to use the built-in free demo tier" described a service that does not exist.** Without a key, every audit returns the same sample findings, whatever the page says. The panel, README, and PRIVACY.md now say so.
- **PRIVACY.md said the API key is stored with `chrome.storage.local`.** The code uses `chrome.storage.sync`, which Chrome copies to your Google account when sync is on. The policy now says that. It also discloses that the last 20 audit results are kept in `chrome.storage.local` and that the side panel loads its fonts from Google Fonts. It no longer claims that the extension never touches rosters or grades, or that its design is FERPA-compliant. The README's "Is my data safe?" answer now points to it for the extension.
- **Correction to the v3.5.0.0 notes.** They said the course crawler audits "syllabi, modules, assignments, discussions, quizzes". It requests the syllabus and assignments only. README repeated the claim, along with a course "dashboard" and a JSON export that do not exist, and is fixed. The v3.5.0.0 entry is left as released.

### For contributors

- **The mutation suite refuses a mutation that changes nothing.** Two cases whose anchors had gone stale kept reporting GUARDED because nothing checked that the mutation had edited anything. The suite now copies the repo once into a snapshot that its baseline smoke run vouches for, and stops on any mutation that leaves the copy unchanged. It grows from 36 cases to 108.
- **The retired-CLI sweep now covers `docs/superpowers/`.** `--exclude-dir=superpowers` matched that name at any depth and exempted every committed spec and plan.
- **The extension tests run the shipped code.** They used to load hand-copied `.cjs` twins, which are gone, and `test-extension.sh` fails if one comes back. `test/extension-harness.mjs` stubs the Chrome APIs and a small DOM, so the tests import the shipped modules and now also run the background worker, storage, and side panel. `test/test-evidence-labels.mjs` checks every citation and tier against `evidence/references.md`. `test/test-disclosures.mjs` checks the side panel, PRIVACY.md, and README against the shipped code.
- **The release workflow pins Node 22**, as the test and mutation jobs already did, and `test-extension.sh` stops with a clear message on a Node too old to import the modules (it needs 20.19+ or 22.7+). The extension suite also has its own CI step, so its full failure output shows.
- **`bin/package-extension.sh` names the zip from `extension/manifest.json`** and leaves the dev-only `icons/generate-icons.js` out of it. The side panel's version badge is tested against the manifest.

## v3.5.1.0 (2026-08-29)

Fixes three defects on idstack.org that only show up on a phone, and repairs the test harness that
was supposed to be catching them. No skill behavior changes.

To update: `cd` into your idstack clone, then `git pull && ./setup`.

### Fixed — every mutation in the suite was passing vacuously

- **`test/mutation-test.sh` reported a perfect score while proving nothing.** Its `fresh()` helper
  copies the repo into a throwaway directory per mutation, and `extension/` was not on the copy
  list. So `test/test-extension.sh` failed on every copy before any mutation was applied, and
  because `expect_fail` only checks that smoke-test exits non-zero, all 36 mutations reported
  GUARDED whether or not their guard worked. The suite that exists to prove the other tests work
  had been unable to fail since the extension landed.

  `extension` is now copied, and a null-mutation control runs first: it aborts the whole suite if
  an unmutated copy is already red, because that is the state in which every GUARDED below it is
  meaningless. Verified by removing the fix again and watching the control fire.

### Fixed — idstack.org on a phone

- **Every content section sat under the notch.** The responsive pass added `viewport-fit=cover`,
  which extends the page into the display cutout, then gave the safe-area inset to the nav, hero
  and footer but not to `.section` — which wraps the evidence, pipeline, output, install and
  what's-new regions. On a notched phone in landscape the install command ran under the cutout.
  The four containers now share one rule, so a fifth cannot be added without the gutter.
- **Touch targets were below the 44px floor, inconsistently.** The page carried three ad-hoc
  minimums (36px, 40px, 42px), and the footer controls applied theirs only below 480px, leaving
  every width above that — tablets and desktop included — at 36.6px. One `--tap-min` token now
  applies at every width.
- **A viewport clip was hiding overflow rather than preventing it.** `overflow-x: clip` on
  `html`/`body` suppressed horizontal scrolling, which also meant a real overflow became content
  the reader could not reach instead of a visible bug. The grid tracks that actually contain long
  install commands now size with `minmax(0, …)`, and the clip is gone: measured clean at 11
  viewport widths from 320px up.

### Added — the landing page is now tested by rendering it

- **`test/test-rendered-landing.js`** loads `docs/index.html` in headless Chrome and asserts what
  the page does at 11 widths: no sideways scroll, every control at least 44px, the pipeline and
  output grids collapsing at their breakpoints, the nav sticky and all its links reachable. It
  adds no npm dependency (Chrome over CDP with node's built-in `fetch` and `WebSocket`) and skips
  loudly when no browser is present. It does require node 22.4+, which is where the global
  `WebSocket` becomes available; CI pins node 22 for exactly this reason.

  The existing suite checks CSS as text, which can only forbid the spellings someone thought of.
  Six kinds of edit shipped a broken page past it — a selector list, an `:is()` wrapper, an
  `@container` wrapper, a print-only media query, a media query nested inside a desktop one, and a
  `<style>` block inside an HTML comment. All six fail the rendered suite. Both run: the text one
  is fast and names the exact rule, the rendered one cannot be talked around.

### Fixed — the responsive guard had holes in it

- Assertions accepted the regressions they existed to catch: `(clip|hidden)` allowed the
  `overflow-x: hidden` that breaks the sticky nav, `grid-template-columns: 1fr` matched the
  `1fr 1fr` it forbids, a `--tap-min` existence check passed while a later rule shipped 30px
  targets, and a `@media` regex spanned block boundaries so a rule could move to another
  breakpoint unnoticed. Each is now pinned and carries a mutation.
- Guards no longer fail correct changes: adding a fifth container to the shared gutter rule, or
  reformatting `minmax(0, 1fr)`, used to fail a page that renders identically.

### Changed

- **CI declares its node dependency.** Both jobs install node rather than relying on the runner
  image. Without it the landing-page suites skip, which in the mutation job means nine mutations
  silently report NOT-GUARDED.
- **Landing page type simplified.** 12 of 19 fluid `font-size: clamp()` declarations varied by at
  most 1.12px across their whole range — a fixed value written in three terms — and are now fixed
  values. The 7 that move meaningfully stay fluid. `DESIGN.md` records the rule and the 44px
  target figure.
- **Documentation corrected** where it disagreed with the code: the smoke-test assertion count,
  the suite tables in `CLAUDE.md` and `CONTRIBUTING.md`, and the claim that every suite sources
  `test/test-helper.sh` (the two node suites cannot).

## v3.5.0.0 (2026-08-16)

Adds the native Chrome Side Panel extension for Canvas LMS and web course audits, the Course Dossier compiled Markdown export, and resolves open issues in learnings log management and test coverage.

To update: `cd` into your idstack clone, then `git pull && ./setup`.

### Added — Chrome Extension (No-Terminal Mode) & Canvas Course Crawler

- **Native Chrome Side Panel extension.** Audits course pages directly inside Canvas LMS, Google Docs, or web syllabi. Evaluates cognitive demand across Bloom's levels, assesses constructive alignment against course outcomes, provides T1–T5 evidence citations, and generates 1-click improved rubrics.
- **Background Canvas Course Crawler.** When viewing a Canvas course home or modules list (`/courses/:id`), idstack can audit the entire course hierarchy (syllabi, modules, assignments, discussions, quizzes) using your active browser session without requiring developer API tokens or command-line tools.
- **Multi-Page Course Dossier & Compiled Markdown Export.** Incrementally collect audits across multiple course pages into an active Course Dossier drawer. Compiles into a single structured institutional deliverable (`.md`) or copies to the clipboard with executive summaries, cognitive demand matrices, and empirical citations.
- **Automated Web Store Packaging.** Added `bin/package-extension.sh` to package clean `.zip` archives into `build/` for Chrome Web Store distribution.

### Fixed — Learnings log atomicity & cross-project search precedence

- **Atomic delete in `bin/idstack-learnings-delete` (#60).** Truncating in-place risked corrupted or lost learning records on mid-write interrupts. Deletions now write via `tempfile.mkstemp`, preserve original file mode permissions (`shutil.copymode`), and perform atomic `os.replace` with cleanup on exception.
- **Local-over-global precedence in `bin/idstack-learnings-search` (#61).** Under `--cross-project`, global entries previously won when `--limit` truncated matches. Sources are now ordered global-first, local-last so local learnings take precedence across both Python and shell fallback search paths.
- **Test coverage gaps closed (#62).** Added test coverage in `test/smoke-test.sh` for `bin/idstack-slugify` implicit and explicit (`-`) stdin pipelines and emoji/non-ASCII character stripping, and `bin/idstack-migrate` raw fallback on malformed JSON manifests. Corrected `bin/idstack-learnings-delete` header comment.

## v3.4.0.1 (2026-08-07)

Accuracy pass over the public surfaces before sharing the project more widely. No skill behavior changes.

To update: `cd` into your idstack clone, then `git pull && ./setup`.

### Fixed — three evidence cards claimed better evidence than idstack holds

- **Two cards on idstack.org advertised T2 for domains whose strongest reference is T3**, and a third advertised T5 for a domain that bottoms out at T4. Needs Analysis showed `T2–T5` when all 7 of its references are T3; Evaluation Models showed `T2–T5` against an actual `T3–T5`; Online Course Quality Frameworks showed `T1–T5` against an actual `T1–T4`. The other eight cards were correct, and every study count already matched.

  Overstating a tier is the one inaccuracy this project cannot ship — labelling evidence honestly is the entire claim. The cards are no longer hand-maintained: `test/check-evidence-cards.py` derives every count and tier span from `evidence/references.md` and smoke-test fails on any disagreement, naming the domain and flagging when a card overstates. Two mutations pin it, one per direction (tier drift, count drift).

### Fixed — PRIVACY.md did not disclose two outbound calls

- **`/idstack:course-export` uploads to Canvas and the privacy policy never said so.** PRIVACY.md stated "No data is sent to external servers by idstack" and carved out only `/idstack:course-import` *fetching* from Canvas. But `course-export` POSTs modules, pages, assignments, and discussions to the Canvas instance you point it at. That is your institution's server rather than ours, and it only runs when you invoke the skill and confirm the target course, but an undisclosed upload in a privacy policy is a defect regardless of where the bytes land.
- **The hourly update check was also undisclosed.** `bin/idstack-update-check` runs `git fetch` against this repository. It carries nothing but the fetch and never touches course data, and it only runs for git installs, but it is a network call and now says so.
- Both are listed under Third-party services. Audited by enumerating every outbound host across `bin/`, `templates/`, and `skills/`: the Canvas API and that `git fetch` are the only two.

### Fixed — the Windows install path could not work

- **`README.md` told Windows users to open PowerShell and run `./setup`.** `setup` is an extensionless bash script; PowerShell cannot execute it, and no `.ps1` ships. The ZIP instructions now name the shell that works (WSL or Git Bash) and say why PowerShell does not. This lived in the collapsed "Download ZIP" block, the path written for people who cannot use `git clone`.

### For contributors

- `ROADMAP.md` claimed "18 mutations" against an actual 24. The count is gone rather than corrected, so it cannot drift a third time; run the suite to see the number.
- `TODOS.md`'s landing-page demo item described a "See it work" transcript section that a redesign had already removed, so the task read as an upgrade to something that no longer existed. Rewritten against the page as it stands.
- v3.4.0.0 was merged but never tagged, so `.github/workflows/release.yml` never fired and GitHub still listed v3.3.0.4 as the latest release. Tagged retroactively at its merge commit.

## v3.4.0.0 (2026-08-06)

idstack is a Claude Code plugin now, and only that. The OpenAI Codex CLI target that shipped in v2.5.0.0 is removed, and the Gemini CLI target that was planned is off the roadmap. Nothing about the 11 skills, the evidence base, the manifest schema, or the report contract changes.

To update: `cd` into your idstack clone, then `git pull && ./setup`. Restart Claude Code afterward — plugins load at session start.

### Removed — the second CLI target

- **Codex CLI is no longer supported.** `./setup` no longer detects `codex` on `PATH`, and the `--codex` / `--no-codex` flags are gone (passing either is now an unknown-argument error). `dist/codex/` is deleted, along with the repo-root `AGENTS.md` and `templates/agent-context.md`, the file it was generated from.
- **If you had the Codex install, `./setup` will not clean it up** — it no longer knows those paths, and with `dist/codex/` deleted the symlinks it created now dangle. Remove them yourself:

  ```bash
  rm -f "${CODEX_HOME:-$HOME/.codex}"/skills/idstack-* "$HOME/.agents/plugins/idstack"
  ```

  For a `--local` install the same two live under the project: `./.codex/skills/idstack-*` and `./.agents/plugins/idstack`.
- **Gemini CLI support is off the roadmap.** It was never implemented; the ROADMAP and TODOS entries planning it are removed.

### Changed

- **`bin/idstack-gen-skills` takes no `--target`.** One output layout, `skills/<name>/SKILL.md`. A caller passing `--target all` now exits 2 — `setup` and `test/mutation-test.sh` were updated.
- **`$_IDSTACK` resolution dropped two paths.** `~/.agents/plugins/idstack` and `~/.agents/skills/idstack` existed only for the Codex install layout. The chain is now `CLAUDE_PLUGIN_ROOT`, `IDSTACK_HOME`, then the Claude Code marketplace cache. All five copies move together: the canonical snippet, the preamble's three inline blocks, and the longhand copy spliced from `templates/manifest-schema.md`.
- **The preamble's Interaction Conventions no longer describe two hosts.** `AskUserQuestion`, `Agent`, and `Skill` are still named as concepts, and `Agent`'s inline fallback stays — it is genuinely absent from some skills' `allowed-tools`. What goes is the per-CLI translation rule that told the model to rewrite `/idstack:foo` as `$foo`. `/idstack:pipeline`'s degradation branch now prints `/idstack:<skill>` instructions and fires on a failed `Skill` call rather than on a host without the tool.

### For contributors

- **A regression gate replaces the Codex assertions.** smoke-test lost the 47 assertions covering the Codex bundle and gained 7: `dist/`, `AGENTS.md`, and `templates/agent-context.md` must not exist; the generator must accept no `--target`; the resolve snippet and preamble must not carry the `~/.agents` fallbacks; and a repo-wide grep must find no `codex`/`gemini` outside `CHANGELOG.md`. That last one is the assertion that matters — a green suite proves nothing once you delete the checks that were doing the looking. 393 → 353 assertions.
- **One deliberate exemption in that sweep.** `test/smoke-test.sh` and `test/test-version-classifier.sh` credit "Gemini Code Assist", the PR-review bot that flagged the version classifier on #15, #19, #20, and #21. That attribution is why those cases exist and has nothing to do with the CLI, so it stays. It is exempted by a per-line `IDSTACK_CLI_LEAK_ALLOW` tag, not by filtering the bot's name as a string — the first draft did the latter, which silently exempted that string everywhere and would have let an untagged capability claim carrying it through anywhere in the repo. Mutation 17 pins the difference.
- `test/mutation-test.sh`'s `regen()` called `--target all` under `|| true`. Left alone, the flag removal would have turned every regeneration into a silent no-op, and the mutations would have been caught by the staleness gate instead of by the assertions they exist to exercise. Fixed. Its fixture now also copies `CLAUDE.md`, `CONTRIBUTING.md`, `DESIGN.md`, and `ROADMAP.md` so the new sweep can see them.
- `test/test-setup.sh` no longer passes `--no-codex`, and `test/integration-test.sh` no longer builds `dist/` and `AGENTS.md` into its sandbox.
- Four new mutations prove the gate bites: a reference reintroduced into README, an empty `dist/` directory (which the content grep alone would miss), an untagged reference inside `docs/index.html` — the one file carrying legitimate tagged lines, so this catches a future "simplification" from exempting lines to exempting the whole landing page — and a capability claim that happens to carry the review bot's name. Mutation suite 18 → 22.
- `regen()` in the mutation suite no longer swallows a generator failure. A failed regeneration means the mutation trips smoke-test's staleness gate instead of the assertion it exists to exercise, and every GUARDED line after it is meaningless. It now aborts loudly.

## v3.3.0.4 (2026-08-06)

No user-facing change — this release is test coverage for the two scripts a user runs when something has gone wrong.

### For contributors

- **`bin/idstack-doctor` now has execution coverage.** It had none: smoke-test checked only that the file existed and parsed. Since doctor's entire job is telling a user why `/idstack:<skill>` is missing, every branch it prints is one somebody acts on. 13 cases covering both missing manifests, an unparseable `plugin.json` (doctor parses it as JSON, so a regex-shaped test would miss this), missing `SKILL.md`, absent `claude` as a WARNING rather than a failure, installed-but-disabled, not-installed, all three legacy-conflict shapes, and an unrecognized directory being warned about rather than claimed.
- **`bin/idstack-status --readiness` now has coverage** — roughly 100 lines deciding whether a course is fit to export. Each threshold is probed at its own boundary with the other two held passing (quality 70 vs 69, accessibility 80 vs 79, red-team 0 vs 1 critical), because a fixture failing everything at once still passes when a single constant is wrong. The WCAG Level-A override is asserted in both places it is implemented; removing either one alone leaves the other reporting.
- **One shared assertion helper.** Nine suites each carried their own `PASS`/`FAIL`/`TOTAL` and copy of `check()`, and they had drifted: two spelled it `assert`, and one ran assertions with `>/dev/null 2>&1` and printed a bare `FAIL` — a red CI run that said something broke but not what. `test/test-helper.sh` owns it now. Two suites keep a differently-shaped wrapper, named so they cannot shadow the shared one. smoke-test asserts no suite regrows private counters, and a mutation proves that guard works.
- Test suites 9 → 11 in CI. smoke-test 371 → 393 assertions, mutation suite 14 → 18.

## v3.3.0.3 (2026-08-06)

To get this fix: `cd` into your idstack clone, then `git pull && ./setup`. Restart Claude Code afterward — plugins load at session start.

### Fixed — searching learnings by type returned nothing without python3

- **Only affects machines without python3.** `bin/idstack-learnings-search` falls back to `grep` when python3 is absent, and that fallback filtered on `"type":"technical"` while `bin/idstack-learnings-log` writes `"type": "technical"` — `json.dumps` puts a space after the colon. So `--type` matched nothing idstack had ever written and returned zero results rather than filtering. The pattern now tolerates whitespace around the colon. Found by writing the first test that ever exercised the fallback (#43, redone as #63).
- A keyword beginning with `-` was passed to `grep` without an end-of-options `--`, so it was read as an option bundle rather than a search term (#38).

### For contributors

- The grep fallback existed in two byte-identical copies and had zero coverage, which is why a bug could sit in it unnoticed. Collapsed into one `search_fallback` function with four assertions driving it via a PATH with no python3.
- First behavioral coverage for `bin/idstack-learnings-delete` (#41), `bin/idstack-learnings-promote` (#37), `bin/idstack-learnings-search` flags (#42), and three untested branches of `bin/idstack-timeline-log` (#47). `test/integration-test.sh` 25 → 48 assertions.
- #47 also loosened an existing timeline-count assertion from `-eq 2` to `-gt 1`, which passes when four of five writes are lost; restored to an exact count.
- These were the last mergeable PRs from the May/June bot queue. CI had never run on any of them — all were updated against main and passed the full matrix before landing.

## v3.3.0.2 (2026-08-06)

To get these fixes: `cd` into your idstack clone, then `git pull && ./setup`. Restart Claude Code afterward — plugins load at session start.

### Fixed — learnings search returned wrong results for apostrophes

- **Searching your learnings for a term with an apostrophe returned the wrong answer, silently.** `bin/idstack-learnings-search` spliced `$SOURCES`, `$TYPE`, `$KEYWORD` and `$LIMIT` straight into Python source. A search for `Bloom's` or `learner's` made that source a SyntaxError, `2>/dev/null` swallowed it, and the script fell through to a `grep` fallback that has no `--type` filter — so it answered with a record of the wrong type rather than failing. In a tool for instructional designers, those are ordinary search terms. The values now travel as `sys.argv` arguments, and a non-numeric `--limit` falls back to 3 instead of reaching `tail -"abc"`. This is the same defect class v3.3.0.0 fixed in `bin/idstack-status`; that pass missed this file. Thanks to the Jules bot run that flagged it (#33).
- **A malformed payload could corrupt the manifest.** `bin/idstack-manifest-merge` validated that the *manifest* root was a JSON object but never checked the *payload* root, so a bare JSON array merged in cleanly and surfaced much later as `AttributeError: 'list' object has no attribute 'get'` inside `bin/idstack-status --readiness`. It now rejects a non-object payload with exit 1 (#48).

### For contributors

- `test/test-manifest-merge.sh` covers non-object payload roots (list and string): 21 → 23 assertions.
- Closed 15 stale bot PRs from May/June that the v3.3.0.0 audit had already superseded, that duplicated a better sibling, or that were incorrect (deleting live migration code, converting a clean exit into a traceback, a benchmark that does not reproduce, and one whose pty assertion deadlocks `smoke-test.sh` under CI).

## v3.3.0.1 (2026-08-05)

To get this fix: `cd` into your idstack clone, then `git pull && ./setup`. Restart Claude Code afterward — plugins load at session start.

### Fixed — skills no longer suggest commands that don't exist

- **Welcome-back and next-step messages named unrunnable commands.** v3.3.0.0 banned bare `/skill` references because they resolve in neither CLI, and fixed them in `bin/idstack-status`. The guard enforcing it matched only backticked refs, so three plain-prose examples in the preamble's context-recovery section survived — and the preamble is spliced into all 22 skill files. The model copied their shape and told users things like "Based on your progress, /assessment-design is the natural next step." Typing that does nothing. Landing inside the context-recovery message v3.3.0.0 had just repaired made it the first thing a user saw once welcome-back messages started working again. Now namespaced; on Codex the existing translation rule renders them as `$<skill>`.

### For contributors

- The smoke-test guard now matches a bare `/skill` in any command position, not only inside backticks, and scans skill bodies with frontmatter still exempt (`description:` is picker prose, not a command). Suite count unchanged at 371.
- `test/mutation-test.sh` gained a case that reintroduces an unbackticked bare reference into the preamble and asserts smoke-test fails: 14 mutations, 14 guarded.

## v3.3.0.0 (2026-08-04)

To get these fixes: `cd` into your idstack clone, then `git pull && ./setup`. Restart Claude Code afterward — plugins load at session start.

### Fixed — course memory, pipeline orchestration, re-run detection

A full audit of the toolchain surfaced a set of bugs that broke user-visible behavior, some since their features shipped:

- **Context recovery never ran on Python < 3.12.** The session-memory script embedded in every skill contained an f-string with nested same-type quotes — a SyntaxError on macOS system python3 (3.9) that died silently. Welcome-back messages, quality-score trends, and next-skill suggestions now work, and a new test suite runs the block on Python 3.9 and 3.12 in CI so the class of failure can't ship again.
- **`/idstack:pipeline` invoked child skills with an unnamespaced name** that never resolved in Claude Code. The orchestrator now uses `skill: "idstack:<name>"`, logs its own completion to the timeline, and its status table and prompts use `/idstack:` forms the Codex translation rule can strip.
- **Re-run detection was dead in five skills** (assessment-design, course-builder, course-export, course-import, course-quality-review): their "update or start fresh?" checks looked up manifest section names that don't exist. Corrected to the canonical names; smoke-test now bans the drifted tokens.
- **`$_IDSTACK` resolution missed the marketplace cache** in `learn` and `course-export` — the way most users are installed — so their `bin/` calls pointed at a nonexistent directory. All bash blocks now splice one canonical resolution snippet (new `{{IDSTACK_RESOLVE}}` generator placeholder), re-derived per block because blocks run in separate shells.
- **`bin/idstack-status` blanked the dashboard** when the course name contained an apostrophe (shell text interpolated into Python source). The name now travels via the environment; readiness failures print a message instead of vanishing. `course-import` counts as a pipeline entry for next-step suggestions.
- **`bin/idstack-doctor` could report a broken install as healthy.** Its enabled-check read a fixed 4-line window of `claude plugin list`, so when another plugin was listed right after idstack, the neighbour's `enabled` line was attributed to idstack — a disabled install diagnosed as "installed and enabled". The check is now scoped to idstack's own entry. Doctor also parses the plugin version as JSON rather than by regex, and `--local` no longer scans `$HOME`.
- **`setup`**: `--keep-legacy` is honored in all legacy-removal paths (was 1 of 3); `--local` no longer touches `$HOME/.claude/plugins`; `claude plugin` failures error loudly with manual-recovery steps instead of aborting silently.

### Changed

- course-quality-review, course-export, and learning-objectives now write their manifest sections through `bin/idstack-manifest-merge` (atomic, section-scoped, preserves every other section). needs-analysis and course-import keep the Read-modify-Write path — both write several co-owned sections in one pass, which whole-section merge cannot express — and each now documents why.
- `bin/idstack-migrate --init` creates a canonical manifest with every section at its default. Three skills told the user to run `idstack-migrate` to create one when running standalone; it was a no-op on a missing file, so the merge that followed died with exit 4 and standalone results were silently never persisted. The skeleton comes from running the existing migration chain over a minimal seed, so there is no second definition of "canonical".
- learning-objectives reports gained the required "Top recommendations" section; `[Alignment-1]` is now correctly cited as T5.

### For contributors

The audit found the test suite had never run automatically, and that some of it was not testing what it appeared to test. Both are fixed:

- Logic that was duplicated or inlined and therefore untestable now lives in `bin/lib/` and is sourced by its callers: `version-classify.sh` (shared by `setup` and `bin/idstack-doctor`) and `plugin-status.sh` (the `claude plugin list` parser). Their unit tests exercise the shipped code rather than a copy — the version classifier had drifted across three PRs while a mirrored test passed green.
- **CI.** New GitHub Actions `test.yml` runs all eight suites on push and PR — seven in a matrix job (ubuntu + macos, Python 3.9 + 3.12 — 3.9 is the leg that catches the context-recovery class of bug), plus the mutation suite in its own job. `release.yml` refuses to publish unless the tag, `VERSION`, `plugin.json`, and `CHANGELOG.md` agree and the smoke test passes.
- **`./setup` is now tested** — 17 behavioral tests covering flag parsing, scope selection, all three legacy-cleanup shapes, and failure handling, run against a repo copy with a fake `$HOME` and a stub `claude`. It previously had no coverage at all while the smoke test spent 14 assertions on landing-page CSS.
- **A mutation suite proves the guards work.** `test/mutation-test.sh` reintroduces each of the 13 defects fixed here into a throwaway copy and asserts the guarding test fails. This is what was missing: the version-classifier suite passed green while testing a local copy of the classifier rather than the shipped code, and `gen-skills` counted a placeholder-less template as neither generated nor failed.
- smoke-test grew from 272 to 371 assertions (version agreement, canonical section names, `/idstack:` namespacing, resolve-snippet lockstep, v1.1 migration, `bash -n` on every script) and prints failure diagnostics instead of a bare FAIL; integration-test proves it leaves the working tree untouched.

## v3.2.0.0 (2026-05-14)

### Fixed — Claude Code install uses the plugin marketplace flow

`./setup` registered the plugin by symlinking the repo into `~/.claude/plugins/idstack`. Current Claude Code (2.1.x) does not discover plugins from bare symlinks — it requires marketplace registration — so `claude plugin list` showed nothing and `/idstack:<skill>` never appeared in the slash-command picker. New Claude Code users could not install idstack.

- **`.claude-plugin/marketplace.json`** — new one-plugin marketplace manifest (`source: "./"`), the manifest the install flow requires.
- **`setup`** — the Claude branch now runs `claude plugin marketplace add` + `claude plugin install --scope <user|project>` (both idempotent; `--local` maps to project scope). Detects a missing `claude` on `PATH` and prints manual steps. Removes the now-vestigial bare symlink from older installs (only ever a symlink, never a real directory). Codex install path unchanged.
- **`bin/idstack-doctor`** — self-locates the repo and checks the real signal: `claude plugin list` for `idstack@idstack` installed and enabled, plus the plugin and marketplace manifests. Legacy-conflict detection retained.
- **`templates/preamble.md`** — `$_IDSTACK` detection no longer falls back to the removed bare symlink; the last-ditch branch resolves the marketplace cache directory. All 22 skill files regenerated.
- **`test/smoke-test.sh`** — `$IDSTACK_DIR` self-locates the repo instead of assuming `~/.claude/plugins/idstack`.

The install command in the README and on idstack.org changes from `git clone … ~/.claude/plugins/idstack && …` to `git clone … && cd idstack && ./setup`.

### Changed — idstack.org SEO and landing-page copy

- **Discoverability.** Added `docs/robots.txt` and `docs/sitemap.xml`; the `SoftwareApplication` JSON-LD gained `softwareVersion`, `datePublished`, and `dateModified`; the `<head>` announces the GitHub releases Atom feed.
- **Evidence section redesign.** The per-domain bar graph that counted studies is replaced with eleven short descriptions of what each body of evidence claims, plus a compact tier legend.
- **Branded OG share card.** `docs/og-image.png` regenerated against the current design system; `docs/og-template.html` added as the regenerable source.
- **Language pass.** Evidence-card copy, four other landing-page lines, and AI-language tells across the repo's other Markdown were rewritten to drop negative parallelism, metaphor stacking, and marketing clichés.

### Notes

- No manifest schema, path, or API changes. Minor version bump: the installer mechanism changed and the landing page got substantive work, but nothing breaks existing course folders or downstream skills.
- Claude Code copies marketplace plugins into a versioned cache; a re-run of `./setup` refreshes it on a version bump. For live plugin development, use `claude --plugin-dir <repo>`.

## v3.1.0.0 (2026-05-13)

### Added — `DESIGN.md` and design-system reconciliation

The visual system that ships in the report stylesheet and the landing page is now documented at the repo root in `DESIGN.md`. Skills, contributors, and reviewers read it before touching anything visual. `CLAUDE.md` and `AGENTS.md` route to it.

- **`DESIGN.md` at the repo root.** Source of truth for fonts, colors, spacing, border radii, motion timing, and aesthetic direction. North-star is **Proof** — the artifact should read like a peer-reviewed clinical reference. Includes anti-patterns to never ship and a dated decisions log.
- **Web fonts swapped to publication-grade.** Source Serif 4 (display + body), Public Sans (UI/labels/badges), JetBrains Mono (citations/IDs/code), loaded via Google Fonts `<link>` in `docs/index.html`, `templates/report.html.tmpl`, and `templates/index.html.tmpl`. System-font fallbacks preserved so pages stay legible offline.
- **Palette shift: ivory replaces parchment.** Background goes from `#fbfaf6` (parchment-warm) to `#faf8f3` (pristine ivory). Reads as "good paper," not "old book."
- **Second annotation color added.** Prussian blue `#1d4a5e` joins library-stamp red `#7a1f1f`. Links and citation cross-references now use blue; the kicker / primary marks stay red. Mirrors the two-pen academic-editor convention.
- **Sharper corners across the surface.** Finding cards and other card surfaces are now `border-radius: 0`. Buttons, badges, chips, install snippets normalize to `2px`. The publication signal at the expense of consumer-SaaS softness.
- **Tier-badge weights amplified.** T1 / T2 render bold (the strongest evidence reads heaviest); T5 stays light grey (expert opinion reads weakest). Hex values unchanged.

### Changed

- `templates/assets/idstack.css` — reconciled to `DESIGN.md` tokens (ivory bg, prussian-blue links, sharp finding cards, new font tokens). Shipped to every course folder as before.
- `docs/index.html` — same token swap; UI chrome (eyebrows, badges, copy button, footer form, brand-beta, severity chips, pipeline labels) now uses Public Sans via `--font-ui`.
- `templates/report.html.tmpl` / `templates/index.html.tmpl` — `<head>` now includes Google Fonts preconnect + stylesheet link for Source Serif 4 / Public Sans / JetBrains Mono.
- `CLAUDE.md` / `AGENTS.md` (via `templates/agent-context.md`) — new **Design system** section instructing skills to read `DESIGN.md` before any UI decision.

### Notes

- No path, manifest, or API changes; minor version bump because the design system is now load-bearing for new skills and reviewers.
- Reports written by older versions still render correctly with the new stylesheet — the existing class hooks (`finding sev-{severity}`, `tier-badge tier-T{N}`, `sev-badge`, `citation`) are unchanged.

## v3.0.0.0 (2026-05-13)

### Changed — branded HTML reports + per-course export folder

The human-facing report format is now HTML. The container is now a per-course folder. Every artifact that belongs to a course — every per-skill report, the pipeline dashboard, the bundled stylesheet, and any LMS packages — lives under one self-describing folder: `.idstack/exports/<course-slug>/`. Zip the folder to hand the whole deliverable to a stakeholder.

- **HTML replaces Markdown for the human view.** Every skill that produces findings now writes a branded, self-contained HTML report at `.idstack/exports/<course-slug>/<skill>.html`. Visual contract: `templates/report.html.tmpl` (the HTML skeleton) plus `templates/assets/idstack.css` (the brand stylesheet). Content contract is unchanged: observation → evidence → why-it-matters → suggestion, severity (`critical|warning|info`) and evidence tier (`T1`–`T5`) on every finding.
- **Brand stylesheet matches `idstack.org`.** Scholarly serif body, ink-on-parchment palette, severity-colored finding cards (rust/amber/slate), tier badges weighted by strength (T1 heaviest, T5 lightest), citation marks in mono. Print-friendly. Auto light/dark via `prefers-color-scheme`. No JavaScript, no external fonts, no network — open and read.
- **Course folder, by name.** `<course-slug>` is derived from `project_name` via `bin/idstack-slugify` (NFKD-fold, lowercase, kebab-case, ASCII-safe; empty input → `untitled-course`). Renaming a course's `project_name` moves future exports to a new folder; older folders are left in place.
- **`/idstack:pipeline` produces a course dashboard.** `.idstack/exports/<course-slug>/index.html` carries readiness scores (Quality / Accessibility / Red-team confidence), a pipeline status table with links to every per-skill report, top cross-cutting issues, evidence themes, the LMS artifact list, and a where-to-start pointer. Same structure as `templates/index.html.tmpl`. Replaces the old `pipeline.md` aggregate.
- **LMS packages move into the course folder.** `course-export.imscc` and `scorm-export.zip` now write to `.idstack/exports/<course-slug>/`, not the root `.idstack/`. The `export_metadata.destination` field reflects the new path.
- **`course-export` now writes a report.** Previously the only pipeline skill without a human-facing report. Now produces `.idstack/exports/<course-slug>/course-export.html` alongside the LMS package.
- **`bin/idstack-status` reads the new layout.** Surfaces the dashboard first, then per-skill HTML reports, then LMS packages — all from the course folder. Auto-resolves the slug from `project_name`; falls back to the only `.idstack/exports/*` subfolder when present.
- **`bin/idstack-slugify` is a new CLI helper.** Standalone bash + python3 script implementing the slug rule. Documented in `templates/manifest-schema.md`; called by every skill that writes a report.

### Added

- `templates/report.html.tmpl` — per-skill HTML skeleton (visual contract).
- `templates/index.html.tmpl` — course dashboard skeleton.
- `templates/assets/idstack.css` — branded stylesheet matching `idstack.org` tone.
- `bin/idstack-slugify` — `project_name` → course slug.
- `bin/idstack-gen-skills` now sanity-checks that the three new template files exist; fails loud if any is missing.

### Breaking

- `report_path` semantics moved from `.idstack/reports/<skill>.md` to `.idstack/exports/<course-slug>/<skill>.html`. Existing `.idstack/reports/*.md` files from previous runs are left in place but treated as legacy — re-run the pipeline (or any skill) to migrate. Manifest schema version is unchanged (still 1.4) since field shape is identical; only the path the field points to has changed.
- LMS package paths moved: `.idstack/course-export.imscc` → `.idstack/exports/<course-slug>/course-export.imscc`; `.idstack/scorm-export.zip` → `.idstack/exports/<course-slug>/scorm-export.zip`. Tooling and docs that hard-coded the old paths need updating.

### Notes

- `bin/idstack-status` reads from the new location; legacy `.idstack/reports/*.md` are not surfaced in the dashboard listing.
- Plugin manifest version bumped to `3.0.0.0` (major: breaking `report_path` semantics).

## v2.5.0.0 (2026-05-09)

### Added — OpenAI Codex CLI support

idstack now runs natively in OpenAI Codex CLI in addition to Claude Code. Same 11
skills, same evidence base, same `.idstack/` dual-output contract, same manifest
schema. The skill bodies are CLI-agnostic; small per-CLI shims handle interaction
primitives.

- **Multi-target generator.** `bin/idstack-gen-skills --target {claude|codex|all}`.
  Codex output goes to `dist/codex/` (committed, so `codex marketplace add` works
  directly from a clone). Claude output unchanged at `skills/<name>/SKILL.md`.
- **Frontmatter portability.** The `allowed-tools:` block is stripped from Codex
  output (Codex has no per-skill allowlist; tool restrictions are session-global
  via approval policy + per-MCP `enabled_tools`/`disabled_tools`).
- **Concept-name preamble.** New "Interaction Conventions" section in
  `templates/preamble.md` defines `AskUserQuestion`, `Agent`, and `Skill (cross-skill
  invocation)` as portable concept names. Skill bodies use the same wording in both
  CLIs; the preamble interprets the concept per-host. Same body, two hosts, no
  per-target text substitution.
- **Pipeline graceful degradation.** `pipeline` skill picks up a "If the Skill tool
  is NOT available" branch — Codex prompts the user to type the next skill name and
  resumes when they re-invoke `$pipeline`. The partial-run report is regenerated
  before stopping.
- **Codex bundle artifacts.** Top-level `AGENTS.md` (memory file generated from
  `templates/agent-context.md`) and 11 `dist/codex/skills/idstack-<name>/SKILL.md`
  files. All committed; all freshness-checked by smoke test. Skill discovery in
  Codex happens at `$CODEX_HOME/skills/<name>/SKILL.md` (Codex auto-discovers
  skills there) — no marketplace.json or `.codex-plugin/plugin.json` needed for
  v1 distribution. Marketplace publishing is on the v2.6 roadmap.
- **Multi-CLI install path detection.** Preamble path resolution and the in-skill
  `_IDSTACK` chain in `course-export` and `learn` now check, in order:
  `$CLAUDE_PLUGIN_ROOT`, `$IDSTACK_HOME`, `~/.claude/plugins/idstack`,
  `~/.agents/plugins/idstack`, `~/.agents/skills/idstack`. One install layout per
  CLI; same code finds either.
- **`setup` extended.** Auto-detects `codex` on PATH and creates a two-part Codex
  install: per-skill symlinks at `$CODEX_HOME/skills/idstack-<name>/` (Codex auto-
  discovers each skill) plus a whole-repo symlink at `~/.agents/plugins/idstack/`
  (so the in-skill `$_IDSTACK/bin/idstack-*` resolves via the preamble's path
  fallback chain). Force on with `--codex`, opt out with `--no-codex`. Existing
  Claude Code install is unchanged for users who don't have Codex CLI. Setup also
  detects pre-existing real directories at install targets and removes them before
  symlinking (avoids the `ln -snf` symlink-inside-dir footgun). Caught in PR
  review by Gemini bot.
- **Smoke test extended.** New checks for `dist/codex/` artifacts: bundle directory,
  marketplace.json validity, AGENTS.md presence, all 11 Codex SKILL.md files with
  correct frontmatter and stripped `allowed-tools`. Total: 217 checks (was 161).

### Changed

- **README** marks idstack as supporting Claude Code **and** Codex CLI. (Gemini
  CLI is on the v2.6 roadmap.)
- **Plugin manifest version** bumped to `2.5.0.0` (minor: adds CLI target without
  breaking Claude Code).

## v2.4.0.2 (2026-05-05)

### Fixed — version-pattern fragility (Gemini code review, third pass)

Third Gemini-flagged iteration on the same legacy-version classifier (PR #15 → PR #19 → PR #20 → PR #21). The v2.4.0.1 pattern `1[0-9]*` correctly handled multi-digit majors starting with `1` (10–19, 100–199, …) but silently missed any other multi-digit major: `20.x`, `25.x`, `200.x`, etc. fell through both arms of the `case` and ended up classified as `unknown` — meaning a future v20 install at the legacy path would neither be skipped nor flagged for cleanup.

- **Pattern generalized.** Replaced `1[0-9]*` with `[1-9][0-9]*` in `setup`, `bin/idstack-doctor`, and `test/test-version-classifier.sh`. Strictly more general, no false positives against the legacy arm (`0.*|1.*|2.0.0.*|2.0.0`) since `[1-9][0-9]*` requires a second digit and the legacy arm requires a literal `.` or matches the bare `2.0.0`.
- **Test fixture extended.** Seven new fixtures pin the previously-silent cases: `20.0.0.0`, `21.5.0`, `25.99.0`, `29.0.0`, `30.0.0`, `200.0.0`, `999.0.0`. Total fixture count: 27. Comment header updated to record the third Gemini iteration so the next maintainer can see the history.

### Changed

- **Plugin manifest version aligned with `VERSION`.** `.claude-plugin/plugin.json` bumped to `2.4.0.2`.

## v2.4.0.1 (2026-05-05)

### Fixed — install-hygiene follow-ups (Gemini code review)

Two rounds of post-ship Gemini review caught fragility in the install-hygiene code that v2.4.0.0 introduced. All fixes target `setup` and `bin/idstack-doctor`; no skill behavior changes.

- **Multi-digit version classification.** The `case` statement that decides "modern install — leave alone" vs "pre-v2.0.1.0 — flag for cleanup" used literal-dot + single-digit `[1-9]` patterns that broke on multi-digit components like `2.0.10.0`, `2.10.0.0`, and `100.0.0` — a future v2.0.10.0 install at the legacy path would fall through both arms and produce a false "not recognized" warning. Replaced with multi-digit-safe globs (`2.0.[1-9]*|2.[1-9]*|[3-9]*|1[0-9]*`) mirrored across both files. (Gemini code review of PR #19.)
- **`test/test-version-classifier.sh`.** New unit test pins the version-glob behavior against 20 representative inputs (legacy + modern + multi-digit). Wired into `test/smoke-test.sh`. Second time Gemini caught a version-pattern bug in this code path; the test stops the third.
- **Argument parsing.** `setup --keep-legacy` and `bin/idstack-doctor --local` now match in any argument position (were: only `$1`/`$2`). Matches typical CLI flag-handling expectations. (Gemini code review of PR #15, #16.)
- **Doctor robustness.** `bin/idstack-doctor` now: explicitly `-d` checks the plugin dir (catches the rare "exists but isn't a directory or symlink" case), flags silently-failing version parses as a problem instead of swallowing them, and uses bash-native `[[ == ]]` for symlink-target matching (avoids subshell + grep, dodges the leading-dash echo footgun). (Gemini code review of PR #15.)
- **Voice-consistency in user-facing copy.** README status callout uses 3-digit `v2.4.0` to match the landing-page timeline convention; canonical 4-digit form stays in `CHANGELOG` / `VERSION` / `plugin.json`. `docs/index.html` hero-beta line now says "between minor versions" to match the README phrasing. (Gemini code review of PR #18.)

### Changed

- **Plugin manifest version aligned with `VERSION`.** `.claude-plugin/plugin.json` bumped to `2.4.0.1` to track this patch. Same alignment rule established in v2.4.0.0.

## v2.4.0.0 (2026-05-05)

### Fixed — install-hygiene

`/idstack:<skill>` was failing with `Unknown skill` on machines that still had a pre-v2.0.1.0 clone at `~/.claude/skills/idstack/`. The legacy clone shipped a top-level dispatcher `SKILL.md` (`name: idstack`); Claude Code matched it on `/idstack <args>`, the dispatcher then asked for bare-name child skills, and the plugin-only layout (post-v2.0.1.0) no longer exposes those names — so resolution failed in both fallbacks.

- **`setup` actively cleans up legacy installs.** The `~/.claude/skills/idstack/` warning branch now deletes the directory when the dispatcher SKILL.md or `VERSION < 2.0.1.0` is present. Pass `--keep-legacy` to opt out. Other contents of `~/.claude/skills/` are left alone.
- **`test/smoke-test.sh` regression checks.** Fails when `~/.claude/skills/idstack/SKILL.md` declares `name: idstack`, or when any `~/.claude/skills/<skill-name>` is a pre-v2 symlink pointing into the idstack tree. Skipped under `--local` and CI-fixture runs that pass a custom plugins dir.
- **New `bin/idstack-doctor`.** One-shot diagnostic: plugin presence + manifest version, all 11 SKILL.md files reachable, legacy-install conflicts. Prints exact remediation commands and exits non-zero on any problem.

### Added — the dual-output report contract

Every skill that produces findings now writes **both** a JSON manifest section (system state) and a human-readable Markdown report at `.idstack/reports/<skill>.md` (the designer's view). idstack is positioned as a collaborator on the designer's work, not a course builder — reports speak in observation → evidence → why-it-matters → suggestion, with severity and evidence tier on every finding, and recommendations phrased as "consider…", not "you must…".

- **Canonical format.** New `templates/report-format.md` documents the per-finding structure and the voice rules: suggest don't direct, cite every recommendation, uncited claims belong in *Limitations* not *Findings*. Skills reference this file as the contract for tone and per-finding fields.
- **Schema additions** (additive, no version bump): optional `report_path` field on every section in `templates/manifest-schema.md` that produces findings — `needs_analysis`, `learning_objectives`, `assessments`, `course_content`, `import_metadata`, `export_metadata`, `quality_review`, `accessibility_review`. (`red_team_audit` already had the field from v1.4.) Skills write the relative path of their Markdown report into this field so other skills, the pipeline orchestrator, and `bin/idstack-status` can find it.
- **Per-skill rollout.** All 8 finding-producing skills now write a Markdown report:
  - `needs-analysis`, `learning-objectives`, `assessment-design`, `course-builder`, `course-import`, `accessibility-review` — each got a new "Generate Report" step before the manifest write, with stable finding ids per skill (`needs-1`, `align-1`, `assess-1`, `cogload-1`, `import-1`, `wcag-1`, `udl-1`, etc.) so other skills and the aggregator can cross-reference findings deterministically.
  - `red-team` and `course-quality-review` migrated from flat `.idstack/red-team-report.md` / `.idstack/quality-report.md` onto the new `.idstack/reports/` directory layout. `course-quality-review` now also writes `report_path` into the manifest.

### Added — pipeline cross-cutting aggregate

`/idstack:pipeline` now produces `.idstack/reports/pipeline.md` — a single document the designer can read for the full audit across all 8 stages. Three sections:

- **Across your course** — top cross-cutting issues (findings that recur in multiple per-skill reports), evidence themes (which research domains keep showing up), and where to start. The designer's 30-second read of the whole audit.
- **Pipeline status** — table of all 8 skills with status, headline score/signal, and report path.
- **Per-skill summaries** — Summary paragraph from each per-skill report plus the top 2 finding ids, with a link out to the per-skill report for detail.

Re-invoking `/idstack:pipeline` when all skills are already complete now offers **"Regenerate the pipeline report"** as the primary option via `AskUserQuestion`, alongside re-run-a-skill and exit. Useful after the designer edits per-skill outputs by hand and wants the aggregate refreshed without re-running skills. Also regenerated automatically after every skill the orchestrator completes, so a partial pipeline still leaves a useful aggregate behind if the designer pauses.

### Changed

- **`bin/idstack-status` lists report paths.** New "Reports (read these for the human view)" block under the existing readiness verdict surfaces every Markdown report present under `.idstack/reports/`, with `pipeline.md` listed first as the entry point.
- **Plugin manifest version aligned with `VERSION`.** `.claude-plugin/plugin.json` was stale at `2.0.1.0` (frozen since v2.0.1, never bumped through v2.1, v2.2, v2.3); now matches `VERSION` at `2.4.0.0`.
- **Outward-facing tone pass across all 8 skills.** Confirmation messages now point the designer at *two artifacts* uniformly: "Read this: `.idstack/reports/<skill>.md`. System state: `.idstack/project.json`." Recommendations across reports framed as suggestions ("consider…", "you may want to…"), citations are mandatory on every recommendation, and uncited claims are moved to *Limitations*.

### Manifest schema

No version bump (still 1.4). The `report_path` additions are optional fields; existing manifests without them continue to read correctly.

### Out of scope (future)

- Pipeline-level fix-application loop. Red-team has a parent-side triage-and-fix flow today; the pipeline aggregator could surface cross-cutting fixes for batch application.
- `bin/idstack-status` ranks reports lexicographically. Ranking by recency-of-write or severity-of-topmost-finding would be more useful for a designer scanning a long-running course.
- A smoke-test guard that asserts every skill template both calls the report-write step and writes `report_path` to the manifest. Worth adding once the contract has been live in main for a few releases and is unlikely to change.

## v2.3.0.0 (2026-05-02)

### Added
- **Imported-course mode for `needs-analysis`, `assessment-design`, and `course-builder`.** The TMC-430 test report flagged that these skills assume net-new course design and break down for imported courses. Each now branches early on `import_metadata.source`:
  - `needs-analysis` skips the "is training the right intervention?" decision gate for credit-bearing imports (the registrar can't be told to remove the course); records the rationale and confidence automatically and runs a "design-fit" check instead.
  - `assessment-design` adds **Mode 3: Audit Existing Assessments** alongside the existing Mode 1/Mode 2 split. Reads the existing rubrics from the cartridge, classifies criteria on Bloom's, compares to ILOs, and surfaces alignment gaps — does NOT propose new assessments unless the user explicitly asks. Mode 3 takes precedence over Mode 1.
  - `course-builder` adds **gap-fill mode** triggered when `import_metadata.source` is set and `course_content.modules` is non-empty. Generates ONLY the artifacts upstream skills flagged as missing (e.g., a missing rubric, a formative practice quiz set), instead of regenerating the syllabus, modules, and rubrics that already exist in the cartridge.
  - All three skills announce the chosen mode at the start of the conversation so the user can override if the auto-detection is wrong.
  - Resolves test-report issues #7, #13, #14.
- **Canonical schema additions** (additive, no version bump): optional `needs_analysis.mode`, `assessments.mode`, `course_content.mode` (record which mode the skill ran in); `assessments.audit_notes[]` (Mode 3 outputs); `course_content.recommended_generation_targets[]` (gap-fill mode outputs). Per-section item shapes documented in `templates/manifest-schema.md`.
- **`assessment-design` switches to `bin/idstack-manifest-merge`.** Replaces the inline-write pattern (with its misleading "Include the COMPLETE schema structure" instruction) with two scoped merge calls — one for `assessments`, one for `learning_objectives`. Same atomic-write benefits introduced in v2.1.0.0.

### Changed
- Smoke test now runs 153 assertions (was 150). New: each of the 3 mode-aware skill templates must reference `import_metadata.source` (drift guard against accidental removal of the mode-detection branch).

## v2.2.0.1 (2026-05-02)

### Fixed
- **`bin/idstack-manifest-merge` validates manifest root is a JSON object.** A manifest containing a JSON list, string, or other non-object at the root previously crashed with `TypeError` on `manifest[args.section] = payload`. Now exits 2 with a clear "manifest root must be a JSON object" message. Two new unit tests (list root, string root) cover this. (Gemini code review of PR #8.)
- **`setup` legacy-cleanup paths now respect the `--local` scope.** Cleanup of legacy v2.0 dispatcher symlinks and pre-v2 per-skill symlinks previously hardcoded `$HOME/.claude/skills`, which meant `--local` installs never had their own `./.claude/skills/` cleaned up. Introduced a `LEGACY_SKILLS_DIR` variable that defaults to `$HOME/.claude/skills` and switches to `$(pwd)/.claude/skills` for `--local` — each scope only touches its own legacy path. (Gemini code review of PR #6.)
- **`fixes_applied` and `fixes_deferred` shapes documented** in `red-team` skill. The skill mentioned recording "a one-line reason" for deferred fixes but didn't show the JSON shape. Now documents `{id, description}` for applied and `{id, reason}` for deferred fixes — same convention used by other findings arrays. (Gemini code review of PR #7.)

### Changed
- **`bin/idstack-gen-skills` removed dead `frontmatter` variable.** Variable was extracted but never used (the awk pass below it handles frontmatter detection independently). (Gemini code review of PR #8.)
- **`test/test-manifest-merge.sh` simplified Test 1 assertion.** Removed a redundant `||` clause whose first half (`d["red_team_audit"] == ""`) could never be true given the dict payload — only the second half ever ran. Replaced with the single dict-equality check. (Gemini code review of PR #8.)

## v2.2.0.0 (2026-05-02)

### Changed
- **Red team now runs in a clean-context sub-agent.** Previously the audit's per-dimension scans ran as parallel sub-agents but the synthesis layer (which decides "is this course actually good?") ran in the parent's context — inheriting whatever build-bias the parent had accumulated. The skill now spawns a single `general-purpose` orchestrator with a self-contained brief; the orchestrator sees the manifest and course files fresh, runs the 5 dimensions (still parallel where Agent tool is available), writes `.idstack/red-team-report.md`, and returns a short executive summary. The parent never sees the audit reasoning, only the report — same view a real student gets.

### Added
- **Pre-spawn focus question.** The skill asks one question before invoking the orchestrator: full sweep (default) vs. a specific angle (assessment gaming, cognitive overload, persona accessibility, evidence accuracy). Lets reviewers steer depth without forcing it.
- **Triage-and-fix loop in the parent.** After the orchestrator returns, the parent surfaces the summary and asks one AskUserQuestion: which severity bucket to address (Critical only / Critical+High / All / Skip). Selected fixes are applied in-context (parent already knows the course structure), with each finding tracked as `fixes_applied` or `fixes_deferred` in the manifest. No automatic re-verification — re-running `/idstack:red-team` is opt-in.
- **Stable finding ids.** Each finding now has a `<dimension>-<n>` id (e.g., `alignment-1`) so the parent can reference findings deterministically when applying fixes and when re-running for verification.
- **`.idstack/red-team-report.md`.** Durable, user-readable artifact with the full finding list, per-dimension summaries, top 3 actions, and limitations. Manifest's `red_team_audit` section now also stores `report_path` pointing at it.
- **Red-team uses `bin/idstack-manifest-merge`.** Step 6 (update manifest) now calls the merge tool introduced in v2.1.0.0 instead of inlining the full manifest in an `Edit` operation. Atomic, foreign-section-preserving, schema-validated write. Falls back to inline write if the tool is unavailable.

### Manifest schema
- No further version bump. v2.1.0.0 already raised the schema to 1.4 and added the optional `red_team_audit.focus`, `report_path`, `fixes_applied`, `fixes_deferred` fields that this PR consumes.

## v2.1.0.0 (2026-05-02)

### Changed
- **Manifest schema centralized into one canonical source.** Each skill's SKILL.md.tmpl previously inlined its own copy of the manifest schema; the copies had drifted apart, and bin scripts had hardcoded paths that didn't always match. Now `templates/manifest-schema.md` is the single source of truth, substituted into skill templates via the existing `{{MANIFEST_SCHEMA}}` mechanism (mirroring `{{PREAMBLE}}`). Adds explicit per-section item shapes (`assessments.items`, `learning_objectives.alignment_matrix.ilo_to_activity`, `red_team_audit.dimensions.*.findings`, `accessibility_review.wcag_violations`, etc.) so downstream skills can rely on them. Resolves issues #5, #6, #9, #11, #12, #15, #19, #23 from the TMC-430 test report.
- **`bin/idstack-status` verdict logic now stricter.** Previously a course with quality 60+ and zero critical red-team findings reported `READY TO EXPORT` even when accessibility was 0 or had unaddressed Level-A WCAG violations. New gate: `READY` requires `quality_score >= 70` AND `accessibility_score >= 80` AND zero critical red-team findings AND zero WCAG Level-A violations. Per-skill rows now use a 3-tier `NOT RUN / NEEDS-WORK / READY` rating (was binary `PASS/WARN/NOT RUN`). Thresholds are named constants near the top of the script. Courses that previously reported READY may now report NEEDS-WORK or NOT-READY — re-run the relevant skills to address gaps. Resolves issues #17, #20, #24.
- **Manifest schema bumped 1.3 → 1.4.** Additive plus drift-cleanup. New optional fields under `red_team_audit` (`focus`, `report_path`, `fixes_applied`, `fixes_deferred`) and `import_metadata` (`quality_flag_details`). The 1.3 → 1.4 migration in `bin/idstack-migrate` renames `red_team_audit.summary.{critical_count,warning_count,info_count}` to `red_team_audit.findings_summary.{critical,warning,info}` (the names `bin/idstack-status` reads), and moves any legacy root `_import_quality_flags` field into `import_metadata.quality_flag_details`.

### Added
- **`bin/idstack-manifest-merge`** — Python tool that atomically replaces one top-level section of the manifest, preserving every other section and the top-level `version`/`project_name`/`created` fields. Section-level replacement (not recursive deep-merge), whitelisted section names, atomic via tempfile+rename, structured exit codes (1/2/3/4/5 for malformed payload / malformed manifest / unknown section / missing manifest / missing payload). Skills should use this in preference to inlining the full manifest in `Edit` operations. Partially resolves issue #21 (Edit-driven JSON manipulation fragility at scale).
- **`templates/manifest-schema.md`** — canonical schema reference. Documents top-level fields, ownership per skill, and per-section item shapes.
- **`test/test-manifest-merge.sh`** — 13-case unit suite for the merge tool (replace, preserve foreign sections, reject malformed input, reject unknown sections, atomic timestamp bump, etc.). Invoked from `test/smoke-test.sh`.
- **Schema-drift regression guards in smoke-test.** New assertions: every skill template that previously had an inline schema now uses `{{MANIFEST_SCHEMA}}`; no SKILL.md.tmpl mentions historically-drifted field names like `red_team_audit.summary.critical_count` or `_import_quality_flags`; every generated SKILL.md inlines the canonical v1.4 schema. Smoke test now runs 150 assertions (was 115).

### Fixed
- **`bin/idstack-timeline-log` no longer overwrites caller-supplied `ts` field.** Now uses `setdefault` semantics: if the caller passes `"ts": "..."`, it's preserved; only when absent does the script mint one. Documented in the script header. Resolves issue #2.
- **`course-import` documents the macOS `mktemp -d` portability gotcha.** The `-t` flag on macOS treats its argument as a literal prefix instead of substituting `XXXXXX` — producing a broken path. Template now states the bare `mktemp -d` form is portable and must be used. Resolves issue #3.

### Out of scope (deferred — see TMC-430 test report)
- "Imported-course mode" branching for needs-analysis, assessment-design, course-builder (issues #7, #13, #14). Substantive scope work, deserves its own PR.
- Per-skill scope improvements (#10, #16, #18, #22, #25): coverage cross-walk, scoring methodology, parallel-dispatch payload size, accessibility tooling, evidence currency check.
- Minor docs/UX polish (#4, #8). Issue #1 (sub-skill routing) was already resolved in v2.0.1.0.

## v2.0.1.0 (2026-05-02)

### Fixed
- **Plugin install actually exposes namespaced sub-skills.** v2.0.0 promised `/idstack:<skill>` but `./setup` symlinked the repo into `~/.claude/skills/idstack`, where Claude Code only discovers the top-level dispatcher SKILL.md (one level deep). The 11 sub-skills under nested directories were never registered. Setup now installs to `~/.claude/plugins/idstack` (the plugin discovery path), and the 11 skills live under `skills/` per the plugin layout — so `/idstack:needs-analysis`, `/idstack:pipeline`, etc. show up in the slash command picker.
- **Circular self-symlink when cloning into the install target.** The README's recommended one-liner clones into the install path, then runs `./setup`. The script unconditionally ran `ln -snf $REPO $TARGET` even when `$REPO == $TARGET`, producing a broken self-symlink (`~/.claude/skills/idstack/idstack -> ~/.claude/skills/idstack`) inside the repo. Setup now detects the same-path case and skips the symlink step (the install is already in place).
- **Removed root dispatcher SKILL.md.** The dispatcher only existed as a workaround for the broken symlink discovery — once the plugin install works, the namespaced skills replace it. The welcome-message logic moves into the slash command picker, where users see all 11 sub-skills directly.
- **Setup migrates legacy v2.0 installs.** If `~/.claude/skills/idstack` is a symlink, setup removes it. If it's a real directory (i.e., the v2.0 README had users clone there), setup leaves it in place but warns and tells the user how to remove it manually.

### Changed
- Repo layout: skill directories moved from repo root into `skills/` subdirectory (required by the plugin format).
- `bin/idstack-gen-skills` now reads templates from `skills/*/SKILL.md.tmpl`.
- Default install path in preamble fallback, README, and CLAUDE.md updated to `~/.claude/plugins/idstack`.

## v2.0.0.0 (2026-04-20)

### Added
- **Pipeline orchestrator.** `/idstack:pipeline` chains all 8 design skills automatically, auto-skipping completed ones. Pause anytime, resume later. Your progress is saved in timeline.jsonl.
- **Cross-course intelligence.** Learnings from one course now appear in another via `~/.idstack/global/learnings.jsonl`. Keyword search with `--keyword` and `--cross-project` flags.
- **`/idstack:learn` skill.** Search, list, delete, promote, and export project learnings. Promote local discoveries to the global store for cross-project reuse.
- **Course readiness dashboard.** `bin/idstack-status --readiness` shows a pre-export gate: quality score, red-team critical findings, accessibility score, with pass/fail verdict. Integrated into `/idstack:course-export`.
- **Designer profile.** Create `~/.idstack/profile.yaml` with `experience_level: novice|intermediate|expert`. Skills adapt explanation depth to your expertise.
- **Manifest preferences.** Schema v1.3 adds `preferences` section: verbosity, export_format, preferred_lms, auto_advance_pipeline.
- **Sub-agent architecture.** On Claude Code, review skills dispatch parallel sub-agents for speed: `/idstack:red-team` (5 agents), `/idstack:accessibility-review` (2 agents), `/idstack:course-quality-review` (3 agents). Graceful sequential fallback on other platforms.
- **Spec review loop.** `/idstack:course-builder` validates alignment via adversarial sub-agent after generating content. Reports "Review: N issues found, M fixed."
- **Claude Code plugin.** `.claude-plugin/plugin.json` manifest for marketplace distribution. Install via `claude plugin install idstack` or traditional `git clone && ./setup`.
- **`IDSTACK_HOME` env var.** All internal paths now use `${IDSTACK_HOME:-~/.claude/skills/idstack}`. Set this to install anywhere.
- **New bin scripts.** `bin/idstack-learnings-delete`, `bin/idstack-learnings-promote` for managing learnings programmatically.

### Changed
- **Namespace refactor.** All skills now invoked via `/idstack:<skill>` (e.g., `/idstack:needs-analysis`) instead of `/<skill>`. Avoids name collisions with other skill packages.
- **Setup creates single symlink.** `./setup` now creates only `~/.claude/skills/idstack` (cleans up legacy individual symlinks automatically).
- **Manifest schema v1.3.** Adds preferences section. Chained migration from v1.0/v1.1/v1.2 in one pass.
- **Preamble reads designer profile and preferences** on every skill start.

## v1.5.1.0 (2026-04-10)

### Added
- **Bidirectional pipeline.** All 9 skills now write back to the manifest. Previously 5 skills were read-only (course-quality-review, course-builder, red-team, accessibility-review, course-export). Now every skill contributes to the shared project state, so downstream skills get richer input.
- **Score trending.** Run `/course-quality-review` multiple times and see your score improve: "Score: 78/100 (+16 since last review)." Current score in the manifest, history in the timeline. One source of truth per data point.
- **Export readiness info.** `/course-export` now shows quality, red-team, and accessibility scores before export. Informational only, never blocks.
- **WCAG 2.1 AA depth.** `/accessibility-review` expanded from 8 to 20+ evidence citations with full WCAG success criteria. Course-specific guidance for videos, quizzes, forums, PDFs, and simulations.
- **Red-team evidence grounding.** `/red-team` expanded from 12 to ~45 evidence citations. All 5 adversarial dimensions now cite their research.
- **Chained schema migrations.** `bin/idstack-migrate` refactored to support migration chains (1.0→1.1→1.2). Users on any version get upgraded in one pass.
- **Migration test fixtures.** New `test/fixtures/` with v1.0 and v1.1 manifest fixtures. 11 new migration assertions in smoke-test.sh.

### Changed
- Manifest schema bumped to v1.2 (additive only, no breaking changes).

## v1.5.0.2 (2026-04-06)

### Fixed
- **Security:** Removed silent auto-update that pulled and executed code from GitHub without user review. Skills now notify when updates are available. Users update manually with `git pull && ./setup`.

## v1.5.0.1 (2026-04-04)

- Landing page now shows development updates and roadmap at [idstack.org](https://idstack.org). Timeline with recent releases (dates as primary identifiers, not version numbers) plus "Coming soon" items and a "Where we're headed" narrative. Non-technical visitors can see what's new without navigating GitHub.
- Updated architecture description on landing page to reflect course memory (timeline, learnings).
- Removed stale architecture ASCII diagram from landing page (replaced with prose description).

## v1.5.0 (2026-04-04)

- **Course memory.** idstack now remembers your design sessions. Each skill logs what it did to `.idstack/timeline.jsonl`, and the next session starts with a welcome-back message: quality score trend, last skill run, suggested next step. Your course context compounds across sessions instead of starting from scratch.
- **Learnings.** When a skill discovers something specific to your project (Canvas uses custom rubric formatting, SCORM packages from Rise need special handling), it stores the discovery in `.idstack/learnings.jsonl`. Future sessions surface relevant learnings automatically.
- **Pipeline guidance.** Skills now suggest the next step based on what you've already completed, replacing inconsistent static "Next step:" text with data-driven recommendations.
- **`bin/idstack-status`** prints a course health dashboard: skills completed, quality score trend, dimension breakdown, and suggested next skill.
- **Template system.** Shared preamble code (update check, manifest check, context recovery) is now maintained in one place (`templates/preamble.md`). Skills use `.tmpl` files with a `{{PREAMBLE}}` placeholder. Run `bin/idstack-gen-skills` to regenerate.
- **python3 recommended.** Course memory features work best with python3 (score trends, search filtering, JSON validation). Without it, basic timeline logging still works via bash fallback.

## v1.4.1.1 (2026-04-03)

- Setup now tells you to restart Claude Code if it's already running, so skills appear immediately
- Post-install message routes you to the right starting skill: `/course-import` if you have an existing course, `/needs-analysis` if starting fresh

## v1.4.1 (2026-04-02)

- Landing page live at [idstack.org](https://idstack.org) with getting started guide, terminal demo, skill pipeline diagram, and evidence grid across 11 research domains
- Skills check for updates and notify when a new version is available.
- SEO: Open Graph and Twitter card tags, JSON-LD structured data, OG image, and favicon for link previews when shared on social media

## v1.4.0 (2026-04-01)

- You can now import SCORM 1.2 and 2004 packages directly into `/course-import`. Works with Articulate Rise, Storyline, Adobe Captivate, Lectora, iSpring, and any SCORM-compliant authoring tool. Extracts course structure, objectives, and assessments from the imsmanifest.xml.
- You can now export to SCORM 1.2 packages from `/course-export`. Produces a standard SCORM ZIP that works with every LMS and corporate training platform.
- PDF and document file import added to `/course-import` for Articulate Rise exports and course syllabi

## v1.3.0 (2026-04-01)

- You can now run `/accessibility-review` to audit your course for WCAG 2.1 AA compliance and Universal Design for Learning (UDL 3.0). Two-tier output: "Must Fix" for legal accessibility violations, "Should Improve" for inclusive design recommendations. Scores accessibility 0-100.
- You can now run `/red-team` to stress-test your course design. Five adversarial dimensions: alignment gaps, evidence verification, cognitive load analysis, learner persona simulation, and prerequisite chain integrity. Produces a confidence score so you know how solid your design is before you export.
- New evidence domain added: Domain 11 (Accessibility & Universal Design for Learning), with citations covering WCAG, UDL Guidelines 3.0, and differentiated instruction research
- Pipeline extended: `/accessibility-review` and `/red-team` sit between `/course-quality-review` and `/course-export` as the final quality gates
- Smoke tests expanded from 46 to 58 checks covering all 9 skills

## v1.2.1 (2026-04-01)

- You can now submit feedback and feature requests without a GitHub account via a [Google Form](https://forms.gle/6LDgDD1M6WWyYvME8)
- Feedback link added to every skill, so you can share thoughts right after using one
- README intro softened for a warmer, more inviting tone
- Multi-platform install (Gemini CLI + Codex CLI) added to roadmap as a P2 item

## v1.2.0 (2026-03-31)

- Cross-domain quality checks in `/course-quality-review`: cognitive load, multimedia principles, feedback quality, and expertise reversal flags
- Manifest versioning with automatic schema migration (`bin/idstack-migrate`)
- Fix-link integration so quality review recommendations point you to the skill that fixes each issue
- Quick-win prioritization ranks recommendations by effort vs impact
- Score trending tracks your course quality across review sessions
- Shareable quality report and per-category scoring breakdown
- Pipeline reordered so `/course-quality-review` runs before `/course-export`
- Auto-create GitHub Release on tag push

## v1.1.1 (2026-03-31)

- VERSION file added for tracking
- Branch protection and CONTRIBUTING.md for contributors

## v1.1.0 (2026-03-30)

- 4 new skills: `/assessment-design`, `/course-builder`, `/course-export`, `/course-import`
- Full pipeline from import to export now works end to end
- Automatic update check in all skills (tells you when a new version is available)
- README rewritten with install-by-pasting flow and live demo walkthrough

## v1.0.0 (2026-03-30)

- Initial release with 3 skills: `/needs-analysis`, `/learning-objectives`, `/course-quality-review`
- Evidence base from peer-reviewed research across 11 domains
- Shared project manifest (`.idstack/project.json`)
- Evidence tier citations (T1-T5) on every recommendation
