#!/usr/bin/env python3
"""Afterglow Update Server.

One process that:
  * runs two CNCF distribution registries on the same storage: a private read-write one
    on 127.0.0.1 (only this program writes to it) and a public read-only one with TLS
    that Afterglow PCs pull from;
  * polls the upstream registry (ghcr.io) for new Afterglow releases;
  * copies a release into the local registry when it's approved (skopeo copy, digests
    preserved, so bootc sees exactly the same image) and points the `stable` tag at it;
  * shows a dashboard of the Afterglow PCs that check in.

Standard library only (plus the `registry`, `skopeo` and `openssl` programs).
"""
import base64
import hashlib
import hmac
import html
import ipaddress
import json
import os
import re
import secrets
import signal
import socket
import ssl
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

VERSION = "1.0"

# ------------------------------------------------------------------ configuration
ENV = os.environ.get
DATA = Path(ENV("AUS_DATA", "/data"))
WEB_PORT = int(ENV("AUS_WEB_PORT", "8443"))
REGISTRY_PORT = int(ENV("AUS_REGISTRY_PORT", "5000"))
# The registry port PCs should use, if it differs from the container's (e.g. -p 15000:5000).
PUBLIC_REGISTRY_PORT = int(ENV("AUS_PUBLIC_REGISTRY_PORT", str(REGISTRY_PORT)))
INTERNAL_PORT = int(ENV("AUS_INTERNAL_PORT", "5001"))
BIND = ENV("AUS_BIND", "0.0.0.0")
UPSTREAM = ENV("AUS_UPSTREAM", "ghcr.io/ej93048-cpu").rstrip("/")
IMAGES = [i.strip() for i in ENV("AUS_IMAGES", "afterglow,afterglow-nvidia").split(",") if i.strip()]
REGISTRY_BIN = ENV("AUS_REGISTRY_BIN", "registry")
SKOPEO = ENV("AUS_SKOPEO", "skopeo")
# How many upstream tags to look at per image, newest first.
MAX_TAGS = int(ENV("AUS_MAX_TAGS", "8"))

SECRETS = DATA / "secrets"
CERTS = DATA / "certs"
REG_ROOT = DATA / "registry"
STATE_FILE = DATA / "state.json"
PCS_FILE = DATA / "pcs.json"
SETTINGS_FILE = DATA / "settings.json"

DEFAULT_SETTINGS = {
    "auto_approve": False,      # approve new upstream releases without asking
    "poll_minutes": 60,         # how often to look at ghcr.io
    "keep": 3,                  # approved versions kept per image (for rollback)
    "server_names": [],         # extra names/IPs for the TLS certificate
    "stale_days": 3,            # a PC not seen for this long is flagged
}
TAG_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$")
DIGEST_RE = re.compile(r"^sha256:[0-9a-f]{64}$")
MANIFEST_TYPES = ", ".join([
    "application/vnd.oci.image.index.v1+json",
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.list.v2+json",
    "application/vnd.docker.distribution.manifest.v2+json",
])

LOCK = threading.RLock()
WAKE_POLLER = threading.Event()
JOBS_READY = threading.Condition(LOCK)


def log(*a):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), *a, flush=True)


# ------------------------------------------------------------------ small json store
def read_json(path, default):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, ValueError):
        return default


def write_json(path, data, mode=0o640):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=path.name + ".")
    with os.fdopen(fd, "w") as f:
        json.dump(data, f, indent=1, sort_keys=True)
        f.write("\n")
    os.chmod(tmp, mode)
    os.replace(tmp, path)


def settings():
    s = dict(DEFAULT_SETTINGS)
    s.update({k: v for k, v in read_json(SETTINGS_FILE, {}).items() if k in DEFAULT_SETTINGS})
    return s


def load_state():
    st = read_json(STATE_FILE, {})
    st.setdefault("images", {})
    st.setdefault("jobs", [])
    for name in IMAGES:
        img = st["images"].setdefault(name, {})
        img.setdefault("upstream", [])
        img.setdefault("approved", [])
        img.setdefault("stable", "")
        img.setdefault("polled_at", 0)
        img.setdefault("poll_error", "")
    return st


STATE = None   # loaded in main(); always accessed under LOCK


def save_state():
    with LOCK:
        write_json(STATE_FILE, STATE)


# ------------------------------------------------------------------ secrets & auth
def hash_password(pw, salt=None, rounds=240_000):
    salt = salt or secrets.token_hex(16)
    h = hashlib.pbkdf2_hmac("sha256", pw.encode(), salt.encode(), rounds).hex()
    return f"pbkdf2_sha256${rounds}${salt}${h}"


def check_password(pw, stored):
    try:
        _, rounds, salt, h = stored.split("$")
        got = hashlib.pbkdf2_hmac("sha256", pw.encode(), salt.encode(), int(rounds)).hex()
        return hmac.compare_digest(got, h)
    except (ValueError, AttributeError):
        return False


def first_run_secrets():
    """Admin password, check-in key and cookie secret, created once."""
    SECRETS.mkdir(parents=True, exist_ok=True)
    os.chmod(SECRETS, 0o700)
    sec = read_json(SECRETS / "secrets.json", {})
    changed = False
    if not sec.get("session_key"):
        sec["session_key"] = secrets.token_hex(32)
        changed = True
    if not sec.get("registry_secret"):
        sec["registry_secret"] = secrets.token_hex(24)
        changed = True
    if not sec.get("checkin_key"):
        sec["checkin_key"] = secrets.token_urlsafe(24)
        changed = True
    if not sec.get("admin_password"):
        pw = ENV("AUS_ADMIN_PASSWORD") or secrets.token_urlsafe(12)
        sec["admin_password"] = hash_password(pw)
        if not ENV("AUS_ADMIN_PASSWORD"):
            (SECRETS / "initial-admin-password").write_text(pw + "\n")
            os.chmod(SECRETS / "initial-admin-password", 0o600)
            log("FIRST RUN: admin password is", pw,
                "(also in secrets/initial-admin-password; change it on the Settings page)")
        changed = True
    if changed:
        write_json(SECRETS / "secrets.json", sec, mode=0o600)
    return sec


