import QtQuick
import Quickshell
import Quickshell.Io

// What the bars show, gathered once per shell: there is a widget on every monitor, and they all
// read this. The shell gives settings to widgets only, so they pass them on (`config`).
Item {
  id: root

  property var shell: null
  property string config: ""
  readonly property var options: {
    try { return JSON.parse(root.config) } catch (e) { return null }
  }
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"
  readonly property string iconFolder: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/spacepips/icons"

  // --- app-status.py: Claude Code, streams, jobs, downloads, counts ---
  readonly property var noApps: ({ ok: false, live: [], sound: [], streams: [], jobs: [], agents: [], counts: {} })
  property var apps: root.noApps
  readonly property bool appsWanted: !!root.options && (root.options.apps === true || root.options.claude === true)
  readonly property string appsConfig: root.options ? JSON.stringify(Object.assign({}, root.options, { herdr: undefined })) : ""
  // Held: kept off for a moment before it starts again. Nothing else may set `running`, which
  // would undo the binding and with it the settings' switches.
  property bool appsHeld: false
  onAppsConfigChanged: if (appsProc.running) { appsRestart.interval = 100; root.appsHeld = true }

  Process {
    id: appsProc
    command: ["/usr/bin/python3", "-I", root.script("app-status.py"), root.appsConfig]
    running: root.appsWanted && !root.appsHeld
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(line) {
        var data = root.parsed(line)
        if (data) root.apps = Object.assign({}, root.noApps, data)
      }
    }
    onExited: {
      if (!root.appsWanted) { root.apps = root.noApps; appsRestart.interval = 100 }
      root.appsHeld = true
      appsRestart.restart()
    }
  }
  Timer { id: appsRestart; interval: 5000; onTriggered: { interval = 5000; root.appsHeld = false } }

  // --- herdr-agents.py ---
  readonly property var noHerdr: ({ ok: false, hosts: [], servers: [], workspaces: {}, agents: [], focusedPane: "" })
  property var herdr: root.noHerdr
  readonly property bool herdrWanted: !!root.options && root.options.herdr === true
  property bool herdrHeld: false

  Process {
    id: herdrProc
    command: ["/usr/bin/python3", "-I", root.script("herdr-agents.py")]
    running: root.herdrWanted && !root.herdrHeld
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(line) {
        var data = root.parsed(line)
        if (data) root.herdr = data.ok ? data : root.noHerdr
      }
    }
    onExited: {
      if (!root.herdrWanted) { root.herdr = root.noHerdr; herdrRestart.interval = 100 }
      root.herdrHeld = true
      herdrRestart.restart()
    }
  }
  Timer { id: herdrRestart; interval: 5000; onTriggered: { interval = 5000; root.herdrHeld = false } }

  function script(name) { return decodeURIComponent(String(Qt.resolvedUrl(name)).replace(/^file:\/\//, "")) }
  function parsed(line) {
    try {
      var data = JSON.parse(line)
      return data && typeof data === "object" ? data : null
    } catch (e) { return null }
  }

  // Finished agents you have looked at: agent -> its completion then. Here, so that looking on one
  // monitor counts on all of them.
  property var agentsSeen: ({})

  // --- notifications ---
  // Omarchy gives its notification service to whole bars only, not to widgets, but keeps what is on
  // screen and what was in two files. Only who sent each one is kept here, never what it says.
  property var liveRows: null
  property var historyRows: null
  readonly property bool notificationsReady: root.liveRows !== null && root.historyRows !== null
  readonly property var notifications: root.notificationsReady ? root.liveRows.concat(root.historyRows) : []

  function senders(text) {
    var rows
    try { rows = JSON.parse(text) } catch (e) { return null }
    if (!Array.isArray(rows)) return null
    return rows.slice(0, 40).filter(function(r) { return r && r.key }).map(function(r) {
      return { key: String(r.key), app: String(r.app || ""), appIcon: String(r.appIcon || ""),
               source: String(r.source || ""), senderPid: Number(r.senderPid || 0) }
    })
  }

  FileView {
    id: liveFile
    path: root.stateHome + "/omarchy/notifications/live.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { var rows = root.senders(text()); if (rows) root.liveRows = rows }
    onLoadFailed: { root.liveRows = []; missing.start() }
  }
  FileView {
    id: historyFile
    path: root.stateHome + "/omarchy/notifications/history.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { var rows = root.senders(text()); if (rows) root.historyRows = rows }
    onLoadFailed: { root.historyRows = []; missing.start() }
  }
  // Before the first notification ever there are no files to watch.
  Timer { id: missing; interval: 30000; onTriggered: { liveFile.reload(); historyFile.reload() } }

  // omarchy-shell spacepips settings. Here, because only one can answer to the name and a bar's
  // widgets come and go.
  signal settingsAsked()
  IpcHandler {
    target: "spacepips"
    function settings(): void { root.settingsAsked() }
  }

  // --- small jobs ---
  // A custom count starts again from now (app-status.py reads the time).
  function countLookedAt(name) {
    if (!/^[a-z0-9-]{1,32}$/.test(String(name))) return
    Quickshell.execDetached({ command: ["sh", "-c", 'mkdir -p "$1" && date -u +%FT%TZ > "$1/$2-seen"', "-", root.stateHome + "/spacepips", String(name)] })
  }

  // The folder has to be there before anything can watch it.
  property bool iconsReady: false
  Process {
    running: true
    command: ["mkdir", "-p", root.iconFolder]
    onExited: root.iconsReady = true
  }
}
