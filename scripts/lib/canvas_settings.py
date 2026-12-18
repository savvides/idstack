"""Non-executing parser, validator, and writer for .idstack/canvas.env.

Shared by scripts/idstack-canvas-api and scripts/idstack-canvas-diff so
.idstack/canvas.env is always read as plain key-value data and never
sourced or executed by a shell.

Runs on Python 3.9+ standard library only.
"""

import os
import re
import tempfile
import urllib.parse

SETTINGS = '.idstack/canvas.env'
GITIGNORE = '.idstack/.gitignore'

# Characters that cannot appear in a Canvas API token: whitespace, quotes,
# backslash, shell metacharacters, and ASCII control characters.
_BAD_TOKEN_RE = re.compile(r'[\s\'"\\;`$()|&<>\x00-\x1f\x7f]')
_BAD_URL_CHARS_RE = re.compile(r"[\s'\"\\\x00-\x1f\x7f]")
_COURSE_ID_RE = re.compile(r'^[0-9]{1,20}$')
_ENV_LINE_RE = re.compile(r"^(?:export\s+)?(CANVAS_[A-Z_]+)=(['\"]?)(.*)\2$")


class Stop(Exception):
    def __init__(self, code, msg):
        Exception.__init__(self, msg)
        self.code = code


def parse_env_file(path=SETTINGS):
    """Parse CANVAS_* key-value pairs from a settings file without executing it."""
    if not os.path.isfile(path):
        raise Stop(2, 'CANVAS_ENV_MISSING: no %s in this folder. Run /idstack:course-import '
                      '(Canvas API) first.' % path)
    try:
        with open(path, encoding='utf-8', errors='replace') as f:
            lines = f.read().lstrip('\ufeff').splitlines()  # Notepad writes a BOM
    except OSError as e:
        raise Stop(2, 'CANVAS_ENV_UNREADABLE: idstack cannot read %s (%s).' % (path, e.strerror))
    vals = {}
    for line in lines:
        m = _ENV_LINE_RE.match(line.strip())
        if m:
            vals[m.group(1)] = m.group(3)
    return vals


def validate_url(url, path=None, unified_error_code=False):
    """Validate CANVAS_BASE_URL (HTTPS only, no userinfo/@, query, fragment, whitespace, quotes)."""
    base = (url or '').strip().rstrip('/')
    try:
        u = urllib.parse.urlsplit(base)
    except ValueError:
        code = 'CANVAS_URL_NOT_HTTPS' if unified_error_code else 'CANVAS_URL_BAD'
        raise Stop(2, '%s: %s' % (code, base))
    if u.scheme != 'https':
        if path:
            raise Stop(2, 'CANVAS_URL_NOT_HTTPS: the Canvas URL in %s must be an https:// address '
                          'with no user name, no "?" and no "#".' % path)
        raise Stop(2, 'CANVAS_URL_NOT_HTTPS: %s' % base)
    # A user name changes the host. curl sends https://expected@other.example to other.example.
    if (not u.netloc or u.query or u.fragment
            or u.username is not None or u.password is not None
            or '@' in base or _BAD_URL_CHARS_RE.search(base)):
        if unified_error_code and path:
            raise Stop(2, 'CANVAS_URL_NOT_HTTPS: the Canvas URL in %s must be an https:// address '
                          'with no user name, no "?" and no "#".' % path)
        if path:
            raise Stop(2, 'CANVAS_URL_BAD: the Canvas URL in %s cannot contain "@", "?", "#", '
                          'a space, a quotation mark or a backslash.' % path)
        raise Stop(2, 'CANVAS_URL_BAD: %s' % base)
    return base


def validate_course_id(course_id, path=None):
    """Validate CANVAS_COURSE_ID (digits only)."""
    course = (course_id or '').strip()
    if not _COURSE_ID_RE.fullmatch(course):
        if path:
            raise Stop(2, 'CANVAS_COURSE_ID_BAD: the course ID in %s must be a number.' % path)
        raise Stop(2, 'CANVAS_COURSE_ID_BAD: %s' % course)
    return course


def validate_token(token, path=SETTINGS):
    """Validate CANVAS_TOKEN (non-empty, no whitespace, quotes, backslashes, or shell metacharacters)."""
    if not token:
        raise Stop(2, 'CANVAS_TOKEN_EMPTY: add the token to %s.' % path)
    if _BAD_TOKEN_RE.search(token):
        raise Stop(2, 'CANVAS_TOKEN_BAD: the token in %s has a space, a quotation mark, '
                      'a backslash or an invalid character.' % path)
    return token


def load_settings(path=SETTINGS, unified_url_error=False):
    """Read and validate CANVAS_BASE_URL, CANVAS_COURSE_ID, and CANVAS_TOKEN from path."""
    vals = parse_env_file(path)
    base = validate_url(vals.get('CANVAS_BASE_URL', ''), path=path, unified_error_code=unified_url_error)
    course = validate_course_id(vals.get('CANVAS_COURSE_ID', ''), path=path)
    token = validate_token(vals.get('CANVAS_TOKEN', ''), path=path)
    return base, course, token


def _ensure_gitignore(gitignore_path, entries):
    """Add each entry to gitignore_path if not already present on its own line."""
    existing = ''
    if os.path.isfile(gitignore_path):
        with open(gitignore_path, encoding='utf-8', errors='replace') as f:
            existing = f.read()
    lines = set(existing.splitlines())
    to_add = [e for e in entries if e not in lines]
    if not to_add:
        return
    prefix = '\n' if existing and not existing.endswith('\n') else ''
    with open(gitignore_path, 'a', encoding='utf-8', newline='\n') as f:
        f.write(prefix + '\n'.join(to_add) + '\n')


def write_settings(url, course_id, path=SETTINGS, gitignore_push_dir=False):
    """Write CANVAS_BASE_URL and CANVAS_COURSE_ID to path (mode 0600), preserving only a valid token.

    Returns (abs_path, warning_message_or_None).
    """
    base = validate_url(url)
    course = validate_course_id(course_id)

    token = ''
    warning = None
    if os.path.isfile(path):
        vals = parse_env_file(path)
        existing_token = vals.get('CANVAS_TOKEN', '')
        if existing_token:
            try:
                token = validate_token(existing_token, path=path)
            except Stop as e:
                token = ''
                warning = str(e)

    real = os.path.realpath(path)
    parent = os.path.dirname(real)
    os.makedirs(parent, exist_ok=True)
    content = "CANVAS_BASE_URL='%s'\nCANVAS_COURSE_ID='%s'\nCANVAS_TOKEN='%s'\n" % (base, course, token)

    tmp = None
    try:
        fd, tmp = tempfile.mkstemp(dir=parent, prefix='.canvas-env-')
        try:
            os.chmod(tmp, 0o600)
        except OSError:
            pass
        with os.fdopen(fd, 'w', encoding='utf-8', newline='\n') as f:
            f.write(content)
        try:
            os.chmod(tmp, 0o600)
        except OSError:
            pass
        os.replace(tmp, real)
    except BaseException as e:
        if tmp and os.path.exists(tmp):
            os.unlink(tmp)
        if isinstance(e, OSError):
            raise Stop(4, 'WRITE_FAILED: %s: %s' % (path, e))
        raise

    entries = ['canvas.env']
    if gitignore_push_dir:
        entries.append('canvas-push/')
    gitignore_path = os.path.join(parent, '.gitignore')
    _ensure_gitignore(gitignore_path, entries)
    return os.path.abspath(path), warning