SEC = {}


def sign(value):
    mac = hmac.new(SEC["session_key"].encode(), value.encode(), hashlib.sha256).hexdigest()
    return f"{value}.{mac}"


def unsign(signed):
    value, _, mac = (signed or "").rpartition(".")
    good = hmac.new(SEC["session_key"].encode(), value.encode(), hashlib.sha256).hexdigest()
    return value if value and hmac.compare_digest(mac, good) else None


# ------------------------------------------------------------------ TLS
def local_addresses():
    names = {"localhost", "127.0.0.1", socket.gethostname()}
    try:     # the address used for outgoing traffic; nothing is actually sent
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("192.0.2.1", 9))
        names.add(s.getsockname()[0])
        s.close()
    except OSError:
        pass
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None):
            names.add(info[4][0].split("%")[0])
    except OSError:
        pass
    return names


def cert_names():
    extra = [n.strip() for n in ENV("AUS_SERVER_NAMES", "").split(",") if n.strip()]
    return sorted(set(extra) | set(settings()["server_names"]) | local_addresses())


def is_ip(name):
    try:
        ipaddress.ip_address(name)
        return True
    except ValueError:
        return False


def openssl(*args):
    subprocess.run(["openssl", *args], check=True, capture_output=True)


def ensure_certs():
    """A private CA (what PCs trust) and a server certificate signed by it. The server
    certificate is re-made whenever the list of names changes; the CA never changes,
    so PCs never have to trust anything again."""
    CERTS.mkdir(parents=True, exist_ok=True)
    ca_key, ca_crt = SECRETS / "ca.key", CERTS / "ca.crt"
    if not ca_crt.exists() or not ca_key.exists():
        log("creating certificate authority")
        openssl("req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256", "-nodes",
                "-days", "7300", "-subj", "/CN=Afterglow Update Server CA",
                "-addext", "basicConstraints=critical,CA:TRUE,pathlen:0",
                "-addext", "keyUsage=critical,keyCertSign,cRLSign",
                "-keyout", str(ca_key), "-out", str(ca_crt))
        os.chmod(ca_key, 0o600)
    names = cert_names()
    stamp = CERTS / "server.names"
    if (CERTS / "server.crt").exists() and stamp.exists() and stamp.read_text() == "\n".join(names):
        return False
    log("creating server certificate for:", ", ".join(names))
    san = ",".join(("IP:" if is_ip(n) else "DNS:") + n for n in names)
    with tempfile.TemporaryDirectory() as td:
        ext = Path(td) / "ext.cnf"
        ext.write_text(f"subjectAltName={san}\nbasicConstraints=critical,CA:FALSE\n"
                       "keyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n")
        csr = Path(td) / "server.csr"
        openssl("req", "-new", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256", "-nodes",
                "-subj", "/CN=Afterglow Update Server", "-keyout", str(SECRETS / "server.key"), "-out", str(csr))
        openssl("x509", "-req", "-in", str(csr), "-CA", str(ca_crt), "-CAkey", str(ca_key),
                "-CAcreateserial", "-days", "825", "-extfile", str(ext), "-out", str(CERTS / "server.crt"))
    os.chmod(SECRETS / "server.key", 0o600)
    # Registries and browsers want the full chain.
    (CERTS / "chain.crt").write_text((CERTS / "server.crt").read_text() + ca_crt.read_text())
    stamp.write_text("\n".join(names))
    return True


def ca_fingerprint():
    der = ssl.PEM_cert_to_DER_cert((CERTS / "ca.crt").read_text())
    h = hashlib.sha256(der).hexdigest().upper()
    return ":".join(h[i:i + 2] for i in range(0, len(h), 2))


# ------------------------------------------------------------------ registries
REG_PROCS = {}
# distribution 3 sends OpenTelemetry traces to localhost:4318 unless told not to.
REG_ENV = dict(os.environ, OTEL_TRACES_EXPORTER="none", OTEL_METRICS_EXPORTER="none", OTEL_LOGS_EXPORTER="none")


def registry_config(kind):
    base = {
        "version": 0.1,
        "log": {"level": "warn", "fields": {"service": f"registry-{kind}"}},
        "storage": {"filesystem": {"rootdirectory": str(REG_ROOT)}},
    }
    secret = {"secret": SEC["registry_secret"]}
    if kind == "internal":
        base["storage"]["delete"] = {"enabled": True}
        base["storage"]["cache"] = {"blobdescriptor": "inmemory"}
        base["http"] = {"addr": f"127.0.0.1:{INTERNAL_PORT}", **secret}
    else:
        # Read-only: PCs can pull, nobody can push. No cache, so blobs removed by
        # garbage collection on the internal side are never served from memory.
        base["storage"]["maintenance"] = {"readonly": {"enabled": True}}
        base["http"] = {"addr": f"{BIND}:{REGISTRY_PORT}", **secret,
                        "tls": {"certificate": str(CERTS / "chain.crt"), "key": str(SECRETS / "server.key")}}
    path = DATA / f"registry-{kind}.json"   # YAML is a superset of JSON
    write_json(path, base, mode=0o600)
    return path


def start_registry(kind):
    cfg = registry_config(kind)
    p = subprocess.Popen([REGISTRY_BIN, "serve", str(cfg)], stdout=sys.stdout, stderr=sys.stderr, env=REG_ENV)
    REG_PROCS[kind] = p
    log(f"registry-{kind} started (pid {p.pid})")


def stop_registry(kind):
    p = REG_PROCS.pop(kind, None)
    if p and p.poll() is None:
        p.terminate()
        try:
            p.wait(15)
        except subprocess.TimeoutExpired:
            p.kill()


REG_PAUSED = set()


