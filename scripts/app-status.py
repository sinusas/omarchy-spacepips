#!/usr/bin/env python3
"""What apps are doing, for the status dots of Spacepips.

Prints one JSON line whenever it changes:

  {"ok": true,
   "live":  [{"pids": [pid, parent, ...], "what": ["mic", "camera"]}],  # one per process capturing
                                         # mic, camera, screen or computer audio
   "sound": [[pid, parent, ...], ...],   # one chain per process playing audible sound
   "streams": [{"node": 61, "pids": [...], "muted": false}],  # playback that is heard or muted, by PipeWire
                                         # node: muting must not touch the same program's microphone
   "jobs":  [{"id": "...", "pids": [pid, parent, ...], "kind": "progress" | "download" | "launcher" | "busy",
              "fraction": 0.42 | null, "label": "Frame 3/10", "doneLabel": "Render finished",
              "state": "running" | "done" | "failed", "at": when that was written (jobs folder only),
              "desktop": "darktable", "count": 0, "urgent": false}],
   "agents": [{"pane": "claude:<session>", "pids": [pid, parent, ...], "agent": "claude",
               "status": "working" | "blocked" | "done" | "idle", "title": "...", "completion": 1798394400000}],  # when it last finished, 0 = not seen to
   "counts": {"github": 2, "fizzy": 0},
   "notifications": [{"key": "...", "app": "...", "appIcon": "...", "source": "...", "senderPid": 0}],
                                         # who sent them, never what they say; null: not read yet
   "folder": "~/..."}                    # the jobs folder these jobs are from

Each chain starts at the process that opened the stream (wrote the progress file, holds the
download, sent the launcher update) and climbs its ancestors; the bar gives the mark to the
first process in it that owns a window. So a browser's audio helper lands on the browser,
and Blender started from a terminal lands on Blender, not the terminal. A tmux server is no
descendant of the terminal it shows in: there the chain goes on from the attached client. A null fraction is a
job without a known percentage (the bar draws the turning arc). A job that ends says so with
"done" or "failed" under the same id; one that just disappears was cancelled (no mark).

Sources:
- PipeWire (`pw-dump --monitor`): running streams; playback counts only when it is not
  muted and its volume is above zero. What is captured comes from the node it is linked to.
- /dev/video*: a program that opens the camera itself, not through PipeWire. Looked for only
  while the camera driver says somebody has it open.
- The jobs folder (~/.cache/spacepips/jobs/*.json, or the jobsFolder setting), written by any
  app or script:
    {"pid", "fraction" (null = working), "label", "doneLabel", "state": running|done|failed|idle,
     "expires": epoch seconds (for a writer with no lasting process: instead of "pid"),
     "windowClass" / "windowTitle": regexes naming the window (instead of the pid's chain),
     "live": true (red), "wants": "wait" | "ready" (amber / green, with the label as its line)}
  A running file whose pid is gone or that has expired no longer counts; done and failed ones do
  for 10 minutes, also after their writer has exited. Files are never removed or changed here: the
  folder can be any folder. Whoever writes them cleans up (job.py does).
- Claude Code: ~/.claude/sessions/<pid>.json, one per running session (its own file, not a
  documented one): "busy" = working, "waiting" = needs an answer, otherwise its turn is over.
- Downloads in progress: *.part (Firefox and its relatives, yt-dlp), *.crdownload (Chromium and
  its relatives) and *.opdownload (Opera) in the download folder, given to the process holding the file open. Finished = the same file
  (inode) is still there under its final name; gone = cancelled.
- The "dock progress" broadcast (com.canonical.Unity.LauncherEntry over D-Bus; darktable
  sends it): progress, count and urgent per app.
- CPU: a window whose processes use most of a core for 10 s straight is "busy".
- Counts, only those the settings ask for: new HEY email from its bar plugin every minute, unread
  GitHub (gh) and Fizzy (fizzy) notifications every 5, and the commands of customCounts.

The settings come as one JSON argument: {"apps": bool, "claude": bool, "busy": bool, "jobs": folder,
"counts": ["github"], "custom": [{"name", "command": [...], "minutes"}]}. Without "apps" only Claude Code
is looked at. A source that fails (no PipeWire, no session bus) is tried again later; the others go on.

The first line on its stdin is its settings, as JSON (see Service.qml). Exits when the bar closes it.
"""

import collections
import glob
import json
import math
import os
import queue
import re
import select
import shutil
import signal
import stat
import subprocess
import sys
import threading
import time

JOBS_DIR = os.path.expanduser("~/.cache/spacepips/jobs")
STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "spacepips")
CLAUDE_DIR = os.path.join(os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), "")
DONE_KEEP = 600.0
POLL = 2.0
CAPTURE = ("Stream/Input/Audio", "Stream/Input/Video")
PLAYBACK = ("Stream/Output/Audio",)
PARTIAL = (".part", ".crdownload", ".opdownload")
BUSY_ON, BUSY_OFF = 0.8, 0.3     # cores
BUSY_AFTER, BUSY_CLEAR = 10.0, 6.0  # seconds
COUNTS_EVERY = {"hey": 1, "github": 5, "fizzy": 5}  # minutes
MAX_JOB_FILE = 64 * 1024
MAX_PENDING = 32 * 1024 * 1024  # of pw-dump output that does not parse yet
MAX_OUTPUT = 4 * 1024 * 1024    # that a command may print
MAX_READ = 4 * 1024 * 1024      # from a monitor in one go
MAX_LINE = 1024 * 1024          # of a monitor's output
MAX_SESSION = 64 * 1024         # a Claude Code session file
MAX_TRANSCRIPT = 1_000_000      # the end of a transcript, for its title
MAX_NOTIFICATIONS = 4 * 1024 * 1024  # a notification file
MAX_SENDERS, MAX_ASKED, MAX_APPS = 256, 64, 64  # of the launcher broadcast
MAX_PRINT = 1024 * 1024        # a line for the bar, which reads it whole
TICK = os.sysconf("SC_CLK_TCK")
UID = os.getuid()


