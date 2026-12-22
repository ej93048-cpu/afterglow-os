"""Halflight Updates on CachyOS: updates come from pacman, going back from snapper.

core.py uses this instead of its rpm-ostree functions when the file is there. Checking
needs no root (checkupdates keeps its own copy of the package lists); installing goes
through /usr/libexec/afterglow-updates-admin.
"""
import json
import os
import re
import shutil
import subprocess
import time
from pathlib import Path

ADMIN = "/usr/libexec/afterglow-updates-admin"
UPDATE = ["pkexec", ADMIN, "system-update"]
DOWNLOAD_TIMER = "afterglow-updates-download.timer"
INFO = Path("/usr/share/afterglow/image-info.json")
RESTART = Path("/run/afterglow/restart-needed")
MODULES = Path("/usr/lib/modules")
RESTORE_TOOL = "limine-snapper-restore"


def run(cmd, timeout=600, env=None):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout,
                           env=dict(os.environ, LC_ALL="C", **(env or {})))
        return p.returncode, p.stdout, p.stderr
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, "", str(e)


def info():
    try:
        return json.loads(INFO.read_text())
    except (OSError, ValueError):
        return {}


def release():
    return info().get("release", "")


def current_version():
    i = info()
    return f'{i.get("name", "Halflight OS")} {i.get("release", "")}'.strip()


def parse_updates(text):
    """[(package, old, new)] from checkupdates' "linux 6.1-1 -> 6.2-1" lines."""
    return re.findall(r"^(\S+) (\S+) -> (\S+)$", text, re.M)


def size_text(n):
    return f"{n / 1e9:.1f} GB" if n >= 1e9 else f"{max(1, round(n / 1e6))} MB"


def check_system():
    """(what's waiting or '', error or '')."""
    db = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "afterglow" / "pacman-db"
    code, out, err = run(["checkupdates", "--nocolor"], env={"CHECKUPDATES_DB": str(db)})
    if code == 2:                 # checkupdates: nothing to update
        return "", ""
    updates = parse_updates(out)
    if code != 0 or not updates:
        lines = (err or out).strip().splitlines()
        return "", "Couldn't reach the package servers" + (": " + lines[-1] if lines else ".")
    n = len(updates)
    text = f"{n} package{'s' if n != 1 else ''}"
    code, out, _ = run(["pacman", "-Sup", "--dbpath", str(db), "--print-format", "%s"], timeout=60)
    sizes = [int(s) for s in out.split() if s.isdigit()]
    if code == 0 and sum(sizes):
        text += ", " + size_text(sum(sizes))
    return f"update ({text})", ""


def restart_needed():
    """After an update made with Halflight Updates, or when the running kernel's modules
    are gone because it was updated some other way."""
    return RESTART.exists() or (MODULES.is_dir() and not (MODULES / os.uname().release).is_dir())


def restore_points(text=None):
    """snapper's snapshots of the system, newest first: [{"number", "date", "description"}]."""
    if text is None:
        code, text, _ = run(["snapper", "--jsonout", "-c", "root", "list",
                             "--columns", "number,date,description"], timeout=30)
        if code != 0:             # no snapshots set up, or not allowed to see them
            return []
    try:
        rows = json.loads(text).get("root", [])
    except (ValueError, AttributeError):
        return []
    return sorted((r for r in rows if r.get("number")), key=lambda r: -r["number"])


def newest_restore_point():
    """'22 Dec 2026, 09:12', or '' when there is nothing to go back to, or no tool to do it."""
    points = restore_points() if shutil.which(RESTORE_TOOL) else []
    if not points:
        return ""
    try:
        return time.strftime("%-d %b %Y, %H:%M", time.strptime(points[0]["date"], "%Y-%m-%d %H:%M:%S"))
    except (KeyError, TypeError, ValueError):
        return f"number {points[0]['number']}"


def open_restore():
    """CachyOS's own restore tool: it lists the snapshots, asks which one, and checks the
    kernel files before it changes anything."""
    subprocess.Popen([RESTORE_TOOL], start_new_session=True)


def _key(version):
    return [int(p) for p in re.findall(r"\d+", version)]


def whats_new(seen, notes_file, release_notes):
    """The What's new card, when the Halflight release isn't the one last seen."""
    now = release()
    if not now or not seen or now == seen:
        return None
    back = _key(now) < _key(seen)
    card = {"key": now, "version": now, "from": seen, "rolled_back": back, "notes": [], "changes": ""}
    if not back:
        try:
            card["notes"] = release_notes(notes_file.read_text(), seen, now)
        except OSError:
            pass
    return card


def check(seen, notes_file, release_notes):
    waiting, error = check_system()
    return {"current": current_version(), "os": waiting, "staged": release() if restart_needed() else "",
            "going_back": "", "rollback": newest_restore_point(),
            "whats_new": whats_new(seen, notes_file, release_notes), "error": error}