def supervise_registries():
    while True:
        for kind in ("internal", "public"):
            with LOCK:
                if kind in REG_PAUSED:
                    continue
                p = REG_PROCS.get(kind)
                if p is None or p.poll() is not None:
                    if p is not None:
                        log(f"registry-{kind} exited ({p.returncode}); restarting")
                        time.sleep(2)
                    start_registry(kind)
        time.sleep(3)


def internal(path, method="GET", data=None, headers=None, timeout=60):
    req = urllib.request.Request(f"http://127.0.0.1:{INTERNAL_PORT}{path}", data=data, method=method,
                                 headers=headers or {})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.status, dict(r.headers), r.read()


def wait_internal(seconds=30):
    end = time.time() + seconds
    while time.time() < end:
        try:
            if internal("/v2/", timeout=3)[0] == 200:
                return True
        except (OSError, urllib.error.URLError):
            pass
        time.sleep(0.5)
    return False


def get_manifest(image, ref):
    _, headers, body = internal(f"/v2/{image}/manifests/{ref}", headers={"Accept": MANIFEST_TYPES})
    return headers.get("Content-Type", ""), body


def put_tag(image, digest, tag):
    """Point `tag` at an image already in the local registry (same bytes, same digest)."""
    ctype, body = get_manifest(image, digest)
    if "sha256:" + hashlib.sha256(body).hexdigest() != digest:
        raise RuntimeError("local registry returned a different manifest")
    internal(f"/v2/{image}/manifests/{tag}", method="PUT", data=body, headers={"Content-Type": ctype})


def local_digest(image, tag):
    try:
        _, headers, _ = internal(f"/v2/{image}/manifests/{tag}", method="HEAD", headers={"Accept": MANIFEST_TYPES})
        return headers.get("Docker-Content-Digest", "")
    except (OSError, urllib.error.URLError):
        return ""


def garbage_collect():
    with LOCK:
        REG_PAUSED.add("internal")
        stop_registry("internal")
    try:
        cfg = registry_config("internal")
        p = subprocess.run([REGISTRY_BIN, "garbage-collect", "--delete-untagged", str(cfg)],
                           capture_output=True, text=True, timeout=3600, env=REG_ENV)
        lines = (p.stdout + p.stderr).strip().splitlines()
        log("garbage-collect:", lines[-1] if lines else "done")
    finally:
        with LOCK:
            REG_PAUSED.discard("internal")
            start_registry("internal")
        wait_internal()


# ------------------------------------------------------------------ upstream polling
def run(cmd, timeout=300):
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    if p.returncode != 0:
        raise RuntimeError((p.stderr or p.stdout).strip().splitlines()[-1] if (p.stderr or p.stdout).strip()
                           else f"{cmd[0]} failed")
    return p.stdout


def version_key(tag):
    return [(0, int(p)) if p.isdigit() else (1, p) for p in re.split(r"[.\-]", tag)]


def poll_image(name):
    ref = f"{UPSTREAM}/{name}"
    tags = json.loads(run([SKOPEO, "list-tags", f"docker://{ref}"], timeout=120)).get("Tags", [])
    tags = [t for t in tags if TAG_RE.match(t) and not t.endswith((".sig", ".att", ".sbom"))]
    # 'latest' first, then version-looking tags, newest first.
    ver = sorted((t for t in tags if re.match(r"^\d", t)), key=version_key, reverse=True)
    pick = (["latest"] if "latest" in tags else []) + ver[:MAX_TAGS]
    by_digest = {}
    for tag in pick:
        info = json.loads(run([SKOPEO, "inspect", "--no-tags", f"docker://{ref}:{tag}"], timeout=120))
        d = info["Digest"]
        rel = by_digest.setdefault(d, {
            "digest": d,
            "version": (info.get("Labels") or {}).get("org.opencontainers.image.version", "") or tag,
            "created": info.get("Created", ""),
            "tags": [],
        })
        rel["tags"].append(tag)
    return sorted(by_digest.values(), key=lambda r: r["created"], reverse=True)


def poll_all():
    for name in IMAGES:
        try:
            releases = poll_image(name)
            err = ""
        except Exception as e:  # noqa: BLE001 - shown on the page
            releases, err = None, str(e)
            log(f"poll {name}: {err}")
        with LOCK:
            img = STATE["images"][name]
            img["polled_at"] = time.time()
            img["poll_error"] = err
            if releases is not None:
                img["upstream"] = releases
                newest = releases[0] if releases else None
                if (newest and settings()["auto_approve"]
                        and newest["digest"] not in {a["digest"] for a in img["approved"]}
                        and not any(j["image"] == name and j["digest"] == newest["digest"]
                                    and j["state"] in ("queued", "running") for j in STATE["jobs"])):
                    log(f"auto-approving {name} {newest['version']}")
                    enqueue(name, newest["digest"], auto=True)
            save_state()


def poller():
    while True:
        poll_all()
        WAKE_POLLER.wait(max(5, int(settings()["poll_minutes"])) * 60)
        WAKE_POLLER.clear()


# ------------------------------------------------------------------ approve jobs
def enqueue(image, digest, auto=False, by="admin"):
    with LOCK:
        rel = next((r for r in STATE["images"][image]["upstream"] if r["digest"] == digest), None)
        if rel is None:
            raise ValueError("unknown release")
        job = {"id": secrets.token_hex(4), "image": image, "digest": digest, "version": rel["version"],
               "created": rel["created"], "state": "queued", "log": "", "auto": auto, "by": by,
               "queued_at": time.time(), "finished_at": 0}
        STATE["jobs"].insert(0, job)
        del STATE["jobs"][20:]
        save_state()
        JOBS_READY.notify_all()
        return job


def job_log(job, line):
    with LOCK:
        job["log"] = (job["log"] + line.rstrip() + "\n")[-4000:]


def local_tag_for(image, version, digest):
    tag = re.sub(r"[^A-Za-z0-9_.-]", "-", version).lstrip(".-")[:100] or "release"
    have = local_digest(image, tag)
    if have and have != digest:
        tag = f"{tag}-{digest[7:19]}"
    return tag


