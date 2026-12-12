"""Afterglow Settings' non-GUI parts: screen changes, KDE module search, launching things.

Screen data comes from /usr/libexec/afterglow-quicksettings (the same back end as the
Quick Settings flyout), which wraps kscreen-doctor.
"""
import glob
import json
import os
import shutil
import subprocess
from pathlib import Path

QS = "/usr/libexec/afterglow-quicksettings"
KCM_DIRS = ["/usr/lib64/qt6/plugins/plasma/kcms/systemsettings",
            "/usr/lib64/qt6/plugins/plasma/kcms/systemsettings_qwidgets",
            "/usr/lib64/qt6/plugins/plasma/kcms"]
PROTONDB = "/usr/libexec/afterglow-protondb"
MANGOHUD_ENV = Path.home() / ".config/environment.d/90-afterglow-mangohud.conf"


def run(cmd, timeout=20):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return p.returncode, p.stdout
    except (OSError, subprocess.TimeoutExpired):
        return 1, ""


def qs(*args, timeout=20):
    code, out = run([QS, *args], timeout=timeout)
    try:
        return json.loads(out)
    except ValueError:
        return {}


# ---------------------------------------------------------------- screens
def fmt_scale(v):
    return f"{round(float(v), 4):g}"


def build_args(screens, edits):
    """kscreen-doctor settings for `edits`, and the settings that undo them.

    screens: list from `afterglow-quicksettings screens`.
    edits:   {output name: {modeId, scale, rotation, x, y, vrr, hdr, enabled, primary}},
             only the keys that changed (values equal to the current ones are ignored).
    """
    apply, revert = [], []
    by_name = {s["name"]: s for s in screens}
    for name, e in edits.items():
        s = by_name.get(name)
        if not s or not e:
            continue
        o = f"output.{name}."

        def changed(key):
            return key in e and e[key] is not None and e[key] != s.get(key)

        if changed("enabled"):
            if e["enabled"]:
                apply.insert(0, o + "enable")
            else:
                continue                          # turning it off: nothing else matters
        if changed("modeId"):
            apply.append(o + "mode." + str(e["modeId"]))
            revert.append(o + "mode." + str(s["modeId"]))
        if "scale" in e and abs(float(e["scale"]) - float(s["scale"])) > 0.001:
            apply.append(o + "scale." + fmt_scale(e["scale"]))
            revert.append(o + "scale." + fmt_scale(s["scale"]))
        if changed("rotation"):
            apply.append(o + "rotation." + e["rotation"])
            revert.append(o + "rotation." + s["rotation"])
        x, y = int(e.get("x", s["x"])), int(e.get("y", s["y"]))
        if (x, y) != (s["x"], s["y"]):
            apply.append(f"{o}position.{x},{y}")
            revert.append(f"{o}position.{s['x']},{s['y']}")
        if changed("vrr") and s.get("vrrCapable"):
            apply.append(o + "vrrpolicy." + e["vrr"])
            revert.append(o + "vrrpolicy." + s["vrr"])
        if changed("hdr") and s.get("hdrCapable"):
            apply.append(o + ("hdr.enable" if e["hdr"] else "hdr.disable"))
            revert.append(o + ("hdr.enable" if s["hdr"] else "hdr.disable"))
        if e.get("primary") and not s.get("primary"):
            apply.append(o + "priority.1")
            old = next((p for p in screens if p.get("primary")), None)
            if old:
                revert.append(f"output.{old['name']}.priority.1")
    # Turning a screen off goes last (another one is set up first); undoing it comes first.
    for name, e in edits.items():
        s = by_name.get(name)
        if s and "enabled" in e and e["enabled"] != s["enabled"]:
            if e["enabled"]:
                revert.append(f"output.{name}.disable")
            else:
                apply.append(f"output.{name}.disable")
                revert.insert(0, f"output.{name}.enable")
    return apply, revert


def screens():
    data = qs("screens")
    return data.get("screens", []), data.get("tearing", True)


def screen_set(settings):
    if not settings:
        return {"ok": True, "error": ""}
    r = qs("screen-set", *settings, timeout=30)
    return r or {"ok": False, "error": "The display back end didn't answer."}


# ---------------------------------------------------------------- KDE modules
def _cbor(d, i):
    """Decode one CBOR item at d[i] (enough of CBOR for Qt's plugin metadata)."""
    ib = d[i]; i += 1
    major, info = ib >> 5, ib & 31
    if ib == 0xff:
        return StopIteration, i
    if info < 24:
        n = info
    elif info in (24, 25, 26, 27):
        size = 1 << (info - 24)
        n = int.from_bytes(d[i:i + size], "big"); i += size
    elif info == 31:
        n = None                                  # indefinite length
    else:
        raise ValueError("bad CBOR")
    if major == 0:
        return n, i
    if major == 1:
        return -1 - n, i
    if major in (2, 3):
        if n is None:
            parts = []
            while d[i] != 0xff:
                part, i = _cbor(d, i)
                parts.append(part)
            v = "".join(parts) if major == 3 else b"".join(parts)
            return v, i + 1
        raw = d[i:i + n]
        return (raw.decode("utf-8", "replace") if major == 3 else raw), i + n
    if major == 4:
        out = []
        while n is None or len(out) < n:
            v, i = _cbor(d, i)
            if v is StopIteration:
                break
            out.append(v)
        return out, i
    if major == 5:
        out, k = {}, 0
        while n is None or k < n:
            key, i = _cbor(d, i)
            if key is StopIteration:
                break
            out[key], i = _cbor(d, i)
            k += 1
        return out, i
    if major == 6:
        return _cbor(d, i)                        # skip the tag
    return {20: False, 21: True, 22: None}.get(info), i


