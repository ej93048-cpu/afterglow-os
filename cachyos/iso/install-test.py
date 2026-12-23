#!/usr/bin/python3
"""Install Halflight from the USB image in a virtual machine, the way a person would, then
start the installed PC and sign in: install-test.py ISO REPO OUT

It finds buttons by reading the screen (tesseract). The packages come from REPO instead of
the ones published on GitHub, so a build can be tested before it is published.
"""
import base64
import functools
import http.server
import json
import shutil
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

ISO, REPO, OUT = (Path(a).resolve() for a in sys.argv[1:4])
OUT.mkdir(parents=True, exist_ok=True)
PASSWORD = "dusk-4821-pass"
W, H = 1280, 800
SERIAL = OUT / "serial.log"
KEYS = {" ": "spc", "-": "minus", ".": "dot"}


def credential(name, text):
    """systemd reads these from the virtual machine's firmware; a real PC has none."""
    return ["-smbios", f"type=11,value=io.systemd.credential.binary:{name}={base64.b64encode(text.encode()).decode()}"]


UNIT = r"""[Unit]
Description=Use the packages under test and send the logs to the serial port
Before=display-manager.service
[Service]
ExecStartPre=/usr/bin/sed -i "s|^Server = https://github.com/.*/halflight$|Server = http://10.0.2.2:8000|" /etc/pacman-more.conf
ExecStart=/usr/bin/bash -c "journalctl -f -n 0 -o cat SYSLOG_IDENTIFIER=systemd-coredump > /dev/ttyS0 & tail -n +1 -F /home/liveuser/halflight-live.log /home/liveuser/cachy-install.log /root/.cache/calamares/session.log > /dev/ttyS0 2>/dev/null"
"""


class Machine:
    def __init__(self):
        disk, efi = Path("/tmp/disk.qcow2"), Path("/tmp/efivars.fd")
        subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", disk, "40G"], check=True)
        shutil.copy("/usr/share/OVMF/OVMF_VARS_4M.fd", efi)
        self.proc = subprocess.Popen([
            "qemu-system-x86_64", "-enable-kvm", "-machine", "q35", "-cpu", "host", "-m", "8G", "-smp", "4",
            "-vga", "none", "-device", f"virtio-vga,xres={W},yres={H}", "-display", "none",
            "-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd",
            "-drive", f"if=pflash,format=raw,file={efi}",
            "-drive", f"file={disk},if=none,id=hd,cache=unsafe", "-device", "virtio-blk-pci,drive=hd,bootindex=0",
            "-drive", f"file={ISO},if=none,id=cd,media=cdrom,readonly=on", "-device", "ide-cd,drive=cd,bootindex=1",
            "-device", "qemu-xhci", "-device", "usb-tablet", "-nic", "user,model=virtio",
            "-qmp", "unix:/tmp/qmp,server,nowait", "-serial", f"file:{SERIAL}",
            *credential("systemd.extra-unit.halflight-test.service", UNIT),
            *credential("systemd.unit-dropin.multi-user.target", "[Unit]\nWants=halflight-test.service\n")])
        for _ in range(50):
            try:
                self.sock = socket.socket(socket.AF_UNIX)
                self.sock.connect("/tmp/qmp")
                break
            except OSError:
                time.sleep(.2)
        self.lines = self.sock.makefile()
        self.lines.readline()
        self.qmp("qmp_capabilities")

    def qmp(self, command, **args):
        self.sock.sendall(json.dumps({"execute": command, "arguments": args}).encode() + b"\n")
        while True:
            answer = json.loads(self.lines.readline())
            if "error" in answer:
                raise RuntimeError(answer["error"])
            if "return" in answer:
                return answer["return"]

    def screen(self):
        self.qmp("screendump", filename="/tmp/screen.ppm")
        return "/tmp/screen.ppm"

    def shot(self, name, last=False):
        """Save the screen, or with last the one that was just read."""
        subprocess.run(["convert", "/tmp/screen.ppm" if last else self.screen(), OUT / f"{name}.png"], check=True)
        print("picture:", name, flush=True)

    def words(self):
        """[(line, word, x, y)] on the screen, at the middle of each word."""
        self.screen()
        size = subprocess.run(["identify", "-format", "%w", "/tmp/screen.ppm"], capture_output=True, text=True).stdout
        self.width = int(size)
        # Light text on dark reads best turned around and enlarged.
        subprocess.run(["convert", "/tmp/screen.ppm", "-colorspace", "Gray", "-negate", "-resize", "300%", "/tmp/ocr.png"], check=True)
        table = subprocess.run(["tesseract", "/tmp/ocr.png", "-", "--psm", "11", "tsv"], capture_output=True, text=True).stdout
        found = []
        for row in table.splitlines()[1:]:
            c = row.split("\t")
            if len(c) == 12 and c[11].strip():
                left, top, width, height = map(int, c[6:10])
                found.append((tuple(c[1:5]), c[11].strip().lower(), (left + width / 2) / 3, (top + height / 2) / 3))
        return found

    def find(self, text):
        want, words = text.lower().split(), self.words()
        for i in range(len(words) - len(want) + 1):
            part = words[i:i + len(want)]
            if all(w in p[1] for w, p in zip(want, part)) and len({p[0] for p in part}) == 1:
                return part[0][2], part[0][3]
        return None

    def wait(self, *texts, seconds=40, every=2):
        """Wait until one of the texts is on the screen; gives (text, x, y)."""
        end = time.time() + seconds
        while time.time() < end:
            for text in texts:
                at = self.find(text)
                if at:
                    return (text, *at)
            time.sleep(every)
        self.shot("stuck")
        print("On the screen:", " ".join(w[1] for w in self.words()))
        sys.exit(f"Not on the screen after {seconds} seconds: {' / '.join(texts)}")

    def click(self, x, y):
        height = H if self.width == W else self.width * H / W
        self.qmp("input-send-event", events=[
            {"type": "abs", "data": {"axis": "x", "value": int(x / self.width * 32767)}},
            {"type": "abs", "data": {"axis": "y", "value": int(y / height * 32767)}}])
        for down in (True, False):
            time.sleep(.15)
            self.qmp("input-send-event", events=[{"type": "btn", "data": {"button": "left", "down": down}}])
        time.sleep(1)

    def keys(self, *names):
        self.qmp("send-key", keys=[{"type": "qcode", "data": n} for n in names])
        time.sleep(.12)

    def type(self, text):
        for c in text:
            self.keys(*(["shift", c.lower()] if c.isupper() else [KEYS.get(c, c)]))

    def next(self):
        time.sleep(1)
        self.keys("alt", "n")
        time.sleep(2)