def do_approve(job):
    image, digest = job["image"], job["digest"]
    src = f"docker://{UPSTREAM}/{image}@{digest}"
    tag = local_tag_for(image, job["version"], digest)
    dst = f"docker://127.0.0.1:{INTERNAL_PORT}/{image}:{tag}"
    if local_digest(image, tag) != digest:
        cmd = [SKOPEO, "copy", "--all", "--preserve-digests", "--retry-times", "3",
               "--dest-tls-verify=false", src, dst]
        job_log(job, "$ " + " ".join(cmd))
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        for line in p.stdout:
            job_log(job, line)
        if p.wait() != 0:
            raise RuntimeError("copy failed")
    got = local_digest(image, tag)
    if got != digest:
        raise RuntimeError(f"digest changed during copy ({got} != {digest})")
    promote(image, digest, job=job, tag=tag)


def promote(image, digest, job=None, tag=None):
    """Make `digest` (already in the local registry) the stable version."""
    with LOCK:
        img = STATE["images"][image]
        old = img["stable"]
    if old and old != digest:
        put_tag(image, old, "previous")
    put_tag(image, digest, "stable")
    with LOCK:
        img["stable"] = digest
        entry = next((a for a in img["approved"] if a["digest"] == digest), None)
        if entry is None:
            entry = {"digest": digest, "version": job["version"], "created": job["created"], "tag": tag,
                     "auto": job["auto"]}
        else:
            img["approved"].remove(entry)
        entry["approved_at"] = time.time()
        img["approved"].insert(0, entry)
        save_state()
    if job:
        job_log(job, f"{image}:stable -> {digest}")
    log(f"{image}:stable is now {entry['version']} ({digest[:19]})")
    prune(image)


def prune(image):
    keep = max(2, int(settings()["keep"]))
    with LOCK:
        img = STATE["images"][image]
        protect = {img["stable"], local_digest(image, "previous")}
        drop = [a for a in img["approved"][keep:] if a["digest"] not in protect]
        img["approved"] = [a for a in img["approved"] if a not in drop]
        save_state()
    for a in drop:
        try:
            internal(f"/v2/{image}/manifests/{a['digest']}", method="DELETE")
            log(f"removed {image} {a['version']} (keeping {keep})")
        except (OSError, urllib.error.URLError) as e:
            log(f"could not remove {image} {a['version']}: {e}")
    if drop:
        garbage_collect()


def worker():
    while True:
        with LOCK:
            job = None
            while job is None:
                job = next((j for j in reversed(STATE["jobs"]) if j["state"] == "queued"), None)
                if job is None:
                    JOBS_READY.wait()
            job["state"] = "running"
            save_state()
        try:
            do_approve(job)
            state = "done"
        except Exception as e:  # noqa: BLE001
            job_log(job, f"FAILED: {e}")
            log(f"approve {job['image']} {job['version']} failed: {e}")
            state = "failed"
        with LOCK:
            job["state"] = state
            job["finished_at"] = time.time()
            save_state()


# ------------------------------------------------------------------ PCs
def pcs():
    return read_json(PCS_FILE, {})


PC_FIELDS = {"hostname": 64, "edition": 64, "booted_version": 64, "booted_digest": 71, "staged_version": 64,
             "staged_digest": 71, "source": 16, "tracking": 256, "last_check": 20, "client": 32, "error": 300}


def checkin(payload, addr):
    pc_id = str(payload.get("id", ""))
    if not re.fullmatch(r"[0-9a-f]{16,64}", pc_id):
        raise ValueError("bad id")
    rec = {}
    for k, n in PC_FIELDS.items():
        v = payload.get(k, "")
        rec[k] = str(v)[:n] if v is not None else ""
    if rec["edition"] and rec["edition"] not in IMAGES:
        rec["edition"] = rec["edition"][:64]
    rec["address"] = addr
    rec["last_seen"] = time.time()
    with LOCK:
        all_pcs = pcs()
        all_pcs[pc_id] = rec
        write_json(PCS_FILE, all_pcs)
    return pc_status(rec)


def pc_status(rec):
    """(kind, text) for one PC: kind is ok | pending | update | warn | unknown."""
    with LOCK:
        img = STATE["images"].get(rec.get("edition", ""))
        stable = img["stable"] if img else ""
        ver = next((a["version"] for a in img["approved"] if a["digest"] == stable), "") if img else ""
    stale = time.time() - float(rec.get("last_seen", 0)) > settings()["stale_days"] * 86400
    if not stable:
        kind, text = "unknown", "No approved version for this edition yet"
    elif rec.get("booted_digest") == stable:
        kind, text = "ok", "Up to date"
    elif rec.get("staged_digest") == stable:
        kind, text = "pending", "Restart to finish updating"
    else:
        kind, text = "update", f"Update to {ver} waiting" if ver else "Update waiting"
    if rec.get("source") == "github":
        kind, text = "warn", text + " · using GitHub (couldn't reach this server)"
    if stale:
        kind, text = "warn", text + f" · not seen for {int((time.time() - float(rec['last_seen'])) // 86400)} days"
    return kind, text