class Refused(ValueError):
    """A file that is not read, whatever is in it."""


class TooLarge(Refused):
    pass


def collect(proc, timeout, limit=MAX_OUTPUT):
    """What a command prints until it ends. A deadline alone would not do: a lot fits in a minute."""
    deadline = time.monotonic() + timeout
    fd, out = proc.stdout.fileno(), bytearray()
    while True:
        if not select.select([fd], [], [], max(0.0, deadline - time.monotonic()))[0]:
            raise subprocess.TimeoutExpired(proc.args, timeout)
        chunk = os.read(fd, min(65536, limit + 1 - len(out)))
        if not chunk:
            break
        out += chunk
        if len(out) > limit:
            raise TooLarge("too much output")
        if time.monotonic() > deadline:
            raise subprocess.TimeoutExpired(proc.args, timeout)
    proc.wait(max(0.0, deadline - time.monotonic()))
    return out.decode("utf-8", "replace")


def ask(argv, timeout, limit=MAX_OUTPUT):
    """What a short command prints."""
    proc = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    try:
        return collect(proc, timeout, limit)
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        proc.stdout.close()


def parse(text):
    """JSON, with one kind of error for all that can be wrong with it."""
    try:
        return json.loads(text)
    except RecursionError:
        raise ValueError("nested too deep") from None


def download_dir():
    try:
        out = ask(["xdg-user-dir", "DOWNLOAD"], 3).strip()
        if out and os.path.isdir(out):
            return out
    except (OSError, subprocess.SubprocessError, ValueError):
        pass
    return os.path.expanduser("~/Downloads")


def proc_table():
    """pid -> (ppid, cpu ticks) for every process."""
    table = {}
    servers = set()
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            with open(f"/proc/{entry}/stat", "rb") as f:
                stat = f.read().decode("utf-8", "replace")
        except OSError:
            continue
        fields = stat[stat.rfind(")") + 2:].split()
        if len(fields) >= 13:
            table[int(entry)] = (int(fields[1]), int(fields[11]) + int(fields[12]))
        if "(tmux: server)" in stat:
            servers.add(int(entry))
    TMUX.servers = servers
    return table


class Tmux:
    """Which terminal shows a tmux pane. Asked only when something in a pane has a mark."""

    def __init__(self):
        self.servers = set()
        self.known = {}  # server pid -> (when asked, {pane pid: client pid})

    @staticmethod
    def ask(server, *what):
        try:
            with open(f"/proc/{server}/cmdline", "rb") as f:
                argv = f.read(65536).decode("utf-8", "replace").split("\0")
        except OSError:
            return []
        socket = []  # tmux -L name / -S path: not the default server
        for i, arg in enumerate(argv[1:-1], 1):
            if arg in ("-L", "-S"):
                socket = [arg, argv[i + 1]]
                break
        try:
            out = ask(["tmux", *socket, *what], 2)
        except (OSError, subprocess.SubprocessError, ValueError):
            return []
        return [line.split() for line in out.splitlines()]

    def client(self, server, pane):
        when, panes = self.known.get(server, (0.0, {}))
        if time.monotonic() - when > 5 or not when:
            clients = {r[1]: int(r[0]) for r in self.ask(server, "list-clients", "-F", "#{client_pid} #{session_id}") if len(r) == 2}
            panes = {int(r[0]): clients[r[1]] for r in self.ask(server, "list-panes", "-a", "-F", "#{pane_pid} #{session_id}")
                     if len(r) == 2 and r[1] in clients}
            self.known = {s: k for s, k in self.known.items() if s in self.servers}
            self.known[server] = (time.monotonic(), panes)
        return panes.get(pane, 0)


TMUX = Tmux()


def chain(pid, table):
    out = climb(pid, table)
    for i, server in enumerate(out):
        if i and server in TMUX.servers:
            client = TMUX.client(server, out[i - 1])
            return out + [p for p in climb(client, table) if p not in out] if client else out
    return out


def climb(pid, table):
    out = []
    while pid > 1 and pid not in out and len(out) < 64:
        out.append(pid)
        pid = table.get(pid, (0, 0))[0]
    return out


def alive(pid):
    return 1 < pid < 2 ** 31 and os.path.exists(f"/proc/{pid}")


def number(value, otherwise):
    """A file can say anything: 1e400, or a number of a thousand digits."""
    try:
        value = float(value)
    except (TypeError, ValueError, OverflowError):
        return otherwise
    return value if math.isfinite(value) else otherwise


def open_file(path, flags=0):
    """A file that others write, opened for reading. A pipe or a device must not hold us up."""
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC | flags)
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise Refused("not a file")
        return os.fdopen(fd, "rb")
    except BaseException:
        os.close(fd)
        raise


def read_file(path, limit, flags=0):
    """(the JSON in a file, its stat). A file over the limit is not read any further than that."""
    with open_file(path, flags) as f:
        st = os.fstat(f.fileno())
        text = f.read(limit + 1) if st.st_size <= limit else b""
    if st.st_size > limit or len(text) > limit:
        raise TooLarge("too large")
    return parse(text), st


