import QtQuick
import Quickshell
import Quickshell.Io

// What the bars show, gathered once per shell: there is a widget on every monitor, and they all
// read this. The shell gives settings to widgets only, so they pass them on (attach). A bar that
// cannot reach a plugin's service gets one of these of its own (Workspaces.qml, ownFeed).
Item {
  id: root

  property var shell: null
  property string config: ""

  // The widgets there are. Without any there is nothing to gather for; but a bar takes its widgets
  // down for a moment when its layout changes, so not at once.
  property var widgets: ({})
  function attach(key, config) {
    root.widgets[key] = true
    unused.stop()
    root.config = config
  }
  function detach(key) {
    delete root.widgets[key]
    if (Object.keys(root.widgets).length === 0) unused.restart()
  }
  Timer { id: unused; interval: 3000; onTriggered: root.config = "" }

  readonly property var options: {
    try { return JSON.parse(root.config) } catch (e) { return null }
  }
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"
  readonly property string iconFolder: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/spacepips/icons"

  // --- app-status.py: Claude Code, streams, jobs, downloads, counts ---
  readonly property var noApps: ({ ok: false, live: [], sound: [], streams: [], jobs: [], agents: [], counts: {}, notifications: null })
  property var apps: root.noApps
  readonly property bool appsWanted: !!root.options && (root.options.apps === true || root.options.claude === true)
  readonly property string appsConfig: {
    if (!root.options) return ""
    var on = Object.assign({}, root.options, { herdr: undefined })
    return JSON.stringify(on.apps === true ? on : Object.assign(on, { counts: undefined, custom: undefined }))
  }
  // Held: kept off for a moment before it starts again. Nothing else may set `running`, which
  // would undo the binding and with it the settings' switches.
  property bool appsHeld: false
  property string appsGiven: ""  // the settings the running one has
  onAppsConfigChanged: {
    root.apps = root.stillWanted(root.apps)
    // Not when it is only just starting: it has been given nothing yet, and will get these.
    if (root.appsGiven !== "" && root.appsGiven !== root.appsConfig) { appsRestart.interval = 100; root.appsHeld = true }
  }
  // Without what was switched off, whether or not its helper has noticed yet.
  function stillWanted(data) {
    var on = root.options || {}
    if (on.apps === true && on.claude === true) return data
    if (on.apps === true) return Object.assign({}, data, { agents: [] })
    return on.claude === true ? Object.assign({}, root.noApps, { ok: data.ok, agents: data.agents }) : root.noApps
  }

  Process {
    id: appsProc
    command: ["/usr/bin/python3", "-I", root.script("app-status.py")]
    running: root.appsWanted && !root.appsHeld
    stdinEnabled: true
    // Not as an argument, which every program can read: a custom count can hold something private.
    onStarted: { root.appsGiven = root.appsConfig; write(root.appsConfig + "\n") }
    stdout: SplitParser {
      onRead: function(line) {
        var data = root.parsed(line)
        if (data) root.apps = root.stillWanted(Object.assign({}, root.noApps, data))
      }
    }
    onExited: {
      root.appsGiven = ""
      if (!root.appsWanted) appsRestart.interval = 100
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
  onHerdrWantedChanged: if (!root.herdrWanted) root.herdr = root.noHerdr

  Process {
    id: herdrProc
    command: ["/usr/bin/python3", "-I", root.script("herdr-agents.py")]
    running: root.herdrWanted && !root.herdrHeld
    stdinEnabled: true
    stdout: SplitParser {
      onRead: function(line) {
        var data = root.parsed(line)
        if (data) root.herdr = data.ok && root.herdrWanted ? data : root.noHerdr
      }
    }
    onExited: {
      if (!root.herdrWanted) herdrRestart.interval = 100
      root.herdrHeld = true
      herdrRestart.restart()
    }
  }
  Timer { id: herdrRestart; interval: 5000; onTriggered: { interval = 5000; root.herdrHeld = false } }

  function script(name) { return decodeURIComponent(String(Qt.resolvedUrl("../scripts/" + name)).replace(/^file:\/\//, "")) }
  function parsed(line) {
    try {
      var data = JSON.parse(line)
      return data && typeof data === "object" ? data : null
    } catch (e) { return null }
  }

  // Finished agents you have looked at: agent -> its completion then. Here, so that looking on one
  // monitor counts on all of them.
  property var agentsSeen: ({})

  // omarchy-shell spacepips settings. Here, because only one can answer to the name and a bar's
  // widgets come and go.
  signal settingsAsked()
  IpcHandler {
    enabled: root.shell !== null  // not a widget's own (ownFeed)
    target: "spacepips"
    function settings(): string {
      root.settingsAsked()
      return Object.keys(root.widgets).length > 0 ? "" : "No Spacepips that can be reached from here. Right-click a workspace number instead."
    }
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