# ------------------------------------------------------------------ web pages
CSS = """
:root{--bg:#0d0a17;--panel:#161127;--line:#2a2145;--text:#ece8f7;--dim:#9a90b8;--accent:#8b5cf6;
--accent2:#c084fc;--ok:#34d399;--warn:#fbbf24;--bad:#f87171;--pend:#60a5fa}
*{box-sizing:border-box}body{margin:0;background:radial-gradient(1200px 600px at 80% -10%,#2b1a55 0,transparent 60%),var(--bg);
color:var(--text);font:15px/1.5 "Inter","Noto Sans",system-ui,sans-serif;min-height:100vh}
header{display:flex;align-items:center;gap:14px;padding:18px 28px;border-bottom:1px solid var(--line)}
header .logo{width:30px;height:30px;border-radius:50%;background:conic-gradient(from 200deg,var(--accent),var(--accent2),#f472b6,var(--accent))}
header h1{font-size:18px;margin:0;font-weight:600}header nav{margin-left:auto;display:flex;gap:18px}
a{color:var(--accent2);text-decoration:none}a:hover{text-decoration:underline}
main{max-width:1100px;margin:0 auto;padding:24px 28px 60px}
h2{font-size:15px;text-transform:uppercase;letter-spacing:.08em;color:var(--dim);margin:30px 0 10px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:12px;padding:16px 18px;margin-bottom:14px}
table{width:100%;border-collapse:collapse}th,td{text-align:left;padding:8px 10px;border-bottom:1px solid var(--line);vertical-align:middle}
th{color:var(--dim);font-weight:500;font-size:13px}tr:last-child td{border-bottom:0}
.mono{font-family:ui-monospace,"JetBrains Mono",monospace;font-size:12.5px;color:var(--dim)}
button,.btn{background:var(--accent);color:#fff;border:0;border-radius:8px;padding:7px 14px;font:inherit;font-size:14px;cursor:pointer}
button.ghost{background:transparent;border:1px solid var(--line);color:var(--text)}button:hover{filter:brightness(1.12)}
button:disabled{opacity:.45;cursor:default}
.pill{display:inline-block;border-radius:999px;padding:1px 10px;font-size:12.5px;border:1px solid currentColor}
.ok{color:var(--ok)}.warn{color:var(--warn)}.bad{color:var(--bad)}.pending,.update{color:var(--pend)}.unknown{color:var(--dim)}
.stable{background:var(--accent);color:#fff;border-color:var(--accent)}
input[type=text],input[type=password],input[type=number]{background:#0f0b1c;border:1px solid var(--line);color:var(--text);
border-radius:8px;padding:7px 10px;font:inherit;width:100%}
label{display:block;margin:10px 0 4px;color:var(--dim);font-size:13px}
.row{display:flex;gap:12px;align-items:center;flex-wrap:wrap}.grow{flex:1}
pre{white-space:pre-wrap;background:#0a0814;border:1px solid var(--line);border-radius:8px;padding:10px;max-height:220px;overflow:auto;font-size:12px}
.flash{border-left:3px solid var(--accent);padding:8px 12px;background:#1d1535;border-radius:6px;margin-bottom:14px}
.login{max-width:360px;margin:12vh auto}.dim{color:var(--dim)}form.inline{display:inline}
"""


def esc(x):
    return html.escape(str(x), quote=True)


def fmt_time(t):
    if not t:
        return "never"
    if isinstance(t, str):
        try:
            t = time.mktime(time.strptime(t[:19], "%Y-%m-%dT%H:%M:%S")) - time.timezone
        except ValueError:
            return esc(t[:16])
    return time.strftime("%-d %b %Y, %H:%M", time.localtime(float(t)))


def ago(t):
    if not t:
        return "never"
    s = time.time() - float(t)
    for n, unit in ((86400, "day"), (3600, "hour"), (60, "minute")):
        if s >= n:
            v = int(s // n)
            return f"{v} {unit}{'s' if v != 1 else ''} ago"
    return "just now"


def page(title, body, csrf="", refresh=False):
    nav = ""
    if csrf:
        nav = (f'<nav><a href="/">Dashboard</a><a href="/settings">Settings</a>'
               f'<form class="inline" method="post" action="/logout"><input type="hidden" name="csrf" value="{csrf}">'
               f'<button class="ghost" style="padding:2px 10px">Sign out</button></form></nav>')
    meta = '<meta http-equiv="refresh" content="5">' if refresh else ""
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" '
            f'content="width=device-width,initial-scale=1">{meta}<title>{esc(title)} · Afterglow Update Server</title>'
            f'<style>{CSS}</style></head><body><header><div class="logo"></div><h1>Afterglow Update Server</h1>'
            f'{nav}</header><main>{body}</main></body></html>')


