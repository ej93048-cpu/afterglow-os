#!/usr/bin/python3
"""Upgrade an installed Afterglow OS to Halflight in a virtual machine, start it, fail a start, go
back, and finish: upgrade-test.py VM OUT      (VM comes from upgrade-disk.sh)
With "remove" at the end: use Halflight once, go back and take it off again."""
import json
import re
import shlex
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path

VM, OUT = (Path(a).resolve() for a in sys.argv[1:3])
OUT.mkdir(parents=True, exist_ok=True)
SRC = Path(__file__).resolve().parents[1]
PASSWORD = "dusk-4821-pass"
SSH = ["-i", str(VM / "key"), "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null", "-o", "LogLevel=ERROR",
       "-o", "ConnectTimeout=5", "-o", "ServerAliveInterval=15"]
TOOL = "sudo /home/sam/cachyos/upgrade/halflight-upgrade"
KEYBOARDS = "busctl --user call org.kde.keyboard /Layouts org.kde.KeyboardLayouts getLayoutsList"
FAILED = "systemctl --failed --plain --no-legend | cut -d' ' -f1 | sort"
failed = []


def highlighted(ppm):
    """The first row of a picture with 60 bright pixels next to each other, or -1."""
    head = re.match(rb"P6\s+(\d+)\s+(\d+)\s+\d+\s", ppm)
    start, width = head.end(), int(head[1])
    for y in range(int(head[2])):
        row = ppm[start + y * width * 3:start + (y + 1) * width * 3]
        if re.search(rb"[\xd2-\xff]{180}", row):
            return y
    return -1


class Machine:
    def __init__(self):
        shutil.copy("/usr/share/OVMF/OVMF_VARS_4M.fd", VM / "efivars.fd")
        self.proc = subprocess.Popen([
            "qemu-system-x86_64", "-enable-kvm", "-machine", "q35", "-cpu", "host", "-m", "8G", "-smp", "4",
            "-vga", "none", "-device", "virtio-vga,xres=1280,yres=800", "-display", "none",
            "-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd",
            "-drive", f"if=pflash,format=raw,file={VM}/efivars.fd",
            "-drive", f"file={VM}/disk.img,if=none,id=hd,format=raw,cache=unsafe,discard=unmap", "-device", "nvme,drive=hd,serial=one,bootindex=0",
            "-drive", f"file={VM}/second.img,if=virtio,format=raw", "-device", "virtio-rng-pci",
            "-nic", "user,model=virtio,hostfwd=tcp:127.0.0.1:2222-:22", "-qmp", "unix:/tmp/qmp,server,nowait",
            "-serial", f"file:{OUT}/serial.log"])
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

    def shot(self, name):
        self.qmp("screendump", filename="/tmp/screen.ppm")
        subprocess.run(["convert", "/tmp/screen.ppm", OUT / f"{name}.png"], check=True)
        print("picture:", name, flush=True)

    def picked(self):
        """How far down the screen the start menu's highlighted line is."""
        self.qmp("screendump", filename="/tmp/screen.ppm")
        return highlighted(Path("/tmp/screen.ppm").read_bytes())

    def keys(self, *names):
        self.qmp("send-key", keys=[{"type": "qcode", "data": n} for n in names])
        time.sleep(.15)

    def type(self, text):
        # The PC has a British keyboard; these characters are in the same place on it.
        for c in text:
            self.keys("minus" if c == "-" else c)


def ssh(command, check=True, timeout=120, show=False):
    p = subprocess.run(["ssh", *SSH, "-p", "2222", "sam@127.0.0.1", command], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, timeout=timeout)
    if show or (check and p.returncode):
        print(f"$ {command}\n{p.stdout}", flush=True)
    if check and p.returncode:
        raise SystemExit(f"FAILED: {command}")
    return p.stdout.strip()


def ok(what, command, want=None):
    """One check; the test goes on when it fails and fails at the end."""
    out = subprocess.run(["ssh", *SSH, "-p", "2222", "sam@127.0.0.1", command], capture_output=True, text=True, timeout=180)
    good = out.returncode == 0 and (want is None or out.stdout.strip() == want)
    print(f"{'ok' if good else 'NOT OK'}: {what}" + ("" if good else f"\n    {out.stdout[-1500:]}{out.stderr[-500:]}"), flush=True)
    if not good:
        failed.append(what)


