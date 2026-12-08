#!/usr/bin/python3
"""Afterglow Update Server support: where this PC gets OS updates from.

bootc tracks exactly one image reference. This module decides which one:

  * no update server set            -> the published image on GitHub (image-info.json)
  * server set, reachable, and it has
    an approved version             -> <server>:<port>/<edition>:stable
  * server set but unreachable      -> keep the server for FALLBACK_AFTER_HOURS after it
                                       was last reached, then GitHub, so updates never
                                       get stuck; back to the server once it answers
  * server's approved version is older than what this PC runs (e.g. it fell back to
    GitHub and got a newer release meanwhile) -> stay on GitHub until a newer version
    is approved, so coming home never downgrades a PC
  * someone pointed this PC at another image by hand -> leave it alone

The switch only changes where the next update comes from (`bootc switch
--mutate-in-place`); nothing is downloaded. Approved images are copied with their
digests intact, so the server's `stable` and GitHub's release are the same image and
switching between them never downloads anything twice.

    updateserver.py ensure-source     (root) pick the source; run by
                                      afterglow-update-source.service (hourly timer, 2 min
                                      after boot, before automatic downloads and before each
                                      check in Afterglow Updates)
    updateserver.py set HOST[:PORT]   (root) use this server; the check-in key is read
                                      from stdin. Trusts the server's certificate on
                                      first use and prints its fingerprint.
    updateserver.py clear             (root) stop using an update server
    updateserver.py checkin           report this PC to the server
    updateserver.py status            JSON summary
"""
import calendar
import hashlib
import json
import os
import re
import shutil
import socket
import ssl
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

CONF = Path("/etc/afterglow/update-server.conf")
CA = Path("/etc/afterglow/update-server-ca.crt")
CERTS_D = Path("/etc/containers/certs.d")
IMAGE_INFO = Path("/usr/share/afterglow/image-info.json")
STATE = Path("/var/lib/afterglow/update-server-state.json")
MACHINE_ID = Path("/etc/machine-id")
DEFAULT_WEB_PORT = 8443
DEFAULT_FALLBACK_HOURS = 24
TIMEOUT = 10
CLIENT = "afterglow-updates/1"

HOST_RE = re.compile(r"^(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9](?:[A-Za-z0-9.-]{0,251}[A-Za-z0-9])?)(?::(\d{1,5}))?$")
KEY_RE = re.compile(r"^[A-Za-z0-9_-]{8,128}$")


# ------------------------------------------------------------------ config & state
def read_conf(path=None):
    """KEY=VALUE lines; '#' comments. Unknown keys are kept but ignored."""
    conf = {"SERVER": "", "KEY": "", "FALLBACK_AFTER_HOURS": str(DEFAULT_FALLBACK_HOURS)}
    try:
        for line in Path(path or CONF).read_text().splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            conf[k.strip()] = v.strip().strip('"').strip("'")
    except OSError:
        pass
    return conf


def write_conf(conf, path=None):
    path = Path(path or CONF)
    path.parent.mkdir(parents=True, exist_ok=True)
    text = (
        "# Afterglow Update Server (set from Afterglow Updates -> Settings).\n"
        "# SERVER: address of the server's web page, host or host:port (default port 8443).\n"
        "# Empty: updates come straight from GitHub.\n"
        f"SERVER={conf.get('SERVER', '')}\n"
        "# Key from the server's Settings page; lets this PC appear on its dashboard.\n"
        f"KEY={conf.get('KEY', '')}\n"
        "# If the server can't be reached for this many hours, update from GitHub instead\n"
        "# (0 = straight away). This PC goes back to the server once it answers again.\n"
        f"FALLBACK_AFTER_HOURS={conf.get('FALLBACK_AFTER_HOURS', DEFAULT_FALLBACK_HOURS)}\n"
    )
    tmp = path.with_suffix(".tmp")
    tmp.write_text(text)
    # Readable by everyone: Afterglow Updates checks in as the logged-in user. The key
    # only allows reporting PCs to the dashboard.
    os.chmod(tmp, 0o644)
    tmp.replace(path)


def read_state(path=None):
    try:
        return json.loads(Path(path or STATE).read_text())
    except (OSError, ValueError):
        return {}


def write_state(state, path=None):
    path = Path(path or STATE)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=1, sort_keys=True) + "\n")
    os.chmod(tmp, 0o644)
    tmp.replace(path)


def github_ref():
    try:
        ref = json.loads(IMAGE_INFO.read_text()).get("image-ref", "")
    except (OSError, ValueError):
        return ""
    return "" if not ref or "OWNER" in ref else ref


