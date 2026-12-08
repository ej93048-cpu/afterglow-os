"""Afterglow Backup: copies your files, game saves and app settings to a drive or a
server, on a schedule, and puts them back on a fresh install.

Shared by the window (app.py), Afterglow Welcome (which offers a restore at the first
login) and the user timer that runs `afterglow-backup --scheduled` every hour; it only
backs up as often as the user chose, and only when the drive is plugged in.

A backup lives in <destination>/afterglow-backup/<host>-<user>/:
    files/<Folder>/            Documents, Pictures, ... (the folders the user picked)
    saves/steam-userdata/      Steam's per-account data (saves of many games, screenshots)
    saves/proton/<appid>/<user>/...   save folders inside Proton prefixes
    saves/heroic/<prefix>/<user>/...  the same for Heroic's Wine prefixes
    settings/config/           ~/.config (without caches)
    settings/local-share/<x>/  a few ~/.local/share folders (Konsole profiles, fonts, ...)
    settings/flatpak/<app id>/ each Flatpak app's own settings
    manifest.json              when, from which PC and release, and the installed apps
    previous/<date>/           files the backup replaced or deleted, the last few times

It's a mirror copied with rsync (over SSH for a server), so it's quick after the first
time and every file can be opened straight from the drive. The destination is either a
folder (e.g. a USB drive under /run/media) or `user@server:/path` with SSH key login.
"""
import fcntl
import json
import os
import re
import shlex
import shutil
import socket
import subprocess
import tempfile
import time
from pathlib import Path

HOME = Path(os.environ.get("AFTERGLOW_BACKUP_HOME", str(Path.home())))
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
CONF = CONFIG / "afterglow" / "backup.json"
STATE = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "afterglow" / "backup.lock"
MEDIA = Path(os.environ.get("AFTERGLOW_BACKUP_MEDIA", "/run/media"))
DIRNAME = "afterglow-backup"
KEEP_PREVIOUS = 5                       # how many runs' replaced files to keep
FORMAT = 1

FOLDERS = ["Desktop", "Documents", "Pictures", "Music", "Videos", "Downloads"]
SCHEDULES = {"off": 0, "daily": 24 * 3600, "weekly": 7 * 24 * 3600}
DEFAULTS = {
    "destination": "",
    "schedule": "daily",
    "files": True, "saves": True, "settings": True,
    "folders": ["Desktop", "Documents", "Pictures", "Music", "Videos"],
    "last_ok": 0, "last_try": 0, "last_message": "", "last_nag": 0,
}
SECTIONS = ("files", "saves", "settings")

# Save folders inside a Wine/Proton prefix user folder (drive_c/users/<name>/).
SAVE_DIRS = ("Documents", "Saved Games", "AppData/Roaming", "AppData/Local", "AppData/LocalLow")
SAVE_EXCLUDES = ["Temp/", "Microsoft/", "D3DSCache/", "NVIDIA/", "NVIDIA Corporation/", "AMD/",
                 "CEF/", "cache/", "Cache/", "*.log", "CrashDumps/"]
CONFIG_EXCLUDES = ["Cache/", "cache/", "GPUCache/", "Code Cache/", "CacheStorage/", "Crashpad/",
                   "Service Worker/CacheStorage/", "ShaderCache/", "GrShaderCache/", "*.lock", "*.tmp",
                   "session/", "pulse/", "kwinoutputconfig.json", "monitors.xml"]
LOCAL_SHARE = ["applications", "konsole", "plasma", "color-schemes", "fonts", "kxmlgui5", "dolphin", "kwin"]
FAT_LIKE = {"vfat", "msdos", "exfat", "ntfs", "ntfs3", "fuseblk"}

