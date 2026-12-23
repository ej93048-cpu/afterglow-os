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
pkill -f afterglow-welcome; sleep 2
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
# ----
check "no failed services" bash -c '! systemctl --failed --plain --no-legend | grep .'
check "no failed user services" bash -c '! systemctl --user --failed --plain --no-legend | grep -v afterglow-clips | grep .'
[ $failed = 0 ] && say "TEST passed" || say "TEST failed"
