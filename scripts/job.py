#!/usr/bin/env python3
"""Show a job's progress on the icon of the window it runs in (Spacepips).

usage: job.py run LABEL -- COMMAND...     working while COMMAND runs, done if it succeeds, failed
                                          if not (nothing when stopped with Ctrl+C or killed);
                                          exits with its code
       job.py set ID FRACTION|- [LABEL]   FRACTION 0..1, or - for "working" (no percentage)
       job.py done ID [LABEL]             green until the window is looked at
       job.py fail ID [LABEL]             amber until the window is looked at
       job.py clear ID                    no pip (a cancelled job)
       --pid PID                          whose window shows it (default: the program that called
                                          this command)

Writes ID.json to ~/.cache/spacepips/jobs, or the folder in SPACEPIPS_JOBS (set that if you changed
the jobsFolder setting). A running pip goes away by itself when that process ends.
"""

import contextlib
import fcntl
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import time

DIR = os.path.expanduser(os.environ.get("SPACEPIPS_JOBS") or "~/.cache/spacepips/jobs")
KEEP = 600  # seconds a finished job counts (app-status.py)


def path(job):
    if not re.fullmatch(r"[A-Za-z0-9._-]{1,64}", job):
        sys.exit("job.py: ID is letters, digits, . _ - (up to 64)")
    return os.path.join(DIR, job + ".json")


@contextlib.contextmanager
def locked():
    """One of us at a time in the folder, so that a sweep cannot take a file that was just replaced."""
    os.makedirs(DIR, exist_ok=True)
    fd = os.open(DIR, os.O_RDONLY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        os.close(fd)


def read(file):
    """(the job in a file of ours, its age), or None for anything else."""
    try:
        # A link, a pipe or a device in the folder is somebody else's, and must not hold us up.
        fd = os.open(file, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
        with os.fdopen(fd, "rb") as f:
            st = os.fstat(fd)
            text = f.read(65537) if stat.S_ISREG(st.st_mode) else b""
        if len(text) > 65536:
            return None
        data, age = json.loads(text), time.time() - st.st_mtime
    except (OSError, ValueError, RecursionError):
        return None
    return (data, age) if isinstance(data, dict) and data.get("by") == "job.py" else None


def ours(job):
    file = path(job)
    if os.path.lexists(file) and not read(file):
        sys.exit("job.py: %s was not made by job.py, so it stays as it is; use another ID" % file)
    return file


def write(job, pid, fraction, label, state):
    path(job)  # a bad ID ends here, before anything is written
    with locked():
        file = ours(job)
        sweep()
        # Under another name until it is complete: the bar may be reading.
        fd, tmp = tempfile.mkstemp(dir=DIR, prefix=".job-", suffix=".tmp")
        try:
            with os.fdopen(fd, "w") as f:
                json.dump({"by": "job.py", "pid": pid, "fraction": fraction, "label": label[:80],
                           "doneLabel": label[:80], "state": state}, f)
            os.replace(tmp, file)
        except BaseException:
            os.unlink(tmp)
            raise


def clear(job):
    path(job)
    with locked():
        try:
            os.remove(ours(job))
        except FileNotFoundError:
            pass


def sweep():
    """Remove our own files that no longer count. The bar never removes any."""
    for name in os.listdir(DIR):
        file = os.path.join(DIR, name)
        job = read(file) if name.endswith(".json") else None
        if not job:
            continue
        data, age = job
        try:
            if age > KEEP if data.get("state") in ("done", "failed") else not os.path.exists("/proc/%d" % data["pid"]):
                os.remove(file)
        except (OSError, KeyError, TypeError, ValueError, OverflowError):
            continue


def main(argv):
    pid, given = os.getppid(), False
    # What comes after "--" is the command's own, --pid included.
    ours = argv[:argv.index("--")] if "--" in argv else argv
    if "--pid" in ours:
        i = ours.index("--pid")
        if not (len(ours) > i + 1 and ours[i + 1].isdigit()):
            sys.exit("job.py: --pid needs a process number")
        pid, given = int(ours[i + 1]), True
        argv = argv[:i] + argv[i + 2:]
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0
    cmd, rest = argv[0], argv[1:]
    if cmd == "set" and len(rest) >= 2:
        fraction = None if rest[1] == "-" else max(0.0, min(1.0, float(rest[1])))
        write(rest[0], pid, fraction, " ".join(rest[2:]) or "Working", "running")
    elif cmd == "done" and rest:
        write(rest[0], pid, 1.0, " ".join(rest[1:]) or "Finished", "done")
    elif cmd == "fail" and rest:
        write(rest[0], pid, None, " ".join(rest[1:]) or "Job", "failed")
    elif cmd == "clear" and rest:
        clear(rest[0])
    elif cmd == "run" and "--" in rest and rest.index("--") >= 1:
        cut = rest.index("--")
        label, command = " ".join(rest[:cut]), rest[cut + 1:]
        job = "run-%d" % os.getpid()
        write(job, pid if given else os.getpid(), None, label, "running")
        try:
            code = subprocess.call(command)
        except OSError as e:
            print("job.py: %s" % e, file=sys.stderr)
            code = 127
        except KeyboardInterrupt:
            code = 130
        if code == 0:
            # Kept after this process ends by pointing it at the caller, which outlives us.
            write(job, pid, 1.0, label, "done")
        elif code in (130, 143, -1, -2, -15):   # Ctrl+C, terminated, terminal closed: cancelled
            clear(job)
        else:
            write(job, pid, None, "%s (exit %d)" % (label, code), "failed")
        return code
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