REMOTE_RE = re.compile(r"^(?:([A-Za-z0-9._\-]+)@)?([A-Za-z0-9.\-]+|\[[0-9A-Fa-f:]+\]):(/.*)$")
SSH = ["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "StrictHostKeyChecking=accept-new"]


# ------------------------------------------------------------------ settings
def load():
    try:
        data = json.loads(CONF.read_text())
    except (OSError, ValueError):
        data = {}
    out = dict(DEFAULTS)
    out.update({k: v for k, v in data.items() if k in DEFAULTS})
    if out["schedule"] not in SCHEDULES:
        out["schedule"] = DEFAULTS["schedule"]
    out["folders"] = [f for f in out["folders"] if f in FOLDERS]
    return out


def save(conf):
    CONF.parent.mkdir(parents=True, exist_ok=True)
    tmp = CONF.with_suffix(".tmp")
    tmp.write_text(json.dumps(conf, indent=2) + "\n")
    tmp.replace(CONF)


def run(cmd, timeout=None, input=None):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, input=input)
        return p.returncode, p.stdout, p.stderr
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, "", str(e)


def when(t):
    """'today 14:05', 'yesterday 09:12' or '3 Dec 2026'."""
    if not t:
        return "never"
    lt, now = time.localtime(t), time.localtime()
    days = (time.mktime(now[:3] + (0, 0, 0, 0, 0, -1)) - time.mktime(lt[:3] + (0, 0, 0, 0, 0, -1))) // 86400
    if days == 0:
        return time.strftime("today %H:%M", lt)
    if days == 1:
        return time.strftime("yesterday %H:%M", lt)
    return time.strftime("%-d %b %Y", lt)


# ------------------------------------------------------------------ destinations
class Destination:
    """A backup destination: a local folder or `user@host:/path` over SSH."""

    def __init__(self, text):
        text = (text or "").strip()
        self.text = text
        m = REMOTE_RE.match(text)
        if m:
            self.user, self.host, self.path = m.group(1), m.group(2), m.group(3).rstrip("/") or "/"
        else:
            self.user, self.host = None, None
            self.path = os.path.expanduser(text).rstrip("/") or "/"

    @property
    def remote(self):
        return self.host is not None

    @property
    def login(self):
        return f"{self.user}@{self.host}" if self.user else self.host

    def problem(self, home=None):
        """Why this can't be used as a destination, or ''."""
        if not self.text:
            return "Choose where to keep your backup."
        if self.remote:
            if ".." in self.path.split("/"):
                return "Please use a full path on the server, without '..'."
            return ""
        if not os.path.isabs(self.path):
            return "Choose a folder, or type user@server:/path for a server."
        home = Path(home or HOME).resolve()
        p = Path(self.path).resolve()
        if p == home or home in p.parents:
            return "Pick a folder outside your home folder, e.g. a USB drive or a server, so the backup survives a reinstall."
        return ""

    def available(self):
        """For a folder: whether it's there (the drive is plugged in)."""
        return self.remote or Path(self.path).is_dir()

    def root(self, name):
        return f"{self.path}/{DIRNAME}/{name}"

    def target(self, sub):
        """What rsync gets for a path under the destination."""
        return f"{self.login}:{sub}" if self.remote else sub

    def shell(self, command):
        """Run a shell command where the backup lives."""
        if self.remote:
            return run(SSH + [self.login, command], timeout=60)
        return run(["bash", "-c", command], timeout=60)

    def fs_type(self):
        if self.remote:
            return ""
        code, out, _ = run(["findmnt", "-no", "FSTYPE", "-T", self.path], timeout=10)
        return out.strip() if code == 0 else ""


def machine_name(host=None, user=None):
    host = (host or socket.gethostname().split(".")[0] or "pc")
    user = user or os.environ.get("USER") or HOME.name
    return re.sub(r"[^A-Za-z0-9._\-]", "_", f"{host}-{user}")


def drives(media=None):
    """Removable drives that are plugged in: [{'path', 'name', 'backups': [...]}]."""
    media = Path(media or MEDIA) / (os.environ.get("USER") or HOME.name)
    out = []
    try:
        mounts = sorted(p for p in media.iterdir() if p.is_dir())
    except OSError:
        return out
    for m in mounts:
        out.append({"path": str(m), "name": m.name, "backups": local_backups(m)})
    return out