def read_jobs(now, folder=JOBS_DIR):
    entries = []
    try:
        names = os.listdir(folder)
    except OSError:
        return entries
    for name in names:
        if not name.endswith(".json"):
            continue
        path = os.path.join(folder, name)
        try:
            data, st = read_file(path, MAX_JOB_FILE, os.O_NOFOLLOW)  # anyone's folder: no links
        except (OSError, ValueError):
            continue
        if not isinstance(data, dict):
            continue
        age = now - st.st_mtime
        pid = int(number(data.get("pid"), 0))
        state = data.get("state") if data.get("state") in ("done", "failed", "idle") else "running"
        expires = number(data.get("expires"), 0)
        if state in ("done", "failed"):
            valid = age <= DONE_KEEP and (pid > 0 or expires > now)
        else:
            valid = alive(pid) if pid else expires > now
        if not valid:
            continue
        fraction = number(data.get("fraction"), None)
        if fraction is not None:
            fraction = round(max(0.0, min(1.0, fraction)), 3)
        label = str(data.get("label") or "")[:80]
        entry = {"id": name[:-len(".json")][:100], "pid": pid, "kind": "progress", "fraction": fraction, "state": state,
                 "label": label, "doneLabel": str(data.get("doneLabel") or label)[:80],
                 "app": str(data.get("app") or "")[:32]}
        for key in ("windowClass", "windowTitle"):
            if isinstance(data.get(key), str) and data[key]:
                entry[key] = data[key][:200]
        if state in ("done", "failed"):
            entry["at"] = round(st.st_mtime, 3)
        if data.get("live") is True:
            entry["live"] = True
        if data.get("wants") in ("wait", "ready"):
            entry["wants"] = data["wants"]
        entries.append(entry)
    return entries


def open_files(table, wanted):
    """(pid, path) for every open file of this user's processes that wanted(path) accepts."""
    for pid in table:
        try:
            if os.stat(f"/proc/{pid}").st_uid != UID:
                continue
            fds = os.listdir(f"/proc/{pid}/fd")
        except OSError:
            continue
        for fd in fds:
            try:
                target = os.readlink(f"/proc/{pid}/fd/{fd}")
            except OSError:
                continue
            if wanted(target):
                yield pid, target


def camera_pids(table):
    """Processes that hold a camera open themselves (PipeWire's own are its streams' business)."""
    try:
        with open("/sys/module/uvcvideo/refcnt") as f:
            if int(f.read()) == 0:
                return set()
    except (OSError, ValueError):
        return set()
    out = set()
    for pid, _ in open_files(table, lambda t: t.startswith("/dev/video")):
        try:
            with open(f"/proc/{pid}/comm") as f:
                if f.read().strip() not in ("pipewire", "wireplumber"):
                    out.add(pid)
        except OSError:
            pass
    return out


class Downloads:
    def __init__(self):
        self.dir = download_dir()
        self.owner = {}  # path -> pid
        self.inode = {}  # path -> inode, to find the finished file under its final name
        self.ended = {}  # path -> (finished job, time)
        self.asked = {}  # path nobody holds -> (size and time it had, when we looked)

    def unasked(self, path):
        """Whether to look for the holder of a file that had none: looking goes through every open
        file, and an abandoned download never gets one. Soon when it changed, else once a minute."""
        try:
            st = os.stat(path)
        except OSError:
            return False
        now, what = time.monotonic(), (st.st_size, st.st_mtime_ns)
        was, when = self.asked.get(path, (None, 0.0))
        if was is not None and now - when < (60 if what == was else 5):
            return False
        self.asked[path] = (what, now)
        return True

    def holders(self, paths, table):
        wanted = set(paths)
        found = {}
        for pid, target in open_files(table, wanted.__contains__):
            found.setdefault(target, pid)
            if len(found) == len(wanted):
                break
        return found

    def finished_name(self, inode):
        """The name a partial file ended up with, or "" when it was deleted (cancelled)."""
        try:
            with os.scandir(self.dir) as entries:
                for e in entries:
                    if inode and e.inode() == inode and not e.name.endswith(PARTIAL):
                        return e.name
        except OSError:
            pass
        return ""

    def jobs(self, table):
        try:
            names = [n for n in os.listdir(self.dir) if n.endswith(PARTIAL)]
        except OSError:
            names = []
        paths = [os.path.join(self.dir, n) for n in names]
        self.asked = {p: a for p, a in self.asked.items() if p in paths}
        missing = [p for p in paths if not alive(self.owner.get(p, 0)) and self.unasked(p)]
        if missing:
            self.owner.update(self.holders(missing, table))
        now = time.monotonic()
        for path in [p for p in self.owner if p not in paths]:
            name = self.finished_name(self.inode.pop(path, 0))
            if name:
                self.ended[path] = ({"id": "download:" + path, "pid": self.owner[path], "kind": "download",
                                     "fraction": None, "state": "done", "label": f"Downloaded {name[:50]}",
                                     "doneLabel": f"Downloaded {name[:50]}", "app": ""}, now)
            del self.owner[path]
        self.ended = {p: e for p, e in self.ended.items() if now - e[1] < DONE_KEEP and p not in paths}
        out = [dict(job) for job, _ in self.ended.values()]
        for path in paths:
            pid = self.owner.get(path, 0)
            if not pid:
                continue
            base = os.path.basename(path)
            for suffix in PARTIAL:
                if base.endswith(suffix):
                    base = base[: -len(suffix)]
            if base.startswith("Unconfirmed "):
                base = "a file"
            try:
                st = os.stat(path)
                mb = st.st_size / 1e6
                self.inode[path] = st.st_ino
            except OSError:
                mb = 0
            size = f"{mb:.0f} MB" if mb >= 10 else f"{mb:.1f} MB"
            out.append({"id": "download:" + path, "pid": pid, "kind": "download", "fraction": None, "state": "running",
                        "label": f"Downloading {base[:50]} · {size}", "doneLabel": f"Downloaded {base[:50]}",
                        "app": ""})
        return out


