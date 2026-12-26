# Halflight OS

The Afterglow desktop on [CachyOS](https://cachyos.org), without the immutable base, and
with a calmer look called Dusk: a still sunset, a taskbar with Start and the apps in the middle, no glow.

## Install

1. Install CachyOS with **KDE Plasma**, **Btrfs** and the **Limine** boot loader (the
   defaults). Btrfs is what makes restore points possible.
2. In a terminal:

   ```
   git clone https://github.com/ej93048-cpu/afterglow-os
   afterglow-os/cachyos/install.sh
   ```
3. Restart.

To go back to plain CachyOS, remove `halflight-desktop` with pacman and pick the CachyOS
theme in System Settings.

## Updates

GitHub Actions (`.github/workflows/halflight.yml`) builds and tests the packages. From
`main` they are published as a pacman repository in the `halflight` release, which
`install.sh` adds to `/etc/pacman.conf`. Halflight Updates installs them together with
CachyOS's own updates and saves a restore point first. The packages aren't signed yet.

## What's here

| | |
|---|---|
| `stage.py` | Decides which shared files from `system_files/` are used and changes them for CachyOS |
| `overlay/` | Files only Halflight has: the pacman backends, the Dusk theme and the taskbar |
| `PKGBUILD`, `build-repo.sh` | The package and its repository |
| `upgrade/` | Moves an Afterglow OS PC to Halflight without erasing it (see `MOVING.md`) |
| `tests/` | Checks that run inside a CachyOS container on GitHub |

Commands, app IDs and settings folders keep the name `afterglow`, so a backup made on
Afterglow OS restores here.
