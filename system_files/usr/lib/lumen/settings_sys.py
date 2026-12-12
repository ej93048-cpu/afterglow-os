"""Afterglow Settings' own pages, the parts that talk to the system: Wi-Fi (nmcli),
Bluetooth (BlueZ, shared with Afterglow Controllers), appearance (Plasma) and About.

No Qt here. Functions that read something take the command output as an optional
argument so the tests can feed them made-up output.
"""
import json
import os
import platform
import re
import shutil
import subprocess
from pathlib import Path

WALLPAPER_DIRS = ["/usr/share/wallpapers", str(Path.home() / ".local/share/wallpapers")]
LIVING = "org.afterglow.living"
ACCENTS = [
    {"name": "Afterglow violet", "colour": "#8b5cf6"},
    {"name": "Neon magenta", "colour": "#d946ef"},
    {"name": "Ember", "colour": "#f97316"},
    {"name": "Electric blue", "colour": "#3b82f6"},
    {"name": "Cyber teal", "colour": "#14b8a6"},
    {"name": "Sunset amber", "colour": "#f59e0b"},
    {"name": "Rose", "colour": "#f43f5e"},
]


def run(cmd, timeout=20, stdin=None):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, input=stdin)
        return p.returncode, p.stdout, p.stderr
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, "", str(e)


# ---------------------------------------------------------------- Wi-Fi
def _split_terse(line):
    """nmcli -t fields: ':' separates them, '\\:' is a ':' inside one."""
    out, cur, esc = [], "", False
    for ch in line:
        if esc:
            cur += ch
            esc = False
        elif ch == "\\":
            esc = True
        elif ch == ":":
            out.append(cur)
            cur = ""
        else:
            cur += ch
    out.append(cur)
    return out


def wifi_networks(text=None, known=None):
    """Networks in range, strongest first, one entry per name.

    [{ssid, signal, secure, active, known}]"""
    if text is None:
        _, text, _ = run(["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi",
                          "list", "--rescan", "auto"], timeout=25)
    if known is None:
        known = known_wifi()
    best = {}
    for line in text.splitlines():
        f = _split_terse(line)
        if len(f) < 4 or not f[1]:
            continue                                  # hidden networks have no name
        ssid = f[1]
        try:
            signal = int(f[2] or 0)
        except ValueError:
            signal = 0
        sec = f[3].strip()
        net = {"ssid": ssid, "signal": signal, "secure": sec not in ("", "--"),
               "active": f[0].strip() == "*", "known": ssid in known}
        old = best.get(ssid)
        if not old or net["active"] or (not old["active"] and signal > old["signal"]):
            best[ssid] = net
    return sorted(best.values(), key=lambda n: (not n["active"], not n["known"], -n["signal"], n["ssid"].lower()))


def known_wifi(text=None):
    """Names of Wi-Fi networks NetworkManager already has a password for."""
    if text is None:
        _, text, _ = run(["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"])
    out = set()
    for line in text.splitlines():
        f = _split_terse(line)
        if len(f) >= 2 and f[1] in ("802-11-wireless", "wifi"):
            out.add(f[0])
    return out


def wifi_connect(ssid, password=""):
    """Join a network. The password goes to nmcli on stdin (--ask), never on its command
    line where other programs could see it. Returns an error message or ""."""
    if not ssid:
        return "No network chosen."
    if ssid in known_wifi() and not password:
        code, _, err = run(["nmcli", "connection", "up", "id", ssid], timeout=45)
    else:
        code, _, err = run(["nmcli", "--ask", "device", "wifi", "connect", ssid],
                           timeout=45, stdin=(password + "\n") if password else "\n")
    return "" if code == 0 else wifi_error(err)


def wifi_error(err):
    e = (err or "").lower()
    if "secrets were required" in e or "802-1x" in e or "password" in e or "psk" in e:
        return "That password didn't work. Check it and try again."
    if "no network with ssid" in e:
        return "That network is out of range now."
    if "timeout" in e or "timed out" in e:
        return "The network didn't answer in time. Try again closer to the router."
    return (err or "Couldn't connect.").strip().split("\n")[-1].replace("Error: ", "")