def local_backups(path):
    """Backups found in a folder (or in its afterglow-backup folder)."""
    base = Path(path)
    if base.name != DIRNAME and (base / DIRNAME).is_dir():
        base = base / DIRNAME
    found = []
    try:
        dirs = sorted(base.iterdir())
    except OSError:
        return found
    for d in dirs:
        info = read_manifest((d / "manifest.json"))
        if info:
            info["path"] = str(d)
            found.append(info)
    return sorted(found, key=lambda b: -b.get("time", 0))


def read_manifest(path):
    try:
        data = json.loads(Path(path).read_text())
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict) or data.get("format") != FORMAT:
        return None
    data["when"] = when(data.get("time", 0))
    return data


def find_backups(text):
    """Backups at a destination (folder or server). Returns (backups, error)."""
    dest = Destination(text)
    if not dest.text:
        return [], "Type where your backup is."
    if not dest.remote:
        if not Path(dest.path).is_dir():
            return [], "That folder isn't there. Is the drive plugged in?"
        found = local_backups(dest.path)
        if not found and Path(dest.path).name != DIRNAME:
            # Maybe they picked a machine's own folder.
            info = read_manifest(Path(dest.path) / "manifest.json")
            if info:
                info["path"] = dest.path
                found = [info]
        return found, "" if found else "No Afterglow backups in that folder."
    # A server: fetch just the manifests.
    with tempfile.TemporaryDirectory() as tmp:
        base = dest.path if dest.path.endswith("/" + DIRNAME) else f"{dest.path}/{DIRNAME}"
        code, _, err = run(["rsync", "-r", "-m", "--include=*/", "--include=manifest.json", "--exclude=*",
                            "--exclude=previous/", "-e", shlex.join(SSH),
                            dest.target(base + "/"), tmp + "/"], timeout=120)
        if code:
            return [], ssh_problem(err)
        found = []
        for d in sorted(Path(tmp).iterdir()):
            info = read_manifest(d / "manifest.json")
            if info:
                info["path"] = dest.target(f"{base}/{d.name}")
                found.append(info)
    found.sort(key=lambda b: -b.get("time", 0))
    return found, "" if found else "No Afterglow backups there."


def ssh_problem(err):
    e = err or ""
    if "Permission denied" in e or "publickey" in e:
        return "The server didn't accept this PC's key. Use \"Set up key login\" once, then try again."
    if "Could not resolve" in e or "Name or service not known" in e:
        return "Couldn't find that server. Check the address."
    if "timed out" in e or "No route" in e or "Connection refused" in e:
        return "Couldn't reach the server. Is it on?"
    if "No such file" in e:
        return "That folder isn't on the server."
    last = e.strip().splitlines()
    return "Couldn't reach the backup: " + (last[-1] if last else "unknown error")


# ------------------------------------------------------------------ what gets copied
def steam_root(home=None):
    home = Path(home or HOME)
    for p in (home / ".local/share/Steam", home / ".var/app/com.valvesoftware.Steam/.local/share/Steam"):
        if (p / "steamapps").is_dir() or (p / "userdata").is_dir():
            return p
    return home / ".local/share/Steam"


def steam_libraries(home=None):
    root = steam_root(home)
    libs = [root / "steamapps"]
    try:
        text = (root / "steamapps/libraryfolders.vdf").read_text(errors="replace")
        libs += [Path(p.replace("\\\\", "\\")) / "steamapps" for p in re.findall(r'"path"\s+"([^"]+)"', text)]
    except OSError:
        pass
    out, seen = [], set()
    for lib in libs:
        try:
            key = lib.resolve()
        except OSError:
            continue
        if lib.is_dir() and key not in seen:
            seen.add(key)
            out.append(lib)
    return out


def _prefix_users(pfx):
    users = Path(pfx) / "drive_c/users"
    try:
        return [u for u in sorted(users.iterdir()) if u.is_dir() and not u.is_symlink() and u.name != "Public"]
    except OSError:
        return []


