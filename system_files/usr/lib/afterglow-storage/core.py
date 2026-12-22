"""Afterglow Storage: finds space that can safely be freed, and frees it.

Shared by the window (app.py) and `afterglow-storage --json`, so nothing here imports Qt.

What it looks at:
  * Steam shader caches. Caches of games that are no longer installed are leftovers;
    caches of installed games can go too (Steam rebuilds them, the first minutes of
    play may stutter), but aren't ticked by default.
  * Leftover Proton prefixes: the Windows folder Proton made for a game that has since
    been uninstalled. Some games keep their saves there, so a prefix with saves in it
    isn't ticked by default (Afterglow Backup keeps a copy of them).
  * Unused Flatpak runtimes (what `flatpak uninstall --unused` would remove).
  * The previous Afterglow OS version kept for going back, and update leftovers.
  * Thumbnails cached by the file manager.

Steam folders are deleted here as the user; the OS and system Flatpak parts go through
/usr/libexec/afterglow-storage-admin (pkexec), which only does those fixed things.
"""
import json
import os
import re
import shutil
import subprocess
from pathlib import Path

try:
    import pacman_storage as packaged     # only in the CachyOS edition (cachyos/overlay)
except ImportError:
    packaged = None

ADMIN = "/usr/libexec/afterglow-storage-admin"
# Tests point these at a made-up home and /proc.
HOME = Path(os.environ.get("AFTERGLOW_STORAGE_HOME", str(Path.home())))
PROC = Path(os.environ.get("AFTERGLOW_STORAGE_PROC", "/proc"))

# App ids of non-Steam games added to Steam ("shortcuts") have the top bit set; their
# Proton prefixes have no app manifest, but they're not leftovers.
SHORTCUT_MIN = 2 ** 31
# Where Windows games keep saves inside a prefix (under drive_c/users/<name>/).
SAVE_DIRS = ("Documents", "Saved Games", "AppData/Roaming", "AppData/Local", "AppData/LocalLow")


# ------------------------------------------------------------------ helpers
def size_of(path):
    """Bytes on disk under `path`, without following links."""
    total = 0
    try:
        st = os.lstat(path)
    except OSError:
        return 0
    if not os.path.isdir(path) or os.path.islink(path):
        return st.st_blocks * 512
    for root, dirs, files in os.walk(path):
        for name in dirs + files:
            try:
                total += os.lstat(os.path.join(root, name)).st_blocks * 512
            except OSError:
                pass
    return total


def human(n):
    """'4.2 GB' style sizes (powers of 1000, like Dolphin and KDE's disk usage)."""
    n = float(n)
    for unit in ("bytes", "KB", "MB", "GB", "TB"):
        if n < 1000 or unit == "TB":
            return f"{int(n)} bytes" if unit == "bytes" else f"{n:.1f} {unit}"
        n /= 1000
    return ""


def run(cmd, timeout=120, input=None):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, input=input)
        return p.returncode, p.stdout, p.stderr
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, "", str(e)


# ------------------------------------------------------------------ Steam
def steam_roots(home=None):
    """Steam installs: the Fedora package's, and Flathub Steam's if it's there."""
    home = Path(home or HOME)
    out = []
    for p in (home / ".local/share/Steam", home / ".var/app/com.valvesoftware.Steam/.local/share/Steam"):
        if (p / "steamapps").is_dir():
            out.append(p)
    return out


def _vdf_paths(text):
    return [m.replace("\\\\", "\\") for m in re.findall(r'"path"\s+"([^"]+)"', text)]


def steam_libraries(home=None):
    """Every steamapps folder: the main one and the extra libraries from libraryfolders.vdf."""
    seen, out = set(), []
    for root in steam_roots(home):
        candidates = [root / "steamapps"]
        try:
            text = (root / "steamapps/libraryfolders.vdf").read_text(errors="replace")
            candidates += [Path(p) / "steamapps" for p in _vdf_paths(text)]
        except OSError:
            pass
        for c in candidates:
            try:
                key = c.resolve()
            except OSError:
                continue
            if c.is_dir() and key not in seen:
                seen.add(key)
                out.append(c)
    return out


def installed_games(libraries):
    """{appid: name} for every installed app (games, Proton versions, runtimes)."""
    games = {}
    for lib in libraries:
        for acf in lib.glob("appmanifest_*.acf"):
            appid = acf.stem.split("_", 1)[1]
            try:
                m = re.search(r'"name"\s+"([^"]*)"', acf.read_text(errors="replace"))
            except OSError:
                m = None
            games[appid] = m.group(1) if m else f"Steam app {appid}"
    return games


def _game_id(name):
    """The app id a shadercache/compatdata folder belongs to, or None if it isn't a game's."""
    if not name.isdigit() or name == "0":
        return None
    if int(name) >= SHORTCUT_MIN:
        return None
    return name


