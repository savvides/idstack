"""The manifest lock: an exclusive lock on .manifest.lock beside the real manifest.

scripts/idstack-manifest-merge and scripts/idstack-migrate both hold it from their
read of the manifest to their write, so neither loses a section that the other
wrote in between. Runs on Python 3.9.
"""

import errno
import os

try:
    import fcntl
except ImportError:  # Windows: Git Bash runs the native Python, which has msvcrt and no fcntl (#136)
    fcntl = None
    import msvcrt

# idstack-manifest-merge --create sets this for the idstack-migrate --init that it
# starts while it holds the lock. A second lock in the child would wait forever.
HELD_ENV = "IDSTACK_MANIFEST_LOCKED"


def lock_exclusive(f):
    """Wait for the exclusive lock on the open file f. The process keeps it until it exits."""
    if fcntl:
        fcntl.flock(f, fcntl.LOCK_EX)
        return
    f.seek(0)  # every writer locks the same byte, byte 0
    while True:
        try:
            msvcrt.locking(f.fileno(), msvcrt.LK_LOCK, 1)  # LK_LOCK stops after 10 tries, 1 s apart
            return
        except OSError as exc:
            if exc.errno != errno.EDEADLOCK:
                raise


def ignore_lock_file(lock_dir):
    """List .manifest.lock once in lock_dir/.gitignore. Raises OSError."""
    gi = os.path.join(lock_dir, ".gitignore")
    with open(gi, "a+", newline="") as f:  # LF on Windows too
        f.seek(0)
        text = f.read()
        if ".manifest.lock" not in text.splitlines():
            f.write(("\n" if text and not text.endswith("\n") else "") + ".manifest.lock\n")