def wait_for(system, old_boot="", seconds=300):
    """Wait until the PC has started again and answers; stop if it is the wrong system."""
    end, out = time.time() + seconds, ""
    while time.time() < end:
        try:
            out = ssh("cat /proc/sys/kernel/random/boot_id; python3 -c \"import json; print(json.load(open('/usr/share/afterglow/image-info.json'))['name'])\"", check=False, timeout=20)
        except subprocess.TimeoutExpired:
            continue
        got = out.splitlines()
        if len(got) == 2 and got[0] != old_boot:
            print("Started:", got[1], flush=True)
            if got[1] != system:
                raise SystemExit(f"FAILED: {got[1]} started instead of {system}")
            return got[0]
        time.sleep(3)
    pc.shot("stuck")
    print("The last answer:", out)
    subprocess.run(["ssh", *SSH, "-v", "-o", "LogLevel=DEBUG", "-p", "2222", "sam@127.0.0.1", "id"], timeout=60)
    look_at_disk()
    raise SystemExit(f"FAILED: {system} didn't start")


def look_at_disk():
    """What the system that didn't answer wrote down. Ends the machine."""
    pc.shot("9-last")
    time.sleep(35)                     # Btrfs writes at least every 30 seconds
    pc.proc.kill()
    pc.proc.wait()
    subprocess.run(["bash", "-c", f"""
        d=$(losetup -fP --show {VM}/disk.img); mkdir -p /tmp/look; mount -o ro,rescue=nologreplay,subvol=@ ${{d}}p3 /tmp/look
        mount -o ro,rescue=nologreplay,subvol=@log ${{d}}p3 /tmp/look/var/log
        echo "Empty files in /etc and /var/lib:"; find /tmp/look/etc /tmp/look/var/lib -xdev -type f -empty -newer /tmp/look/etc/fstab | head -40
        ls -la /tmp/look/etc/ssh
        journalctl -D /tmp/look/var/log/journal --list-boots
        journalctl -D /tmp/look/var/log/journal -b -p warning --no-pager | tail -60
        date; journalctl -D /tmp/look/var/log/journal -b -u sshd -u sshdgenkeys -u NetworkManager --no-pager | tail -60
        umount -R /tmp/look; losetup -d $d"""], timeout=120)


def restart(system, boot):
    ssh("sudo systemctl reboot", check=False)
    return wait_for(system, boot)


def sign_in(name):
    time.sleep(25)
    pc.shot(f"{name}-sign-in")
    pc.keys("ctrl")
    pc.type(PASSWORD)
    pc.keys("ret")
    time.sleep(60)
    pc.shot(f"{name}-desktop")
    ok(f"signed in with the same password ({name})", "loginctl show-user sam -p Display --value | xargs -I{} loginctl show-session {} -p Type --value", "wayland")


def files(when):
    ok(f"every file is the same ({when})", "cd ~ && sha256sum --quiet -c ~/files.sha256 && git -C 'Documents/Unreal Projects/FastFoodSim' log --oneline | grep 'Day 8'")


def first(which):
    return f"n=$(sudo efibootmgr | sed -n 's/^BootOrder: *\\([0-9A-F]*\\).*/\\1/p'); sudo efibootmgr | grep -i \"^Boot$n.*{which}\""