class Lines:
    """A subprocess whose stdout is read line by line without blocking."""

    def __init__(self, argv):
        if shutil.which("setpriv"):  # it ends with us, even if we are killed
            argv = ["setpriv", "--pdeathsig", "TERM", *argv]
        self.proc = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        os.set_blocking(self.proc.stdout.fileno(), False)
        self.buf = b""
        self.skipping = False  # the rest of a line that was too long

    def fileno(self):
        return self.proc.stdout.fileno()

    def read(self):
        """New complete lines, or None when the process has ended. MAX_READ at a time: the rest is
        there the next time, so a source that never pauses cannot keep us here."""
        chunk, ended = bytearray(), False
        while len(chunk) < MAX_READ and not ended:
            try:
                more = os.read(self.fileno(), min(65536, MAX_READ - len(chunk)))
            except BlockingIOError:
                break
            chunk += more
            ended = not more
        if ended and not chunk:
            return None
        *lines, self.buf = (self.buf + chunk).split(b"\n")
        if lines and self.skipping:
            del lines[0]
            self.skipping = False
        if len(self.buf) > MAX_LINE:
            self.buf, self.skipping = b"", True
        return [l.decode("utf-8", "replace") for l in lines if len(l) <= MAX_LINE]

    def close(self):
        self.proc.terminate()
        try:
            self.proc.wait(1)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait()
        self.proc.stdout.close()


class Kept:
    """A monitor that is started again after it ends or cannot start, without holding up the rest."""

    def __init__(self, make):
        self.make, self.source = make, None
        self.next, self.wait, self.began = 0.0, 3.0, 0.0

    def fileno(self):
        return self.source.fileno()

    def start(self):
        now = time.monotonic()
        if self.source or now < self.next:
            return
        try:
            self.source, self.began = self.make(), now
        except OSError:
            self.later()

    def later(self):
        now = time.monotonic()
        self.wait = 3.0 if self.began and now - self.began > 60 else min(self.wait * 2, 300.0)
        self.next = now + self.wait

    def feed(self):
        if self.source and not self.source.feed():
            self.stop()
            self.later()

    def stop(self):
        if self.source:
            self.source.close()
            self.source = None


class Streams(Lines):
    """PipeWire nodes from pw-dump's monitor output (partial updates merged by id)."""

    def __init__(self):
        self.nodes = {}
        self.clients = {}  # client id -> pid (a stream names its client, not always its pid)
        self.links = {}    # link id -> (output node, input node)
        self.text = ""
        self.decoder = json.JSONDecoder()
        super().__init__(["pw-dump", "--monitor", "--no-colors"])

    def feed(self):
        lines = self.read()
        if lines is None:
            return False
        if not lines:
            return True
        self.text += "\n".join(lines) + "\n"
        while True:
            text = self.text.lstrip()
            if not text:
                self.text = ""
                break
            try:
                batch, end = self.decoder.raw_decode(text)
            except RecursionError:
                return False
            except ValueError:
                # The rest is still to come, unless the array is closed already (only its own
                # bracket stands at the start of a line): then it is broken, so start afresh.
                if "\n]\n" in text or len(text) > MAX_PENDING:
                    return False
                self.text = text
                break
            self.text = text[end:]
            for obj in batch if isinstance(batch, list) else []:
                self.apply(obj)
        return True

    def apply(self, obj):
        if not isinstance(obj, dict) or "id" not in obj:
            return
        oid = obj["id"]
        info = obj.get("info")
        if info is None:
            self.nodes.pop(oid, None)
            self.clients.pop(oid, None)
            self.links.pop(oid, None)
            return
        kind = obj.get("type")
        if kind == "PipeWire:Interface:Client" or oid in self.clients:
            props = info.get("props")
            if isinstance(props, dict) and props.get("application.process.id") is not None:
                self.clients[oid] = props.get("application.process.id")
            return
        if kind == "PipeWire:Interface:Link":
            if "output-node-id" in info and "input-node-id" in info:
                self.links[oid] = (info["output-node-id"], info["input-node-id"])
            return
        if kind != "PipeWire:Interface:Node" and oid not in self.nodes:
            return
        node = self.nodes.setdefault(oid, {"state": "", "props": {}, "audible": True})
        if "state" in info:
            node["state"] = info.get("state") or ""
        if isinstance(info.get("props"), dict):
            node["props"].update(info["props"])
        params = info.get("params")
        if isinstance(params, dict) and isinstance(params.get("Props"), list):
            vol = node.setdefault("vol", {"volume": 1.0, "channelVolumes": [1.0], "mute": False, "softMute": False})
            for p in params["Props"]:
                if isinstance(p, dict):
                    vol.update({k: p[k] for k in vol if k in p})
            try:
                # The stream's volume times its loudest channel: either at zero is silence.
                loud = float(vol["volume"]) * max(float(v) for v in (vol["channelVolumes"] or [1.0])) > 0.0005
            except (TypeError, ValueError):
                loud = True
            node["audible"] = loud and not vol["mute"] and not vol["softMute"]

    def captured(self, oid):
        """What a capturing stream takes in, from the node it is linked to."""
        props = self.nodes[oid]["props"]
        source = next((self.nodes[o]["props"] for o, i in self.links.values() if i == oid and o in self.nodes), {})
        if props.get("media.class") == "Stream/Input/Video":
            camera = source.get("media.role") == "Camera" or source.get("device.api") in ("v4l2", "libcamera")
            return "camera" if camera else "screen"
        from_sink = str(source.get("media.class") or "") in ("Audio/Sink", "Stream/Output/Audio")
        return "computer audio" if from_sink or props.get("stream.capture.sink") in (True, "true") else "mic"

    def captures(self):
        """pid -> what it is capturing."""
        out = {}
        for oid in self.nodes:
            for pid in self.pids(CAPTURE, only=oid):
                out.setdefault(pid, set()).add(self.captured(oid))
        return out

    def playback(self):
        """[(node, pid, muted)] for playback that is heard, or muted (playing or not)."""
        out = []
        for oid, node in self.nodes.items():
            if node["props"].get("media.class") not in PLAYBACK:
                continue
            muted = bool(node.get("vol", {}).get("mute"))
            pid = self.pid(node)
            if pid and (muted or (node["state"] == "running" and node["audible"])):
                out.append((oid, pid, muted))
        return sorted(out)

    def pid(self, node):
        props = node["props"]
        try:
            return int(props.get("application.process.id") or self.clients.get(props.get("client.id")) or 0)
        except (TypeError, ValueError):
            return 0

    def pids(self, classes, audible_only=False, only=None):
        out = set()
        for node in self.nodes.values() if only is None else [self.nodes[only]]:
            if node["props"].get("media.class") not in classes or node["state"] != "running":
                continue
            if not audible_only or node["audible"]:
                out.add(self.pid(node))
        out.discard(0)
        return out


