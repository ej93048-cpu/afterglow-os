# Afterglow OS

A gaming-focused Fedora Atomic distro with KDE Plasma, built as a bootc container image.

## Layout

| Path | What it is |
|---|---|
| `build_files/os.conf` | Name, ID, base image and NVIDIA driver source — edit here to rename the distro |
| `build_files/release.conf` | Current version and codename (bump with `make release`) |
| `build_files/codenames` | Codename list, in order |
| `build_files/build.sh` | Runs during the image build: repos, gaming packages, branding |
| `Containerfile` | The image definition |
| `system_files/` | Files copied as-is into the OS (`/usr/...`) |
| `system_files/usr/share/afterglow/flatpaks.list` | Apps installed from Flathub in the background shortly after first boot |
| `Makefile` | `make image`, `make iso`, `make vm`, `make run`, `make release` |

## What's in it

- **Base:** Universal Blue `kinoite-main` (Fedora KDE Plasma 6, codecs included)
- **Gaming:** Steam, Gamescope, GameMode, MangoHud, vkBasalt, GOverlay, Lutris, 32-bit Mesa/Vulkan,
  and an **Afterglow Game Mode** session (Steam Big Picture, full screen, for a controller), one click
  away in Quick Settings; Steam's "Switch to Desktop" goes straight back to the desktop
- **Claude:** the Claude desktop app (Chat, Cowork and Claude Code) is built in, taken from
  Anthropic's official Linux package at build time, with QEMU/KVM set up so Cowork works for the
  signed-in user; new versions arrive with the weekly image build
- **First boot:** Brave, Discord, Heroic Games Launcher, ProtonUp-Qt and Flatseal from Flathub
- **Tuning:** GameMode set up to raise games' priority and switch to the Performance power profile
  while they run, NTSYNC loaded for Proton, 12 GB shader caches, file search by name only (game folders
  skipped), fewer memory stalls (no proactive compaction or watermark boosts, zram read page by page),
  split-lock mitigation off, high `vm.max_map_count`, low swappiness, and no crackling sound
  in Windows games or over HDMI/DisplayPort (bigger audio buffers just where they're needed), and
  quick shutdowns that no app can block (Shut down and Restart give open apps a few seconds to close, then
  force-close whatever is left, so a hung game or an "unsaved changes" prompt never keeps the PC on)
- **Goodbye animation:** Shut down and Restart in Start fade the desktop to black, light the
  Afterglow logo in a violet ring ("See you soon, <name>"), then the ring cools to an ember while
  the PC powers off (Esc cancels for the first few seconds)
- **Window glow:** every window lights up into place when it opens and closes in a burst of light;
  every window gets rounded corners and a violet-to-magenta outline (Brave, Discord and Steam included),
  and the active KDE window a violet glow
- **Desktop:** Afterglow Neon theme, Geist interface font, the Ember Line taskbar (one bar along the bottom on frosted glass, its top edge the violet-to-ember sunset line, glowing above each open app; the Start button (the Afterglow logo and "AFTERGLOW MENU", glowing violet when pointed at and ember while Start is open) and your apps together in the middle; status on the right; on the left "Welcome <name>", which turns into the Now Playing, download or controller pill while one is showing), the "Ember Drop" Start menu (it rises from the glow in the middle of the bar: your last game big with a Play button and the two before it, pinned apps, and All apps and Servers one click away; right-click an app to pin it to Start or the taskbar)
  (`~/.config/afterglow/servers.json`: status, web UI, SSH, wake and shut down), Quick Settings
  (Wi-Fi, Bluetooth, sound output, Do Not Disturb, Night Light, mic mute, performance mode, refresh rate;
  notifications stay quiet in full-screen games, and a mic shows on the taskbar while an app uses it)
- **Look and sound:** Afterglow login screen (SDDM: the Horizon sunset line across the screen with your photo on it like the sun, on the main monitor only)
  and a matching lock screen, boot splash, installer, cursors, violet folders,
  and Afterglow notification sounds for every app (Discord included)
- **Now Playing:** a glowing pill at the bottom right while music plays (art, song, progress and
  time, controls), for Spotify, Downtify, YouTube and any other player; fades away when you pause
- **Afterglow Welcome:** first-run setup: restore from a backup, accent colour, your screen's best refresh rate
  and adaptive sync in one click, Steam sign-in and your servers
- **Afterglow Backup:** your files, game saves (Steam's own, and the save folders inside Proton and
  Heroic prefixes) and app/desktop settings, copied every day or week to a USB drive, a second drive or
  a server over SSH (only what changed; the files it replaces are kept for the last 5 runs). On a fresh
  install, Afterglow Welcome finds the backup on a plugged-in drive and restores it in one click,
  reinstalling your Flatpak apps too
- **Afterglow Files:** the Afterglow file manager, in the "Ember Rail" look: places and drives (with
  how full each is) on the left, big thumbnails or a sortable list, a details panel, search as you type,
  copy/move with progress cards, the shared Trash with Put back, a Games view (every Steam, Heroic and
  Lutris game with its size, Proton version and shader cache) and This PC. Glow (Dolphin) stays the
  default for opening folders for now; settings in `~/.config/afterglow/files.json`
- **Afterglow Settings:** replaces KDE's System Settings, in the same Ember Rail look: a sidebar of
  sections and a search box, with Afterglow's own pages for Display, Sound, Network (Wi-Fi, cable,
  VPN), Bluetooth, Appearance (wallpaper, living or still, accent colour, Night Light, animation
  speed), Notifications, Power, Games and About this PC. Every other KDE setting (mouse, keyboard,
  shortcuts, printers, fonts, default apps...) is under "More settings" and opens in its own small
  window. `systemsettings` and every "Configure…" button in Plasma lead here; KDE's own app is out
  of sight in `/usr/libexec/afterglow/kde-systemsettings`, as a way back only