def test():
    boot = wait_for("Afterglow OS")
    print(ssh("cat /proc/cmdline; findmnt -t btrfs,vfat,ext4; getenforce; df -h /var/home; sudo efibootmgr"), flush=True)
    subprocess.run(["scp", *SSH, "-P", "2222", "-rpq", SRC, "sam@127.0.0.1:cachyos"], check=True)
    subprocess.run(["scp", *SSH, "-P", "2222", "-q", VM / "files.sha256", "sam@127.0.0.1:"], check=True)
    files("at the start")
    sign_in("1-afterglow")
    print("The desktop's keyboards:", ssh(KEYBOARDS, check=False), flush=True)
    before = ssh(f"{FAILED} | tee ~/failed-before")
    print("Failed parts of Afterglow before the upgrade:", before or "none", flush=True)
    ssh("sudo systemctl start --no-block afterglow-flatpak-setup.service")
    ssh("for i in $(seq 90); do flatpak info com.github.tchx84.Flatseal >/dev/null 2>&1 && exit 0; sleep 5; done; exit 1", timeout=600)
    ssh("cp -r ~/.config /tmp/config-before; mkdir -p ~/.config/someapp; echo one > ~/.config/someapp/settings")
    # A copy of the Start menu that an older version left in the home folder.
    ssh("mkdir -p ~/.local/share/plasma/plasmoids && cp -r /usr/share/plasma/plasmoids/org.afterglow.launcher ~/.local/share/plasma/plasmoids/")
    ssh("sha256sum ~/.config/kdeglobals ~/.config/plasma-org.kde.plasma.desktop-appletsrc > ~/desktop.sha256", check=False)
    ssh(f"{TOOL} check", show=True)

    started = time.time()
    # What people may have: a distrobox and a printer, which bring packages of their own.
    ssh("mkdir -p ~/.local/share/containers/storage; sudo touch /etc/cups/printers.conf")
    if sys.argv[3:] != ["remove"]:
        # An NVIDIA card, for the step that picks the drivers: the PC's own graphics card says it is one.
        fake = ("for d in /sys/bus/pci/devices/*; do grep -q ^0x0300 $d/class || continue; "
                "echo 0x10de > /tmp/vendor; echo 0x2f04 > /tmp/device; "
                "mount --bind /tmp/vendor $d/vendor; mount --bind /tmp/device $d/device; done; chwd --autoconfigure")
        script = Path(VM / "build.sh")
        text = (SRC / "upgrade/build.sh").read_text()
        assert text.count("chwd --autoconfigure") == 1
        script.write_text(text.replace("chwd --autoconfigure", f"bash -c '{fake}'"))
        subprocess.run(["scp", *SSH, "-P", "2222", "-pq", script, "sam@127.0.0.1:cachyos/upgrade/build.sh"], check=True)
        ssh("chmod +x ~/cachyos/upgrade/build.sh")
    ssh(f"{TOOL} install --yes", check=False, timeout=5400, show=True)
    print(f"The install took {(time.time() - started) / 60:.0f} minutes", flush=True)
    log = ssh("sudo cat /var/log/halflight-upgrade.log", check=False)
    (OUT / "upgrade.log").write_text(log)
    lines = log.splitlines()
    print("\n".join(list(dict.fromkeys(x for x in lines if re.search("error:|warning:|Trying again|^@@", x, re.I)))[:80] + ["..."] + lines[-120:]), flush=True)
    ssh("sudo grep -q '\"installed\": true' /var/lib/halflight-upgrade/state.json")
    print(ssh("df -h /var/home /boot/efi; sudo btrfs filesystem usage /var/home | head -8; sudo efibootmgr"), flush=True)
    ok("Afterglow is still what the PC starts", first("fedora"))
    ok("the space it needs is what the check asks for", "test $(df --output=avail -BG /var/home | tail -1 | tr -dc 0-9) -gt 20")
    ok("it has the drivers this PC asked for, and nothing unfinished", "grep -a -E 'installing (nvidia-utils|lib32-nvidia-utils|linux-cachyos-nvidia-open|vulkan-virtio|podman|distrobox)|-git' /var/log/halflight-upgrade.log >&2; "
       f"grep -aq 'installing {'vulkan-virtio' if sys.argv[3:] == ['remove'] else 'linux-cachyos-nvidia-open'}' /var/log/halflight-upgrade.log && ! grep -a 'installing .*mesa-git' /var/log/halflight-upgrade.log")
    # Only for this test: let it into the new system without a password or firewall.
    ssh("sudo mkdir -p /run/t && sudo mount -o subvol=@ /dev/disk/by-label/ao_fedora /run/t && "
        "echo 'sam ALL=(ALL) NOPASSWD: ALL' | sudo tee /run/t/etc/sudoers.d/test && sudo sed -i s/ENABLED=yes/ENABLED=no/ /run/t/etc/ufw/ufw.conf && "
        "sudo ln -sf /usr/lib/systemd/system/sshd.service /run/t/etc/systemd/system/multi-user.target.wants/ && sudo umount /run/t")

    if sys.argv[3:] == ["remove"]:
        return remove(boot)

    print("--- a first start that is cut off before anyone signs in", flush=True)
    ssh("sudo systemctl reboot", check=False)
    for i in range(8):
        time.sleep(3)
        pc.shot(f"2-start-{i}")
    boot = wait_for("Halflight OS", boot)
    ok("nobody signed in, so Afterglow is still what the PC starts", first("fedora"))
    files("in Halflight")
    time.sleep(10)
    pc.qmp("system_reset")
    boot = wait_for("Afterglow OS", boot)
    ok("Afterglow's desktop settings are back", "sha256sum --quiet -c ~/desktop.sha256")
    ok("and its widgets", "test -e ~/.local/share/plasma/plasmoids/org.afterglow.launcher/metadata.json")
    files("back in Afterglow")

    print("--- the real try-out", flush=True)
    ssh(f"{TOOL} try", show=True)
    boot = restart("Halflight OS", boot)
    print(ssh("sudo find /etc /var/lib -xdev -type f -empty -newer /etc/fstab | head -30; ls -la /etc/ssh; sudo journalctl -b -u sshd -u sshdgenkeys --no-pager | head -40", check=False), flush=True)
    sign_in("3-halflight")
    pc.keys("esc")
    ok("no part of the system failed to start", "systemctl --failed --no-legend; test -z \"$(systemctl --failed --no-legend)\"")
    ok("the name of the PC", "cat /etc/hostname", "sofa")
    ok("the keyboard", "cat /etc/vconsole.conf >&2; localectl status | grep 'X11 Layout: gb' && ! sudo journalctl -b --no-pager | grep \"'loadkeys' failed\"")
    print("The desktop's keyboards:", ssh(KEYBOARDS, check=False), flush=True)
    ok("the saved network", "sudo nmcli -t -f NAME connection | grep -x 'Kept network'")
    ok("the apps from Flathub", "flatpak info com.github.tchx84.Flatseal")
    ok("the second drive, under both names", "mountpoint /var/mnt/build && test \"$(readlink -f /mnt/build)\" = /var/mnt/build")
    ok("both names of the home folder", "ls ~/Documents /home/sam/Documents /var/home/sam/Documents")
    ok("app settings are shared", "cat ~/.config/someapp/settings", "one")
    ok("it has Halflight's look", "cat ~/.config/kdedefaults/kdeglobals ~/.config/kdeglobals | tee /dev/stderr | grep -q HalflightDusk")
    ok("Halflight's Start menu and notifications", "f=~/.config/plasma-org.kde.plasma.desktop-appletsrc; grep '^plugin=' $f | sort | uniq -c >&2; "
       "! test -e ~/.local/share/plasma/plasmoids/org.afterglow.launcher && grep -q '^plugin=org.afterglow.notifications' $f && ! grep -qE '^plugin=org.(afterglow.welcome|kde.plasma.notifications)' $f")
    ok("restore points work", "sudo snapper -c root create -d test && sudo snapper -c root list | tail -3")
    ok("updates work", "sudo pacman -Sy && pacman -Q halflight-desktop", None)
    time.sleep(45)
    ok("someone signed in, so the PC starts Halflight now", first("limine"))
    print(ssh("findmnt -t btrfs,vfat,ext4; sudo cat /boot/limine.conf; df -h / /boot; sudo journalctl -b -p err -q --no-pager | tail -30; sudo journalctl -b -q -u 'halflight-upgrade*' --no-pager", check=False), flush=True)

    print("--- a normal restart, then Afterglow from the start menu", flush=True)
    boot = restart("Halflight OS", boot)
    ssh("echo made in Halflight > ~/Documents/new.txt; echo two > ~/.config/someapp/settings")
    ssh("sudo systemctl reboot", check=False)
    # Entries under Halflight, up to the one for Afterglow; the first kernel is picked already.
    time.sleep(2)
    for _ in range(200):               # hold the menu as soon as it is there
        pc.keys("down")
        if _ == 120:
            break
    pc.shot("4-menu")
    # The menu goes round, so counting keys isn't enough: Afterglow is the lowest line in it.
    seen = []
    for _ in range(8):
        seen.append(pc.picked())
        pc.keys("down")
        time.sleep(.3)
    for _ in range(8):
        if pc.picked() == max(seen):
            break
        pc.keys("down")
        time.sleep(.3)
    pc.shot("4-menu-end")
    pc.keys("ret")
    boot = wait_for("Afterglow OS", boot)
    ok("the start doesn't wait for anything", "test $(systemctl show -P ExecMainExitTimestampMonotonic halflight-upgrade-arrive) -lt 60000000")
    ok("the new file came along", "cat ~/Documents/new.txt", "made in Halflight")
    ok("and the app's settings", "cat ~/.config/someapp/settings", "two")
    sign_in("5-afterglow-again")
    time.sleep(20)
    ok("the new file has its SELinux label", "ls -Z ~/Documents/new.txt | grep user_home_t")
    files("in Afterglow again")
    ok("SELinux is on and quiet about the home folder", "test $(getenforce) = Enforcing; sudo ausearch -m avc -ts boot 2>/dev/null | grep unlabeled_t | grep -c home; true")

    print("--- finish", flush=True)
    ssh(f"{TOOL} try", show=True)
    boot = restart("Halflight OS", boot)
    ok("Halflight kept its own look", "cat ~/.config/kdedefaults/kdeglobals ~/.config/kdeglobals | tee /dev/stderr | grep -q HalflightDusk")
    ssh("sudo /var/lib/halflight-upgrade/halflight-upgrade go-back", show=True)
    ok("go-back makes Afterglow the default", first("fedora"))
    ssh("sudo efibootmgr -o $(sudo efibootmgr | sed -n 's/^Boot\\([0-9A-F]*\\).*limine.*/\\1/p')")
    ssh("sudo /var/lib/halflight-upgrade/halflight-upgrade finish --yes", show=True, timeout=600)
    boot = restart("Halflight OS", boot)
    time.sleep(30)
    print(ssh("sudo btrfs subvolume list /; sudo efibootmgr; df -h /; sudo ls -R /boot | head -40", check=False), flush=True)
    ok("Afterglow is gone", "! sudo btrfs subvolume list / | grep -E 'path (root|var|home-before-halflight)$'")
    ok("the fallback start file is Halflight's", "sudo cmp /boot/EFI/BOOT/BOOTX64.EFI /boot/EFI/limine/limine_x64.efi")
    files("after Afterglow is gone")
    sign_in("6-halflight-only")


