.pragma library

// Nerd Font glyph lookup for Hyprland toplevels, matched against the window
// class first and the window title second.
//
// ORDER MATTERS. Title-specific rules have to sit above the generic browser
// class rules, otherwise an Amazon or YouTube tab in Firefox resolves to the
// Firefox icon instead of its own.
//
// Icon map adapted from the `saif.workspaces` plugin by Saif Omar (MIT).
var rules = [
  // Desktop apps first: anchored, so they match the window class only and not a browser tab that
  // happens to mention the name. Web apps next: resolve() gives every browser's app windows the
  // class Chrome would (chrome-<site>__<path>-Default). Kept above the generic title rules and
  // the browser rules, which would win otherwise.
  { pattern: "^aether$", icon: "\u{F03D8}" }, // Aether (palette)
  { pattern: "^audacity$", icon: "\u{F147D}" }, // Audacity (waveform)
  { pattern: "^krita$", icon: "\u{F33D}" }, // Krita
  { pattern: "^org\\.inkscape\\.inkscape$|^inkscape$", icon: "\u{F33B}" }, // Inkscape
  { pattern: "^gimp", icon: "\u{F338}" }, // GIMP and PhotoGIMP
  { pattern: "^blender$", icon: "\u{F00AB}" }, // Blender
  { pattern: "^org\\.godotengine\\.godot$|^godot", icon: "\u{E65F}" }, // Godot
  { pattern: "^obsidian$|^md\\.obsidian", icon: "\u{E6BB}" }, // Obsidian
  { pattern: "^resolve$", icon: "\u{F0FCE}" }, // DaVinci Resolve (clapperboard)
  { pattern: "^rocks\\.koreader|^koreader$", icon: "\u{F05DA}" }, // KOReader (open book)
  { pattern: "^dragonframe|^com\\.dzed\\.dragonframe", icon: "\u{F0A1C}" }, // Dragonframe (film camera)
  { pattern: "^snapmaker-luban$", icon: "\u{F042B}" }, // Snapmaker Luban (3D printer)
  { pattern: "^maya", icon: "\u{F01A7}" }, // Autodesk Maya (cube)
  { pattern: "^org\\.omarchy\\.agent$", icon: "󰊠" }, // omarchy agent: a Ghostty window with its own class
  { pattern: "^org\\.omarchy\\.herdr$", icon: "\u{F0CC6}" }, // herdr (sheep)
  // No published logo for these: nearest Nerd Font glyph.
  { pattern: "^blackmagic raw", icon: "󰿎" }, // Blackmagic RAW Player / Speed Test
  { pattern: "^reaper$", icon: "󱑽" }, // REAPER
  { pattern: "^darktable$|^org\\.darktable", icon: "󰄄" }, // darktable
  { pattern: "^fr\\.handbrake|^ghb$|^handbrake", icon: "󱁆" }, // HandBrake (its logo is a pineapple)
  { pattern: "^calibre", icon: "󱉟" }, // calibre
  { pattern: "^pureref$", icon: "󰋹" }, // PureRef
  { pattern: "^org\\.qutebrowser|^qutebrowser$", icon: "󰖟" }, // qutebrowser (Ink Browser)
  { pattern: "^com\\.github\\.xournalpp|^xournalpp$", icon: "󰽉" }, // Xournal++
  { pattern: "^imv$", icon: "󰋩" }, // imv
  { pattern: "^typora$", icon: "󰍔" }, // Typora
  { pattern: "^io\\.github\\.lgse\\.strata", icon: "󰝰" }, // Strata (the folder Nautilus has; else the GitHub rule below takes it)
  { pattern: "1password", icon: "󰢁" }, // 1Password (same glyph as its bar icon)
  { pattern: "chrome-www\\.nytimes\\.com", icon: "\u{F0395}" }, // NYTimes (newspaper)
  { pattern: "chrome-docs\\.google\\.com__document", icon: "\u{F0219}" }, // Google Docs
  { pattern: "chrome-docs\\.google\\.com__spreadsheets", icon: "\u{F09F7}" }, // Google Sheets
  { pattern: "chrome-docs\\.google\\.com__presentation", icon: "\u{F0227}" }, // Google Slides
  { pattern: "chrome-drive\\.google\\.com", icon: "󰊶" }, // Google Drive
  { pattern: "chrome-maps\\.google\\.com|chrome-www\\.google\\.com__maps", icon: "󰗵" }, // Google Maps
  { pattern: "chrome-photos\\.google\\.com", icon: "\u{F02F9}" }, // Google Photos
  { pattern: "chrome-contacts\\.google\\.com", icon: "󰛋" }, // Google Contacts
  { pattern: "chrome-app\\.hey\\.com", icon: "\u{F01EE}" }, // HEY (envelope)
  { pattern: "^org\\.omarchy\\.hey$", icon: "\u{F01EE}" }, // HEY TUI (envelope)
  { pattern: "chrome-app\\.fizzy\\.do", icon: "󰗣" }, // Fizzy
  { pattern: "chrome-gemini\\.google\\.com", icon: "\u{F0AE2}" }, // Gemini (four-point star)
  { pattern: "chrome-classroom\\.google\\.com", icon: "\u{F02C0}" }, // Google Classroom (nf-md-google_classroom)
  { pattern: "chrome-editor\\.rive\\.app", icon: "\u{F0559}" }, // Rive (curve)
  { pattern: "chrome-login\\.tailscale\\.com", icon: "\u{F0582}" }, // Tailscale (VPN)
  { pattern: "chrome-(www\\.)?youtube\\.com", icon: "󰗃" }, // YouTube

  { pattern: "windows",                                                       icon: "" },
  { pattern: "ai.opencode.desktop|opencode",                                  icon: "" },
  { pattern: "org.jellyfin.JellyfinDesktop|jellyfin",                         icon: "󰼁" },
  { pattern: "chrome-claude.ai__-default|claude",                             icon: "󰭹" },
  { pattern: ".*amazon.*",                                                    icon: "󰸩" },
  { pattern: ".*github.*",                                                    icon: "󰊤" },
  { pattern: ".*figma.*",                                                     icon: "󰣙" },
  { pattern: ".*jira.*",                                                      icon: "󰗃" },
  { pattern: ".*youtube.*",                                                   icon: "󰗃" },
  { pattern: ".*reddit.*",                                                    icon: "󰑍" },
  { pattern: ".*facebook.*",                                                  icon: "󰈎" },
  { pattern: ".*messenger.*",                                                 icon: "󰈎" },
  { pattern: ".*whatsapp.*",                                                  icon: "󰖣" },
  { pattern: ".*zapzap.*",                                                    icon: "󰖣" },
  { pattern: ".*gmail.*",                                                     icon: "󰊫" },
  { pattern: ".*proton.*mail.*",                                              icon: "󰊫" },
  { pattern: ".*ChatGPT.*",                                                   icon: "󰭹" },
  { pattern: ".*deepseek.*",                                                  icon: "󰭹" },
  { pattern: ".*qwen.*",                                                      icon: "󰭹" },
  { pattern: ".*Monkeytype.*",                                                icon: "󰌌" },
  { pattern: ".*Picture-in-Picture.*",                                        icon: "󰐹" },
  { pattern: "chrome-(x|twitter)\\.com",                                                 icon: "󰕄" },
  { pattern: "chrome-mail\\.proton\\.me",                                        icon: "󰊫" },
  { pattern: "twitter-x",                                                     icon: "󰕄" },

  // Browsers
  { pattern: "firefox|org.mozilla.firefox|librewolf|floorp|mercury-browser|[Cc]achy-browser", icon: "󰈹" },
  { pattern: "zen",                                                           icon: "󰈹" },
  { pattern: "waterfox|waterfox-bin",                                         icon: "󰈹" },
  { pattern: "microsoft-edge",                                                icon: "󰇩" },
  { pattern: "brave-browser|Brave-browser|Brave|brave",                       icon: "" },
  { pattern: "tor browser",                                                   icon: "󰖂" },
  { pattern: "vivaldi",                                                       icon: "\u{F059F}" },
  { pattern: "Chromium|Thorium|[Cc]hrome",                                    icon: "󰊯" },

  // Chat & mail
  { pattern: "signal",                                                        icon: "󰍡" },
  { pattern: "[Tt]elegram-desktop|org.telegram.desktop|io.github.tdesktop_x64.TDesktop", icon: "󰘦" },
  { pattern: "discord|[Ww]ebcord|Vesktop",                                    icon: "󰙯" },
  { pattern: "slack",                                                         icon: "󰒱" },
  { pattern: "[Tt]hunderbird|[Tt]hunderbird-esr",                             icon: "󰇮" },
  { pattern: "eu.betterbird.Betterbird",                                      icon: "󰇮" },
  { pattern: "claws-mail",                                                    icon: "󰇮" },
  { pattern: "org.gnome.Evolution",                                           icon: "󰊫" },
  { pattern: "org.gnome.Geary",                                               icon: "󰊫" },
  { pattern: "Zoom",                                                          icon: "󰕧" },

  // Terminals & editors
  { pattern: ".*n?vim.*",                                                     icon: "\u{F36F}" }, // Neovim (nf-linux-neovim; upstream left it empty)
  { pattern: "konsole",                                                       icon: "󰆍" },
  { pattern: "foot",                                                          icon: "󰆍" },
  { pattern: "kitty",                                                         icon: "󰆍" },
  { pattern: "alacritty",                                                     icon: "󰆍" },
  { pattern: "com.mitchellh.ghostty",                                         icon: "󰊠" },
  { pattern: "org.wezfurlong.wezterm",                                        icon: "󰆍" },
  { pattern: "VSCode|code-url-handler|code-oss|codium|codium-url-handler|VSCodium|code|Code", icon: "󰨞" },
  { pattern: "dev.zed.Zed|dev.zed.Zed-Preview",                               icon: "󱓞" },
  { pattern: "subl",                                                          icon: "󰅳" },
  { pattern: "codeblocks",                                                    icon: "󰅩" },
  { pattern: "geany",                                                         icon: "󰅩" },
  { pattern: "jetbrains-idea",                                                icon: "󰅩" },
  { pattern: "android-studio",                                                icon: "󰀴" },
  { pattern: "mousepad",                                                      icon: "󰇾" },
  { pattern: "ghostwriter|org.kde.ghostwriter",                               icon: "󰷈" },
  { pattern: "org.gnome.TextEditor",                                          icon: "󰷈" },

  // Office & docs
  { pattern: "libreoffice-writer",                                            icon: "󰈙" },
  { pattern: "libreoffice-calc",                                              icon: "󰧷" },
  { pattern: "libreoffice-startcenter",                                       icon: "󰏆" },
  { pattern: "org.pwmt.zathura",                                              icon: "󰈦" },
  { pattern: "org.gnome.Contacts",                                            icon: "󰀉" },

  // Media
  { pattern: "mpv",                                                           icon: "󰐹" },
  { pattern: "celluloid",                                                     icon: "󰐹" },
  { pattern: "vlc",                                                           icon: "󰕼" },
  { pattern: ".*cmus.*",                                                      icon: "󰝚" },
  { pattern: "[Ss]potify",                                                    icon: "󰓇" },
  { pattern: "org.kde.elisa",                                                 icon: "󰝚" },
  { pattern: "org.gnome.Lollypop",                                            icon: "󰝚" },
  { pattern: "org.gnome.[Mm]usic",                                            icon: "󰝚" },
  { pattern: "rhythmbox",                                                     icon: "󰝚" },
  { pattern: "Cider",                                                         icon: "󰎆" },
  { pattern: "obs|com.obsproject.Studio",                                     icon: "󰐍" },
  { pattern: "gimp",                                                          icon: "󰏘" },

  // System & tools
  { pattern: "cake_wallet",                                                   icon: "󰠓" },
  { pattern: "feather",                                                       icon: "󰠓" },
  { pattern: "Exodus|exodus",                                                 icon: "󰠓" },
  { pattern: "com.transmissionbt.transmission.*",                             icon: "󰄠" },
  { pattern: "de.haeckerfelix.Fragments",                                     icon: "󰄠" },
  { pattern: "virt-manager|.virt-manager-wrapped|virtualbox manager|virtualbox", icon: "󰍺" },
  { pattern: "remmina",                                                       icon: "󰢹" },
  { pattern: "polkit-gnome-authentication-agent-1",                           icon: "󰒃" },
  { pattern: "nwg-look",                                                      icon: "󰔡" },
  { pattern: "[Pp]avucontrol|org.pulseaudio.pavucontrol",                     icon: "󰓃" },
  { pattern: "org.pipewire.Helvum",                                           icon: "󰓃" },
  { pattern: "Gparted",                                                       icon: "󰋊" },
  { pattern: "thunar|nemo",                                                   icon: "󰝰" },
  { pattern: "org.gnome.Nautilus|nautilus",                                   icon: "󰝰" },
  { pattern: "steam",                                                         icon: "󰓓" },
  { pattern: "emulator",                                                      icon: "󰄭" },
  { pattern: "PrusaSlicer|UltiMaker-Cura|OrcaSlicer",                         icon: "󰐫" }
]

