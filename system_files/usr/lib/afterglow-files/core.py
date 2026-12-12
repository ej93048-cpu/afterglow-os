"""Afterglow Files: everything that isn't the window.

Listing folders, places, drives, games, search, and the file actions (new folder,
rename, copy, move, trash, restore). No Qt here, so it can be tested on its own:

    python3 -m unittest tests/test_files.py
"""
import importlib.util
import json
import mimetypes
import os
import re
import shutil
import sqlite3
import stat
import subprocess
import time
from datetime import datetime
from pathlib import Path
from urllib.parse import quote, unquote

HOME = Path(os.environ.get("AFTERGLOW_FILES_HOME", str(Path.home())))
MOUNTINFO = Path(os.environ.get("AFTERGLOW_FILES_MOUNTINFO", "/proc/self/mountinfo"))

# Views that aren't folders on disk.
GAMES, PC, TRASH = "games:", "pc:", "trash:"

# Afterglow Storage's Steam helpers (library folders, installed games), shared rather than copied.
_spec = importlib.util.spec_from_file_location(
    "afterglow_storage_core", Path(__file__).resolve().parent.parent / "afterglow-storage/core.py")
storage = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(storage)


# ------------------------------------------------------------------ text
def human(n):
    """'4.2 GB' style sizes, the same as Afterglow Storage and Dolphin."""
    return storage.human(n)


def when(ts, now=None):
    """'Today, 18:40', 'Yesterday, 22:14', '9 Dec' or '9 Dec 2024'."""
    now = datetime.fromtimestamp(now if now is not None else time.time())
    t = datetime.fromtimestamp(ts)
    days = (now.date() - t.date()).days
    if days == 0:
        return f"Today, {t:%H:%M}"
    if days == 1:
        return f"Yesterday, {t:%H:%M}"
    if t.year == now.year:
        return f"{t.day} {t:%b}"
    return f"{t.day} {t:%b} {t.year}"


def natural_key(name):
    """Sort 'clip 2' before 'clip 10', ignoring case."""
    return [int(p) if p.isdigit() else p.casefold() for p in re.split(r"(\d+)", name)]


# ------------------------------------------------------------------ kinds
# (category, label, icon) by extension, for what mimetypes doesn't know or names badly.
EXT = {
    "zst": ("archive", "Archive", "application-x-compressed-tar"),
    "tgz": ("archive", "Archive", "application-x-compressed-tar"),
    "7z": ("archive", "Archive", "application-x-7z-compressed"),
    "rar": ("archive", "Archive", "application-x-rar"),
    "iso": ("disc", "Disc image", "application-x-cd-image"),
    "exe": ("app", "Windows program", "application-x-ms-dos-executable"),
    "msi": ("app", "Windows installer", "application-x-msi"),
    "appimage": ("app", "AppImage", "application-x-executable"),
    "flatpakref": ("app", "Flatpak app", "application-vnd.flatpak.ref"),
    "sh": ("code", "Shell script", "application-x-shellscript"),
    "py": ("code", "Python", "text-x-python"),
    "md": ("text", "Markdown", "text-markdown"),
    "json": ("code", "JSON", "application-json"),
    "vdf": ("code", "Steam config", "text-plain"),
    "acf": ("code", "Steam config", "text-plain"),
    "log": ("text", "Log", "text-x-log"),
    "ods": ("doc", "Spreadsheet", "x-office-spreadsheet"),
    "xlsx": ("doc", "Spreadsheet", "x-office-spreadsheet"),
    "odt": ("doc", "Document", "x-office-document"),
    "docx": ("doc", "Document", "x-office-document"),
    "pdf": ("doc", "PDF", "application-pdf"),
    "m3u": ("audio", "Playlist", "audio-x-mpegurl"),
}
CATEGORY = {"image": ("Image", "image-x-generic"), "video": ("Video", "video-x-generic"),
            "audio": ("Audio", "audio-x-generic"), "text": ("Text", "text-plain")}


def kind_of(name, is_dir=False):
    """(category, label, icon) for a file name: category is folder, image, video, audio,
    archive, disc, app, code, text, doc or file; icon is a freedesktop icon name."""
    if is_dir:
        return "folder", "Folder", "folder"
    ext = name.rsplit(".", 1)[-1].lower() if "." in name.strip(".") else ""
    if ext in EXT:
        return EXT[ext]
    mime = mimetypes.guess_type(name, strict=False)[0] or ""
    top = mime.split("/")[0]
    if top in CATEGORY:
        label, icon = CATEGORY[top]
        return top, label, mime.replace("/", "-") if top != "text" else icon
    if mime in ("application/zip", "application/x-tar", "application/gzip", "application/x-xz",
                "application/x-bzip2", "application/x-compressed-tar"):
        return "archive", "Archive", mime.replace("/", "-")
    if mime:
        return "file", (ext.upper() + " file") if ext else "File", mime.replace("/", "-")
    return "file", (ext.upper() + " file") if ext else "File", "application-octet-stream"


