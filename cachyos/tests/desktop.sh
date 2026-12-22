#!/usr/bin/bash
# Starts the desktop on a virtual screen in a throwaway CachyOS container and saves
# pictures of it: desktop.sh OUT
set -uxo pipefail
[ -e /.dockerenv ] || { echo "only for a container"; exit 1; }
out="$(mkdir -p "$1" && cd "$1" && pwd)"; chmod 777 "$out"
pacman -S --noconfirm --needed xorg-server-xvfb imagemagick mesa vulkan-swrast noto-fonts dbus >/dev/null
id player >/dev/null 2>&1 || useradd -m player
Xvfb :99 -screen 0 1440x900x24 -ac >/dev/null 2>&1 & xvfb=$!
uid=$(id -u player); install -d -m 700 -o player /run/user/$uid
cat > /tmp/session.sh <<'S'
export HOME=/home/player XDG_RUNTIME_DIR=/run/user/$(id -u) XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=KDE
export KDE_FULL_SESSION=true KDE_SESSION_VERSION=6 LIBGL_ALWAYS_SOFTWARE=1 LANG=C.UTF-8 QT_LOGGING_RULES='*.debug=false'
export XDG_MENU_PREFIX=plasma- XDG_DATA_DIRS=/usr/local/share:/usr/share
for f in /etc/xdg/plasma-workspace/env/*.sh; do . "$f"; done
cd ~; mkdir -p .config/afterglow; touch .config/afterglow/welcome-done
DISPLAY=:99 KWIN_COMPOSE=Q kwin_wayland --x11-display :99 --width 1440 --height 900 --socket wayland-9 --no-lockscreen >$OUT/kwin.log 2>&1 &
export WAYLAND_DISPLAY=wayland-9 QT_QPA_PLATFORM=wayland
sleep 6
dbus-update-activation-environment --all
kbuildsycoca6 >/dev/null 2>&1
/usr/lib/kactivitymanagerd >/dev/null 2>&1 &
plasmashell --no-respawn >$OUT/plasmashell.log 2>&1 &
sleep 25
shot() { timeout 40 import -display :99 -window root "$OUT/$1.png"; }
shot 1-desktop
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu; sleep 5; shot 2-start
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu; sleep 2
afterglow-updates >$OUT/updates.log 2>&1 & sleep 25; shot 3-updates; pkill -f afterglow-updates; sleep 1
afterglow-settings >$OUT/settings.log 2>&1 & sleep 10; shot 4-settings; pkill -f lumen; sleep 1
afterglow-files >$OUT/files.log 2>&1 & sleep 10; shot 5-files
kill $(jobs -p) 2>/dev/null; true
S
OUT="$out" timeout 300 runuser -u player -- dbus-run-session bash /tmp/session.sh
kill $xvfb; ls -la "$out"; tail -n 40 "$out"/*.log
coredumpctl info 2>/dev/null | head -60
"$(dirname "$0")/show-pictures.sh" "$out"
test -s "$out/1-desktop.png"
