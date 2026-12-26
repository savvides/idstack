---
name: run-idstack
description: Run, start, drive, test and screenshot idstack. Covers the Chrome extension side panel (audit a page or a full Canvas course, dossier, settings), the scripts/ tools on a sample course, a check that the plugin's skills load in Claude Code, and the landing page. Use to run idstack, take a screenshot of it, or confirm that a change works in the real app.
---

idstack has three surfaces. Paths are relative to the repo root.

| You changed | Run |
|---|---|
| `extension/`, `docs/index.html` | `driver.mjs`: the unpacked extension in headless Chromium, with the real side panel and a fake Canvas course |
| `scripts/`, `templates/` | `cli.sh`: the tool sequence that a skill runs, in a temporary course |
| `skills/` | the plugin load check, then `cli.sh` |

## Prerequisites

Node 22, python3 3.9+, `openssl`, and Playwright with Chromium installed globally. The cloud
container has all of these. Only the test suite needs more:

```bash
sudo apt-get update -q && sudo apt-get install -y -q zsh
```

There is no build step and no `npm install`.

## Run the extension (agent path)

Pipe commands to the driver, one per line. A run takes about 10 seconds.

```bash
node .claude/skills/run-idstack/driver.mjs <<'EOF'
audit
ss audit
click #add-to-dossier-btn
back
nav /courses/101
course
click #add-to-dossier-btn
click #dossier-toggle-btn
ss dossier
click #export-dossier-md-btn
eval new Promise(r => setTimeout(r, 1000))
EOF
```

Screenshots and downloads go to `/tmp/idstack-run/` (set `OUT` to change it). Look at the
screenshots. The exit code is 1 if a command failed. A `canvas <-` line is a request that the
course crawler made, and `PANEL ERROR:` is an exception in the panel.

| Command | Effect |
|---|---|
| `nav <path or URL>` | Opens a page in the tab and prints what the panel read: page type and title |
| `audit`, `course` | Clicks the page or full-course audit button and prints the result |
| `back` | Reloads the panel to its Ready state. Necessary between two audits |
| `click <css>`, `fill <css> <value>` | Acts in the panel |
| `text` | Prints the open drawer, or the active state |
| `eval <js>` | Evaluates in the panel, with the `chrome.*` APIs |
| `ss [name]`, `ss-page [name]` | Screenshot of the panel, or of the tab |
| `quit` | Stops. End of input does the same |

The fake Canvas pages are in `ROUTES` in `driver.mjs`: `/courses/101` (modules),
`/courses/101/assignments/1` (the start page) and `/courses/101/gradebook` (the extension must
refuse it). Add a page there to test a different view.

Landing page:

```bash
node .claude/skills/run-idstack/driver.mjs <<EOF
nav file://$PWD/docs/index.html
ss-page landing
EOF
```

## Run the scripts

```bash
.claude/skills/run-idstack/cli.sh
```

It ends with the `idstack-status` dashboard and the paths of the course and the report. Set
`COURSE` to an empty folder to choose the location. It does not touch your `~/.idstack`.

## Check that the plugin loads

A throwaway `HOME` keeps your Claude Code settings out of it. No sign-in is necessary: Claude Code
prints the loaded skills before it calls the model, and then stops with a sign-in error.

```bash
claude plugin validate .
(R=$PWD; H=$(mktemp -d); cd "$H" && HOME=$H claude -p hi --plugin-dir "$R" --output-format stream-json --verbose </dev/null | grep -o '"idstack:[a-z-]*"' | sort -u)
```

The second command prints 16 names. It does not prove that a skill's conversation works. That
needs a signed-in Claude Code session.

## Call one extension module

```bash
node -e 'import("./extension/content/extractor-core.js").then(m => console.log(m.detectCourseContext("https://demo.instructure.com/courses/101")))'
```

## Test

```bash
./test/test-extension.sh   # less than 1 second
./test/smoke-test.sh       # about 90 seconds; runs most of the other suites
```

In a Claude Code cloud container, smoke-test gives 711/712. See Troubleshooting.

## Gotchas

- **Without a saved key, each audit is demo output.** The findings are the same for all pages, so
  they do not test the prompt or the model reply. The driver blocks all hosts but the fake Canvas,
  so an audit with a key gives an `Audit Error`.
- **The driver cannot click the toolbar icon**, so `activeTab` is never granted. The panel reads
  only `*.instructure.com`, which has a host permission. Other pages show "Click the idstack
  toolbar icon to read this tab". That is correct behavior, not a bug.
- **Playwright's `context.pages()` does not list the side panel.** The driver makes a second
  connection over CDP to get it.
- **`chrome.sidePanel.open()` needs a user gesture.** Playwright's `evaluate()` in an extension
  page counts as one.
- **Fonts are fallbacks** in screenshots, because Google Fonts is blocked.
- **`.claude/` is in `.gitignore`.** Use `git add -f` for a new file in this folder.

## Troubleshooting

- **`FAIL: doctor behavioral tests pass (expected exit 0, got 126)`**, and `rm: Claude Code's rm
  check ran 200 times` from `test/test-doctor.sh`: the cloud container's `rm` guard loops on the
  stubbed `PATH` of that test. It is not a defect in idstack. Use the CI result.
- **`ERROR: the panel shows a result; run "back" first`**: add `back` before the audit.
