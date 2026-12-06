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
| `system_files/usr/share/afterglow/flatpaks.list` | Apps installed from Flathub on first boot |
| `Makefile` | `make image`, `make iso`, `make vm`, `make run`, `make release` |

## What's in it so far

- **Base:** Universal Blue `kinoite-main` (Fedora KDE Plasma, codecs included)
- **Gaming:** Steam, Gamescope, GameMode, MangoHud, vkBasalt, GOverlay, Lutris, 32-bit Mesa/Vulkan
- **First boot:** Heroic Games Launcher, ProtonUp-Qt, Flatseal from Flathub
- **Tuning:** split-lock mitigation off, high `vm.max_map_count`, low swappiness
- **Desktop:** Afterglow Neon theme, centered floating taskbar, custom Start menu with a Servers tab
  (`~/.config/afterglow/servers.json`: status, web UI, SSH, wake and shut down)
- **Now Playing:** a glowing pill above the taskbar while music plays (art, song, controls), for
  Spotify, Downtify, YouTube and any other player; fades away when you pause
- **Branding:** shows as "Afterglow OS 26.12 (Amethyst)" (`ID` and `VERSION_ID` stay Fedora's for compatibility)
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

Releases are `YY.MM` plus a codename, e.g. **26.12 "Amethyst"**. `make release` starts the next one:
a new month gets the next codename (27.01 "Byzantium"), a second release in the same month is a
point release with the same codename (26.12.1). Images are tagged both `latest` and the version.

## Roadmap

1. ~~Base image + gaming stack~~
2. ~~Theme and branding~~ (boot splash still to do)
3. Console mode (Gamescope + Steam Big Picture session)
4. ~~NVIDIA edition~~ (needs a bare-metal test)
5. Welcome app / first-run setup
6. CI on GitHub Actions to publish images so installed systems update automatically