var fallback = "󰘔"

// Windows whose title is matched before their class (see resolve).
var hostClass = /^(zen|zen-.*|firefox|org\.mozilla\.firefox|librewolf|floorp|waterfox|chromium|google-chrome.*|brave-browser.*|microsoft-edge.*|vivaldi.*|opera.*|helium.*|thorium.*|com\.mitchellh\.ghostty|foot|footclient|kitty|alacritty|org\.kde\.konsole|konsole|org\.wezfurlong\.wezterm|org\.gnome\.(ptyxis|terminal|console)|com\.system76\.cosmicterm|xterm)$/i

// Rules are compiled once per QML engine rather than per render. `.pragma
// library` means one shared copy across all three bar instances.
var compiled = null

// The user's rules (icons.json): [{match: regex, icon: "glyph"} or {match, svg: "file.svg"}],
// looked at before the ones above. An SVG is named by path, or by file in `folder`.
var custom = []
function setCustom(list, folder) {
  custom = []
  for (var i = 0; i < (Array.isArray(list) ? list.length : 0); i++) {
    var rule = list[i] || {}
    var svg = String(rule.svg || "")
    var icon = svg ? "svg:" + (svg.charAt(0) === "/" ? svg : folder + svg) : String(rule.icon || "").replace(/[<>&]/g, "").slice(0, 8)
    if (!rule.match || !icon) continue
    try { custom.push({ re: new RegExp(rule.match, "i"), icon: icon }) }
    catch (e) { console.warn("Spacepips: icons.json:", rule.match, e) }
  }
  compiled = null
  cache = {}
  cacheCount = 0
}

