"""Tests for Afterglow Settings' non-Qt parts: where `systemsettings` and the app's own
command lines lead, the sidebar, and reading Wi-Fi, Bluetooth, wallpaper and About info.

    python3 -m unittest tests/test_settings.py
"""
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
LIB = REPO / "system_files/usr/lib/lumen"


def load(name):
    spec = importlib.util.spec_from_file_location(name, LIB / f"{name}.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


catalog = load("catalog")
ss = load("settings_sys")


class Route(unittest.TestCase):
    def test_home(self):
        self.assertEqual(catalog.route([]), ("home",))
        self.assertEqual(catalog.route(["--nosplash"]), ("home",))

    def test_own_pages(self):
        for page in ("display", "sound", "network", "bluetooth", "appearance", "games", "about"):
            self.assertEqual(catalog.route([page]), ("page", page))

    def test_kde_modules_we_draw_land_on_our_page(self):
        self.assertEqual(catalog.route(["kcm_kscreen"]), ("page", "display"))
        self.assertEqual(catalog.route(["kscreen"]), ("page", "display"))
        self.assertEqual(catalog.route(["kcm_pulseaudio"]), ("page", "sound"))
        self.assertEqual(catalog.route(["kcm_networkmanagement"]), ("page", "network"))
        self.assertEqual(catalog.route(["kcm_bluetooth"]), ("page", "bluetooth"))
        self.assertEqual(catalog.route(["kcm_notifications"]), ("page", "notifications"))
        self.assertEqual(catalog.route(["powerdevilprofilesconfig"]), ("page", "power"))
        self.assertEqual(catalog.route(["kcm_about-distro"]), ("page", "about"))
        self.assertEqual(catalog.route(["kcm_wallpaper.desktop"]), ("page", "appearance"))

    def test_other_modules_open_on_their_own(self):
        self.assertEqual(catalog.route(["kcm_mouse"]), ("kcm", "kcm_mouse", []))
        self.assertEqual(catalog.route(["keys"]), ("kcm", "kcm_keys", []))
        self.assertEqual(catalog.route(["kcm_gamecontroller"]), ("kcm", "kcm_gamecontroller", []))

    def test_args_go_to_kde_module(self):
        # Something particular inside a module (a connection, a device): KDE's page.
        self.assertEqual(catalog.route(["kcm_networkmanagement", "--args", "Uuid=1234"]),
                         ("kcm", "kcm_networkmanagement", ["Uuid=1234"]))

    def test_rejects_odd_names(self):
        self.assertEqual(catalog.route(["kcm_x; rm -rf"]), ("home",))
        self.assertEqual(catalog.route(["../../evil"]), ("home",))


class Sidebar(unittest.TestCase):
    def test_every_own_page_is_listed_once(self):
        pages = [i["page"] for i in catalog.own_items() if i.get("page")]
        self.assertEqual(sorted(pages), sorted(catalog.OWN_PAGES))

    def test_more_only_lists_installed_modules(self):
        bar = catalog.sidebar({"kcm_mouse", "kcm_fonts"})
        more = [i["kcm"] for s in bar if s.get("more") for i in s["items"]]
        self.assertEqual(sorted(more), ["kcm_fonts", "kcm_mouse"])
        self.assertTrue(all(s["items"] for s in bar))

    def test_keys_are_unique(self):
        keys = [i["key"] for s in catalog.sidebar(None) for i in s["items"]]
        self.assertEqual(len(keys), len(set(keys)))


class Wifi(unittest.TestCase):
    LIST = ("*:Jones-5G:80:WPA2\n"
            " :Jones-2G:62:WPA2\n"
            " :Jones-2G:70:WPA2\n"
            " :Neighbour\\:Net:40:WPA1 WPA2\n"
            " :Cafe Free:30:\n"
            " ::55:WPA2\n")

    def test_networks(self):
        nets = ss.wifi_networks(self.LIST, known={"Jones-5G"})
        self.assertEqual([n["ssid"] for n in nets], ["Jones-5G", "Jones-2G", "Neighbour:Net", "Cafe Free"])
        self.assertTrue(nets[0]["active"] and nets[0]["known"])
        self.assertEqual(nets[1]["signal"], 70)              # strongest of the duplicates
        self.assertFalse(nets[3]["secure"])

    def test_known(self):
        text = "Jones-5G:802-11-wireless\nWired connection 1:802-3-ethernet\nWork VPN:vpn\n"
        self.assertEqual(ss.known_wifi(text), {"Jones-5G"})

    def test_wired_and_vpn(self):
        dev = "enp5s0:ethernet:connected:Wired connection 1\nwlp4s0:wifi:connected:Jones-5G\nlo:loopback:connected (externally):lo\n"
        self.assertEqual(ss.wired(dev), [{"device": "enp5s0", "connected": True, "name": "Wired connection 1"}])
        con = "Jones-5G:802-11-wireless:yes\nHome:wireguard:no\nWork:vpn:yes\n"
        self.assertEqual(ss.vpns(con), [{"name": "Home", "active": False}, {"name": "Work", "active": True}])

    def test_errors(self):
        self.assertIn("password", ss.wifi_error("Error: Connection activation failed: Secrets were required, but not provided."))
        self.assertIn("out of range", ss.wifi_error("Error: No network with SSID 'x' found."))


class Bluetooth(unittest.TestCase):
    def test_devices(self):
        objs = {
            "/org/bluez/hci0": {"org.bluez.Adapter1": {"Powered": True}},
            "/org/bluez/hci0/dev_A": {"org.bluez.Device1": {"Address": "AA:BB", "Name": "DualSense", "Alias": "DualSense",
                                                            "Icon": "input-gaming", "Paired": True, "Connected": True},
                                      "org.bluez.Battery1": {"Percentage": 70}},
            "/org/bluez/hci0/dev_B": {"org.bluez.Device1": {"Address": "CC:DD", "Name": "Arctis", "Icon": "audio-headset",
                                                            "Paired": True, "Connected": False}},
            "/org/bluez/hci0/dev_C": {"org.bluez.Device1": {"Address": "EE:FF", "Alias": "EE-FF", "Paired": False}},
            "/org/bluez/hci0/dev_D": {"org.bluez.Device1": {"Address": "11:22", "Name": "MX Master", "Icon": "input-mouse"}},
        }
        devs = ss.bt_devices(objs)
        self.assertEqual([d["name"] for d in devs], ["DualSense", "Arctis", "MX Master"])
        self.assertEqual(devs[0]["battery"], 70)
        self.assertEqual(devs[0]["kind"], "Controller")
        self.assertEqual(devs[1]["kind"], "Headset")
        self.assertEqual(devs[2]["battery"], -1)


class Wallpaper(unittest.TestCase):
    def test_script_living(self):
        js = ss.wallpaper_script(scene="Afterglow-Horizon", living=True)
        self.assertIn('"org.afterglow.living"', js)
        self.assertIn("'Scene', \"Afterglow-Horizon\"", js)

    def test_script_image(self):
        js = ss.wallpaper_script(path="/home/me/Pictures/it's \"mine\".png")
        self.assertIn("org.kde.image", js)
        self.assertIn(json.dumps("file:///home/me/Pictures/it's \"mine\".png"), js)

    def test_parse(self):
        text = ("[Containments][1]\nwallpaperplugin=org.afterglow.living\n"
                "[Containments][1][Wallpaper][org.afterglow.living][General]\nScene=Afterglow-Ripple\n")
        self.assertEqual(ss.parse_wallpaper(text), {"plugin": "org.afterglow.living", "scene": "Afterglow-Ripple", "image": ""})
        text = ("[Containments][1]\nwallpaperplugin=org.kde.image\n"
                "[Containments][1][Wallpaper][org.kde.image][General]\nImage=file:///x.png\n")
        self.assertEqual(ss.parse_wallpaper(text)["image"], "file:///x.png")

    def test_list(self):
        with tempfile.TemporaryDirectory() as d:
            for name, shot in (("Afterglow-Aurora", True), ("Afterglow", True), ("Mountains", False), ("Empty", None)):
                pkg = Path(d, name)
                (pkg / "contents/images").mkdir(parents=True)
                if shot:
                    (pkg / "contents/screenshot.png").write_bytes(b"x")
                elif shot is False:
                    (pkg / "contents/images/1920x1080.jpg").write_bytes(b"x")
                (pkg / "metadata.json").write_text(json.dumps({"KPlugin": {"Name": name.replace("-", " ")}}))
            walls = ss.wallpapers([d])
            self.assertEqual([w["id"] for w in walls], ["Afterglow", "Afterglow-Aurora", "Mountains"])
            self.assertEqual(walls[2]["scene"], "")
            self.assertTrue(walls[2]["preview"].endswith("1920x1080.jpg"))


class About(unittest.TestCase):
    def test_cpu(self):
        self.assertEqual(ss.cpu_name("model name\t: AMD Ryzen 7 7800X3D 8-Core Processor\n"), "AMD Ryzen 7 7800X3D")
        self.assertEqual(ss.cpu_name("model name\t: Intel(R) Core(TM) i7-14700K\n"), "Intel Core i7-14700K")

    def test_gpus(self):
        text = ('01:00.0 "VGA compatible controller" "NVIDIA Corporation" "AD103 [GeForce RTX 4080]" -ra1 "ASUSTeK" "x"\n'
                '0c:00.0 "VGA compatible controller" "Advanced Micro Devices, Inc. [AMD/ATI]" "Raphael" -rc1 "x" "y"\n'
                '00:1f.3 "Audio device" "Intel Corporation" "Something" "x" "y"\n')
        self.assertEqual(ss.gpus(text), ["NVIDIA GeForce RTX 4080", "AMD Raphael"])

    def test_memory_and_release(self):
        self.assertEqual(ss.memory_gb("MemTotal:       32768000 kB\n"), 31)
        rel = ss.os_release('NAME="Afterglow OS"\nPRETTY_NAME="Afterglow OS 27.03 (Horizon)"\n')
        self.assertEqual(rel["PRETTY_NAME"], "Afterglow OS 27.03 (Horizon)")


if __name__ == "__main__":
    unittest.main()
