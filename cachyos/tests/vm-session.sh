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
# Exercise real PipeWire/PulseAudio streams in the disposable VM, without moving
# any stream, setting the default device, or changing the sound card profile.
mixer_playback_test() {
    python3 - <<'PY'
import json
import subprocess
import time

def run(*args):
    return subprocess.check_output(args, text=True, timeout=10).strip()

def routing():
    cards = json.loads(run("pactl", "--format=json", "list", "cards"))
    return (run("pactl", "get-default-sink"), run("pactl", "get-default-source"),
            run("pactl", "get-sink-volume", "@DEFAULT_SINK@"),
            run("pactl", "get-sink-mute", "@DEFAULT_SINK@"),
            [(card["name"], card["active_profile"]) for card in cards])

def streams():
    data = json.loads(run("/usr/libexec/halflight-mixer", "list"))
    assert data["available"], data
    return {stream["name"]: stream for stream in data["streams"]}

names = ("Halflight mixer test A", "Halflight mixer test B")
before = routing()
players = []
try:
    for name in names:
        players.append(subprocess.Popen(
            ["pacat", "--playback", "--raw", "--client-name=" + name,
             "--property=application.name=" + name, "/dev/zero"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
    for _ in range(20):
        initial = streams()
        if all(name in initial for name in names):
            break
        time.sleep(0.5)
    else:
        raise AssertionError("Could not discover both playback streams")
    first, second = (initial[name] for name in names)
    run("/usr/libexec/halflight-mixer", "volume", str(first["id"]), "35")
    run("/usr/libexec/halflight-mixer", "mute", str(first["id"]))
    updated = streams()
    assert updated[names[0]]["level"] == 35, updated
    assert updated[names[0]]["muted"] != first["muted"], updated
    assert updated[names[1]] == second, updated
    assert routing() == before, "Default devices, master volume or profiles changed"
    print("Two playback streams controlled independently; routing unchanged.")
finally:
    for player in players:
        player.terminate()
    for player in players:
        try:
            player.wait(timeout=5)
        except subprocess.TimeoutExpired:
            player.kill()
            player.wait()
PY
}
check "per-application mixer leaves other streams and audio routing alone" mixer_playback_test
check "shortcuts for the control centre and the bell" bash -c 'grep -n "Meta+C\|Meta+N" ~/.config/kglobalshortcutsrc; [ "$(grep -c "^activate widget.*=Meta+[CN]," ~/.config/kglobalshortcutsrc)" = 2 ]'
check "the FPS switch" bash -c '/usr/libexec/halflight-fps on; /usr/libexec/halflight-fps status | grep "\"on\": true" && /usr/libexec/halflight-fps off; ! /usr/libexec/halflight-fps status | grep "\"on\": true"'
# ---- Game mode, with a pretend Steam game. A virtual machine has no Fast, so the power
# service is told to pretend it does.
sudo mkdir -p /run/systemd/system/power-profiles-daemon.service.d
printf '[Service]\nEnvironment=POWER_PROFILE_DAEMON_FAKE_DRIVER=1\n' | sudo tee /run/systemd/system/power-profiles-daemon.service.d/fake.conf > /dev/null
sudo systemctl daemon-reload; sudo systemctl restart power-profiles-daemon; sleep 2
g=~/.local/share/Steam; had=$([ -e "$g" ] && echo yes); mkdir -p "$g/steamapps" /tmp/game; echo 'while :; do sleep 1; done' > /tmp/game/SteamLaunch
printf '"appid" "900000"\n"name" "Saltmere"\n' > "$g/steamapps/appmanifest_900000.acf"
play() { (cd /tmp/game; exec -a "$g/ubuntu12_32/reaper" bash SteamLaunch AppId=900000 -- game) & game=$!; sleep 12; }
quit() { kill $game; sleep 12; }
speed() { powerprofilesctl get; }
gaming() { # gaming SPEED true|false
    s=$(speed); q=$(busctl --user get-property org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications Inhibited)
    st=$(/usr/libexec/halflight-game-mode status); echo "wanted $1 $2, got: $s, quiet $q, $st"
    [ "$s" = "$1" ] && [ "$q" = "b $2" ] && grep -q "\"playing\": $2" <<< "$st"; }
export g; export -f speed gaming
powerprofilesctl set balanced
check "game mode is running and off" gaming balanced false
play
check "a game turns on Fast and quiet" gaming performance true
check "it knows the game" bash -c '/usr/libexec/halflight-game-mode status | grep "\"game\": \"Saltmere\""'
notify-send -a Discord -i discord Maya "Still there?"; sleep 2; shot 3f-playing-quiet
say "PRESS meta_l-c"; sleep 7; shot 3g-playing-control-centre; say "PRESS meta_l-c"; sleep 2
sudo systemctl start --no-block afterglow-updates-download.service; sleep 6
check "updates wait for the game" bash -c 'systemctl show -P ActiveState afterglow-updates-download.service | grep activating && ! pgrep -x checkupdates'
pid=$(systemctl --user show -P MainPID halflight-game-mode.service); kill -9 "$pid"; sleep 2
check "if it crashes, everything goes back" gaming balanced false
sleep 18; check "and it picks the game up again" gaming performance true
systemctl --user restart plasma-plasmashell; sleep 20
check "it stays quiet when the taskbar restarts" gaming performance true
/usr/libexec/halflight-game-mode off; sleep 2
check "switching it off works during a game" gaming balanced false
/usr/libexec/halflight-game-mode on; sleep 8
check "and on again" gaming performance true
quit; shot 3h-after-game
check "quitting puts everything back" gaming balanced false
for _ in $(seq 24); do systemctl is-active -q afterglow-updates-download.service || [ "$(systemctl show -P ActiveState afterglow-updates-download.service)" = activating ] || break; sleep 5; done
check "the waiting update went ahead" bash -c 'journalctl -b -u afterglow-updates-download.service --no-pager -o cat | tail -8 | tee /tmp/download; grep "^Finished" /tmp/download'
play; powerprofilesctl set power-saver; sleep 7
check "a speed picked during the game wins" gaming power-saver true
notify-send -a Discord -i discord Maya "Still there?"; sleep 1
quit; shot 3i-missed-while-playing
check "and stays after it" gaming power-saver false
powerprofilesctl set balanced; journalctl --user -b -u halflight-game-mode --no-pager -o cat | tail -20 | sed 's/^/game mode: /' > /dev/ttyS0
afterglow-settings games > /tmp/games.log 2>&1 & sleep 12; for _ in 1 2 3; do say "PRESS pgdn"; sleep 2; done; shot 3j-settings-games; pkill -f /usr/lib/lumen; sleep 1
check "the Games page has no errors" bash -c 'cat /tmp/games.log; ! grep -i "GamesPage.*\(error\|not defined\|undefined\)" /tmp/games.log'
rm -r /tmp/game "$g/steamapps/appmanifest_900000.acf"; [ "$had" ] || rm -r "$g"
sudo rm -r /run/systemd/system/power-profiles-daemon.service.d; sudo systemctl daemon-reload; sudo systemctl restart power-profiles-daemon
# ---- Game doctor, with a pretend Steam, two pretend Protons and a game that crashes.
s=~/.local/share/Steam; d=/tmp/doctor; had=$([ -e "$s" ] && echo yes); had2=$([ -e ~/.steam ] && echo yes); mkdir -p $d "$s/logs" "$s/config" "$s/appcache/librarycache/900000" ~/.steam ~/.local/state/halflight
for v in 10 11; do mkdir -p "$s/steamapps/common/Proton $v.0"; touch "$s/steamapps/common/Proton $v.0/proton"; echo "1 proton-$v.0-1" > "$s/steamapps/common/Proton $v.0/version"; done
printf '"appid" "900000"\n"name" "Saltmere"\n"installdir" "Saltmere"\n' > "$s/steamapps/appmanifest_900000.acf"
cp /usr/local/share/covers/0.jpg "$s/appcache/librarycache/900000/library_hero.jpg"
printf '"InstallConfigStore"\n{\n\t"Software"\n\t{\n\t\t"Valve"\n\t\t{\n\t\t\t"Steam"\n\t\t\t{\n\t\t\t\t"cip"\t\t"1"\n\t\t\t}\n\t\t}\n\t}\n}\n' > "$s/config/config.vdf"; cp "$s/config/config.vdf" $d/config.before
touch "$s/logs/console-linux.txt"
echo "{\"900000\": {\"title\": \"Saltmere\", \"root\": \"$s\", \"good\": {\"at\": $(($(date +%s) - 260000)), \"tool\": {\"id\": \"proton_10\", \"name\": \"Proton 10\", \"version\": \"proton-10.0-1\"}, \"driver\": \"\"}}}" > ~/.local/state/halflight/game-doctor.json
cat > $d/SteamLaunch <<'G'
sleep "$(cat /tmp/doctor/seconds)"; [ -e /tmp/doctor/crash ] && echo "wine: Unhandled page fault on read access to 0000000000000000" >> ~/.local/share/Steam/logs/console-linux.txt; exit 0
G
cp "$(command -v sleep)" $d/steam
# It starts the game with the Proton in config.vdf, 11 when there is none.
sudo tee /usr/local/bin/steam > /dev/null <<'G'
#!/usr/bin/bash
echo "$*" >> /tmp/doctor/asked; s=~/.local/share/Steam
[ "$1" = -shutdown ] && { sleep 2; kill "$(cat ~/.steam/steam.pid)"; exit; }
/tmp/doctor/steam 9999 & echo $! > ~/.steam/steam.pid
v=$(grep -o 'proton_1[01]' "$s/config/config.vdf" | head -1); v=${v#proton_}
cd /tmp/doctor; exec -a "$s/ubuntu12_32/reaper" bash SteamLaunch AppId=900000 -- "$s/steamapps/common/Proton ${v:-11}.0/proton" waitforexitandrun game.exe &
wait
G
sudo chmod +x /usr/local/bin/steam
begin() { (steam steam://rungameid/900000 > /dev/null 2>&1 &); }
doctor() { /usr/libexec/halflight-game-doctor status | tee /tmp/doctor/status; }
export s d; export -f doctor
echo 25 > $d/seconds; begin; sleep 30
check "quitting a game shows nothing" bash -c 'sleep 8; doctor | grep "\"trouble\": \[\]"'
kill "$(cat ~/.steam/steam.pid)"; sleep 2
touch $d/crash; begin; sleep 41; shot 3k-doctor-card
check "a crash is explained, with a fix" bash -c 'doctor; grep "It last ran well with Proton 10" $d/status && grep "\"fixable\": true" $d/status'
say "CLICK 1335 803"; sleep 6; shot 3l-doctor-why
start; sleep 6; shot 3m-doctor-start; start; sleep 3
/usr/libexec/halflight-game-doctor why 900000 & sleep 5; : > $d/asked; say "CLICK 1165 803"; sleep 6; shot 3n-doctor-fixing; sleep 6
check "the fix closes Steam, picks Proton 10 and starts the game" bash -c 'cat $d/asked "$s/config/config.vdf"; grep -q -- -shutdown $d/asked && grep -q rungameid/900000 $d/asked && grep -q proton_10 "$s/config/config.vdf" && pgrep -af "Proton 10.0/proton"'
sleep 32; shot 3o-doctor-again
check "when that didn't help, it says so" bash -c 'doctor; grep "didn.t help" $d/status && ! grep "Trying Proton 11" $d/status'
kill "$(cat ~/.steam/steam.pid)"; sleep 8
check "and Steam's settings are as they were" diff $d/config.before "$s/config/config.vdf"
journalctl --user -b --no-pager -o cat | grep -i "doctor" | tail -30 | sed 's/^/doctor: /' > /dev/ttyS0
sudo rm /usr/local/bin/steam; rm -r $d ~/.local/state/halflight/game-doctor.json "$s/steamapps/common/Proton 1"[01].0 "$s/steamapps/appmanifest_900000.acf"; [ "$had" ] || rm -r "$s"; [ "$had2" ] || rm -r ~/.steam
# ----
sudo rm /run/afterglow/updating; pkill dolphin; pkill konsole; sleep 8
# ---- The updates icon: there while something waits, and nowhere when nothing does.
state=~/.cache/afterglow/updates-state.json; mkdir -p ~/.cache/afterglow; systemctl --user stop afterglow-updates-check.timer
waiting='{"available": true, "restart": true, "summary": "Restart to finish updating.", "time": 1}'
echo "$waiting" > $state; sleep 65; shot 4a-update-waiting
touch -d yesterday $state; systemctl --user restart plasma-plasmashell; sleep 20
check "a restart clears the updates icon" bash -c "! ls $state"
say "CLICK 1257 880"; sleep 12; shot 4b-no-updates; say "PRESS esc"; sleep 2
echo "$waiting" > $state; mkdir -p ~/.config/afterglow; afterglow-updates --check > /tmp/background 2>&1 & sleep 60
check "an old result is checked again" bash -c "cat $state /tmp/background; ! grep '\"time\": 1}' $state"
systemctl --user start afterglow-updates-check.timer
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
check "the desktop is the only thing to sign in to" bash -c 'ls /usr/share/wayland-sessions /usr/share/xsessions 2>/dev/null | grep "desktop$" | tee /tmp/sessions; [ "$(cat /tmp/sessions)" = plasma.desktop ]'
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
