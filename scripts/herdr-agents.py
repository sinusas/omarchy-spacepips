#!/usr/bin/env python3
"""herdr's agents, for the status dots of Spacepips.

Prints one JSON line whenever what the bar should show changes:

  {"ok": true,
   "hosts": [pid, ...],              # windows' pids that hold a herdr client (and their ancestors)
   "servers": [pid, ...],            # herdr servers: the panes' processes descend from these
   "workspaces": {"w2": "Work"},     # herdr workspace id -> label
   "focusedPane": "w2:p2V",          # herdr's focused pane
   "agents": [{"pane", "tab", "ws", "status", "agent", "title", "tabLabel", "completion"}]}

or {"ok": false} while herdr's server is not reachable. Event-driven: one connection
subscribes to herdr's events (agent status is subscribed per pane, so the list is rebuilt
when agents come and go); a 10 s tick also catches new herdr windows, which herdr does not
announce. Exits when the bar closes its stdin.
"""

import json
import os
import select
import socket
import sys
import time

SOCKET = os.environ.get("HERDR_SOCKET_PATH") or os.path.expanduser("~/.config/herdr/herdr.sock")
GLOBAL_EVENTS = [
    "pane.created", "pane.closed", "pane.exited", "pane.focused", "pane.agent_detected", "pane.updated",
    "tab.created", "tab.closed", "tab.focused", "tab.renamed",
    "workspace.created", "workspace.closed", "workspace.renamed", "workspace.focused",
]
TICK = 10.0
MAX_AGENTS = 64
MAX_PRINT = 1024 * 1024  # a line for the bar, which reads it whole


def request(method, params, timeout=3.0):
    """One request per connection (herdr closes it after answering)."""
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(timeout)
        s.connect(SOCKET)
        s.sendall((json.dumps({"id": "q", "method": method, "params": params}) + "\n").encode())
        buf = b""
        while b"\n" not in buf:
            chunk = s.recv(65536)
            if not chunk:
                break
            buf += chunk
            if len(buf) > 8 * 1024 * 1024:
                raise ValueError("answer too large")
    answer = json.loads(buf.split(b"\n", 1)[0])
    if "error" in answer:
        raise ValueError(str(answer["error"])[:200])
    return answer.get("result") or {}


def herdr_hosts():
    """Pids of every herdr client process and all its ancestors: a window whose pid is in
    the set holds a herdr client. The servers (they run detached) come back separately: the
    bar gives what a pane's process does to the herdr window."""
    parent = {}
    clients = []
    servers = []
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            with open(f"/proc/{entry}/stat", "rb") as f:
                stat = f.read().decode("utf-8", "replace")
        except OSError:
            continue
        # comm may contain spaces and parentheses: split after the last ')'.
        close = stat.rfind(")")
        comm = stat[stat.find("(") + 1:close]
        fields = stat[close + 2:].split()
        if len(fields) < 2:
            continue
        pid = int(entry)
        parent[pid] = int(fields[1])
        if comm == "herdr":
            try:
                with open(f"/proc/{entry}/cmdline", "rb") as f:
                    argv = f.read().split(b"\0")
            except OSError:
                continue
            if b"server" not in argv[1:2]:
                clients.append(pid)
            else:
                servers.append(pid)
    hosts = set()
    for pid in clients:
        hops = 0
        while pid > 1 and pid not in hosts and hops < 64:
            hosts.add(pid)
            pid = parent.get(pid, 0)
            hops += 1
    return sorted(hosts), sorted(servers)


def text(value, limit=120):
    return str(value or "")[:limit]


def state():
    snap = request("session.snapshot", {}).get("snapshot") or {}
    tabs = {t.get("tab_id"): t for t in snap.get("tabs") or [] if isinstance(t, dict)}
    agents = []
    for a in (snap.get("agents") or [])[:MAX_AGENTS]:
        if not isinstance(a, dict) or not a.get("pane_id"):
            continue
        tab = tabs.get(a.get("tab_id")) or {}
        agents.append({
            "pane": text(a.get("pane_id"), 64),
            "tab": text(a.get("tab_id"), 64),
            "ws": text(a.get("workspace_id"), 64),
            "status": text(a.get("agent_status"), 16),
            "agent": text(a.get("agent"), 32),
            "title": text(a.get("terminal_title_stripped") or a.get("terminal_title")),
            "tabLabel": text(tab.get("label"), 64),
            "completion": int(a.get("completion_seq") or 0),
        })
    workspaces = {text(w.get("workspace_id"), 64): text(w.get("label"), 64)
                  for w in snap.get("workspaces") or [] if isinstance(w, dict)}
    hosts, servers = herdr_hosts()
    return {"ok": True, "hosts": hosts, "servers": servers, "workspaces": workspaces,
            "focusedPane": text(snap.get("focused_pane_id"), 64), "agents": agents}


def subscribe(panes):
    subs = [{"type": t} for t in GLOBAL_EVENTS]
    subs += [{"type": "pane.agent_status_changed", "pane_id": p} for p in panes]
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(3.0)
    s.connect(SOCKET)
    s.sendall((json.dumps({"id": "sub", "method": "events.subscribe", "params": {"subscriptions": subs}}) + "\n").encode())
    s.setblocking(False)
    return s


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
    while True:
        sub = None
        try:
            current = state()
            last = emit(current, last)
            panes = sorted(a["pane"] for a in current["agents"])
            sub = subscribe(panes)
            next_tick = time.monotonic() + TICK
            while True:
                wait = max(0.0, next_tick - time.monotonic())
                ready, _, _ = select.select([sub, sys.stdin], [], [], wait)
                if sys.stdin in ready and not sys.stdin.buffer.read1(4096):
                    return  # the bar went away
                if sub in ready:
                    data = sub.recv(65536)
                    if not data:
                        raise ConnectionError("subscription closed")
                    # Coalesce a burst of events into one snapshot.
                    time.sleep(0.15)
                    try:
                        for _ in range(64):  # what is left after that comes round again
                            if not sub.recv(65536):
                                break
                    except BlockingIOError:
                        pass
                elif time.monotonic() < next_tick:
                    continue
                next_tick = time.monotonic() + TICK
                current = state()
                last = emit(current, last)
                if sorted(a["pane"] for a in current["agents"]) != panes:
                    break  # agents came or went: subscribe to the new set
        except (OSError, ValueError, ConnectionError):
            last = emit({"ok": False}, last)
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline:
                ready, _, _ = select.select([sys.stdin], [], [], deadline - time.monotonic())
                if ready and not sys.stdin.buffer.read1(4096):
                    return
        finally:
            if sub is not None:
                sub.close()


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
