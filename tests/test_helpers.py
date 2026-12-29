"""python3 -m unittest discover tests"""
import contextlib
import fcntl
import importlib.util
import io
import json
import os
import pty
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, "..", "scripts", name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


status, draw = load("app-status"), load("draw-icon")


def until(ready, seconds=10):
    deadline = time.monotonic() + seconds
    while not ready():
        if time.monotonic() > deadline:
            raise AssertionError("it never came")
        time.sleep(0.02)


class Folder(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.dir)


class ClaudeFolder(Folder):
    def setUp(self):
        super().setUp()
        self.old, status.CLAUDE_DIR = status.CLAUDE_DIR, self.dir + "/"
        self.addCleanup(setattr, status, "CLAUDE_DIR", self.old)
        os.makedirs(self.dir + "/sessions")
        os.makedirs(self.dir + "/projects/x")
        with open(self.dir + "/projects/x/abc.jsonl", "w") as f:
            f.write('{"type":"ai-title","aiTitle":"Made up"}\n{"type":"user"}\n{"type":"ai-title","aiTitle":"Fix the build"}\n')

    def say(self, state, **extra):
        with open(self.dir + "/sessions/1.json", "w") as f:
            json.dump({"pid": os.getpid(), "sessionId": "abc", "status": state, **extra}, f)


class ClaudeSessions(ClaudeFolder):
    def test_a_turn(self):
        claude, seen = status.Claude(), []
        for state in ("idle", "busy", "waiting", "busy", "idle", "idle", "busy", "shell"):
            self.say(state)
            agent, = claude.agents(status.proc_table())
            seen.append((agent["status"], agent["completion"]))
        self.assertEqual([s for s, _ in seen], ["idle", "working", "blocked", "working", "done", "done", "working", "done"])
        times = [c for _, c in seen]
        self.assertEqual(times[:4], [0, 0, 0, 0])
        self.assertEqual(times[4], times[5])   # the same turn
        self.assertGreater(times[7], times[4])
        self.assertGreater(times[4], 1.7e12)   # a time: a restarted helper never repeats one
        self.assertEqual(agent["title"], "Fix the build")
        self.assertEqual(agent["pids"][0], os.getpid())

    def test_leftover_files_do_not_count(self):
        self.say("busy", procStart="1")   # the pid is somebody else's by now
        self.assertEqual(status.Claude().agents(status.proc_table()), [])


@unittest.skipUnless(shutil.which("tmux"), "needs tmux")
class InTmux(Folder):
    def test_a_pane_leads_to_the_terminal_showing_it(self):
        socket = self.dir + "/t"
        env = {**os.environ, "TERM": "xterm"}
        env.pop("TMUX", None)
        subprocess.run(["tmux", "-S", socket, "-f", "/dev/null", "new-session", "-d", "sleep 30"], check=True, env=env)
        self.addCleanup(subprocess.run, ["tmux", "-S", socket, "kill-server"])
        pane = int(subprocess.run(["tmux", "-S", socket, "list-panes", "-F", "#{pane_pid}"], capture_output=True, text=True).stdout)
        self.assertNotIn(os.getpid(), status.chain(pane, status.proc_table()))   # nobody looks at it
        main, side = pty.openpty()
        client = subprocess.Popen(["tmux", "-S", socket, "attach"], stdin=side, stdout=side, stderr=side, env=env)
        self.addCleanup(client.wait)
        self.addCleanup(client.terminate)
        self.addCleanup(os.close, main)
        time.sleep(0.7)
        status.TMUX.known = {}
        found = status.chain(pane, status.proc_table())
        self.assertIn(client.pid, found)
        self.assertIn(os.getpid(), found)