def dashboard(csrf, flash=""):
    with LOCK:
        st = json.loads(json.dumps(STATE))
    s = settings()
    busy = any(j["state"] in ("queued", "running") for j in st["jobs"])
    out = [f'<div class="flash">{esc(flash)}</div>' if flash else ""]
    out.append('<h2>Releases</h2>')
    for name in IMAGES:
        img = st["images"][name]
        approved = {a["digest"]: a for a in img["approved"]}
        running = {j["digest"]: j for j in st["jobs"] if j["image"] == name and j["state"] in ("queued", "running")}
        out.append(f'<div class="card"><div class="row"><b class="grow">{esc(name)}</b>'
                   f'<span class="dim">checked {ago(img["polled_at"])}</span>'
                   f'<form class="inline" method="post" action="/poll"><input type="hidden" name="csrf" value="{csrf}">'
                   f'<button class="ghost">Check now</button></form></div>')
        if img["poll_error"]:
            out.append(f'<p class="bad">Couldn\'t check {esc(UPSTREAM)}: {esc(img["poll_error"])}</p>')
        out.append('<table><tr><th>Version</th><th>Built</th><th>Tags</th><th>Digest</th><th></th></tr>')
        rows = list(img["upstream"])
        seen = {r["digest"] for r in rows}
        rows += [dict(a, tags=[], local_only=True) for a in img["approved"] if a["digest"] not in seen]
        if not rows:
            out.append('<tr><td colspan="5" class="dim">Nothing found yet.</td></tr>')
        for r in rows:
            d = r["digest"]
            if d == img["stable"]:
                action = '<span class="pill stable">stable</span>'
            elif d in running:
                action = f'<span class="pill pending">{esc(running[d]["state"])}…</span>'
            elif d in approved:
                action = (f'<form class="inline" method="post" action="/promote"><input type="hidden" name="csrf" value="{csrf}">'
                          f'<input type="hidden" name="image" value="{esc(name)}"><input type="hidden" name="digest" value="{esc(d)}">'
                          f'<button class="ghost" title="Make this the version PCs install">Use this version</button></form>')
            elif r.get("local_only"):
                action = ""
            else:
                action = (f'<form class="inline" method="post" action="/approve"><input type="hidden" name="csrf" value="{csrf}">'
                          f'<input type="hidden" name="image" value="{esc(name)}"><input type="hidden" name="digest" value="{esc(d)}">'
                          f'<button>Approve</button></form>')
            tags = " ".join(f'<span class="mono">{esc(t)}</span>' for t in r.get("tags", []))
            if d in approved and d != img["stable"]:
                tags += ' <span class="pill ok">approved</span>'
            out.append(f'<tr><td><b>{esc(r["version"])}</b></td><td>{fmt_time(r["created"])}</td><td>{tags}</td>'
                       f'<td class="mono" title="{esc(d)}">{esc(d[7:19])}</td><td style="text-align:right">{action}</td></tr>')
        out.append('</table></div>')

    jobs = [j for j in st["jobs"] if j["state"] in ("queued", "running") or time.time() - j["finished_at"] < 3600]
    if jobs:
        out.append('<h2>Copying</h2>')
        for j in jobs:
            cls = {"done": "ok", "failed": "bad"}.get(j["state"], "pending")
            out.append(f'<div class="card"><div class="row"><b class="grow">{esc(j["image"])} {esc(j["version"])}</b>'
                       f'<span class="pill {cls}">{esc(j["state"])}</span></div>'
                       f'<pre>{esc(j["log"][-1500:] or "waiting…")}</pre></div>')

    out.append('<h2>PCs</h2><div class="card"><table><tr><th>PC</th><th>Edition</th><th>Running</th><th>Status</th>'
               '<th>Last check</th><th></th></tr>')
    all_pcs = pcs()
    if not all_pcs:
        out.append('<tr><td colspan="6" class="dim">No PCs have checked in yet. Set this server in '
                   'Afterglow Updates → Settings on each PC.</td></tr>')
    for pid, rec in sorted(all_pcs.items(), key=lambda kv: kv[1].get("hostname", "")):
        kind, text = pc_status(rec)
        staged = f'<div class="dim">staged {esc(rec["staged_version"])}</div>' if rec.get("staged_version") else ""
        out.append(f'<tr><td><b>{esc(rec.get("hostname") or pid[:8])}</b><div class="mono">{esc(rec.get("address", ""))}</div></td>'
                   f'<td>{esc(rec.get("edition", ""))}</td><td>{esc(rec.get("booted_version", ""))}{staged}</td>'
                   f'<td><span class="pill {kind}">{esc(text)}</span>'
                   + (f'<div class="bad">{esc(rec["error"])}</div>' if rec.get("error") else "") +
                   f'</td><td>{ago(rec.get("last_seen"))}</td>'
                   f'<td><form class="inline" method="post" action="/forget"><input type="hidden" name="csrf" value="{csrf}">'
                   f'<input type="hidden" name="id" value="{esc(pid)}"><button class="ghost" title="Remove from this list">✕</button>'
                   f'</form></td></tr>')
    out.append('</table></div>')
    out.append(f'<p class="dim">Auto-approve is <b>{"on" if s["auto_approve"] else "off"}</b>. '
               f'PCs install <span class="mono">&lt;this server&gt;:{PUBLIC_REGISTRY_PORT}/&lt;edition&gt;:stable</span>.</p>')
    return page("Dashboard", "".join(out), csrf, refresh=busy)


def settings_page(csrf, flash=""):
    s = settings()
    body = f"""{f'<div class="flash">{esc(flash)}</div>' if flash else ""}
<h2>Updates</h2><div class="card"><form method="post" action="/settings">
<input type="hidden" name="csrf" value="{csrf}">
<label><input type="checkbox" name="auto_approve" {"checked" if s["auto_approve"] else ""}> Approve new releases automatically</label>
<div class="row"><div class="grow"><label>Check GitHub every (minutes)</label><input type="number" min="5" name="poll_minutes" value="{s["poll_minutes"]}"></div>
<div class="grow"><label>Approved versions to keep (for rollback)</label><input type="number" min="2" max="20" name="keep" value="{s["keep"]}"></div>
<div class="grow"><label>Flag PCs not seen for (days)</label><input type="number" min="1" name="stale_days" value="{s["stale_days"]}"></div></div>
<label>Extra names or addresses for this server's certificate (comma separated)</label>
<input type="text" name="server_names" value="{esc(", ".join(s["server_names"]))}">
<p class="dim">The certificate currently covers: <span class="mono">{esc(", ".join(cert_names()))}</span>.
PCs must use one of these to reach the server.</p>
<button>Save</button></form></div>
<h2>Connecting PCs</h2><div class="card">
<p>In <b>Afterglow Updates → Settings → Update server</b> on each PC, enter this server's address and this key:</p>
<p><span class="mono" style="font-size:15px;color:var(--text)">{esc(SEC["checkin_key"])}</span></p>
<p class="dim">The PC downloads this server's certificate the first time and shows its fingerprint. It should be:<br>
<span class="mono">{esc(ca_fingerprint())}</span></p>
<p class="dim">Certificate for other tools: <a href="/ca.crt">ca.crt</a></p>
<form method="post" action="/rotate-key"><input type="hidden" name="csrf" value="{csrf}">
<button class="ghost">Make a new key</button> <span class="dim">(PCs using the old key stop checking in until updated)</span></form></div>
<h2>Admin password</h2><div class="card"><form method="post" action="/password">
<input type="hidden" name="csrf" value="{csrf}">
<div class="row"><div class="grow"><label>Current password</label><input type="password" name="old" autocomplete="current-password"></div>
<div class="grow"><label>New password (8+ characters)</label><input type="password" name="new" autocomplete="new-password"></div></div>
<p><button>Change password</button></p></form></div>
<p class="dim">Afterglow Update Server {VERSION} · upstream {esc(UPSTREAM)}</p>"""
    return page("Settings", body, csrf)


