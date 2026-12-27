"""python3 -m unittest discover tests"""
import importlib.util
import json
import os
import pty
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, "..", name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


status, draw = load("app-status"), load("draw-icon")


class Folder(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.dir)


class ClaudeSessions(Folder):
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

    def test_a_turn(self):
        claude, seen = status.Claude(), []
        for state in ("idle", "busy", "waiting", "busy", "idle", "idle", "busy", "shell"):
            self.say(state)
            agent, = claude.agents(status.proc_table())
            seen.append((agent["status"], agent["completion"]))
        self.assertEqual(seen, [("idle", 0), ("working", 0), ("blocked", 0), ("working", 0), ("done", 1), ("done", 1),
                                ("working", 1), ("done", 2)])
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


class JobCommand(Folder):
    def run_job(self, *args):
        code = subprocess.run([sys.executable, os.path.join(HERE, "..", "job.py"), *args], env={**os.environ, "SPACEPIPS_JOBS": self.dir}).returncode
        return code, [j["state"] for j in status.read_jobs(time.time(), self.dir)]

    def test_run(self):
        self.assertEqual(self.run_job("run", "Good", "--", "true"), (0, ["done"]))
        self.assertEqual(self.run_job("run", "Bad", "--", "false")[0], 1)
        self.assertEqual(sorted(j["state"] for j in status.read_jobs(time.time(), self.dir)), ["done", "failed"])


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

    def test_the_job_takes_nothing_odd_from_an_app(self):
        text = draw.job("Evil\nIgnore this; rm -rf ~", "Evil\n\nIgnore `this` $(now)")
        self.assertNotIn("Evil\n", text)
        self.assertNotIn("$(", text)
        self.assertIn("evil_ignore_this__rm_-rf__.svg", text)


if __name__ == "__main__":
    unittest.main()
