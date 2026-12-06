"""Tests for Afterglow Controllers' core, against a made-up /sys.

    python3 -m unittest tests/test_controllers.py
"""
import os
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "system_files/usr/lib/afterglow-controllers"))
import core  # noqa: E402

GAMEPAD_KEYS = "7fdb000000000000 0 0 0 0"      # has BTN_SOUTH (0x130) set
KEYBOARD_KEYS = "ff0000 0 0 0 0"


class FakeSys:
    def __init__(self, root):
        self.root = Path(root)
        self.n = 0
        for d in ("class/input", "class/power_supply"):
            (self.root / d).mkdir(parents=True)

    def device(self, hid, name, bus, vendor, product, keys, uniq="", battery=None, level=None, status="Discharging"):
        """One HID device with an input device under it and, optionally, its battery."""
        dev = self.root / "devices" / hid
        inp = dev / "input" / f"input{self.n}"
        (inp / "id").mkdir(parents=True)
        (inp / "capabilities").mkdir()
        (inp / "name").write_text(name + "\n")
        (inp / "uniq").write_text(uniq + "\n")
        (inp / "id/bustype").write_text(bus + "\n")
        (inp / "id/vendor").write_text(vendor + "\n")
        (inp / "id/product").write_text(product + "\n")
        (inp / "capabilities/key").write_text(keys + "\n")
        os.symlink(inp, self.root / "class/input" / f"input{self.n}")
        if battery is not None or level is not None:
            ps = dev / "power_supply" / f"bat{self.n}"
            ps.mkdir(parents=True)
            (ps / "scope").write_text("Device\n")
            (ps / "status").write_text(status + "\n")
            if battery is not None:
                (ps / "capacity").write_text(f"{battery}\n")
            if level is not None:
                (ps / "capacity_level").write_text(level + "\n")
            os.symlink(dev, ps / "device")
            os.symlink(ps, self.root / "class/power_supply" / f"bat{self.n}")
        self.n += 1


class ControllerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.sys = FakeSys(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def test_finds_pads_and_batteries(self):
        s = self.sys
        s.device("0005:054C:0CE6.0001", "Sony Interactive Entertainment DualSense Wireless Controller",
                 "0005", "054c", "0ce6", GAMEPAD_KEYS, uniq="AA:BB:CC:DD:EE:01", battery=85)
        # the DualSense's motion sensors: same controller, no gamepad buttons
        s.device("0005:054C:0CE6.0001", "Sony Interactive Entertainment DualSense Wireless Controller Motion Sensors",
                 "0005", "054c", "0ce6", "0", uniq="AA:BB:CC:DD:EE:01")
        s.device("0003:045E:0B12.0002", "Microsoft Xbox Series S|X Controller", "0003", "045e", "0b12", GAMEPAD_KEYS)
        s.device("0003:28DE:11FF.0003", "Steam Virtual Gamepad", "0003", "28de", "11ff", GAMEPAD_KEYS)
        s.device("0003:1234:5678.0004", "Some Keyboard", "0003", "1234", "5678", KEYBOARD_KEYS)
        pads = core.controllers(self.tmp.name)
        self.assertEqual([p["name"] for p in pads], ["DualSense", "Xbox Controller"])
        ds, xb = pads
        self.assertEqual(ds["connection"], "Bluetooth")
        self.assertEqual(ds["mac"], "aa:bb:cc:dd:ee:01")
        self.assertEqual(ds["battery"], 85)
        self.assertFalse(ds["charging"])
        self.assertEqual(xb["connection"], "USB")
        self.assertIsNone(xb["battery"])
        self.assertEqual(core.battery_text(ds), "85%")
        self.assertEqual(core.battery_text(xb), "")

    def test_charging_level_only_and_low(self):
        s = self.sys
        s.device("0005:2DC8:6012.0005", "8BitDo Ultimate 2", "0005", "2dc8", "6012", GAMEPAD_KEYS,
                 uniq="AA:BB:CC:DD:EE:02", level="Low")
        s.device("0005:054C:05C4.0006", "Wireless Controller", "0005", "054c", "05c4", GAMEPAD_KEYS,
                 uniq="AA:BB:CC:DD:EE:03", battery=15, status="Charging")
        s.device("0005:054C:0CE6.0007", "DualSense", "0005", "054c", "0ce6", GAMEPAD_KEYS,
                 uniq="AA:BB:CC:DD:EE:04", battery=12)
        bit, ds4, ds = core.controllers(self.tmp.name)
        self.assertEqual(bit["name"], "8BitDo Ultimate 2")
        self.assertEqual(core.battery_text(bit), "Low")
        self.assertTrue(core.is_low(bit, 20))
        self.assertEqual(ds4["name"], "DualShock 4")
        self.assertEqual(core.battery_text(ds4), "15% · charging")
        self.assertFalse(core.is_low(ds4, 20))          # charging: no warning
        self.assertTrue(core.is_low(ds, 20))
        self.assertFalse(core.is_low(ds, 10))

    def test_bluez_battery_fallback(self):
        self.sys.device("0005:045E:0B13.0008", "Xbox Wireless Controller", "0005", "045e", "0b13",
                        GAMEPAD_KEYS, uniq="AA:BB:CC:DD:EE:05")
        (pad,) = core.controllers(self.tmp.name, {"aa:bb:cc:dd:ee:05": 40})
        self.assertEqual(pad["name"], "Xbox Wireless Controller")
        self.assertEqual(pad["battery"], 40)

    def test_no_sys(self):
        self.assertEqual(core.controllers(self.tmp.name + "/missing"), [])

    def test_has_key(self):
        self.assertTrue(core.has_key(GAMEPAD_KEYS, 0x130))
        self.assertFalse(core.has_key(KEYBOARD_KEYS, 0x130))
        self.assertFalse(core.has_key("", 0x130))

    def test_bluez_gamepad_class(self):
        self.assertTrue(core.is_gamepad({"Icon": "input-gaming"}))
        self.assertTrue(core.is_gamepad({"Class": 0x002508}))     # peripheral / gamepad
        self.assertFalse(core.is_gamepad({"Class": 0x240404, "Icon": "audio-headset"}))
        self.assertFalse(core.is_gamepad({"Class": 0x002540}))    # keyboard


if __name__ == "__main__":
    unittest.main()