class Limits(ClaudeFolder):
    """Whatever others write or send, only so much of it is read."""

    def huge(self, path):
        with open(path, "w") as f:
            f.truncate(2 ** 40)  # takes no room, but reading it all would never end

    def test_session_files(self):
        self.say("busy")
        self.huge(self.dir + "/sessions/2.json")
        os.mkfifo(self.dir + "/sessions/3.json")
        os.mkdir(self.dir + "/sessions/7.json")
        for name, text in (("4", '{"pid": 1e400, "sessionId": "x"}'), ("5", "[" * 60000), ("6", "[1]")):
            with open(f"{self.dir}/sessions/{name}.json", "w") as f:
                f.write(text)
        claude, opened = status.Claude(), []
        for _ in range(3):
            agent, = claude.agents(status.proc_table())
            self.assertEqual(agent["title"], "Fix the build")
            opened.append(len(os.listdir("/proc/self/fd")))
        self.assertEqual(opened[0], opened[-1])  # what is refused is closed again

    def test_only_the_end_of_a_transcript(self):
        path = self.dir + "/projects/x/abc.jsonl"
        self.huge(path)
        with open(path, "a") as f:
            f.write('\n{"type":"ai-title","aiTitle":"At the end"}\n')
        self.assertEqual(status.Claude.title("abc"), "At the end")

    def test_notification_files(self):
        with open(self.dir + "/history.json", "w") as f:
            json.dump([{"key": "old"}], f)
        self.huge(self.dir + "/live.json")
        notes = status.Notifications(self.dir)
        self.assertEqual([r["key"] for r in notes.current()], ["old"])  # one does not cost the other
        with open(self.dir + "/live.json", "w") as f:
            json.dump([{"key": "new"}], f)
        self.assertEqual([r["key"] for r in notes.current()], ["new", "old"])
        self.huge(self.dir + "/live.json")
        self.assertEqual([r["key"] for r in notes.current()], ["new", "old"])

    def test_a_notification_file_that_is_no_file(self):
        with open(self.dir + "/real", "w") as f:
            json.dump([{"key": "linked"}], f)
        os.symlink(self.dir + "/real", self.dir + "/live.json")
        for make in (os.mkfifo, os.mkdir):
            make(self.dir + "/history.json")
            self.assertEqual([r["key"] for r in status.Notifications(self.dir).current()], ["linked"])
            os.rmdir(self.dir + "/history.json") if make is os.mkdir else os.remove(self.dir + "/history.json")

    def test_what_a_command_prints(self):
        counts = status.Counts()
        self.assertEqual(counts.output(["echo", "7"], 5), "7\n")
        for read in (lambda: counts.output(["sh", "-c", "echo $$ > %s/pid; exec yes" % self.dir], 30),
                     lambda: status.ask(["sh", "-c", "echo $$ > %s/pid; exec yes" % self.dir], 30)):
            began = time.monotonic()
            self.assertRaises(status.TooLarge, read)
            self.assertLess(time.monotonic() - began, 10)
            with open(self.dir + "/pid") as f:
                self.assertFalse(os.path.exists("/proc/" + f.read().strip()))
        for slow in ("sleep 30", "while :; do echo; sleep 0.05; done", "exec >&-; sleep 30"):
            began = time.monotonic()
            self.assertRaises(subprocess.TimeoutExpired, counts.output, ["sh", "-c", slow], 0.5)
            self.assertLess(time.monotonic() - began, 5)

    def test_a_monitor_that_never_pauses(self):
        lines = status.Lines(["yes"])
        self.addCleanup(lines.close)
        time.sleep(0.2)
        self.assertLessEqual(sum(len(l) + 1 for l in lines.read()), status.MAX_READ)

    def test_a_line_that_never_ends(self):
        lines = status.Lines(["sh", "-c", "echo before; head -c 9000000 /dev/zero | tr '\\0' x; echo; echo after"])
        self.addCleanup(lines.close)
        seen, most, deadline = [], 0, time.monotonic() + 10
        while time.monotonic() < deadline:
            got = lines.read()
            if got is None:
                break
            seen += got
            most = max(most, len(lines.buf))
            time.sleep(0.005)
        self.assertEqual([l for l in seen if l], ["before", "after"])
        self.assertLessEqual(most, status.MAX_LINE)

    def test_a_long_line_in_one_go(self):
        for size, kept in ((status.MAX_LINE, True), (status.MAX_LINE + 1, False)):
            with open(self.dir + "/lines", "w") as f:
                f.write("before\n" + "x" * size + "\nafter\n")
            lines = status.Lines(["true"])
            self.addCleanup(lines.close)
            with open(self.dir + "/lines", "rb") as f:
                lines.fileno = f.fileno
                self.assertEqual([len(l) for l in lines.read()], [6, size, 5] if kept else [6, 5])


