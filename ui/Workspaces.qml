import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Qt.labs.folderlistmodel
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "IconRules.js" as IconRules

// Workspace indicators that show only what is actually there: workspaces with
// windows on them, filtered to the monitor this bar instance lives on, each
// labelled with its number plus an icon per open window.
//
// Everything past that default is opt-in: `showEmpty` keeps every workspace
// number on the bar whether or not it holds windows, `localWorkspaceNumbers`
// relabels per-monitor banks so each bar counts from 1, and `showScratchpad`
// adds a pill for Hyprland's special:scratchpad while something is parked in
// it.
BarWidget {
  id: root
  moduleName: "io.github.sinusas.spacepips"

  // --- settings, read from this widget's shell.json layout entry ------------
  readonly property bool perMonitor: root.setting("perMonitor", true)
  readonly property bool showEmpty: root.setting("showEmpty", false)
  readonly property bool showIcons: root.setting("showIcons", true)
  // 0 = show an icon for every window; otherwise overflow collapses to "+N".
  readonly property int maxIcons: root.setting("maxIcons", 0)
  // Collapse windows sharing a glyph into one icon with a "×N" count.
  readonly property bool groupIcons: root.setting("groupIcons", true)
  // How far `showEmpty` fills in numbers. Never hides a workspace that has
  // windows on it, whatever its id.
  readonly property int maxWorkspaceId: root.setting("maxWorkspaceId", 10)
  // Label each monitor's bank as 1..workspacesPerMonitor instead of using the
  // global Hyprland id. Display only; ids and dispatches stay global.
  readonly property bool localWorkspaceNumbers: root.setting("localWorkspaceNumbers", false)
  readonly property int workspacesPerMonitor: Math.max(1, root.setting("workspacesPerMonitor", 10))
  // Workspace ids are global by default. Turn this on to follow Omarchy's
  // per-monitor blocks instead (1-10 on the first monitor, 11-20 on the
  // next, ...): `showEmpty` fills each bar with its own monitor's block and
  // clicking an empty number creates it on that monitor.
  readonly property bool omarchyMonitorBlocks: root.setting("omarchyMonitorBlocks", false)
  // The scratchpad pill appears only while the special workspace holds
  // windows, so it costs nothing on a bar that never uses it.
  readonly property bool showScratchpad: root.setting("showScratchpad", true)
  // Workspaces without a pill of their own (say, a hidden one a helper browser runs on). A window
  // there shows at the end of the strip while it needs you or has something ready. Each entry is a
  // name, or {"name": "agent", "show": "command that brings it up"}.
  readonly property var hiddenWorkspaces: root.setting("hiddenWorkspaces", [])
  readonly property string scratchpadName: root.setting("scratchpadName", "special:scratchpad")
  readonly property string scratchpadLabel: root.setting("scratchpadLabel", "S")
  // Status dots on app icons (see "app status corners" below). herdrStatus: the agents in herdr,
  // on its window; claudeStatus: Claude Code in any other terminal, tmux included; appStatus:
  // urgent windows, unread notifications, mic, camera or screen in use, sound, and job progress.
  readonly property bool herdrStatus: root.setting("herdrStatus", true)
  readonly property bool claudeStatus: root.setting("claudeStatus", true)
  readonly property bool appStatus: root.setting("appStatus", true)
  // Unread counts, each shown on that app's window. "hey" reads its bar plugin; "github" and
  // "fizzy" ask their command-line tools (gh, fizzy) every 5 minutes, so they are off by default.
  readonly property var countApps: root.setting("countApps", ["hey"])
  // Your own: [{"name", "window": class regex, "command": [...], "minutes", "text", "launch"}],
  // described in the README.
  readonly property var customCounts: root.setting("customCounts", [])
  // Where apps and scripts leave their progress (see app-status.py).
  readonly property string jobsFolder: root.setting("jobsFolder", "~/.cache/spacepips/jobs")
  // A window whose processes keep most of a core busy for 10 s gets the working arc, except
  // these classes (browsers, terminals and games are often busy for no job of yours).
  readonly property bool busyStatus: root.setting("busyStatus", true)
  readonly property var busyIgnored: {
    var standard = root.browserClasses + "|" + root.terminalClasses + "|^(org\\.omarchy\\..*|steam|steam_app_.*|gamescope)$"
    try { return new RegExp(root.setting("busyIgnore", standard)) } catch (e) {
      console.warn("Spacepips: busyIgnore", e)
      return new RegExp(standard)
    }
  }
  readonly property string browserClasses: "^(firefox.*|org\\.mozilla\\.firefox|librewolf|floorp|waterfox.*|zen|zen-.*|app\\.zen_browser\\.zen"
    + "|chromium.*|org\\.chromium\\.Chromium|google-chrome.*|com\\.google\\.Chrome|brave-browser.*|com\\.brave\\.Browser"
    + "|microsoft-edge.*|com\\.microsoft\\.Edge|vivaldi.*|com\\.vivaldi\\.Vivaldi|opera.*|com\\.opera\\.Opera|helium.*|thorium.*"
    + "|org\\.qutebrowser\\.qutebrowser|org\\.gnome\\.Epiphany|(chrome|brave|msedge)-.*)$"
  readonly property string terminalClasses: "^(com\\.mitchellh\\.ghostty|foot|footclient|kitty|[Aa]lacritty|org\\.wezfurlong\\.wezterm"
    + "|(org\\.kde\\.)?konsole|org\\.gnome\\.(Ptyxis|Terminal|Console)|com\\.system76\\.CosmicTerm|[Xx][Tt]erm|dev\\.warp\\.Warp)$"
  // Unsaved changes ("*" or "●" in the window title): a faint ring, the lowest mark.
  readonly property bool unsavedStatus: root.setting("unsavedStatus", true)

  readonly property color fgColor: root.bar ? root.bar.barForeground : Commons.Color.foreground
  readonly property color bgColor: root.bar ? root.bar.background : Commons.Color.background
  readonly property color urgentColor: Commons.Color.urgent
  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(15)

  // --- which monitor is this bar on ----------------------------------------
  // One bar surface exists per monitor, so the widget reads its own screen off
  // the window it was instantiated into rather than off any global focus state.
  readonly property var barWindow: root.QsWindow ? root.QsWindow.window : null
  readonly property string screenName: barWindow && barWindow.screen ? String(barWindow.screen.name || "") : ""

  readonly property var hyprMonitor: {
    var _ = root.revision
    if (root.screenName === "") return null
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++) {
      if (String(monitors[i].name) === root.screenName) return monitors[i]
    }
    return null
  }

  // The workspace active *on this monitor*, which is not the same as the
  // globally focused workspace once a second monitor exists.
  readonly property int activeId: typeof root.activeKey === "number" ? root.activeKey : -1

  // The same as a pill's id: a number, or "name:<name>" for a workspace that has only a name
  // (Hyprland gives those no number).
  readonly property var activeKey: {
    var ws = root.hyprMonitor && root.hyprMonitor.activeWorkspace ? root.hyprMonitor.activeWorkspace : Hyprland.focusedWorkspace
    return ws ? root.workspaceKey(ws) : -1
  }
  function workspaceKey(workspace) {
    if (!workspace) return -1
    if (Number(workspace.id) > 0) return Number(workspace.id)
    // Quickshell can know one by its name alone for a while after it starts.
    if (/^[1-9][0-9]*$/.test(String(workspace.name || ""))) return Number(workspace.name)
    return workspace.name ? "name:" + workspace.name : -1
  }
  // How a dispatch names it.
  function workspaceTarget(key) { return typeof key === "string" ? key : String(key) }

  // Whether this monitor is the one holding keyboard focus, used to keep the
  // active pill on the other monitors visibly quieter.
  readonly property bool monitorFocused: {
    var _ = root.revision
    if (root.screenName === "" || !Hyprland.focusedMonitor) return true
    return String(Hyprland.focusedMonitor.name) === root.screenName
  }

  // --- Omarchy's per-monitor blocks (opt-in) -------------------------------
  // Omarchy can give every monitor its own block of ten global ids (1-10,
  // 11-20, 21-30, ...), recording which connector owns which block in a state
  // file (default/hypr/monitor-workspaces.lua). Only `omarchyMonitorBlocks`
  // uses it: then the id range stretches to cover every block, and an empty
  // number belongs to the monitor whose block it falls in. With it off the
  // file is ignored and ids are plain global numbers.
  readonly property int blockSize: 10
  property var blockByMonitor: ({})
  property int highestBlock: -1

  function readBlocks(text) {
    // Omarchy writes the file in place: without its last line end it is not all there yet, and
    // the next change brings the rest.
    if (!/\n$/.test(text)) return
    var next = {}
    var highest = -1
    var lines = text.split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length < 3) continue
      var block = parseInt(fields[0], 10)
      if (!(block >= 0)) continue
      if (block > highest) highest = block
      if (fields[1] !== "") next[fields[1]] = block
    }
    root.blockByMonitor = next
    root.highestBlock = highest
  }

  LimitedFile {
    // Omarchy before 4.6 kept it one folder up.
    property bool older: false
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
      + (older ? "/omarchy/monitor-workspaces" : "/omarchy/monitors/workspaces")
    onComplete: function(text) { root.readBlocks(text) }
    onMissing: { if (older) root.readBlocks("\n"); else older = true }
  }

  // With blocks on, the range never cuts a monitor's block in half: the
  // default of 10 would otherwise fill in numbers on the first monitor only.
  readonly property int effectiveMaxId: root.omarchyMonitorBlocks
    ? Math.max(root.maxWorkspaceId, (root.highestBlock + 1) * root.blockSize)
    : root.maxWorkspaceId

  // This bar's own block, or -1 when blocks are off or unassigned.
  readonly property int ownBlock: {
    if (!root.omarchyMonitorBlocks) return -1
    var block = root.blockByMonitor[root.screenName]
    return block === undefined ? -1 : block
  }

  function blockOf(id) {
    return Math.floor((id - 1) / root.blockSize)
  }

  function blockOwnerOf(id) {
    if (!root.omarchyMonitorBlocks) return ""
    var blocks = root.blockByMonitor
    var block = root.blockOf(id)
    for (var name in blocks) {
      if (blocks[name] === block) return name
    }
    return ""
  }

  // --- keeping Hyprland's view fresh ---------------------------------------
  // Quickshell does not refetch toplevels or workspaces on its own, so window
  // and workspace events have to poke it or occupancy goes stale. `revision`
  // is bumped alongside so bindings below re-evaluate on events that change
  // nothing Quickshell exposes as a property (focusedmon, urgent).
  property int revision: 0

  readonly property var windowEvents: ["openwindow", "closewindow", "movewindow", "movewindowv2", "windowtitle", "windowtitlev2", "activewindow", "activewindowv2", "urgent"]
  readonly property var workspaceEvents: ["workspace", "workspacev2", "createworkspace", "createworkspacev2", "destroyworkspace", "destroyworkspacev2", "moveworkspace", "moveworkspacev2", "changeworkspaceid", "focusedmon", "configreloaded"]
  // Toggling the scratchpad open or shut changes which monitor is showing it,
  // which only the monitors payload carries.
  readonly property var specialEvents: ["activespecial", "activespecialv2"]

  // Only changes that can affect the client icons require a new snapshot.
  // changeworkspaceid renumbers a workspace under its windows (Omarchy's
  // per-monitor blocks do this), so the snapshot's ids go stale with it.
  readonly property var clientEvents: ["changeworkspaceid", "openwindow", "closewindow", "movewindow", "movewindowv2", "windowtitle", "windowtitlev2", "configreloaded", "activespecial", "activespecialv2", "workspace", "workspacev2", "pin", "togglegroup", "moveintogroup", "moveoutofgroup"]

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event.name
      if (root.clientEvents.indexOf(name) !== -1) clientsDebounce.start()
      if (root.windowEvents.indexOf(name) !== -1) {
        Hyprland.refreshToplevels()
        root.revision++
      } else if (root.workspaceEvents.indexOf(name) !== -1) {
        Hyprland.refreshWorkspaces()
        if (name === "configreloaded" && root.rulesNeeded) root.refreshRules()
        root.revision++
      } else if (root.specialEvents.indexOf(name) !== -1) {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshMonitors()
        root.revision++
      }
    }
  }

  // --- model ---------------------------------------------------------------
  // Read authoritative clients instead of workspace.toplevels, whose cached
  // entries can outlive closed windows. Keep the last good snapshot on errors.
  property var liveClients: []
  property bool clientsPending: false
  // Until the first snapshot lands, Quickshell's own lists stand in, so the
  // bar does not start out blank. Fresh at startup, so not yet stale.
  property bool clientsLoaded: false

  function refreshClients() {
    if (clientsProc.running) {
      root.clientsPending = true
      return
    }
    clientsProc.running = true
  }

  function clientsFor(workspace) {
    if (!workspace) return []
    if (!root.clientsLoaded) return workspace.toplevels ? workspace.toplevels.values : []
    var key = root.workspaceKey(workspace)
    // Hidden group tabs are still open windows and retain their icons.
    return root.liveClients.filter(function(client) {
      return client && client.workspace && client.mapped !== false &&
        (key === -1 ? client.workspace.id === workspace.id : root.workspaceKey(client.workspace) === key)
    })
  }

  function hasWindows(workspace) {
    return root.clientsFor(workspace).length > 0
  }

  Timer {
    id: clientsDebounce
    // start() leaves an existing deadline unchanged; no polling while idle.
    interval: 100
    onTriggered: root.refreshClients()
  }

  LimitedRead {
    id: clientsProc
    read: ["hyprctl", "-j", "clients"]
    onRunningChanged: {
      if (!running && root.clientsPending) {
        root.clientsPending = false
        clientsDebounce.start()
      }
    }
    onComplete: function(text) {
      var listed
      try {
        listed = JSON.parse(text)
      } catch (e) {
        return
      }
      if (!Array.isArray(listed)) return
      root.liveClients = listed
      root.clientsLoaded = true
    }
  }

  // Hyprland reports the owning monitor as an object on the workspace and as a
  // bare name string in the raw IPC payload; either will do.
  function monitorNameOf(workspace) {
    if (!workspace) return ""
    if (workspace.monitor && workspace.monitor.name) return String(workspace.monitor.name)
    var ipc = workspace.lastIpcObject
    if (ipc && ipc.monitor) return String(ipc.monitor)
    return ""
  }

  function workspaceById(id) {
    var _ = root.revision
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (root.workspaceKey(values[i]) === id) return values[i]
    }
    return typeof id === "string" ? { id: -1, name: id.slice(5), urgent: false } : null
  }

  // --- workspace rules, only needed to place empty numbers -----------------
  // Hyprland only reports workspaces that currently exist, so `showEmpty` has
  // to synthesise the missing ids rather than filter live objects — and then
  // decide which bar each synthesised id belongs on. Rules answer that for
  // both sequential (1-5 / 6-10) and interleaved (odds / evens) layouts; live
  // occupancy still wins wherever a workspace has already been created.
  property var workspaceRules: []
  property bool rulesPending: false
  property bool rulesLoaded: false
  readonly property bool rulesNeeded: root.showEmpty && root.perMonitor

  function refreshRules() {
    if (rulesProc.running) {
      root.rulesPending = true
      return
    }
    rulesProc.running = true
  }

  onRulesNeededChanged: if (root.rulesNeeded && !root.rulesLoaded) root.refreshRules()
  Component.onCompleted: {
    root.refreshClients()
    if (root.rulesNeeded) root.refreshRules()
  }

  function ruleMonitorMatches(spec, mine, mineDesc) {
    if (!spec) return false
    var value = String(spec)
    if (value === mine) return true
    if (value.indexOf("desc:") === 0) {
      var desc = value.slice(5)
      return mineDesc !== "" && desc === mineDesc
    }
    return false
  }

  function resolveRuleMonitor(spec) {
    var _ = root.revision
    if (!spec) return ""
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++) {
      var name = String(monitors[i].name)
      var desc = ""
      var ipc = monitors[i].lastIpcObject
      if (ipc && ipc.description) desc = String(ipc.description)
      else if (monitors[i].description) desc = String(monitors[i].description)
      if (root.ruleMonitorMatches(spec, name, desc)) return name
    }
    return ""
  }

  function ruleOwnerById(maxId) {
    var rules = root.workspaceRules
    var map = {}
    for (var i = 0; i < rules.length; i++) {
      var id = rules[i].id
      if (id <= 0 || id > maxId) continue
      var name = root.resolveRuleMonitor(rules[i].monitor)
      if (name) map[id] = name
    }
    return map
  }

  LimitedRead {
    id: rulesProc
    read: ["hyprctl", "-j", "workspacerules"]
    onRunningChanged: {
      if (!running && root.rulesPending) {
        root.rulesPending = false
        root.refreshRules()
      }
    }
    onComplete: function(text) {
      var listed
      try {
        listed = JSON.parse(text || "[]")
      } catch (e) {
        return
      }
      if (!Array.isArray(listed)) return
      var parsed = []
      for (var i = 0; i < listed.length; i++) {
        var row = listed[i]
        if (!row || row.enabled === false) continue
        var id = parseInt(row.workspaceString, 10)
        if (!(id > 0)) continue
        parsed.push({ id: id, monitor: String(row.monitor || "") })
      }
      root.workspaceRules = parsed
      root.rulesLoaded = true
      root.revision++
    }
  }

  // Numeric order, except that with Omarchy blocks on a workspace visiting from
  // another monitor's block goes after this monitor's own, as on the stock bar.
  function compareIds(left, right) {
    if (root.perMonitor && root.ownBlock >= 0) {
      var leftGuest = root.blockOf(left) !== root.ownBlock ? 1 : 0
      var rightGuest = root.blockOf(right) !== root.ownBlock ? 1 : 0
      if (leftGuest !== rightGuest) return leftGuest - rightGuest
    }
    return left - right
  }

  // The pills, as ids. Ids rather than workspace objects, because a
  // synthesised empty number has no object behind it until it is focused.
  readonly property var visibleIds: {
    var _ = root.revision
    var __ = root.workspaceRules
    var ___ = root.rulesLoaded
    var ____ = root.blockByMonitor
    var mine = root.screenName
    var active = root.activeId
    var maxId = root.effectiveMaxId
    var values = Hyprland.workspaces.values

    var mineIds = []
    var occupied = []
    var owners = {}
    var known = []
    var away = []

    // Every id is considered here, however high: a workspace with windows on
    // it always gets a pill, whatever numbering the compositor uses.
    // `maxWorkspaceId` only bounds which empty numbers get filled in.
    for (var i = 0; i < values.length; i++) {
      var workspace = values[i]
      var id = root.workspaceKey(workspace)
      if (!(id > 0)) continue  // named only: namedKeys
      if (id !== active && root.hiddenName(workspace.name)) { away.push(id); continue }

      var owner = root.monitorNameOf(workspace)
      if (owner !== "" && id <= maxId) {
        owners[id] = owner
        known.push(id)
      }

      // An unknown owner is kept rather than dropped: better a stray pill
      // than a workspace that silently vanishes from every bar.
      if (root.perMonitor && mine !== "" && owner !== "" && owner !== mine) continue
      if (id <= maxId) mineIds.push(id)

      // The active workspace stays pinned even when empty, otherwise stepping
      // onto a fresh workspace leaves the bar with nothing to point at.
      if (root.hasWindows(workspace) || id === active) occupied.push(id)
    }
    known.sort(function(left, right) { return left - right })

    // Filled-in lists stop at maxId; live workspaces past it still show.
    function withLive(ids) {
      for (var k = 0; k < occupied.length; k++) {
        if (ids.indexOf(occupied[k]) === -1) ids.push(occupied[k])
      }
      ids.sort(root.compareIds)
      return ids.filter(function(shown) { return away.indexOf(shown) === -1 })
    }

    if (!root.showEmpty) return withLive([])

    if (!root.perMonitor) {
      var all = []
      for (var n = 1; n <= maxId; n++) all.push(n)
      return withLive(all)
    }

    if (mine === "") return withLive([])

    // Live-only until the first workspacerules read; [] means "not loaded"
    // and "no rules" otherwise, and fallback would flash the wrong layout.
    if (!root.rulesLoaded) {
      var pending = mineIds.slice()
      if (active > 0 && active <= maxId && pending.indexOf(active) === -1) {
        if (owners[active] === undefined || owners[active] === mine) pending.push(active)
      }
      return withLive(pending)
    }

    var ruleOwners = root.ruleOwnerById(maxId)
    var firstOwner = known.length > 0 ? owners[known[0]] : ""
    var pred = 0
    var filled = []
    for (var id2 = 1; id2 <= maxId; id2++) {
      if (owners[id2]) pred = id2
      // A workspace rule that pins the id wins, then Omarchy's per-monitor
      // block (setups that keep global ids can switch Omarchy's renumbering
      // off and pin with rules instead).
      var owner2 = owners[id2] || ruleOwners[id2] || root.blockOwnerOf(id2) || (pred > 0 ? owners[pred] : firstOwner)
      if (owner2 === mine) filled.push(id2)
    }
    if (filled.length === 0 && active > 0 && active <= maxId && (owners[active] === undefined || owners[active] === mine)) {
      filled.push(active)
    }
    return withLive(filled)
  }

  // Workspaces with a name and no number, after the numbered ones: those with windows, and the one
  // you are on. Read off the windows, which always say where they are.
  readonly property var namedKeys: {
    var _ = root.revision
    var out = []
    var active = root.activeKey
    var add = function(key) {
      if (typeof key !== "string" || key.indexOf("name:special:") === 0 || out.indexOf(key) !== -1) return
      if (key !== active && root.hiddenName(key.slice(5))) return
      out.push(key)
    }
    root.liveClients.forEach(function(c) {
      if (!c || !c.workspace || c.mapped === false) return
      var on = root.monitorNameById(c.monitor)
      if (root.perMonitor && root.screenName !== "" && on !== "" && on !== root.screenName) return
      add(root.workspaceKey(c.workspace))
    })
    add(active)
    return out.sort()
  }
  function monitorNameById(id) {
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++) if (monitors[i].id === id) return String(monitors[i].name)
    return ""
  }
  readonly property var pillKeys: root.visibleIds.concat(root.namedKeys)

  // --- scratchpad -----------------------------------------------------------
  // Hyprland keeps special:scratchpad in the workspace list for as long as it
  // holds windows, whether or not it is currently toggled open. It belongs to
  // no monitor in any lasting sense, so the pill shows up on every bar.
  readonly property var scratchpadWorkspace: {
    var _ = root.revision
    if (!root.showScratchpad) return null
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (String(values[i].name || "") === root.scratchpadName) return values[i]
    }
    return null
  }

  // By name: Hyprland no longer gives special workspaces a numeric id, so clientsFor (which
  // matches ids) finds nothing there and the pill never showed.
  readonly property var scratchpadClients: root.clientsLoaded
    ? root.liveClients.filter(function(c) { return c && c.workspace && c.workspace.name === root.scratchpadName && c.mapped !== false })
    : root.clientsFor(root.scratchpadWorkspace)
  readonly property var scratchpadParts: !root.showIcons ? []
    : root.groupIcons ? root.groupParts(root.scratchpadClients, root.maxIcons)
    : root.scratchpadClients.map(function(c) { return { text: root.iconFor(c), count: 1, clients: [c] } })
  readonly property bool scratchpadVisible: root.showScratchpad && root.scratchpadClients.length > 0

  // Open on *this* monitor, which is the only place the stash is reachable
  // from right now.
  readonly property bool scratchpadOpen: {
    var _ = root.revision
    if (!root.hyprMonitor) return false
    var ipc = root.hyprMonitor.lastIpcObject
    var special = ipc ? ipc.specialWorkspace : null
    return !!special && String(special.name || "") === root.scratchpadName
  }

  function toggleScratchpad() {
    windowMenu.open = false
    if (!root.bar) return
    var name = root.scratchpadName.indexOf("special:") === 0 ? root.scratchpadName.slice(8) : root.scratchpadName
    root.bar.run("hyprctl dispatch " + Util.shellQuote('hl.dsp.workspace.toggle_special("' + name + '")'))
  }

  // --- the icons' right-click menu --------------------------------------------
  // moveWindow: into the scratchpad it leaves the screen and the scratchpad stays as it is;
  // out of it, or from another workspace, it comes to the one you are on, in front.
  function windowDispatch(address, call) {
    return "hyprctl dispatch " + Util.shellQuote(call.replace("%w", 'window = "address:' + address + '"'))
  }
  function luaText(text) { return JSON.stringify(String(text)) }  // a workspace can be named anything
  function moveWindow(address, stash) {
    if (!root.bar || !/^0x[0-9a-fA-F]+$/.test(String(address)) || (!stash && root.activeKey === -1)) return
    var target = stash ? root.scratchpadName : root.workspaceTarget(root.activeKey)
    var line = root.windowDispatch(address, 'hl.dsp.window.move({ %w, workspace = ' + root.luaText(target) + ', follow = false })')
    if (!stash) line += " && " + root.windowDispatch(address, "hl.dsp.focus({ %w })")
    root.bar.run(line)
  }

  // Opened first: a focus alone can take the window out to the workspace in front.
  function showStashed(address) {
    var name = root.scratchpadName.replace(/^special:/, "")
    root.bar.run("hyprctl eval " + Util.shellQuote('local w = hl.get_workspace("' + root.scratchpadName + '") '
      + 'if not (w and w.visible) then hl.dispatch(hl.dsp.workspace.toggle_special("' + name + '")) end '
      + 'hl.dispatch(hl.dsp.focus({ window = "address:' + address + '" }))'))
  }

  // How to open another window of an app. Most say so themselves, with an action in their desktop
  // entry; a terminal without one opens another when it is started again; herdr's own launcher
  // only raises the window there is.
  function newWindowAction(cls) {
    if (cls === "org.omarchy.herdr")
      return { execute: function() { root.bar.run("omarchy-launch-terminal --app-id=org.omarchy.herdr herdr") } }
    return root.entryAction(cls, ["new-window", "new-empty-window", "NewWindow", "new_window", "New"])
      || (new RegExp(root.terminalClasses).test(cls) ? DesktopEntries.heuristicLookup(cls) : null)
  }
  function privateWindowAction(cls) {
    return root.entryAction(cls, ["new-private-window", "new-incognito-window", "new-inprivate-window"])
  }
  function entryAction(cls, ids) {
    var entry = DesktopEntries.heuristicLookup(cls)
    var actions = entry && entry.actions ? entry.actions : []
    for (var i = 0; i < actions.length; i++) if (ids.indexOf(actions[i].id) !== -1) return actions[i]
    return null
  }
  function appName(cls) {
    var entry = DesktopEntries.heuristicLookup(cls)
    return entry && entry.name ? String(entry.name) : cls
  }

  // What a look at the window would clear: not a blocked agent, or a mark its app keeps up.
  function clearable(client) {
    var key = root.addressKey(client.address)
    if (root.urgentWindows[key] || root.unread[key] || root.doneUnseen[key] !== undefined || root.failedUnseen[key] !== undefined) return true
    var counted = root.countFor(client)
    if (counted && counted.fresh) return true
    return root.agentsIn(client).some(function(a) { return root.agentState(a) === "ready" })
  }
  function clearMarks(client) {
    root.lookedAt(root.addressKey(client.address))
    var seen = Object.assign({}, root.agentsSeen)
    root.agentsIn(client).forEach(function(a) { if (a.status === "done") seen[a.pane] = a.completion })
    root.agentsWereSeen(seen)
  }

  // The PipeWire nodes playing (or muted) for these windows, by app: one browser's windows share them.
  function streamsOf(clients, muted) {
    var pids = clients.map(function(c) { return c.pid })
    return (root.apps.streams || []).filter(function(s) { return s.muted === muted && pids.indexOf(root.chainTarget(s.pids)) !== -1 })
      .map(function(s) { return Number(s.node) }).filter(function(node) { return node > 0 })
  }
  function playersOf(clients) {
    var keys = clients.map(function(c) { return root.addressKey(c.address) })
    return (Mpris.players ? Mpris.players.values : []).filter(function(p) {
      return p.isPlaying && p.canPause && keys.indexOf(root.playerWindow(p)) !== -1
    })
  }

  property var menuClients: []      // the icon's windows, as they were when the menu opened
  property bool menuStashed: false  // they are in the scratchpad
  property string menuExpanded: ""  // the window whose own actions are shown
  property var menuRows: []

  // Where "here" is: the workspace in front, as the strip labels it.
  function hereName() {
    if (typeof root.activeKey === "string") return root.activeKey.slice(5)
    return root.activeKey > 0 ? "workspace " + root.displayWorkspaceId(root.activeKey) : ""
  }
  onActiveKeyChanged: if (windowMenu.open) root.menuRows = root.menuModel(root.menuClients, root.menuStashed, root.menuExpanded)

  // The rows: {kind: "header" | "window" | "action" | "line", text, act, client, inner}.
  function menuModel(clients, stashed, expanded) {
    var rows = []
    var here = root.hereName()
    var act = function(text, name, client, inner) { rows.push({ kind: "action", text: text, act: name, client: client || null, inner: inner === true }) }
    var line = function() { if (rows[rows.length - 1].kind !== "line") rows.push({ kind: "line" }) }
    var moves = function(c, inner) {
      if (stashed) act(here ? "Bring here (" + here + ")" : "Bring here", "here", c, inner)
      if (stashed || !inner) act(stashed ? "Show in the scratchpad" : "Go to window", "goto", c, inner)
      if (!stashed && c.workspace && root.workspaceKey(c.workspace) !== root.activeKey) act(here ? "Bring here (" + here + ")" : "Bring here", "here", c, inner)
      if (!stashed && root.showScratchpad) act("Put in the scratchpad", "stash", c, inner)
    }
    var cls = String(clients[0].class || "")
    var oneApp = clients.every(function(c) { return String(c.class || "") === cls })
    var name = oneApp ? root.appName(cls) : ""

    if (clients.length === 1) {
      rows.push({ kind: "header", text: String(clients[0].title || name) })
      moves(clients[0], false)
    } else {
      rows.push({ kind: "header", text: stashed ? (here ? "Scratchpad · bring to " + here : "Scratchpad · click to bring here") : name || clients.length + " windows" })
      clients.forEach(function(c) {
        var open = expanded === String(c.address)
        rows.push({ kind: "window", text: String(c.title || c.class || "Untitled window"), act: stashed ? "here" : "goto", client: c, open: open })
        if (open) { moves(c, true); act("Close", "close", c, true) }
      })
    }
    line()
    if (oneApp && root.newWindowAction(cls)) act("New window", "new")
    if (oneApp && root.privateWindowAction(cls)) act("Private window", "private")
    if (clients.some(root.clearable)) act(clients.length > 1 ? "Clear pips" : "Clear pip", "clear")
    if (root.playersOf(clients).length > 0) act("Pause", "pause")
    if (root.streamsOf(clients, false).length > 0) act("Mute", "mute")
    if (root.streamsOf(clients, true).length > 0) act("Unmute", "unmute")
    if (clients.length === 1) { line(); act("Close", "close", clients[0]) }
    line()
    if (oneApp && root.isGeneric(clients[0])) act("Draw an icon for " + (name.length > 30 ? name.slice(0, 29) + "…" : name) + "…", "draw")
    act("Spacepips settings…", "settings")
    return rows
  }

  function menuAct(row) {
    var clients = root.menuClients
    windowMenu.open = false
    if (!root.bar) return
    if (row.act === "settings") { root.openSettings(null); return }
    if (row.act === "draw") { root.drawIcon(String(clients[0].class || "")); return }
    var address = row.client ? String(row.client.address) : ""
    if (row.client && !/^0x[0-9a-fA-F]+$/.test(address)) return
    if (row.act === "goto" && root.menuStashed) root.showStashed(address)
    else if (row.act === "goto") root.bar.run(root.windowDispatch(address, "hl.dsp.focus({ %w })"))
    else if (row.act === "here") root.moveWindow(address, false)
    else if (row.act === "stash") root.moveWindow(address, true)
    else if (row.act === "close") root.bar.run(root.windowDispatch(address, "hl.dsp.window.close({ %w })"))
    else if (row.act === "new") root.newWindowAction(String(clients[0].class || "")).execute()
    else if (row.act === "private") root.privateWindowAction(String(clients[0].class || "")).execute()
    else if (row.act === "clear") clients.forEach(root.clearMarks)
    else if (row.act === "pause") root.playersOf(clients).forEach(function(p) { p.pause() })
    else if (row.act === "mute" || row.act === "unmute")
      root.streamsOf(clients, row.act === "unmute").forEach(function(node) {
        Quickshell.execDetached({ command: ["wpctl", "set-mute", String(node), row.act === "mute" ? "1" : "0"] })
      })
  }

  function openWindowMenu(item, clients, stashed) {
    var listed = (clients || []).filter(function(c) { return c && c.address })
    if (listed.length === 0) return
    // The same icon again puts the menu away.
    var same = windowMenu.open && root.menuStashed === stashed && root.menuClients.length === listed.length
      && listed.every(function(c, i) { return c.address === root.menuClients[i].address })
    if (same) { windowMenu.open = false; return }
    root.menuClients = listed
    root.menuStashed = stashed
    root.expandInMenu("")
    settingsCard.open = false
    root.anchorMenus(item)
    windowMenu.open = true
  }
  // Their own anchor: the icon can be rebuilt (a title changed) while the menu is open.
  function anchorMenus(item) {
    var at = item.mapToItem(root, 0, 0)
    menuAnchor.x = at.x
    menuAnchor.y = at.y
    menuAnchor.width = item.width
    menuAnchor.height = item.height
  }
  // Whether the accent can be told from the text by its color or its brightness.
  readonly property bool accentStandsOut: {
    var a = Commons.Color.accent, b = root.fgColor
    return Math.abs(a.r - b.r) + Math.abs(a.g - b.g) + Math.abs(a.b - b.b) > 0.35
  }
  // Whether the open menu is about any of these: its icon is marked, so you can see which one it was.
  function menuIsFor(clients) {
    return windowMenu.open && (clients || []).some(function(c) {
      return c && root.menuClients.some(function(m) { return m.address === c.address })
    })
  }
  function expandInMenu(address) {
    root.menuExpanded = root.menuExpanded === address ? "" : address
    root.menuRows = root.menuModel(root.menuClients, root.menuStashed, root.menuExpanded)
  }

  // --- settings card (SettingsCard.qml) --------------------------------------
  // Opened from the right-click menus, or with: omarchy-shell spacepips settings
  function openSettings(item) {
    if (settingsCard.open && item) { settingsCard.open = false; return }
    windowMenu.open = false
    if (item) root.anchorMenus(item)
    settingsCard.open = true
  }
  // There is a bar, and so one of these, on every monitor: only the one in use opens its card.
  function openSettingsHere() { if (root.monitorFocused) root.openSettings(strip) }

  // Merged into the entry there is, because updateEntryInline replaces it whole. Set here first,
  // so a switch moves on the click and not when the shell has read its file again.
  function saveSettings(values) {
    var entry = Object.assign({}, root.settings, values, { id: root.moduleName })
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }
  function editSettingsFile() {
    root.bar.run("omarchy-launch-editor \"$HOME/.config/omarchy/shell.json\"")
  }
  function openIconsFolder() {
    var folder = Util.shellQuote(root.configFolder + "/icons")
    root.bar.run("mkdir -p " + folder + " && xdg-open " + folder)
  }

  // --- icons ---------------------------------------------------------------
  function windowClass(toplevel) {
    var ipc = toplevel ? toplevel.lastIpcObject : null
    if (ipc && ipc.class) return ipc.class
    if (toplevel && toplevel.class) return toplevel.class
    if (toplevel && toplevel.appId) return toplevel.appId
    return ""
  }

  function windowTitle(toplevel) {
    if (toplevel && toplevel.title) return toplevel.title
    var ipc = toplevel ? toplevel.lastIpcObject : null
    if (ipc && ipc.title) return ipc.title
    return ""
  }

  // An app without an icon of its own: the menu, the tooltip and the settings card offer to have one drawn.
  function isGeneric(toplevel) { return root.windowClass(toplevel) !== "" && root.iconFor(toplevel) === IconRules.fallback }

  function iconFor(toplevel) {
    var cls = root.windowClass(toplevel).toLowerCase()
    var title = root.windowTitle(toplevel).toLowerCase()
    if (!cls && !title) return IconRules.fallback
    var _ = root.iconRevision
    return root.drawnIcon(cls) || IconRules.resolve(cls, title)
  }

  // --- your own icons ---
  // ~/.config/spacepips/icons/<window class>.svg: one app's icon, drawn in the bar's color. The
  // settings card asks your coding agent for one (draw-icon.py). ~/.config/spacepips/icons.json:
  // rules looked at before the built-in ones (see the README). Both are picked up when saved.
  readonly property string configFolder: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/spacepips"
  property int iconRevision: 0
  property var drawnIcons: ({})  // file name without .svg -> "svg:<path>?<when it was saved>"
  property string logoFont: ""

  // draw-icon.py names the files the same way.
  function iconFile(cls) { return String(cls || "").toLowerCase().replace(/[^a-z0-9._-]/g, "_").slice(0, 100) }
  function drawnIcon(cls) { return root.drawnIcons[root.iconFile(cls)] || "" }

  FolderListModel {
    id: iconFolder
    // Once Service.qml has made it: the model cannot watch a folder that comes later.
    folder: root.feed && root.feed.iconsReady ? "file://" + root.configFolder + "/icons" : "file:///nonexistent"
    nameFilters: ["*.svg"]
    showDirs: false
    onStatusChanged: root.readIconFolder()
    onCountChanged: root.readIconFolder()
    onDataChanged: root.readIconFolder()
  }
  function readIconFolder() {
    if (iconFolder.status !== FolderListModel.Ready) return
    var found = {}
    // A missing folder makes the model list another one: only files that are really in ours.
    if (String(iconFolder.folder) === "file://" + root.configFolder + "/icons")
      for (var i = 0; i < iconFolder.count; i++) {
        var file = String(iconFolder.get(i, "fileName"))
        found[file.replace(/\.svg$/, "").toLowerCase()] = "svg:" + iconFolder.get(i, "filePath") + "?" + Number(iconFolder.get(i, "fileModified"))
      }
    if (JSON.stringify(found) === JSON.stringify(root.drawnIcons)) return
    root.drawnIcons = found
    root.iconRevision++
  }

  LimitedFile {
    path: root.configFolder + "/icons.json"
    limit: 256 * 1024
    onComplete: function(text) { root.readIconRules(text) }
    onMissing: root.readIconRules("{}")
  }
  function readIconRules(json) {
    var data
    try { data = JSON.parse(json) } catch (e) { console.warn("Spacepips: icons.json is not valid JSON:", e); return }
    root.logoFont = String((data && data.font) || "").replace(/['"<>&;]/g, "")
    IconRules.setCustom((data && data.rules) || [], root.configFolder + "/icons/")
    root.iconRevision++
  }

  // The user's own agent draws it, in a terminal, and is told only the app's name and class:
  // window titles can hold anything, so none goes into the prompt.
  readonly property string drawScript: decodeURIComponent(String(Qt.resolvedUrl("../scripts/draw-icon.py")).replace(/^file:\/\//, ""))
  function drawIcon(cls) {
    // The name only if a desktop entry gives it: the class is the app's own say.
    var entry = DesktopEntries.heuristicLookup(cls)
    root.bar.run("/usr/bin/python3 -I " + [root.drawScript, "start", cls, entry && entry.name ? String(entry.name) : ""].map(Util.shellQuote).join(" "))
  }
  // The apps with a window open, for the settings card: [{cls, name, drawn, generic}], those
  // without an icon first, then by name.
  function openApps() {
    var seen = {}
    root.liveClients.forEach(function(c) {
      var cls = String(c && c.class || "")
      if (cls && !seen[cls]) seen[cls] = { cls: cls, name: root.appName(cls), drawn: root.drawnIcon(cls) !== "", generic: root.isGeneric(c) }
    })
    return Object.keys(seen).map(function(cls) { return seen[cls] })
      .sort(function(a, b) {
        if (a.generic !== b.generic) return a.generic ? -1 : 1
        return a.name.toLowerCase() < b.name.toLowerCase() ? -1 : 1
      })
  }
  // Back to the standard icon; the drawing is kept beside it as <name>.svg.old.
  function undrawIcon(cls) {
    var file = Util.shellQuote(root.configFolder + "/icons/" + root.iconFile(cls) + ".svg")
    root.bar.run("mv -f " + file + " " + file + ".old")
  }

  // Logos from a font of your own ("font" in icons.json) sit at code points from U+100000. Qt
  // does not fall back to such a font by itself, so those characters name it (rich text).
  function withLogoFont(icon) {
    if (!root.logoFont) return String(icon)
    return String(icon).replace(/[\u{100000}-\u{10FFFD}]/gu,
      function(ch) { return "<span style=\"font-family:'" + root.logoFont + "'\">" + ch + "</span>" })
  }

  // The count is a small, extra-bold, lowered "×N" right after the glyph (the × pulled 1px
  // towards its number, which a monospace cell leaves far apart), so it reads as the icon's
  // badge, not as a second number beside the workspace's.
  function countText(n) {
    return "<sub><span style=\"font-weight:800\"><span style=\"letter-spacing:-1px\">×</span>" + n + "</span></sub>"
  }

  // --- app status corners ----------------------------------------------------
  // An app icon carries at most two marks, cut out of the glyph:
  //   top-right    = what it is doing: live (mic, camera or screen) > progress (a real %)
  //                  > working (an agent, a download) > sound > busy (CPU, a guess: gray)
  //   bottom-right = what it wants from you: needs you (or failed) > done or unread > unsaved
  // One mark per corner; hovering the icon lists everything, a click goes to the most
  // important. Sources: agents (herdr-agents.py, app-status.py), Hyprland's urgent hint, the
  // shell's notifications, PipeWire streams and progress files (app-status.py).
  property var countsSeen: ({})       // source -> count when one of its windows was last focused
  property var urgentWindows: ({})    // address -> true: Hyprland's urgent hint, until focused
  property var unread: ({})           // address -> notifications since the window was last focused
  property var doneUnseen: ({})       // address -> label of a job that ended while you were elsewhere
  property var failedUnseen: ({})     // address -> label of a job that failed while you were elsewhere
  property var jobsRunning: ({})      // address -> {job id: label}: jobs seen running, to notice their end
  property var jobsEnded: null        // job id -> when it ended, for those already looked at (null: none yet)
  property var jobsFrom: undefined    // the folder they are in
  property string focusedAddress: ""
  readonly property int dotSize: Math.max(6, Math.round(Style.font.body * 0.6))

  function addressKey(address) { return String(address || "").replace(/^0x/, "") }

  // The pill's icons as parts ({text, count, clients}), drawn one by one so the marks can sit
  // on each icon; clients = the windows behind the icon. Grouped windows share an icon only
  // while they want the same from you: quiet ones, then green, then amber. What they are doing
  // and unsaved changes do not split them (those come and go all day).
  function iconParts(workspace) {
    if (!root.showIcons || !workspace) return []
    var tops = root.clientsFor(workspace)
    if (!tops || tops.length === 0) return []
    var parts = []

    if (!root.groupIcons) {
      var shown = root.maxIcons > 0 ? Math.min(tops.length, root.maxIcons) : tops.length
      for (var i = 0; i < shown; i++) parts.push({ text: root.iconFor(tops[i]), count: 1, clients: [tops[i]] })
      if (tops.length > shown) parts.push({ text: "+" + (tops.length - shown), count: 1, clients: tops.slice(shown), rest: true })
      return parts
    }
    return root.groupParts(tops, root.maxIcons)
  }

  function groupParts(tops, maxIcons) {
    var parts = []
    var order = []
    var groups = {}
    var wantsOf = root.wantsByWindow || {}
    for (var k = 0; k < tops.length; k++) {
      var icon = root.iconFor(tops[k])
      // By icon, so a browser's channels or two terminals share one; but apps without an icon of
      // their own only share the stand-in.
      var group = icon === IconRules.fallback ? icon + root.windowClass(tops[k]) : icon
      if (groups[group] === undefined) {
        groups[group] = { icon: icon, quiet: [], ready: [], wait: [] }
        order.push(group)
      }
      groups[group][wantsOf[root.addressKey(tops[k].address)] || "quiet"].push(tops[k])
    }
    var shownGroups = maxIcons > 0 ? Math.min(order.length, maxIcons) : order.length
    var hidden = []  // behind "+N", which carries their pips
    for (var j = 0; j < order.length; j++) {
      ["quiet", "ready", "wait"].forEach(function(state) {
        var group = groups[order[j]][state]
        if (group.length === 0) return
        if (j < shownGroups) parts.push({ text: groups[order[j]].icon, count: group.length, clients: group })
        else hidden = hidden.concat(group)
      })
    }
    if (hidden.length > 0) parts.push({ text: "+" + hidden.length, count: 1, clients: hidden, rest: true })
    return parts
  }

  // Service.qml: one per shell, read by the widget on every monitor. It gets the settings from here.
  readonly property var sharedFeed: root.bar && root.bar.shell && typeof root.bar.shell.serviceFor === "function"
    ? root.bar.shell.serviceFor(root.moduleName) : null
  readonly property var feed: root.sharedFeed || ownFeed.item
  // Omarchy lets a plugin reach its service from the standard bar only. On another bar this widget
  // runs its own, once it is clear that the shared one is not just late.
  property bool sharedFeedLate: false
  Timer { interval: 3000; running: !root.sharedFeed; onTriggered: root.sharedFeedLate = true }
  Loader {
    id: ownFeed
    active: root.sharedFeedLate && !root.sharedFeed
    source: "Service.qml"
  }
  readonly property string feedConfig: JSON.stringify({
    apps: root.appStatus, claude: root.claudeStatus, herdr: root.herdrStatus, busy: root.busyStatus,
    jobs: root.jobsFolder, counts: root.countApps, custom: root.customCounts
  })
  // Later, in one go: a bar hands over itself first and the settings after, and what was switched
  // off must not start in between.
  readonly property string feedKey: "w" + Math.random()
  property var attachedTo: null
  onFeedChanged: Qt.callLater(root.attachToFeed)
  onFeedConfigChanged: Qt.callLater(root.attachToFeed)
  function attachToFeed() {
    if (root.attachedTo && root.attachedTo !== root.feed) root.attachedTo.detach(root.feedKey)
    root.attachedTo = root.feed
    if (root.feed) root.feed.attach(root.feedKey, root.feedConfig)
  }
  Component.onDestruction: if (root.attachedTo) root.attachedTo.detach(root.feedKey)

  readonly property var apps: root.feed ? root.feed.apps
    : ({ ok: false, live: [], sound: [], streams: [], jobs: [], agents: [], counts: {}, notifications: null })
  readonly property var herdr: root.feed ? root.feed.herdr
    : ({ ok: false, hosts: [], servers: [], workspaces: {}, agents: [], focusedPane: "" })
  onAppsChanged: { root.noticeJobs(); root.markAgentsSeen(); root.countNotifications() }
  onHerdrChanged: root.markAgentsSeen()

  readonly property var agentsSeen: root.feed ? root.feed.agentsSeen : ({})
  function agentsWereSeen(next) { if (root.feed) root.feed.agentsSeen = next }

  // Turned off: what was noted goes too, or it would sit there for good.
  onAppStatusChanged: if (!root.appStatus) {
    root.urgentWindows = ({})
    root.unread = ({})
    root.doneUnseen = ({})
    root.failedUnseen = ({})
    root.jobsRunning = ({})
    root.jobsEnded = null
    root.notificationKeys = null
  }

  // Theme colours for the marks, from the theme's colors.toml.
  property var themeColors: ({})
  LimitedFile {
    path: Commons.Color.currentThemePath + "/colors.toml"
    onComplete: function(text) {
      var found = root.readColors(text)
      if (Object.keys(found).length > 0) root.themeColors = found  // none: still being written
    }
    onMissing: root.themeColors = ({})
  }
  // As Omarchy reads the file: quoted either way or not at all, by name or by terminal number.
  function readColors(body) {
    var found = {}
    String(body || "").split("\n").forEach(function(line) {
      var m = line.match(/^\s*([A-Za-z0-9_-]+)\s*=\s*(["']?)(#[0-9A-Fa-f]{6})\2\s*(?:#.*)?$/)
      if (m) found[m[1]] = m[3]
    })
    var numbered = { red: "color1", green: "color2", yellow: "color3", blue: "color4" }
    for (var name in numbered) if (!found[name] && found[numbered[name]]) found[name] = found[numbered[name]]
    return found
  }
  readonly property color waitColor: root.themeColors.yellow || Commons.Color.accent
  readonly property color workColor: root.themeColors.blue ? root.vivid(root.themeColors.blue, 0.54) : root.fgColor
  readonly property color readyColor: root.themeColors.green ? root.vivid(root.themeColors.green, 0.38) : root.fgColor
  // Light themes' blue and green are nearly black at the size of a dot so this is the
  // theme's hue, brightened. Colors that are bright enough already stay as they are.
  function vivid(hex, lightness) {
    var c = Qt.color(hex)
    if (c.hslHue < 0 || c.hslLightness >= lightness) return c
    // Indigo still looks nearly black when small, however light by the numbers: sky blue does not.
    if (c.hslHue > 0.583 && c.hslHue < 0.75) return Qt.hsla(0.583, Math.max(c.hslSaturation, 0.8), 0.5, 1)
    return Qt.hsla(c.hslHue, Math.max(c.hslSaturation, 0.5), lightness, 1)
  }
  readonly property color liveColor: root.themeColors.red || Commons.Color.urgent

  // --- focus, urgency and notifications (per window) ---
  function withoutKey(map, key) {
    if (map[key] === undefined) return map
    var next = Object.assign({}, map)
    delete next[key]
    return next
  }

  function windowFocused(key) {
    root.focusedAddress = key
    if (key) root.lookedAt(key)
  }
  function lookedAt(key) {
    root.urgentWindows = root.withoutKey(root.urgentWindows, key)
    root.unread = root.withoutKey(root.unread, key)
    root.doneUnseen = root.withoutKey(root.doneUnseen, key)
    root.failedUnseen = root.withoutKey(root.failedUnseen, key)
    root.acknowledgeCounts(key)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var key = root.addressKey(String(event.data || "").split(",")[0])
      if (event.name === "activewindowv2") root.windowFocused(key)
      else if (event.name === "urgent" && root.appStatus && key && key !== root.focusedAddress) {
        var next = Object.assign({}, root.urgentWindows)
        next[key] = true
        root.urgentWindows = next
      } else if (event.name === "closewindow") {
        root.urgentWindows = root.withoutKey(root.urgentWindows, key)
        root.unread = root.withoutKey(root.unread, key)
        root.doneUnseen = root.withoutKey(root.doneUnseen, key)
        root.failedUnseen = root.withoutKey(root.failedUnseen, key)
        root.jobsRunning = root.withoutKey(root.jobsRunning, key)
      }
    }
  }
  onLiveClientsChanged: {
    root.markAgentsSeen()
    if (root.focusedAddress) return
    for (var i = 0; i < root.liveClients.length; i++)
      if (root.liveClients[i].focusHistoryID === 0) root.focusedAddress = root.addressKey(root.liveClients[i].address)
  }

  // Notifications: one counted per window it came from, until that window is focused.
  // Herdr's and Claude's own notifications are left to the agents' pips.
  property var notificationKeys: null  // keys already looked at (null until a baseline exists)
  readonly property var notificationSkip: ["herdr", "claude", "omarchy-action", "notify-send"]

  Connections {
    target: root.feed
    function onSettingsAsked() { root.openSettingsHere() }
  }

  // The site of a browser's app window ("chrome-app.hey.com__-Default" -> "app.hey.com"), or "".
  // Chrome and Chromium say chrome-, their relatives their own name.
  function webApp(cls) {
    var m = /^(?:chrome|brave|msedge|vivaldi|opera|helium|thorium|chromium)-([a-z0-9.-]+\.[a-z0-9]+)(?:_|$)/.exec(String(cls || "").toLowerCase())
    return m ? m[1] : ""
  }

  // Whether the program a notification or a media player names is the browser with this class:
  // "Microsoft Edge" is microsoft-edge, "Brave" is brave-browser. Not its app windows.
  readonly property var browsers: [
    [/^(mozilla )?firefox/, /^(firefox|org\.mozilla\.firefox)/],
    [/^zen($|[ -])/, /^(zen($|-)|app\.zen_browser\.zen)/],
    [/librewolf/, /librewolf/], [/floorp/, /floorp/], [/waterfox/, /waterfox/],
    [/chromium/, /^(chromium|org\.chromium\.)/],
    [/^(google[ -])?chrome/, /^(google-chrome|com\.google\.chrome)/],
    [/brave/, /^(brave-browser|com\.brave\.)/],
    [/edge/, /^(microsoft-edge|com\.microsoft\.edge)/],
    [/^vivaldi/, /^(vivaldi|com\.vivaldi\.)/], [/^opera/, /^(opera|com\.opera\.)/],
    [/^helium/, /^helium/], [/^thorium/, /^thorium/]
  ]
  function isBrowser(name, cls) {
    if (root.webApp(cls)) return false
    return root.browsers.some(function(b) { return b[0].test(name) && b[1].test(cls) })
  }

  function notificationWindow(row) {
    var app = String(row.app || "").toLowerCase()
    if (root.notificationSkip.indexOf(app) !== -1) return ""
    var icon = String(row.appIcon || "").toLowerCase()
    var source = String(row.source || "").toLowerCase().replace(/^[a-z]+:\/\//, "").replace(/[\/:].*$/, "")
    var pid = Number(row.senderPid || 0)
    var clients = root.liveClients
    var match = function(test) {
      for (var i = 0; i < clients.length; i++)
        if (clients[i] && test(clients[i], String(clients[i].class || "").toLowerCase()))
          return root.addressKey(clients[i].address)
      return ""
    }
    // A web app names its site, and is often one process with the browser: so the site first.
    var found = source ? match(function(c, cls) { return c.pid === pid && root.webApp(cls) === source })
      || match(function(c, cls) { return root.webApp(cls) === source }) : ""
    // A terminal relaying a notification names its own pid.
    if (!found && pid > 0) found = match(function(c) { return c.pid === pid })
    if (!found && icon) found = match(function(c, cls) { return cls === icon || cls.slice(-(icon.length + 1)) === "." + icon })
    // Omarchy names the app itself as the source when there is no site.
    if (!found && app.length >= 3 && (!source || source === app))
      found = match(function(c, cls) { return cls === app || cls.slice(-(app.length + 1)) === "." + app })
    if (!found && app) found = match(function(c, cls) { return root.isBrowser(app, cls) })
    return found
  }

  function countNotifications() {
    var rows = root.apps.notifications
    if (!rows) return
    var first = root.notificationKeys === null
    var known = first ? {} : root.notificationKeys
    // Kept after a row is gone: on its way from one file to the other it is in neither.
    var next = Object.keys(known).length > 500 ? {} : Object.assign({}, known)
    var counts = null
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      if (!row || !row.key) continue
      next[row.key] = true
      if (first || known[row.key] || !root.appStatus) continue
      var target = root.notificationWindow(row)
      if (!target || target === root.focusedAddress) continue
      if (!counts) counts = Object.assign({}, root.unread)
      counts[target] = (counts[target] || 0) + 1
    }
    root.notificationKeys = next
    if (counts) root.unread = counts
  }

  // --- streams and jobs (app-status.py) ---
  // A chain goes to the first process in it that owns a window (the windows sharing that
  // pid, e.g. one browser's several windows). A process in a herdr pane descends from the
  // herdr server, not from the herdr window: it goes to the herdr window.
  function chainTarget(chain) {
    var byPid = root.windowsByPid
    var servers = root.herdr.servers || []
    for (var i = 0; i < (chain || []).length; i++) {
      if (byPid[chain[i]]) return chain[i]
      if (servers.indexOf(chain[i]) !== -1) return root.herdrWindowPid
    }
    return 0
  }
  readonly property var windowsByPid: {
    var map = {}
    for (var i = 0; i < root.liveClients.length; i++) {
      var c = root.liveClients[i]
      if (!c || !c.pid) continue
      map[c.pid] = (map[c.pid] || 0) + 1
    }
    return map
  }
  readonly property int herdrWindowPid: {
    var hosts = root.herdr.hosts || []
    for (var i = 0; i < root.liveClients.length; i++)
      if (root.liveClients[i] && hosts.indexOf(root.liveClients[i].pid) !== -1) return root.liveClients[i].pid
    return 0
  }
  readonly property var streamPids: {
    var live = {}, sound = {}
    var data = root.apps
    for (var i = 0; i < (data.live || []).length; i++) {
      var lp = root.chainTarget(data.live[i].pids)
      if (!lp) continue
      var what = (live[lp] || []).concat(data.live[i].what || [])
      live[lp] = what.filter(function(w, at) { return what.indexOf(w) === at }).sort()
    }
    for (var j = 0; j < (data.sound || []).length; j++) {
      var sp = root.chainTarget(data.sound[j])
      // A process behind several windows (a browser's) cannot say which one plays;
      // its media players can (mediaWindows).
      if (sp && root.windowsByPid[sp] === 1) sound[sp] = true
    }
    return { live: live, sound: sound }
  }

  // Media players (MPRIS) say playing or paused, and a browser's say which page: a video in
  // a web app marks that web app. Paused wins over a stream still open after the pause.
  function playerWindow(player) {
    var meta = player.metadata || {}
    var url = String(meta["xesam:url"] || "")
    var host = (url.match(/^https?:\/\/([^\/:?#]+)/) || [])[1] || ""
    var clients = root.liveClients
    var pick = function(test) {
      var found = []
      for (var i = 0; i < clients.length; i++)
        if (clients[i] && test(String(clients[i].class || "").toLowerCase(), clients[i])) found.push(clients[i])
      if (found.length === 1) return root.addressKey(found[0].address)
      var title = String(player.trackTitle || "")
      if (title.length >= 3)
        for (var k = 0; k < found.length; k++)
          if (String(found[k].title || "").indexOf(title) !== -1) return root.addressKey(found[k].address)
      return ""
    }
    host = host.toLowerCase()
    if (host) {
      var web = pick(function(cls) { return root.webApp(cls).replace(/^www\./, "") === host.replace(/^www\./, "") })
      if (web) return web
    }
    var names = [String(player.desktopEntry || ""), String(player.identity || "")]
      .map(function(n) { return n.toLowerCase().replace(/\.desktop$/, "") }).filter(function(n) { return n.length >= 2 })
    for (var n = 0; n < names.length; n++) {
      var name = names[n]
      var w = pick(function(cls) {
        return cls === name || cls.indexOf(name + "-") === 0 || cls.slice(-(name.length + 1)) === "." + name
          || root.isBrowser(name, cls)
      })
      if (w) return w
    }
    return ""
  }
  readonly property var mediaWindows: {
    var _ = root.liveClients
    var out = {}
    if (!root.appStatus) return out
    var players = Mpris.players ? Mpris.players.values : []
    for (var i = 0; i < players.length; i++) {
      var key = root.playerWindow(players[i])
      if (!key) continue
      if (players[i].isPlaying) out[key] = "playing"
      else if (!out[key]) out[key] = "paused"
    }
    return out
  }

  // Jobs (progress files, downloads, the dock broadcast, busy windows) on one window. A dock
  // broadcast names its app's desktop entry too, for when its sender owns no window.
  function jobsFor(client) {
    var out = []
    var jobs = root.apps.jobs || []
    var cls = String(client.class || "").toLowerCase()
    for (var i = 0; i < jobs.length; i++) {
      var j = jobs[i]
      if (j.kind === "busy" && (!root.busyStatus || root.busyIgnored.test(String(client.class || "")))) continue
      // A file can name its window by class and title (a writer with no window of its own).
      if (j.windowClass || j.windowTitle) {
        if (root.windowMatches(j, client)) out.push(j)
        continue
      }
      var target = root.chainTarget(j.pids)
      var desk = String(j.desktop || "").toLowerCase()
      if (target === client.pid && j.kind === "download" && root.downloadWindow(client.pid) !== client) continue
      if (target === client.pid || (!target && desk && (cls === desk || cls.slice(-(desk.length + 1)) === "." + desk)))
        out.push(j)
    }
    return out
  }

  // A browser and its web apps can be one process, which does not say whose a download is. One of
  // its windows gets it: the browser window you are in, else the first that is no web app.
  function downloadWindow(pid) {
    var own = root.liveClients.filter(function(c) { return c && c.pid === pid })
    var plain = own.filter(function(c) { return root.webApp(c.class) === "" })
    if (plain.length === 0) plain = own
    return plain.filter(function(c) { return root.addressKey(c.address) === root.focusedAddress })[0] || plain[0]
  }

  function windowMatches(job, client) {
    try {
      if (job.windowClass && !new RegExp(job.windowClass).test(String(client.class || ""))) return false
      if (job.windowTitle && !new RegExp(job.windowTitle).test(String(client.title || ""))) return false
    } catch (e) {
      return false
    }
    return true
  }

  // Counts from apps' own sources: green while a count is above what it was when one of
  // that app's windows was last focused.
  readonly property var countSources: {
    var out = {}
    var site = function(host) { return function(cls) { return root.webApp(cls) === host } }
    var builtIn = {
      hey: function(cls) { return cls === "org.omarchy.hey" || root.webApp(cls) === "app.hey.com" },
      github: site("github.com"), fizzy: site("app.fizzy.do")
    }
    root.countApps.forEach(function(name) { if (builtIn[name]) out[name] = builtIn[name] })
    root.customCounts.forEach(function(c) {
      if (!c || !/^[a-z0-9-]{1,32}$/.test(String(c.name || "")) || !c.window) return
      try {
        var re = new RegExp(c.window)
        out[c.name] = function(cls) { return re.test(cls) }
      } catch (e) { console.warn("Spacepips: customCounts", c.name, e) }
    })
    return out
  }
  function customCount(name) {
    return root.customCounts.filter(function(c) { return c && c.name === name })[0] || null
  }
  readonly property var currentCounts: root.apps.counts || ({})
  function countFor(client) {
    var cls = String(client.class || "")
    for (var src in root.countSources) {
      if (!root.countSources[src](cls)) continue
      var n = Number(root.currentCounts[src] || 0)
      var seen = Number(root.countsSeen[src] || 0)
      return { source: src, count: n, fresh: n > 0 && n > seen }
    }
    return null
  }
  function acknowledgeCounts(key) {
    for (var i = 0; i < root.liveClients.length; i++) {
      var c = root.liveClients[i]
      if (!c || root.addressKey(c.address) !== key) continue
      var info = root.countFor(c)
      if (!info) return
      var next = Object.assign({}, root.countsSeen)
      next[info.source] = info.count
      root.countsSeen = next
      root.countLookedAt(info.source)
      return
    }
  }
  // A custom count starts again from here (app-status.py reads the time).
  function countLookedAt(name) {
    if (root.feed && root.customCount(name)) root.feed.countLookedAt(name)
  }
  function countLine(info) {
    var custom = root.customCount(info.source)
    return custom && custom.text ? info.count + " " + custom.text : info.count + " unread (" + info.source + ")"
  }
  // A count that dropped (read elsewhere) lowers the mark too.
  onCurrentCountsChanged: {
    var next = null
    for (var src in root.countsSeen)
      if (Number(root.currentCounts[src] || 0) < root.countsSeen[src]) {
        if (!next) next = Object.assign({}, root.countsSeen)
        next[src] = Number(root.currentCounts[src] || 0)
      }
    if (next) root.countsSeen = next
  }

  // Unsaved changes, read off the title the way most apps mark them.
  readonly property var unsavedPattern: /^\*|\*$|\*\s+[-–—|:]|\s[-–—]\s.*\*\s|●|\(\*\)|\[modified\]|\(modified\)/i
  function unsaved(client) {
    if (!root.unsavedStatus || !client) return false
    if (root.busyIgnored.test(String(client.class || ""))) return false  // browsers, terminals
    return root.unsavedPattern.test(String(client.title || ""))
  }

  // A job that was running on a window and now says done leaves a green mark there until the
  // window is focused, one that says failed an amber one. A job that just disappears was
  // cancelled: no mark. (None either when it ended in front of you, or was only a busy spell.)
  function noticeJobs() {
    if (!root.apps.ok || !root.appStatus) return
    // Another folder: what ended there before is not news.
    if (root.apps.folder !== root.jobsFrom) {
      root.jobsFrom = root.apps.folder
      root.jobsRunning = ({})
      root.jobsEnded = null
    }
    var byId = {}
    var all = root.apps.jobs || []
    for (var a = 0; a < all.length; a++) byId[all[a].id] = all[a]
    var running = {}
    var done = null, failed = null
    var mark = function(key, job, label) {
      if (job.state === "done") {
        if (!done) done = Object.assign({}, root.doneUnseen)
        done[key] = job.doneLabel || label
      } else if (job.state === "failed") {
        if (!failed) failed = Object.assign({}, root.failedUnseen)
        failed[key] = job.label || label
      }
    }
    // One that began and ended between two looks was never seen running: it is new by its time.
    var ended = {}, fresh = {}
    all.forEach(function(job) {
      if (job.at === undefined) return
      ended[job.id] = job.at
      if (root.jobsEnded && root.jobsEnded[job.id] !== job.at) fresh[job.id] = true
    })
    for (var i = 0; i < root.liveClients.length; i++) {
      var c = root.liveClients[i]
      if (!c) continue
      var key = root.addressKey(c.address)
      var jobs = root.jobsFor(c)
      for (var j = 0; j < jobs.length; j++) {
        if (fresh[jobs[j].id] && key !== root.focusedAddress) mark(key, jobs[j], "Finished")
        if (jobs[j].state !== "running" || jobs[j].kind === "busy" || jobs[j].live) continue
        if (!running[key]) running[key] = {}
        running[key][jobs[j].id] = jobs[j].doneLabel || jobs[j].label || "Finished"
      }
      var before = root.jobsRunning[key] || {}
      for (var id in before) {
        var now = byId[id]
        if (!now || key === root.focusedAddress) continue
        mark(key, now, before[id])
      }
    }
    root.jobsRunning = running
    root.jobsEnded = ended
    if (done) root.doneUnseen = done
    if (failed) root.failedUnseen = failed
  }

  // --- agents (per window) ---
  // The herdr workspace a window shows, read off its title ("host: Work"), or "".
  function herdrWorkspaceOf(title) {
    var labels = root.herdr.workspaces || {}
    var t = String(title || "")
    for (var id in labels) {
      var label = String(labels[id])
      if (label !== "" && (t === label || t.slice(-(label.length + 2)) === ": " + label)) return id
    }
    return ""
  }

  // Every herdr window's title -> the herdr workspaces some window names.
  readonly property var herdrNamedWorkspaces: {
    var _ = root.liveClients
    var hosts = root.herdr.hosts || []
    var named = {}
    for (var i = 0; i < root.liveClients.length; i++) {
      var c = root.liveClients[i]
      if (!c || hosts.indexOf(c.pid) === -1) continue
      var ws = root.herdrWorkspaceOf(c.title)
      if (ws) named[ws] = true
    }
    return named
  }

  // Several herdr windows: an agent goes to the window whose title names its herdr
  // workspace ("host: Work"), else to all of them.
  function agentsIn(client) { return root.herdrAgentsIn(client).concat(root.claudeIn(client)) }
  function herdrAgentsIn(client) {
    if (!root.herdrStatus || !client || (root.herdr.hosts || []).indexOf(client.pid) === -1) return []
    var shown = root.herdrWorkspaceOf(client.title)
    var named = root.herdrNamedWorkspaces
    return (root.herdr.agents || []).filter(function(a) {
      return named[a.ws] ? a.ws === shown : true
    })
  }

  // Claude Code in an ordinary terminal or tmux (inside herdr, herdr's own list has it). Several
  // windows of one process (Ghostty, a foot server): the one titled after the session.
  function claudeIn(client) {
    if (!client) return []
    var servers = root.herdrStatus && root.herdr.ok ? root.herdr.servers || [] : []
    return (root.apps.agents || []).filter(function(a) {
      if (a.pids.some(function(p) { return servers.indexOf(p) !== -1 })) return false
      if (root.chainTarget(a.pids) !== client.pid) return false
      return root.windowsByPid[client.pid] === 1 || (a.title !== "" && String(client.title || "").indexOf(a.title) !== -1)
    })
  }

  function agentState(agent) {
    if (agent.status === "blocked") return "wait"
    if (agent.status === "working") return "work"
    if (agent.status === "done") {
      var seen = root.agentsSeen[agent.pane]
      if (seen !== undefined && seen >= agent.completion) return ""
      return "ready"
    }
    return ""
  }

  // A finished agent counts as seen once its window is the one in front of you and shows it: in
  // herdr its pane is the focused one; elsewhere the terminal's title is not another session's.
  function markAgentsSeen() {
    if (!root.monitorFocused) return
    for (var i = 0; i < root.liveClients.length; i++) {
      var c = root.liveClients[i]
      if (!c || root.addressKey(c.address) !== root.focusedAddress) continue
      var title = String(c.title || "")
      var other = /^[✳⠂⠐◐◑]/.test(title)
      var next = null
      root.agentsIn(c).forEach(function(a) {
        if (a.status !== "done" || root.agentsSeen[a.pane] === a.completion) return
        var shown = a.pids ? !other || !a.title || title.indexOf(a.title) !== -1 : a.pane === root.herdr.focusedPane
        if (!shown) return
        if (!next) next = Object.assign({}, root.agentsSeen)
        next[a.pane] = a.completion
      })
      if (next) root.agentsWereSeen(next)
      return
    }
  }
  onFocusedAddressChanged: root.markAgentsSeen()
  onMonitorFocusedChanged: root.markAgentsSeen()

  // --- the two corners for one icon (its windows together) ---
  // doing: live > progress > work > sound > busy; wants: wait > ready > unsaved.
  readonly property var doingRank: ({ live: 0, progress: 1, work: 2, sound: 3, busy: 4 })
  readonly property var wantsRank: ({ wait: 0, ready: 1, unsaved: 2 })

  function marksFor(clients) {
    var _ = [root.herdr, root.agentsSeen, root.apps, root.urgentWindows, root.unread, root.doneUnseen,
             root.failedUnseen, root.mediaWindows, root.currentCounts, root.countsSeen]
    var doing = null, wants = null
    var lines = []
    var progress = -1
    var target = null   // {kind: "agent", pane, address} or {kind: "window", address}
    var targetRank = 99
    var take = function(kind, rank, t) { if (rank < targetRank) { targetRank = rank; target = t } }
    var setDoing = function(kind) { if (!doing || root.doingRank[kind] < root.doingRank[doing]) doing = kind }
    var setWants = function(kind) { if (!wants || root.wantsRank[kind] < root.wantsRank[wants]) wants = kind }

    for (var i = 0; i < (clients || []).length; i++) {
      var c = clients[i]
      if (!c) continue
      var key = root.addressKey(c.address)
      var win = { kind: "window", address: c.address }
      var name = clients.length > 1 ? " · " + String(c.title || c.class || "").slice(0, 40) : ""

      if (root.urgentWindows[key]) { setWants("wait"); lines.push("Needs you" + name); take("wait", 0, win) }

      var agents = root.agentsIn(c)
      for (var k = 0; k < agents.length; k++) {
        var st = root.agentState(agents[k])
        var who = (agents[k].agent || "agent") + (agents[k].title ? " · " + agents[k].title : "")
        var at = agents[k].pids ? win : { kind: "agent", pane: agents[k].pane, address: c.address }
        if (st === "wait") { setWants("wait"); lines.push("Needs you · " + who); take("wait", 0, at) }
        else if (st === "work") { setDoing("work"); lines.push("Working · " + who); take("work", 4, at) }
        else if (st === "ready") { setWants("ready"); lines.push("Finished · " + who); take("ready", 1, at) }
      }
      var idle = agents.length - agents.filter(function(a) { return root.agentState(a) !== "" }).length
      if (idle > 0) lines.push(idle + " idle agent" + (idle === 1 ? "" : "s"))

      if (root.streamPids.live[c.pid]) { setDoing("live"); lines.push("Live: " + (root.streamPids.live[c.pid].join(", ") || "recording") + name); take("live", 2, win) }

      var jobs = root.appStatus ? root.jobsFor(c) : []
      for (var j = 0; j < jobs.length; j++) {
        var job = jobs[j]
        if (job.urgent) { setWants("wait"); lines.push("Needs you" + name); take("wait", 0, win) }
        if (job.count > 0) { setWants("ready"); lines.push(job.count + " new" + name); take("ready", 1, win) }
        if (job.wants === "wait" || job.wants === "ready") {
          setWants(job.wants)
          take(job.wants, job.wants === "wait" ? 0 : 1, win)
        }
        if (job.live && job.state === "running") {
          setDoing("live")
          lines.push((job.label || "Live") + name)
          take("live", 2, win)
          continue
        }
        if (job.state !== "running") {
          if (job.wants && job.label) lines.push(job.label + name)
          continue
        }
        if (job.fraction === null || job.fraction === undefined) {
          setDoing(job.kind === "busy" ? "busy" : "work")
          lines.push((job.label || "Working") + name)
          take("work", job.kind === "busy" ? 7 : 4, win)
        } else {
          setDoing("progress")
          progress = progress < 0 ? job.fraction : Math.min(progress, job.fraction)
          lines.push(Math.round(job.fraction * 100) + "% · " + (job.label || job.app || "Working") + name)
          take("progress", 3, win)
        }
      }
      if (root.failedUnseen[key] !== undefined) { setWants("wait"); lines.push("Failed · " + root.failedUnseen[key] + name); take("wait", 0, win) }
      if (root.doneUnseen[key] !== undefined) { setWants("ready"); lines.push("Done · " + root.doneUnseen[key] + name); take("ready", 1, win) }
      var count = root.unread[key] || 0
      if (count > 0) { setWants("ready"); lines.push(count + " unread" + name); take("ready", 1, win) }
      var counted = root.appStatus ? root.countFor(c) : null
      if (counted && counted.count > 0) {
        if (counted.fresh) { setWants("ready"); take("ready", 1, win) }
        lines.push(root.countLine(counted) + name)
      }
      var media = root.mediaWindows[key]
      // A player says "playing" when it is muted too.
      var muted = root.streamsOf([c], true).length > 0
      var silent = muted && root.streamsOf([c], false).length === 0
      if (!silent && (media === "playing" || (root.streamPids.sound[c.pid] && media !== "paused"))) {
        setDoing("sound"); lines.push("Playing sound" + name); take("sound", 5, win)
      }
      if (muted && lines.indexOf("Muted") === -1) lines.push("Muted")
      if (root.unsaved(c)) { setWants("unsaved"); lines.push("Unsaved changes" + name); take("unsaved", 6, win) }
    }
    return { doing: doing || "", wants: wants || "", progress: progress, lines: lines, target: target }
  }

  // Which windows want you, as text so that it only changes when an answer does: the icons
  // are split by it, and rebuilding them restarts their animations and drops the hover.
  readonly property string wantsText: {
    var out = {}
    for (var i = 0; i < root.liveClients.length; i++) {
      var c = root.liveClients[i]
      if (!c) continue
      var wants = root.marksFor([c]).wants
      if (wants === "wait" || wants === "ready") out[root.addressKey(c.address)] = wants
    }
    return JSON.stringify(out)
  }
  readonly property var wantsByWindow: JSON.parse(root.wantsText)

  // Windows on hiddenWorkspaces that want you; empty nearly always, and then nothing is drawn.
  function hiddenEntry(client) { return root.hiddenName(client && client.workspace ? client.workspace.name : "") }
  function hiddenName(workspaceName) {
    var name = String(workspaceName || "")
    var entries = root.hiddenWorkspaces || []
    for (var i = 0; i < entries.length; i++)
      if (name !== "" && (entries[i] === name || (entries[i] && entries[i].name === name))) return entries[i]
    return null
  }
  function hiddenWanting() {
    var wants = root.wantsByWindow || {}
    return root.liveClients.filter(function(c) {
      if (!root.hiddenEntry(c)) return false
      var key = root.addressKey(c.address)
      return wants[key] !== undefined && key !== root.focusedAddress
    })
  }
  // A custom count with a "launch" app shows here too while something is new and no window of
  // that app is open; a click starts the app.
  function closedApps() {
    if (!root.appStatus) return []
    var out = []
    root.customCounts.forEach(function(custom) {
      var matches = custom && root.countSources[custom.name]
      if (!matches || !custom.launch) return
      var count = Number(root.currentCounts[custom.name] || 0)
      if (count <= Number(root.countsSeen[custom.name] || 0)) return
      if (root.liveClients.some(function(c) { return c && matches(String(c.class || "")) })) return
      out.push({ text: root.iconFor({ class: String(custom.launchClass || custom.name), title: "" }), count: 1, clients: [],
                 launch: String(custom.launch), source: custom.name,
                 marks: { doing: "", wants: "ready", progress: -1, lines: [root.countLine({ source: custom.name, count: count })], target: null } })
    })
    return out
  }
  readonly property var hiddenParts: root.showIcons ? root.groupParts(root.hiddenWanting(), 0).concat(root.closedApps()) : []

  function openClosedApp(part) {
    if (!root.bar) return
    root.countsSeen = Object.assign({}, root.countsSeen, { [part.source]: Number(root.currentCounts[part.source] || 0) })
    root.countLookedAt(part.source)
    root.bar.run("gtk-launch " + Util.shellQuote(part.launch))
  }

  function showHidden(client, marks) {
    if (!root.bar || !client) return
    var entry = root.hiddenEntry(client)
    if (entry && entry.show) root.bar.run(String(entry.show))
    else root.activateMarks(root.workspaceKey(client.workspace), marks)
  }

  function activateMarks(workspaceId, marks) {
    windowMenu.open = false
    var t = marks ? marks.target : null
    if (!t) { root.focusWorkspace(workspaceId); return }
    if (/^0x[0-9a-fA-F]+$/.test(String(t.address)))
      root.bar.run("hyprctl dispatch " + Util.shellQuote('hl.dsp.focus({ window = "address:' + t.address + '" })'))
    else root.focusWorkspace(workspaceId)
    if (t.kind === "agent" && /^[A-Za-z0-9:_-]{1,64}$/.test(String(t.pane)))
      Quickshell.execDetached({ command: ["herdr", "agent", "focus", String(t.pane)] })
  }

  // One mark: wait (amber, pulsing), ready (green), work (blue turning arc),
  // live (red), progress (blue pie filling to `fraction`), sound (three level bars).
  // With app icons off, a workspace's number (and the scratchpad's label) carries the pips.
  component PipsWithoutIcons: Item {
    id: pair
    property var clients: []
    readonly property var marks: root.marksFor(pair.clients)
    visible: pair.marks.doing !== "" || pair.marks.wants !== ""
    implicitWidth: root.dotSize
    implicitHeight: 2 * root.dotSize + 1
    StatusDot {
      visible: status !== ""
      status: pair.marks.doing
      fraction: pair.marks.progress
    }
    StatusDot {
      y: root.dotSize + 1
      visible: status !== ""
      status: pair.marks.wants
    }
  }

  component StatusDot: Item {
    id: dot
    property string status: ""
    property real fraction: 0
    readonly property color tint: dot.status === "wait" ? root.waitColor
      : dot.status === "live" ? root.liveColor
      : (dot.status === "work" || dot.status === "progress") ? root.workColor
      : (dot.status === "sound" || dot.status === "unsaved" || dot.status === "busy") ? root.fgColor : root.readyColor
    // A wait that has been ignored for 30 s pings less often.
    property bool settled: false
    onStatusChanged: { dot.settled = false; settleTimer.restart() }
    Timer { id: settleTimer; interval: 30000; running: dot.status === "wait"; onTriggered: dot.settled = true }

    width: root.dotSize
    height: root.dotSize

    Rectangle {
      anchors.fill: parent
      visible: dot.status === "wait" || dot.status === "ready" || dot.status === "live"
      radius: width / 2
      antialiasing: true
      color: dot.tint
    }

    Rectangle {
      id: ping
      anchors.centerIn: parent
      width: parent.width
      height: width
      radius: width / 2
      visible: dot.status === "wait"
      color: "transparent"
      border.width: 1.5
      border.color: dot.tint
      opacity: 0
      SequentialAnimation {
        running: ping.visible && !Style.reduceMotion
        loops: Animation.Infinite
        ParallelAnimation {
          ScaleAnimator { target: ping; from: 0.8; to: 1.9; duration: 1200; easing.type: Easing.OutQuart }
          OpacityAnimator { target: ping; from: 0.75; to: 0; duration: 1200; easing.type: Easing.OutQuad }
        }
        PauseAnimation { duration: dot.settled ? 8800 : 1300 }
      }
    }

    // Unsaved: a faint hollow ring, the quietest mark.
    Rectangle {
      anchors.fill: parent
      visible: dot.status === "unsaved"
      radius: width / 2
      antialiasing: true
      color: "transparent"
      border.width: 1.25
      border.color: Qt.rgba(dot.tint.r, dot.tint.g, dot.tint.b, 0.55)
    }

    // Working and progress: a faint full track; working turns an arc on it, progress fills.
    // Busy (the CPU, not a job that said so) is working's arc in gray.
    Rectangle {
      anchors.fill: parent
      visible: dot.status === "work" || dot.status === "busy" || dot.status === "progress"
      radius: width / 2
      antialiasing: true
      color: "transparent"
      border.width: 1.5
      border.color: Qt.rgba(dot.tint.r, dot.tint.g, dot.tint.b, dot.status === "busy" ? 0.2 : 0.35)
    }
    Shape {
      id: spinner
      anchors.fill: parent
      visible: dot.status === "work" || dot.status === "busy"
      opacity: dot.status === "busy" ? 0.55 : 1
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeColor: dot.tint
        strokeWidth: 1.75
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        PathAngleArc {
          centerX: spinner.width / 2
          centerY: spinner.height / 2
          radiusX: (spinner.width - 1.75) / 2
          radiusY: (spinner.height - 1.75) / 2
          startAngle: -90
          sweepAngle: 130
        }
      }
      RotationAnimator on rotation {
        from: 0
        to: 360
        duration: 1600
        loops: Animation.Infinite
        running: spinner.visible && !Style.reduceMotion
        onRunningChanged: if (!running) spinner.rotation = 0
      }
    }
    Shape {
      id: pie
      anchors.fill: parent
      visible: dot.status === "progress"
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeColor: "transparent"
        fillColor: dot.tint
        startX: pie.width / 2
        startY: pie.height / 2
        PathAngleArc {
          centerX: pie.width / 2
          centerY: pie.height / 2
          radiusX: pie.width / 2
          radiusY: pie.height / 2
          startAngle: -90
          sweepAngle: 360 * Math.max(0.04, Math.min(1, dot.fraction))
          moveToStart: false
        }
        PathLine { x: pie.width / 2; y: pie.height / 2 }
      }
    }

    // Sound: three level bars standing on the mark's baseline, gently moving.
    Row {
      id: levels
      visible: dot.status === "sound"
      anchors.bottom: parent.bottom
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Math.max(1, Math.round(dot.width * 0.12))
      Repeater {
        model: [0.55, 1.0, 0.7]
        Rectangle {
          required property var modelData
          required property int index
          width: Math.max(1.5, dot.width * 0.22)
          height: dot.height * modelData
          anchors.bottom: parent ? parent.bottom : undefined
          color: dot.tint
          SequentialAnimation on height {
            running: levels.visible && !Style.reduceMotion
            loops: Animation.Infinite
            NumberAnimation { to: dot.height * (0.35 + 0.15 * index); duration: 420 + 90 * index; easing.type: Easing.InOutSine }
            NumberAnimation { to: dot.height * modelData; duration: 420 + 90 * index; easing.type: Easing.InOutSine }
          }
        }
      }
    }
  }

  // Side by side, or one below the other on a bar at the side of the screen.
  component Line: Grid {
    // Not a large number of columns: Grid adds the spacing of one more than there are items.
    rows: root.vertical ? -1 : 1
    columns: root.vertical ? 1 : -1
    horizontalItemAlignment: Grid.AlignHCenter
    verticalItemAlignment: Grid.AlignVCenter
  }

  // One app icon with its marks and ×N count: a part from iconParts / groupParts.
  component IconCell: Item {
    id: iconCell
    property var part: ({ text: "", count: 1, clients: [] })
    property color ink: root.fgColor
    property real dim: 1  // of the icon and its count; its pips keep their color
    signal listedHovered(bool over)
    signal activated(var marks)
    signal menuRequested()
    readonly property var marks: iconCell.part.marks || root.marksFor(iconCell.part.clients)
    readonly property bool badged: iconCell.marks.doing !== "" || iconCell.marks.wants !== ""
    readonly property bool listed: iconCell.marks.lines.length > 0
    readonly property bool generic: !iconCell.part.rest && iconCell.part.text === IconRules.fallback
      && root.isGeneric((iconCell.part.clients || [])[0])
    // Both marks are centred on the icon's right edge: one near the top, one
    // near the bottom; half a mark sticks out past it. The ×N count is its own
    // Text after the marks, so they neither cover it nor cut into it.
    // "+N" is digits, which must stay whole: beside it, not on it.
    readonly property real dotX: iconCell.part.rest ? glyph.contentWidth + 1 : glyph.contentWidth - root.dotSize / 2
    readonly property real topY: Math.round(root.dotSize * 0.1)
    readonly property real bottomY: glyph.contentHeight - root.dotSize - Math.round(root.dotSize * 0.15)

    readonly property real markRoom: iconCell.badged ? iconCell.dotX + root.dotSize - glyph.contentWidth : 0
    readonly property real countX: glyph.implicitWidth + (iconCell.badged ? iconCell.markRoom + 1 : 0)

    // On a bar at the side the count goes under the icon: there is no room beside it.
    implicitWidth: root.vertical ? glyph.implicitWidth
      : count.visible ? iconCell.countX + count.implicitWidth : glyph.implicitWidth + iconCell.markRoom
    implicitHeight: glyph.implicitHeight + (root.vertical && count.visible ? Math.round(count.implicitHeight * 0.55) : 0)

    // An icon of your own is an SVG: the glyph then only lends it its size.
    readonly property string svg: String(iconCell.part.text).indexOf("svg:") === 0
      ? String(iconCell.part.text).slice(4).replace(/\?\d+$/, "") : ""

    // The icon whose menu is open: in the accent color, like the menu's border. In a theme whose
    // accent looks like its text, a shade behind the icon instead.
    readonly property bool chosen: !iconCell.part.rest && root.menuIsFor(iconCell.part.clients)
    readonly property color tint: iconCell.chosen && root.accentStandsOut ? Commons.Color.accent : iconCell.ink
    readonly property real strength: iconCell.chosen ? 1 : iconCell.dim

    Rectangle {
      visible: iconCell.chosen && !root.accentStandsOut
      anchors.fill: parent
      anchors.leftMargin: -Style.spaceReal(4)
      anchors.rightMargin: anchors.leftMargin
      anchors.topMargin: -Style.spaceReal(2)
      anchors.bottomMargin: anchors.topMargin
      radius: Style.spaceReal(6)
      color: Util.alpha(iconCell.ink, 0.25)
    }

    Text {
      id: glyph
      visible: iconCell.svg === ""
      opacity: iconCell.strength
      text: iconCell.svg !== "" ? IconRules.fallback : root.withLogoFont(iconCell.part.text)
      color: iconCell.tint
      textFormat: Text.RichText
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: root.vertical ? Style.font.icon : Style.font.body
      // The marks are cut out of the glyph (with a gap around them), so whatever
      // is behind the pill shows through instead of a ring painted to match it.
      layer.enabled: iconCell.badged
      layer.effect: MultiEffect {
        maskEnabled: true
        maskInverted: true
        maskSource: cutout
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
      }
    }

    Loader {
      active: iconCell.svg !== ""
      opacity: iconCell.strength
      width: glyph.width
      height: glyph.height
      sourceComponent: Item {
        Image {
          anchors.centerIn: parent
          width: Math.min(parent.width, glyph.font.pixelSize * 1.15)
          height: width
          source: "file://" + iconCell.svg.split("/").map(encodeURIComponent).join("/")
          sourceSize: Qt.size(96, 96)
          fillMode: Image.PreserveAspectFit
          mipmap: true
          cache: false  // it may be redrawn under the same name
        }
        // Any color in the file becomes the bar's; only the shape counts.
        layer.enabled: true
        layer.effect: MultiEffect {
          brightness: 1
          colorization: 1
          colorizationColor: iconCell.tint
          maskEnabled: iconCell.badged
          maskInverted: true
          maskSource: cutout
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1.0
        }
      }
    }

    Text {
      id: count
      visible: iconCell.part.count > 1
      opacity: iconCell.strength
      x: root.vertical ? (glyph.implicitWidth - implicitWidth) / 2 : iconCell.countX
      y: glyph.baselineOffset - baselineOffset + (root.vertical ? Math.round(implicitHeight * 0.55) : 0)
      text: root.countText(iconCell.part.count)
      color: glyph.color
      textFormat: Text.RichText
      font: glyph.font
    }

    Item {
      id: cutout
      width: glyph.width
      height: glyph.height
      visible: false
      layer.enabled: true
      Repeater {
        model: [
          { on: iconCell.marks.doing !== "", y: iconCell.topY },
          { on: iconCell.marks.wants !== "", y: iconCell.bottomY }
        ]
        Rectangle {
          required property var modelData
          readonly property real gap: 1.5
          visible: modelData.on
          x: iconCell.dotX - gap
          y: modelData.y - gap
          width: root.dotSize + 2 * gap
          height: width
          radius: width / 2
          antialiasing: true
          color: "black"
        }
      }
    }

    StatusDot {
      visible: iconCell.marks.doing !== ""
      x: iconCell.dotX
      y: iconCell.topY
      status: iconCell.marks.doing
      fraction: iconCell.marks.progress
    }

    StatusDot {
      visible: iconCell.marks.wants !== ""
      x: iconCell.dotX
      y: iconCell.bottomY
      status: iconCell.marks.wants
    }

    MouseArea {
      id: marksArea
      // Without marks only the right click is the icon's; the rest goes to the pill under it.
      acceptedButtons: iconCell.listed ? Qt.LeftButton | Qt.RightButton : Qt.RightButton
      anchors.fill: parent
      hoverEnabled: iconCell.listed || iconCell.generic
      cursorShape: Qt.PointingHandCursor
      // The bar's own tooltip, not PanelToolTip: a ToolTip lives inside
      // the bar's thin window and gets squashed into it.
      readonly property bool tooltipHovered: containsMouse
      readonly property string tipText: iconCell.listed ? iconCell.marks.lines.join("\n")
        : iconCell.generic ? "No icon for this app yet\nRight-click to have your agent draw one" : ""
      function syncTip() {
        if (!root.bar) return
        if (tooltipHovered) root.bar.showTooltip(marksArea, tipText)
        else root.bar.hideTooltip(marksArea)
      }
      onContainsMouseChanged: iconCell.listedHovered(containsMouse)
      // Not above: the bar looks at tooltipHovered, which is still the old one there.
      onTooltipHoveredChanged: syncTip()
      onTipTextChanged: if (tooltipHovered) syncTip()
      Component.onDestruction: if (root && root.bar) root.bar.hideTooltip(marksArea)
      onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) iconCell.menuRequested()
        else iconCell.activated(iconCell.marks)
      }
    }
  }

  // Global ids are what Hyprland dispatches on; the label is the only thing
  // local numbering touches.
  function displayWorkspaceId(id) {
    if (typeof id === "string") return id.slice(5, 5 + (root.vertical ? 2 : 12))
    return root.localWorkspaceNumbers ? ((id - 1) % root.workspacesPerMonitor) + 1 : id
  }

  function focusWorkspace(id) {
    windowMenu.open = false
    var workspace = root.workspaceById(id)
    if (workspace && typeof id !== "string") {
      workspace.activate()
      return
    }
    // A synthesised empty number has nothing to activate, so it goes out as a
    // dispatch, which creates the workspace the same way a keybind would.
    if (!root.bar) return
    // Within this monitor's Omarchy block, go through Omarchy's own focus so
    // the workspace is created on this monitor rather than the focused one.
    if (root.ownBlock >= 0 && root.blockOf(id) === root.ownBlock) {
      var slot = (id - 1) % root.blockSize + 1
      root.bar.run("hyprctl dispatch " + Util.shellQuote('o.workspaces.focus(' + slot + ', "' + root.screenName + '")'))
      return
    }
    root.bar.run("hyprctl dispatch " + Util.shellQuote('hl.dsp.focus({ workspace = ' + root.luaText(root.workspaceTarget(id)) + ' })'))
  }

  // --- layout --------------------------------------------------------------
  implicitWidth: root.vertical ? root.barSize : strip.implicitWidth + root.trailingGap
  implicitHeight: strip.implicitHeight + (root.vertical ? Style.spaceReal(8) : 0)

  Item { id: menuAnchor }

  SettingsCard {
    id: settingsCard
    widget: root
    anchorItem: menuAnchor
    bar: root.bar
  }

  PopupCard {
    id: windowMenu
    anchorItem: menuAnchor
    bar: root.bar
    padding: Style.space(8)
    contentWidth: windowMenu.fittedContentWidth(Style.space(300))
    contentHeight: windowMenu.fittedContentHeight(windowMenuColumn.implicitHeight, Style.space(420))

    Item {
      focus: true
      Keys.onEscapePressed: windowMenu.open = false
    }

    Flickable {
      anchors.fill: parent
      contentHeight: windowMenuColumn.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds

    Column {
      id: windowMenuColumn
      width: parent.width

      Repeater {
        model: root.menuRows

        Loader {
          id: menuRow
          required property var modelData
          width: windowMenuColumn.width
          sourceComponent: modelData.kind === "header" ? menuHeader : modelData.kind === "line" ? menuLine : menuItem

          Component {
            id: menuHeader
            Text {
              leftPadding: Style.spacing.controlPaddingX
              rightPadding: Style.spacing.controlPaddingX
              bottomPadding: Style.space(4)
              text: menuRow.modelData.text
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: Qt.alpha(Commons.Color.popups.text, 0.65)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }
          Component {
            id: menuLine
            Item {
              implicitHeight: Style.space(9)
              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: Qt.alpha(Commons.Color.popups.text, 0.18)
              }
            }
          }
          Component {
            id: menuItem
            Item {
              id: menuEntry
              readonly property bool isWindow: menuRow.modelData.kind === "window"
              readonly property real indent: menuRow.modelData.inner ? Style.space(18) : 0
              implicitHeight: entryRow.height

              PopupMenuRow {
                id: entryRow
                x: menuEntry.indent
                width: menuEntry.width - menuEntry.indent - (menuEntry.isWindow ? Style.space(30) : 0)
                clip: true
                text: {
                  var full = menuRow.modelData.text
                  var most = menuEntry.isWindow ? 33 : 38
                  return full.length > most ? full.slice(0, most - 1) + "…" : full
                }
                onTriggered: root.menuAct(menuRow.modelData)
              }
              // A window's own actions open under it.
              Rectangle {
                visible: menuEntry.isWindow
                anchors.right: parent.right
                width: Style.space(28)
                height: entryRow.height
                radius: Style.cornerRadius
                color: moreMouse.containsMouse ? Style.hoverFill : "transparent"
                Text {
                  anchors.centerIn: parent
                  text: "›"
                  rotation: menuRow.modelData.open ? 90 : 0
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }
                MouseArea {
                  id: moreMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.expandInMenu(String(menuRow.modelData.client.address))
                }
              }
            }
          }
        }
      }
    }
    }
  }

  Item {
    id: strip
    anchors.left: parent.left
    anchors.right: root.vertical ? parent.right : undefined
    anchors.top: parent.top
    anchors.bottom: root.vertical ? undefined : parent.bottom
    anchors.topMargin: Style.spaceReal(4)
    anchors.bottomMargin: root.vertical ? 0 : Style.spaceReal(4)
    implicitWidth: grid.implicitWidth + Style.spaceReal(8)
    implicitHeight: grid.implicitHeight + Style.spaceReal(8)

    GridLayout {
      id: grid
      anchors.left: parent.left
      anchors.leftMargin: Style.spaceReal(4)
      anchors.right: parent.right
      anchors.rightMargin: Style.spaceReal(4)
      anchors.verticalCenter: parent.verticalCenter
      columns: root.vertical ? 1 : Math.max(1, root.pillKeys.length + (root.scratchpadVisible ? 1 : 0) + (root.hiddenParts.length > 0 ? 1 : 0))
      columnSpacing: root.vertical ? 0 : Style.spaceReal(4)
      rowSpacing: root.vertical ? Style.spaceReal(4) : 0

      Repeater {
        model: root.pillKeys

        Rectangle {
          id: pill
          required property var modelData

          readonly property var workspaceId: pill.modelData
          readonly property var workspace: root.workspaceById(pill.workspaceId)
          readonly property bool active: pill.workspaceId === root.activeKey
          // A window that asks for attention has an amber pip. The pill itself takes a color only when
          // pips are turned off, and nothing else would say so.
          readonly property bool urgent: !root.appStatus && pill.workspace !== null && pill.workspace.urgent === true
          // Dimmed while you are elsewhere, but never the pips: those are what to look at.
          readonly property real dim: pill.active ? 1 : 0.7
          property bool hovered: false
          property bool dotsHovered: false

          radius: Style.spaceReal(8)
          color: pill.urgent ? root.urgentColor
            : pill.active ? Util.alpha(root.fgColor, root.monitorFocused ? 0.22 : 0.10)
            : (pill.hovered || pill.dotsHovered) ? Util.alpha(root.fgColor, 0.15)
            : "transparent"

          Layout.alignment: Qt.AlignVCenter
          Layout.fillHeight: true
          Layout.fillWidth: root.vertical
          implicitWidth: root.vertical ? (root.barSize - Style.spaceReal(8)) : content.implicitWidth + Style.spaceReal(16)
          implicitHeight: root.vertical ? content.implicitHeight + Style.spaceReal(10) : root.barSize - Style.spaceReal(8)

          Line {
            id: content
            anchors.centerIn: parent
            spacing: Style.spaceReal(3)

            Text {
              text: String(root.displayWorkspaceId(pill.workspaceId))
              color: pill.urgent ? root.bgColor : root.fgColor
              opacity: pill.dim
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: root.vertical ? Style.font.icon : Style.font.body
            }

            PipsWithoutIcons { clients: root.showIcons ? [] : root.clientsFor(pill.workspace) }

            // One cell per icon, so each can carry its own dots (see "app status corners").
            // Hovering an icon with dots lists everything; a click goes to the most important.
            Line {
              id: iconRow
              readonly property var parts: {
                var _ = root.liveClients
                return root.iconParts(pill.workspace)
              }
              visible: parts.length > 0
              spacing: root.vertical ? Style.spaceReal(3) : spaceMetrics.advanceWidth

              TextMetrics {
                id: spaceMetrics
                text: " "
                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                font.pixelSize: root.vertical ? Style.font.icon : Style.font.body
              }

              Repeater {
                model: iconRow.parts

                IconCell {
                  id: windowIcon
                  required property var modelData
                  part: modelData
                  ink: pill.urgent ? root.bgColor : root.fgColor
                  dim: pill.dim
                  onListedHovered: (over) => pill.dotsHovered = over
                  onActivated: (marks) => root.activateMarks(pill.workspaceId, marks)
                  onMenuRequested: if (!modelData.rest) root.openWindowMenu(windowIcon, modelData.clients, false)
                }
              }
            }
          }

          MouseArea {
            z: -1
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: pill.hovered = true
            onExited: pill.hovered = false
            onClicked: (mouse) => {
              if (mouse.button === Qt.RightButton) root.openSettings(pill)
              else root.focusWorkspace(pill.workspaceId)
            }
          }
        }
      }

      // The scratchpad sits after the numbers, as the place windows go when
      // they are not on any of them.
      Rectangle {
        id: scratchpad
        visible: root.scratchpadVisible
        property bool hovered: false

        radius: Style.spaceReal(8)
        color: scratchpad.hovered ? Util.alpha(root.fgColor, 0.15)
          : root.scratchpadOpen ? Util.alpha(root.fgColor, root.monitorFocused ? 0.22 : 0.10)
          : "transparent"
        readonly property real dim: root.scratchpadOpen ? 1 : 0.7

        Layout.alignment: Qt.AlignVCenter
        Layout.fillHeight: true
        Layout.fillWidth: root.vertical
        implicitWidth: !scratchpad.visible ? 0
          : root.vertical ? (root.barSize - Style.spaceReal(8))
          : scratchpadContent.implicitWidth + Style.spaceReal(16)
        implicitHeight: root.vertical ? scratchpadContent.implicitHeight + Style.spaceReal(10) : root.barSize - Style.spaceReal(8)

        Line {
          id: scratchpadContent
          anchors.centerIn: parent
          spacing: Style.spaceReal(3)

          Text {
            text: root.scratchpadLabel
            visible: text !== ""
            color: root.fgColor
            opacity: scratchpad.dim
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: root.vertical ? Style.font.icon : Style.font.body
          }

          PipsWithoutIcons { clients: root.showIcons ? [] : root.scratchpadClients }

          Repeater {
            model: root.scratchpadParts

            IconCell {
              id: stashedIcon
              required property var modelData
              part: modelData
              dim: scratchpad.dim
              onListedHovered: (over) => scratchpad.hovered = over
              onActivated: root.toggleScratchpad()
              onMenuRequested: root.openWindowMenu(stashedIcon, modelData.clients, true)
            }
          }
        }

        MouseArea {
          z: -1
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: scratchpad.hovered = true
          onExited: scratchpad.hovered = false
          onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton) root.openWindowMenu(scratchpad, root.scratchpadClients, true)
            else root.toggleScratchpad()
          }
        }
      }

      // Hidden windows that want you (hiddenWanting), after everything else.
      Rectangle {
        id: hiddenPill
        visible: root.hiddenParts.length > 0
        property bool hovered: false

        radius: Style.spaceReal(8)
        color: hiddenPill.hovered ? Util.alpha(root.fgColor, 0.15) : "transparent"

        Layout.alignment: Qt.AlignVCenter
        Layout.fillHeight: true
        Layout.fillWidth: root.vertical
        implicitWidth: !hiddenPill.visible ? 0
          : root.vertical ? (root.barSize - Style.spaceReal(8))
          : hiddenRow.implicitWidth + Style.spaceReal(16)
        implicitHeight: root.vertical ? hiddenRow.implicitHeight + Style.spaceReal(10) : root.barSize - Style.spaceReal(8)

        Line {
          id: hiddenRow
          anchors.centerIn: parent
          spacing: Style.spaceReal(7)

          Repeater {
            model: root.hiddenParts

            IconCell {
              required property var modelData
              part: modelData
              onListedHovered: (over) => hiddenPill.hovered = over
              onActivated: (marks) => modelData.launch ? root.openClosedApp(modelData) : root.showHidden(modelData.clients[0], marks)
            }
          }
        }
      }
    }
  }
}