def login_page(msg=""):
    return page("Sign in", f"""<div class="login card"><h2 style="margin-top:0">Sign in</h2>
{f'<p class="bad">{esc(msg)}</p>' if msg else ""}<form method="post" action="/login">
<label>Admin password</label><input type="password" name="password" autofocus autocomplete="current-password">
<p><button>Sign in</button></p></form></div>""")


# ------------------------------------------------------------------ HTTP
FAILED_LOGINS = {}


class TLSServer(ThreadingHTTPServer):
    """TLS handshakes happen in the per-connection thread, so a slow client can't
    hold up everyone else."""
    daemon_threads = True

    def finish_request(self, request, client_address):
        request.settimeout(60)
        try:
            tls = HTTPD_CTX.wrap_socket(request, server_side=True)
        except (ssl.SSLError, OSError):
            return
        try:
            self.RequestHandlerClass(tls, client_address, self)
        finally:
            try:
                tls.close()
            except OSError:
                pass


class Handler(BaseHTTPRequestHandler):
    timeout = 60
    server_version = "AfterglowUpdateServer/" + VERSION
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        if os.environ.get("AUS_ACCESS_LOG"):
            log(self.address_string(), fmt % args)

    # -- helpers
    def send(self, code, body, ctype="text/html; charset=utf-8", headers=None):
        data = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'")
        self.send_header("Strict-Transport-Security", "max-age=31536000")
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)

    def json(self, code, obj):
        self.send(code, json.dumps(obj), "application/json")

    def redirect(self, where, cookie=None):
        h = {"Location": where}
        if cookie is not None:
            h["Set-Cookie"] = cookie
        self.send(303, "", headers=h)

    def body(self, limit=65536):
        n = int(self.headers.get("Content-Length") or 0)
        if n > limit:
            raise ValueError("request too large")
        return self.rfile.read(n) if n else b""

    def form(self):
        return {k: v[0] for k, v in urllib.parse.parse_qs(self.body().decode(errors="replace")).items()}

    def session(self):
        for part in (self.headers.get("Cookie") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == "aus_session":
                val = unsign(v)
                if val:
                    exp, _, nonce = val.partition(":")
                    if exp.isdigit() and int(exp) > time.time() and nonce:
                        return val
        return None

    def csrf_for(self, sess):
        return hmac.new(SEC["session_key"].encode(), ("csrf:" + sess).encode(), hashlib.sha256).hexdigest()[:32]

    def same_origin(self):
        origin = self.headers.get("Origin")
        if not origin or origin == "null":
            return True   # older browsers; the CSRF token still has to match
        return urllib.parse.urlparse(origin).netloc == self.headers.get("Host", "")

    # -- routes
    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path
        if path == "/healthz":
            ok = health()
            return self.send(200 if ok else 503, "ok\n" if ok else "unhealthy\n", "text/plain")
        if path == "/ca.crt":
            return self.send(200, (CERTS / "ca.crt").read_bytes(), "application/x-pem-file",
                             {"Content-Disposition": 'attachment; filename="afterglow-update-server-ca.crt"'})
        if path == "/api/info":
            return self.json(200, api_info())
        sess = self.session()
        if path == "/login":
            return self.send(200, login_page())
        if not sess:
            return self.redirect("/login")
        csrf = self.csrf_for(sess)
        flash = unsign(urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query).get("m", [""])[0]) or ""
        if path == "/":
            return self.send(200, dashboard(csrf, flash))
        if path == "/settings":
            return self.send(200, settings_page(csrf, flash))
        return self.send(404, page("Not found", "<p>Not found.</p>", csrf))

    def do_POST(self):
        path = urllib.parse.urlparse(self.path).path
        try:
            if path == "/api/checkin":
                return self.api_checkin()
            if path == "/login":
                return self.login()
            sess = self.session()
            if not sess:
                return self.redirect("/login")
            f = self.form()
            if not self.same_origin() or not hmac.compare_digest(f.get("csrf", ""), self.csrf_for(sess)):
                return self.send(403, page("Forbidden", "<p>That form has expired. Go back and try again.</p>"))
            back = lambda where, msg: self.redirect(f"{where}?m={urllib.parse.quote(sign(msg))}")  # noqa: E731
            if path == "/logout":
                return self.redirect("/login", "aus_session=; Max-Age=0; Path=/; Secure; HttpOnly; SameSite=Strict")
            if path == "/approve":
                img, d = f.get("image", ""), f.get("digest", "")
                if img not in IMAGES or not DIGEST_RE.match(d):
                    return back("/", "Unknown release.")
                job = enqueue(img, d)
                return back("/", f"Copying {img} {job['version']} to this server. PCs get it once the copy finishes.")
            if path == "/promote":
                img, d = f.get("image", ""), f.get("digest", "")
                with LOCK:
                    known = img in IMAGES and d in {a["digest"] for a in STATE["images"][img]["approved"]}
                if not known:
                    return back("/", "Unknown version.")
                promote(img, d)
                return back("/", f"{img}: PCs now install this version (also when it's older: that's a rollback).")
            if path == "/poll":
                WAKE_POLLER.set()
                return back("/", "Checking GitHub for new releases…")
            if path == "/forget":
                with LOCK:
                    all_pcs = pcs()
                    all_pcs.pop(f.get("id", ""), None)
                    write_json(PCS_FILE, all_pcs)
                return back("/", "Removed. It reappears the next time it checks in.")
            if path == "/settings":
                return self.save_settings(f, back)
            if path == "/rotate-key":
                SEC["checkin_key"] = secrets.token_urlsafe(24)
                write_json(SECRETS / "secrets.json", SEC, mode=0o600)
                return back("/settings", "New key made. Enter it on each PC.")
            if path == "/password":
                if not check_password(f.get("old", ""), SEC["admin_password"]):
                    return back("/settings", "The current password is wrong.")
                if len(f.get("new", "")) < 8:
                    return back("/settings", "The new password needs at least 8 characters.")
                SEC["admin_password"] = hash_password(f["new"])
                write_json(SECRETS / "secrets.json", SEC, mode=0o600)
                try:
                    (SECRETS / "initial-admin-password").unlink()
                except OSError:
                    pass
                return back("/settings", "Password changed.")
            return self.send(404, "not found\n", "text/plain")
        except ValueError as e:
            return self.send(400, f"{e}\n", "text/plain")

    def login(self):
        ip = self.client_address[0]
        fails = [t for t in FAILED_LOGINS.get(ip, []) if time.time() - t < 600]
        if len(fails) >= 10:
            return self.send(429, login_page("Too many attempts. Wait a few minutes."))
        f = self.form()
        if not check_password(f.get("password", ""), SEC["admin_password"]):
            FAILED_LOGINS[ip] = fails + [time.time()]
            time.sleep(1)
            return self.send(401, login_page("Wrong password."))
        FAILED_LOGINS.pop(ip, None)
        val = f"{int(time.time()) + 12 * 3600}:{secrets.token_hex(8)}"
        return self.redirect("/", f"aus_session={sign(val)}; Max-Age=43200; Path=/; Secure; HttpOnly; SameSite=Strict")

    def save_settings(self, f, back):
        s = settings()
        try:
            s["auto_approve"] = f.get("auto_approve") == "on"
            s["poll_minutes"] = max(5, int(f.get("poll_minutes", s["poll_minutes"])))
            s["keep"] = min(20, max(2, int(f.get("keep", s["keep"]))))
            s["stale_days"] = max(1, int(f.get("stale_days", s["stale_days"])))
        except ValueError:
            return back("/settings", "Numbers only, please.")
        names = [n.strip() for n in f.get("server_names", "").split(",") if n.strip()]
        if any(not re.fullmatch(r"[A-Za-z0-9.:-]{1,253}", n) for n in names):
            return back("/settings", "Names may only contain letters, digits, dots, dashes and colons.")
        s["server_names"] = names
        write_json(SETTINGS_FILE, s)
        WAKE_POLLER.set()
        if ensure_certs():
            HTTPD_CTX.load_cert_chain(CERTS / "chain.crt", SECRETS / "server.key")
            with LOCK:
                stop_registry("public")   # the supervisor restarts it with the new certificate
        return back("/settings", "Saved.")

    def api_checkin(self):
        auth = self.headers.get("Authorization", "")
        if not hmac.compare_digest(auth.encode(), f"Bearer {SEC['checkin_key']}".encode()):
            time.sleep(0.5)
            return self.json(401, {"error": "wrong key"})
        try:
            payload = json.loads(self.body(16384) or b"{}")
            if not isinstance(payload, dict):
                raise ValueError
        except ValueError:
            return self.json(400, {"error": "bad request"})
        kind, text = checkin(payload, self.client_address[0])
        return self.json(200, {"status": kind, "text": text})


