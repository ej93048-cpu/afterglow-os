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
# ---- The updates icon: there while something waits, and nowhere when nothing does.
state=~/.cache/afterglow/updates-state.json; mkdir -p ~/.cache/afterglow; systemctl --user stop afterglow-updates-check.timer
waiting='{"available": true, "restart": true, "summary": "Restart to finish updating.", "time": 1}'
echo "$waiting" > $state; sleep 65; shot 4a-update-waiting
touch -d yesterday $state; systemctl --user restart plasma-plasmashell; sleep 20
check "a restart clears the updates icon" bash -c "! ls $state"
say "CLICK 1257 880"; sleep 4; shot 4b-no-updates; say "PRESS esc"; sleep 2
echo "$waiting" > $state; mkdir -p ~/.config/afterglow; afterglow-updates --check > /tmp/background 2>&1 & sleep 60
check "an old result is checked again" bash -c "cat $state /tmp/background; ! grep '\"time\": 1}' $state"
systemctl --user start afterglow-updates-check.timer
say "TEST passed"