def wifi_disconnect():
    _, text, _ = run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "device"])
    for line in text.splitlines():
        f = _split_terse(line)
        if len(f) >= 3 and f[1] == "wifi" and f[2] == "connected":
            run(["nmcli", "device", "disconnect", f[0]])


def wifi_forget(ssid):
    if ssid in known_wifi():
        run(["nmcli", "connection", "delete", "id", ssid])


def wired(text=None):
    """[{device, connected, name}] for Ethernet ports."""
    if text is None:
        _, text, _ = run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"])
    out = []
    for line in text.splitlines():
        f = _split_terse(line)
        if len(f) >= 4 and f[1] == "ethernet":
            out.append({"device": f[0], "connected": f[2] == "connected", "name": f[3]})
    return out


def vpns(text=None):
    """[{name, active}] for saved VPN and WireGuard connections."""
    if text is None:
        _, text, _ = run(["nmcli", "-t", "-f", "NAME,TYPE,ACTIVE", "connection", "show"])
    out = []
    for line in text.splitlines():
        f = _split_terse(line)
        if len(f) >= 3 and f[1] in ("vpn", "wireguard"):
            out.append({"name": f[0], "active": f[2] == "yes"})
    return out


def set_vpn(name, on):
    code, _, err = run(["nmcli", "connection", "up" if on else "down", "id", name], timeout=45)
    return "" if code == 0 else wifi_error(err)