def api_info():
    """Public: what PCs need to decide where to update from. No secrets here."""
    with LOCK:
        images = {}
        for name in IMAGES:
            img = STATE["images"][name]
            a = next((x for x in img["approved"] if x["digest"] == img["stable"]), None)
            images[name] = ({"digest": a["digest"], "version": a["version"], "created": a["created"],
                             "tag": "stable"} if a else None)
    return {"server": "afterglow-update-server", "version": VERSION, "registry_port": PUBLIC_REGISTRY_PORT,
            "images": images, "ca_fingerprint": ca_fingerprint()}


def health():
    try:
        if internal("/v2/", timeout=3)[0] != 200:
            return False
        ctx = ssl.create_default_context(cafile=str(CERTS / "ca.crt"))
        ctx.check_hostname = False
        with urllib.request.urlopen(f"https://127.0.0.1:{REGISTRY_PORT}/v2/", context=ctx, timeout=3) as r:
            return r.status == 200
    except (OSError, urllib.error.URLError):
        return False


HTTPD_CTX = None


def healthcheck_cli():
    """`server.py --healthcheck` for the container HEALTHCHECK."""
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    try:
        with urllib.request.urlopen(f"https://127.0.0.1:{WEB_PORT}/healthz", context=ctx, timeout=8) as r:
            return 0 if r.status == 200 else 1
    except (OSError, urllib.error.URLError):
        return 1


def main():
    global STATE, SEC, HTTPD_CTX
    if "--healthcheck" in sys.argv:
        sys.exit(healthcheck_cli())
    DATA.mkdir(parents=True, exist_ok=True)
    REG_ROOT.mkdir(parents=True, exist_ok=True)
    SEC = first_run_secrets()
    ensure_certs()
    STATE = load_state()
    with LOCK:     # a copy interrupted by a restart starts again
        for j in STATE["jobs"]:
            if j["state"] == "running":
                j["state"] = "queued"
        save_state()

    for kind in ("internal", "public"):
        start_registry(kind)
    if not wait_internal(60):
        log("internal registry didn't start")
        sys.exit(1)

    def shutdown(*_):
        for kind in list(REG_PROCS):
            stop_registry(kind)
        os._exit(0)
    signal.signal(signal.SIGTERM, shutdown)
    signal.signal(signal.SIGINT, shutdown)

    for target in (supervise_registries, poller, worker):
        threading.Thread(target=target, daemon=True).start()

    HTTPD_CTX = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    HTTPD_CTX.minimum_version = ssl.TLSVersion.TLSv1_2
    HTTPD_CTX.load_cert_chain(CERTS / "chain.crt", SECRETS / "server.key")
    httpd = TLSServer((BIND, WEB_PORT), Handler)
    log(f"Afterglow Update Server {VERSION}: web https://*:{WEB_PORT}  registry https://*:{REGISTRY_PORT}  "
        f"upstream {UPSTREAM} ({', '.join(IMAGES)})")
    log("CA fingerprint (SHA-256):", ca_fingerprint())
    httpd.serve_forever()


if __name__ == "__main__":
    main()
