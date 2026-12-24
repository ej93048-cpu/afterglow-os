#!/usr/bin/bash
# Starts the disk image from vm-image.sh in a virtual machine and saves pictures of the
# desktop: desktop-test.sh VM OUT
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; vm="$1"; mkdir -p "$2"; out="$(realpath "$2")"
log="$out/serial.log"; : > "$log"
qemu-system-x86_64 -enable-kvm -cpu host -m 8G -smp 4 -vga none -device virtio-vga,xres=1440,yres=900 -display none \
    -kernel "$vm/kernel" -initrd "$vm/initrd" -append "root=/dev/vda rootflags=subvol=@ rw console=tty0 console=ttyS0 quiet" \
    -drive file="$vm/disk.img",if=virtio,format=raw -nic user,model=virtio \
    -device virtio-tablet-pci -qmp unix:/tmp/qmp,server,nowait -monitor unix:/tmp/monitor,server,nowait -serial file:"$log" &
pid=$!
finish() {
    kill $pid 2>/dev/null || true
    tail -n 150 "$log" | tr -d '\r'
    "$here/show-pictures.sh" "$out"
}
trap finish EXIT
picture() { "$here/screendump.sh" "$out/$1.png"; }
click() {
    python3 -I - "$@" <<'P'
import json, socket, sys, time
x, y = int(sys.argv[1]) * 32767 // 1440, int(sys.argv[2]) * 32767 // 900
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/qmp"); f = s.makefile("rw"); f.readline()
def run(name, **arguments):
    f.write(json.dumps({"execute": name, "arguments": arguments}) + "\n"); f.flush()
    while "return" not in (reply := json.loads(f.readline())):
        if "error" in reply: sys.exit(str(reply))
def move(x, y):
    run("input-send-event", events=[{"type": "abs", "data": {"axis": a, "value": v}} for a, v in (("x", x), ("y", y))])
run("qmp_capabilities")
move(x - 900, y - 900); time.sleep(1); move(x, y); time.sleep(1)
for down in (True, False):
    run("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": "left"}}]); time.sleep(.1)
P
}
done=0; pressed=0; clicked=0
for ((i = 0; i < 1300; i++)); do
    sleep 1; kill -0 $pid
    mapfile -t shots < <(tr -d '\r' < "$log" | sed -n 's/^.*SHOT \([a-z0-9-]*\)$/\1/p')
    while (( done < ${#shots[@]} )); do picture "${shots[done]}"; done=$((done + 1)); done
    mapfile -t keys < <(tr -d '\r' < "$log" | sed -n 's/^.*PRESS \([a-z_-]*\)$/\1/p')
    while (( pressed < ${#keys[@]} )); do "$here/screendump.sh" --press "${keys[pressed]}"; pressed=$((pressed + 1)); done
    mapfile -t clicks < <(tr -d '\r' < "$log" | sed -n 's/^.*CLICK \([0-9]* [0-9]*\)$/\1/p')
    while (( clicked < ${#clicks[@]} )); do click ${clicks[clicked]} || echo "The click didn't work."; clicked=$((clicked + 1)); done
    if grep -q '^TEST passed' "$log"; then exit 0; fi
    if grep -q '^TEST failed' "$log"; then exit 1; fi
done
picture 0-stuck; echo "The desktop didn't finish in time."; exit 1