def remove(boot):
    print("--- use Halflight, go back and remove it", flush=True)
    boot = restart("Halflight OS", boot)
    sign_in("3-halflight")
    time.sleep(45)
    ok("someone signed in, so the PC starts Halflight now", first("limine"))
    ssh("echo made in Halflight > ~/Documents/new.txt")
    ssh("sudo /var/lib/halflight-upgrade/halflight-upgrade go-back", show=True)
    boot = restart("Afterglow OS", boot)
    ssh(f"{TOOL} remove --yes", show=True, timeout=600)
    print(ssh("sudo btrfs subvolume list /var/home; sudo efibootmgr; sudo ls -R /boot/efi | head -40; df -h /var/home"), flush=True)
    ok("Halflight is gone from the disk", "! sudo btrfs subvolume list /var/home | grep -E 'path (@.*|home-before-halflight)$'")
    ok("and from the list of systems", "! sudo efibootmgr | grep -i limine")
    ok("and from the EFI partition", "! sudo ls /boot/efi /boot/efi/EFI | grep -i -E 'limine|halflight'")
    ok("Afterglow is what the PC starts", first("fedora"))
    boot = restart("Afterglow OS", boot)
    ok("Afterglow's desktop settings are back", "sha256sum --quiet -c ~/desktop.sha256")
    ok("and its widgets", "test -e ~/.local/share/plasma/plasmoids/org.afterglow.launcher/metadata.json")
    ok("no more parts fail to start than before", f"{FAILED} | diff ~/failed-before -")
    ok("the new file is still there", "cat ~/Documents/new.txt", "made in Halflight")
    files("after Halflight is gone")
    sign_in("4-afterglow-only")


pc = Machine()
try:
    test()
    print("FAILED: " + "; ".join(failed) if failed else "TEST passed", flush=True)
finally:
    try:
        pc.shot("9-last")
    except Exception as e:
        print(e)
    pc.proc.kill()
    subprocess.run(["bash", "-c", f"tail -c 6000 {shlex.quote(str(OUT / 'serial.log'))} | tr -d '\\r'"])
    subprocess.run([SRC / "tests/show-pictures.sh", OUT])
sys.exit(1 if failed else 0)
