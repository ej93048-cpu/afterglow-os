"""Afterglow Updates: checks for OS and app updates and remembers the user's settings.

Shared by the window (app.py) and the background check (`afterglow-updates --check`),
which a user timer runs every hour; it only really checks as often as the user chose.
"""
import json
import os
import subprocess
import time
from pathlib import Path

import updateserver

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


def built_date(timestamp):
    """'6 Dec 2026' from a Unix time, or '' if there isn't one."""
    return time.strftime("%-d %b %Y", time.localtime(timestamp)) if timestamp else ""


def describe_deployment(d):
    """'26.12.3 (built 6 Dec 2026)'. Weekly rebuilds keep the version number, so the
    build date is what tells them apart. With layered packages, `timestamp` is when this
    PC re-applied them; `base-timestamp` is when the image itself was built."""
    version = d.get("version") or "new version"
    built = built_date(d.get("base-timestamp") or d.get("timestamp"))
    return f"{version} (built {built})" if built else version


def staged_version():
    """Update that's downloaded and waiting for a restart, e.g. '26.12.3 (built 6 Dec 2026)', else ''."""
    for d in _deployments():
        if d.get("staged"):
            return describe_deployment(d)
    return ""


def _deployments():
    code, out, _ = run(["rpm-ostree", "status", "--json"], timeout=60)
    try:
        return json.loads(out).get("deployments", []) if code == 0 else []
    except ValueError:
        return []


def check_os():
    """Returns (version or '', error or '').

    Compares the newest published image with the running one (and any update already
    downloaded). `rpm-ostree upgrade --check` can't be trusted for container images, and
    `bootc upgrade --check` needs root; reading the public registry needs neither."""
    deps = _deployments()
    booted = next((d for d in deps if d.get("booted")), None)
    origin = (booted or {}).get("container-image-reference", "")
    digest = (booted or {}).get("container-image-reference-digest", "")
    if origin and digest:
        ref = origin.split(":", 1)[1] if origin.startswith("ostree-") else origin
        if ref.startswith("localhost/"):
            return "", "This PC isn't connected to Afterglow OS updates yet. Restart once to finish setting it up."
        code, out, err = run(["skopeo", "inspect", "--no-tags", f"docker://{ref}"], timeout=180)
        if code != 0:
            msg = (err or out).strip().splitlines()
            return "", ("Couldn't reach the update server: " + msg[-1]) if msg else "Couldn't reach the update server."
        try:
            info = json.loads(out)
        except ValueError:
            return "", "The update server sent an unexpected reply."
        have = {d.get("container-image-reference-digest") for d in deps}
        if info.get("Digest") in have:
            return "", ""
        version = (info.get("Labels") or {}).get("org.opencontainers.image.version", "")
        built = (info.get("Created") or "")[:10]
        if built:
            try:
                built = built_date(time.mktime(time.strptime(built, "%Y-%m-%d")))
            except ValueError:
                pass
        return " ".join(p for p in (version, f"(built {built})" if built else "") if p) or "new version", ""

    # Not a container-image install: fall back to rpm-ostree's own check.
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


STATE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "afterglow" / "updates-state.json"


def save_state(result):
    """What the taskbar's Afterglow Updates icon shows (it only reads this file)."""
    text = summary(result)
    state = {"available": bool(text), "restart": bool(result["staged"] and not result["os"]),
             "summary": text, "time": result["time"]}
    try:
        STATE.parent.mkdir(parents=True, exist_ok=True)
        tmp = STATE.with_suffix(".tmp")
        tmp.write_text(json.dumps(state) + "\n")
        tmp.replace(STATE)
    except OSError:
        pass


def check_all():
    updateserver.refresh_source()    # update server or GitHub (no-op without a server)
    os_ver, os_err = check_os()
    result = {
        "current": current_version(),
        "os": os_ver,
        "staged": staged_version(),
        "apps": check_apps(),
        "error": os_err,
        "time": time.time(),
    }
    save_state(result)
    updateserver.checkin(result)     # tell the update server, if one is set
    return result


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