def plugin_metadata(path):
    """The JSON metadata Qt 6 embeds in a plugin (an ELF note named "qt-project!")."""
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        return {}
    at = data.find(b"qt-project!\0")
    if at < 0:
        return {}
    try:
        meta, _ = _cbor(data, at + 12 + 4)       # skip the name and Qt's 4-byte header
        return meta.get(4, {}) if isinstance(meta, dict) else {}
    except (IndexError, ValueError, AttributeError):
        return {}


def _localized(kp, key, lang):
    for k in (f"{key}[{lang}]", f"{key}[{lang.split('_')[0]}]", key):
        if kp.get(k):
            return kp[k]
    return ""


def kde_modules():
    """Every KDE settings module: id, name, description, icon, keywords."""
    lang = (os.environ.get("LANG") or "en").split(".")[0]
    found = {}
    for d in KCM_DIRS:
        for path in sorted(glob.glob(os.path.join(d, "kcm_*.so"))):
            kid = os.path.basename(path)[:-3]
            if kid in found:
                continue
            md = plugin_metadata(path)
            kp = md.get("KPlugin") or {}
            if not kp:
                continue
            kw = _localized(md, "X-KDE-Keywords", lang)
            if isinstance(kw, list):
                kw = ",".join(kw)
            found[kid] = {"id": kid, "name": _localized(kp, "Name", lang) or kid,
                          "description": _localized(kp, "Description", lang),
                          "icon": kp.get("Icon", "preferences-system"), "keywords": str(kw)}
    return sorted(found.values(), key=lambda m: m["name"].lower())


def search(query, own, modules):
    """Our own entries first, then KDE modules; name matches beat keyword matches."""
    q = query.strip().lower()
    if not q:
        return []
    scored = []
    for item in own + modules:
        name = item["name"].lower()
        hay = " ".join([item.get("description", ""), item.get("keywords", "")]).lower()
        if name.startswith(q):
            score = 0
        elif q in name:
            score = 1
        elif q in hay:
            score = 2
        else:
            continue
        scored.append((score, 0 if item.get("own") else 1, item["name"].lower(), item))
    scored.sort(key=lambda t: t[:3])
    return [t[3] for t in scored[:40]]


def open_kcm(kid, extra=()):
    """A KDE settings module in its own window. Always kcmshell6: `systemsettings` is
    Afterglow Settings now and would send our own modules straight back to us."""
    cmd = ["kcmshell6", kid]
    if extra:
        cmd += ["--args", " ".join(extra)]
    try:
        subprocess.Popen(cmd, start_new_session=True)
    except OSError:
        pass


# ---------------------------------------------------------------- apps
def app_dirs():
    data = os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    home = os.environ.get("XDG_DATA_HOME", str(Path.home() / ".local/share"))
    extra = [home, str(Path.home() / ".local/share/flatpak/exports/share"),
             "/var/lib/flatpak/exports/share"]
    return [os.path.join(d, "applications") for d in extra + data]


def find_desktop(app_id):
    for d in app_dirs():
        p = os.path.join(d, app_id + ".desktop")
        if os.path.isfile(p):
            return p
    return ""


def launch(app_id):
    path = find_desktop(app_id)
    if not path:
        return False
    if shutil.which("kstart"):
        subprocess.Popen(["kstart", "--application", path], start_new_session=True)
    else:
        subprocess.Popen(["gio", "launch", path], start_new_session=True)
    return True


def open_store(app_id):
    subprocess.Popen(["xdg-open", f"appstream://{app_id}"], start_new_session=True)


def sign_out():
    subprocess.Popen(["dbus-send", "--session", "--type=method_call", "--dest=org.kde.LogoutPrompt",
                      "/LogoutPrompt", "org.kde.LogoutPrompt.promptLogout"], start_new_session=True)


def switch_to_game_mode():
    """Sign out and straight back in to Afterglow Game Mode (afterglow-session)."""
    subprocess.Popen(["afterglow-session", "gamemode"], start_new_session=True)


# ---------------------------------------------------------------- MangoHud
def mangohud_enabled():
    try:
        return "MANGOHUD=1" in MANGOHUD_ENV.read_text()
    except OSError:
        return False


def set_mangohud(on):
    if on:
        MANGOHUD_ENV.parent.mkdir(parents=True, exist_ok=True)
        MANGOHUD_ENV.write_text("# Written by Afterglow Settings (Games > Performance overlay)\nMANGOHUD=1\n")
    else:
        try:
            MANGOHUD_ENV.unlink()
        except FileNotFoundError:
            pass
    # Takes effect for apps started from now on in this session too.
    run(["systemctl", "--user", "set-environment" if on else "unset-environment",
         "MANGOHUD=1" if on else "MANGOHUD"])
    run(["dbus-update-activation-environment", "--systemd", "MANGOHUD=" + ("1" if on else "0")])


# ---------------------------------------------------------------- ProtonDB
TIER_ORDER = {"borked": 0, "bronze": 1, "silver": 2, "gold": 3, "platinum": 4, "pending": 5}


def protondb_library(offline=False):
    """Installed Steam games with their ProtonDB ratings, the ones that run worst first
    (they're the ones worth a look), then alphabetical. Games without a rating last."""
    code, out = run([PROTONDB, "library", *(["--offline"] if offline else [])], timeout=90)
    try:
        games = json.loads(out)
    except ValueError:
        return []
    if not isinstance(games, list):
        return []

    def key(g):
        tier = (g.get("protondb") or {}).get("tier", "")
        return (TIER_ORDER.get(tier, 6), str(g.get("title", "")).lower())
    return sorted((g for g in games if isinstance(g, dict)), key=key)