- **Afterglow Storage:** frees space in one click: shader caches and Proton prefixes left by
  uninstalled games (prefixes that may hold saves aren't ticked), installed games' shader caches if you
  want, unused Flatpak runtimes, update leftovers and the previous OS version
- **Afterglow Controllers:** connected controllers and their batteries, Bluetooth pairing with
  tips for PlayStation, Xbox, 8BitDo and Switch pads, and a shortcut to Steam's button remapping;
  a pill above the taskbar when a controller connects or runs low
- **Game clips:** Meta+Alt+G saves the last 30 seconds on screen (game sound included) to
  `~/Videos/Clips`, and a "Clip saved" pill pops up at the top with a button to watch it, over
  full-screen games too. gpu-screen-recorder keeps the replay in memory with the graphics card's own
  encoder, so games lose next to no frames; settings in `~/.config/afterglow/clips.json`,
  `afterglow-clips off` stops it
- **Game compatibility:** every Steam game in Start's "Jump back in" row carries its
  [ProtonDB](https://www.protondb.com) rating (Platinum, Gold, Silver, Bronze or Borked), and Afterglow Settings'
  Games page lists all your installed Steam games by how well they run on Linux, worst first, each
  a click away from its ProtonDB reports (`/usr/libexec/afterglow-protondb`; ratings are kept in
  `~/.cache/afterglow/protondb.json` and re-checked every 3 days, so they show offline too)
- **Downloads:** a pill at the bottom right while a Steam game downloads or an OS update is on its
  way: cover art, progress, speed and time left, then "Ready to play"
- **Afterglow Updates:** OS and app updates in one place, with a taskbar icon that appears when
  something is waiting; installed PCs follow the images published by GitHub Actions
- **Branding:** shows as "Afterglow OS 27.04 (Damson)", imagined by Jones Tech (`ID` and `VERSION_ID` stay Fedora's for compatibility)
- **NVIDIA edition:** open kernel driver (RTX 20-series and newer, incl. RTX 50) built in

## Build

Needs `podman` (`sudo apt install podman` on Ubuntu/Mint) and ~20 GB free disk.

```bash
make image            # build the OS image
make iso              # make output/bootiso/install.iso
make vm               # install and boot it in QEMU

make image NVIDIA=1   # NVIDIA edition (for real hardware with an NVIDIA GPU)
make iso NVIDIA=1     # make output/nvidia/bootiso/install.iso
```

## Versions

Releases are `YY.MM` plus a codename, e.g. **26.12 "Amethyst"**. Every published change gets a new
version: `make release` makes the next point release with the same codename (26.12.1, 26.12.2, ...),
or `YY.MM` in a new month. Only major releases get a new codename: `make release MAJOR=1`
(latest: 27.04.2 "Damson"). Images are tagged `latest` and the version.
Add a few plain-language highlights for each release to
`system_files/usr/share/afterglow/whats-new.md`: Afterglow Updates shows them after the update.

## Roadmap

1. ~~Base image + gaming stack~~
2. ~~Theme and branding~~: login screen, boot splash, installer, sounds
3. ~~Console mode~~ (Afterglow Game Mode session)
4. ~~NVIDIA edition~~ (bare-metal test in progress)
5. ~~Welcome app / first-run setup~~
6. ~~CI on GitHub Actions publishing images, so installed systems update~~
7. ~~**27.01 "Byzantium"**~~ (released): Glow (file explorer), Ember (system monitor), Lumen
   (settings, with a friendlier Display page), Proton VPN, an Epic Games entry (via Heroic), a set of
   Afterglow wallpapers, the codename under the branding, and an optional Afterglow Update Server
   for your own network (local mirror, approve updates, dashboard of your PCs)
8. ~~**27.02 "Charoite"**~~: the islands taskbar (Start and Search, apps, status as three floating
   bars), window glow (rounded corners, violet-to-magenta outline, Afterglow open/close animation)
9. ~~**27.03 "Horizon"**~~: the Horizon look, gathering 27.02.5 to 27.02.14 under one name. The
   Horizon taskbar (top bar with a violet-to-ember sunset line, apps on a bottom island that slips
   away), the Ember Drop Start menu, and a matching boot splash, sign-in, login and lock screen and
   drop-down notifications; ProtonDB ratings for games; gaming tuning (GameMode, NTSYNC, shader
   caches, lighter file indexing, low-memory handling); one-key game clips; a living wallpaper that
   animates; Night Light and Mute mic in Quick Settings with a taskbar mic indicator; Shut down and
   Restart that force-close stuck apps; and notification pop-ups that stay on screen
10. ~~**27.04 "Damson"**~~: Afterglow's own everyday apps. Afterglow Settings replaces KDE's System
   Settings (Sound, Network, Bluetooth, Appearance and more; other KDE modules in their own window),
   Afterglow Files (file manager with a Games view), the Ember Line taskbar and the Afterglow menu
   Start button (27.03.5 and 27.03.6), and end-of-life app notices in Afterglow Updates
11. After 27.02: automatic VM test of every build in CI, ~~a one-click rollback in Afterglow Updates~~
   (27.02.2), ~~a desktop Game Mode toggle in Quick Settings~~ (27.01.3), and ~~the Horizon
   taskbar~~ (27.02.9)
12. ~~A built-in fix for crackling game audio~~ (26.12.5). ~~Smaller updates~~ (26.12.6: the image is
   split into ~96 layers grouped by package, so an update only downloads the packages that changed;
   the first update after 26.12.6 is still a full download). Also planned:
   ~~**Afterglow Backup**~~ (27.02.3: scheduled backups of your files, game saves and app settings to a drive or
   server, with one-click restore from Afterglow Welcome on a fresh install)
13. Next ideas:
    - ~~**Controller hub**~~ (26.12.7: Afterglow Controllers)
    - ~~**What's new card:** after an update, a small card with what changed and a link to roll back~~
      (27.02.2: highlights come from `system_files/usr/share/afterglow/whats-new.md`)
    - ~~**Storage cleaner:**~~ (27.02.3: Afterglow Storage) old deployments, unused Flatpak runtimes, Steam shader caches and leftover
      Proton prefixes, freed with one click
    - **Per-game profiles:** frame cap, FSR, HDR, MangoHud and CPU priority per game, without
      editing Steam launch options