def image_name(ref):
    """'ghcr.io/x/afterglow-nvidia:latest' -> 'afterglow-nvidia'."""
    last = ref.rsplit("/", 1)[-1]
    return last.split("@", 1)[0].split(":", 1)[0]


def parse_server(server):
    """'host', 'host:8443', '[fd00::1]:8443' -> (host, web_port). ValueError if invalid."""
    m = HOST_RE.match((server or "").strip())
    if not m:
        raise ValueError(f"'{server}' isn't a valid server address")
    port = int(m.group(2) or DEFAULT_WEB_PORT)
    if not 0 < port < 65536:
        raise ValueError("port out of range")
    return m.group(1), port


def registry_host(server, info):
    host, _ = parse_server(server)
    return f"{host}:{int(info.get('registry_port', 5000))}"


def server_ref(server, info, image):
    return f"{registry_host(server, info)}/{image}:stable"


def parse_time(s):
    """ISO 8601 (any fraction, 'Z' or offset) -> epoch seconds, 0 if unknown."""
    if not s:
        return 0
    m = re.match(r"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:\.\d+)?(Z|[+-]\d\d:?\d\d)?", str(s))
    if not m:
        return 0
    t = calendar.timegm(time.strptime(m.group(1), "%Y-%m-%dT%H:%M:%S"))
    tz = m.group(2)
    if tz and tz != "Z":
        sign = 1 if tz[0] == "+" else -1
        hh, mm = int(tz[1:3]), int(tz[-2:])
        t -= sign * (hh * 3600 + mm * 60)
    return t


# ------------------------------------------------------------------ the decision
def decide(current, github, conf, info, state, now, booted_created="", image=None):
    """Which image reference this PC should track.

    current: the reference bootc tracks now ('' if unknown)
    github:  the published reference from image-info.json
    conf:    read_conf() result
    info:    the server's /api/info (dict), or None if it couldn't be reached
    state:   read_state() result; updated in place (server_ref, last_ok)
    booted_created: when the running image was built (ISO 8601), for the no-downgrade rule
    Returns (reference, reason)."""
    image = image or image_name(github or current)
    server = (conf.get("SERVER") or "").strip()
    try:
        hours = float(conf.get("FALLBACK_AFTER_HOURS", DEFAULT_FALLBACK_HOURS))
    except ValueError:
        hours = DEFAULT_FALLBACK_HOURS
    srv_ref = ""
    if server and info:
        try:
            srv_ref = server_ref(server, info, image)
        except ValueError:
            srv_ref = ""
    known = {github, state.get("server_ref", ""), srv_ref} - {""}
    if current and not current.startswith("localhost/") and current not in known:
        return current, "custom"          # chosen by hand: not ours to change
    if not server:
        return github or current, "github"

    stable = ((info or {}).get("images") or {}).get(image) if info else None
    if info and stable and srv_ref:
        state["server_ref"] = srv_ref
        state["last_ok"] = now
        # Coming back from GitHub: don't step back to an older approved version.
        if current != srv_ref and booted_created and \
                parse_time(stable.get("created")) + 60 < parse_time(booted_created):
            return (github or current), "server-older"
        return srv_ref, "server"
    if info and not stable:
        return (github or current), "server-empty"     # nothing approved for this edition
    # Server unreachable.
    if current and current == state.get("server_ref") and now - float(state.get("last_ok", 0)) < hours * 3600:
        return current, "server-unreachable"           # give it time before falling back
    return (github or current), "fallback"


REASONS = {
    "server": "Updates come from your update server.",
    "github": "Updates come straight from GitHub.",
    "custom": "This PC was pointed at another image by hand; Afterglow leaves that alone.",
    "server-older": "Your update server's approved version is older than this PC's, so updates come "
                    "from GitHub until a newer version is approved.",
    "server-empty": "Your update server has no approved version for this edition yet, so updates come from GitHub.",
    "server-unreachable": "Couldn't reach your update server; trying again before falling back to GitHub.",
    "fallback": "Couldn't reach your update server, so updates come from GitHub for now.",
}


# ------------------------------------------------------------------ talking to the server
def _ctx(cafile=None, verify=True):
    if not verify:
        ctx = ssl.create_default_context()
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
        return ctx
    return ssl.create_default_context(cafile=str(cafile or CA))


def _url(server, path):
    host, port = parse_server(server)
    return f"https://{host}:{port}{path}"