# ------------------------------------------------------------------ folders
def entry(path, st=None):
    """One file or folder as the window shows it."""
    path = Path(path)
    try:
        lst = st or os.lstat(path)
    except OSError:
        return None
    link = stat.S_ISLNK(lst.st_mode)
    try:
        real = os.stat(path) if link else lst
    except OSError:
        real = lst                    # a broken link
    is_dir = stat.S_ISDIR(real.st_mode)
    cat, label, icon = kind_of(path.name, is_dir)
    ext = "" if is_dir or "." not in path.name.strip(".") else path.name.rsplit(".", 1)[-1].lower()
    return {
        "name": path.name, "path": str(path), "dir": is_dir, "link": link,
        "hidden": path.name.startswith("."), "size": 0 if is_dir else real.st_size,
        "mtime": real.st_mtime, "ext": ext, "cat": cat, "kind": label, "icon": icon,
    }


SORTS = ("name", "newest", "size", "kind")


def sort_entries(items, by="name"):
    """Folders first, then files; by name, newest first, biggest first or kind."""
    key = {
        "name": lambda e: natural_key(e["name"]),
        "newest": lambda e: -e["mtime"],
        "size": lambda e: -e["size"],
        "kind": lambda e: (e["kind"].casefold(), natural_key(e["name"])),
    }.get(by, lambda e: natural_key(e["name"]))
    return sorted(items, key=lambda e: (not e["dir"], key(e)))


def list_dir(path, hidden=False, by="name"):
    """The folder's contents. Raises OSError if it can't be read."""
    out = []
    with os.scandir(path) as it:
        for d in it:
            if not hidden and d.name.startswith("."):
                continue
            try:
                e = entry(d.path, d.stat(follow_symlinks=False))
            except OSError:
                continue
            if e:
                out.append(e)
    return sort_entries(out, by)


def count_items(path, hidden=False):
    """How many things are in a folder (for '14 items'), or None if it can't be read."""
    try:
        with os.scandir(path) as it:
            return sum(1 for d in it if hidden or not d.name.startswith("."))
    except OSError:
        return None


def crumbs(path, home=None):
    """The path bar: [{'name', 'path'}], starting at Home for anything inside it."""
    home = Path(home or HOME)
    path = Path(path)
    if path == home or home in path.parents:
        parts = [{"name": "Home", "path": str(home)}]
        cur = home
        for p in path.relative_to(home).parts:
            cur = cur / p
            parts.append({"name": p, "path": str(cur)})
        return parts
    parts = [{"name": "Computer", "path": "/"}]
    cur = Path("/")
    for p in path.parts[1:]:
        cur = cur / p
        parts.append({"name": p, "path": str(cur)})
    return parts


# ------------------------------------------------------------------ places and drives
USER_DIRS = (("DESKTOP", "Desktop", "user-desktop"), ("DOCUMENTS", "Documents", "folder-documents"),
             ("DOWNLOAD", "Downloads", "folder-download"), ("PICTURES", "Pictures", "folder-pictures"),
             ("MUSIC", "Music", "folder-music"), ("VIDEOS", "Videos", "folder-videos"))


def user_dirs(home=None):
    """{'DOWNLOAD': Path, ...} from ~/.config/user-dirs.dirs, with the usual names as fallback."""
    home = Path(home or HOME)
    found = {}
    try:
        text = (home / ".config/user-dirs.dirs").read_text()
        for key, val in re.findall(r'^XDG_([A-Z]+)_DIR="([^"]*)"', text, re.M):
            found[key] = Path(val.replace("$HOME", str(home)))
    except OSError:
        pass
    return {key: found.get(key, home / name) for key, name, _ in USER_DIRS}


