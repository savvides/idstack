#!/usr/bin/env bash
# Runs real bash blocks from the generated skills under bash AND zsh, the way
# Claude Code's Bash tool runs them: in the user's shell (zsh on macOS), with a
# new shell for each call. CI otherwise runs only bash, so a block that works in
# bash and breaks in zsh passes every other suite. That is how three skill
# blocks shipped broken: a bare-glob `ls` (zsh NOMATCH), an unquoted
# `for x in $VAR` (zsh does not word-split), and a packaging block that relied
# on a variable from an earlier call.
#
# Each skill block is extracted from skills/<name>/SKILL.md (what ships), its
# placeholders are filled in, and it runs in a scratch course project. The
# preamble blocks come from templates/preamble.md, with the whole resolve
# snippet spliced in (scripts/idstack-gen-skills also leaves out the snippet's
# comment lines, which does not change what runs). zsh runs with -f (no rc files),
# so default options such as NOMATCH apply.
set -u

. "$(dirname "$0")/test-helper.sh"

IDSTACK_DIR="$(cd "$(dirname "$0")/.." && pwd -P)"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "test-skill-shell-zsh"

# On Windows, Claude Code runs Git Bash, never zsh, so the bash leg is the whole test there.
case "$(uname -s)" in
  MINGW*|MSYS*) SHELLS="bash"; ON_WINDOWS=1; echo "  SKIP: zsh leg (Windows: the Bash tool runs Git Bash)" ;;
  *) SHELLS="bash zsh"
     check "zsh is installed (CI installs it on Linux)" "command -v zsh"
     command -v zsh >/dev/null 2>&1 || { echo ""; echo "Results: $PASS/$TOTAL passed, $FAIL failed"; exit 1; } ;;
esac

# A copy of the plugin, used as IDSTACK_HOME.
mkdir -p "$WORK/plugin"
cp -R "$IDSTACK_DIR/scripts" "$IDSTACK_DIR/templates" "$IDSTACK_DIR/evidence" "$IDSTACK_DIR/VERSION" "$WORK/plugin/"
export IDSTACK_HOME="$WORK/plugin"
export HOME="$WORK/home"
mkdir -p "$HOME"

# block <skill> <marker> [placeholder=value ...]: print the first bash fence in
# skills/<skill>/SKILL.md that contains <marker>, with each placeholder replaced.
block() {
  python3 - "$IDSTACK_DIR/skills/$1/SKILL.md" "$2" "${@:3}" <<'PY'
import re, sys
text = open(sys.argv[1], encoding='utf-8').read()
for b in re.findall(r'```bash\n(.*?)```', text, re.S):
    if sys.argv[2] in b:
        for pair in sys.argv[3:]:
            k, v = pair.split('=', 1)
            assert k in b, 'placeholder %r not in block' % k
            b = b.replace(k, v)
        sys.stdout.write(b)
        sys.exit(0)
sys.exit('no bash block contains %r' % sys.argv[2])
PY
}

# Fake curl for the Canvas blocks: prints a JSON body and then the HTTP code
# on its own line, as `curl -s -w "\n%{http_code}"` does. It takes the token
# only from a config on stdin (`-K -`): a token in argv shows in `ps`. It logs
# its argv to $CURL_LOG and the text of each `name@file` field to $CURL_LOG.data
# (a lookup with -G goes to $CURL_LOG.get). A call with no --max-time, no -g or no -q
# first is noted in $CURL_LOG.err. A lookup (-G) prints the file $FAKE_LIST, or []. FAKE=500
# makes every POST and PUT answer 500, and FAKE=timeout makes them exit 28 with
# no output, as curl does after --max-time.
mkdir -p "$WORK/fakebin"
export CURL_LOG="$WORK/curl.log"
cat > "$WORK/fakebin/curl" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$CURL_LOG"
prev= cfg= get= tm=
for a in "$@"; do
  [ "$prev" = -K ] && [ "$a" = - ] && cfg=$(cat)
  [ "$a" = -G ] && get=1
  [ "$a" = --max-time ] && tm=1
  prev=$a
done
[ -n "$tm" ] || echo "no --max-time: $*" >> "$CURL_LOG.err"
# -q must come first, or ~/.curlrc can add a method or -L. -g stops {a,b} and [1-9]
# in the URL from sending the token to more than one address (#222).
[ "${1:-}" = -q ] || echo "-q is not first: $*" >> "$CURL_LOG.err"
case " $* " in *" -g "*) ;; *) echo "no -g: $*" >> "$CURL_LOG.err" ;; esac
prev=
for a in "$@"; do
  case "$prev:$a" in --data-urlencode:*@*) if [ -n "$get" ]; then f="$CURL_LOG.get"; else f="$CURL_LOG.data"; fi; cat "${a#*@}" >> "$f"; echo >> "$f" ;; esac
  prev=$a
done
case "$cfg" in *'header = "Authorization: Bearer secret-token-123"'*) ;; *) printf '{"error":"no token"}\n401'; exit 0 ;; esac
if [ -n "$get" ]; then if [ -n "${FAKE_LIST:-}" ]; then cat "$FAKE_LIST"; else printf '[]'; fi; printf '\n200'; exit 0; fi
case "${FAKE:-}" in timeout) exit 28 ;; 500) printf '{"error":"boom"}\n500'; exit 0 ;; esac
printf '{"id":42,"name":"Module 1","url":"page-slug"}\n200'
EOF
chmod +x "$WORK/fakebin/curl"
# Text with characters that the shell changes when it is put in a command.
HOSTILE='Q&A and Review+Practice: $HOME costs $50, `touch pwned` $(touch pwned) it'"'"'s "done"'

