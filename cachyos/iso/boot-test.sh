#!/usr/bin/bash
# Start the installer image in a virtual machine and save pictures: boot-test.sh ISO OUT
# It opens the installer too, so the pictures show whether Halflight's changes load.
set -euo pipefail
iso="$1"; mkdir -p "$2"; out="$(cd "$2" && pwd)"
qemu-img create -q -f qcow2 /tmp/disk.qcow2 40G
qemu-system-x86_64 -enable-kvm -cpu host -m 8G -smp 4 -vga virtio -display none \
    -bios /usr/share/ovmf/OVMF.fd -cdrom "$iso" -drive file=/tmp/disk.qcow2,if=virtio \
    -nic user,model=virtio -monitor unix:/tmp/monitor,server,nowait -serial file:"$out/serial.log" &
vm=$!
trap 'kill $vm 2>/dev/null || true' EXIT
say() { python3 - "$1" <<'P'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/monitor"); time.sleep(.3)
s.sendall((sys.argv[1] + "\n").encode()); time.sleep(1)
P
}
picture() { say "screendump /tmp/s.ppm"; sleep 2; pnmtopng /tmp/s.ppm > "$out/$1.png" 2>/dev/null; }
sleep 8;  picture 1-boot-menu; say "sendkey ret"
sleep 100; picture 2-live
# KRunner, then the same command as the installer icon
say "sendkey alt-f2"; sleep 5
for k in c a l a m a r e s minus o n l i n e dot s h; do say "sendkey $k"; done
sleep 3; picture 3-typed; say "sendkey ret"
sleep 75; picture 4-installer
kill -0 $vm
