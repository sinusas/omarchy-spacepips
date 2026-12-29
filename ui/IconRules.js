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
  { pattern: "^minecraft", icon: "\u{F0373}" }, // the game itself: "Minecraft 1.21"
  { pattern: "^maya", icon: "\u{F01A7}" }, // Autodesk Maya (cube)
  { pattern: "^org\\.omarchy\\.agent$", icon: "\u{F06A9}" }, // omarchy agent, before you pick one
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
  { pattern: "chrome-login\\.tailscale\\.com", icon: "\u{F099D}" }, // Tailscale (VPN)
  { pattern: "chrome-(www\\.)?netflix\\.com", icon: "\u{F0746}" }, // Netflix
  { pattern: "chrome-(launchpad\\.37signals|3\\.basecamp|app\\.basecamp)\\.com", icon: "\u{F0508}" }, // Basecamp
  { pattern: "chrome-(www\\.)?bilibili\\.com", icon: "\u{F07F4}" }, // Bilibili
  { pattern: "chrome-(www\\.)?weibo\\.com", icon: "\u{F18A}" }, // Weibo
  { pattern: "chrome-(www\\.)?amap\\.com", icon: "\u{F034D}" }, // Amap
  { pattern: "chrome-(www\\.)?qianwen\\.com", icon: "\u{F06A9}" }, // Qwen
  { pattern: "chrome-messages\\.google\\.com", icon: "\u{F0369}" }, // Google Messages
  { pattern: "chrome-calendar\\.google\\.com", icon: "\u{F0E17}" }, // Google Calendar
  { pattern: "chrome-meet\\.google\\.com", icon: "\u{F0567}" }, // Google Meet
  { pattern: "chrome-outlook\\.", icon: "\u{F0D22}" }, // Outlook
  { pattern: "chrome-word\\.cloud\\.microsoft", icon: "\u{F1392}" }, // Word
  { pattern: "chrome-excel\\.cloud\\.microsoft", icon: "\u{F138F}" }, // Excel
  { pattern: "chrome-powerpoint\\.cloud\\.microsoft", icon: "\u{F1390}" }, // PowerPoint
  { pattern: "chrome-teams\\.(cloud\\.microsoft|microsoft\\.com)", icon: "\u{F02BB}" }, // Teams
  { pattern: "chrome-www\\.office\\.com__launch_onedrive|chrome-onedrive\\.", icon: "\u{F03CA}" }, // OneDrive
  { pattern: "chrome-www\\.xbox\\.com", icon: "\u{F05B9}" }, // Xbox Cloud Gaming
  { pattern: "chrome-(www\\.)?linkedin\\.com", icon: "\u{F033B}" }, // LinkedIn
  { pattern: "chrome-(www\\.)?instagram\\.com", icon: "\u{F02FE}" }, // Instagram
  { pattern: "chrome-(www\\.)?twitch\\.tv", icon: "\u{F0543}" }, // Twitch
  { pattern: "chrome-(www\\.)?trello\\.com", icon: "\u{F0532}" }, // Trello
  { pattern: "chrome-(www\\.)?notion\\.so", icon: "\u{E848}" }, // Notion
  { pattern: "chrome-discord\\.com", icon: "\u{F066F}" }, // Discord
  { pattern: "chrome-open\\.spotify\\.com", icon: "\u{F04C7}" }, // Spotify
  { pattern: "chrome-app\\.zoom\\.us", icon: "\u{F0567}" }, // Zoom
  { pattern: "chrome-app\\.slack\\.com", icon: "\u{F04B1}" }, // Slack
  { pattern: "chrome-web\\.telegram\\.org", icon: "\u{F2C6}" }, // Telegram
  { pattern: "chrome-(www\\.)?youtube\\.com", icon: "󰗃" }, // YouTube

  { pattern: "^windows$|^windows vm",                                         icon: "" },
  { pattern: "ai.opencode.desktop|opencode",                                  icon: "\u{F06A9}" },
  { pattern: "org.jellyfin.JellyfinDesktop|jellyfin",                         icon: "󰼁" },
  { pattern: "chrome-claude.ai__-default|claude",                             icon: "\u{EC82}" },
  { pattern: ".*amazon.*",                                                    icon: "\u{F270}" },
  { pattern: "^(?!(com|io)\\.github\\.).*github.*",                           icon: "󰊤" },
  { pattern: ".*figma.*",                                                     icon: "\u{EF47}" },
  { pattern: ".*jira.*",                                                      icon: "\u{F0303}" },
  { pattern: ".*youtube.*",                                                   icon: "󰗃" },
  { pattern: ".*reddit.*",                                                    icon: "󰑍" },
  { pattern: ".*facebook.*",                                                  icon: "\u{F020C}" },
  { pattern: ".*messenger.*",                                                 icon: "󰈎" },
  { pattern: ".*whatsapp.*",                                                  icon: "󰖣" },
  { pattern: ".*zapzap.*",                                                    icon: "󰖣" },
  { pattern: ".*gmail.*",                                                     icon: "󰊫" },
  { pattern: ".*proton.*mail.*",                                              icon: "\u{F01EE}" },
  { pattern: ".*ChatGPT.*",                                                   icon: "\u{EC81}" },
  { pattern: ".*deepseek.*",                                                  icon: "\u{F06A9}" },
  { pattern: ".*qwen.*",                                                      icon: "\u{F06A9}" },
  { pattern: ".*Monkeytype.*",                                                icon: "󰌌" },
  { pattern: ".*Picture-in-Picture.*",                                        icon: "\u{F0E57}" },
  { pattern: "chrome-(x|twitter)\\.com",                                                 icon: "\u{EB72}" },
  { pattern: "chrome-mail\\.proton\\.me",                                        icon: "\u{F01EE}" },
  { pattern: "twitter-x",                                                     icon: "\u{EB72}" },

  // Browsers
  { pattern: "firefox|org.mozilla.firefox|librewolf|floorp|mercury-browser|[Cc]achy-browser", icon: "󰈹" },
  { pattern: "^zen$|^zen-|zen_browser",                                       icon: "\u{F140}" },
  { pattern: "waterfox|waterfox-bin",                                         icon: "󰈹" },
  { pattern: "microsoft-edge",                                                icon: "󰇩" },
  { pattern: "brave-browser|Brave-browser|Brave|brave",                       icon: "\u{F0498}" },
  { pattern: "tor browser",                                                   icon: "\u{F371}" },
  { pattern: "vivaldi",                                                       icon: "\u{F059F}" },
  { pattern: "Chromium|Thorium|[Cc]hrome",                                    icon: "󰊯" },

  // Chat & mail
  { pattern: "signal",                                                        icon: "󰍡" },
  { pattern: "[Tt]elegram-desktop|org.telegram.desktop|io.github.tdesktop_x64.TDesktop", icon: "\u{F2C6}" },
  { pattern: "discord|[Ww]ebcord|Vesktop",                                    icon: "󰙯" },
  { pattern: "slack",                                                         icon: "󰒱" },
  { pattern: "[Tt]hunderbird|[Tt]hunderbird-esr",                             icon: "\u{F370}" },
  { pattern: "eu.betterbird.Betterbird",                                      icon: "󰇮" },
  { pattern: "claws-mail",                                                    icon: "󰇮" },
  { pattern: "org.gnome.Evolution",                                           icon: "\u{F01EE}" },
  { pattern: "org.gnome.Geary",                                               icon: "\u{F01EE}" },
  { pattern: "Zoom",                                                          icon: "󰕧" },

  // Terminals & editors
  { pattern: ".*n?vim.*",                                                     icon: "\u{F36F}" }, // Neovim (nf-linux-neovim; upstream left it empty)
  { pattern: "konsole",                                                       icon: "󰆍" },
  { pattern: "foot",                                                          icon: "󰆍" },
  { pattern: "kitty",                                                         icon: "󰆍" },
  { pattern: "alacritty",                                                     icon: "󰆍" },
  { pattern: "com.mitchellh.ghostty",                                         icon: "󰊠" },
  { pattern: "org.wezfurlong.wezterm",                                        icon: "󰆍" },
  { pattern: "VSCode|code-url-handler|code-oss|codium|codium-url-handler|VSCodium|\\bcode\\b", icon: "󰨞" },
  { pattern: "dev.zed.Zed|dev.zed.Zed-Preview",                               icon: "󱓞" },
  { pattern: "subl",                                                          icon: "󰅳" },
  { pattern: "codeblocks",                                                    icon: "󰅩" },
  { pattern: "geany",                                                         icon: "󰅩" },
  { pattern: "^jetbrains-",                                                   icon: "󰅩" },
  { pattern: "android-studio",                                                icon: "󰀴" },
  { pattern: "mousepad",                                                      icon: "\u{F0DC8}" },
  { pattern: "ghostwriter|org.kde.ghostwriter",                               icon: "󰷈" },
  { pattern: "org.gnome.TextEditor",                                          icon: "󰷈" },

  // Office & docs
  { pattern: "libreoffice-writer",                                            icon: "󰈙" },
  { pattern: "libreoffice-calc",                                              icon: "󰧷" },
  { pattern: "libreoffice-startcenter",                                       icon: "\u{F376}" },
  { pattern: "org.pwmt.zathura",                                              icon: "󰈦" },
  { pattern: "org.gnome.Contacts",                                            icon: "󰀉" },

  // Media
  { pattern: "mpv",                                                           icon: "\u{F040C}" },
  { pattern: "celluloid",                                                     icon: "\u{F040C}" },
  { pattern: "vlc",                                                           icon: "󰕼" },
  { pattern: ".*cmus.*",                                                      icon: "󰝚" },
  { pattern: "[Ss]potify",                                                    icon: "󰓇" },
  { pattern: "org.kde.elisa",                                                 icon: "󰝚" },
  { pattern: "org.gnome.Lollypop",                                            icon: "󰝚" },
  { pattern: "org.gnome.[Mm]usic",                                            icon: "󰝚" },
  { pattern: "rhythmbox",                                                     icon: "󰝚" },
  { pattern: "Cider",                                                         icon: "󰎆" },
  { pattern: "obs|com.obsproject.Studio",                                     icon: "\u{F0EC3}" },
  { pattern: "gimp",                                                          icon: "\u{F338}" },

  // System & tools
  { pattern: "cake_wallet",                                                   icon: "\u{F0584}" },
  { pattern: "feather",                                                       icon: "\u{F0584}" },
  { pattern: "Exodus|exodus",                                                 icon: "\u{F0584}" },
  { pattern: "com.transmissionbt.transmission.*",                             icon: "󰄠" },
  { pattern: "de.haeckerfelix.Fragments",                                     icon: "󰄠" },
  { pattern: "virt-manager|.virt-manager-wrapped|virtualbox manager|virtualbox", icon: "󰍺" },
  { pattern: "remmina",                                                       icon: "󰢹" },
  { pattern: "^freerdp: ",                                                    icon: "󰢹" }, // by title: a Windows VM is the same program
  { pattern: "polkit-gnome-authentication-agent-1",                           icon: "󰒃" },
  { pattern: "nwg-look",                                                      icon: "󰔡" },
  { pattern: "[Pp]avucontrol|org.pulseaudio.pavucontrol",                     icon: "󰓃" },
  { pattern: "org.pipewire.Helvum",                                           icon: "󰓃" },
  { pattern: "Gparted",                                                       icon: "󰋊" },
  { pattern: "thunar|nemo",                                                   icon: "󰝰" },
  { pattern: "org.gnome.Nautilus|nautilus",                                   icon: "󰝰" },
  { pattern: "steam",                                                         icon: "󰓓" },
  { pattern: "emulator",                                                      icon: "\u{F011C}" },
  { pattern: "PrusaSlicer|UltiMaker-Cura|OrcaSlicer",                         icon: "󰐫" }
]