class Worker(threading.Thread):
    """Runs commands off the main loop, one at a time."""

    def __init__(self):
        super().__init__(daemon=True)
        self.lock, self.proc, self.stopping = threading.Lock(), None, False

    def output(self, argv, timeout, check=True, limit=MAX_OUTPUT):
        """What a command prints. It ends with us: stop() reaches it, and all that it started."""
        if shutil.which("setpriv"):
            argv = ["setpriv", "--pdeathsig", "TERM", *argv]
        with self.lock:
            if self.stopping:
                raise ValueError("stopping")
            self.proc = proc = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                                stderr=subprocess.DEVNULL, start_new_session=True)
        try:
            out = collect(proc, timeout, limit)
        except (subprocess.TimeoutExpired, ValueError):
            self.end(proc)
            raise
        finally:
            with self.lock:
                self.proc = None
            proc.stdout.close()
        if check and proc.returncode != 0:
            raise ValueError("it failed")
        return out

    @staticmethod
    def end(proc):
        for sig in (signal.SIGTERM, signal.SIGKILL):
            try:
                os.killpg(proc.pid, sig)
                proc.wait(1)
            except (ProcessLookupError, subprocess.TimeoutExpired):
                continue

    def stop(self):
        with self.lock:
            self.stopping, proc = True, self.proc
        if proc:
            self.end(proc)


class Senders(Worker):
    """The process behind a name on the bus. Asked off the main loop, which a slow answer would hold up,
    and kept: the bus never gives a name out twice."""

    def __init__(self):
        super().__init__()
        self.names = threading.Lock()  # not the one that is held while a command starts
        self.known = collections.OrderedDict()  # name -> pid (0: nobody's), last used at the end
        self.asked = set()
        self.queue = queue.Queue(MAX_ASKED)

    def pid(self, name):
        """0 when it is nobody's, None while that is not known yet."""
        if not name:
            return 0
        with self.names:
            if name in self.known:
                self.known.move_to_end(name)
                return self.known[name]
            if name not in self.asked and not self.stopping:
                try:
                    self.queue.put_nowait(name)
                    self.asked.add(name)
                except queue.Full:
                    pass  # whoever still needs it asks again
        return None

    def look_up(self, name):
        try:
            out = self.output(["busctl", "--user", "--timeout=2", "call", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                               "org.freedesktop.DBus", "GetConnectionUnixProcessID", "s", name], 3, limit=4096).split()
            return int(out[1]) if len(out) == 2 else 0
        except (OSError, subprocess.SubprocessError, ValueError):
            return 0

    def run(self):
        while True:
            name = self.queue.get()
            pid = 0 if self.stopping else self.look_up(name)
            if self.stopping:
                return
            with self.names:
                self.asked.discard(name)
                self.known[name] = pid
                while len(self.known) > MAX_SENDERS:
                    self.known.popitem(last=False)

    def stop(self):
        """At once: the lookup it is at is ended, the others are dropped."""
        super().stop()
        try:
            while True:
                self.queue.get_nowait()
        except queue.Empty:
            self.queue.put_nowait(None)  # nothing is added any more: this only wakes it