def _has_saves(user_dir):
    for sub in SAVE_DIRS:
        d = user_dir / sub
        if d.is_dir() and not d.is_symlink():
            for _r, _d, files in os.walk(d):
                if files:
                    return True
    return False


def plan(conf, home=None):
    """[(section, label, source dir, path under the backup, excludes)] to copy now."""
    home = Path(home or HOME)
    jobs = []
    if conf["files"]:
        for f in conf["folders"]:
            src = home / f
            if src.is_dir():
                jobs.append(("files", f, src, f"files/{f}", []))
    if conf["saves"]:
        userdata = steam_root(home) / "userdata"
        if userdata.is_dir():
            jobs.append(("saves", "Steam", userdata, "saves/steam-userdata", []))
        for lib in steam_libraries(home):
            try:
                prefixes = sorted((lib / "compatdata").iterdir())
            except OSError:
                continue
            for pre in prefixes:
                if not pre.name.isdigit():
                    continue
                for user in _prefix_users(pre / "pfx"):
                    if _has_saves(user):
                        jobs.append(("saves", f"Proton {pre.name}", user, f"saves/proton/{pre.name}/{user.name}",
                                     SAVE_EXCLUDES))
        heroic = home / "Games/Heroic/Prefixes"
        try:
            hprefixes = sorted(p for p in heroic.iterdir() if p.is_dir())
        except OSError:
            hprefixes = []
        for pre in hprefixes:
            pfx = pre / "pfx" if (pre / "pfx").is_dir() else pre
            for user in _prefix_users(pfx):
                if _has_saves(user):
                    jobs.append(("saves", f"Heroic {pre.name}", user, f"saves/heroic/{pre.name}/{user.name}",
                                 SAVE_EXCLUDES))
    if conf["settings"]:
        if (home / ".config").is_dir():
            jobs.append(("settings", "Settings", home / ".config", "settings/config", CONFIG_EXCLUDES))
        for name in LOCAL_SHARE:
            src = home / ".local/share" / name
            if src.is_dir():
                jobs.append(("settings", name, src, f"settings/local-share/{name}", CONFIG_EXCLUDES))
        try:
            apps = sorted((home / ".var/app").iterdir())
        except OSError:
            apps = []
        for app in apps:
            if (app / "config").is_dir():
                jobs.append(("settings", app.name, app / "config", f"settings/flatpak/{app.name}", CONFIG_EXCLUDES))
    return jobs


def flatpak_apps():
    """Installed Flatpak apps: [{'id', 'origin', 'installation'}]."""
    code, out, _ = run(["flatpak", "list", "--app", "--columns=application,origin,installation"], timeout=60)
    apps = []
    if code == 0:
        for line in out.splitlines():
            cols = line.split("\t")
            if len(cols) >= 3 and cols[0] and not cols[0].startswith("Application"):
                apps.append({"id": cols[0].strip(), "origin": cols[1].strip(), "installation": cols[2].strip()})
    return apps


def os_release():
    try:
        for line in Path("/etc/os-release").read_text().splitlines():
            if line.startswith("PRETTY_NAME="):
                return line.split("=", 1)[1].strip().strip('"')
    except OSError:
        pass
    return ""


def rsync_base(dest):
    """rsync options that work on the destination's file system."""
    opts = ["--human-readable", "--partial", "--mkpath", "--delete", "--delete-excluded"]
    if dest.remote:
        return ["-a", "-e", shlex.join(SSH)] + opts
    if dest.fs_type() in FAT_LIKE:
        # USB sticks formatted for Windows: no owners, permissions or links; coarse times.
        return ["-rt", "--modify-window=2", "--no-links"] + opts
    return ["-a"] + opts


# ------------------------------------------------------------------ backing up
class Busy(Exception):
    pass