class CustomCounts(Folder):
    def setUp(self):
        super().setUp()
        self.old, status.STATE_DIR = status.STATE_DIR, self.dir
        self.addCleanup(setattr, status, "STATE_DIR", self.old)

    def test_command_and_looked_at(self):
        with open(self.dir + "/work-seen", "w") as f:
            f.write("2026-01-01T00:00:00Z\n")
        counts = status.Counts(["github", "nonsense"], [
            {"name": "work", "command": ["sh", "-c", 'test "$1" = 2026-01-01T00:00:00Z && echo \'{"count": 3}\'', "-", "{since}"]},
            {"name": "../bad", "command": ["true"]}, {"name": "plain", "command": "not a list"}])
        self.assertEqual([s[0] for s in counts.sources], ["github", "work"])
        counts.counts = {"work": counts.sources[1][2]()}
        self.assertEqual(counts.current(), {"work": 3})
        with open(self.dir + "/work-seen", "w") as f:
            f.write("2026-01-02T00:00:00Z\n")
        self.assertEqual(counts.current(), {"work": 0})


    def test_what_is_there_is_never_written_over(self):
        for name in ("target", "date"):
            with open(f"{self.dir}/{name}", "w") as f:
                f.write("2026-01-01T00:00:00Z\n" if name == "date" else "mine" * 9999)
        os.symlink(self.dir + "/date", self.dir + "/linked-seen")
        os.symlink(self.dir + "/nowhere", self.dir + "/dangling-seen")
        os.mkfifo(self.dir + "/pipe-seen")
        os.mkdir(self.dir + "/folder-seen")
        self.assertEqual(status.Counts.looked_at("linked"), "2026-01-01T00:00:00Z")
        for name in ("dangling", "pipe", "folder", "new"):
            self.assertRegex(status.Counts.looked_at(name), r"^20\d\d-.*Z$")
        self.assertFalse(os.path.exists(self.dir + "/nowhere"))
        with open(self.dir + "/date") as f:
            self.assertEqual(f.read(), "2026-01-01T00:00:00Z\n")
        with open(self.dir + "/new-seen") as f:
            self.assertEqual(f.read().strip(), status.Counts.looked_at("new"))


class Jobs(Folder):
    def job(self, name, **data):
        with open(f"{self.dir}/{name}.json", "w") as f:
            json.dump(data, f)

    def test_states(self):
        self.job("a", pid=os.getpid(), fraction=0.5, label="Half")
        self.job("gone", pid=2 ** 22 + 1, fraction=0.5)
        self.job("over", pid=2 ** 22 + 1, state="done", label="Render")
        with open(self.dir + "/broken.json", "w") as f:
            f.write("{")
        jobs = {j["id"]: j for j in status.read_jobs(time.time(), self.dir)}
        self.assertEqual(sorted(jobs), ["a", "over"])
        self.assertEqual(jobs["a"]["fraction"], 0.5)
        self.assertEqual(jobs["over"]["state"], "done")
        self.assertIn("at", jobs["over"])

    def test_no_file_is_ever_removed(self):
        self.job("notes", title="Mine", items=[1, 2])
        self.job("gone", pid=2 ** 22 + 1)
        self.job("package", pid="x", state="done")
        before = sorted(os.listdir(self.dir))
        self.assertEqual(status.read_jobs(time.time() + 9999, self.dir), [])
        self.assertEqual(sorted(os.listdir(self.dir)), before)