def places(home=None):
    """The sidebar's Places, in order. Folders that don't exist are left out."""
    home = Path(home or HOME)
    dirs = user_dirs(home)
    out = [{"name": "Home", "path": str(home), "icon": "user-home"}]
    for key, name, icon in USER_DIRS:
        p = dirs[key]
        if p != home and p.is_dir():
            out.append({"name": p.name, "path": str(p), "icon": icon})
    out.append({"name": "Games", "path": GAMES, "icon": "input-gaming"})
    clips = dirs["VIDEOS"] / "Clips"
    if clips.is_dir():
        out.append({"name": "Clips", "path": str(clips), "icon": "camera-video"})
    out.append({"name": "Trash", "path": TRASH, "icon": "user-trash"})
    return out


REAL_FS = {"ext4", "ext3", "btrfs", "xfs", "f2fs", "vfat", "exfat", "ntfs", "ntfs3", "fuseblk", "bcachefs"}
HIDDEN_MOUNTS = ("/boot", "/sysroot", "/var", "/etc", "/usr", "/proc", "/sys", "/dev", "/run/user", "/tmp")


def _unescape(s):
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), s)


def mounts(mountinfo=None):
    """[(mount point, fs type, source)] for real filesystems, from /proc/self/mountinfo."""
    out = []
    try:
        lines = Path(mountinfo or MOUNTINFO).read_text().splitlines()
    except OSError:
        return out
    for line in lines:
        left, _, right = line.partition(" - ")
        f, r = left.split(), right.split()
        if len(f) < 5 or len(r) < 2:
            continue
        point, fstype, source = _unescape(f[4]), r[0], r[1]
        if fstype in REAL_FS and source.startswith("/dev/"):
            out.append((point, fstype, source))
    return out


def drive_label(point, home=None):
    p = Path(point)
    if point == "/":
        return "System"
    if len(p.parts) >= 4 and p.parts[1] in ("run", "media") and "media" in p.parts:
        return p.name                         # /run/media/<user>/<LABEL>
    return p.name or point


def drives(home=None, mountinfo=None):
    """The main drive ('System', where Home lives) and every other mounted drive:
    [{'name', 'path', 'free', 'total', 'used' (0..1), 'freeText', 'removable'}]."""
    home = Path(home or HOME)
    out, seen = [], set()

    def add(name, path, removable=False):
        try:
            u = shutil.disk_usage(path)
            dev = os.stat(path).st_dev
        except OSError:
            return
        if dev in seen or u.total == 0:
            return
        seen.add(dev)
        out.append({"name": name, "path": str(path), "free": u.free, "total": u.total,
                    "used": round(1 - u.free / u.total, 3), "freeText": f"{human(u.free)} free",
                    "totalText": human(u.total), "removable": removable})

    add("System", home)
    for point, fstype, source in mounts(mountinfo):
        if point == "/" or any(point == h or point.startswith(h + "/") for h in HIDDEN_MOUNTS):
            continue
        removable = point.startswith(("/run/media/", "/media/"))
        add(drive_label(point, home), point, removable)
    return out


# ------------------------------------------------------------------ games
def _read(path):
    try:
        return Path(path).read_text(errors="replace")
    except OSError:
        return ""


def _acf(text, key):
    m = re.search(r'"%s"\s+"([^"]*)"' % key, text)
    return m.group(1) if m else ""


def _proton_of(lib, appid):
    """The Proton build a game last ran with, from its prefix's config_info."""
    first = _read(lib / "compatdata" / appid / "config_info").splitlines()[:1]
    if not first:
        return ""
    v = first[0].strip()
    m = re.match(r"^(GE-Proton[\w.-]+|Proton[- ][\w.-]+)", v)
    if m:
        return m.group(1).replace("-", " ", 1) if m.group(1).startswith("Proton-") else m.group(1)
    return "Proton " + v.split("-")[0] if re.match(r"^\d", v) else v


def steam_art(root, appid):
    """The game's wide header picture from Steam's library cache, or ''."""
    cache = Path(root) / "appcache/librarycache"
    for p in (cache / f"{appid}_header.jpg", cache / appid / "header.jpg",
              cache / f"{appid}_library_hero.jpg", cache / appid / "library_hero.jpg"):
        if p.is_file():
            return str(p)
    return ""


TOOLS = re.compile(r"^(Proton|Steam Linux Runtime|Steamworks Common|Steam Runtime)", re.I)