class Launcher(Lines):
    """com.canonical.Unity.LauncherEntry Update signals, from dbus-monitor."""

    PROPS = ("progress", "progress-visible", "count", "count-visible", "urgent")

    STRING = re.compile(r'^\s*string "(.*)"\s*$')
    VALUE = re.compile(r'^\s*variant\s+(double|boolean|int64|int32|uint32|uint64)\s+(\S+)\s*$')

    def __init__(self):
        self.apps = collections.OrderedDict()  # desktop id -> {sender, pid, progress, ...}, last heard from at the end
        self.waiting = False  # for a sender's process
        self.current = None
        self.key = None
        super().__init__(["dbus-monitor", "--session",
                          "type='signal',interface='com.canonical.Unity.LauncherEntry',member='Update'"])
        self.senders = Senders()
        self.senders.start()

    def close(self):
        self.senders.stop()
        super().close()

    def feed(self):
        lines = self.read()
        if lines is None:
            return False
        for line in lines:
            if line.startswith("signal "):
                self.finish()
                m = re.search(r"sender=(\S+)", line)
                self.current = {"sender": m.group(1) if m else "", "app": None, "props": {}}
                self.key = None
                continue
            if self.current is None:
                continue
            s = self.STRING.match(line)
            if s:
                if self.current["app"] is None:
                    self.current["app"] = s.group(1)
                else:
                    self.key = s.group(1)
                continue
            v = self.VALUE.match(line)
            if v and self.key:
                kind, raw = v.groups()
                if self.key in self.PROPS:
                    self.current["props"][self.key] = raw == "true" if kind == "boolean" else number(raw, 0.0)
                self.key = None
        return True

    def finish(self):
        cur, self.current = self.current, None
        if not cur or not cur["app"]:
            return
        desktop = cur["app"].replace("application://", "")
        if desktop.endswith(".desktop"):
            desktop = desktop[: -len(".desktop")]
        desktop = desktop[:80]
        entry = self.apps.setdefault(desktop, {"sender": "", "pid": 0, "progress": 0.0, "visible": False, "ended": None,
                                               "count": 0, "urgent": False})
        self.apps.move_to_end(desktop)
        while len(self.apps) > MAX_APPS:
            self.apps.popitem(last=False)
        if entry["sender"] != cur["sender"]:
            entry["sender"], entry["pid"] = cur["sender"], 0
        self.senders.pid(entry["sender"])  # asked now: it can be gone by the time it is needed
        props = cur["props"]
        was_visible, reached = entry["visible"], entry["progress"]
        if "progress" in props:
            entry["progress"] = max(0.0, min(1.0, props["progress"]))
        if "progress-visible" in props:
            entry["visible"] = bool(props["progress-visible"])
        if entry["visible"]:
            entry["ended"] = None
        elif was_visible:
            # The broadcast has no "done": a bar taken away near its end is one that finished.
            entry["ended"] = time.monotonic() if max(reached, entry["progress"]) >= 0.95 else None
        if "count" in props:
            entry["count"] = int(props["count"]) if props.get("count-visible", True) else 0
        if "count-visible" in props and not props["count-visible"]:
            entry["count"] = 0
        if "urgent" in props:
            entry["urgent"] = bool(props["urgent"])

    def jobs(self):
        self.finish()
        self.waiting = False
        out = []
        for desktop, e in list(self.apps.items()):
            pid = self.senders.pid(e["sender"])
            # Until it is known (or when it is gone) the bar goes by the app's name.
            self.waiting = self.waiting or pid is None
            e["pid"] = pid or e["pid"]
            if e["pid"] and not alive(e["pid"]):
                del self.apps[desktop]
                continue
            finished = e["ended"] is not None and time.monotonic() - e["ended"] < DONE_KEEP
            if not (e["visible"] or e["count"] or e["urgent"] or finished):
                continue
            out.append({"id": "launcher:" + desktop, "pid": e["pid"], "kind": "launcher", "desktop": desktop,
                        "fraction": round(e["progress"], 3) if e["visible"] else None,
                        "state": "running" if e["visible"] else "done" if finished else "idle", "count": e["count"],
                        "urgent": e["urgent"], "label": "Working" if e["visible"] else "",
                        "doneLabel": "Finished", "app": desktop[:32]})
        return out


class Busy:
    """Windows whose process trees keep most of a core busy."""

    def __init__(self):
        self.last = {}    # window pid -> (ticks, time)
        self.since = {}   # window pid -> time it went over BUSY_ON
        self.calm = {}    # window pid -> time it went under BUSY_OFF
        self.busy = set()

    def windows(self):
        try:
            return {int(c.get("pid") or 0) for c in parse(ask(["hyprctl", "-j", "clients"], 3)) if c.get("pid")}
        except (OSError, subprocess.SubprocessError, ValueError):
            return set()

    def jobs(self, table):
        now = time.monotonic()
        wins = self.windows()
        children = {}
        for pid, (ppid, _) in table.items():
            children.setdefault(ppid, []).append(pid)
        out = []
        for win in wins:
            if win not in table:
                continue
            ticks, stack, seen = 0, [win], set()
            while stack:
                p = stack.pop()
                if p in seen:
                    continue
                seen.add(p)
                ticks += table.get(p, (0, 0))[1]
                # A child that owns a window of its own is that window's business.
                stack.extend(c for c in children.get(p, []) if c not in wins)
            prev = self.last.get(win)
            self.last[win] = (ticks, now)
            if not prev or now <= prev[1]:
                continue
            cores = (ticks - prev[0]) / TICK / (now - prev[1])
            if cores >= BUSY_ON:
                self.since.setdefault(win, now)
                self.calm.pop(win, None)
                if now - self.since[win] >= BUSY_AFTER:
                    self.busy.add(win)
            else:
                self.since.pop(win, None)
                if cores > BUSY_OFF:
                    self.calm.pop(win, None)
                elif win in self.busy and now - self.calm.setdefault(win, now) >= BUSY_CLEAR:
                    self.busy.discard(win)
                    self.calm.pop(win, None)
            if win in self.busy:
                out.append({"id": f"busy:{win}", "pid": win, "kind": "busy", "fraction": None, "state": "running",
                            "label": f"Busy · {cores:.1f} cores", "doneLabel": "", "app": ""})
        for gone in [w for w in self.last if w not in wins]:
            self.last.pop(gone, None)
            self.since.pop(gone, None)
            self.calm.pop(gone, None)
            self.busy.discard(gone)
        return out


