"""Afterglow Updates: checks for OS and app updates and remembers the user's settings.

Shared by the window (app.py) and the background check (`afterglow-updates --check`),
which a user timer runs every hour; it only really checks as often as the user chose.
"""
import json
import os
import subprocess
import time
import urllib.request
from pathlib import Path

import updateserver

try:
    # Only in the CachyOS edition (cachyos/overlay), where updates come from pacman and
    # going back uses restore points. None on the image-based OS.
    import pacman_updates as packaged
except ImportError:
    packaged = None

CONF = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "afterglow" / "updates.json"
FREQUENCIES = {          # key -> seconds between checks
    "6h": 6 * 3600,
    "daily": 24 * 3600,
    "weekly": 7 * 24 * 3600,
    "monthly": 30 * 24 * 3600,
}
DEFAULTS = {"notify": True, "frequency": "daily", "last_check": 0, "last_notified": "",
            "seen_deployment": "", "whats_new_notified": "", "offer_dismissed": ""}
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
    if packaged and not _version_key(out["seen_deployment"]):
        # A fresh install, or settings restored from the image-based OS: nothing is "new".
        out["seen_deployment"] = packaged.release()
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
    if packaged:
        return packaged.current_version()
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


# ---------------------------------------------------------------- rollback and What's new
# bootc/rpm-ostree keeps the deployment this PC ran before the last update. `rpm-ostree
# status --json` lists the next boot's deployment first: normally the booted one, or one
# waiting for a restart (a staged update, or a rollback that was just asked for).
WHATS_NEW = Path("/usr/share/afterglow/whats-new.md")


def _stamp(d):
    return d.get("base-timestamp") or d.get("timestamp") or 0


def _digest(d):
    return d.get("container-image-reference-digest") or d.get("checksum") or ""


def split_deployments(deps):
    """(booted, previous, pending): previous is the one a rollback goes back to (or that
    the booted one replaced); pending is what boots next when it isn't the booted one."""
    booted = next((d for d in deps if d.get("booted")), None)
    if not booted:
        return None, None, None
    i = deps.index(booted)
    pending = deps[0] if i > 0 else None
    previous = next((d for d in deps[i + 1:]), None)
    return booted, previous, pending


def rollback_target(deps):
    """Version a rollback would go back to, or '' (nothing kept, or a restart is pending:
    `rpm-ostree rollback` would then only undo the pending change)."""
    booted, previous, pending = split_deployments(deps)
    return describe_deployment(previous) if previous and not pending else ""


def going_back(deps):
    """Version this PC goes back to on the next restart after a rollback, else ''."""
    booted, _, pending = split_deployments(deps)
    if pending and not pending.get("staged") and _stamp(pending) and _stamp(pending) < _stamp(booted):
        return describe_deployment(pending)
    return ""


def _version_key(v):
    """'27.02.1' -> (27, 2, 1); None if it isn't a release number."""
    parts = (v or "").split(" ")[0].split(".")
    try:
        return tuple(int(p) for p in parts)
    except ValueError:
        return None


def release_notes(text, since, up_to):
    """Highlights from whats-new.md for the releases after `since`, up to and including
    `up_to`, newest first: [{"version", "items"}]. With no usable `since`, only `up_to`."""
    new, old = _version_key(up_to), _version_key(since)
    if not new:
        return []
    out, cur = [], None
    for line in text.splitlines():
        line = line.rstrip()
        if line.startswith("## "):
            version = line[3:].split()[0] if line[3:].split() else ""
            key = _version_key(version)
            ok = key and key <= new and (key > old if old else key == new)
            cur = {"version": version, "items": []} if ok else None
            if cur:
                out.append(cur)
        elif cur is not None and line.lstrip().startswith("- "):
            cur["items"].append(line.lstrip()[2:].strip())
        elif cur is not None and line.startswith("  ") and cur["items"]:
            cur["items"][-1] += " " + line.strip()        # wrapped bullet
    out = [r for r in out if r["items"]]
    out.sort(key=lambda r: _version_key(r["version"]), reverse=True)
    return out