def steam_games(home=None):
    out = []
    for lib in storage.steam_libraries(home):
        for acf in lib.glob("appmanifest_*.acf"):
            text = _read(acf)
            appid, name = _acf(text, "appid") or acf.stem.split("_", 1)[1], _acf(text, "name")
            if not name or TOOLS.match(name) or appid == "228980":
                continue                     # Proton builds and runtimes aren't games
            folder = lib / "common" / (_acf(text, "installdir") or name)
            size = int(_acf(text, "SizeOnDisk") or 0)
            cache = storage.size_of(lib / "shadercache" / appid) if (lib / "shadercache" / appid).is_dir() else 0
            proton = _proton_of(lib, appid) if (lib / "compatdata" / appid).is_dir() else "Native"
            out.append({"name": name, "source": "Steam", "path": str(folder), "size": size,
                        "cache": cache, "runner": proton, "id": f"steam:{appid}",
                        "art": steam_art(lib.parent, appid)})
    return out


def heroic_roots(home=None):
    home = Path(home or HOME)
    return [p for p in (home / ".config/heroic", home / ".var/app/com.heroicgameslauncher.hgl/config/heroic")
            if p.is_dir()]


def heroic_games(home=None):
    out = []
    for root in heroic_roots(home):
        files = [root / "legendaryConfig/legendary/installed.json", root / "gog_store/installed.json",
                 root / "nile_config/nile/installed.json"]
        for f in files:
            try:
                data = json.loads(_read(f) or "null")
            except ValueError:
                continue
            items = data.values() if isinstance(data, dict) and "installed" not in data else \
                (data.get("installed", []) if isinstance(data, dict) else data or [])
            for g in items:
                if not isinstance(g, dict):
                    continue
                path = g.get("install_path") or g.get("path") or ""
                name = g.get("title") or g.get("app_name") or Path(path).name
                if not path or not name:
                    continue
                out.append({"name": name, "source": "Heroic", "path": path, "art": "",
                            "size": int(g.get("install_size") or 0), "cache": 0,
                            "runner": "Native" if g.get("platform", "").lower() == "linux" else "",
                            "id": f"heroic:{g.get('app_name') or g.get('appName') or name}"})
    return out


def lutris_games(home=None):
    home = Path(home or HOME)
    out = []
    for db in (home / ".local/share/lutris/pga.db", home / ".var/app/net.lutris.Lutris/data/lutris/pga.db"):
        if not db.is_file():
            continue
        try:
            con = sqlite3.connect(f"file:{quote(str(db))}?mode=ro", uri=True, timeout=1)
            rows = con.execute("SELECT name, slug, runner, directory FROM games WHERE installed = 1").fetchall()
            con.close()
        except sqlite3.Error:
            continue
        for name, slug, runner, directory in rows:
            if not directory:
                continue
            out.append({"name": name, "source": "Lutris", "path": directory, "size": 0, "cache": 0, "art": "",
                        "runner": (runner or "").capitalize(), "id": f"lutris:{slug}"})
    return out


def games(home=None, sizes=True):
    """Every installed game from Steam, Heroic and Lutris, biggest first.
    Sizes Steam doesn't report are measured when `sizes` is set (slow for big games)."""
    found = steam_games(home) + heroic_games(home) + lutris_games(home)
    for g in found:
        if sizes and not g["size"] and Path(g["path"]).is_dir():
            g["size"] = storage.size_of(g["path"])
        g["exists"] = Path(g["path"]).is_dir()
    return sorted(found, key=lambda g: (-g["size"], natural_key(g["name"])))


# ------------------------------------------------------------------ search
def search(root, query, hidden=False, limit=500, seconds=3.0):
    """Files and folders under `root` whose name contains every word of `query`.
    Stops after `limit` hits or `seconds`; returns (hits, finished)."""
    words = [w.casefold() for w in query.split()]
    if not words:
        return [], True
    hits, queue, deadline = [], [str(root)], time.monotonic() + seconds
    while queue:
        if time.monotonic() > deadline:
            return sort_entries(hits), False
        folder = queue.pop(0)
        try:
            with os.scandir(folder) as it:
                found = list(it)
        except OSError:
            continue
        for d in found:
            if not hidden and d.name.startswith("."):
                continue
            name = d.name.casefold()
            if all(w in name for w in words):
                e = entry(d.path)
                if e:
                    hits.append(e)
                    if len(hits) >= limit:
                        return sort_entries(hits), False
            try:
                if d.is_dir(follow_symlinks=False):
                    queue.append(d.path)
            except OSError:
                pass
    return sort_entries(hits), True


# ------------------------------------------------------------------ actions
BAD_NAME = re.compile(r"[/\x00]")


