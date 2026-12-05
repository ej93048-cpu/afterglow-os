"""Afterglow Updates: checks for OS and app updates and remembers the user's settings.

Shared by the window (app.py) and the background check (`afterglow-updates --check`),
which a user timer runs every hour; it only really checks as often as the user chose.
"""
import json
import os
import subprocess
import time
from pathlib import Path

CONF = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "afterglow" / "updates.json"
FREQUENCIES = {          # key -> seconds between checks
    "6h": 6 * 3600,
    "daily": 24 * 3600,
    "weekly": 7 * 24 * 3600,
    "monthly": 30 * 24 * 3600,
}
DEFAULTS = {"notify": True, "frequency": "daily", "last_check": 0, "last_notified": ""}
AUTO_TIMERS = ("rpm-ostreed-automatic.timer", "flatpak-system-update.timer")


def load():
    try:
        data = json.loads(CONF.read_text())
    except (OSError, ValueError):
        data = {}
    out = dict(DEFAULTS)
    out.update({k: v for k, v in data.items() if k in DEFAULTS})
    if out["frequency"] not in FREQUENCIES:
        out["frequency"] = DEFAULTS["frequency"]
    return out


def save(conf):
    CONF.parent.mkdir(parents=True, exist_ok=True)
    tmp = CONF.with_suffix(".tmp")
    tmp.write_text(json.dumps(conf, indent=2) + "\n")
    tmp.replace(CONF)


def run(cmd, timeout=600):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return p.returncode, p.stdout, p.stderr
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, "", str(e)


def os_release():
    info = {}
    try:
        for line in Path("/etc/os-release").read_text().splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                info[k] = v.strip().strip('"')
    except OSError:
        pass
    return info


def current_version():
    r = os_release()
    return f'{r.get("NAME", "Afterglow OS")} {r.get("VERSION", "")}'.strip()


def staged_version():
    """Version of an update that's downloaded and waiting for a restart, else ''."""
    code, out, _ = run(["rpm-ostree", "status", "--json"], timeout=60)
    if code != 0:
        return ""
    try:
        for d in json.loads(out).get("deployments", []):
            if d.get("staged"):
                return d.get("version") or "new version"
    except ValueError:
        pass
    return ""


def check_os():
    """Returns (version or '', error or '')."""
    code, out, err = run(["rpm-ostree", "upgrade", "--check"])
    if code == 77 or "No updates available" in out:
        return "", ""
    if code != 0:
        return "", (err or out).strip().splitlines()[-1] if (err or out).strip() else "check failed"
    version = ""
    for line in out.splitlines():
        line = line.strip()
        if line.startswith("Version:"):
            version = line.split(":", 1)[1].strip().split(" (")[0]
            break
    return version or "new version", ""


def check_apps():
    """Flatpak apps and runtimes with updates: list of {name, id, version, scope}."""
    apps = []
    for scope in ("--system", "--user"):
        code, out, _ = run(["flatpak", "remote-ls", scope, "--updates", "--columns=name,application,version"], timeout=300)
        if code != 0:
            continue
        for line in out.splitlines():
            parts = line.split("\t")
            if len(parts) < 2 or parts[1] in ("Application ID", "Application"):
                continue
            apps.append({"name": parts[0] or parts[1], "id": parts[1],
                         "version": parts[2] if len(parts) > 2 else "", "scope": scope[2:]})
    return apps


def check_all():
    os_ver, os_err = check_os()
    return {
        "current": current_version(),
        "os": os_ver,
        "staged": staged_version(),
        "apps": check_apps(),
        "error": os_err,
        "time": time.time(),
    }


def auto_download_enabled():
    code, out, _ = run(["systemctl", "is-enabled", AUTO_TIMERS[0]], timeout=20)
    return out.strip() == "enabled"


def summary(result):
    """One-line description of what's waiting, or '' if nothing."""
    n = len(result["apps"])
    apps = f"{n} app update{'s' if n != 1 else ''}" if n else ""
    if result["staged"] and not result["os"]:
        text = f"Restart to finish updating to Afterglow OS {result['staged']}"
        return text + (f". {apps} also available." if apps else ".")
    if result["os"]:
        return f"Afterglow OS {result['os']}" + (f" and {apps}" if apps else "") + " available"
    if apps:
        return apps.capitalize() + " available"
    return ""
