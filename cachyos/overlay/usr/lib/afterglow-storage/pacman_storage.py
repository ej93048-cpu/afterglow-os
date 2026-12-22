"""Halflight Storage on CachyOS: old package downloads and older restore points."""
import json
import os
import subprocess

CACHE = "/var/cache/pacman/pkg"
KEEP = 2          # newest automatic restore points that are never offered


def snapshots(text=None):
    if text is None:
        try:
            p = subprocess.run(["snapper", "--jsonout", "-c", "root", "list", "--columns", "number,cleanup"],
                               capture_output=True, text=True, timeout=30)
        except (OSError, subprocess.TimeoutExpired):
            return []
        if p.returncode:
            return []
        text = p.stdout
    try:
        return json.loads(text).get("root", [])
    except (ValueError, AttributeError):
        return []


def old_snapshots(rows):
    """Numbers of the automatic snapshots besides the newest ones, oldest first. Ones made
    by hand (no "number" cleanup rule) are never listed."""
    auto = sorted(r["number"] for r in rows if r.get("number") and r.get("cleanup") == "number")
    return auto[:-KEEP]


def cache_size():
    total = 0
    try:
        with os.scandir(CACHE) as entries:
            for e in entries:
                if e.is_file(follow_symlinks=False):
                    total += e.stat(follow_symlinks=False).st_size
    except OSError:
        pass
    return total


def items():
    out = []
    size = cache_size()
    if size:
        out.append({"id": "os:leftovers", "name": "Downloaded packages", "size": 0, "selected": True,
                    "detail": f"{size / 1e9:.1f} GB in all. The newest copy of each installed package is kept."})
    old = old_snapshots(snapshots())
    if old:
        out.append({"id": "os:rollback", "size": 0, "selected": False,
                    "name": f"{len(old)} older restore point{'s' if len(old) != 1 else ''}",
                    "detail": f"The newest {KEEP} are kept, and so are any you made yourself."})
    return out


if __name__ == "__main__":        # used by afterglow-storage-admin
    print("\n".join(map(str, old_snapshots(snapshots()))))
