"""Afterglow Controllers: finds game controllers, their batteries, and pairs new ones.

Shared by the window (app.py) and the taskbar pill, which runs
`afterglow-controllers --json` every few seconds, so nothing here imports Qt.

Controllers are read straight from the kernel (/sys): every input device with gamepad
buttons is one, and its battery is the power supply that hangs off the same device.
Bluetooth pairing goes through BlueZ over D-Bus; Plasma's own Bluetooth agent answers
any pairing questions.
"""
import json
import os
from pathlib import Path

CONF = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "afterglow" / "controllers.json"
DEFAULTS = {"pill": True, "low": 20}       # show the pill; warn at this battery %

# Where the kernel's device tree is; tests point this at a made-up one.
SYS = os.environ.get("AFTERGLOW_CONTROLLERS_SYS", "/sys")
BTN_SOUTH = 0x130                           # the A / Cross button: every gamepad has one
BUS = {"0003": "USB", "0005": "Bluetooth"}

# USB vendor id -> brand, and (vendor, product) -> model, for a friendly name.
BRANDS = {
    "054c": "PlayStation", "045e": "Xbox", "2dc8": "8BitDo", "057e": "Nintendo",
    "28de": "Steam", "046d": "Logitech", "0f0d": "Hori", "0e6f": "PDP", "20d6": "PowerA",
    "3537": "GameSir", "2563": "ShanWan", "0079": "DragonRise", "1532": "Razer",
}
MODELS = {
    ("054c", "0ce6"): "DualSense", ("054c", "0df2"): "DualSense Edge",
    ("054c", "05c4"): "DualShock 4", ("054c", "09cc"): "DualShock 4",
    ("054c", "0268"): "DualShock 3",
    ("057e", "2009"): "Switch Pro Controller", ("057e", "2069"): "Switch 2 Pro Controller",
    ("28de", "1205"): "Steam Deck", ("28de", "1102"): "Steam Controller",
    ("28de", "1142"): "Steam Controller",
}
# Pretend gamepads made by Steam Input and the like: not real controllers.
VIRTUAL = {("28de", "11ff")}


def load():
    try:
        data = json.loads(CONF.read_text())
    except (OSError, ValueError):
        data = {}
    out = dict(DEFAULTS)
    out.update({k: v for k, v in data.items() if k in DEFAULTS})
    return out


def save(conf):
    CONF.parent.mkdir(parents=True, exist_ok=True)
    tmp = CONF.with_suffix(".tmp")
    tmp.write_text(json.dumps(conf, indent=2) + "\n")
    tmp.replace(CONF)


def _read(path, default=""):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return default


def has_key(bitmap, code):
    """Whether the kernel's key bitmap (hex words, highest first) has key `code` set."""
    words = bitmap.split()
    i = len(words) - 1 - code // 64
    if not 0 <= i < len(words):
        return False
    try:
        return bool(int(words[i], 16) >> (code % 64) & 1)
    except ValueError:
        return False


def friendly_name(vendor, product, name):
    model = MODELS.get((vendor, product))
    if model:
        return model
    brand = BRANDS.get(vendor)
    if brand == "Xbox":
        return "Xbox Wireless Controller" if "wireless" in name.lower() else "Xbox Controller"
    # Kernel names are often "Sony Interactive Entertainment Wireless Controller" and the
    # like; keep them unless they're empty.
    return name or (brand + " controller" if brand else "Controller")


def batteries(sys_root=None):
    sys_root = sys_root or SYS
    """Device batteries (not the PC's own): {real path of the device they belong to: info}."""
    out = {}
    base = Path(sys_root) / "class" / "power_supply"
    if not base.is_dir():
        return out
    for ps in sorted(base.iterdir()):
        if _read(ps / "scope") != "Device":
            continue
        dev = ps / "device"
        if not dev.exists():
            continue
        cap = _read(ps / "capacity")
        level = _read(ps / "capacity_level")
        info = {
            "percent": int(cap) if cap.isdigit() else None,
            # Some pads only report a level (Low / Normal / High / Full).
            "level": level if level and level != "Unknown" else "",
            "status": _read(ps / "status"),         # Charging / Discharging / Full / ...
        }
        out[str(dev.resolve())] = info
    return out