def fetch_info(server, cafile=None):
    """(info, '') or (None, error)."""
    try:
        req = urllib.request.Request(_url(server, "/api/info"), headers={"User-Agent": CLIENT})
        with urllib.request.urlopen(req, context=_ctx(cafile), timeout=TIMEOUT) as r:
            info = json.loads(r.read(65536))
        if info.get("server") != "afterglow-update-server":
            return None, "that address isn't an Afterglow Update Server"
        return info, ""
    except (OSError, ValueError, urllib.error.URLError) as e:
        return None, str(getattr(e, "reason", e))


# ------------------------------------------------------------------ this PC
def run(cmd, timeout=120):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return p.returncode, p.stdout, p.stderr
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, "", str(e)


def bootc_status():
    code, out, _ = run(["bootc", "status", "--format", "json"], timeout=60)
    try:
        return json.loads(out) if code == 0 else {}
    except ValueError:
        return {}


def tracked_ref(status):
    return (((status.get("spec") or {}).get("image") or {}).get("image")) or ""


def booted_created(status):
    img = ((status.get("status") or {}).get("booted") or {}).get("image") or {}
    return img.get("timestamp") or ""


def switch(ref):
    # On a running system /sysroot (where the source is recorded) is read-only; make it
    # writable only inside a private mount namespace for this one command.
    code, out, err = run(["unshare", "--mount", "--", "sh", "-c",
                          'mount -o remount,rw /sysroot && exec bootc switch --mutate-in-place --transport registry "$1"',
                          "sh", ref], timeout=300)
    if code == 0:
        run(["rpm-ostree", "reload"], timeout=60)   # so rpm-ostree and the app see it now
    return code == 0, (err or out).strip()


def ensure_source():
    """Root: point bootc at the right image. Returns (reference, reason)."""
    conf = read_conf()
    github = github_ref()
    status = bootc_status()
    current = tracked_ref(status)
    state = read_state()
    info, err = (None, "")
    if conf.get("SERVER"):
        info, err = fetch_info(conf["SERVER"])
    want, reason = decide(current, github, conf, info, state, time.time(), booted_created(status))
    state.update(last_run=time.time(), reason=reason, error=err, tracking=want)
    if want and want != current:
        ok, msg = switch(want)
        print(f"Updates: switching source from '{current or 'none'}' to '{want}' ({reason})")
        if not ok:
            state["error"] = f"couldn't switch: {msg}"
            state["tracking"] = current
            print(state["error"], file=sys.stderr)
    write_state(state)
    return state["tracking"], reason


def deployments():
    code, out, _ = run(["rpm-ostree", "status", "--json"], timeout=60)
    try:
        return json.loads(out).get("deployments", []) if code == 0 else []
    except ValueError:
        return []


def pc_id():
    try:
        mid = MACHINE_ID.read_text().strip()
    except OSError:
        mid = socket.gethostname()
    return hashlib.sha256(f"afterglow-update-server:{mid}".encode()).hexdigest()[:32]


def _strip(ref):
    return ref.split(":", 1)[1] if ref.startswith("ostree-") else ref


def checkin_payload(deps, conf, github, result=None):
    booted = next((d for d in deps if d.get("booted")), {}) or {}
    staged = next((d for d in deps if d.get("staged")), {}) or {}
    tracking = _strip(booted.get("container-image-reference", ""))
    if tracking and tracking == github:
        source = "github"
    elif tracking.endswith(":stable") and conf.get("SERVER") and \
            tracking.startswith(parse_server(conf["SERVER"])[0] + ":"):
        source = "server"
    else:
        source = "other"
    result = result or {}
    return {
        "id": pc_id(),
        "hostname": socket.gethostname(),
        "edition": image_name(github or tracking),
        "booted_version": booted.get("version", ""),
        "booted_digest": booted.get("container-image-reference-digest", ""),
        "staged_version": staged.get("version", ""),
        "staged_digest": staged.get("container-image-reference-digest", ""),
        "source": source,
        "tracking": tracking,
        "last_check": str(int(result.get("time") or time.time())),
        "error": (result.get("error") or "")[:300],
        "client": CLIENT,
    }


def checkin(result=None, conf=None):
    """Report this PC to the server. Returns ('', reply) or (error, None). Never raises."""
    conf = conf or read_conf()
    if not conf.get("SERVER") or not conf.get("KEY"):
        return "no update server set", None
    try:
        body = json.dumps(checkin_payload(deployments(), conf, github_ref(), result)).encode()
        req = urllib.request.Request(_url(conf["SERVER"], "/api/checkin"), data=body, method="POST",
                                     headers={"Content-Type": "application/json", "User-Agent": CLIENT,
                                              "Authorization": f"Bearer {conf['KEY']}"})
        with urllib.request.urlopen(req, context=_ctx(), timeout=TIMEOUT) as r:
            return "", json.loads(r.read(65536))
    except urllib.error.HTTPError as e:
        return ("the server didn't accept this PC's key" if e.code == 401 else f"server said {e.code}"), None
    except (OSError, ValueError, urllib.error.URLError) as e:
        return str(getattr(e, "reason", e)), None


