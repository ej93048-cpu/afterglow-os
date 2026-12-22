#!/usr/bin/bash
# Turn an installed CachyOS (KDE Plasma) into Halflight, from a terminal:
#   ./cachyos/install.sh
# Adds Halflight's package source on GitHub, so later updates arrive with the system's own,
# and installs the desktop. When nothing has been published there yet, it builds the
# package from this checkout instead. Your files and installed apps stay as they are.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/edition.conf"

[ "$(id -u)" -ne 0 ] || { echo "Run this as your normal user; it asks for your password when needed."; exit 1; }
. /etc/os-release
[ "${ID:-}" = cachyos ] || { echo "This needs CachyOS (found ${PRETTY_NAME:-something else}). Install CachyOS with KDE Plasma first."; exit 1; }
command -v plasmashell >/dev/null || { echo "This needs the KDE Plasma desktop."; exit 1; }

# Let administrators see the restore points in Halflight Updates, and save one now.
if command -v snapper >/dev/null && sudo snapper -c root get-config >/dev/null 2>&1; then
    sudo snapper -c root set-config ALLOW_GROUPS=wheel SYNC_ACL=yes
    sudo snapper -c root create --type single --cleanup-algorithm number --userdata important=yes \
        --description "Before installing $OS_NAME"
else
    echo "Snapshots aren't set up on this PC, so updates won't have restore points."
fi

if curl -fsSLI --retry 2 "$REPO_URL/$REPO_NAME.db" >/dev/null 2>&1; then
    if ! grep -qxF "[$REPO_NAME]" /etc/pacman.conf; then
        # The packages aren't signed yet: pacman relies on GitHub's HTTPS and the checksums
        # in the package list.
        printf '\n[%s]\nSigLevel = Optional TrustAll\nServer = %s\n' "$REPO_NAME" "$REPO_URL" \
            | sudo tee -a /etc/pacman.conf >/dev/null
    fi
    sudo pacman -Syu --needed halflight-desktop
else
    echo "Nothing is published on GitHub yet: building from this checkout."
    sudo pacman -Syu --needed base-devel
    build="$(mktemp -d)"
    trap 'rm -rf "$build"' EXIT
    (cd "$here" && PKGDEST="$build" BUILDDIR="$build" makepkg -sf --noconfirm)
    sudo pacman -U "$build"/halflight-desktop-*.pkg.tar.*
fi
# Claude, and what its Cowork needs.
sudo pacman -S --needed claude-desktop qemu-system-x86 qemu-img edk2-ovmf virtiofsd
# Heroic, Brave, Discord and Proton VPN download in the background.
sudo systemctl start --no-block afterglow-flatpak-setup.service
echo
echo "Done. Restart your PC; the new desktop appears when you sign in."