def controllers(sys_root=None, upower=None):
    """Connected game controllers, one entry per physical controller.

    upower: optional {mac: percent} from UPower / BlueZ, for Bluetooth pads whose battery
    the kernel doesn't report itself.
    """
    sys_root = sys_root or SYS
    base = Path(sys_root) / "class" / "input"
    if not base.is_dir():
        return []
    bats = batteries(sys_root)
    found = {}
    for inp in sorted(base.glob("input*"), key=lambda p: int(p.name[5:] or 0) if p.name[5:].isdigit() else 0):
        if not has_key(_read(inp / "capabilities" / "key"), BTN_SOUTH):
            continue
        vendor = _read(inp / "id" / "vendor").lower()
        product = _read(inp / "id" / "product").lower()
        if (vendor, product) in VIRTUAL:
            continue
        name = _read(inp / "name")
        if "virtual" in name.lower():
            continue
        real = inp.resolve()
        parent = str(real.parent)
        uniq = _read(inp / "uniq").lower()
        key = uniq or parent
        if key in found:
            continue
        bus = BUS.get(_read(inp / "id" / "bustype").lower(), "Wired")
        bat = bats.get(parent) or bats.get(str(real.parent.parent))
        if not bat and upower and uniq in upower:
            bat = {"percent": upower[uniq], "level": "", "status": ""}
        found[key] = {
            "id": key,
            "name": friendly_name(vendor, product, name),
            "brand": BRANDS.get(vendor, ""),
            "connection": bus,
            "mac": uniq if bus == "Bluetooth" else "",
            "battery": bat["percent"] if bat else None,
            "level": bat["level"] if bat else "",
            "charging": bool(bat) and bat["status"] in ("Charging", "Full"),
        }
    return list(found.values())


def battery_text(c):
    if c["battery"] is not None:
        text = f'{c["battery"]}%'
    elif c["level"]:
        text = c["level"]
    else:
        return ""
    return text + (" · charging" if c["charging"] else "")


def is_low(c, threshold):
    if c["charging"]:
        return False
    if c["battery"] is not None:
        return c["battery"] <= threshold
    return c["level"] in ("Low", "Critical")


def status(sys_root=None):
    """What the taskbar pill needs, as one JSON-able dict."""
    conf = load()
    pads = controllers(sys_root)
    # Only ask BlueZ (slower) when a Bluetooth pad's battery isn't in /sys.
    if any(c["connection"] == "Bluetooth" and c["battery"] is None and not c["level"] for c in pads):
        pads = controllers(sys_root, upower_batteries())
    for c in pads:
        c["batteryText"] = battery_text(c)
        c["low"] = is_low(c, conf["low"])
    return {"pill": conf["pill"], "low": conf["low"], "controllers": pads}


# ---------------------------------------------------------------- Bluetooth (BlueZ)
PAIRING_TIPS = [
    ("PlayStation (DualSense, DualShock 4)", "Hold Create (or Share) and the PS button until the light bar flashes quickly."),
    ("Xbox", "Turn it on, then hold the small pair button on top until the Xbox button flashes quickly."),
    ("8BitDo", "Switch it to the right mode (usually X or S), then hold the pair button for 3 seconds."),
    ("Nintendo Switch Pro", "Hold the small sync button on top, next to the USB port, until the lights run."),
]


def _bus():
    import dbus
    return dbus.SystemBus()