def package_changes(text):
    """Counts from `rpm-ostree db diff` output: {"upgraded", "downgraded", "removed", "added"}."""
    counts = {"upgraded": 0, "downgraded": 0, "removed": 0, "added": 0}
    section = None
    for line in text.splitlines():
        head = line.strip().rstrip(":").lower()
        if not line.startswith(" ") and head in counts:
            section = head
        elif not line.startswith(" "):
            section = None
        elif section and line.strip():
            counts[section] += 1
    return counts


def describe_changes(c):
    """'214 packages updated, 3 added, 1 removed', or ''."""
    n = c["upgraded"] + c["downgraded"]
    parts = [f"{n} package{'s' if n != 1 else ''} updated"] if n else []
    if c["added"]:
        parts.append(f"{c['added']} added" if parts else f"{c['added']} package{'s' if c['added'] != 1 else ''} added")
    if c["removed"]:
        parts.append(f"{c['removed']} removed" if parts else f"{c['removed']} package{'s' if c['removed'] != 1 else ''} removed")
    return ", ".join(parts)


def whats_new(deps, seen="", packages=True):
    """The "What's new" card after an update, or None once the user has dismissed it
    (`seen` is the deployment it was shown for). Also covers the other direction: after
    a rollback, the card says which version the PC went back to."""
    booted, previous, _ = split_deployments(deps)
    if not booted or not previous or going_back(deps):
        return None
    key = _digest(booted)
    if not key or key == seen or key == _digest(previous):
        return None
    card = {"key": key, "version": describe_deployment(booted), "from": describe_deployment(previous),
            "rolled_back": bool(_stamp(booted) and _stamp(booted) < _stamp(previous)),
            "notes": [], "changes": ""}
    if not card["rolled_back"]:
        try:
            card["notes"] = release_notes(WHATS_NEW.read_text(), previous.get("version", ""),
                                          booted.get("version", ""))
        except OSError:
            pass
    if packages and booted.get("checksum") and previous.get("checksum"):
        code, out, _ = run(["rpm-ostree", "db", "diff", previous["checksum"], booted["checksum"]], timeout=120)
        if code == 0:
            card["changes"] = describe_changes(package_changes(out))
    return card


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


RUNTIME_NAMES = {"org.gnome.Platform": "GNOME", "org.kde.Platform": "KDE",
                 "org.freedesktop.Platform": "Freedesktop"}


def runtime_label(ref):
    """'org.gnome.Platform/x86_64/49' -> 'GNOME 49'."""
    parts = ref.split("/")
    name = RUNTIME_NAMES.get(parts[0], parts[0].rsplit(".", 1)[-1])
    return f"{name} {parts[2]}" if len(parts) > 2 else name


def _eol_reason(options):
    """The end-of-life reason from `flatpak list`'s Options column ('' if none). The
    options are comma-joined and the reason itself can hold commas, so take everything
    after 'eol=' up to an 'eol-rebase=' that may follow."""
    i = options.find("eol=")
    if i < 0 or (i > 0 and options[i - 1] != ","):
        return ""
    return options[i + 4:].split(",eol-rebase=")[0].strip()


def check_end_of_life():
    """Installed apps that are, or run on, something that no longer gets fixes, grouped
    by what's out of support: [{name, ref, reason, apps: [app names]}]. Updating can't fix
    these (the app's developer has to move it to a supported runtime), so the window
    explains them instead of leaving flatpak's notice in the log. Unused end-of-life
    runtimes aren't listed: `flatpak update` removes those itself."""
    groups = {}
    for scope in ("--system", "--user"):
        code, out, _ = run(["flatpak", "list", scope, "--columns=ref,name,runtime,options"], timeout=60)
        if code != 0:
            continue
        rows, eol = [], {}
        for line in out.splitlines():
            parts = (line.split("\t") + ["", "", "", ""])[:4]
            if not parts[0] or parts[0] == "Ref":
                continue
            rows.append(parts)
            reason = _eol_reason(parts[3])
            if reason:
                eol[parts[0]] = reason
        for ref, name, runtime, _opts in rows:
            if not runtime:               # a runtime, not an app
                continue
            for key in (ref, runtime):    # the app itself, then what it runs on
                if key in eol:
                    g = groups.setdefault(key, {"name": name if key == ref else runtime_label(key),
                                                "ref": key, "reason": eol[key], "apps": []})
                    if name not in g["apps"]:
                        g["apps"].append(name or ref.split("/")[0])
                    break
    return list(groups.values())


STATE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "afterglow" / "updates-state.json"


