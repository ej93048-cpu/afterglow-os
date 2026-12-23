#!/usr/bin/bash
# Signs in inside desktop-test.sh's virtual machine: a wrong password first, then the right one.
say() { echo "$*" > /dev/ttyS0; }
shot() { say "SHOT $1"; sleep 6; }
keys() { for k in "$@"; do say "PRESS $k"; done; }
sleep 25; shot 0a-sign-in
keys shift; sleep 4; shot 0b-sign-in-password
keys d u s ret; sleep 6; for i in 1 2 3; do shot 0c-sign-in-wrong-$i; done
keys shift; keys right; sleep 5; shot 0d-sign-in-other; keys left; sleep 3
journalctl -b --no-pager -o cat _UID="$(id -u plasmalogin)" | grep -i "qml\|halflight\|error" | sort | uniq -c | tail -25 > /dev/ttyS0
keys d u s k ret
