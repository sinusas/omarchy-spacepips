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

import json
import os
import re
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


def write(job, pid, fraction, label, state):
    os.makedirs(DIR, exist_ok=True)
    sweep()
    # A name of its own for the unfinished file: two writers of one job must not mix.
    fd, tmp = tempfile.mkstemp(dir=DIR, prefix="." + job + "-", suffix=".tmp")
    with os.fdopen(fd, "w") as f:
        json.dump({"by": "job.py", "pid": pid, "fraction": fraction, "label": label[:80],
                   "doneLabel": label[:80], "state": state}, f)
    os.replace(tmp, path(job))


def sweep():
    """Remove our own files that no longer count. The bar never removes any."""
    for name in os.listdir(DIR):
        file = os.path.join(DIR, name)
        try:
            if not name.endswith(".json") or os.path.getsize(file) > 65536:
                continue
            with open(file) as f:
                data = json.load(f)
                age = time.time() - os.fstat(f.fileno()).st_mtime
            if not isinstance(data, dict) or data.get("by") != "job.py":
                continue
            if age > KEEP if data.get("state") in ("done", "failed") else not os.path.exists("/proc/%d" % data["pid"]):
                os.remove(file)
        except (OSError, ValueError, KeyError, TypeError):
            continue


def main(argv):
    pid = os.getppid()
    # What comes after "--" is the command's own, --pid included.
    ours = argv[:argv.index("--")] if "--" in argv else argv
    if "--pid" in ours:
        i = ours.index("--pid")
        if not (len(ours) > i + 1 and ours[i + 1].isdigit()):
            sys.exit("job.py: --pid needs a process number")
        pid = int(ours[i + 1])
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
        try:
            os.remove(path(rest[0]))
        except FileNotFoundError:
            pass
    elif cmd == "run" and "--" in rest and rest.index("--") >= 1:
        cut = rest.index("--")
        label, command = " ".join(rest[:cut]), rest[cut + 1:]
        job = "run-%d" % os.getpid()
        write(job, os.getpid(), None, label, "running")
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
            os.remove(path(job))
        else:
            write(job, pid, None, "%s (exit %d)" % (label, code), "failed")
        return code
    else:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
