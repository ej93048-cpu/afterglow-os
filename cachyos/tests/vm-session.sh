#!/usr/bin/bash
# Runs inside desktop-test.sh's virtual machine after signing in. A line "SHOT name" on the
# serial port asks for a picture; the last line is "TEST passed" or "TEST failed".
say() { echo "$*" > /dev/ttyS0; }
shot() { say "SHOT $1"; sleep 6; }
failed=0
check() { local what="$1"; shift; if "$@" > /tmp/check 2>&1; then say "ok: $what"; else failed=1; say "NOT OK: $what"; sed 's/^/    /' /tmp/check | tail -20 > /dev/ttyS0; fi; }
app() { "$2" >"/tmp/$2.log" 2>&1 & sleep 14; shot "$1"; kill $!; pkill -f "/usr/lib/$2"; sleep 2; tail -5 "/tmp/$2.log" | sed "s/^/$2: /" > /dev/ttyS0; }
start() { qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.activateLauncherMenu; }

sleep 40; pkill -f afterglow-welcome; sleep 2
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

afterglow-settings games > /tmp/games.log 2>&1 & sleep 12; for _ in 1 2 3; do say "PRESS pgdn"; sleep 2; done; shot 3p-settings; pkill -f /usr/lib/lumen
check "the Games page has no errors" bash -c 'cat /tmp/games.log; ! grep -i "GamesPage.*\(error\|not defined\|undefined\)" /tmp/games.log'
journalctl --user -b -u plasma-plasmashell --no-pager -o cat | grep -i "afterglow\|halflight\|error" | sort | uniq -c | tail -25 > /dev/ttyS0
[ $failed = 0 ] && say "TEST passed" || say "TEST failed"