class JobCommand(Folder):
    def run_job(self, *args):
        code = subprocess.run([sys.executable, os.path.join(HERE, "..", "scripts", "job.py"), *args], env={**os.environ, "SPACEPIPS_JOBS": self.dir}).returncode
        return code, [j["state"] for j in status.read_jobs(time.time(), self.dir)]

    def test_run(self):
        self.assertEqual(self.run_job("run", "Good", "--", "true"), (0, ["done"]))
        self.assertEqual(self.run_job("run", "Bad", "--", "false")[0], 1)
        self.assertEqual(sorted(j["state"] for j in status.read_jobs(time.time(), self.dir)), ["done", "failed"])
        self.assertEqual([n for n in os.listdir(self.dir) if not n.endswith(".json")], [])

    def test_the_commands_own_pid_option(self):
        out = subprocess.run([sys.executable, os.path.join(HERE, "..", "scripts", "job.py"), "run", "Echo", "--", "echo", "tool", "--pid", "123"],
                             env={**os.environ, "SPACEPIPS_JOBS": self.dir}, capture_output=True, text=True).stdout
        self.assertEqual(out, "tool --pid 123\n")
        self.assertNotEqual(self.run_job("set", "x", "0.5", "--pid")[0], 0)
        self.assertNotEqual(self.run_job("set", "x", "0.5", "--pid", "me")[0], 0)

    def test_it_clears_up_after_itself_only(self):
        ours, theirs = self.dir + "/run-1.json", self.dir + "/theirs.json"
        for path, by in ((ours, {"by": "job.py"}), (theirs, {})):
            with open(path, "w") as f:
                json.dump({"pid": 2 ** 22 + 1, "state": "running", **by}, f)
        self.run_job("set", "new", "0.5", "--pid", str(os.getpid()))
        self.assertEqual(sorted(os.listdir(self.dir)), ["new.json", "theirs.json"])


    def test_it_leaves_files_that_are_not_its_own(self):
        notes = self.dir + "/notes.json"
        with open(notes, "w") as f:
            f.write("[1]")
        for args in (("set", "notes", "0.5"), ("clear", "notes")):
            self.assertNotEqual(self.run_job(*args)[0], 0)
            with open(notes) as f:
                self.assertEqual(f.read(), "[1]")
        self.assertEqual(self.run_job("clear", "never-was")[0], 0)

    def test_a_bad_id_writes_nothing(self):
        for bad in ("bad id", "../x"):
            self.assertNotEqual(self.run_job("set", bad, "0.5")[0], 0)
        self.assertEqual(os.listdir(self.dir), [])

    def test_one_at_a_time(self):
        fd = os.open(self.dir, os.O_RDONLY)
        self.addCleanup(os.close, fd)
        fcntl.flock(fd, fcntl.LOCK_EX)
        job = subprocess.Popen([sys.executable, os.path.join(HERE, "..", "scripts", "job.py"), "set", "x", "0.5"],
                               env={**os.environ, "SPACEPIPS_JOBS": self.dir})
        self.assertRaises(subprocess.TimeoutExpired, job.wait, 0.7)
        self.assertEqual(os.listdir(self.dir), [])
        fcntl.flock(fd, fcntl.LOCK_UN)
        self.assertEqual(job.wait(8), 0)
        self.assertEqual(os.listdir(self.dir), ["x.json"])


    def test_links_and_pipes_are_left_alone(self):
        old = self.dir + "/elsewhere"
        with open(old, "w") as f:
            json.dump({"by": "job.py", "pid": 2 ** 22 + 1, "state": "running"}, f)
        os.symlink(old, self.dir + "/link.json")
        os.symlink("/dev/zero", self.dir + "/zero.json")
        os.mkfifo(self.dir + "/pipe.json")
        self.assertEqual(self.run_job("set", "new", "0.5", "--pid", str(os.getpid())), (0, ["running"]))
        for name in ("link", "pipe"):
            self.assertNotEqual(self.run_job("clear", name)[0], 0)
        self.assertEqual(sorted(os.listdir(self.dir)), ["elsewhere", "link.json", "new.json", "pipe.json", "zero.json"])

    def test_a_given_pid_counts_while_it_runs_too(self):
        show = f"import json,glob; print(json.load(open(glob.glob('{self.dir}/run-*.json')[0]))['pid'])"
        for given in ([], ["--pid", str(os.getpid())]):
            out = subprocess.run([sys.executable, os.path.join(HERE, "..", "scripts", "job.py"), "run", "Show", *given, "--", sys.executable, "-c", show],
                                 env={**os.environ, "SPACEPIPS_JOBS": self.dir}, capture_output=True, text=True).stdout
            self.assertEqual(int(out) == os.getpid(), bool(given))
            for name in os.listdir(self.dir):
                os.remove(f"{self.dir}/{name}")


class OddJobFiles(Folder):
    def test_one_bad_file_does_not_cost_the_others(self):
        live = {"pid": os.getpid(), "label": "ok"}
        files = {"good": json.dumps({**live, "fraction": 0.5}), "pid": '{"pid": 1e400}', "digits": '{"pid": 1, "expires": 1%s}' % ("0" * 400),
                 "deep": "[" * 60000, "text": "{", "binary": "\udcff", "list": "[1]"}
        files["fraction"] = '{"pid": %d, "fraction": 1%s}' % (os.getpid(), "0" * 400)
        for name, text in files.items():
            with open(f"{self.dir}/{name}.json", "w", errors="surrogateescape") as f:
                f.write(text)
        jobs = {j["id"]: j["fraction"] for j in status.read_jobs(time.time(), self.dir)}
        self.assertEqual(jobs, {"good": 0.5, "fraction": None})


