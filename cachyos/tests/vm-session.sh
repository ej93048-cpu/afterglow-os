#!/usr/bin/bash
# Runs inside desktop-test.sh's virtual machine after signing in. A line "SHOT name" on the
# serial port asks for a picture; the last line is "TEST passed" or "TEST failed".
say() { echo "$*" > /dev/ttyS0; }
shot() { say "SHOT $1"; sleep 6; }
failed=0
check() { local what="$1"; shift; if "$@" > /tmp/check 2>&1; then say "ok: $what"; else failed=1; say "NOT OK: $what"; sed 's/^/    /' /tmp/check | tail -20 > /dev/ttyS0; fi; }
app() { "$2" >"/tmp/$2.log" 2>&1 & sleep 14; shot "$1"; kill $!; pkill -f "/usr/lib/$2"; sleep 2; tail -5 "/tmp/$2.log" | sed "s/^/$2: /" > /dev/ttyS0; }
start() { qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu; }

sleep 40; shot 1-first-sign-in
pkill -f afterglow-welcome; sleep 2; shot 2-desktop
start; sleep 6; shot 3-start; start; sleep 2
# The taskbar with apps open, something downloading, and a window filling the screen.
dolphin > /dev/null 2>&1 & konsole > /dev/null 2>&1 & sleep 10
sudo mkdir -p /run/afterglow; sudo touch /run/afterglow/updating; sleep 8; shot 3a-taskbar
qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut "Window Maximize"; sleep 3; shot 3b-taskbar-maximized
sudo rm /run/afterglow/updating; pkill dolphin; pkill konsole; sleep 8
app 4-updates afterglow-updates
app 5-storage afterglow-storage
app 6-settings afterglow-settings
app 7-files afterglow-files
app 8-backup afterglow-backup
app 9-system-settings systemsettings

# The lock screen as it is, then with the password box.
loginctl lock-session; sleep 8; shot 9a-locked; say "PRESS shift"; sleep 4; shot 9b-unlock; loginctl unlock-session; sleep 3

check "restore points can be read without being root" snapper --jsonout -c root list
check "checking for updates" env PYTHONPATH=/usr/lib/afterglow-updates python3 -c "import pacman_updates as u; t, e = u.check_system(); print(t, e); assert not e"
check "the updater runs" sudo /usr/libexec/afterglow-updates-admin system-update
check "it saved a restore point" bash -c 'snapper --jsonout -c root list | grep -q "\"number\": *1\b"'
check "colour scheme" bash -c '[ "$(kreadconfig6 --group General --key ColorScheme)" = HalflightDusk ]'
check "no failed services" bash -c '! systemctl --failed --plain --no-legend | grep .'
# Clips needs a real graphics card.
check "no failed user services" bash -c '! systemctl --user --failed --plain --no-legend | grep -v afterglow-clips | grep .'
check "no crashes" bash -c '! coredumpctl --no-legend list 2>/dev/null | grep .'
check "the browser and other apps arrive" timeout 240 sudo /usr/libexec/afterglow-flatpak-setup
check "Claude and Proton VPN are installed" bash -c 'command -v claude-desktop && flatpak info com.protonvpn.www'
ls /usr/share/applications /var/lib/flatpak/exports/share/applications | grep -i "claude\|proton\|heroic\|discord" | sed 's/^/app: /' > /dev/ttyS0
check "game apps are installed" bash -c 'for c in steam lutris umu-run wine gamescope mangohud goverlay; do command -v $c || exit 1; done; flatpak info com.heroicgameslauncher.hgl'
sleep 8; shot 10-apps-added
app 11-app-store plasma-discover
app 12-claude claude-desktop
start; sleep 6; shot 13-start-later; start
# People who had the plain taskbar get the islands with an update.
script() { qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$1"; }
script 'panels().forEach(function (b) { b.widgets().forEach(function (w) { if (w.type == "org.afterglow.islands" || w.type == "org.afterglow.nowplaying") w.remove(); }); b.addWidget("org.kde.plasma.panelspacer"); b.lengthMode = "fill"; b.floating = false; b.height = 44; });'
sleep 3; shot 14-old-taskbar
# Plasma runs new update scripts when it starts, so make it forget ours and start it again.
systemctl --user stop plasma-plasmashell; sleep 2
sed -i -E '/^performed=/s#[^,=]*halflight-islands\.js,?##' ~/.config/plasmashellrc
systemctl --user start plasma-plasmashell; sleep 15; shot 15-islands-update
check "the old taskbar becomes islands" bash -c 'grep -q "halflight-islands.js" ~/.config/plasmashellrc && [ "$(grep -c "^plugin=org.afterglow.islands" ~/.config/plasma-org.kde.plasma.desktop-appletsrc)" = 3 ]'
grep -A3 "^\[Updates" ~/.config/plasmashellrc | cut -c1-300 > /dev/ttyS0
journalctl --user -b -u plasma-plasmashell --no-pager -o cat | grep -i "afterglow\|halflight\|error" | sort | uniq -c | tail -25 > /dev/ttyS0
[ $failed = 0 ] && say "TEST passed" || say "TEST failed"
