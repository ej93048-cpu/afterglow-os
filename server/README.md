# Afterglow Update Server

A small server for your own network that sits between GitHub and your Afterglow PCs:

- **Local mirror.** PCs download OS updates over the LAN instead of from ghcr.io.
  GitHub Actions still builds every image; nothing is built here.
- **Approve step.** New releases wait on the server's web page until you press
  **Approve**. PCs only ever see approved versions. Optional auto-approve.
- **Rollback.** The last few approved versions stay on the server
  (Settings → *versions to keep*, default 3). **Use this version** on an older one
  makes PCs go back to it.
- **Dashboard.** Every Afterglow PC that uses the server checks in after each update
  check: name, edition, running and downloaded version, and whether it's up to date.
- **Safety net.** If the server can't be reached, PCs fall back to GitHub, so updates
  never get stuck. They come back to the server by themselves.

```
 ghcr.io/ej93048-cpu/afterglow[-nvidia]
          │  poll (skopeo list-tags / inspect)
          ▼                                   ┌──────────────── Afterglow PC ───────────────┐
 ┌──── container ────────────────────┐        │ afterglow-update-source (hourly + on check) │
 │ server.py   web page :8443 (HTTPS) │◄──────┤   picks server or GitHub, bootc switch      │
 │   approve ─► skopeo copy           │ check-│   --mutate-in-place                         │
 │   --preserve-digests               │  in   │ Afterglow Updates → check, check in         │
 │ registry (rw, 127.0.0.1:5001)      │        │ rpm-ostree upgrade ─────────────────────┐   │
 │ registry (read-only, TLS) :5000 ───┼───────►│ pulls <server>:5000/<edition>:stable ◄───┘   │
 └────────────────────────────────────┘        └─────────────────────────────────────────────┘
```

## How it works

### Server

