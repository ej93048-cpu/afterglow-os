#!/usr/bin/bash
# Start the installer image in a virtual machine and save pictures: boot-test.sh ISO OUT
set -euo pipefail
iso="$1"; mkdir -p "$2"; out="$(cd "$2" && pwd)"
qemu-img create -q -f qcow2 /tmp/disk.qcow2 40G
qemu-system-x86_64 -enable-kvm -cpu host -m 8G -smp 4 -vga virtio -display none \
    -bios /usr/share/ovmf/OVMF.fd -cdrom "$iso" -drive file=/tmp/disk.qcow2,if=virtio \
    -nic user,model=virtio -monitor unix:/tmp/monitor,server,nowait -serial file:"$out/serial.log" &
vm=$!
trap 'kill $vm 2>/dev/null || true; "$(dirname "$0")/../tests/show-pictures.sh" "$out"' EXIT
say() { python3 - "$1" <<'P'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/monitor"); time.sleep(.3)
s.sendall((sys.argv[1] + "\n").encode()); time.sleep(1)
P
}
picture() { say "screendump /tmp/s.ppm"; sleep 2; pnmtopng /tmp/s.ppm > "$out/$1.png" 2>/dev/null; }
sleep 8;  picture 1-boot-menu; say "sendkey ret"
sleep 90; picture 2-live
# The installer opens by itself once it has fetched its newest version.
sleep 90; picture 3-installer
for n in 4 5; do say "sendkey alt-n"; sleep 8; picture $n-next; done
kill -0 $vm