# ---------------------------------------------------------------- Bluetooth
def _controllers_core():
    import importlib.machinery
    import importlib.util
    path = "/usr/lib/afterglow-controllers/core.py"
    loader = importlib.machinery.SourceFileLoader("afterglow_controllers_core", path)
    spec = importlib.util.spec_from_loader(loader.name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


_CTL = None


def ctl():
    global _CTL
    if _CTL is None:
        _CTL = _controllers_core()
    return _CTL


KIND = [  # BlueZ Icon -> what we call it
    ("audio-headset", "Headset"), ("audio-headphones", "Headphones"), ("audio-card", "Speaker"),
    ("input-gaming", "Controller"), ("input-mouse", "Mouse"), ("input-keyboard", "Keyboard"),
    ("input-tablet", "Tablet"), ("phone", "Phone"), ("computer", "Computer"),
]


def bt_devices(objects=None):
    """Every device BlueZ knows: [{path, mac, name, icon, kind, paired, connected, battery}]."""
    if objects is None:
        try:
            objects = ctl()._objects()
        except Exception:
            return []
    out = []
    for path, ifaces in objects.items():
        dev = ifaces.get("org.bluez.Device1")
        if not dev:
            continue
        name = str(dev.get("Alias") or dev.get("Name") or "")
        mac = str(dev.get("Address", ""))
        paired = bool(dev.get("Paired", False))
        if not paired and (not dev.get("Name") or name.replace("-", ":").upper() == mac.upper()):
            continue                         # nameless strangers nearby: just noise
        icon = str(dev.get("Icon", "")) or "bluetooth"
        kind = next((k for prefix, k in KIND if icon.startswith(prefix)), "Device")
        bat = ifaces.get("org.bluez.Battery1") or {}
        out.append({"path": str(path), "mac": mac.lower(), "name": name or mac, "icon": icon,
                    "kind": kind, "paired": paired, "connected": bool(dev.get("Connected", False)),
                    "battery": int(bat["Percentage"]) if "Percentage" in bat else -1})
    return sorted(out, key=lambda d: (not d["connected"], not d["paired"], d["name"].lower()))


def bt_connect(path):
    return ctl().pair(path)


def bt_disconnect(path):
    return ctl().disconnect(path)


def bt_forget(path):
    return ctl().forget(path)


def bt_adapter():
    try:
        return ctl().adapter()
    except Exception:
        return None, False


def bt_power(on):
    try:
        ctl().set_powered(on)
    except Exception:
        pass


def bt_discovery(on):
    try:
        ctl().discovery(on)
    except Exception:
        pass


# ---------------------------------------------------------------- appearance
def kread(group, key, default="", file="kdeglobals"):
    code, out, _ = run(["kreadconfig6", "--file", file, "--group", group, "--key", key,
                        "--default", default])
    return out.strip() if code == 0 else default


def kwrite(group, key, value, file="kdeglobals"):
    """Write a KDE setting and tell running apps (--notify), like KDE's own pages do."""
    run(["kwriteconfig6", "--file", file, "--group", group, "--key", key, "--notify", str(value)])


def appearance():
    try:
        factor = float(kread("KDE", "AnimationDurationFactor", "1"))
    except ValueError:
        factor = 1.0
    return {
        "accent": kread("General", "AccentColor", ""),
        "animation": factor,
        "singleClick": kread("KDE", "SingleClick", "false") == "true",
        "wallpaper": current_wallpaper(),
    }


def set_accent(colour):
    if re.fullmatch(r"#[0-9a-fA-F]{6}", colour or ""):
        subprocess.Popen(["plasma-apply-colorscheme", "--accent-color", colour], start_new_session=True)


def set_animation(factor):
    """0 = no animations ... 1 = KDE's normal speed ... 4 = slow."""
    factor = max(0.0, min(4.0, float(factor)))
    kwrite("KDE", "AnimationDurationFactor", f"{factor:g}")


def set_single_click(on):
    kwrite("KDE", "SingleClick", "true" if on else "false")


def wallpapers(dirs=None):
    """Wallpaper packages: [{id, name, preview, path, scene}]. `scene` is set for the
    Afterglow ones, which the living wallpaper can bring to life."""
    seen, out = set(), []
    for d in dirs or WALLPAPER_DIRS:
        base = Path(d)
        if not base.is_dir():
            continue
        for pkg in sorted(base.iterdir()):
            if pkg.name in seen or not (pkg / "contents").is_dir():
                continue
            name = pkg.name
            try:
                md = json.loads((pkg / "metadata.json").read_text())
                name = md.get("KPlugin", {}).get("Name", name)
            except (OSError, ValueError):
                pass
            preview = pkg / "contents/screenshot.png"
            if not preview.is_file():
                imgs = sorted((pkg / "contents/images").glob("*")) if (pkg / "contents/images").is_dir() else []
                preview = imgs[0] if imgs else None
            if not preview:
                continue
            seen.add(pkg.name)
            out.append({"id": pkg.name, "name": name, "preview": "file://" + str(preview),
                        "path": str(pkg), "scene": pkg.name if pkg.name.startswith("Afterglow") else ""})
    # Afterglow's own first, the plain "Afterglow" leading.
    return sorted(out, key=lambda w: (not w["scene"], w["id"] != "Afterglow", w["name"].lower()))


def _plasma_js(js):
    for tool in (["qdbus6"], ["qdbus"]):
        if shutil.which(tool[0]):
            return run(tool + ["org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell.evaluateScript", js])
    return run(["gdbus", "call", "--session", "--dest", "org.kde.plasmashell", "--object-path",
                "/PlasmaShell", "--method", "org.kde.PlasmaShell.evaluateScript", js])


def wallpaper_script(path="", scene="", living=True):
    """Plasma script that sets every desktop's wallpaper (one place for the logic, tested)."""
    if scene and living:
        body = ("d.wallpaperPlugin = %s; d.currentConfigGroup = ['Wallpaper', %s, 'General'];"
                " d.writeConfig('Scene', %s); d.writeConfig('Animate', true);"
                % (json.dumps(LIVING), json.dumps(LIVING), json.dumps(scene)))
    else:
        body = ("d.wallpaperPlugin = 'org.kde.image'; d.currentConfigGroup = ['Wallpaper', 'org.kde.image', 'General'];"
                " d.writeConfig('Image', %s);" % json.dumps("file://" + path if path and not path.startswith("file://") else path))
    return "desktops().forEach(function (d) { %s });" % body


def set_wallpaper(path="", scene="", living=True):
    if not path and not scene:
        return
    _plasma_js(wallpaper_script(path, scene, living))


def current_wallpaper():
    """{"plugin", "scene", "image"} for the first desktop, read from Plasma's config."""
    cfg = Path.home() / ".config/plasma-org.kde.plasma.desktop-appletsrc"
    try:
        text = cfg.read_text()
    except OSError:
        return {"plugin": "", "scene": "", "image": ""}
    return parse_wallpaper(text)


def parse_wallpaper(text):
    plugin = scene = image = ""
    group = ""
    for line in text.splitlines():
        line = line.strip()
        if line.startswith("["):
            group = line
            continue
        if "=" not in line:
            continue
        k, v = line.split("=", 1)
        if k == "wallpaperplugin" and not plugin:
            plugin = v
        elif k == "Scene" and "[Wallpaper][%s][General]" % LIVING in group and not scene:
            scene = v
        elif k == "Image" and "[Wallpaper][org.kde.image][General]" in group and not image:
            image = v
    return {"plugin": plugin, "scene": scene or ("Afterglow" if plugin == LIVING else ""), "image": image}


# ---------------------------------------------------------------- About
def os_release(text=None):
    if text is None:
        try:
            text = Path("/etc/os-release").read_text()
        except OSError:
            text = ""
    out = {}
    for line in text.splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip().strip('"')
    return out


def cpu_name(text=None):
    if text is None:
        try:
            text = Path("/proc/cpuinfo").read_text()
        except OSError:
            return ""
    for line in text.splitlines():
        if line.startswith("model name"):
            name = line.split(":", 1)[1].strip()
            name = re.sub(r"\((R|TM)\)", "", name)
            name = re.sub(r"\s+\d+-Core Processor$|\s+CPU @.*$| Processor$", "", name)
            return re.sub(r"\s+", " ", name).strip()
    return ""


def memory_gb(text=None):
    if text is None:
        try:
            text = Path("/proc/meminfo").read_text()
        except OSError:
            return 0
    m = re.search(r"MemTotal:\s+(\d+) kB", text)
    return round(int(m.group(1)) / 1024 / 1024) if m else 0


def gpus(text=None):
    """Graphics cards' names from lspci (-mm, machine readable)."""
    if text is None:
        _, text, _ = run(["lspci", "-mm"])
    out = []
    for line in text.splitlines():
        parts = re.findall(r'"([^"]*)"', line)
        if len(parts) >= 3 and ("VGA" in parts[0] or "3D" in parts[0] or "Display" in parts[0]):
            vendor, dev = parts[1], parts[2]
            m = re.search(r"\[([^\]]+)\]\s*$", dev)
            model = m.group(1) if m else dev
            brand = ("NVIDIA" if "NVIDIA" in vendor else "AMD" if ("AMD" in vendor or "ATI" in vendor)
                     else "Intel" if "Intel" in vendor else vendor.split()[0] if vendor else "")
            name = model if model.lower().startswith(brand.lower()) else f"{brand} {model}".strip()
            out.append(name)
    return out


def disk(path="/var"):
    try:
        st = os.statvfs(path)
    except OSError:
        return {"total": 0, "free": 0}
    return {"total": round(st.f_blocks * st.f_frsize / 1e9), "free": round(st.f_bavail * st.f_frsize / 1e9)}


def about():
    rel = os_release()
    name = rel.get("PRETTY_NAME") or rel.get("NAME") or "Afterglow OS"
    _, plasma, _ = run(["plasmashell", "--version"])
    return {
        "os": name,
        "hostname": platform.node(),
        "cpu": cpu_name(),
        "gpus": gpus(),
        "memory": memory_gb(),
        "disk": disk(),
        "kernel": platform.release(),
        "plasma": plasma.strip().replace("plasmashell ", ""),
    }


def rename_pc(name):
    name = re.sub(r"[^A-Za-z0-9-]", "-", name.strip())[:63].strip("-")
    if not name:
        return "Use letters, numbers and dashes."
    code, _, err = run(["hostnamectl", "set-hostname", name], timeout=60)
    return "" if code == 0 else (err.strip() or "Couldn't rename this PC.")
