"""Tests for the in-place upgrade from Afterglow OS to Halflight OS (cachyos/upgrade/)."""
import importlib.machinery
import importlib.util
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader("halflight_upgrade", str(ROOT / "cachyos/upgrade/halflight-upgrade"))
up = importlib.util.module_from_spec(importlib.util.spec_from_loader("halflight_upgrade", loader))
loader.exec_module(up)

GOOD = {"system": {"fstype": "btrfs", "uuid": "U", "fsroot": "/root", "source": "/dev/nvme0n1p3[/root]"},
        "home": {"fstype": "btrfs", "uuid": "U", "fsroot": "/home"},
        "var": {"fstype": "btrfs", "uuid": "U", "fsroot": "/var"}, "esp": {"fstype": "vfat", "uuid": "E"}}
EFI = """BootCurrent: 0000
Timeout: 1 seconds
BootOrder: 0000,0004,0007
Boot0000* Fedora\tHD(1,GPT,aa,0x800,0x12c000)/File(\\EFI\\FEDORA\\SHIMX64.EFI)
Boot0004* Fedora\tHD(1,GPT,aa,0x800,0x12c000)/\\EFI\\fedora\\shim.efi
Boot0007* Limine\tHD(1,GPT,aa,0x800,0x12c000)/\\EFI\\limine\\limine_x64.efi
"""


class Check(unittest.TestCase):
    def ask(self, l=GOOD, **kw):
        a = dict(efi=True, secure=False, crypt=False, free=60, esp_free=.58, machine="x86_64") | kw
        return " ".join(what for what, _ in up.problems(l, **a))

    def test_fits(self):
        self.assertEqual(self.ask(), "")

    def test_reasons(self):
        self.assertIn("Secure Boot", self.ask(secure=True))
        self.assertIn("encrypted", self.ask(crypt=True))
        self.assertIn("BIOS", self.ask(efi=False))
        self.assertIn("12 GB free", self.ask(free=12))
        self.assertIn("EFI partition", self.ask(esp_free=.1))
        self.assertIn("isn't Btrfs", self.ask(dict(GOOD, system={"fstype": "ext4"})))

    def test_home_must_be_its_own_subvolume_on_that_drive(self):
        for home in ({"uuid": "U", "fsroot": "/var"}, {"uuid": "X", "fsroot": "/home"}, {"uuid": "U", "fsroot": "/"}):
            self.assertIn("home folders", self.ask(dict(GOOD, home=home)))


class Drives(unittest.TestCase):
    def test_other_drives(self):
        got = up.drives("""# comment
UUID=1 / btrfs subvol=root,compress=zstd:1 0 0
UUID=2 /boot ext4 defaults 1 2
UUID=1 /home btrfs subvol=home 0 0
UUID=1 /var btrfs subvol=var 0 0
UUID=3 /var/mnt/build ext4 defaults,nofail 0 2
UUID=4 /mnt/games/big ntfs3 defaults,context=system_u:object_r:x:s0
/dev/zram0 none swap defaults 0 0
""")
        self.assertEqual([(f, k) for _, f, k in got], [("/var/mnt/build", "/mnt/build"), ("/var/mnt/games/big", "/mnt/games")])
        self.assertEqual(got[0][0].split(), "UUID=3 /var/mnt/build ext4 defaults,nofail 0 2".split())
        self.assertEqual(got[1][0].split(), "UUID=4 /var/mnt/games/big ntfs3 defaults,nofail 0 0".split())

    def test_fstab_shares_home_under_both_names(self):
        lines = [x.split() for x in up.fstab_text("U", "home", "E", []).splitlines() if not x.startswith("#")]
        homes = {x[1] for x in lines if "subvol=/home," in x[3]}
        self.assertEqual(homes, {"/home", "/var/home"})
        self.assertIn("/boot", [x[1] for x in lines])


class Keyboard(unittest.TestCase):
    TABLE = "# console layout model variant options\nuk gb pc105 - terminate:ctrl_alt_bksp\nus us pc105+inet - x\n" \
            "de de pc105 - x\nde-latin1-nodeadkeys de pc105 nodeadkeys x\n"

    def test_names(self):
        for name, want in {"gb": ("uk", "gb", ""), "uk": ("uk", "gb", ""), "us": ("us", "us", ""),
                           "de-nodeadkeys": ("de-latin1-nodeadkeys", "de", "nodeadkeys"),
                           "gb-dvorak": ("uk", "gb", "dvorak"), "xx": ("us", "xx", "")}.items():
            self.assertEqual(up.keyboard(name, self.TABLE), want)


