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
# Start again with a few pretend games.
s=~/.local/share/Steam; had=$([ -e "$s" ] && echo yes); now=$(date +%s); n=0; played=""
mkdir -p "$s/steamapps" "$s/userdata/1/config" "$s/appcache/librarycache"
for g in Saltmere "Low Orbit City" "Red Meridian" Thornhollow; do
    id=90000$n; mkdir -p "$s/appcache/librarycache/$id"; cp "/usr/local/share/covers/$n.jpg" "$s/appcache/librarycache/$id/library_hero.jpg"
    printf '"AppState"\n{\n"appid" "%s"\n"name" "%s"\n}\n' $id "$g" > "$s/steamapps/appmanifest_$id.acf"
    played+="\"$id\" { \"LastPlayed\" \"$((now - n * 90000 - 4000))\" } "; n=$((n + 1))
done
echo "$played" > "$s/userdata/1/config/localconfig.vdf"
start; sleep 6; shot 3-start-games
# The last button is power: its menu has Shut down, Restart and Sign out.
say "PRESS shift-tab"; sleep 3; say "PRESS spc"; sleep 4; shot 3-start-power; say "PRESS esc"; sleep 3
say "PRESS esc"; sleep 3
[ "$had" ] || rm -r "$s"
# The taskbar with apps open, something downloading, and a window filling the screen.
dolphin > /dev/null 2>&1 & konsole > /dev/null 2>&1 & sleep 10
sudo mkdir -p /run/afterglow; sudo touch /run/afterglow/updating; sleep 8; shot 3a-taskbar
qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut "Window Maximize"; sleep 3; shot 3b-taskbar-maximized
# Cards for new notifications, the bell's list, and Do Not Disturb.
notify-send -a Discord -i discord -u normal -A reply=Reply -A read="Mark as read" Maya "Lobby is up, are you joining?" > /dev/null & sleep 1
notify-send -a Steam -i steam "Hades II is ready to play" "The download has finished." ; sleep 1
notify-send -a "Halflight Storage" -u critical "This drive is almost full" "Only 2 GB left on Games."; sleep 2; shot 3c-notifications
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript 'print(panels()[0].widgets("org.afterglow.notifications").length)' > /tmp/bell
check "one bell, and KDE's notifications are not in the tray" bash -c 'cat /tmp/bell; [ "$(cat /tmp/bell)" = 1 ] && ! grep "^extraItems=.*org.kde.plasma.notifications" ~/.config/plasma-org.kde.plasma.desktop-appletsrc'
qdbus6 org.kde.kglobalaccel /component/kwin invokeShortcut "Window Minimize"; say "PRESS meta_l-n"; sleep 5; shot 3d-notification-list; say "PRESS meta_l-n"; sleep 2
say "PRESS meta_l-c"; sleep 7; shot 3e-control-centre; say "PRESS meta_l-c"; sleep 2
check "shortcuts for the control centre and the bell" bash -c 'grep -n "Meta+C\|Meta+N" ~/.config/kglobalshortcutsrc; [ "$(grep -c "^activate widget.*=Meta+[CN]," ~/.config/kglobalshortcutsrc)" = 2 ]'
check "the FPS switch" bash -c '/usr/libexec/halflight-fps on; /usr/libexec/halflight-fps status | grep "\"on\": true" && /usr/libexec/halflight-fps off; ! /usr/libexec/halflight-fps status | grep "\"on\": true"'
sudo rm /run/afterglow/updating; pkill dolphin; pkill konsole; sleep 8
app 4-updates afterglow-updates
app 5-storage afterglow-storage
app 6-settings afterglow-settings
app 7-files afterglow-files
app 8-backup afterglow-backup
app 9-system-settings systemsettings

# The lock screen as it is, then with the password box.
loginctl lock-session; sleep 8; shot 9a-locked; say "PRESS shift"; sleep 4; shot 9b-unlock
for k in d u s ret; do say "PRESS $k"; done; sleep 8; shot 9c-unlock-wrong; sleep 4
sleep 5; say "PRESS shift"; sleep 2; say "CLICK 1191 838"; sleep 5; shot 9d-power-asks
# With that question open, the password still unlocks and Enter does not restart.
for k in shift d u s k ret; do say "PRESS $k"; done; sleep 12
check "the right password unlocks" bash -c '[ "$(loginctl show-session "$XDG_SESSION_ID" -p LockedHint --value)" = no ]'
loginctl unlock-session; sleep 2
check "the sign-in screen is in Dusk colours" sudo grep -r ColorScheme=HalflightDusk "$(getent passwd plasmalogin | cut -d: -f6)/.config"
check "the sign-in screen has Halflight's layout" grep -q org.halflight.hills /var/lib/halflight/qml/org/kde/plasma/workspace/loginlockscreen/Footer.qml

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
# People who had the first taskbar get the centred one with an update.
script() { qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$1"; }
script 'panels().forEach(function (b) { b.widgets().forEach(function (w) { if (w.type == "org.kde.plasma.panelspacer" || w.type == "org.afterglow.nowplaying" || w.type == "org.afterglow.notifications") w.remove(); }); b.addWidget("org.kde.plasma.panelspacer"); b.height = 44; });'
sleep 3; shot 14-old-taskbar
systemctl --user stop plasma-plasmashell; sleep 2; rm ~/.local/state/halflight/taskbar
systemctl --user start plasma-plasmashell; sleep 20; shot 15-taskbar-update
# Start and the apps have to be in the middle of the screen, not only in the settings.
check "the old taskbar gets Start and apps in the middle" bash -c 'out=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "var a, b; panels()[0].widgets().forEach(function (w) { if (w.type == \"org.afterglow.launcher\") a = w.geometry; if (w.type == \"org.kde.plasma.icontasks\") b = w.geometry; }); print(Math.round((a.x + b.x + b.width) / 2 - panels()[0].length / 2) + \" \" + Math.round(b.width))"); echo "off the middle by, width of the apps: $out"; read -r off width <<< "$out"; [ "${off#-}" -le 12 ] && [ "$width" -gt 200 ]'
start; sleep 5; shot 16-start-updated; start
notify-send -a Steam -i steam "Hades II is ready to play" "The download has finished."; sleep 2; shot 17-notification-updated
# PCs installed with CachyOS's boot splash get ours with an update.
printf '[Daemon]\nTheme=cachyos\nUseSimpledrm=1\n' | sudo tee /etc/plymouth/plymouthd.conf > /dev/null
check "an update changes the boot splash" bash -c 'sudo pacman -S --noconfirm halflight-desktop && [ "$(plymouth-set-default-theme)" = halflight ] && sudo lsinitcpio /boot/initramfs-linux-cachyos.img | grep -q themes/halflight/halflight.script && grep UseSimpledrm=1 /etc/plymouth/plymouthd.conf'
check "it leaves the start-up image alone when nothing changed" bash -c 'a=$(stat -c %Y /boot/initramfs-linux-cachyos.img); sudo pacman -S --noconfirm halflight-desktop; [ "$a" = "$(stat -c %Y /boot/initramfs-linux-cachyos.img)" ]'
journalctl --user -b -u plasma-plasmashell --no-pager -o cat | grep -i "afterglow\|halflight\|error" | sort | uniq -c | tail -25 > /dev/ttyS0
[ $failed = 0 ] && say "TEST passed" || say "TEST failed"