function patterns() {
  if (compiled) return compiled
  compiled = custom.slice()
  for (var i = 0; i < rules.length; i++) {
    compiled.push({ re: new RegExp(rules[i].pattern, "i"), icon: rules[i].icon })
  }
  return compiled
}

// Browser titles churn constantly, so the cache is capped and dropped wholesale
// once it grows past the limit instead of tracking per-entry age.
var cache = {}
var cacheCount = 0
var cacheLimit = 500

function resolve(cls, title) {
  cls = cls.replace(/^(brave|msedge|vivaldi|opera|helium|thorium|chromium)-(?=[a-z0-9.-]+\.[a-z0-9]+(_|$))/, "chrome-")
  var key = cls + "" + title
  var hit = cache[key]
  if (hit !== undefined) return hit

  var set = patterns()
  var icon = fallback
  var i
  if (hostClass.test(cls)) {
    // Browsers and terminals: the title says what is inside (a site, nvim).
    for (i = 0; i < set.length; i++) {
      if (set[i].re.test(title) || set[i].re.test(cls)) {
        icon = set[i].icon
        break
      }
    }
  } else {
    // Any other app: its class wins, so a file name in the title
    // ("CLAUDE.md - … - Visual Studio Code") cannot take the icon.
    var found = false
    for (i = 0; i < set.length && !found; i++) {
      if (set[i].re.test(cls)) { icon = set[i].icon; found = true }
    }
    for (i = 0; i < set.length && !found; i++) {
      if (set[i].re.test(title)) { icon = set[i].icon; found = true }
    }
  }

  if (cacheCount >= cacheLimit) {
    cache = {}
    cacheCount = 0
  }
  cache[key] = icon
  cacheCount++
  return icon
}