class CarryOver(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.old, self.new = Path(folder.name) / "old", Path(folder.name) / "new"
        self.write(self.old, "etc/passwd", "root:x:0:0::/root:/bin/bash\nsam:x:1000:1000:Sam:/var/home/sam:/usr/bin/zsh\n")
        self.write(self.old, "etc/shadow", "root:!locked::0:::::\nsam:$y$abc:20000:0:99999:7:::\n")
        self.write(self.old, "etc/group", "wheel:x:10:sam\nsam:x:1000:\ndocker:x:990:sam\n")
        self.write(self.old, "etc/fstab", "UUID=3 /mnt/build ext4 defaults 0 2\n")
        self.write(self.old, "etc/vconsole.conf", "#KEYMAP=us\nFONT=eurlatgr\n")
        self.write(self.old, "etc/hostname", "sofa\n")
        self.write(self.old, "etc/locale.conf", 'LANG="en_GB.UTF-8"\n')
        self.write(self.old, "etc/NetworkManager/system-connections/home.nmconnection", "[wifi]\n")
        self.write(self.old, "var/lib/flatpak/repo/config", "x")
        (self.old / "etc/localtime").symlink_to("../usr/share/zoneinfo/Europe/London")
        self.write(self.new, "etc/passwd", "root:x:0:0::/root:/usr/bin/bash\n")
        self.write(self.new, "etc/shadow", "root:*:1::::::\n").chmod(0o600)
        self.write(self.new, "etc/group", "root:x:0:root\nwheel:x:998:\nvideo:x:985:\n")
        self.write(self.new, "etc/gshadow", "root:::root\nwheel:!*::\nvideo:!*::\n")
        self.write(self.new, "etc/locale.gen", "")
        self.write(self.new, "mnt/.keep", "")
        up.carry_over(GOOD, self.new, self.old / "etc", self.old / "var", cmdline="quiet vconsole.keymap=gb rw")

    def write(self, root, name, text):
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def read(self, name):
        return (self.new / name).read_text()

    def test_account(self):
        self.assertIn("sam:x:1000:1000:Sam:/var/home/sam:/bin/bash\n", self.read("etc/passwd"))   # no zsh there
        self.assertIn("sam:$y$abc:20000:0:99999:7:::\n", self.read("etc/shadow"))
        self.assertIn("root:!locked:", self.read("etc/shadow"))
        self.assertEqual((self.new / "etc/shadow").stat().st_mode & 0o777, 0o600)
        self.assertIn("wheel:x:998:sam\n", self.read("etc/group"))       # by name, not number
        self.assertIn("video:x:985:sam\n", self.read("etc/group"))
        self.assertIn("sam:x:1000:\n", self.read("etc/group"))
        self.assertNotIn("docker", self.read("etc/group"))
        self.assertIn("wheel:!*::sam\n", self.read("etc/gshadow"))

    def test_the_rest(self):
        self.assertEqual(self.read("etc/hostname"), "sofa\n")
        self.assertEqual(self.read("etc/locale.gen"), "en_GB.UTF-8 UTF-8\nen_US.UTF-8 UTF-8\n")
        self.assertEqual(self.read("etc/vconsole.conf"), "#KEYMAP=us\nFONT=eurlatgr\nKEYMAP=uk\nXKBLAYOUT=gb\n")
        self.assertEqual(str((self.new / "etc/localtime").readlink()), "/usr/share/zoneinfo/Europe/London")
        self.assertEqual(self.read("etc/NetworkManager/system-connections/home.nmconnection"), "[wifi]\n")
        self.assertEqual(self.read("var/lib/flatpak/repo/config"), "x")
        self.assertEqual(str((self.new / "mnt/build").readlink()), "/var/mnt/build")
        self.assertTrue((self.new / "var/mnt/build").is_dir())


class Desktop(unittest.TestCase):
    def test_each_system_keeps_its_own(self):
        with tempfile.TemporaryDirectory() as d:
            home = Path(d)
            conf = home / ".config"
            conf.mkdir()
            (conf / "kdeglobals").write_text("violet")
            (conf / "plasmarc").write_text("old")
            (conf / "discord.json").write_text("one")
            (conf / "plasma-org.kde.plasma.desktop-appletsrc").write_text("old taskbar")
            widgets = home / ".local/share/plasma/plasmoids"
            for name in ("org.afterglow.launcher", "org.someone.clock"):
                (widgets / name).mkdir(parents=True)
            self.assertFalse(up.swap_desktop(home, "afterglow", "halflight"))
            self.assertEqual((conf / "kdeglobals").read_text(), "violet")     # converted at the first sign-in
            # The old taskbar and widgets would hide Halflight's; others stay.
            self.assertFalse((conf / "plasma-org.kde.plasma.desktop-appletsrc").exists())
            self.assertEqual([p.name for p in widgets.iterdir()], ["org.someone.clock"])
            (conf / "kdeglobals").write_text("dusk")
            (conf / "kwinrc").write_text("new")
            (conf / "discord.json").write_text("two")
            self.assertTrue(up.swap_desktop(home, "halflight", "afterglow"))
            self.assertEqual((conf / "kdeglobals").read_text(), "violet")
            self.assertFalse((conf / "kwinrc").exists())
            self.assertEqual((conf / "plasma-org.kde.plasma.desktop-appletsrc").read_text(), "old taskbar")
            self.assertTrue((widgets / "org.afterglow.launcher").is_dir())
            self.assertEqual((conf / "discord.json").read_text(), "two")      # app settings are shared
            self.assertTrue(up.swap_desktop(home, "afterglow", "halflight"))
            self.assertEqual((conf / "kdeglobals").read_text(), "dusk")
            self.assertEqual((conf / "kwinrc").read_text(), "new")


class Firmware(unittest.TestCase):
    def test_entries(self):
        order, following, entries = up.boot_entries(EFI)
        self.assertEqual((order, following), (["0000", "0004", "0007"], ""))
        self.assertEqual(up.ours(entries), "0007")
        self.assertEqual(up.fedora(entries), ["0000", "0004"])


if __name__ == "__main__":
    unittest.main()
