# Claude Desktop: Anthropic's official Linux app (Chat, Cowork and Claude Code), built
# into the image. Anthropic ships it only as a .deb for Ubuntu/Debian, so the build takes
# the newest .deb from their apt repository (checked against the repository's SHA-256)
# and puts its files where the package would: /usr/lib/claude-desktop, the claude-desktop
# command, its Start menu entry and icons. Everything lives under /usr, so it is part of
# the image: it updates with the OS, and rolling back the OS rolls it back too.
#
# The app's own updater is off on Linux (it expects the package manager to update it),
# so new versions arrive with the weekly image build. Sign-in and chats live in
# ~/.config/Claude and are untouched by updates.
#
# Fails the build if the download fails: publishing an image without Claude would
# remove it from every PC that updates. A failed build leaves the last image in place.

# Libraries the Electron app needs (most are already in the base image).
dnf5 install -y gtk3 nss alsa-lib libXScrnSaver libXtst libsecret libnotify \
    mesa-libgbm at-spi2-core xdg-utils

# Cowork runs its tasks in a small QEMU/KVM virtual machine with UEFI firmware and a
# virtiofs share. Fedora's edk2-ovmf also provides the /usr/share/OVMF paths the app
# looks for.
dnf5 install -y qemu-system-x86-core qemu-img edk2-ovmf virtiofsd

claude_tmp="$(mktemp -d)"
case "$(uname -m)" in
    x86_64) claude_arch=amd64 ;;
    aarch64) claude_arch=arm64 ;;
    *) echo "claude-desktop: unsupported architecture $(uname -m)"; exit 1 ;;
esac
claude_version="$(python3 -I /ctx/claude-desktop-fetch.py "$claude_arch" "$claude_tmp")"
test -x "$claude_tmp/usr/lib/claude-desktop/claude-desktop" || {
    echo "claude-desktop: package layout changed (no usr/lib/claude-desktop/claude-desktop)"; exit 1; }

# The apt signing key and repository entry are for apt; nothing here uses them.
rm -rf "$claude_tmp/usr/share/keyrings"
cp -a "$claude_tmp/usr/." /usr/
rm -rf "$claude_tmp"

# Electron's sandbox helper must be setuid root (the .deb records it; make sure).
chown root:root /usr/lib/claude-desktop/chrome-sandbox
chmod 4755 /usr/lib/claude-desktop/chrome-sandbox
test -e /usr/bin/claude-desktop || ln -s ../lib/claude-desktop/claude-desktop /usr/bin/claude-desktop

# Cowork needs to open /dev/kvm and /dev/vhost-vsock. Fedora already lets everyone use
# /dev/kvm; the uaccess tag also gives the signed-in user both devices without having
# to join the kvm group (which an image can't do for existing accounts).
mkdir -p /usr/lib/udev/rules.d
cat > /usr/lib/udev/rules.d/70-afterglow-cowork.rules <<'RULES'
# Afterglow OS: let the signed-in user run Claude Cowork's virtual machine.
KERNEL=="kvm", TAG+="uaccess"
KERNEL=="vhost-vsock", TAG+="uaccess"
RULES
echo "vhost_vsock" > /usr/lib/modules-load.d/afterglow-cowork.conf

echo "==> claude-desktop: ${claude_version}"