class _Lock:
    def __enter__(self):
        STATE.parent.mkdir(parents=True, exist_ok=True)
        self.f = open(STATE, "w")
        try:
            fcntl.flock(self.f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            self.f.close()
            raise Busy()
        return self

    def __exit__(self, *a):
        self.f.close()


def backup(conf=None, progress=None, home=None, name=None):
    """Back up now. Returns (ok, message). `progress(text)` hears what it's doing."""
    conf = conf or load()
    say = progress or (lambda _t: None)
    dest = Destination(conf["destination"])
    problem = dest.problem(home)
    if problem:
        return False, problem
    if not dest.available():
        return False, "The backup drive isn't plugged in."
    try:
        with _Lock():
            return _backup(conf, dest, say, Path(home or HOME), name or machine_name())
    except Busy:
        return False, "A backup is already running."


def _backup(conf, dest, say, home, name):
    root = dest.root(name)
    stamp = time.strftime("%Y-%m-%d-%H%M%S")
    base = rsync_base(dest)
    jobs = plan(conf, home)
    say("Getting ready…")
    errors, warnings = [], 0
    for i, (section, label, src, sub, excludes) in enumerate(jobs):
        say(f"Backing up {label} ({i + 1} of {len(jobs)})…")
        cmd = ["rsync", *base, f"--backup-dir={root}/previous/{stamp}/{sub}", "--backup",
               *[f"--exclude={e}" for e in excludes], f"{src}/", dest.target(f"{root}/{sub}/")]
        code, _, err = run(cmd)
        if code in (23, 24):         # some files vanished or couldn't be read: keep going
            warnings += 1
        elif code:
            errors.append(ssh_problem(err) if dest.remote else (err.strip().splitlines() or [f"rsync {code}"])[-1])
            if dest.remote or code in (11, 12, 30, 35):   # server gone, disk full, timeouts
                break
    # Sections or folders the user turned off since last time are removed from the mirror.
    keep = {sub for _s, _l, _src, sub, _e in jobs}
    _prune_mirror(dest, root, keep)
    say("Saving the list of your apps…")
    manifest = {"format": FORMAT, "time": int(time.time()), "host": socket.gethostname(),
                "user": os.environ.get("USER") or home.name, "release": os_release(),
                "sections": [s for s in SECTIONS if conf[s]], "folders": conf["folders"] if conf["files"] else [],
                "flatpaks": flatpak_apps(), "complete": not errors}
    with tempfile.TemporaryDirectory() as tmp:
        mf = Path(tmp) / "manifest.json"
        mf.write_text(json.dumps(manifest, indent=2) + "\n")
        extra = ["-e", shlex.join(SSH)] if dest.remote else []
        code, _, err = run(["rsync", "--mkpath", *extra, str(mf), dest.target(f"{root}/manifest.json")], timeout=120)
        if code:
            errors.append(ssh_problem(err) if dest.remote else "Couldn't write the backup's manifest.")
    _prune_previous(dest, root)
    if errors:
        return False, errors[0]
    return True, "Backed up." + (" A few files were in use and were skipped." if warnings else "")


def _prune_mirror(dest, root, keep):
    """Remove top-level folders of sections the user no longer backs up."""
    groups = {}
    for sub in keep:
        parts = sub.split("/")
        groups.setdefault(parts[0], set()).add(parts[1] if len(parts) > 1 else "")
    script = []
    for section in SECTIONS:
        if section not in groups:
            script.append(f"rm -rf {shlex.quote(f'{root}/{section}')}")
        elif section == "files":
            names = " ".join(shlex.quote(n) for n in groups[section])
            script.append(f"cd {shlex.quote(f'{root}/files')} 2>/dev/null && for d in *; do "
                          f"case \" {names} \" in *\" $d \"*) ;; *) [ -d \"$d\" ] && rm -rf -- \"$d\";; esac; done; true")
    if script:
        dest.shell("; ".join(script))


def _prune_previous(dest, root):
    prev = shlex.quote(f"{root}/previous")
    dest.shell(f"cd {prev} 2>/dev/null && ls -1 | sort | head -n -{KEEP_PREVIOUS} | "
               f"while read -r d; do rm -rf -- \"$d\"; done; true")


def due(conf, now=None):
    """Whether the scheduled backup should run now."""
    every = SCHEDULES.get(conf["schedule"], 0)
    if not every or not conf["destination"]:
        return False
    now = now or time.time()
    # After a failure, try again an hour later rather than a day later.
    if conf["last_try"] > conf["last_ok"] and now - conf["last_try"] < 3600:
        return False
    return now - conf["last_ok"] >= every


def notify(title, body):
    subprocess.Popen(["notify-send", "--app-name=Afterglow Backup", "--icon=afterglow-backup",
                      title, body],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def scheduled(now=None):
    """What the hourly user timer runs. Quiet unless something needs attention."""
    conf = load()
    now = now or time.time()
    if not due(conf, now):
        return 0
    dest = Destination(conf["destination"])
    if not dest.problem() and not dest.available():
        # Drive not plugged in: wait for it, but say so once a day after a week without a backup.
        if conf["last_ok"] and now - conf["last_ok"] > 7 * 86400 and now - conf["last_nag"] > 86400:
            conf["last_nag"] = now
            save(conf)
            notify("Plug in your backup drive", f"Your last backup was {when(conf['last_ok'])}.")
        return 0
    ok, message = backup(conf)
    conf = load()                    # the window may have changed settings meanwhile
    conf["last_try"] = int(now)
    conf["last_message"] = message
    if ok:
        conf["last_ok"] = int(time.time())
    save(conf)
    if not ok and message != "A backup is already running.":
        notify("Backup didn't finish", message)
    return 0 if ok else 1


# ------------------------------------------------------------------ restoring
def restore(source, sections, progress=None, home=None, old_user=None):
    """Copy a backup (a folder, or `user@host:/path` as find_backups returns it) back.
    `sections`: any of files, saves, settings, apps. Never deletes anything here.
    Returns (ok, message)."""
    say = progress or (lambda _t: None)
    home = Path(home or HOME)
    src = Destination(source)
    if src.remote:
        base = ["-a", "-e", shlex.join(SSH)]
    else:
        base = ["-rlt"]
    base += ["--human-readable", "--exclude=previous/"]
    me = os.environ.get("USER") or home.name
    errors = []

    def copy(sub, to, label, excludes=()):
        say(f"Restoring {label}…")
        Path(to).mkdir(parents=True, exist_ok=True)
        code, _, err = run(["rsync", *base, *[f"--exclude={e}" for e in excludes],
                            src.target(f"{src.path}/{sub}/"), f"{to}/"])
        if code not in (0, 23, 24):
            errors.append(ssh_problem(err) if src.remote else (err.strip().splitlines() or [f"rsync {code}"])[-1])

    listing = _list(src, ["files", "saves/proton", "saves/heroic", "settings/local-share", "settings/flatpak"])
    if "files" in sections:
        for f in listing.get("files", []):
            copy(f"files/{f}", home / f, f)
    if "saves" in sections:
        steam = steam_root(home)
        if "saves/steam-userdata" in _existing(src, ["saves/steam-userdata"]):
            copy("saves/steam-userdata", steam / "userdata", "Steam saves")
        lib = steam / "steamapps"
        for appid in listing.get("saves/proton", []):
            for user in _list(src, [f"saves/proton/{appid}"]).get(f"saves/proton/{appid}", []):
                copy(f"saves/proton/{appid}/{user}", lib / "compatdata" / appid / "pfx/drive_c/users" / user,
                     f"saves for Steam game {appid}")
        for pre in listing.get("saves/heroic", []):
            for user in _list(src, [f"saves/heroic/{pre}"]).get(f"saves/heroic/{pre}", []):
                # Wine names the user folder after the Linux user; Proton always uses steamuser.
                here = me if old_user and user == old_user else user
                copy(f"saves/heroic/{pre}/{user}", home / "Games/Heroic/Prefixes" / pre / "pfx/drive_c/users" / here,
                     f"saves for {pre}")
    if "settings" in sections:
        copy("settings/config", home / ".config", "settings", ["afterglow/backup.json", "kwinoutputconfig.json"])
        for name in listing.get("settings/local-share", []):
            if name in LOCAL_SHARE:
                copy(f"settings/local-share/{name}", home / ".local/share" / name, name)
        for app in listing.get("settings/flatpak", []):
            copy(f"settings/flatpak/{app}", home / ".var/app" / app / "config", app)
    if "apps" in sections:
        info = _manifest(src)
        missing = missing_apps(info.get("flatpaks", []) if info else [])
        if missing:
            say(f"Installing {len(missing)} apps…")
            for (inst, origin), ids in _group(missing).items():
                code, _, err = run(["flatpak", "install", f"--{inst}", "-y", "--noninteractive", origin, *ids])
                if code:
                    errors.append(f"Some apps didn't install: {(err.strip().splitlines() or ['error'])[-1]}")
    if errors:
        return False, errors[0]
    return True, "Restored."


def _list(src, subs):
    """Folder names directly inside each of `subs` in a backup."""
    out = {}
    if src.remote:
        script = "; ".join(f"echo '##{s}'; ls -1 {shlex.quote(f'{src.path}/{s}')} 2>/dev/null" for s in subs)
        code, text, _ = src.shell(script)
        cur = None
        for line in text.splitlines():
            if line.startswith("##"):
                cur = line[2:]
                out[cur] = []
            elif cur and line and "/" not in line:
                out[cur].append(line)
        return out
    for s in subs:
        try:
            out[s] = sorted(p.name for p in (Path(src.path) / s).iterdir() if p.is_dir())
        except OSError:
            out[s] = []
    return out


def _existing(src, subs):
    if src.remote:
        script = "; ".join(f"[ -d {shlex.quote(f'{src.path}/{s}')} ] && echo {shlex.quote(s)}" for s in subs) + "; true"
        return set(src.shell(script)[1].split())
    return {s for s in subs if (Path(src.path) / s).is_dir()}


def _manifest(src):
    if not src.remote:
        return read_manifest(Path(src.path) / "manifest.json")
    code, text, _ = src.shell(f"cat {shlex.quote(src.path + '/manifest.json')}")
    try:
        return json.loads(text) if code == 0 else None
    except ValueError:
        return None


def missing_apps(apps, installed=None):
    have = {a["id"] for a in (installed if installed is not None else flatpak_apps())}
    return [a for a in apps if a.get("id") and a["id"] not in have and a.get("origin")]


def _group(apps):
    groups = {}
    for a in apps:
        inst = "user" if a.get("installation") == "user" else "system"
        groups.setdefault((inst, a["origin"]), []).append(a["id"])
    return groups


def setup_key_command(dest):
    """Bash for a terminal that makes an SSH key if needed and copies it to the server."""
    key = HOME / ".ssh/id_ed25519"
    script = ""
    if not key.exists() and not (HOME / ".ssh/id_rsa").exists():
        script += f"ssh-keygen -t ed25519 -N '' -f {shlex.quote(str(key))} -q && "
    script += (f"echo {shlex.quote(f'Enter the password for {dest.login} (only needed this once):')} && "
               f"ssh-copy-id -o StrictHostKeyChecking=accept-new {shlex.quote(dest.login)}; "
               "echo; read -rp 'Press Enter to close…'")
    return script


def total_size(text):
    """Rough size of what's in a local backup, for the Restore list."""
    p = Path(text)
    if not p.is_dir():
        return 0
    total = 0
    for root, dirs, files in os.walk(p):
        if root == str(p) and "previous" in dirs:
            dirs.remove("previous")
        for f in files:
            try:
                total += os.lstat(os.path.join(root, f)).st_blocks * 512
            except OSError:
                pass
    return total


def free_space(text):
    dest = Destination(text)
    if dest.remote or not Path(dest.path).is_dir():
        return -1
    return shutil.disk_usage(dest.path).free