def check_name(name):
    """An error message for a name that can't be used, or ''."""
    if not name.strip():
        return "A name can't be empty."
    if name in (".", ".."):
        return "That name is reserved."
    if BAD_NAME.search(name):
        return "Names can't contain /."
    if len(name.encode()) > 255:
        return "That name is too long."
    return ""


def unique_name(folder, name):
    """`name`, or 'name (2).ext', 'name (3).ext'... whichever isn't taken in `folder`."""
    folder = Path(folder)
    if not os.path.lexists(folder / name):
        return name
    # the extension starts at the first dot, so backup.tar.zst -> backup (2).tar.zst;
    # dot files (.bashrc) and folders-with-dots keep the number at the end
    if name.startswith(".") or "." not in name or Path(folder, name).is_dir():
        stem, dot, ext = name, "", ""
    else:
        stem, dot, ext = name.partition(".")
    m = re.match(r"^(.*) \((\d+)\)$", stem)
    base, n = (m.group(1), int(m.group(2))) if m else (stem, 1)
    while True:
        n += 1
        candidate = f"{base} ({n}){dot}{ext}"
        if not os.path.lexists(folder / candidate):
            return candidate


def new_folder(folder, name="New folder"):
    err = check_name(name)
    if err:
        raise ValueError(err)
    path = Path(folder) / unique_name(folder, name)
    path.mkdir()
    return str(path)


def rename(path, new):
    path = Path(path)
    err = check_name(new)
    if err:
        raise ValueError(err)
    if new == path.name:
        return str(path)
    target = path.parent / new
    if os.path.lexists(target) and target.name.casefold() != path.name.casefold():
        raise ValueError(f"There's already something called “{new}” here.")
    os.rename(path, target)
    return str(target)


def _inside(child, parent):
    try:
        child, parent = Path(child).resolve(), Path(parent).resolve()
    except OSError:
        return False
    return child == parent or parent in child.parents


def plan(sources, dest):
    """Check a copy or move before it starts: (total bytes, file count, error or '')."""
    total = files = 0
    for s in sources:
        if Path(s).is_dir() and not Path(s).is_symlink() and _inside(dest, s):
            return 0, 0, f"Can't put “{Path(s).name}” inside itself."
        if Path(s).is_dir() and not Path(s).is_symlink():
            for root, dirs, names in os.walk(s):
                for n in names:
                    try:
                        total += os.lstat(os.path.join(root, n)).st_size
                    except OSError:
                        pass
                    files += 1
        else:
            try:
                total += os.lstat(s).st_size
            except OSError:
                pass
            files += 1
    return total, files, ""


class Cancelled(Exception):
    pass


CHUNK = 4 * 1024 * 1024


def _copy_file(src, dst, progress, cancel):
    with open(src, "rb") as fi, open(dst, "xb") as fo:
        while True:
            if cancel and cancel():
                fo.close()
                os.unlink(dst)
                raise Cancelled()
            buf = fi.read(CHUNK)
            if not buf:
                break
            fo.write(buf)
            progress(len(buf))
    shutil.copystat(src, dst, follow_symlinks=False)


def _copy_tree(src, dst, progress, cancel):
    if os.path.islink(src):
        os.symlink(os.readlink(src), dst)
        return
    if os.path.isdir(src):
        os.mkdir(dst)
        for d in sorted(os.listdir(src)):
            _copy_tree(os.path.join(src, d), os.path.join(dst, d), progress, cancel)
        shutil.copystat(src, dst)
        return
    _copy_file(src, dst, progress, cancel)


def transfer(sources, dest, move=False, progress=None, cancel=None):
    """Copy (or move) files and folders into `dest`. A name that's taken gets ' (2)'.
    Moves on the same drive are instant renames. progress(bytes_done_now) is called as data
    goes; cancel() returning True stops between chunks (a half-copied file is removed).
    Returns ([new paths], [error messages])."""
    progress = progress or (lambda n: None)
    done, errors = [], []
    dest = Path(dest)
    for s in sources:
        s = Path(s)
        if s.parent == dest and move:
            continue                          # moving into the folder it's already in
        try:
            if s.is_dir() and not s.is_symlink() and _inside(dest, s):
                raise ValueError(f"Can't put “{s.name}” inside itself.")
            target = dest / unique_name(dest, s.name)
            if move:
                try:
                    os.rename(s, target)
                    progress(0 if s.is_dir() else target.stat().st_size)
                    done.append(str(target))
                    continue
                except OSError as e:
                    if e.errno != 18:         # EXDEV: another drive, so copy then delete
                        raise
            _copy_tree(str(s), str(target), progress, cancel)
            if move:
                shutil.rmtree(s) if s.is_dir() and not s.is_symlink() else os.unlink(s)
            done.append(str(target))
        except Cancelled:
            errors.append("Stopped.")
            break
        except (OSError, ValueError) as e:
            errors.append(f"{s.name}: {getattr(e, 'strerror', None) or e}")
    return done, errors