class Claude:
    """Claude Code sessions, in whatever terminal they run."""

    def __init__(self):
        self.sessions = {}  # "claude:<id>" -> {"status", "completion", "title", "read"}

    @staticmethod
    def title(session_id):
        """What the terminal's title shows for a session: the name given with /rename, else
        the one Claude Code made up. From the end of its transcript, where both repeat."""
        found = {}
        for path in glob.glob(CLAUDE_DIR + "projects/*/" + glob.escape(session_id) + ".jsonl")[:1]:
            try:
                with open_file(path) as f:
                    f.seek(max(0, os.fstat(f.fileno()).st_size - MAX_TRANSCRIPT))
                    lines = f.read(MAX_TRANSCRIPT).split(b"\n")
            except (OSError, ValueError):
                break
            for line in lines:
                if b'"ai-title"' not in line and b'"custom-title"' not in line:
                    continue
                try:
                    record = parse(line)
                except ValueError:
                    continue
                if isinstance(record, dict) and record.get("type") in ("ai-title", "custom-title"):
                    found[record["type"]] = str(record.get("aiTitle") or record.get("customTitle") or "")
        return (found.get("custom-title") or found.get("ai-title") or "")[:120]

    def agents(self, table):
        out, seen = [], {}
        for path in glob.glob(CLAUDE_DIR + "sessions/*.json"):
            try:
                data, _ = read_file(path, MAX_SESSION)
                pid, sid = int(number(data["pid"], 0)), str(data["sessionId"])[:64]
            except (OSError, ValueError, KeyError, TypeError):
                continue
            if pid not in table or not re.fullmatch(r"[A-Za-z0-9-]+", sid):
                continue
            try:  # a file left behind whose pid is somebody else's by now
                with open(f"/proc/{pid}/stat") as f:
                    if data.get("procStart") and f.read().rsplit(")", 1)[1].split()[19] != str(data["procStart"]):
                        continue
            except (OSError, IndexError):
                continue
            key = "claude:" + sid
            was = self.sessions.get(key) or {"status": "idle", "completion": 0, "title": "", "read": 0.0}
            said = data.get("status")
            status = "working" if said == "busy" else "blocked" if said == "waiting" else was["status"]
            completion = was["completion"]
            if said not in ("busy", "waiting") and was["status"] in ("working", "blocked"):
                # A time and not a number of turns: that would start again with this program, and
                # look like one the bar has seen.
                status, completion = "done", max(completion + 1, int(time.time() * 1000))
            title, read = was["title"], was["read"]
            if time.monotonic() - read > (60 if title else 5) or not read or status != was["status"]:
                title, read = self.title(sid) or title, time.monotonic()
            seen[key] = {"status": status, "completion": completion, "title": title, "read": read}
            out.append({"pane": key, "pids": chain(pid, table), "agent": "claude", "status": status,
                        "title": title, "completion": completion})
        self.sessions = seen
        return sorted(out, key=lambda a: a["pane"])


class Notifications:
    """Who sent the notifications on screen and the latest of those that were (never what they say).

    Omarchy hands its notification service to whole bars only, not to widgets, but keeps these files."""

    def __init__(self, folder=None):
        # Not XDG_STATE_HOME: Omarchy does not use it here either.
        folder = folder or os.path.expanduser("~/.local/state/omarchy/notifications")
        self.files = {os.path.join(folder, "live.json"): None, os.path.join(folder, "history.json"): None}
        self.rows = {path: None for path in self.files}

    def current(self):
        """None until both files have been read (or are not there)."""
        for path, known in self.files.items():
            try:
                st = os.stat(path)
                what = (st.st_mtime_ns, st.st_size, st.st_ino)
                if what == known:
                    continue
                rows, _ = read_file(path, MAX_NOTIFICATIONS)
            except FileNotFoundError:
                what, rows = None, []
            except Refused:  # what was in it before, and not looked at again until it changes
                self.files[path], self.rows[path] = what, self.rows[path] or []
                continue
            except OSError:
                self.rows[path] = self.rows[path] or []
                continue
            except ValueError:
                continue  # being written: next time
            rows = [r for r in rows or [] if isinstance(r, dict) and r.get("key")] if isinstance(rows, list) else []
            # On screen: oldest first, 100 at most. History: newest first.
            self.files[path] = what
            self.rows[path] = [self.sender(r) for r in (rows[-100:] if path.endswith("live.json") else rows[:40])]
        if None in self.rows.values():
            return None
        return [r for rows in self.rows.values() for r in rows]

    @staticmethod
    def sender(row):
        pid = row.get("senderPid")
        return {"key": str(row["key"])[:200], "senderPid": pid if isinstance(pid, int) else 0,
                **{k: str(row.get(k) or "")[:200] for k in ("app", "appIcon", "source")}}