def refresh_source():
    """For Afterglow Updates (runs as the user): have the system service re-pick the
    source before a check. polkit lets the active local user start just that service.
    Does nothing when no server is set."""
    if not read_conf().get("SERVER"):
        return
    run(["systemctl", "--no-ask-password", "start", "afterglow-update-source.service"], timeout=120)


def status():
    conf, state = read_conf(), read_state()
    reason = state.get("reason", "github" if not conf.get("SERVER") else "")
    return {"server": conf.get("SERVER", ""), "has_key": bool(conf.get("KEY")),
            "tracking": state.get("tracking", ""), "reason": reason,
            "text": REASONS.get(reason, ""), "error": state.get("error", ""),
            "last_ok": state.get("last_ok", 0)}


def fingerprint(pem):
    h = hashlib.sha256(ssl.PEM_cert_to_DER_cert(pem)).hexdigest().upper()
    return ":".join(h[i:i + 2] for i in range(0, len(h), 2))


# ------------------------------------------------------------------ set / clear (root)
def _remove_trust(conf, state):
    old = state.get("registry_host")
    if old and re.fullmatch(r"[A-Za-z0-9.:\[\]-]+", old):
        shutil.rmtree(CERTS_D / old, ignore_errors=True)
    CA.unlink(missing_ok=True)


def set_server(server, key):
    host, port = parse_server(server)
    server = f"{host}:{port}" if port != DEFAULT_WEB_PORT else host
    if key and not KEY_RE.match(key):
        raise ValueError("that key doesn't look right (copy it from the server's Settings page)")
    # Trust on first use: fetch the server's CA, then check that the server's own
    # certificate is signed by it and matches this address.
    with urllib.request.urlopen(urllib.request.Request(_url(server, "/ca.crt"), headers={"User-Agent": CLIENT}),
                                context=_ctx(verify=False), timeout=TIMEOUT) as r:
        pem = r.read(65536).decode("ascii", "replace")
    fp = fingerprint(pem)        # ValueError if it isn't a certificate
    tmp = CA.with_suffix(".new")
    tmp.parent.mkdir(parents=True, exist_ok=True)
    tmp.write_text(pem)
    info, err = fetch_info(server, cafile=tmp)
    if not info:
        tmp.unlink(missing_ok=True)
        raise ValueError(f"couldn't connect securely: {err}. Is '{host}' one of the names on the "
                         "server's Settings page?")
    conf, state = read_conf(), read_state()
    _remove_trust(conf, state)
    os.chmod(tmp, 0o644)
    tmp.replace(CA)
    reg = registry_host(server, info)
    (CERTS_D / reg).mkdir(parents=True, exist_ok=True)
    shutil.copyfile(CA, CERTS_D / reg / "ca.crt")
    os.chmod(CERTS_D / reg / "ca.crt", 0o644)
    conf.update(SERVER=server, KEY=key)
    write_conf(conf)
    state.update(registry_host=reg, server_ref="", last_ok=0)
    write_state(state)
    err, _ = checkin(conf=conf) if key else ("", None)
    ref, reason = ensure_source()
    return {"fingerprint": fp, "registry": reg, "tracking": ref, "reason": reason,
            "text": REASONS.get(reason, ""), "checkin_error": err}


def clear_server():
    conf, state = read_conf(), read_state()
    _remove_trust(conf, state)
    conf.update(SERVER="", KEY="")
    write_conf(conf)
    state.pop("registry_host", None)
    write_state(state)
    ref, reason = ensure_source()
    return {"tracking": ref, "reason": reason, "text": REASONS.get(reason, "")}


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "status"
    try:
        if cmd == "ensure-source":
            ref, reason = ensure_source()
            print(f"{ref} ({reason})")
        elif cmd == "set" and len(argv) == 3:
            key = sys.stdin.readline().strip() if not sys.stdin.isatty() else ""
            print(json.dumps(set_server(argv[2], key)))
        elif cmd == "clear":
            print(json.dumps(clear_server()))
        elif cmd == "checkin":
            err, reply = checkin()
            print(json.dumps({"error": err, "reply": reply}))
            return 1 if err else 0
        elif cmd == "status":
            print(json.dumps(status(), indent=1))
        else:
            print(__doc__, file=sys.stderr)
            return 2
    except (ValueError, OSError, urllib.error.URLError) as e:
        print(json.dumps({"error": str(getattr(e, "reason", e))}))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