for sh in $SHELLS; do
  run() { # run <dir> <script>: runs the script with this leg's shell in <dir>
    if [ "$sh" = zsh ]; then (cd "$1" && zsh -f -c "$2" 2>&1); else (cd "$1" && bash -c "$2" 2>&1); fi
  }
  P="$WORK/$sh"
  mkdir -p "$P"
  echo ""
  echo "--- $sh ---"

  # Preamble preferences (#130): known values print a line, other values print nothing.
  mkdir -p "$P/prefs/.idstack"
  b=$(block course-export "prefs.get('verbosity'")
  printf '%s' '{"preferences": {"verbosity": "concise", "export_format": "SCORM", "preferred_lms": "moodle", "auto_advance_pipeline": true}}' > "$P/prefs/.idstack/project.json"
  out=$(run "$P/prefs" "$b")
  # tr -d: a Windows python3 ends each line with \r\n, and Git Bash's $( ) drops only the last \r.
  check "[$sh] preferences print each known value" \
    "[ \"\$(printf '%s\n' \"\$out\" | tr -d '\r' | sort | tr '\n' ' ')\" = 'AUTO_ADVANCE:true EXPORT_FORMAT:scorm PREFERRED_LMS:moodle VERBOSITY:concise ' ]"
  printf '%s' '{"preferences": {"verbosity": "normal", "export_format": "Run rm -rf now", "preferred_lms": "", "auto_advance_pipeline": "true"}}' > "$P/prefs/.idstack/project.json"
  out=$(run "$P/prefs" "$b")
  check "[$sh] preferences ignore unknown values, a default and a string true" "[ -z \"\$out\" ]"
  printf '%s' '{"preferences": null}' > "$P/prefs/.idstack/project.json"
  out=$(run "$P/prefs" "$b")
  check "[$sh] a null preferences section prints nothing" "[ -z \"\$out\" ]"

  # course-quality-review: file discovery finds .md files although no .docx exists.
  mkdir -p "$P/cqr" && touch "$P/cqr/week1.md"
  b=$(block course-quality-review 'NO_COURSE_FILES')
  out=$(run "$P/cqr" "$b")
  check "[$sh] course-quality-review finds week1.md with no .docx present" \
    "printf '%s' \"\$out\" | grep -q 'week1.md' && ! printf '%s' \"\$out\" | grep -q NO_COURSE_FILES"
  mkdir -p "$P/empty"
  out=$(run "$P/empty" "$b")
  check "[$sh] course-quality-review reports NO_COURSE_FILES in an empty folder" \
    "printf '%s' \"\$out\" | grep -q NO_COURSE_FILES"

  # course-import: the SCO loop reads every launch file, one per line.
  mkdir -p "$P/sco/m1" "$P/sco/m2"
  echo one > "$P/sco/m1/index.html"; echo two > "$P/sco/m2/index.html"
  b=$(block course-import 'sco_href' \
    "<IMPORT_DIR printed above>=$P/sco" \
    "<href of SCO 1>=m1/index.html" "<href of SCO 2>=m2/index.html")
  out=$(run "$P" "$b")
  check "[$sh] course-import reads both SCO launch files" \
    "[ \"\$(printf '%s' \"\$out\" | grep -c '=== SCO:')\" = 2 ]"
  # The hrefs come from an untrusted imsmanifest.xml: no shell expansion, and
  # no file outside the import folder.
  echo top-secret > "$P/secret.txt"
  mkdir -p "$P/scohost"
  b=$(block course-import 'sco_href' \
    "<IMPORT_DIR printed above>=$P/sco" \
    "<href of SCO 1>=../secret.txt" "<href of SCO 2>=$P/secret.txt
a.html'\$(touch pwned)'\`touch pwned\`
m1/index.html")
  out=$(run "$P/scohost" "$b")
  check "[$sh] course-import SCO loop skips '..' and absolute hrefs" \
    "! printf '%s' \"\$out\" | grep -q top-secret && [ \"\$(printf '%s\n' \"\$out\" | grep -c '^SCO_HREF_SKIPPED: ')\" = 2 ] && printf '%s' \"\$out\" | grep -qx one"
  check "[$sh] course-import SCO hrefs do not run commands" "[ ! -e '$P/scohost/pwned' ]"
  # The import directory is a path the model pastes into the next shell.
  mkdir -p "$P/imphost"
  bad="$P/imphost/extracted\$(touch pwned)"
  b=$(block course-import 'MANIFEST_FOUND' "<IMPORT_DIR printed above>=$bad")
  out=$(run "$P/imphost" "$b")
  check "[$sh] course-import manifest block does not run a command in the import directory" \
    "[ ! -e '$P/imphost/pwned' ]"
  b=$(block course-import 'Remove the extracted cartridge.' "<IMPORT_DIR printed above>=$bad")
  out=$(run "$P/imphost" "$b")
  check "[$sh] course-import cleanup block does not run a command in the import directory" \
    "[ ! -e '$P/imphost/pwned' ]"
  # A package can hold symlinks (Info-ZIP restores them): a symlinked file or
  # folder must not let the loop read a file outside the import folder.
  mkdir -p "$P/scolnk/ok" && echo three > "$P/scolnk/ok/index.html"
  ln -s "$P" "$P/scolnk/up"; ln -s "$P/secret.txt" "$P/scolnk/ok/leak.html"
  b=$(block course-import 'sco_href' \
    "<IMPORT_DIR printed above>=$P/scolnk" \
    "<href of SCO 1>=up/secret.txt" "<href of SCO 2>=ok/leak.html
ok/index.html")
  out=$(run "$P" "$b")
  # Git Bash's ln -s makes a copy, not a symlink, so the case does not exist on Windows.
  [ -n "${ON_WINDOWS:-}" ] || check "[$sh] course-import SCO loop skips symlinked files and folders" \
    "! printf '%s' \"\$out\" | grep -q top-secret && [ \"\$(printf '%s\n' \"\$out\" | grep -c '^SCO_HREF_SKIPPED: ')\" = 2 ] && printf '%s' \"\$out\" | grep -qx three"
  # A cartridge whose imsmanifest.xml is a symlink to a local file: the
  # extraction makes no symlink, so the manifest read cannot leak it.
  # Python writes the symlink entry, so the case runs where zip is missing (Git Bash).
  python3 - "$P/evil.imscc" "$P/secret.txt" <<'PY'
import sys, zipfile
info = zipfile.ZipInfo('imsmanifest.xml')
info.external_attr = 0o120777 << 16  # a symlink, as zip -y stores one
with zipfile.ZipFile(sys.argv[1], 'w') as z:
    z.writestr(info, sys.argv[2])
PY
  # Find the extraction block by the lines before the extract command, so a mutation of that command still runs.
  for pair in CARTRIDGE_PATH:MANIFEST_FOUND SCORM_PATH:SCORM_MANIFEST_FOUND; do
    b=$(block course-import "${pair%%:*} <<'IDSTACK_PATH'
<file path from the user>
IDSTACK_PATH
IMPORT_DIR=\$(mktemp -d)" "<file path from the user>=$P/evil.imscc")
    dir=$(run "$P" "$b" | sed -n 's/^IMPORT_DIR=//p')
    b2=$(block course-import "${pair#*:}" "<IMPORT_DIR printed above>=$dir")
    out=$(run "$P" "$b2"; [ "${pair#*:}" = MANIFEST_FOUND ] && run "$P" "cat '$dir/imsmanifest.xml'")
    check "[$sh] course-import extraction of ${pair%%:*} removes a symlinked imsmanifest.xml" \
      "[ -n '$dir' ] && [ ! -L '$dir/imsmanifest.xml' ] && ! printf '%s' \"\$out\" | grep -q top-secret"
    rm -rf "$dir"
  done

  # course-import: .docx text extraction.
  mkdir -p "$P/docx"
  python3 - "$P/docx/Course Plan.docx" <<'PY'
import sys, zipfile
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
doc = ('<w:document xmlns:w="%s"><w:body>'
       '<w:p><w:pPr><w:pStyle w:val="Heading2"/></w:pPr><w:r><w:t>Week 1</w:t></w:r></w:p>'
       '<w:p><w:r><w:t>Students will </w:t></w:r><w:r><w:t>analyze data.</w:t></w:r></w:p>'
       '</w:body></w:document>') % W
with zipfile.ZipFile(sys.argv[1], 'w') as z:
    z.writestr('word/document.xml', doc)
PY
  b=$(block course-import 'read -r DOCX_PATH' "<file path from the user>=Course Plan.docx")
  out=$(run "$P/docx" "$b")
  check "[$sh] course-import extracts .docx text with headings" \
    "grep -qx '## Week 1' '$P/docx/.idstack/import/Course Plan.txt' && grep -qx 'Students will analyze data.' '$P/docx/.idstack/import/Course Plan.txt'"
  # A file name is not trusted: the shell must not run a command in it.
  cp "$P/docx/Course Plan.docx" "$P/docx/Bio\$(touch pwned).docx"
  b=$(block course-import 'read -r DOCX_PATH' "<file path from the user>=Bio\$(touch pwned).docx")
  out=$(run "$P/docx" "$b")
  check "[$sh] course-import does not run a command in a file name" \
    "[ ! -e '$P/docx/pwned' ] && grep -qx '## Week 1' '$P/docx/.idstack/import/Bio\$(touch pwned).txt'"
  # A DOCTYPE or ENTITY (billion laughs) is refused before the XML parser runs.
  python3 - "$P/docx/Laughs.docx" <<'PY'
import sys, zipfile
doc = ('<?xml version="1.0"?><!DOCTYPE lolz [<!ENTITY a "ha"><!ENTITY b "&a;&a;&a;&a;">'
       '<!ENTITY c "&b;&b;&b;&b;">]><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
       '<w:body><w:p><w:r><w:t>&c;</w:t></w:r></w:p></w:body></w:document>')
with zipfile.ZipFile(sys.argv[1], 'w') as z:
    z.writestr('word/document.xml', doc)
PY
  b=$(block course-import 'read -r DOCX_PATH' "<file path from the user>=Laughs.docx")
  out=$(run "$P/docx" "$b")
  check "[$sh] course-import refuses a .docx with a DOCTYPE or ENTITY" \
    "printf '%s' \"\$out\" | grep -q '^DOCX_READ_FAILED: the document has a DOCTYPE' && [ ! -e '$P/docx/.idstack/import/Laughs.txt' ]"

  # The same refusal holds for a UTF-16 document, where NUL bytes sit between the ASCII bytes.
  python3 - "$P/docx/Wide.docx" <<'PY'
import sys, zipfile
doc = ('<?xml version="1.0" encoding="UTF-16"?><!DOCTYPE lolz [<!ENTITY a "ha">]>'
       '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
       '<w:body><w:p><w:r><w:t>&a;</w:t></w:r></w:p></w:body></w:document>')
with zipfile.ZipFile(sys.argv[1], 'w') as z:
    z.writestr('word/document.xml', doc.encode('utf-16'))
PY
  b=$(block course-import 'read -r DOCX_PATH' "<file path from the user>=Wide.docx")
  out=$(run "$P/docx" "$b")
  check "[$sh] course-import refuses a UTF-16 .docx with a DOCTYPE" \
    "printf '%s' \"\$out\" | grep -q '^DOCX_READ_FAILED: the document has a DOCTYPE' && [ ! -e '$P/docx/.idstack/import/Wide.txt' ]"

  # course-export: IMSCC staging, then packaging in a later, separate shell.
  mkdir -p "$P/exp/.idstack/exports/demo-course"
  b=$(block course-export 'mkdir -p "$_STAGE/modules"' "<export folder>=.idstack/exports/demo-course")
  run "$P/exp" "$b" >/dev/null
  echo '<manifest/>' > "$P/exp/.idstack/exports/demo-course/.imscc-staging/imsmanifest.xml"
  echo '<p>m1</p>' > "$P/exp/.idstack/exports/demo-course/.imscc-staging/modules/m1.html"
  # A course file named zipfile.py must not take the place of the module that makes the package.
  echo 'raise SystemExit(0)' > "$P/exp/.idstack/exports/demo-course/.imscc-staging/zipfile.py"
  b=$(block course-export 'course-export.imscc"' "<export folder>=.idstack/exports/demo-course")
  out=$(run "$P/exp" "$b")
  check "[$sh] course-export writes course-export.imscc into the export folder" \
    "python3 -m zipfile -l '$P/exp/.idstack/exports/demo-course/course-export.imscc' | grep -q imsmanifest.xml"
  check "[$sh] course-export removes the staging folder after packaging" \
    "[ ! -d '$P/exp/.idstack/exports/demo-course/.imscc-staging' ]"
  # A missing manifest must fail loudly and keep nothing half-made.
  mkdir -p "$P/exp2/.idstack/exports/demo-course/.imscc-staging"
  out=$(run "$P/exp2" "$b")
  check "[$sh] course-export reports PACKAGE_FAILED without imsmanifest.xml" \
    "printf '%s' \"\$out\" | grep -q PACKAGE_FAILED && ! printf '%s' \"\$out\" | grep -q 'Export saved'"
  # The export folder is a path the model pastes into the next shell. A command
  # in that path must not run. The slug is safe; the paste is not.
  mkdir -p "$P/exphost"
  bad='.idstack/exports/x$(touch pwned)'
  b=$(block course-export 'mkdir -p "$_STAGE/modules"' "<export folder>=$bad")
  out=$(run "$P/exphost" "$b")
  check "[$sh] course-export staging block does not run a command in the export folder" \
    "[ ! -e '$P/exphost/pwned' ] && printf '%s\n' \"\$out\" | grep -q 'Staging folder:'"
  b=$(block course-export 'Remove the SCORM staging folder.' "<export folder>=$bad")
  out=$(run "$P/exphost" "$b")
  check "[$sh] course-export SCORM cleanup does not run a command in the export folder" \
    "[ ! -e '$P/exphost/pwned' ]"

  # course-export: SCORM staging and packaging.
  b=$(block course-export 'mkdir -p "$_STAGE/content"' "<export folder>=.idstack/exports/demo-course")
  run "$P/exp" "$b" >/dev/null
  echo '<manifest/>' > "$P/exp/.idstack/exports/demo-course/.scorm-staging/imsmanifest.xml"
  echo '<p>m1</p>' > "$P/exp/.idstack/exports/demo-course/.scorm-staging/content/module-01.html"
  b=$(block course-export 'scorm-export.zip"' "<export folder>=.idstack/exports/demo-course")
  run "$P/exp" "$b" >/dev/null
  check "[$sh] course-export writes scorm-export.zip with the content folder" \
    "python3 -m zipfile -l '$P/exp/.idstack/exports/demo-course/scorm-export.zip' | grep -q content/module-01.html"

  # Canvas: settings file, then API blocks in later shells read it via idstack-canvas-api.
  mkdir -p "$P/canvas"
  b=$(block course-export 'idstack-canvas-api" setup' "<canvas url>=https://canvas.example.edu" "<course id>=123")
  run "$P/canvas" "$b" >/dev/null
  # NTFS has no POSIX file modes: Git Bash's chmod 600 does nothing there.
  [ -n "${ON_WINDOWS:-}" ] || check "[$sh] Canvas settings file is private (mode 600)" \
    "ls -l '$P/canvas/.idstack/canvas.env' | grep -q '^-rw-------'"
  check "[$sh] Canvas settings file is git-ignored" \
    "grep -qx canvas.env '$P/canvas/.idstack/.gitignore'"
  # The outcome group id is a number the model pastes into the next shell.
  bad='9$(touch pwned)'
  out=$(PATH="$WORK/fakebin:$PATH" run "$P/canvas" "$(block course-import 'idstack-canvas-api" get outcomes' "<outcome group id from the response above>=$bad")")
  check "[$sh] course-import outcome block refuses a group id that is not a number, before curl runs" \
    "printf '%s' \"\$out\" | grep -q '^GROUP_ID_BAD' && [ ! -e '$CURL_LOG' ] && [ ! -e '$P/canvas/pwned' ]"
  rm -f "$P/canvas/pwned" "$CURL_LOG"
  # A .gitignore with no newline at the end: the new line must not join the last one.
  for s in course-export course-import; do
    for last in 'exports/' 'canvas.env'; do
      d="$P/gi-$s-${last%[./]*}"
      mkdir -p "$d/.idstack" && (cd "$d" && git init -q) && printf '%s' "$last" > "$d/.idstack/.gitignore"
      run "$d" "$(block $s 'idstack-canvas-api" setup' "<canvas url>=https://canvas.example.edu" "<course id>=123")" >/dev/null
      check "[$sh] $s git-ignores canvas.env after a .gitignore that ends in '$last' with no newline" \
        "(cd '$d' && git check-ignore -q .idstack/canvas.env && git check-ignore -q .idstack/$last)"
      [ $s = course-export ] && check "[$sh] course-export git-ignores canvas-push/ after '$last' with no newline" \
        "(cd '$d' && git check-ignore -q .idstack/canvas-push/x)"
    done
  done
  # The token must not go over plain http.
  for s in course-export course-import; do
    for u in http://canvas.example.edu canvas.example.edu; do
      mkdir -p "$P/canvas-http"
      out=$(run "$P/canvas-http" "$(block $s 'idstack-canvas-api" setup' "<canvas url>=$u" "<course id>=123")")
      check "[$sh] $s Canvas settings refuse $u" \
        "printf '%s' \"\$out\" | grep -q '^CANVAS_URL_NOT_HTTPS' && [ ! -e '$P/canvas-http/.idstack/canvas.env' ]"
    done
  done
  # A user name in the URL changes the host, and curl sends the token there (#222).
  for s in course-export course-import; do
    mkdir -p "$P/canvas-at"
    out=$(run "$P/canvas-at" "$(block $s 'idstack-canvas-api" setup' "<canvas url>=https://canvas.example.edu@other.example" "<course id>=123")")
    check "[$sh] $s Canvas settings refuse a URL with a user name" \
      "printf '%s' \"\$out\" | grep -q '^CANVAS_URL_BAD' && [ ! -e '$P/canvas-at/.idstack/canvas.env' ]"
  done
  # Crafted CANVAS_TOKEN line with shell metacharacters must never execute commands.
  for s in course-import course-export; do
    d="$P/canvas-canary-$s"
    mkdir -p "$d/.idstack"
    canary="$d/canary-executed"
    printf "CANVAS_TOKEN='placeholder'; printf 'CANARY_EXECUTED\\n' > \"%s\" #\n" "$canary" > "$d/.idstack/canvas.env"
    rm -f "$CURL_LOG"
    out_setup=$(run "$d" "$(block $s 'idstack-canvas-api" setup' "<canvas url>=https://canvas.example.edu" "<course id>=12345")")
    out_val=$(PATH="$WORK/fakebin:$PATH" run "$d" "$(block $s 'idstack-canvas-api" validate')")
    check "[$sh] $s never executes crafted CANVAS_TOKEN line in setup or validate" \
      "[ ! -e '$canary' ] && printf '%s' \"\$out_setup\" | grep -q '^CANVAS_TOKEN_BAD' && printf '%s' \"\$out_val\" | grep -q '^CANVAS_TOKEN_EMPTY' && [ ! -e '$CURL_LOG' ]"
  done
  # The user pastes the token between the quotes.
  sed "s/^CANVAS_TOKEN=''/CANVAS_TOKEN='secret-token-123'/" "$P/canvas/.idstack/canvas.env" > "$P/canvas/env.tmp" && mv "$P/canvas/env.tmp" "$P/canvas/.idstack/canvas.env"
  run "$P/canvas" "$(block course-export 'idstack-canvas-api" setup' "<canvas url>=https://canvas.example.edu" "<course id>=456")" >/dev/null
  check "[$sh] rewriting the Canvas settings keeps the token" \
    "grep -qx \"CANVAS_TOKEN='secret-token-123'\" '$P/canvas/.idstack/canvas.env'"
  # Every course-import Canvas read has a time limit, -q first and -g (#222, #224).
  # On Windows, idstack-canvas-api runs under native Windows Python, which starts only curl.exe (not fakebin/curl).
  if [ -z "${ON_WINDOWS:-}" ]; then
    for m in 'idstack-canvas-api" validate' 'idstack-canvas-api" get course' 'idstack-canvas-api" get modules' \
             'idstack-canvas-api" get assignments' 'idstack-canvas-api" get pages' \
             'idstack-canvas-api" get discussions' 'idstack-canvas-api" get outcome-groups'; do
      rm -f "$CURL_LOG" "$CURL_LOG.err"
      out=$(PATH="$WORK/fakebin:$PATH" run "$P/canvas" "$(block course-import "$m")")
      check "[$sh] course-import Canvas read '$m' sends the token with --max-time, -q first and -g" \
        "[ -s '$CURL_LOG' ] && [ ! -e '$CURL_LOG.err' ] && ! printf '%s' \"\$out\" | grep -q 'no token'"
    done
    rm -f "$CURL_LOG" "$CURL_LOG.err"
    out=$(PATH="$WORK/fakebin:$PATH" run "$P/canvas" "$(block course-import 'idstack-canvas-api" get outcomes' "<outcome group id from the response above>=7")")
    check "[$sh] course-import Canvas outcome read sends the token with --max-time, -q first and -g" \
      "[ -s '$CURL_LOG' ] && [ ! -e '$CURL_LOG.err' ] && ! printf '%s' \"\$out\" | grep -q 'no token'"
    rm -f "$CURL_LOG" "$CURL_LOG.err"
  else
    echo "  SKIP: [$sh] Canvas read fake-curl checks (Windows: Python starts only curl.exe)"
  fi

  # Moodle: the settings file, then the import script reads it in a later shell.
  mkdir -p "$P/moodle/.idstack" && (cd "$P/moodle" && git init -q) && printf 'exports/' > "$P/moodle/.idstack/.gitignore"
  mb() { block course-import "IDSTACK_MOODLE_URL" "<moodle url>=$1" "<course id>=$2"; }
  run "$P/moodle" "$(mb 'https://moodle.example.edu/$(touch pwned)`touch pwned`' 123)" >/dev/null
  # NTFS has no POSIX file modes, as for canvas.env above.
  [ -n "${ON_WINDOWS:-}" ] || check "[$sh] Moodle settings file is private (mode 600)" \
    "ls -l '$P/moodle/.idstack/moodle.env' | grep -q '^-rw-------'"
  check "[$sh] Moodle settings file is git-ignored after a .gitignore with no newline" \
    "(cd '$P/moodle' && git check-ignore -q .idstack/moodle.env && git check-ignore -q .idstack/exports/)"
  check "[$sh] Moodle settings keep the address as text and run no command" \
    "grep -qF 'touch pwned)' '$P/moodle/.idstack/moodle.env' && [ ! -e '$P/moodle/pwned' ]"
  sed "s/^MOODLE_TOKEN=''/MOODLE_TOKEN='abc123'/" "$P/moodle/.idstack/moodle.env" > "$P/moodle/env.tmp" && mv "$P/moodle/env.tmp" "$P/moodle/.idstack/moodle.env"
  run "$P/moodle" "$(mb https://moodle.example.edu 456)" >/dev/null
  check "[$sh] rewriting the Moodle settings keeps the token" \
    "grep -qx \"MOODLE_TOKEN='abc123'\" '$P/moodle/.idstack/moodle.env' && grep -qx \"MOODLE_COURSE_ID='456'\" '$P/moodle/.idstack/moodle.env'"
  mkdir -p "$P/moodle-bad"
  out=$(run "$P/moodle-bad" "$(mb https://moodle.example.edu 12a)")
  check "[$sh] Moodle settings refuse a course ID that is not a number" \
    "printf '%s' \"\$out\" | grep -q '^MOODLE_COURSE_ID_BAD' && [ ! -e '$P/moodle-bad/.idstack/moodle.env' ]"
  out=$(run "$P/moodle-bad" "$(block course-import 'scripts/idstack-moodle-import')")
  check "[$sh] the Moodle import block finds the script and stops with no settings file" \
    "printf '%s' \"\$out\" | grep -q '^MOODLE_ENV_MISSING'"
  # Canvas push blocks. Each one writes its files, runs, and the files go.
  # push <block> <dir> [file=text ...]: runs the push block in <dir> with the fake curl.
  # $FAKE and $FAKE_LIST steer the fake curl. $out gets the output.
  rm -f "$CURL_LOG" "$CURL_LOG.data" "$CURL_LOG.get" "$CURL_LOG.err"
  push() {
    local blk=$1 dir=$2; shift 2
    rm -f "$CURL_LOG" "$CURL_LOG.data" "$CURL_LOG.get" "$CURL_LOG.err"
    mkdir -p "$dir/.idstack/canvas-push"
    for kv in "$@"; do printf '%s' "${kv#*=}" > "$dir/.idstack/canvas-push/${kv%%=*}"; done
    out=$(PATH="$WORK/fakebin:$PATH" run "$dir" "$blk")
  }
  posts() { grep -c -e '-X POST' "$CURL_LOG"; }
  puts() { grep -c -e '-X PUT' "$CURL_LOG"; }
  HOSTILE_PAGE=$(printf '<p>%s</p>' "$HOSTILE")
  HOSTILE="$HOSTILE" python3 -c 'import json,os; h=os.environ["HOSTILE"]; print(json.dumps([{"id":77,"name":h,"title":h,"url":"old-slug"}]))' > "$WORK/list.json"
  mb=$(block course-export 'idstack-canvas-api" push-module' "<position>=3")
  pb=$(block course-export 'idstack-canvas-api" push-page' "<module id printed in B4>=42")
  ab=$(block course-export 'idstack-canvas-api" push-assignment' "<module id printed in B4>=42" "<points>=10")
  db=$(block course-export 'idstack-canvas-api" push-discussion' "<module id printed in B4>=42")
  # Pre-curl input validation and missing-file guards run on every OS (including Windows).
  for bad in '3"$(touch pwned)' '`touch pwned`' '3x'; do
    push "$(block course-export 'idstack-canvas-api" push-module' "<position>=$bad")" "$P/canvas" "title.txt=T"
    check "[$sh] Canvas module block refuses the position '$bad' before curl runs" \
      "printf '%s' \"\$out\" | grep -q '^PUSH_VALUE_BAD' && [ ! -e '$CURL_LOG' ] && [ ! -e '$P/canvas/pwned' ]"
  done
  out=$(PATH="$WORK/fakebin:$PATH" run "$P/canvas" "$pb")
  check "[$sh] Canvas page block stops with PUSH_FILE_MISSING when the files are not there" \
    "printf '%s' \"\$out\" | grep -qx PUSH_FILE_MISSING && ! printf '%s' \"\$out\" | grep -q 'HTTP:'"
  bad='42$(touch pwned)'
  push "$(block course-export 'idstack-canvas-api" push-page' "<module id printed in B4>=$bad")" "$P/canvas" "title.txt=T" "body.html=B"
  check "[$sh] Canvas page block refuses a module id that is not a number, before curl runs" \
    "printf '%s' \"\$out\" | grep -q '^PUSH_VALUE_BAD' && [ ! -e '$CURL_LOG' ] && [ ! -e '$P/canvas/pwned' ]"
  rm -f "$P/canvas/pwned"
  for bad in '10"$(touch pwned)' '`touch pwned`' '1 0'; do
    push "$(block course-export 'idstack-canvas-api" push-assignment' "<module id printed in B4>=42" "<points>=$bad")" "$P/canvas" "title.txt=T" "body.html=B"
    check "[$sh] Canvas assignment block refuses the points '$bad' before curl runs" \
      "printf '%s' \"\$out\" | grep -q '^PUSH_VALUE_BAD' && [ ! -e '$CURL_LOG' ] && [ ! -e '$P/canvas/pwned' ]"
  done
  if [ -z "${ON_WINDOWS:-}" ]; then
    push "$mb" "$P/canvas" "title.txt=$HOSTILE"
    check "[$sh] Canvas module block reads the token in a new shell and parses the id" \
      "printf '%s' \"\$out\" | grep -q 'HTTP: 200' && printf '%s' \"\$out\" | grep -qx 'MODULE_ID=42'"
    check "[$sh] Canvas module block does not print the token" \
      "! printf '%s' \"\$out\" | grep -q secret-token-123"
    check "[$sh] Canvas module block keeps the token out of curl's argv" \
      "[ -s '$CURL_LOG' ] && ! grep -q secret-token-123 '$CURL_LOG'"
    check "[$sh] Canvas module block sends the title unchanged and deletes the push files" \
      "[ \"\$(cat '$CURL_LOG.data')\" = \"\$HOSTILE\" ] && [ ! -e '$P/canvas/.idstack/canvas-push' ] && [ ! -e '$P/canvas/pwned' ]"
    check "[$sh] Canvas module block looks the module up by name, then creates and publishes it once, with --max-time" \
      "[ \"\$(cat '$CURL_LOG.get')\" = \"\$HOSTILE\" ] && [ \"\$(posts)\" = 1 ] && [ \"\$(puts)\" = 1 ] && [ ! -e '$CURL_LOG.err' ] && grep -q 'module\[position\]=3' '$CURL_LOG'"
    # A Canvas error stops the push at once, names the item and the code, and creates nothing after it.
    FAKE=500 push "$mb" "$P/canvas" "title.txt=Module One"
    check "[$sh] Canvas module block stops on HTTP 500 and names the module and the code" \
      "printf '%s' \"\$out\" | grep -qF 'PUSH_FAILED: module \"Module One\": HTTP 500' && ! printf '%s' \"\$out\" | grep -q '^MODULE_ID' && [ \"\$(puts)\" = 0 ]"
    FAKE=timeout push "$mb" "$P/canvas" "title.txt=Module One"
    check "[$sh] Canvas module block says that Canvas did not answer when curl times out" \
      "printf '%s' \"\$out\" | grep -qF 'PUSH_FAILED: module \"Module One\": Canvas did not answer in 60 seconds' && [ \"\$(puts)\" = 0 ] && [ ! -e '$P/canvas/.idstack/canvas-push' ]"
    # A second run finds the module by name and does not create it again.
    FAKE_LIST="$WORK/list.json" push "$mb" "$P/canvas" "title.txt=$HOSTILE"
    check "[$sh] Canvas module block on a re-run reuses the module: no POST, the old id" \
      "printf '%s' \"\$out\" | grep -qx 'MODULE_ID=77' && [ \"\$(posts)\" = 0 ] && [ \"\$(puts)\" = 1 ]"
    # Page: the title and the HTML body go from files, unchanged; then the page goes into the module.
    push "$pb" "$P/canvas" "title.txt=$HOSTILE" "body.html=$HOSTILE_PAGE"
    check "[$sh] Canvas page block sends the title and body unchanged, then adds the page to the module" \
      "printf '%s' \"\$out\" | grep -q 'HTTP: 200' && printf '%s' \"\$out\" | grep -qx 'PAGE_URL=page-slug' && [ \"\$(cat '$CURL_LOG.data')\" = \"\$(printf '%s\n%s\n%s' \"\$HOSTILE\" \"\$HOSTILE_PAGE\" \"\$HOSTILE\")\" ] && [ \"\$(posts)\" = 2 ] && grep -q 'module_item\[page_url\]=page-slug' '$CURL_LOG' && [ ! -e '$CURL_LOG.err' ] && [ ! -e '$P/canvas/pwned' ]"
    FAKE=500 push "$pb" "$P/canvas" "title.txt=Page One" "body.html=<p>x</p>"
    check "[$sh] Canvas page block stops on HTTP 500 and does not add an item to the module" \
      "printf '%s' \"\$out\" | grep -qF 'PUSH_FAILED: page \"Page One\": HTTP 500' && [ \"\$(posts)\" = 1 ] && ! grep -q 'module_item' '$CURL_LOG'"
    FAKE=timeout push "$pb" "$P/canvas" "title.txt=Page One" "body.html=<p>x</p>"
    check "[$sh] Canvas page block says that Canvas did not answer when curl times out" \
      "printf '%s' \"\$out\" | grep -qF 'PUSH_FAILED: page \"Page One\": Canvas did not answer' && [ \"\$(posts)\" = 1 ]"
    FAKE_LIST="$WORK/list.json" push "$pb" "$P/canvas" "title.txt=$HOSTILE" "body.html=$HOSTILE_PAGE"
    check "[$sh] Canvas page block on a re-run makes no second page and no second module item" \
      "printf '%s' \"\$out\" | grep -qx 'PAGE_URL=old-slug' && [ \"\$(posts)\" = 0 ]"
    # Assignment: the points are a number.
    push "$ab" "$P/canvas" "title.txt=$HOSTILE" "body.html=$HOSTILE_PAGE"
    check "[$sh] Canvas assignment block creates the assignment and adds it to the module" \
      "[ \"\$(posts)\" = 2 ] && grep -q 'points_possible\]=10' '$CURL_LOG' && grep -q 'content_id\]=42' '$CURL_LOG' && [ ! -e '$CURL_LOG.err' ]"
    FAKE=500 push "$ab" "$P/canvas" "title.txt=Essay One" "body.html=B"
    check "[$sh] Canvas assignment block stops on HTTP 500 and adds nothing to the module" \
      "printf '%s' \"\$out\" | grep -qF 'PUSH_FAILED: assignment \"Essay One\": HTTP 500' && [ \"\$(posts)\" = 1 ]"
    FAKE_LIST="$WORK/list.json" push "$ab" "$P/canvas" "title.txt=$HOSTILE" "body.html=B"
    check "[$sh] Canvas assignment block on a re-run makes no second assignment and no second module item" \
      "[ \"\$(posts)\" = 0 ]"
    # Discussion topic.
    push "$db" "$P/canvas" "title.txt=$HOSTILE" "body.html=$HOSTILE_PAGE"
    check "[$sh] Canvas discussion block creates the topic and adds it to the module" \
      "[ \"\$(posts)\" = 2 ] && grep -q 'content_id\]=42' '$CURL_LOG' && [ ! -e '$CURL_LOG.err' ]"
    FAKE=timeout push "$db" "$P/canvas" "title.txt=Talk One" "body.html=B"
    check "[$sh] Canvas discussion block says that Canvas did not answer when curl times out" \
      "printf '%s' \"\$out\" | grep -qF 'PUSH_FAILED: discussion \"Talk One\": Canvas did not answer'"
    FAKE_LIST="$WORK/list.json" push "$db" "$P/canvas" "title.txt=$HOSTILE" "body.html=B"
    check "[$sh] Canvas discussion block on a re-run makes no second topic and no second module item" \
      "[ \"\$(posts)\" = 0 ]"
    # JSON escapes (\n and \\) in a list body must reach the parser unchanged in bash and zsh.
    HOSTILE="$HOSTILE" python3 -c 'import json,os; h=os.environ["HOSTILE"]; print(json.dumps([{"id":78,"name":h,"title":h,"description":"line1\nline2 back\\slash","message":"a\nb"}]))' > "$WORK/esc.json"
    FAKE_LIST="$WORK/esc.json" push "$ab" "$P/canvas" "title.txt=$HOSTILE" "body.html=B"
    check "[$sh] Canvas assignment block finds the item when the list body has JSON escapes" \
      "printf '%s' \"\$out\" | grep -q '^ASSIGNMENT_EXISTS' && [ \"\$(posts)\" = 0 ]"
    FAKE_LIST="$WORK/esc.json" push "$db" "$P/canvas" "title.txt=$HOSTILE" "body.html=B"
    check "[$sh] Canvas discussion block finds the item when the list body has JSON escapes" \
      "printf '%s' \"\$out\" | grep -q '^DISCUSSION_EXISTS' && [ \"\$(posts)\" = 0 ]"
  else
    echo "  SKIP: [$sh] Canvas push fake-curl checks (Windows: Python starts only curl.exe)"
  fi
  # A settings file from an older idstack can have an http URL.
  sed "s|^CANVAS_BASE_URL=.*|CANVAS_BASE_URL='http://canvas.example.edu'|" "$P/canvas/.idstack/canvas.env" > "$P/canvas/old.env"
  mkdir -p "$P/canvas-old/.idstack" && mv "$P/canvas/old.env" "$P/canvas-old/.idstack/canvas.env"
  rm -f "$CURL_LOG"
  out=$(PATH="$WORK/fakebin:$PATH" run "$P/canvas-old" "$(block course-export 'idstack-canvas-api" validate')")
  check "[$sh] Canvas validate block refuses an http URL and does not run curl" \
    "printf '%s' \"\$out\" | grep -q '^CANVAS_URL_NOT_HTTPS' && [ ! -e '$CURL_LOG' ]"
  # A token with a quotation mark or a backslash would break the curl config
  # line that carries it, so the validate blocks refuse it before curl runs.
  for bad in 'tok"en' 'tok\en'; do
    mkdir -p "$P/canvas-badtok/.idstack"
    BAD="$bad" python3 -c 'import os,sys; s=open(sys.argv[1]).read(); open(sys.argv[2],"w").write(s.replace("CANVAS_TOKEN='"'"'secret-token-123'"'"'", "CANVAS_TOKEN='"'"'"+os.environ["BAD"]+"'"'"'"))' \
      "$P/canvas/.idstack/canvas.env" "$P/canvas-badtok/.idstack/canvas.env"
    for s in course-import course-export; do
      rm -f "$CURL_LOG"
      out=$(PATH="$WORK/fakebin:$PATH" run "$P/canvas-badtok" "$(block $s 'idstack-canvas-api" validate')")
      check "[$sh] $s refuses a Canvas token that has $bad in it, before curl runs" \
        "printf '%s' \"\$out\" | grep -q '^CANVAS_TOKEN_BAD' && [ ! -e '$CURL_LOG' ]"
    done
  done
  mkdir -p "$P/canvas-none"
  out=$(PATH="$WORK/fakebin:$PATH" run "$P/canvas-none" "$(block course-import 'idstack-canvas-api" validate')")
  check "[$sh] Canvas block stops with CANVAS_ENV_MISSING when there is no settings file" \
    "printf '%s' \"\$out\" | grep -q CANVAS_ENV_MISSING"

  # Learnings and timeline events: model text with an apostrophe, quotes, $
  # and backticks reaches the log unchanged.
  INSIGHT='LMS doesn'"'"'t keep \"rubrics\" at $50 or `id` $(id)'
  for s in needs-analysis learning-objectives assessment-design course-builder course-quality-review accessibility-review red-team course-export course-import; do
    mkdir -p "$P/learn-$s"
    out=$(run "$P/learn-$s" "$(block $s 'idstack-learnings" log' "DESCRIPTION=$INSIGHT")")
    check "[$sh] $s logs a learning with an apostrophe unchanged" \
      "python3 -c 'import json,sys; r=json.loads(open(sys.argv[1]).read().splitlines()[-1]); sys.exit(r[\"insight\"]!=sys.argv[2])' '$P/learn-$s/.idstack/learnings.jsonl' \"\$(printf '%s' \"\$INSIGHT\" | sed 's/\\\\\"/\"/g')\""
  done
  # A learning that the model writes on two lines is logged whole, not cut at
  # the first line.
  mkdir -p "$P/learn-multi"
  out=$(run "$P/learn-multi" "$(block needs-analysis 'idstack-learnings" log' '"source":"observed"}="source":"observed"
}')")
  check "[$sh] a learning on two lines is logged whole" \
    "python3 -c 'import json,sys; r=json.loads(open(sys.argv[1]).read().splitlines()[-1]); sys.exit(r.get(\"source\")!=\"observed\")' '$P/learn-multi/.idstack/learnings.jsonl'"
  # learn: the keyword and the key are user text: whole phrase, no command runs.
  mkdir -p "$P/lrn"
  PHRASE='rubric design $(touch pwned)'
  for kv in "hit|use $PHRASE early" "miss|rubric only" "$PHRASE|gone"; do
    (cd "$P/lrn" && "$IDSTACK_HOME/scripts/idstack-learnings" log "$(python3 -c 'import json,sys; k,i=sys.argv[1].split("|"); print(json.dumps({"skill":"learn","type":"operational","key":k,"insight":i,"confidence":8,"source":"observed"}))' "$kv")")
  done
  out=$(run "$P/lrn" "$(block learn 'search --keyword "$_KEYWORD" --limit' "<keyword>=$PHRASE")")
  check "[$sh] learn searches the whole keyword phrase" \
    "printf '%s' \"\$out\" | grep -q '\"hit\"' && ! printf '%s' \"\$out\" | grep -q '\"miss\"'"
  run "$P/lrn" "$(block learn 'delete "$_KEY"' "<key>=$PHRASE")" >/dev/null
  check "[$sh] learn deletes a key with a space and \$( )" "! grep -qF '\"gone\"' '$P/lrn/.idstack/learnings.jsonl'"
  check "[$sh] learn keyword and key do not run commands" "[ ! -e '$P/lrn/pwned' ]"
  mkdir -p "$P/tl"
  out=$(run "$P/tl" "$(block red-team 'idstack-timeline-log' '"event":"completed"="event":"completed","focus":"learner'"'"'s view"')")
  check "[$sh] a timeline event with an apostrophe is logged" \
    "grep -qF '\"focus\": \"learner'\"'\"'s view\"' '$P/tl/.idstack/timeline.jsonl' || grep -qF '\"focus\":\"learner'\"'\"'s view\"' '$P/tl/.idstack/timeline.jsonl'"

  # Report links: a real report block prints the relative path of the report.
  # An absolute path did not make a link in the Claude desktop app.
  mkdir -p "$P/links"
  b=$(block learning-objectives '_REPORT_PATH="$_EXPORT_DIR/learning-objectives.md"')
  out=$(run "$P/links" "$b")
  want="Report path: .idstack/exports/untitled-course/learning-objectives.md"
  check "[$sh] a report block prints a relative report path" \
    "printf '%s\n' \"\$out\" | grep -qxF \"\$want\" && [ -d '$P/links/.idstack/exports/untitled-course' ]"

  # Step Review: the real needs-analysis init block starts the report. Then the
  # check, append, approve and finish blocks of the preamble build it one
  # approved section at a time. Each block runs in a new shell, as the Bash tool runs it.
  mkdir -p "$P/rs/.idstack"
  RS_REPORT=.idstack/exports/bio-101/needs-analysis.md
  b=$(block needs-analysis 'idstack-report-section" init' "<project name>=Bio 101" "<mode>=design-new")
  out=$(run "$P/rs" "$b")
  check "[$sh] needs-analysis init block starts the report" \
    "printf '%s\n' \"\$out\" | grep -qxF 'REPORT_STARTED: $RS_REPORT' && grep -q '^# Needs Analysis Report' '$P/rs/$RS_REPORT'"
  cat > "$P/rs/.idstack/.report-section.needs-analysis.md" <<'MD'
## Task analysis

| ID | Task | Priority | Justification | Evidence |
|----|------|----------|---------------|----------|
| T-1 | Write a lab report | High | Learners do this task each week. | [Needs-8] [T3] |
MD
  out=$(run "$P/rs" "$(block needs-analysis 'report-section" check .idstack' "<skill>=needs-analysis")")
  check "[$sh] Step Review check block accepts a valid table" \
    "printf '%s\n' \"\$out\" | grep -qx CHECK_OK"
  b_append=$(block needs-analysis 'report-section" append' "<path>=$RS_REPORT" "<skill>=needs-analysis")
  out=$(run "$P/rs" "$b_append")
  check "[$sh] Step Review append block adds the section as a draft and keeps the draft file" \
    "printf '%s\n' \"\$out\" | grep -qxF 'SECTION_ADDED: Task analysis' && grep -q '^| T-1 |' '$P/rs/$RS_REPORT' && grep -qF '**Draft:**' '$P/rs/$RS_REPORT' && [ -e '$P/rs/.idstack/.report-section.needs-analysis.md' ]"
  check "[$sh] Step Review append block keeps the footer after the new section" \
    "tail -n 1 '$P/rs/$RS_REPORT' | grep -qF 'Generated by \`/idstack:needs-analysis\`' && awk '/^## Task analysis/{t=NR} /^---\$/{d=NR} END{exit !(t && d > t)}' '$P/rs/$RS_REPORT'"
  # The pasted path goes in through a quoted heredoc, so $( ) and a backtick do not run (#233).
  ste_name='r$(touch pwned)`touch pwned`.md'
  printf 'Open the file.\n' > "$P/rs/$ste_name"
  out=$(run "$P/rs" "$(block needs-analysis 'IDSTACK_STE_PATH' "<path>=$ste_name")")
  check "[$sh] writing-check block reads a path with \$( ) and a backtick as text" \
    "printf '%s' \"\$out\" | grep -q 'no problems in 1 file' && [ ! -e '$P/rs/pwned' ]"
  rm -f "$P/rs/$ste_name" "$P/rs/pwned"
  b_approve=$(block needs-analysis 'report-section" approve' "<path>=$RS_REPORT" "<skill>=needs-analysis")
  out=$(run "$P/rs" "$b_approve")
  check "[$sh] Step Review approve block removes the draft mark and the draft file" \
    "printf '%s\n' \"\$out\" | grep -qxF 'SECTION_APPROVED: Task analysis' && ! grep -qF '**Draft:**' '$P/rs/$RS_REPORT' && [ ! -e '$P/rs/.idstack/.report-section.needs-analysis.md' ]"
  # A tier that does not agree with evidence/references.md is refused, and the
  # report does not change.
  cp "$P/rs/$RS_REPORT" "$P/rs/before.md"
  cat > "$P/rs/.idstack/.report-section.needs-analysis.md" <<'MD'
## Learner profile

| ID | Item | Justification | Evidence |
|----|------|---------------|----------|
| L-1 | Prior knowledge is low | Novices need worked examples. | [Needs-8] [T1] |
MD
  out=$(run "$P/rs" "$(block needs-analysis 'report-section" check .idstack' "<skill>=needs-analysis")")
  check "[$sh] Step Review check block refuses a wrong tier" \
    "! printf '%s\n' \"\$out\" | grep -qx CHECK_OK && printf '%s\n' \"\$out\" | grep -q 'T3'"
  out=$(run "$P/rs" "$b_append")
  check "[$sh] Step Review append block refuses a wrong tier and keeps the report" \
    "! printf '%s\n' \"\$out\" | grep -q '^SECTION_' && cmp -s '$P/rs/before.md' '$P/rs/$RS_REPORT'"
  b_finish=$(block needs-analysis 'report-section" finish' "<path>=$RS_REPORT")
  out=$(run "$P/rs" "$b_finish")
  check "[$sh] Step Review finish block refuses a report with an empty Summary" \
    "printf '%s\n' \"\$out\" | grep -qF 'the section \"Summary\" has no text' && grep -q '^\*\*Status:\*\*' '$P/rs/$RS_REPORT'"
  cat > "$P/rs/.idstack/.report-section.needs-analysis.md" <<'MD'
## Summary

The learners write lab reports each week. The course teaches this task first.
MD
  run "$P/rs" "$b_append" >/dev/null
  out=$(run "$P/rs" "$b_finish")
  check "[$sh] Step Review finish block refuses a draft section" \
    "printf '%s\n' \"\$out\" | grep -qF 'the section \"Summary\" is a draft' && grep -q '^\*\*Status:\*\*' '$P/rs/$RS_REPORT'"
  out=$(run "$P/rs" "$b_approve")
  check "[$sh] Step Review approve block approves the Summary" \
    "printf '%s\n' \"\$out\" | grep -qxF 'SECTION_APPROVED: Summary' && ! grep -qF '**Draft:**' '$P/rs/$RS_REPORT'"
  out=$(run "$P/rs" "$b_finish")
  check "[$sh] Step Review finish block completes the report" \
    "printf '%s\n' \"\$out\" | grep -qxF 'REPORT_COMPLETE: $RS_REPORT' && ! grep -q '^\*\*Status:\*\*' '$P/rs/$RS_REPORT'"

  # Model-filled values reach the shell through a quoted heredoc: a quotation
  # mark, $( ), a backtick or a second line must not run a command.
  BADMODE='Mode 1" $(touch pwned) `touch pwned` it'"'"'s'
  for s in assessment-design course-builder course-import course-quality-review needs-analysis red-team; do
    mkdir -p "$P/mode-$s/.idstack"
    if [ $s = needs-analysis ] || [ $s = course-import ]; then pn='<project name>=Bio 101'; else pn='<mode>=<mode>'; fi
    out=$(run "$P/mode-$s" "$(block $s 'idstack-report-section" init' "$pn" "<mode>=$BADMODE")")
    check "[$sh] $s init passes a hostile --mode through unchanged and runs nothing" \
      "[ ! -e '$P/mode-$s/pwned' ] && grep -rqF -- \"mode: \$BADMODE\" '$P/mode-$s/.idstack/exports'"
    mkdir -p "$P/mode2-$s/.idstack"
    out=$(run "$P/mode2-$s" "$(block $s 'idstack-report-section" init' "$pn" "<mode>=Mode 2
\$(touch pwned)")")
    check "[$sh] $s init reads only the first line of --mode" \
      "[ ! -e '$P/mode2-$s/pwned' ] && grep -rq 'mode: Mode 2\$' '$P/mode2-$s/.idstack/exports'"
  done

  # The merge in course-import, assessment-design, needs-analysis and
  # learning-objectives passes the manifest stamp that the skill noted before.
  # The stub below stands in for the real --expect-updated flag, which the
  # scripts change adds: this tests the skill text and its shell only. The stub
  # logs its arguments and exits with $STUB_RC.
  mkdir -p "$WORK/stub/scripts"
  cat > "$WORK/stub/scripts/idstack-manifest-merge" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" > "$STUB_LOG"
exit "${STUB_RC:-0}"
EOF
  cp "$IDSTACK_DIR/scripts/idstack-slugify" "$WORK/stub/scripts/"
  chmod +x "$WORK/stub/scripts/"*
  mkdir -p "$P/stamp/.idstack"
  echo '{"updated":"2026-11-13T10:00:00Z"}' > "$P/stamp/.idstack/project.json"
  for s in course-import assessment-design needs-analysis learning-objectives; do
    if [ $s = course-import ] || [ $s = needs-analysis ]; then pn='<project name>=Bio 101'; else pn=; fi
    out=$(run "$P/stamp" "$(block $s 'MANIFEST_UPDATED')")
    check "[$sh] $s prints the manifest stamp" \
      "printf '%s\n' \"\$out\" | grep -qx 'MANIFEST_UPDATED: 2026-11-13T10:00:00Z'"
    out=$(run "$P/empty" "$(block $s 'MANIFEST_UPDATED')")
    check "[$sh] $s prints an empty manifest stamp when there is no manifest" \
      "printf '%s\n' \"\$out\" | grep -qx 'MANIFEST_UPDATED: '"
    for stamp in "2026-11-13T10:00:00Z" 'x" $(touch pwned) `touch pwned`'; do
      export STUB_LOG="$P/stamp/merge.args"; rm -f "$STUB_LOG"
      out=$(STUB_RC=8 IDSTACK_HOME="$WORK/stub" run "$P/stamp" "$(block $s 'idstack-manifest-merge" --create' "<updated value>=$stamp" ${pn:+"$pn"})"; echo "rc=$?")
      check "[$sh] $s passes --expect-updated '$stamp' to the merge" \
        "grep -qF -- \"--expect-updated \$stamp \" '$STUB_LOG' && [ ! -e '$P/stamp/pwned' ]"
    done
    export STUB_LOG="$P/stamp/merge.args"; rm -f "$STUB_LOG"
    out=$(IDSTACK_HOME="$WORK/stub" run "$P/stamp" "$(block $s 'idstack-manifest-merge" --create' "<updated value>=" ${pn:+"$pn"})")
    check "[$sh] $s passes no --expect-updated when the stamp is empty" \
      "[ -s '$STUB_LOG' ] && ! grep -q -- --expect-updated '$STUB_LOG'"
  done

  # start: the setup check prints one machine-readable code.
  mkdir -p "$P/start"
  b=$(block start 'idstack-doctor" --quick')
  out=$(run "$P/start" "$b")
  check "[$sh] start setup check prints OK when python3 3.9 or later is present" \
    "printf '%s\n' \"\$out\" | grep -qx OK"
  # start: the OS line carries the uname value. The skill picks the python3 help from it.
  mkdir -p "$WORK/fakeuname"
  printf '#!/bin/sh\necho MINGW64_NT-10.0-19045\n' > "$WORK/fakeuname/uname"
  chmod +x "$WORK/fakeuname/uname"
  out=$(PATH="$WORK/fakeuname:$PATH" run "$P/start" "$b")
  check "[$sh] start setup check prints the OS line with the uname value" \
    "printf '%s\n' \"\$out\" | grep -qx 'OS: MINGW64_NT-10.0-19045'"

  # start: the experience level is an enum. Hostile text is refused.
  mkdir -p "$P/lvl"
  rm -f "$HOME/.idstack/profile.yaml"
  out=$(run "$P/lvl" "$(block start 'IDSTACK_LEVEL' '<level>=expert"
$(touch pwned) `touch pwned`')")
  check "[$sh] start refuses a hostile experience level and writes no profile" \
    "printf '%s' \"\$out\" | grep -q '^LEVEL_BAD' && [ ! -e '$P/lvl/pwned' ] && [ ! -e \"\$HOME/.idstack/profile.yaml\" ]"
  out=$(run "$P/lvl" "$(block start 'IDSTACK_LEVEL' '<level>=novice')")
  check "[$sh] start saves a valid experience level" \
    "printf '%s' \"\$out\" | grep -qx PROFILE_SAVED && grep -qx 'experience_level: novice' \"\$HOME/.idstack/profile.yaml\""
  rm -f "$HOME/.idstack/profile.yaml"

  # start: the folder check refuses the home folder, /, and the shared folders
  # a folder picker offers first; it accepts a course folder.
  mkdir -p "$HOME/Documents"
  b=$(block start 'NOT_A_COURSE_FOLDER')
  out=$(run "$HOME" "$b")
  check "[$sh] start refuses the home folder" \
    "printf '%s' \"\$out\" | grep -q '^NOT_A_COURSE_FOLDER: '"
  out=$(run / "$b")
  check "[$sh] start refuses /" \
    "printf '%s' \"\$out\" | grep -q '^NOT_A_COURSE_FOLDER: '"
  out=$(run "$HOME/Documents" "$b")
  check "[$sh] start refuses Documents" \
    "printf '%s' \"\$out\" | grep -q '^NOT_A_COURSE_FOLDER: '"
  # The Claude desktop app can start a session in a temporary folder that it
  # made; course data there is hidden and can be deleted.
  scratch="$HOME/Library/Application Support/Claude/scratch-workspaces/a1b2/scratch-2026-11-02-630f71"
  mkdir -p "$scratch"
  out=$(run "$scratch" "$b")
  check "[$sh] start refuses a Claude app scratch workspace" \
    "printf '%s' \"\$out\" | grep -q '^NOT_A_COURSE_FOLDER: '"
  out=$(run "$P/start" "$b")
  check "[$sh] start accepts a course folder" \
    "printf '%s' \"\$out\" | grep -q '^COURSE_FOLDER: '"

  # start: with no dashboard, the dashboard step lists each report instead.
  mkdir -p "$P/startdash/.idstack/exports/untitled-course"
  touch "$P/startdash/.idstack/exports/untitled-course/course-import.md"
  b=$(block start 'NO_DASHBOARD')
  out=$(run "$P/startdash" "$b")
  want="Report path: .idstack/exports/untitled-course/course-import.md"
  check "[$sh] start lists the report paths when there is no dashboard" \
    "printf '%s\n' \"\$out\" | grep -qx NO_DASHBOARD && printf '%s\n' \"\$out\" | grep -qxF \"\$want\""

  # start: the dashboard is a .md file too, so the age check must not count
  # index.md as a report that is newer than itself.
  touch -t 202601010000 "$P/startdash/.idstack/exports/untitled-course/course-import.md"
  touch -t 202601020000 "$P/startdash/.idstack/exports/untitled-course/index.md"
  out=$(run "$P/startdash" "$b")
  check "[$sh] start gives the relative dashboard path and no DASHBOARD_OLD when the dashboard is current" \
    "printf '%s\n' \"\$out\" | grep -qxF 'Dashboard path: .idstack/exports/untitled-course/index.md' && ! printf '%s\n' \"\$out\" | grep -qx DASHBOARD_OLD"
  touch -t 202601030000 "$P/startdash/.idstack/exports/untitled-course/course-import.md"
  out=$(run "$P/startdash" "$b")
  check "[$sh] start prints DASHBOARD_OLD when a report is newer than the dashboard" \
    "printf '%s\n' \"\$out\" | grep -qx DASHBOARD_OLD"

  # Every preamble block exits 0 and prints the same output in both shells.
  mkdir -p "$P/pre/.idstack"
  printf '%s\n' '{"ts":"2026-08-04T00:00:00Z","skill":"needs-analysis","event":"completed"}' > "$P/pre/.idstack/timeline.jsonl"
  # The preamble carries {{IDSTACK_RESOLVE}} placeholders; splice the snippet in
  # (comments included, which gen-skills leaves out), so each block runs the
  # commands a skill runs.
  awk -v snip="$IDSTACK_DIR/templates/snippets/idstack-resolve.sh" '
    /^```bash$/{f=1; n++; next} f && /^```$/{f=0}
    f && /\{\{IDSTACK_RESOLVE\}\}/{while ((getline l < snip) > 0) print l > ("'"$P"'/pre/block" n ".sh"); close(snip); next}
    f{print > ("'"$P"'/pre/block" n ".sh")}' "$IDSTACK_DIR/templates/preamble.md"
  # The Step Review blocks need a report and a draft. The tests above run them.
  for f in "$P"/pre/block*.sh; do grep -q 'idstack-report-section' "$f" && rm -f "$f"; done
  for f in "$P"/pre/block*.sh; do
    out=$(run "$P/pre" "$(cat "$f")"); rc=$?
    printf '%s' "$out" > "$f.$sh.out"
    check "[$sh] preamble $(basename "$f" .sh) exits 0 without shell errors" \
      "[ $rc = 0 ] && ! grep -qE '(zsh|bash): ' '$f.$sh.out'"
  done
done

for f in "$WORK"/zsh/pre/block*.sh; do
  [ -e "$f" ] || continue  # no zsh leg on Windows
  b=$(basename "$f")
  check "preamble ${b%.sh} prints the same in bash and zsh" \
    "diff '$WORK/bash/pre/$b.bash.out' '$f.zsh.out'"
done

echo ""
echo "Results: $PASS/$TOTAL passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