# ---- Trash (the freedesktop.org spec, the same Trash as Dolphin and Plasma)
def trash_dir(home=None):
    data = Path(os.environ.get("XDG_DATA_HOME") or Path(home or HOME) / ".local/share")
    return data / "Trash"


def trash(paths, home=None):
    """Move to the Trash. Files on the home drive go to ~/.local/share/Trash; on other
    drives `gio trash` finds that drive's own trash. Returns [error messages]."""
    tdir = trash_dir(home)
    errors = []
    try:
        (tdir / "files").mkdir(parents=True, exist_ok=True)
        (tdir / "info").mkdir(parents=True, exist_ok=True)
        tdev = os.stat(tdir).st_dev
    except OSError as e:
        return [f"Trash: {e.strerror}"]
    for p in paths:
        p = Path(p)
        try:
            if os.lstat(p).st_dev != tdev:
                r = subprocess.run(["gio", "trash", "--", str(p)], capture_output=True, text=True, timeout=60)
                if r.returncode:
                    errors.append(f"{p.name}: {r.stderr.strip() or 'could not move it to the Trash'}")
                continue
            name, n = p.name, 1
            while os.path.lexists(tdir / "files" / name) or os.path.lexists(tdir / "info" / f"{name}.trashinfo"):
                n += 1
                stem, dot, ext = p.name.partition(".") if not p.name.startswith(".") else (p.name, "", "")
                name = f"{stem} ({n}){dot}{ext}"
            info = tdir / "info" / f"{name}.trashinfo"
            with open(info, "x") as f:
                f.write(f"[Trash Info]\nPath={quote(str(p.absolute()))}\n"
                        f"DeletionDate={datetime.now():%Y-%m-%dT%H:%M:%S}\n")
            try:
                os.rename(p, tdir / "files" / name)
            except OSError:
                info.unlink()
                raise
        except (OSError, subprocess.SubprocessError) as e:
            errors.append(f"{p.name}: {getattr(e, 'strerror', None) or e}")
    return errors


def trashed(home=None):
    """What's in the Trash: entries with 'origin' (where it came from) and 'deleted'."""
    tdir = trash_dir(home)
    out = []
    try:
        names = os.listdir(tdir / "files")
    except OSError:
        return out
    for n in names:
        e = entry(tdir / "files" / n)
        if not e:
            continue
        text = _read(tdir / "info" / f"{n}.trashinfo")
        m = re.search(r"^Path=(.*)$", text, re.M)
        d = re.search(r"^DeletionDate=(.*)$", text, re.M)
        e["origin"] = unquote(m.group(1)) if m else ""
        try:
            e["deleted"] = datetime.fromisoformat(d.group(1)).timestamp() if d else e["mtime"]
        except ValueError:
            e["deleted"] = e["mtime"]
        out.append(e)
    return sorted(out, key=lambda e: -e["deleted"])


def restore(trashed_path, home=None):
    """Put a file from the Trash back where it was (with ' (2)' if that name is taken now)."""
    p = Path(trashed_path)
    info = trash_dir(home) / "info" / f"{p.name}.trashinfo"
    m = re.search(r"^Path=(.*)$", _read(info), re.M)
    if not m:
        raise ValueError(f"Don't know where “{p.name}” came from.")
    origin = Path(unquote(m.group(1)))
    origin.parent.mkdir(parents=True, exist_ok=True)
    target = origin.parent / unique_name(origin.parent, origin.name)
    shutil.move(str(p), str(target))
    info.unlink(missing_ok=True)
    return str(target)


def empty_trash(home=None):
    tdir = trash_dir(home)
    errors = []
    for sub in ("files", "info"):
        try:
            names = os.listdir(tdir / sub)
        except OSError:
            continue
        for n in names:
            p = tdir / sub / n
            try:
                shutil.rmtree(p) if p.is_dir() and not p.is_symlink() else p.unlink()
            except OSError as e:
                errors.append(f"{n}: {e.strerror}")
    shutil.rmtree(tdir / "expunged", ignore_errors=True)
    return errors


def trash_size(home=None):
    return storage.size_of(trash_dir(home) / "files")