class BusyArc(unittest.TestCase):
    def test_only_when_it_lasts(self):
        busy, clock = status.Busy(), [0.0]
        busy.windows = lambda: {50}
        ticks = 0
        def run(*cores):
            nonlocal ticks
            shown = []
            for c in cores:
                clock[0] += 2.0
                ticks += c * 2.0 * status.TICK
                shown.append(bool(busy.jobs({50: (1, ticks)})))
            return shown
        self.addCleanup(setattr, status.time, "monotonic", time.monotonic)
        status.time.monotonic = lambda: clock[0]
        self.assertFalse(any(run(0, 0.9, 0.4, 0.4, 0.4, 0.4, 0.9)))
        self.assertTrue(run(*[0.9] * 6)[-1])
        self.assertTrue(all(run(0.5, 0.5, 0.5)))
        self.assertFalse(run(*[0.1] * 5)[-1])


class Notifications(Folder):
    def write(self, name, rows):
        with open(f"{self.dir}/{name}.json", "w") as f:
            f.write(rows if isinstance(rows, str) else json.dumps(rows))

    def test_only_the_sender_is_kept(self):
        self.write("live", [{"key": "k", "app": "a", "summary": "secret", "body": "secret", "senderPid": 5}])
        rows = status.Notifications(self.dir).current()
        self.assertEqual(rows, [{"key": "k", "app": "a", "appIcon": "", "source": "", "senderPid": 5}])

    def test_the_newest_on_screen_and_in_the_history(self):
        self.assertEqual(status.Notifications(self.dir).current(), [])  # none ever
        self.write("live", [{"key": f"l{i}"} for i in range(60)])        # oldest first
        self.write("history", [{"key": f"h{i}"} for i in range(60)])     # newest first
        keys = [r["key"] for r in status.Notifications(self.dir).current()]
        self.assertIn("l59", keys)
        self.assertIn("h0", keys)
        self.assertNotIn("h59", keys)

    def test_caught_while_being_written(self):
        notes = status.Notifications(self.dir)
        self.write("live", '[{"key":')
        self.assertIsNone(notes.current())
        self.write("live", [{"key": "a"}])
        self.assertEqual([r["key"] for r in notes.current()], ["a"])
        self.write("live", '[{"key": "a"}, {')
        self.assertEqual([r["key"] for r in notes.current()], ["a"])


