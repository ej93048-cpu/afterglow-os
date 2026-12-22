#!/usr/bin/bash
# Save what the virtual machine behind /tmp/monitor shows: screendump.sh FILE.png
python3 - "screendump /tmp/screen.ppm" <<'P'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/monitor"); time.sleep(.3)
s.sendall((sys.argv[1] + "\n").encode()); time.sleep(1.5)
P
pnmtopng /tmp/screen.ppm > "$1" 2>/dev/null