def save_state(result):
    """What the taskbar's Afterglow Updates icon shows (it only reads this file)."""
    text = summary(result)
    state = {"available": bool(text), "restart": needs_restart(result),
             "summary": text, "time": result["time"]}
    try:
        STATE.parent.mkdir(parents=True, exist_ok=True)
        tmp = STATE.with_suffix(".tmp")
        tmp.write_text(json.dumps(state) + "\n")
        tmp.replace(STATE)
    except OSError:
        pass


def installed_since(when):
    """True if packages or apps changed after `when`, here or in another program."""
    for path in (Path("/var/lib/pacman/local"), Path("/var/lib/flatpak/.changed"),
                 Path.home() / ".local/share/flatpak/.changed"):
        try:
            if path.stat().st_mtime > when:
                return True
        except OSError:
            pass
    return False


def state_outdated():
    """True if the taskbar may show an update that is already installed, or has no saved status."""
    try:
        state = json.loads(STATE.read_text())
        return bool(state["available"]) and installed_since(state["time"])
    except (OSError, ValueError, KeyError, TypeError):
        return True


def check_all(seen="", packages=False):
    """Everything Afterglow Updates shows. `seen`/`packages` are for the What's new card
    (the package count runs `rpm-ostree db diff`, so only the window asks for it)."""
    if packaged:
        result = packaged.check(seen, WHATS_NEW, release_notes)
        result.update(apps=check_apps(), end_of_life=check_end_of_life(), time=time.time())
        save_state(result)
        return result
    updateserver.refresh_source()    # update server or GitHub (no-op without a server)
    os_ver, os_err = check_os()
    deps = _deployments()
    result = {
        "current": current_version(),
        "os": os_ver,
        "staged": staged_version(),
        "going_back": going_back(deps),
        "rollback": rollback_target(deps),
        "whats_new": whats_new(deps, seen, packages),
        "apps": check_apps(),
        "end_of_life": check_end_of_life(),
        "error": os_err,
        "time": time.time(),
    }
    save_state(result)
    updateserver.checkin(result)     # tell the update server, if one is set
    return result


# ---------------------------------------------------------------- Halflight OS
# Halflight (cachyos/) is a separate system, so moving to it is optional and means
# reinstalling. The card about it only shows while this file is published, so the offer can
# be switched on or off without an OS update (OFFER in cachyos/edition.conf).
OFFER_HOME = "https://github.com/ej93048-cpu/afterglow-os/"
OFFER_URL = OFFER_HOME + "releases/download/halflight/offer.json"


def parse_offer(text, dismissed=""):
    """{"id", "name", "guide"} to show, or None. Links outside our own pages are refused."""
    try:
        offer = json.loads(text)
        out = {k: str(offer[k]) for k in ("id", "name", "guide")}
    except (ValueError, KeyError, TypeError):
        return None
    if out["id"] == dismissed or not out["guide"].startswith(OFFER_HOME):
        return None
    return out


def check_offer(dismissed=""):
    if packaged:                  # already on Halflight
        return None
    try:
        with urllib.request.urlopen(OFFER_URL, timeout=15) as r:
            return parse_offer(r.read(10000).decode("utf-8", "replace"), dismissed)
    except (OSError, ValueError):
        return None


def auto_download_enabled():
    timer = packaged.DOWNLOAD_TIMER if packaged else AUTO_TIMERS[0]
    code, out, _ = run(["systemctl", "is-enabled", timer], timeout=20)
    return out.strip() == "enabled"


def needs_restart(result):
    return bool(result.get("going_back") or (result["staged"] and not result["os"]))


def summary(result):
    """One-line description of what's waiting, or '' if nothing."""
    n = len(result["apps"])
    apps = f"{n} app update{'s' if n != 1 else ''}" if n else ""
    if result.get("going_back"):
        text = f"Restart to go back to Afterglow OS {result['going_back']}"
        return text + (f". {apps} also available." if apps else ".")
    if result["staged"] and not result["os"]:
        text = f"Restart to finish updating to Afterglow OS {result['staged']}"
        return text + (f". {apps} also available." if apps else ".")
    if result["os"]:
        return f"Afterglow OS {result['os']}" + (f" and {apps}" if apps else "") + " available"
    if apps:
        return apps.capitalize() + " available"
    return ""
