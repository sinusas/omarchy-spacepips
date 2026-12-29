# Spacepips

Your workspaces in the Omarchy bar, with small pips on the app icons that say what is
working, what is finished, and what is waiting for you.

![Workspaces with app icons and pips: an agent works, then needs you, then is finished](preview.gif)

Built on [Decent Workspaces](https://github.com/TheTrueFerret/omarchy-decent-workspaces)
by TheTrueFerret. If you want the workspace list without the pips and menus, use that one.

## What the pips mean

| Pip | Means |
| --- | --- |
| **Amber** dot | Needs you: an agent waits for an answer, a job failed, an app asks for attention |
| **Green** dot | Finished, or unread, and you have not looked yet |
| **Blue** ring that turns | Working, no telling how long |
| **Blue** pie that fills | Working, and this far along |
| **Red** dot | Recording: microphone, camera, screen or computer audio |
| Small bars | Playing sound |
| Gray arc | Busy (a guess, from processor use) |
| Faint ring | Unsaved changes |

The top right corner is what an app is doing, the bottom right is what it wants from you. Hover an icon
to read what its pips are about; click it to go to the most important one. Looking at a window clears its
green pip.

Windows of one app share an icon with a count (`×3`), but a window that needs you or has finished
gets its own, so you can see that it is one of the three.

## What it notices

- **Coding agents.** Claude Code in any terminal, inside tmux too, and every agent that
  [herdr](https://github.com/herdrdev/herdr) knows. Other agents get a pip when they ring the terminal bell or send
  a desktop notification.
- **Downloads** in Firefox, Chrome, Chromium, Brave, Edge, Vivaldi, Opera, Zen and their relatives.
- **Unread notifications**, on the web app, browser or terminal they came from.
- **Sound, microphone, camera and screen sharing**, through PipeWire.
- **Progress** from apps that show it on a dock (darktable, for example), and from
  [your own scripts](#progress-from-your-scripts).
- **Unread counts** from HEY, GitHub, Fizzy or [any command](#counts-from-any-command).

It works out which window a program belongs to by climbing its parent processes, so it needs no
settings for your browser or terminal. One limit: when one program has several windows, it can only
tell them apart by their titles, so a notification may land on the wrong one. zellij sessions are not
followed.

## The menu and the settings

<table>
<tr><th>Right-click an app icon</th><th>Right-click a workspace number</th></tr>
<tr>
<td valign="top"><img src="docs/menu.png" width="430" alt="The menu of Firefox with two windows: bring one here, put it in the scratchpad, close it, open a new or private window"></td>
<td valign="top"><img src="docs/settings.png" width="290" alt="The settings card, with switches for pips, unread counts, icons and workspaces"></td>
</tr>
</table>

The menu goes to a window, brings it to the workspace you are on, puts it in the scratchpad, opens
another, clears its pips, pauses or mutes it, or closes it. Only what applies is listed, and the icon it
belongs to is outlined while it is open. The scratchpad's `S` pill has the same menu.

A change on the settings card applies right away. To open it from a key binding: `omarchy-shell spacepips settings`
(on Omarchy's own bar; on a replacement bar, right-click).

It takes its colors from your Omarchy theme, light or dark. The pictures use Tokyo Night and made-up windows.

## Install

```bash
omarchy plugin add https://github.com/sinusas/omarchy-spacepips.git --enable
```

Spacepips takes the place of Omarchy's own workspace list. That one comes back, in the same spot, when you
turn Spacepips off or remove it.

It needs Omarchy with shell plugin support and its default Nerd Font. `python3` and `pw-dump`, which it uses,
come with Omarchy. Only if you turn those counts on: `gh` for GitHub, `fizzy` for Fizzy.

## Remove

```bash
omarchy plugin remove io.github.sinusas.spacepips
```

Your icons stay in `~/.config/spacepips`; delete that folder if
you don't want them.

## What it reads and runs

Everything stays on your computer, except the counts you turn on yourself and what you ask your agent
to draw.

- Two small Python programs run while the bar does. They read the process list, PipeWire, progress
  that apps send over D-Bus, the names of unfinished files in your download folder, and the jobs folder.
- From Omarchy's notification files (`~/.local/state/omarchy/notifications`) it keeps who sent each
  one, never what it says.
- New email is a number it asks HEY's bar plugin for. GitHub and Fizzy counts come from `gh` and `fizzy`.
- For Claude Code they read `~/.claude/sessions` and the title of each open session from its
  transcript. Turn it off with `claudeStatus`.
- "Draw an icon for …" and "Draw an app's icon…" start your agent with a fixed text, which goes to that agent's AI service like
  anything else you ask it. It holds the app's name, its window class and the paths of the icon and of
  this plugin (so your user name too), never a window's title. The whole text is in [`draw-icon.py`](scripts/draw-icon.py).
  Omarchy starts most agents so that they act without asking first. If you have not chosen one, the text goes
  on your clipboard and Omarchy's agents panel opens.
- It writes to `~/.config/spacepips`, `~/.cache/spacepips` and `~/.local/state/spacepips`, and the settings
  card saves to the widget's entry in `~/.config/omarchy/shell.json`. `job.py` removes its own old files from
  the jobs folder; nothing else there is touched.

## More

<details id="your-own-icons">
<summary><b>Your own icons</b></summary>

Spacepips knows several hundred apps. One it does not know gets a generic window icon: right-click it and
pick **Draw an icon for …**, and your coding agent (the one Omarchy uses) draws one. **Draw an app's icon…**
on the settings card does the same for any open app, those without an icon first. The agent opens in a
terminal, so you can tell it what to change. The bar shows the icon as soon as it is saved, in your theme's
color. **Use standard** on the settings card goes back.

You can also put a file there yourself: `~/.config/spacepips/icons/<window class>.svg`, in lower
case. Only its shape counts. To see the classes of your open windows:

```bash
hyprctl clients -j | jq -r '.[] | "\(.class)\t\(.title)"'
```

For rules that match many windows, write `~/.config/spacepips/icons.json`. The first match wins, and
these come before the built-in ones. `match` is a regular expression for the window class (for
browsers and terminals, the title as well); `icon` is a Nerd Font character, or `svg` a file in the
`icons` folder:

```json
{
  "rules": [
    { "match": "^blender$", "icon": "󰂫" },
    { "match": "^maya", "svg": "maya.svg" }
  ]
}
```

App names and logos belong to their owners. Spacepips itself only uses the icons in Nerd Fonts.

</details>

<details id="progress-from-your-scripts">
<summary><b>Progress from your scripts</b></summary>

`scripts/job.py` in the plugin folder shows a job on the window it runs in:

```bash
alias pip-run='python3 ~/.config/omarchy/plugins/io.github.sinusas.spacepips/scripts/job.py run'
pip-run "Build" -- make
```

Blue while it runs, green when it is done, amber if it failed. `job.py --help` lists the rest, such as
`set render 0.4 "Frame 40/100"` for a real percentage. A program can also write the file itself; the
format is at the top of [`app-status.py`](scripts/app-status.py).

</details>

<details id="counts-from-any-command">
<summary><b>Counts from any command</b></summary>

A green pip when a command's number is above zero and you have not looked at that app since:

```json
"customCounts": [{
  "name": "tickets",
  "window": "^chrome-tickets\\.example\\.com_",
  "command": ["my-tickets", "--since", "{since}"],
  "minutes": 10,
  "text": "new tickets",
  "launch": "tickets"
}]
```

`window` is a regular expression for the window class. The command prints a number, or JSON with a
`count`; `{since}` becomes the time you last looked, in UTC. With `launch` (a desktop entry's name) the
app's icon also shows up on its own while something is new and the app is closed; a click opens it.
`launchClass` picks that icon, by window class.

Other programs can see a command while it runs, so keep passwords and keys out of it.

</details>

<details id="all-settings">
<summary><b>All settings</b></summary>

Everything on the card, and a few things that need typing, can also be set on the widget's entry in
`~/.config/omarchy/shell.json`, or with `omarchy bar set io.github.sinusas.spacepips <key> <value> --json`:

| Key | Default | Meaning |
| --- | --- | --- |
| `groupIcons` | `true` | Show each app once, with a count. |
| `maxIcons` | `0` | Most icons per workspace; the rest become `+N`. `0` shows them all. |
| `showIcons` | `true` | App icons beside the number. |
| `perMonitor` | `true` | Only the workspaces of the monitor the bar is on. |
| `showEmpty` | `false` | Keep every number up to `maxWorkspaceId` on the bar, used or not. |
| `maxWorkspaceId` | `10` | How far `showEmpty` goes. A workspace with windows always shows. |
| `showScratchpad` | `true` | A pill for the scratchpad while it holds windows. |
| `scratchpadName`, `scratchpadLabel` | `special:scratchpad`, `S` | Which special workspace that is, and its text (`""` for icons only). |
| `appStatus` | `true` | Pips for everything except agents. |
| `claudeStatus`, `herdrStatus` | `true` | Pips for Claude Code, and for the agents in herdr. |
| `busyStatus`, `busyIgnore` | `true`, browsers and terminals | The gray arc, and the window classes (a regular expression) it leaves alone. |
| `unsavedStatus` | `true` | The ring for unsaved changes. |
| `countApps` | `["hey"]` | Unread counts to show: `hey` (needs a HEY plugin), `github`, `fizzy`. |
| `customCounts` | `[]` | [Counts from any command](#counts-from-any-command). |
| `hiddenWorkspaces` | `[]` | Workspaces that stay off the bar until a window there wants you, or you go there: a name, or `{"name": "agent", "show": "command that brings it up"}`. |
| `jobsFolder` | `~/.cache/spacepips/jobs` | Where [scripts](#progress-from-your-scripts) leave their progress. |
| `localWorkspaceNumbers`, `workspacesPerMonitor`, `omarchyMonitorBlocks` | `false`, `10`, `false` | Numbering with several monitors, below. |

The workspace you are on is shaded. With `appStatus` off there are no amber pips for windows that ask for
attention, so their whole workspace takes your theme's urgent color instead.

</details>

<details id="several-monitors">
<summary><b>Empty workspaces, several monitors and their numbers</b></summary>

#### Keeping every workspace on the bar

`showEmpty: true` pins all of `1..maxWorkspaceId` so the pills never move under
the pointer. Hyprland only reports workspaces that exist, so the missing numbers
are synthesised, and with `perMonitor: true` each one lands on a bar by asking,
in order: where that workspace lives right now, what your Hyprland workspace
rules say, then the nearest live workspace below it — sequential banks (`1-5` /
`6-10`) and interleaved ones (odds / evens) both work. Clicking an empty number
creates it, the same as a keybind would.

#### Global ids, and Omarchy's per-monitor workspaces

Workspace ids are global by default: each bar shows the workspaces that live on
its monitor, under their real Hyprland id, wherever they came from. Nothing
depends on how they are numbered, so a workspace with windows on it can't go
missing from the bar.

Omarchy can instead give each monitor its own block of ten ids (the first
monitor 1-10, the next 11-20, and so on), renumbering workspaces into the block
of the monitor they sit on. The default handles that too: the pills simply read
`22`, `23`. To have the widget follow those blocks, so that `showEmpty` fills
each bar with its own monitor's block and every bar counts from 1, turn on:

```bash
omarchy bar set io.github.sinusas.spacepips omarchyMonitorBlocks true --json
omarchy bar set io.github.sinusas.spacepips localWorkspaceNumbers true --json
```

To keep global workspaces when Omarchy renumbers them, switch the renumbering
off in `~/.config/hypr/hyprland.lua`, after `require("default.hypr.omarchy")`.
It reaches into Omarchy's internals, so a later Omarchy update may change it:

```lua
o.workspaces.reconcile = function() end
```

#### Local numbers per monitor

Hyprland workspace ids are global. If your setup pins fixed banks such as
`1-10`, `11-20` and `21-30`, the widget can show every bank as `1-10`:

```bash
omarchy bar set io.github.sinusas.spacepips localWorkspaceNumbers true --json
omarchy bar set io.github.sinusas.spacepips workspacesPerMonitor 10 --json
omarchy bar set io.github.sinusas.spacepips maxWorkspaceId 20 --json
```

Labels only — pinning the banks stays your Hyprland config's job.

</details>

## Development

```bash
node --test tests/*.test.cjs          # the widget's logic
python3 -m unittest discover tests    # the helpers
omarchy plugin validate .
omarchy-restart-shell                 # the bar only picks up changes after a restart
```

## Credits

By Kevin Sinusas, with Claude as co-author. The workspace list is
[Decent Workspaces](https://github.com/TheTrueFerret/omarchy-decent-workspaces) by TheTrueFerret, with
work by [@roddutra](https://github.com/roddutra) (`showEmpty`),
[@jorgeccastro](https://github.com/jorgeccastro) (numbers per monitor),
[@sirfrank0](https://github.com/sirfrank0) (the scratchpad pill),
[@batuhanmeral](https://github.com/batuhanmeral) (icon grouping) and
[@sametgultekin](https://github.com/sametgultekin) (icons that stay current). The icon list is adapted
from the `saif.workspaces` plugin by Saif Omar.

## License

[MIT](LICENSE)