def serve():
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(REPO))
    handler.log_message = lambda *a: None
    threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", 8000), handler).serve_forever, daemon=True).start()


def install(pc):
    pc.wait("Install Halflight", seconds=60, every=1)
    pc.shot("01-boot-menu", last=True)
    pc.keys("ret")
    pc.wait("Getting the installer", "Welcome to", seconds=240)
    pc.shot("02-live-desktop")
    pc.wait("Welcome to", seconds=420, every=5)
    time.sleep(3)
    pc.shot("03-welcome"); pc.next()
    pc.wait("Region"); pc.shot("04-location"); pc.next()
    pc.wait("Keyboard model"); pc.shot("05-keyboard"); pc.next()
    pc.wait("Starts Halflight"); pc.shot("06-boot-loader"); pc.next()
    _, x, y = pc.wait("Erase disk", seconds=60)
    pc.shot("07-disk"); pc.click(x, y); time.sleep(2)
    pc.shot("08-disk-chosen"); pc.next()
    pc.wait("Halflight desktop"); pc.shot("09-packages"); pc.next()
    _, x, y = pc.wait("your name"); pc.click(x, y + 32); pc.type("Sam")
    _, x, y = pc.wait("Choose a password"); pc.click(x, y + 32)
    pc.type(PASSWORD); pc.keys("tab"); pc.type(PASSWORD); time.sleep(1)
    pc.shot("10-account"); pc.next()
    pc.wait("overview"); pc.shot("11-summary")
    pc.keys("alt", "i"); time.sleep(2); pc.shot("12-confirm")
    pc.wait("not be able to undo"); pc.keys("ret")
    time.sleep(20); pc.shot("13-installing")
    text, *_ = pc.wait("All done", "Installation Failed", "Setup Failed", "restart now", seconds=1800, every=10)
    pc.shot("14-finished")
    if "failed" in text.lower():
        sys.exit("The installation failed.")


def first_start(pc):
    pc.qmp("system_reset")
    # The boot menu, then the splash until the sign-in screen: keep the pictures that differ.
    for i in range(24):
        time.sleep(1.5); pc.shot(f"15-start-{i:02}")
    shots = [OUT / f"15-start-{i:02}.png" for i in range(24)]
    for before, shot in zip(shots, shots[1:]):
        if before.read_bytes() == shot.read_bytes():
            before.unlink()
    time.sleep(50); pc.shot("16-sign-in")
    pc.type(PASSWORD); pc.keys("ret")
    time.sleep(60); pc.shot("17-first-sign-in")
    if not pc.find("Halflight"):
        sys.exit("Halflight's Welcome didn't open after signing in.")


serve()
machine = Machine()
try:
    install(machine)
    first_start(machine)
    print("Installed, started and signed in.")
finally:
    machine.proc.kill()
    subprocess.run(["bash", "-c", "tail -c 60000 \"$1\" | tr -d '\\r' | tail -n 250", "-", SERIAL])
    subprocess.run([Path(__file__).resolve().parent.parent / "tests/show-pictures.sh", OUT])