class Counts(Worker):
    """Counts from command-line tools, every few minutes, off the main loop."""

    def __init__(self, names=(), custom=()):
        super().__init__()
        self.counts = {}
        self.since = {}  # custom count -> the "last looked at" time it was counted from
        self.sources = [(n, COUNTS_EVERY[n], getattr(self, n)) for n in names if n in COUNTS_EVERY]
        self.custom = set()
        for c in custom:
            name, command = c.get("name"), c.get("command")
            if not re.fullmatch(r"[a-z0-9-]{1,32}", str(name)) or not isinstance(command, list) or not command:
                continue
            try:
                minutes = max(1, float(c.get("minutes") or 10))
            except (TypeError, ValueError):
                minutes = 10
            self.custom.add(name)
            self.sources.append((name, minutes, lambda n=name, argv=command: self.command(n, argv)))

    @staticmethod
    def looked_at(name):
        """When its window was last in front of you (written by the bar), in UTC."""
        path = os.path.join(STATE_DIR, name + "-seen")
        now = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
        try:
            with open_file(path) as f:
                return f.read(64).decode("utf-8", "replace").strip()
        except FileNotFoundError:
            pass
        except (OSError, ValueError):
            return now
        # First run: from now on, not everything there ever was.
        try:
            os.makedirs(STATE_DIR, exist_ok=True)
            with open(path, "x") as f:  # never over what is there
                f.write(now + "\n")
        except OSError:
            pass
        return now

    def command(self, name, argv):
        """A customCounts command: prints a number, or JSON with a "count"."""
        since = self.looked_at(name)
        data = self.run_json([os.path.expanduser(str(a)).replace("{since}", since) for a in argv], timeout=90)
        count = int(number(data["count"] if isinstance(data, dict) else data, None))
        self.since[name] = since
        return count

    def current(self):
        """The counts; a custom one is 0 once it has been looked at since the last check."""
        for name in self.custom:
            if self.counts.get(name) and self.looked_at(name) != self.since.get(name):
                self.counts = dict(self.counts, **{name: 0})
        return self.counts

    def run_json(self, argv, timeout=30):
        return parse(self.output(argv, timeout) or "null")

    def hey(self):
        """New email, from HEY's bar plugin (HEY Plus, or the official one)."""
        # Not with -q: that also hides the answer.
        for plugin in ("io.github.sinusas.hey-plus", "37signals.hey"):
            out = self.output(["omarchy-shell", plugin, "unread"], 5, check=False).strip()
            if out.isdigit():
                return int(out)
        return 0

    def github(self):
        out = self.output(["gh", "api", "--paginate", "notifications?per_page=100", "--jq", "length"], 60)
        return sum(int(n) for n in out.split())  # one number a page

    def fizzy(self):
        data = self.run_json(["fizzy", "notification", "list", "--all", "--quiet"])
        if isinstance(data, dict):
            data = data.get("data") or data.get("notifications") or []
        return sum(1 for n in data if isinstance(n, dict) and not n.get("read") and not n.get("read_at"))

    def run(self):
        due = {}
        while self.sources:
            for name, minutes, fn in self.sources:
                if time.monotonic() < due.get(name, 0):
                    continue
                due[name] = time.monotonic() + minutes * 60
                try:
                    self.counts = dict(self.counts, **{name: fn()})
                except (OSError, subprocess.SubprocessError, ValueError, TypeError, KeyError):
                    pass  # keep the last good number
            time.sleep(15)


def emit(obj, last):
    line = json.dumps(obj, separators=(",", ":"), sort_keys=True)
    if len(line) > MAX_PRINT:  # the bar keeps what it has
        return last
    if line != last:
        sys.stdout.write(line + "\n")
        sys.stdout.flush()
    return line


def main():
    last = None
    line = sys.stdin.buffer.readline()
    if not line:
        return  # the bar went away
    try:
        config = json.loads(line)
    except ValueError:
        config = {}
    folder = os.path.expanduser(str(config.get("jobs") or JOBS_DIR))
    apps = bool(config.get("apps", True))
    downloads, claude = Downloads(), Claude()
    busy = Busy() if config.get("busy", True) else None
    counts, notifications = None, Notifications()
    if apps:
        counts = Counts(config.get("counts") or [], [c for c in config.get("custom") or [] if isinstance(c, dict)])
        counts.start()
    streams, launcher = Kept(Streams), Kept(Launcher)
    kept = [streams, launcher] if apps else []
    next_poll, last_snap = 0.0, 0.0
    # Stopped by the bar: through the finally below, so that nothing started here stays behind.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    try:
        while True:
            for k in kept:
                k.start()
            running = [k for k in kept if k.source]
            ready, _, _ = select.select([*running, sys.stdin], [], [], max(0.0, next_poll - time.monotonic()))
            if sys.stdin in ready and not sys.stdin.buffer.read1(4096):
                return  # the bar went away
            if streams in ready:
                streams.feed()
                time.sleep(0.1)  # let a burst of updates land
                streams.feed()
            if launcher in ready:
                launcher.feed()
            now = time.monotonic()
            if now - last_snap < 0.5:
                next_poll = last_snap + 0.5  # events in a burst: one snapshot for them
                continue
            last_snap, next_poll = now, now + POLL
            table = proc_table()
            out = {"ok": True, "agents": claude.agents(table) if config.get("claude", True) else []}
            if apps:
                live = streams.source.captures() if streams.source else {}
                for pid in camera_pids(table):
                    live.setdefault(pid, set()).add("camera")
                playback = streams.source.playback() if streams.source else []
                jobs = read_jobs(time.time(), folder) + downloads.jobs(table)
                jobs += launcher.source.jobs() if launcher.source else []
                if launcher.source and launcher.source.waiting:
                    next_poll = now + 0.5
                jobs += busy.jobs(table) if busy else []
                out.update({
                    "live": [{"pids": chain(p, table), "what": sorted(live[p])} for p in sorted(live)],
                    "sound": [chain(p, table) for p in sorted({pid for _, pid, muted in playback if not muted})],
                    "streams": [{"node": n, "pids": chain(p, table), "muted": m} for n, p, m in playback],
                    "jobs": [dict(j, pids=chain(j.pop("pid"), table)) for j in jobs],
                    "counts": counts.current(),
                    "notifications": notifications.current(),
                    "folder": folder,
                })
            last = emit(out, last)
    finally:
        for k in kept:
            k.stop()
        if counts:
            counts.stop()


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