One container, one Python process (standard library only) that also supervises two
[CNCF distribution](https://distribution.github.io/distribution/) registries on the
same storage:

| Port | What | Who |
|---|---|---|
| 8443 | Web page (admin), `/api/info`, `/api/checkin`, `/ca.crt`, `/healthz` — HTTPS | you, PCs |
| 5000 | Registry, **read-only**, HTTPS | PCs pull from here |
| 5001 | Registry, read-write, **127.0.0.1 only** inside the container | only the server itself |

**Approve** runs `skopeo copy --all --preserve-digests ghcr.io/…@sha256:… → local`,
checks the digest is unchanged, tags it with its version (e.g. `26.12.1`), moves the old
`stable` to `previous` and points `stable` at it. Because the digest is identical,
bootc and rpm-ostree see exactly the same image whether a PC pulls it from GitHub or
from the server, and switching between the two never downloads anything twice.

Versions beyond *versions to keep* are deleted and the registry is garbage-collected
(`stable` and `previous` are never removed). One Afterglow image is about 5.6 GB;
consecutive releases share most layers, so 3 versions of one edition need roughly
8–10 GB. Both editions: plan for 20 GB+.

### Security

- **Admin page:** password. Without `AUS_ADMIN_PASSWORD`, a random one is made at first
  run and printed in the log (also in `/data/secrets/initial-admin-password`, deleted
  when you change it on the Settings page). Sessions are signed cookies (12 h,
  `Secure`, `HttpOnly`, `SameSite=Strict`) and every form carries a CSRF token.
  10 wrong passwords from one address lock it out for 10 minutes.
- **Check-ins:** `Authorization: Bearer <key>`; the key is shown on the Settings page
  (**Make a new key** to change it). A check-in can only add/update a row on the
  dashboard.
- **Pushing images:** impossible from the network. The public registry is read-only;
  the writable one listens on 127.0.0.1 inside the container.
- **HTTPS:** at first run the server makes its own certificate authority
  (`/data/certs/ca.crt`, key in `/data/secrets/`) and a server certificate signed by it
  for every name/address in `AUS_SERVER_NAMES`, Settings → *extra names*, the container's
  hostname and its own addresses. Changing the names re-issues the server certificate
  from the same CA, so PCs never need to trust anything again.
- PCs trust the CA **on first use**: when you enter the server in Afterglow Updates, the
  PC downloads `/ca.crt`, checks that the server's certificate is signed by it *and*
  matches the address you typed, and shows the fingerprint. Compare it with the one on
  the server's Settings page (also printed in the log at start-up).

### PCs (client side, in the OS image)

| File | Role |
|---|---|
| `/etc/afterglow/update-server.conf` | `SERVER=`, `KEY=`, `FALLBACK_AFTER_HOURS=24` — written by Afterglow Updates |
| `/usr/lib/afterglow-updates/updateserver.py` | All the logic below (unit-tested in `tests/test_updateserver.py`) |
| `/usr/libexec/afterglow-update-source` + `.service` + `.timer` | Root: picks the update source 2 minutes after boot, hourly, before automatic downloads, and before each check in Afterglow Updates |
| `/usr/share/polkit-1/rules.d/51-afterglow-update-source.rules` | Lets the user at the PC start just that service (no password) |
| `/usr/libexec/afterglow-updates-admin update-server set\|clear` | Root half of the Settings field (via pkexec; key passed on stdin) |
| `/etc/afterglow/update-server-ca.crt`, `/etc/containers/certs.d/<server>:5000/ca.crt` | The server's CA, trusted for the registry by rpm-ostree/bootc/skopeo |

No change to `/etc/containers/policy.json` or `registries.d` is needed: Afterglow's
policy already accepts unsigned images from any registry other than the ones it lists
(the same rule that lets PCs pull the unsigned ghcr.io images today).

#### Which image does a PC track?

bootc follows exactly **one** image reference, so the PC switches that reference
instead of trying two at once. `afterglow-update-source` decides, in this order:

1. The PC was pointed at some other image by hand → **left alone**.
2. No server set → **GitHub** (`image-ref` in `/usr/share/afterglow/image-info.json`).
   This is also what fixes PCs installed from a locally built ISO (`localhost/…`).
3. Server answers `/api/info` and has an approved version for this edition →
   **`<server>:5000/<edition>:stable`**, *unless* the PC is coming back from GitHub and
   already runs something newer than the approved version: then it stays on GitHub until
   you approve a newer one (coming home never downgrades a PC).
4. Server answers but has nothing approved for this edition → **GitHub**.
5. Server doesn't answer → keep the server for `FALLBACK_AFTER_HOURS` (default 24,
   so a server reboot doesn't flip every PC), then **GitHub**. As soon as the server
   answers again, rule 3 brings the PC back.

Switching is `bootc switch --mutate-in-place --transport registry <ref>` inside a
private mount namespace with `/sysroot` remounted read-write (as `afterglow-update-source`
already did for first-boot setup), followed by `rpm-ostree reload`. It only changes where
the next update comes from; nothing is downloaded and no new deployment is made.

Consequences worth knowing:

- An admin **rollback** (using an older version on the server) is followed by PCs that are
  on the server: `rpm-ostree upgrade` installs whatever `stable` points at.
- While a PC is on GitHub (fallback) it installs GitHub's newest release, approved or not.
  That's the price of "never stuck"; set `FALLBACK_AFTER_HOURS` higher to wait longer.
- If an update was already *downloaded* (staged) from one source and the source then
  changes, the staged update still boots normally; the new source applies to the next one.

## Deploy

Build the image (on the server, from a checkout of this repository):

```bash
podman build --format docker -t localhost/afterglow-update-server:latest server/
```

(`--format docker` keeps the HEALTHCHECK; the OCI format drops it.)

### Option A: rootless podman (any Linux box or VM)

```bash
cd server
AUS_SERVER_NAMES=updates.lan,192.0.2.10 podman compose up -d --build   # your server's name/IP
podman logs afterglow-update-server | grep "admin password"
```

`AUS_SERVER_NAMES` matters with rootless podman: the container can't see the host's LAN
address, so list every name/IP that PCs will type. You can add more later on the
Settings page. Without compose:

```bash
podman volume create afterglow-update-data
podman run -d --name afterglow-update-server --restart unless-stopped \
  -p 8443:8443 -p 5000:5000 \
  -e AUS_SERVER_NAMES=updates.lan,192.0.2.10 \
  -v afterglow-update-data:/data:Z \
  localhost/afterglow-update-server:latest
```

To start it at boot as a rootless user: `loginctl enable-linger <user>` and a Quadlet
(`~/.config/containers/systemd/afterglow-update-server.container`):

```ini
[Container]
Image=localhost/afterglow-update-server:latest
ContainerName=afterglow-update-server
PublishPort=8443:8443
PublishPort=5000:5000
Environment=AUS_SERVER_NAMES=updates.lan,192.0.2.10
Volume=afterglow-update-data:/data:Z
HealthCmd=python3 /app/server.py --healthcheck

[Service]
Restart=always

[Install]
WantedBy=default.target
```

### Option B: Proxmox LXC

**B1 — LXC with podman inside (any Proxmox version).** Create a Debian 13 container
(unprivileged, *Options → Features → nesting* on, 2 cores, 1 GB RAM, a disk with
20 GB+ for images), then inside it:

```bash
apt update && apt install -y podman podman-compose git
git clone https://github.com/ej93048-cpu/afterglow-os.git && cd afterglow-os/server
AUS_SERVER_NAMES=updates.lan,192.0.2.10 podman-compose up -d --build
```

Then add the Quadlet above (as root: `/etc/containers/systemd/`) so it starts with the
container. In an LXC the container usually sees the LXC's real IP, so it lands in the
certificate automatically; still add the DNS name you'll use.

**B2 — Proxmox VE 9.1+ OCI application container.** Proxmox can create an LXC straight
from an OCI image. Build and save the image on any machine with podman:

```bash
podman build --format docker -t localhost/afterglow-update-server:latest server/
podman save --format oci-archive -o afterglow-update-server.tar localhost/afterglow-update-server:latest
```

Copy the `.tar` to the node's template storage (e.g. `/var/lib/vz/template/cache/`),
create a container from it in the web UI (*Create CT → Template*), give `/data` its own
mount point (Resources → Add → Mount point, path `/data`, 20 GB+) and set
`AUS_SERVER_NAMES` under *Options → Environment*. The server runs as PID 1 and needs no
init system. (Not tested here; B1 is the tried-and-true route.)

### First steps

1. Open `https://<server>:8443`, accept the browser warning once (or import `ca.crt`),
   and sign in with the password from the log.
2. **Settings:** change the password; check that *the certificate currently covers* lists
   the name/IP your PCs will use.
3. **Dashboard:** wait for (or press) *Check now*, then **Approve** a release for each
   edition you use. The copy takes a few minutes; the page refreshes until it's done.
4. On each PC: **Afterglow Updates → Settings → Update server**: enter the server
   address (e.g. `updates.lan`) and the key from the server's Settings page, press
   **Connect** (asks for your password), and compare the fingerprint shown with the
   server's. The PC appears on the dashboard after its next check.

From the command line on a PC instead:

```bash
echo '<key>' | sudo /usr/libexec/afterglow-updates-admin update-server set updates.lan
sudo /usr/libexec/afterglow-updates-admin update-server clear       # back to GitHub only
python3 /usr/lib/afterglow-updates/updateserver.py status
```

### Settings (environment)

| Variable | Default | |
|---|---|---|
| `AUS_SERVER_NAMES` | – | Names/IPs for the certificate (comma separated) |
| `AUS_ADMIN_PASSWORD` | random | First-run admin password only |
| `AUS_UPSTREAM` | `ghcr.io/ej93048-cpu` | Where releases come from |
| `AUS_IMAGES` | `afterglow,afterglow-nvidia` | Editions to offer |
| `AUS_WEB_PORT` / `AUS_REGISTRY_PORT` | `8443` / `5000` | Ports inside the container |
| `AUS_PUBLIC_REGISTRY_PORT` | = `AUS_REGISTRY_PORT` | Registry port PCs use, if you publish it on another host port |
| `AUS_MAX_TAGS` | `8` | Newest upstream tags shown per edition |
| `AUS_ACCESS_LOG` | – | Set to log every web request |

Auto-approve, poll interval, versions to keep, stale-PC threshold and extra certificate
names are on the Settings page (`/data/settings.json`).

### Backups and moving

Everything lives in the `/data` volume: `secrets/` (CA key, admin password hash,
check-in key), `certs/`, `registry/` (the images, can be re-downloaded), `state.json`,
`pcs.json`, `settings.json`. Keep `secrets/` and `certs/` when moving the server so PCs
keep trusting it.

## Testing

```bash
python3 -m unittest discover -s tests -v            # PC side (from the repo root)
python3 -m unittest discover -s server/tests -v     # server helpers
server/test-e2e.sh                                  # builds and runs the container, approves
                                                    # a real release, inspects it through the
                                                    # server, simulates check-ins (~6 GB download)
```