// Apps by window class: the whole of it, or its last part, so "kdenlive" stands for
// org.kde.kdenlive too. Lower case. Only the class counts, never a title. A new app goes to the
// ones like it: the icon says what kind of app it is, unless the font has its logo.
var apps = [
  // System
  { icon: "\u{F04C5}", apps: "resources, missioncenter, systemmonitor, gnome-system-monitor, plasma-systemmonitor, system-monitoring-center, btop, htop, nvtop, bottom, glances, corex" }, // System monitors
  { icon: "\u{F02CA}", apps: "diskutility, gnome-disks, partitionmanager, gparted, kdiskmark" }, // Disks
  { icon: "\u{F00E2}", apps: "bleachbit, czkawka, flatsweep" }, // Cleaning up
  { icon: "\u{F0126}", apps: "baobab, filelight, disktree, qdirstat" }, // What fills the disk
  { icon: "\u{F129E}", apps: "impression, mediawriter, popsicle, isoimagewriter, usb-imager, rpi-imager, balenaetcher, bootqt" }, // USB sticks
  { icon: "\u{F0493}", apps: "systemsettings, org.gnome.settings, gnome-control-center, tweaks, refine, extensionmanager, org.gnome.extensions, cosmictweaks, dconf-editor, fcitx5-configtool, fcitx5-config-qt, gdmsettings, nwg-look" }, // Settings
  { icon: "\u{F08AE}", apps: "lact, goverlay, mangojuice, corectrl, nvidia-settings, gpuviewer, cpu-x" }, // Graphics cards
  { icon: "\u{F0210}", apps: "fan-control, coolercontrol" }, // Fans
  { icon: "\u{F037D}", apps: "solaar, piper, polychromatic, razergenie, app.polychromatic.controller" }, // Mice and keyboards
  { icon: "\u{F06E8}", apps: "openrgb" }, // Lights
  { icon: "\u{F042A}", apps: "system-config-printer, hplip, hp-toolbox" }, // Printers
  { icon: "\u{F06AB}", apps: "simplescan, simple-scan, skanlite, skanpage, naps2, epsonscan2, hp-uiscan, xsane" }, // Scanners
  { icon: "\u{F03D6}", apps: "bazaar, org.gnome.software, plasma-discover, org.kde.discover, pamac-manager, octopi, flatseal, warehouse, gearlever, appimagepool, org.omarchy.pkg-add-curated" }, // App stores and packages
  { icon: "\u{F006F}", apps: "dejadup, pikabackup, vorta, timeshift-gtk, limine-snapper-restore, btrfs-assistant, ludusavi" }, // Backups
  { icon: "\u{F037A}", apps: "boxes, quickgui, virt-manager, vmware, distroshelf, boxbuddy" }, // Virtual machines
  { icon: "\u{F08B9}", apps: "rustdesk, anydesk, connections, teamviewer, vncviewer, krdc, gliff, bvnc, org.remmina.remmina" }, // Other computers
  { icon: "\u{F0121}", apps: "scrcpy, org.kde.kdeconnect.app, kdeconnect-app" }, // Phones
  { icon: "\u{F00AF}", apps: "blueman-manager, bluetui, overskride, budslink" }, // Bluetooth
  { icon: "\u{F05A9}", apps: "nm-connection-editor, impala" }, // Networks
  { icon: "\u{F04C3}", apps: "pwvucontrol, wiremix, qpwgraph, helvum" }, // Sound settings
  { icon: "\u{F0EA2}", apps: "easyeffects, jdsp4linux, mini-eq" }, // Equalizers
  { icon: "\u{F02FC}", apps: "org.omarchy.about" }, // About Omarchy
  { icon: "\u{F018D}", apps: "org.omarchy.terminal, org.omarchy.bash, ptyxis, org.gnome.terminal, gnome-terminal-server, org.gnome.console, kgx, cosmicterm, xterm, terminator, tilix, dev.warp.warp, rio, contour, rustconn, sshpilot" }, // Terminals
  // Files and sharing
  { icon: "\u{F0770}", apps: "folio, org.kde.dolphin, dolphin, pcmanfm, pcmanfm-qt, krusader, doublecmd, cosmicfiles, io.elementary.files, filezilla" }, // Files
  { icon: "\u{F05C4}", apps: "fileroller, file-roller, ark, peazip, xarchiver, engrampa, akizip" }, // Archives
  { icon: "\u{F0497}", apps: "localsend, localsend_app, app.drey.warp, warpinator, packet, blip" }, // Sharing
  { icon: "\u{F063F}", apps: "nextcloud, syncthingy, syncthingtk, syncthing-gtk, megasync, insync, rclone-manager" }, // Synced folders
  { icon: "\u{F01E3}", apps: "dropbox, com.dropbox.client" }, // Dropbox
  { icon: "\u{F0120}", apps: "qbittorrent, ktorrent, deluge, fragments, transmission, transmission-gtk, transmission-qt" }, // Torrents
  { icon: "\u{F01DA}", apps: "jdownloader, varia, org.freedownloadmanager.manager, persepolis, abdownloadmanager, motrix, tubeconverter, videodownloader, ytdn, media-downloader, ytdl-gui, com.markopejic.downloader, ultimate-media-downloader" }, // Downloads
  // Pictures and design
  { icon: "\u{F02E9}", apps: "omaview, loupe, gwenview, eog, feh, nsxiv, sxiv, gthumb, ristretto, qimgv, xnviewmp" }, // Pictures
  { icon: "\u{F02F9}", apps: "shotwell, digikam, org.gnome.photos" }, // Photo libraries
  { icon: "\u{F0E51}", apps: "omasnap, flameshot, org.flameshot.flameshot, spectacle, satty, swappy, gradia, ksnip, normcap" }, // Screenshots
  { icon: "\u{F00E3}", apps: "pinta, kolourpaint, drawing, libresprite, aseprite, pixelorama, mypaint, opentoonz" }, // Painting
  { icon: "\u{F11E3}", apps: "rapidraw, upscayl, upscaler, ferrumpix, io.gitlab.adhami3310.converter" }, // Changing pictures
  { icon: "\u{F0674}", apps: "fantasi" }, // Making pictures
  { icon: "\u{F020A}", apps: "eyedropper, gpick, gcolor3" }, // Colors
  { icon: "\u{F06D6}", apps: "font-viewer, font-manager" }, // Fonts
  { icon: "\u{F03D8}", apps: "li.oever.aether" }, // Theme maker
  { icon: "\u{F0E09}", apps: "hidamari, waywallen, waypaper, hydrapaper" }, // Wallpapers
  { icon: "\u{F04AA}", apps: "draw.io, drawio, com.jgraph.drawio.desktop, minder" }, // Diagrams
  { icon: "\u{F33D}", apps: "org.kde.krita" }, // Krita
  { icon: "\u{F00AB}", apps: "org.blender.blender" }, // Blender
  { icon: "\u{F34C}", apps: "kicad, pcbnew, eeschema" }, // KiCad
  { icon: "\u{F336}", apps: "freecad" }, // FreeCAD
  { icon: "\u{F34E}", apps: "openscad" }, // OpenSCAD
  { icon: "\u{F0CC2}", apps: "librecad, qcad" }, // Drafting
  { icon: "\u{F01A7}", apps: "blockbench, sweethome3d" }, // 3D
  { icon: "\u{F042B}", apps: "bambustudio, bambu-studio, cura" }, // Slicers
  // Sound and video
  { icon: "\u{F127A}", apps: "mpv, celluloid, showtime, totem, haruna, smplayer, clapper, dragonplayer, parole, mpc-qt, cine" }, // Video players
  { icon: "\u{F33C}", apps: "kdenlive" }, // Kdenlive
  { icon: "\u{F1122}", apps: "shotcut, openshot, pitivi, flowblade, avidemux, olive, drift" }, // Video editors
  { icon: "\u{F0190}", apps: "omacut, losslesscut, videotrimmer" }, // Trimmers
  { icon: "\u{F044B}", apps: "kooha, vokoscreenng, gpu_screen_recorder, gpu-screen-recorder-gtk, simplescreenrecorder" }, // Screen recorders
  { icon: "\u{F05A0}", apps: "monologue, org.gnome.snapshot, cheese, guvcview, webcamoid, kamoso, cameractrls, qv4l2, qvidcap" }, // Cameras
  { icon: "\u{F05EE}", apps: "makemkv, mkvtoolnix-gui, brasero, k3b" }, // Discs
  { icon: "\u{F0314}", apps: "kodi" }, // Kodi
  { icon: "\u{F06BA}", apps: "plexdesktop, plexhtpc, plex" }, // Plex
  { icon: "\u{F0FCE}", apps: "stremio, moonfin" }, // Streaming
  { icon: "\u{F05C3}", apps: "freetube, vacuumtube, tubefeeder, newpipe, noutube, audiotube, ytmdesktop" }, // YouTube
  { icon: "\u{F075A}", apps: "amberol, audacious, strawberry, clementine, deadbeef, g4music, tauonmb, fooyin, quodlibet, decibels, spotube, feishin, nuclear, tidal-hifi, deezer, riff, supersonic, flowtunes, cliamp, rufin" }, // Music
  { icon: "\u{F0439}", apps: "shortwave, tuner, goodvibes" }, // Radio
  { icon: "\u{F0994}", apps: "podcasts, gpodder, kasts" }, // Podcasts
  { icon: "\u{F147D}", apps: "org.audacityteam.audacity, tenacity" }, // Audacity
  { icon: "\u{F066A}", apps: "ardour, ardour8, lmms, mixxx, bitwigstudio, com.bitwig.bitwigstudio, hydrogen" }, // Music making
  { icon: "\u{F0F70}", apps: "musescore" }, // Sheet music
  { icon: "\u{F036C}", apps: "soundrecorder, superwhisper, buzz, speechnote, voxtype" }, // Recording and dictation
  // Writing and reading
  { icon: "\u{F00EC}", apps: "omacalc, calculator, gnome-calculator, kcalc, qalculate-gtk, qalculate-qt, galculator, speedcrunch" }, // Calculators
  { icon: "\u{F0E17}", apps: "calendar, gnome-calendar, korganizer" }, // Calendars
  { icon: "\u{F0150}", apps: "clocks, gnome-clocks, kclock" }, // Clocks
  { icon: "\u{F0595}", apps: "weather, gnome-weather, kweather, mousam" }, // Weather
  { icon: "\u{F034D}", apps: "org.gnome.maps, app.organicmaps.desktop, marble, qgis, opencpn" }, // Maps
  { icon: "\u{F01E7}", apps: "earthpro, com.google.earthpro" }, // Google Earth
  { icon: "\u{F0226}", apps: "papers, evince, okular, masterpdfeditor, pdfarranger, xreader, atril, sioyek, mupdf, com.adobe.reader" }, // PDFs
  { icon: "\u{F19C3}", apps: "signed" }, // Signing
  { icon: "\u{F0354}", apps: "omawrite, apostrophe, marktext, zettlr" }, // Markdown
  { icon: "\u{F0DC8}", apps: "kate, kwrite, gedit, notepadnext, notepadqq, xed, featherpad, pluma, textpieces, scribus" }, // Text editors
  { icon: "\u{F0428}", apps: "hype, libreoffice-impress" }, // Slides
  { icon: "\u{F0F49}", apps: "libreoffice-draw, rnote, openboard" }, // Drawing and handwriting
  { icon: "\u{F01BC}", apps: "libreoffice-base, dbeaver, dbeavercommunity, pgadmin4, beekeeper-studio" }, // Databases
  { icon: "\u{F0784}", apps: "libreoffice-math, geogebra" }, // Formulas
  { icon: "\u{F1517}", apps: "onlyoffice, org.onlyoffice.desktopeditors, nl.euro_office.desktopeditors, wps, wpsoffice, com.wps.office, com.collaboraoffice.office" }, // Office suites
  { icon: "\u{F376}", apps: "org.libreoffice.libreoffice, soffice" }, // LibreOffice
  { icon: "\u{F082E}", apps: "logseq, joplin, joplin_desktop, @joplin/app-desktop, trilium, notesnook, standard-notes, anytype, appflowy" }, // Notes
  { icon: "\u{F039A}", apps: "sticky" }, // Sticky notes
  { icon: "\u{E848}", apps: "notion, notion-app" }, // Notion
  { icon: "\u{F0756}", apps: "planify, superproductivity, todoist, ticktick, errands" }, // To-dos
  { icon: "\u{F14F7}", apps: "foliate, readest, komikku, spedread, calibre" }, // Books
  { icon: "\u{F125F}", apps: "zotero" }, // References
  { icon: "\u{F0638}", apps: "anki" }, // Flash cards
  { icon: "\u{F046B}", apps: "newsflash, akregator, liferea" }, // News
  { icon: "\u{F0116}", apps: "homebank, gnucash, denaro" }, // Money
  { icon: "\u{F05CA}", apps: "dialect" }, // Translation
  { icon: "\u{F0C68}", apps: "emote, org.gnome.characters, kcharselect" }, // Emoji and characters
  { icon: "\u{F014D}", apps: "copyq" }, // Clipboard
  { icon: "\u{F0B4E}", apps: "stellarium" }, // Stellarium
  // Web, mail and chat
  { icon: "\u{F01E9}", apps: "com.microsoft.edge" }, // Edge
  { icon: "\u{F059F}", apps: "epiphany, falkon, ladybird, mullvadbrowser, mullvad browser, helium, ru.yandex.browser, yandex-browser" }, // Browsers
  { icon: "\u{F03CE}", apps: "opera, opera-gx" }, // Opera
  { icon: "\u{F01EE}", apps: "mailspring, tutanota, tutanota-desktop, kmail, kmail2, convey" }, // Mail
  { icon: "\u{F2C6}", apps: "telegramdesktop, telegram-desktop, org.telegram.desktop, io.github.tdesktop_x64.tdesktop, ayugramdesktop" }, // Telegram
  { icon: "\u{F0628}", apps: "element, element-desktop, im.riot.riot, fractal, nheko, cinny" }, // Matrix
  { icon: "\u{F066F}", apps: "equibop, legcord" }, // Discord
  { icon: "\u{F05A3}", apps: "whatsie, karere, wasistlos" }, // WhatsApp
  { icon: "\u{F0611}", apps: "wechat" }, // WeChat
  { icon: "\u{F02BB}", apps: "teams-for-linux, teams_for_linux" }, // Teams
  { icon: "\u{F0B79}", apps: "dino, simplex, session, threema-desktop, mattermost, mattermost-desktop, zulip, fluxer, viber" }, // Chat
  // Passwords and privacy
  { icon: "\u{F030B}", apps: "keepassxc, bitwarden, com.bitwarden.desktop, kwalletmanager, secrets, seahorse, org.gnome.seahorse.application, enpass, me.proton.pass, proton-pass" }, // Passwords
  { icon: "\u{F0881}", apps: "onepassword" }, // 1Password
  { icon: "\u{F09AF}", apps: "authenticator, io.ente.auth, yubioath" }, // Login codes
  { icon: "\u{F099D}", apps: "com.protonvpn.www, protonvpn, protonvpn-app, mullvad vpn, nordvpn, surfshark, vpnunlimited, nymvpn, eovpn, org.mozilla.vpn, trayscale, ktailctl" }, // VPNs
  // Building things
  { icon: "\u{F0174}", apps: "eclipse, lapce, cursor, windsurf, antigravity, helix, pycharm-community, pycharm-professional, intellij-idea-community, intellij-idea-ultimate, org.eclipse.java" }, // Code editors
  { icon: "\u{E632}", apps: "emacs" }, // Emacs
  { icon: "\u{F0034}", apps: "androidstudio" }, // Android Studio
  { icon: "\u{F0320}", apps: "thonny" }, // Python
  { icon: "\u{F34B}", apps: "arduino ide, cc.arduino.ide2, arduino-ide" }, // Arduino
  { icon: "\u{F02A2}", apps: "gitkraken, sourcegit, gitg, gittyup, desktop-plus, sublime_merge, github desktop, github-desktop, lazygit" }, // Git
  { icon: "\u{F0868}", apps: "docker, docker desktop, podman desktop, podmandesktop, lazydocker" }, // Containers
  { icon: "\u{F109B}", apps: "postman, bruno, insomnia, hoppscotch" }, // Web services
  { icon: "\u{F0317}", apps: "wireshark, winbox, ipscan" }, // Networks
  { icon: "\u{F06AF}", apps: "unityhub" }, // Unity
  { icon: "\u{F06A9}", apps: "lm-studio, lm studio, alpaca, jan, newelle, lumo, org.omarchy.pi, org.omarchy.omp, org.omarchy.ori, org.omarchy.muse, org.omarchy.mcode, org.omarchy.kimi, org.omarchy.kilo, org.omarchy.grok, org.omarchy.freebuff, org.omarchy.dsh, org.omarchy.devin, org.omarchy.cursor-agent, org.omarchy.crush, org.omarchy.amp, org.omarchy.agy" }, // AI
  { icon: "\u{EC81}", apps: "codex, org.omarchy.codex, codex-desktop, openai-codex-desktop, chatgpt-desktop" }, // Codex and ChatGPT
  { icon: "\u{EC1E}", apps: "org.omarchy.copilot" }, // Copilot
  { icon: "\u{F011B}", apps: "edu.mit.scratch, turbowarp" }, // Scratch
  // Games
  { icon: "\u{F0297}", apps: "heroic, com.heroicgameslauncher.hgl, lutris, com.epicgames.launcher, itch, faugus-launcher, retrodeck, sober, vinegar, antimicrox, moonlight, sunshine, parsec, greenlight, geforcenow-electron, chiaki, chiaki4deck, supertuxkart, supertux, xonotic, osu, sh.ppy.osu, zeroad, fightcade, xivlauncher, pokemmo, vintagestory, openmw, uzdoom, srb2, quadra, mocktail, stud, spacecadetpinball, ruffle, xstreamingdesktop, playtron, battle.net" }, // Games
  { icon: "\u{F0854}", apps: "bottles, wine, q4wine, winezgui, winecharm, playonlinux4, portproton, protonplus, pupgui2, protonup-qt, protontricks" }, // Windows apps
  { icon: "\u{F0373}", apps: "prismlauncher, modrinthapp, modrinth-app, com.mojang.minecraft, minecraft-launcher, polymc, multimc, voxelum, lunarclient, mcpelauncher, luanti, minetest, curseforge" }, // Minecraft
  { icon: "\u{F1393}", apps: "retroarch, dolphin-emu, ppsspp, ppssppsdl, pcsx2, pcsx2-qt, rpcs3, duckstation, duckstation-qt, melonds, mgba, cemu, ryujinx, azahar, eden, xemu, snes9x, flycast, mame, rmg, gopher64, primehack, scummvm, supermodel" }, // Emulators
  { icon: "\u{F18A1}", apps: "aisleriot, solitaire, kpat" }, // Card games
  { icon: "\u{F0858}", apps: "gnome-chess, org.gnome.chess" } // Chess
]

var byApp = null
function appIcon(cls) {
  if (!byApp) {
    byApp = Object.create(null)
    apps.forEach(function(row) { row.apps.split(", ").forEach(function(name) { byApp[name] = row.icon }) })
  }
  return byApp[cls] || byApp[cls.slice(cls.lastIndexOf(".") + 1)] || ""
}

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
    if (icon === fallback) icon = appIcon(cls) || fallback
  } else {
    // Any other app: its class wins, so a file name in the title
    // ("CLAUDE.md - … - Visual Studio Code") cannot take the icon. The user's rules come first.
    var found = false
    for (i = 0; i <= set.length && !found; i++) {
      if (i === custom.length && appIcon(cls)) { icon = appIcon(cls); found = true }
      else if (i < set.length && set[i].re.test(cls)) { icon = set[i].icon; found = true }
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