def has_saves(prefix):
    """Whether a Proton prefix holds files where Windows games keep saves."""
    users = Path(prefix) / "pfx/drive_c/users"
    try:
        people = [u for u in users.iterdir() if u.is_dir() and not u.is_symlink() and u.name != "Public"]
    except OSError:
        return False
    for user in people:
        for sub in SAVE_DIRS:
            d = user / sub
            if d.is_symlink() or not d.is_dir():
                continue
            for _root, _dirs, files in os.walk(d):
                if files:
                    return True
    return False


def steam_running():
    try:
        for p in PROC.iterdir():
            if p.name.isdigit():
                try:
                    if (p / "comm").read_text().strip() in ("steam", "steamwebhelper"):
                        return True
                except OSError:
                    pass
    except OSError:
        pass
    return False


def scan_steam(home=None):
    libs = steam_libraries(home)
    games = installed_games(libs)
    shader, proton = [], []
    for lib in libs:
        for kind, out in (("shadercache", shader), ("compatdata", proton)):
            folder = lib / kind
            try:
                entries = sorted(folder.iterdir())
            except OSError:
                continue
            for d in entries:
                appid = _game_id(d.name)
                if appid is None or d.is_symlink() or not d.is_dir():
                    continue
                installed = appid in games
                if kind == "compatdata" and installed:
                    continue          # the prefix of an installed game is never a leftover
                size = size_of(d)
                if size == 0:
                    continue
                item = {"id": f"{kind}:{d}", "path": str(d), "size": size, "appid": appid,
                        "name": games.get(appid, f"Uninstalled game ({appid})"), "installed": installed}
                if kind == "compatdata":
                    item["saves"] = has_saves(d)
                    item["selected"] = not item["saves"]
                else:
                    item["selected"] = not installed
                out.append(item)
    return shader, proton


def _allowed(path, home=None):
    """Only game folders directly inside a Steam library's shadercache or compatdata, or
    the thumbnail cache, may be deleted."""
    p = Path(path)
    if p.is_symlink():
        return False
    if p.parent.name in ("shadercache", "compatdata") and _game_id(p.name):
        return any(p.parent.parent.resolve() == lib.resolve() for lib in steam_libraries(home))
    return p == thumbnails_dir(home)


# ------------------------------------------------------------------ other caches
def thumbnails_dir(home=None):
    return Path(home or HOME) / ".cache/thumbnails"


# ------------------------------------------------------------------ Flatpak
def unused_flatpaks(installation="system"):
    """Refs `flatpak uninstall --unused` would remove, e.g. ['runtime/org.kde.Platform/x86_64/6.7'].
    flatpak has no dry run, so ask it and answer no."""
    code, out, _ = run(["flatpak", "uninstall", f"--{installation}", "--unused"], input="n\n", timeout=60)
    return parse_unused(out)


ARCHES = {"x86_64", "i386", "aarch64", "arm"}


def parse_unused(text, arch=None):
    """Refs from flatpak's list, which looks like " 1.  [-]  org.kde.Platform  x86_64  6.7"
    (columns vary between versions; arch may be missing) or, in older versions,
    "org.kde.Platform/x86_64/6.7"."""
    arch = arch or os.uname().machine
    refs = []
    for line in text.splitlines():
        m = re.search(r"\b((?:runtime/)?[A-Za-z0-9_\-]+(?:\.[A-Za-z0-9_\-]+)+/[A-Za-z0-9_]+/[A-Za-z0-9_.\-]+)", line)
        if m:
            refs.append(m.group(1).removeprefix("runtime/"))
            continue
        m = re.match(r"\s*\d+\.\s+(?:\[.\]\s+)?([A-Za-z0-9_\-]+(?:\.[A-Za-z0-9_\-]+)+)\s+(.+)$", line)
        if not m:
            continue
        cols = m.group(2).split()
        if cols and cols[0] in ARCHES:
            ref_arch, branch = cols[0], (cols[1] if len(cols) > 1 else "")
        else:
            ref_arch, branch = arch, (cols[0] if cols else "")
        if branch:
            refs.append(f"{m.group(1)}/{ref_arch}/{branch}")
    return refs


def flatpak_size(ref, installation="system", home=None):
    base = Path("/var/lib/flatpak") if installation == "system" else Path(home or HOME) / ".local/share/flatpak"
    return size_of(base / "runtime" / ref)


# ------------------------------------------------------------------ OS deployments
def deployments():
    code, out, _ = run(["rpm-ostree", "status", "--json"], timeout=60)
    try:
        return json.loads(out).get("deployments", []) if code == 0 else []
    except ValueError:
        return []


def old_deployments(deps):
    """Versions kept besides the one running and an update waiting for a restart."""
    return [d for d in deps if not d.get("booted") and not d.get("staged")]


