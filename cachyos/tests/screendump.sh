#!/usr/bin/bash
# Save what the virtual machine behind /tmp/monitor shows: screendump.sh FILE.png
# or press a key in it: screendump.sh --press KEY
[ "$1" = --press ] && command="sendkey $2" || command="screendump /tmp/screen.ppm"
python3 - "$command" <<'P'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/monitor"); time.sleep(.3)
s.sendall((sys.argv[1] + "\n").encode()); time.sleep(1.5)
P
[ "$1" = --press ] || pnmtopng /tmp/screen.ppm > "$1" 2>/dev/null