def _objects():
    import dbus
    om = dbus.Interface(_bus().get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
    return om.GetManagedObjects()


def adapter():
    """The first Bluetooth adapter's D-Bus path and whether it's on, or (None, False)."""
    hci = Path("/sys/class/bluetooth")
    if not hci.is_dir() or not any(hci.iterdir()):
        return None, False                      # no adapter: don't wake BlueZ at all
    try:
        for path, ifaces in _objects().items():
            if "org.bluez.Adapter1" in ifaces:
                return str(path), bool(ifaces["org.bluez.Adapter1"].get("Powered", False))
    except Exception:
        pass
    return None, False


def is_gamepad(dev):
    """A BlueZ Device1 that looks like a game controller."""
    if str(dev.get("Icon", "")) == "input-gaming":
        return True
    cls = int(dev.get("Class", 0))
    # Major class "peripheral" (0x05), minor bits 2..5 = gamepad (0x02) or joystick (0x01).
    return (cls >> 8) & 0x1F == 0x05 and (cls >> 2) & 0x0F in (0x01, 0x02)


def bt_devices():
    """Bluetooth controllers BlueZ knows about: found nearby, paired or connected."""
    out = []
    try:
        objs = _objects()
    except Exception:
        return out
    for path, ifaces in objs.items():
        dev = ifaces.get("org.bluez.Device1")
        if not dev or not is_gamepad(dev):
            continue
        out.append({
            "path": str(path),
            "mac": str(dev.get("Address", "")).lower(),
            "name": str(dev.get("Alias") or dev.get("Name") or dev.get("Address", "")),
            "paired": bool(dev.get("Paired", False)),
            "connected": bool(dev.get("Connected", False)),
        })
    return sorted(out, key=lambda d: (not d["connected"], not d["paired"], d["name"].lower()))


def upower_batteries():
    """{mac: percent} for Bluetooth devices whose battery BlueZ knows (Battery1)."""
    out = {}
    try:
        objs = _objects()
    except Exception:
        return out
    for _path, ifaces in objs.items():
        dev, bat = ifaces.get("org.bluez.Device1"), ifaces.get("org.bluez.Battery1")
        if dev and bat and "Percentage" in bat:
            out[str(dev.get("Address", "")).lower()] = int(bat["Percentage"])
    return out


def set_powered(on):
    import dbus
    path, _ = adapter()
    if path:
        props = dbus.Interface(_bus().get_object("org.bluez", path), "org.freedesktop.DBus.Properties")
        props.Set("org.bluez.Adapter1", "Powered", dbus.Boolean(on))


def discovery(on):
    import dbus
    path, _ = adapter()
    if not path:
        return
    a = dbus.Interface(_bus().get_object("org.bluez", path), "org.bluez.Adapter1")
    try:
        if on:
            a.StartDiscovery()
        else:
            a.StopDiscovery()
    except dbus.DBusException:
        pass                                    # already on / already off


def pair(path):
    """Pair, trust (so it reconnects by itself) and connect. Returns an error or ""."""
    import dbus
    obj = _bus().get_object("org.bluez", path)
    dev = dbus.Interface(obj, "org.bluez.Device1")
    props = dbus.Interface(obj, "org.freedesktop.DBus.Properties")
    try:
        if not props.Get("org.bluez.Device1", "Paired"):
            dev.Pair(timeout=60)
        props.Set("org.bluez.Device1", "Trusted", dbus.Boolean(True))
        dev.Connect(timeout=30)
        return ""
    except dbus.DBusException as e:
        return _bt_error(e)


def disconnect(path):
    import dbus
    try:
        dbus.Interface(_bus().get_object("org.bluez", path), "org.bluez.Device1").Disconnect()
        return ""
    except dbus.DBusException as e:
        return _bt_error(e)


def forget(path):
    import dbus
    a, _ = adapter()
    if not a:
        return "No Bluetooth adapter"
    try:
        dbus.Interface(_bus().get_object("org.bluez", a), "org.bluez.Adapter1").RemoveDevice(path)
        return ""
    except dbus.DBusException as e:
        return _bt_error(e)


def path_for_mac(mac):
    for d in bt_devices():
        if d["mac"] == mac.lower():
            return d["path"]
    return ""


def _bt_error(e):
    name = e.get_dbus_name() or ""
    if name.endswith("AuthenticationFailed") or name.endswith("AuthenticationRejected"):
        return "Pairing was refused. Put the controller back in pairing mode and try again."
    if name.endswith("AuthenticationTimeout") or "NoReply" in name:
        return "The controller didn't answer. Put it back in pairing mode and try again."
    if name.endswith("AlreadyExists"):
        return ""
    if name.endswith("ConnectionAttemptFailed") or name.endswith("Failed"):
        return "Couldn't connect. Make sure the controller is on and close by."
    return e.get_dbus_message() or name
