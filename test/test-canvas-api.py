#!/usr/bin/env python3
"""Unit tests for scripts/idstack-canvas-api and scripts/lib/canvas_settings.py.

Uses a fake curl on PATH (no network). Verifies that .idstack/canvas.env is
always parsed as plain key-value text (never executed by a shell), that shell
metacharacters in CANVAS_TOKEN never execute commands, and that all setup,
validation, read, and push subcommands enforce URL/course/token validation
and curl stdin-only token passing.
"""

import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
SCRIPT = os.path.join(ROOT, 'scripts', 'idstack-canvas-api')
TOKEN = 'secret-token-123'
BASE = 'https://canvas.example.edu'

FAKE_CURL = r'''#!/usr/bin/env python3
import json, os, sys

argv = sys.argv[1:]
stdin = ''
if '-K' in argv:
    idx = argv.index('-K')
    if idx + 1 < len(argv) and argv[idx + 1] == '-':
        stdin = sys.stdin.read()

log = os.environ['FAKE_CURL_LOG']
uploads = []
for i, arg in enumerate(argv):
    if i > 0 and argv[i - 1] == '--data-urlencode' and '@' in arg:
        field, fp = arg.split('@', 1)
        with open(fp, encoding='utf-8', errors='replace') as f:
            uploads.append({'field': field, 'content': f.read()})

with open(log, 'a', encoding='utf-8') as f:
    f.write(json.dumps({'argv': argv, 'stdin': stdin, 'uploads': uploads}) + '\n')

if os.environ.get('FAKE_CURL_EXIT'):
    sys.exit(int(os.environ['FAKE_CURL_EXIT']))

if '-G' in argv:
    list_file = os.environ.get('FAKE_CURL_LIST')
    body = open(list_file, encoding='utf-8').read() if list_file else '[]'
    sys.stdout.write(body + '\n200')
    sys.exit(0)

status = os.environ.get('FAKE_CURL_STATUS', '200')
body = os.environ.get('FAKE_CURL_BODY', '{"id":42,"name":"Module 1","url":"page-slug"}')
sys.stdout.write(body + '\n' + status)
'''


class CanvasApiTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.proj = os.path.join(self.tmp, 'course')
        self.bin = os.path.join(self.tmp, 'bin')
        self.log = os.path.join(self.tmp, 'curl.log')
        os.makedirs(self.proj)
        os.makedirs(self.bin)
        curl = os.path.join(self.bin, 'curl')
        with open(curl, 'w', encoding='utf-8') as f:
            f.write(FAKE_CURL)
        os.chmod(curl, 0o755)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def write(self, rel, text):
        p = os.path.join(self.proj, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'w', encoding='utf-8') as f:
            f.write(text)
        return p

    def read(self, rel):
        with open(os.path.join(self.proj, rel), encoding='utf-8') as f:
            return f.read()

    def write_valid_env(self, base=BASE, course='12345', token=TOKEN):
        self.write(
            '.idstack/canvas.env',
            "CANVAS_BASE_URL='%s'\nCANVAS_COURSE_ID='%s'\nCANVAS_TOKEN='%s'\n" % (base, course, token),
        )

    def run_tool(self, *args, extra_env=None):
        env = dict(os.environ)
        env['PATH'] = self.bin + os.pathsep + env.get('PATH', '')
        env['FAKE_CURL_LOG'] = self.log
        env.pop('CURL_HOME', None)
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            [sys.executable, SCRIPT] + list(args),
            cwd=self.proj,
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            encoding='utf-8',
            errors='replace',
        )

    def clear_log(self):
        if os.path.exists(self.log):
            os.unlink(self.log)

    def calls(self):
        if not os.path.exists(self.log):
            return []
        with open(self.log, encoding='utf-8') as f:
            return [json.loads(line) for line in f if line.strip()]

    def assert_safe_curl_calls(self, expected_token=TOKEN):
        recorded = self.calls()
        self.assertTrue(len(recorded) > 0, 'expected at least one curl call')
        for c in recorded:
            argv = c['argv']
            self.assertEqual(argv[0], '-q', 'curl -q must be first: %r' % argv)
            self.assertIn('-K', argv)
            self.assertEqual(argv[argv.index('-K') + 1], '-')
            self.assertIn('-g', argv)
            self.assertIn('--max-time', argv)
            for a in argv:
                self.assertNotIn(expected_token, a, 'token leaked into curl argv')
            self.assertIn('header = "Authorization: Bearer %s"' % expected_token, c['stdin'])
            self.assertIn('proto = "=https"', c['stdin'])

    # --- Security: shell metacharacters & canary tests ---

    def test_canary_injection_never_executes_in_setup_or_validate(self):
        canary = os.path.join(self.tmp, 'canary-executed')
        malicious_line = "CANVAS_TOKEN='placeholder'; printf 'CANARY_EXECUTED\\n' > \"%s\" #\n" % canary
        self.write('.idstack/canvas.env', malicious_line)

        r_setup = self.run_tool('setup', '--url=%s' % BASE, '--course-id=12345')
        self.assertEqual(r_setup.returncode, 0, r_setup.stdout)
        self.assertFalse(os.path.exists(canary), 'canary file must not be created during setup')
        self.assertIn('CANVAS_TOKEN_BAD', r_setup.stdout)
        self.assertIn("CANVAS_TOKEN=''", self.read('.idstack/canvas.env'))

        r_val = self.run_tool('validate')
        self.assertNotEqual(r_val.returncode, 0)
        self.assertFalse(os.path.exists(canary), 'canary file must not be created during validate')
        self.assertEqual(self.calls(), [], 'curl must not run when token is empty/invalid')
        self.assertIn('CANVAS_TOKEN_EMPTY', r_val.stdout)

    def test_canary_injection_rejected_directly_by_validate(self):
        canary = os.path.join(self.tmp, 'canary-direct')
        self.write(
            '.idstack/canvas.env',
            "CANVAS_BASE_URL='%s'\nCANVAS_COURSE_ID='12345'\n"
            "CANVAS_TOKEN='placeholder'; printf 'CANARY_EXECUTED\\n' > \"%s\" #\n" % (BASE, canary),
        )
        r = self.run_tool('validate')
        self.assertEqual(r.returncode, 2)
        self.assertFalse(os.path.exists(canary))
        self.assertIn('CANVAS_TOKEN_BAD', r.stdout)
        self.assertEqual(self.calls(), [])

    def test_malformed_tokens_with_shell_metacharacters_rejected(self):
        canary = os.path.join(self.tmp, 'canary-meta')
        payloads = [
            "tok;touch %s" % canary,
            "tok;id",
            "$(touch %s)" % canary,
            "$(id)",
            "`touch %s`" % canary,
            "`id`",
            "tok'en",
            'tok"en',
            r"tok\en",
            "tok en",
            "tok\nen",
            "tok|id",
            "tok&id",
            "tok>out",
            "tok<in",
        ]
        for bad in payloads:
            if os.path.exists(self.log):
                os.unlink(self.log)
            self.write(
                '.idstack/canvas.env',
                "CANVAS_BASE_URL='%s'\nCANVAS_COURSE_ID='12345'\nCANVAS_TOKEN='%s'\n" % (BASE, bad),
            )
            r = self.run_tool('validate')
            self.assertEqual(r.returncode, 2, 'expected reject for %r, got: %s' % (bad, r.stdout))
            self.assertIn('CANVAS_TOKEN_BAD', r.stdout, 'expected CANVAS_TOKEN_BAD for %r' % bad)
            self.assertFalse(os.path.exists(canary), 'canary executed for %r' % bad)
            self.assertEqual(self.calls(), [], 'curl ran for bad token %r' % bad)

    # --- Setup tests ---

    def test_setup_writes_0600_and_gitignore(self):
        r = self.run_tool('setup', '--url=%s/' % BASE, '--course-id=12345', '--push-dir')
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn('Canvas settings file:', r.stdout)
        env_path = os.path.join(self.proj, '.idstack', 'canvas.env')
        if os.name != 'nt':
            mode = stat.S_IMODE(os.stat(env_path).st_mode)
            self.assertEqual(mode, 0o600)
        with open(env_path, 'rb') as f:
            self.assertNotIn(b'\r', f.read(), 'canvas.env must use LF line endings')
        with open(os.path.join(self.proj, '.idstack', '.gitignore'), 'rb') as f:
            self.assertNotIn(b'\r', f.read(), '.gitignore must use LF line endings')
        content = self.read('.idstack/canvas.env')
        self.assertEqual(
            content,
            "CANVAS_BASE_URL='%s'\nCANVAS_COURSE_ID='12345'\nCANVAS_TOKEN=''\n" % BASE,
        )
        gi = self.read('.idstack/.gitignore').splitlines()
        self.assertIn('canvas.env', gi)
        self.assertIn('canvas-push/', gi)

    def test_setup_preserves_valid_existing_token(self):
        self.write_valid_env(course='111', token=TOKEN)
        r = self.run_tool('setup', '--url=%s' % BASE, '--course-id=222')
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertNotIn('CANVAS_TOKEN_BAD', r.stdout)
        content = self.read('.idstack/canvas.env')
        self.assertIn("CANVAS_COURSE_ID='222'", content)
        self.assertIn("CANVAS_TOKEN='%s'" % TOKEN, content)

    def test_setup_gitignore_without_trailing_newline(self):
        self.write('.idstack/.gitignore', 'exports/')
        r = self.run_tool('setup', '--url=%s' % BASE, '--course-id=123')
        self.assertEqual(r.returncode, 0, r.stdout)
        lines = self.read('.idstack/.gitignore').splitlines()
        self.assertEqual(lines, ['exports/', 'canvas.env'])

    def test_setup_rejects_bad_urls_and_course_ids(self):
        for bad_url, code in [
            ('http://canvas.example.edu', 'CANVAS_URL_NOT_HTTPS'),
            ('canvas.example.edu', 'CANVAS_URL_NOT_HTTPS'),
            ('https://canvas.example.edu@evil.example', 'CANVAS_URL_BAD'),
            ('https://canvas.example.edu?x=1', 'CANVAS_URL_BAD'),
            ('https://canvas.example.edu#frag', 'CANVAS_URL_BAD'),
            ("https://canvas.example.edu/a'b", 'CANVAS_URL_BAD'),
            ('https://canvas.example.edu/a b', 'CANVAS_URL_BAD'),
        ]:
            r = self.run_tool('setup', '--url=%s' % bad_url, '--course-id=123')
            self.assertEqual(r.returncode, 2, 'expected failure for %s' % bad_url)
            self.assertIn(code, r.stdout)
            self.assertFalse(os.path.exists(os.path.join(self.proj, '.idstack', 'canvas.env')))

        for bad_id in ['', '12a', '12/users', '-1', '12;id']:
            r = self.run_tool('setup', '--url=%s' % BASE, '--course-id=%s' % bad_id)
            self.assertEqual(r.returncode, 2, 'expected failure for course_id=%r' % bad_id)
            self.assertIn('CANVAS_COURSE_ID_BAD', r.stdout)

    # --- Validate & Read tests ---

    def test_validate_and_check_course(self):
        self.write_valid_env()
        r = self.run_tool('validate')
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn('HTTP: 200', r.stdout)
        self.assertNotIn(TOKEN, r.stdout)
        self.assert_safe_curl_calls()
        self.assertTrue(self.calls()[0]['argv'][-1].endswith('/api/v1/users/self'))

        os.unlink(self.log)
        r2 = self.run_tool('check-course')
        self.assertEqual(r2.returncode, 0, r2.stdout)
        self.assertIn('HTTP: 200', r2.stdout)
        self.assertTrue(self.calls()[0]['argv'][-1].endswith('/api/v1/courses/12345'))

    def test_get_endpoints_and_group_id_validation(self):
        self.write_valid_env()
        endpoints = [
            (['get', 'course'], '/api/v1/courses/12345'),
            (['get', 'modules'], '/api/v1/courses/12345/modules?include[]=items&per_page=50'),
            (['get', 'assignments'], '/api/v1/courses/12345/assignments?per_page=50'),
            (['get', 'pages'], '/api/v1/courses/12345/pages?per_page=50'),
            (['get', 'discussions'], '/api/v1/courses/12345/discussion_topics?per_page=50'),
            (['get', 'outcome-groups'], '/api/v1/courses/12345/outcome_groups?per_page=50'),
            (['get', 'outcomes', '--group-id=7'], '/api/v1/courses/12345/outcome_groups/7/outcomes?per_page=50'),
        ]
        for cmd, suffix in endpoints:
            if os.path.exists(self.log):
                os.unlink(self.log)
            r = self.run_tool(*cmd)
            self.assertEqual(r.returncode, 0, '%r failed: %s' % (cmd, r.stdout))
            # The import tells a 404 or a 429 from an empty course by this line.
            self.assertEqual(r.stdout.splitlines()[-1], 'HTTP: 200')
            self.assert_safe_curl_calls()
            self.assertTrue(self.calls()[0]['argv'][-1].endswith(suffix))

        if os.path.exists(self.log):
            os.unlink(self.log)
        r_bad = self.run_tool('get', 'outcomes', '--group-id=7$(id)')
        self.assertEqual(r_bad.returncode, 2)
        self.assertIn('GROUP_ID_BAD', r_bad.stdout)
        self.assertEqual(self.calls(), [])

    def test_bom_and_crlf_and_export_prefix_in_canvas_env(self):
        self.write(
            '.idstack/canvas.env',
            "\ufeff  export CANVAS_BASE_URL='%s' \r\n"
            "\tCANVAS_COURSE_ID='12345'\r\n"
            "export CANVAS_TOKEN='%s'\r\n" % (BASE, TOKEN),
        )
        r = self.run_tool('validate')
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assert_safe_curl_calls()

    # --- Push tests ---

    def test_push_module_create_reuse_and_errors(self):
        self.write_valid_env()
        hostile = 'Q&A: $HOME `id` $(id) "done"'
        self.write('.idstack/canvas-push/title.txt', hostile)
        r = self.run_tool('push-module', '--position=3')
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn('HTTP: 200', r.stdout)
        self.assertIn('MODULE_ID=42', r.stdout)
        self.assertFalse(os.path.exists(os.path.join(self.proj, '.idstack', 'canvas-push')))
        self.assert_safe_curl_calls()

        # Re-run with existing module
        os.unlink(self.log)
        list_file = os.path.join(self.tmp, 'list.json')
        with open(list_file, 'w', encoding='utf-8') as f:
            json.dump([{'id': 77, 'name': hostile}], f)
        self.write('.idstack/canvas-push/title.txt', hostile)
        r2 = self.run_tool('push-module', '--position=3', extra_env={'FAKE_CURL_LIST': list_file})
        self.assertEqual(r2.returncode, 0, r2.stdout)
        self.assertIn('MODULE_EXISTS:', r2.stdout)
        self.assertIn('MODULE_ID=77', r2.stdout)
        posts = [c for c in self.calls() if '-X' in c['argv'] and 'POST' in c['argv']]
        self.assertEqual(len(posts), 0)

        # Bad position rejected before curl
        os.unlink(self.log)
        self.write('.idstack/canvas-push/title.txt', 'T')
        r3 = self.run_tool('push-module', '--position=-1')
        self.assertEqual(r3.returncode, 2)
        self.assertIn('PUSH_VALUE_BAD', r3.stdout)
        self.assertEqual(self.calls(), [])
        self.assertFalse(os.path.exists(os.path.join(self.proj, '.idstack', 'canvas-push')))

        # HTTP 500 stops push and cleans up
        self.clear_log()
        self.write('.idstack/canvas-push/title.txt', 'Module One')
        r4 = self.run_tool('push-module', '--position=1', extra_env={'FAKE_CURL_STATUS': '500'})
        self.assertEqual(r4.returncode, 5)
        self.assertIn('PUSH_FAILED: module "Module One": HTTP 500', r4.stdout)
        self.assertFalse(os.path.exists(os.path.join(self.proj, '.idstack', 'canvas-push')))

        # Timeout (rc=28)
        os.unlink(self.log)
        self.write('.idstack/canvas-push/title.txt', 'Module One')
        r5 = self.run_tool('push-module', '--position=1', extra_env={'FAKE_CURL_EXIT': '28'})
        self.assertEqual(r5.returncode, 5)
        self.assertIn('PUSH_FAILED: module "Module One" lookup: Canvas did not answer in 60 seconds', r5.stdout)

    def test_push_page_assignment_discussion(self):
        self.write_valid_env()

        # Page
        self.write('.idstack/canvas-push/title.txt', 'Week 1')
        self.write('.idstack/canvas-push/body.html', '<p>Hello</p>')
        r = self.run_tool('push-page', '--module-id=42')
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn('PAGE_URL=page-slug', r.stdout)
        self.assert_safe_curl_calls()

        # Missing push files
        r_miss = self.run_tool('push-page', '--module-id=42')
        self.assertEqual(r_miss.returncode, 2)
        self.assertIn('PUSH_FILE_MISSING', r_miss.stdout)

        # Assignment
        os.unlink(self.log)
        self.write('.idstack/canvas-push/title.txt', 'Essay 1')
        self.write('.idstack/canvas-push/body.html', '<p>Write</p>')
        r_a = self.run_tool('push-assignment', '--module-id=42', '--points=10.5')
        self.assertEqual(r_a.returncode, 0, r_a.stdout)
        self.assertIn('ASSIGN_ID=42', r_a.stdout)
        self.assert_safe_curl_calls()

        # Bad points
        os.unlink(self.log)
        self.write('.idstack/canvas-push/title.txt', 'Essay 1')
        self.write('.idstack/canvas-push/body.html', '<p>Write</p>')
        r_bad_pts = self.run_tool('push-assignment', '--module-id=42', '--points=10;id')
        self.assertEqual(r_bad_pts.returncode, 2)
        self.assertIn('PUSH_VALUE_BAD', r_bad_pts.stdout)
        self.assertEqual(self.calls(), [])

        # Discussion
        self.clear_log()
        self.write('.idstack/canvas-push/title.txt', 'Talk 1')
        self.write('.idstack/canvas-push/body.html', '<p>Discuss</p>')
        r_d = self.run_tool('push-discussion', '--module-id=42')
        self.assertEqual(r_d.returncode, 0, r_d.stdout)
        self.assertIn('TOPIC_ID=42', r_d.stdout)
        self.assert_safe_curl_calls()

    def test_push_page_reuses_existing_page_and_module_item(self):
        self.write_valid_env()
        list_file = os.path.join(self.tmp, 'page-items.json')
        with open(list_file, 'w', encoding='utf-8') as f:
            json.dump([{'id': 99, 'title': 'Week 1', 'url': 'week-1-existing'}], f)
        self.write('.idstack/canvas-push/title.txt', 'Week 1')
        self.write('.idstack/canvas-push/body.html', '<p>Hello</p>')
        r = self.run_tool('push-page', '--module-id=42', extra_env={'FAKE_CURL_LIST': list_file})
        self.assertEqual(r.returncode, 0, r.stdout)
        self.assertIn('PAGE_EXISTS: Week 1', r.stdout)
        self.assertIn('ITEM_EXISTS: Week 1', r.stdout)
        self.assertIn('PAGE_URL=week-1-existing', r.stdout)
        posts = [c for c in self.calls() if '-X' in c['argv'] and 'POST' in c['argv']]
        self.assertEqual(len(posts), 0)
        self.assert_safe_curl_calls()


if __name__ == '__main__':
    unittest.main()