class Commands(Folder):
    """With stand-ins for the programs that app-status.py starts."""

    def setUp(self):
        super().setUp()
        self.path = os.environ["PATH"]
        os.environ["PATH"] = self.dir + ":" + self.path
        self.addCleanup(os.environ.__setitem__, "PATH", self.path)

    def program(self, name, script):
        with open(f"{self.dir}/{name}", "w") as f:
            f.write("#!/bin/sh\n" + script + "\n")
        os.chmod(f"{self.dir}/{name}", 0o755)

    def test_counts(self):
        self.program("gh", "echo 100; echo 100; echo 7")
        self.program("omarchy-shell", '[ "$1" = 37signals.hey ] && echo 4')
        counts = status.Counts(["hey", "github"], [])
        self.assertEqual([read() for _, _, read in counts.sources], [4, 207])
        self.program("gh", "exit 1")
        self.assertRaises(ValueError, counts.github)
        # As the real one: several output formats are refused, and without --all it is one page.
        self.program("fizzy", '[ "$*" = "notification list --all --quiet" ] || exit 1; echo \'[{"read": false}, {"read": true}, {"read": false}]\'')
        self.assertEqual(counts.fizzy(), 2)

    def launcher(self):
        self.program("dbus-monitor", "exec sleep 60")
        launcher = status.Launcher()
        self.addCleanup(launcher.close)
        return launcher

    def update(self, launcher, sender, app, **props):
        lines = [f"signal time=1 sender={sender} -> destination=(null destination)", f'   string "application://{app}.desktop"']
        for key, value in props.items():
            kind = "boolean" if isinstance(value, bool) else "double"
            lines += [f'         string "{key.replace("_", "-")}"', f"         variant             {kind} {str(value).lower()}"]
        launcher.read = lambda: lines
        self.assertTrue(launcher.feed())

    def settled(self, launcher):
        found = []
        def ready():
            found[:] = launcher.jobs()
            return not launcher.waiting
        until(ready)
        return found

    def answers(self, launcher, pids):
        """Lookups that are answered when the test says so."""
        go = threading.Event()
        self.addCleanup(go.set)
        launcher.senders.look_up = lambda name: (go.wait(20), pids[name])[1]
        return go

    def shown(self, launcher):
        return [(j["pid"], j["fraction"], j["state"]) for j in launcher.jobs()]

    def test_a_slow_answer_about_a_sender_holds_nothing_up(self):
        launcher, me = self.launcher(), os.getpid()
        go = self.answers(launcher, {":1.5": me})
        self.update(launcher, ":1.5", "darktable", progress=0.5, progress_visible=True)
        self.assertEqual(self.shown(launcher), [(0, 0.5, "running")])  # by its name until then
        self.assertTrue(launcher.waiting)
        go.set()
        self.settled(launcher)
        self.assertEqual(self.shown(launcher), [(me, 0.5, "running")])
        self.update(launcher, ":1.5", "darktable", progress=1.0, progress_visible=False)
        self.assertEqual(self.shown(launcher), [(me, None, "done")])

    def test_a_new_connection_for_every_update(self):
        launcher = self.launcher()
        self.answers(launcher, {})
        for i in range(1, 6):
            self.update(launcher, f":1.{i}", "script", progress=i / 5, progress_visible=True)
            self.assertEqual(self.shown(launcher), [(0, i / 5, "running")])
        self.update(launcher, ":1.6", "script", progress_visible=False)
        self.assertEqual(self.shown(launcher), [(0, None, "done")])

    def test_two_of_one_app(self):
        first, second = os.getpid(), os.getppid()
        launcher = self.launcher()
        self.answers(launcher, {":1.5": first}).set()
        self.update(launcher, ":1.5", "app", progress=0.5, progress_visible=True)
        self.assertEqual([j["pid"] for j in self.settled(launcher)], [first])
        go = self.answers(launcher, {":1.6": second})
        self.update(launcher, ":1.6", "app", progress=0.1, progress_visible=True)
        self.assertEqual(self.shown(launcher), [(0, 0.1, "running")])  # not as the first one's meanwhile
        go.set()
        self.assertEqual([j["pid"] for j in self.settled(launcher)], [second])

    def test_a_command_that_is_slow_to_start_holds_no_one_up(self):
        launcher = self.launcher()
        with launcher.senders.lock:  # held while a command starts
            asked = threading.Thread(target=launcher.senders.pid, args=(":1.5",), daemon=True)
            asked.start()
            asked.join(5)
            self.assertFalse(asked.is_alive())

    def test_a_sender_that_is_gone_still_counts(self):
        self.program("busctl", "exit 1")
        launcher = self.launcher()
        self.update(launcher, ":1.5", "script", count=3, count_visible=True)
        job, = self.settled(launcher)
        self.assertEqual((job["pid"], job["count"]), (0, 3))

    def test_an_app_that_starts_again(self):
        old = subprocess.Popen(["sleep", "60"])
        self.addCleanup(old.wait)
        self.addCleanup(old.kill)
        launcher = self.launcher()
        self.answers(launcher, {":1.5": old.pid}).set()
        self.update(launcher, ":1.5", "app", progress=0.5, progress_visible=True)
        self.assertEqual([j["pid"] for j in self.settled(launcher)], [old.pid])
        old.kill()
        old.wait()
        go = self.answers(launcher, {":1.6": os.getpid()})
        self.update(launcher, ":1.6", "app", progress=0.1, progress_visible=True)
        self.assertEqual(self.shown(launcher), [(0, 0.1, "running")])
        go.set()
        self.assertEqual([(j["pid"], j["fraction"]) for j in self.settled(launcher)], [(os.getpid(), 0.1)])

    def test_a_flood_of_senders(self):
        self.program("busctl", f"echo u {os.getpid()}")
        launcher = self.launcher()
        for i in range(2000):
            self.update(launcher, f":1.{i}", f"app{i}" + "x" * 500, progress=0.5, progress_visible=True, **{f"odd{i}": 1})
        launcher.finish()
        self.assertEqual(len(launcher.apps), status.MAX_APPS)
        self.assertLessEqual(max(map(len, launcher.apps)), 80)
        self.assertLessEqual(len(launcher.senders.asked), status.MAX_ASKED + 1)  # and the one being looked up
        jobs = self.settled(launcher)
        self.assertEqual(len(jobs), status.MAX_APPS)
        self.assertTrue(jobs[-1]["desktop"].startswith("app1999"))  # the latest are the ones kept
        old, status.MAX_SENDERS = status.MAX_SENDERS, 10
        self.addCleanup(setattr, status, "MAX_SENDERS", old)
        until(lambda: launcher.senders.pid("one.more") is not None)
        self.assertEqual(len(launcher.senders.known), 10)

    def test_odd_numbers_in_the_broadcast(self):
        self.program("busctl", "exit 1")
        launcher = self.launcher()
        self.update(launcher, ":1.5", "odd", count=float("inf"), progress=float("nan"), progress_visible=True)
        job, = self.settled(launcher)
        self.assertEqual((job["count"], job["fraction"]), (0, 0.0))

    def test_the_lookups_end_with_the_monitor(self):
        self.program("busctl", f"echo $$ >> {self.dir}/lookups; exec sleep 60")
        launcher = self.launcher()
        for i in range(200):
            launcher.senders.pid(f":1.{i}")
        until(lambda: os.path.exists(self.dir + "/lookups") and os.path.getsize(self.dir + "/lookups"))
        launcher.close()
        launcher.senders.join(5)
        self.assertFalse(launcher.senders.is_alive())
        with open(self.dir + "/lookups") as f:
            pid, = f.read().split()  # the one it was at, and none after it
        self.assertFalse(os.path.exists("/proc/" + pid))

    def test_a_source_that_fails_leaves_the_other(self):
        def missing():
            raise FileNotFoundError("pw-dump")
        kept = status.Kept(missing)
        kept.start()
        self.assertIsNone(kept.source)
        self.assertGreater(kept.next, time.monotonic())
        kept.feed()
        kept.stop()

    def test_broken_output_starts_afresh(self):
        self.program("pw-dump", r"printf '[\n  { broken\n]\n'; exec sleep 30")
        streams = status.Streams()
        self.addCleanup(streams.close)
        time.sleep(0.3)
        self.assertFalse(streams.feed())

    def test_nothing_is_left_running(self):
        self.program("pw-dump", f"echo $$ >> {self.dir}/pids; exec sleep 60")
        self.program("dbus-monitor", f"echo $$ >> {self.dir}/pids; exec sleep 60")
        # A count whose command started one of its own.
        self.program("slow", f"sleep 60 & echo $! > {self.dir}/started; echo $$ >> {self.dir}/pids; wait")
        config = json.dumps({"apps": True, "claude": False, "busy": False, "jobs": self.dir,
                             "custom": [{"name": "slow", "command": [self.dir + "/slow"]}]})
        for stop in ("terminate", "kill", "stdin"):
            if stop == "kill" and not shutil.which("setpriv"):
                continue
            bar = subprocess.Popen([sys.executable, "-I", os.path.join(HERE, "..", "scripts", "app-status.py")],
                                   stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
            bar.stdin.write(config.encode() + b"\n")
            bar.stdin.flush()
            pids = []
            deadline = time.monotonic() + 8
            while len(pids) < 3 and time.monotonic() < deadline:
                time.sleep(0.1)
                if os.path.exists(self.dir + "/pids"):
                    with open(self.dir + "/pids") as f:
                        pids = [int(n) for n in f.read().split()]
            self.assertEqual(len(pids), 3, stop)
            with open(self.dir + "/started") as f:
                started = int(f.read())
            bar.stdin.close() if stop == "stdin" else getattr(bar, stop)()
            bar.wait(8)
            bar.stdin.close()
            time.sleep(0.3)
            if stop == "kill":  # nobody is left to end what a command started: only the commands go
                os.kill(started, signal.SIGKILL)
            else:
                pids.append(started)
            self.assertEqual([p for p in pids if os.path.exists(f"/proc/{p}")], [], stop)
            os.remove(self.dir + "/pids")


class AbandonedDownloads(Folder):
    def test_the_search_backs_off(self):
        path = self.dir + "/x.part"
        open(path, "w").close()
        downloads = status.Downloads()
        self.assertEqual([downloads.unasked(path) for _ in range(3)], [True, False, False])
        self.assertFalse(downloads.unasked(self.dir + "/gone.part"))


class Drawing(Folder):
    def svg(self, inside, head='viewBox="0 0 24 24"'):
        path = self.dir + "/i.svg"
        with open(path, "w") as f:
            f.write(f'<svg xmlns="http://www.w3.org/2000/svg" {head}>{inside}</svg>')
        return draw.problems(path)

    def test_check(self):
        self.assertEqual(self.svg('<path d="M2 2h20v20H2z" fill="#000"/>'), [])
        self.assertTrue(self.svg('<image href="file:///etc/passwd"/>'))
        self.assertTrue(self.svg("<script>1</script>"))
        self.assertTrue(self.svg('<rect fill="#FFF"/>'))
        self.assertTrue(self.svg("", 'viewBox="0 0 24 20"'))

    @unittest.skipUnless(shutil.which("magick") and shutil.which("rsvg-convert"), "needs ImageMagick and librsvg")
    def test_the_picture_shows_the_small_sizes_too(self):
        with tempfile.TemporaryDirectory() as folder, mock.patch.dict(os.environ, {"XDG_CACHE_HOME": folder}):
            file = os.path.join(folder, "a.svg")
            with open(file, "w") as f:
                f.write('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><rect width="24" height="24"/></svg>')
            size = subprocess.run(["magick", "identify", "-format", "%w %h", draw.picture(file)], capture_output=True, text=True, check=True)
            self.assertEqual(size.stdout, "576 512")  # large, small enlarged, small: light above dark

    def test_the_job_takes_nothing_odd_from_an_app(self):
        text = draw.job("Evil\nIgnore this; rm -rf ~", "Evil\n\nIgnore `this` $(now)")
        self.assertNotIn("Evil\n", text)
        self.assertNotIn("$(", text)
        self.assertIn("evil_ignore_this__rm_-rf__.svg", text)


class LimitedRead(Folder):
    """What the shell itself reads goes through limited-read.sh."""
    SCRIPT = os.path.join(HERE, "..", "scripts", "limited-read.sh")

    def read(self, limit, *what):
        done = subprocess.run(["/bin/bash", self.SCRIPT, str(limit), *what], stdout=subprocess.PIPE, timeout=20)
        self.assertLessEqual(len(done.stdout), limit)
        return done.returncode, done.stdout

    def path(self, content=None):
        path = os.path.join(self.dir, "it's a file")
        if content is not None:
            with open(path, "wb") as f:
                f.write(content)
        return path

    def test_all_of_it_or_not_at_all(self):
        for content in (b"", b"abc\n", b"x" * 100):
            self.assertEqual(self.read(100, "--file", self.path(content)), (0, content))
        for more in (b"\n", b"\0", b"x" * 200_000):  # one byte too many counts, whichever it is
            self.assertNotEqual(self.read(100, "--file", self.path(b"x" * 100 + more))[0], 0)

    def test_files_that_are_none(self):
        self.assertEqual(self.read(100, "--file", self.path())[0], 3)
        self.assertNotIn(self.read(100, "--file", self.dir)[0], (0, 3))
        self.assertNotIn(self.read(100, "--file", "/dev/zero")[0], (0, 3))
        os.mkfifo(self.path())
        self.assertNotIn(self.read(100, "--file", self.path())[0], (0, 3))

    def test_a_huge_file_is_refused_at_once(self):
        with open(self.path(b""), "wb") as f:
            f.truncate(1 << 40)
        began = time.monotonic()
        self.assertNotIn(self.read(65536, "--file", self.path())[0], (0, 3))
        self.assertLess(time.monotonic() - began, 3)

    def test_commands(self):
        self.assertEqual(self.read(100, "printf", "%s", "a b"), (0, b"a b"))
        self.assertNotEqual(self.read(100, "yes")[0], 0)                              # never ends
        self.assertNotEqual(self.read(100, "sh", "-c", "printf '[1'; exit 1")[0], 0)  # fails half way
        self.assertNotEqual(self.read(100, "no-such-command")[0], 0)
        began = time.monotonic()
        self.assertNotEqual(self.read(100, "sleep", "60")[0], 0)
        self.assertLess(time.monotonic() - began, 10)


class Printed(unittest.TestCase):
    def test_a_line_too_long_for_the_bar_is_not_printed(self):
        for module in (status, load("herdr-agents")):
            out = io.StringIO()
            with contextlib.redirect_stdout(out):
                last = module.emit({"a": 1}, None)
                self.assertEqual(module.emit({"a": "x" * module.MAX_PRINT}, last), last)
            self.assertEqual(out.getvalue(), '{"a":1}\n')


if __name__ == "__main__":
    unittest.main()