# ------------------------------------------------------------------ the scan
def scan(home=None, with_system=True):
    """Everything that could be freed, as categories of items. Each item has an id, a
    size in bytes (0 when it can't be known up front) and whether it's ticked by default."""
    home = Path(home or HOME)
    shader, proton = scan_steam(home)
    cats = [
        {"key": "shader", "title": "Steam shader caches",
         "description": "Leftovers of uninstalled games are ticked. Installed games' caches are rebuilt "
                        "by Steam the next time you play; the first minutes may stutter.",
         "items": shader},
        {"key": "proton", "title": "Leftover Proton prefixes",
         "description": "The Windows folder Proton made for a game you've uninstalled. Ones that seem "
                        "to hold saves aren't ticked: Steam Cloud games are safe, others lose those saves.",
         "items": proton},
    ]
    thumbs = thumbnails_dir(home)
    tsize = size_of(thumbs)
    if tsize:
        cats.append({"key": "cache", "title": "Thumbnails", "description":
                     "Picture and video previews the file manager makes again when needed.",
                     "items": [{"id": f"cache:{thumbs}", "path": str(thumbs), "name": "Thumbnail cache",
                                "size": tsize, "selected": True}]})
    if with_system:
        fp = []
        for inst in ("system", "user"):
            refs = unused_flatpaks(inst)
            if refs:
                names = [r.split("/")[0].rsplit(".", 1)[-1] + " " + r.split("/")[-1] for r in refs]
                fp.append({"id": f"flatpak:{inst}", "refs": refs, "selected": True,
                           "name": (f"{len(refs)} runtimes" if len(refs) > 1 else "1 runtime")
                                   + ("" if inst == "system" else " (yours only)"),
                           "detail": ", ".join(names),
                           "size": sum(flatpak_size(r, inst, home) for r in refs)})
        if fp:
            cats.append({"key": "flatpak", "title": "Unused app runtimes", "description":
                         "Flatpak runtimes no installed app uses any more.", "items": fp})
        os_items = packaged.items() if packaged else [
                    {"id": "os:leftovers", "name": "Update leftovers", "size": 0, "selected": True,
                     "detail": "Downloaded update data that isn't needed any more."}]
        for d in ([] if packaged else old_deployments(deployments())):
            if d.get("pinned"):
                continue
            os_items.append({"id": "os:rollback", "name": f"Previous version {d.get('version') or ''}".strip(),
                             "size": 0, "selected": False,
                             "detail": "Kept so you can go back to it from the boot menu. "
                                       "After removing it you can't, until the next update."})
            break
        cats.append({"key": "os", "title": "Afterglow OS", "description":
                     "Space used by older versions of the system. Shown in the total once freed.",
                     "items": os_items})
    for c in cats:
        c["size"] = sum(i["size"] for i in c["items"])
    return [c for c in cats if c["items"]]


# ------------------------------------------------------------------ cleaning
def clean(ids, home=None, admin=None):
    """Free the items whose ids are given. Returns (bytes freed, [error messages])."""
    home = Path(home or HOME)
    admin = admin if admin is not None else ADMIN
    freed, errors = 0, []
    ids = list(dict.fromkeys(ids))
    if any(i.startswith(("shadercache:", "compatdata:")) for i in ids) and steam_running():
        errors.append("Close Steam first, then free the Steam caches and prefixes.")
        ids = [i for i in ids if not i.startswith(("shadercache:", "compatdata:"))]

    root_actions = []
    for item in ids:
        kind, _, rest = item.partition(":")
        if kind in ("shadercache", "compatdata", "cache"):
            path = Path(rest)
            if not _allowed(path, home):
                errors.append(f"Skipped {path}: not a cache or prefix folder.")
                continue
            size = size_of(path)
            try:
                if kind == "cache":
                    for child in path.iterdir():
                        if child.is_dir() and not child.is_symlink():
                            shutil.rmtree(child)
                        else:
                            child.unlink()
                else:
                    shutil.rmtree(path)
                freed += size
            except OSError as e:
                errors.append(f"Couldn't remove {path.name}: {e.strerror or e}")
                freed += size - size_of(path)
        elif item == "flatpak:user":
            code, _, err = run(["flatpak", "uninstall", "--user", "--unused", "-y", "--noninteractive"], timeout=600)
            if code:
                errors.append("Couldn't remove unused runtimes: " + (err.strip().splitlines() or ["error"])[-1])
        elif item == "flatpak:system":
            root_actions.append("flatpak-unused")
        elif item == "os:leftovers":
            root_actions.append("os-leftovers")
        elif item == "os:rollback":
            root_actions.append("os-rollback")
    if root_actions:
        code, _, err = run(["pkexec", admin, *root_actions], timeout=1800)
        if code in (126, 127):
            errors.append("System space wasn't freed: the password prompt was cancelled.")
        elif code:
            errors.append("Freeing system space failed: " + (err.strip().splitlines() or ["error"])[-1])
    return freed, errors


def disk(home=None):
    """Free and total space where home and the system live."""
    out = []
    for label, path in (("Home", Path(home or HOME)), ("System", Path("/sysroot") if Path("/sysroot").exists() else Path("/"))):
        try:
            u = shutil.disk_usage(path)
        except OSError:
            continue
        if out and os.stat(path).st_dev == os.stat(Path(home or HOME)).st_dev:
            continue              # same drive (the usual btrfs install): show it once
        out.append({"label": label, "free": u.free, "total": u.total,
                    "text": f"{human(u.free)} free of {human(u.total)}"})
    return out
