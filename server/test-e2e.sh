#!/usr/bin/env bash
# End-to-end test of the Afterglow Update Server under rootless podman, on this machine:
# build, run, approve the newest real `afterglow` release from ghcr.io (~6 GB the first
# time), inspect it through the server's TLS registry exactly as a PC would (certs.d
# trust), check digests match ghcr.io, simulate PC check-ins and run the PC-side live
# tests. Nothing outside this machine is touched.
#
#   server/test-e2e.sh                 # fresh volume, removed afterwards
#   AUS_E2E_VOLUME=keep server/test-e2e.sh   # reuse a volume (skips the download next time)
#   KEEP=1 server/test-e2e.sh          # leave the container running afterwards
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(dirname "$here")"
name=aus-e2e
img=localhost/afterglow-update-server:e2e
vol="${AUS_E2E_VOLUME:-aus-e2e-$$}"
web="${AUS_E2E_WEB_PORT:-18443}"
reg="${AUS_E2E_REGISTRY_PORT:-15000}"
pw="${AUS_E2E_PASSWORD:-e2e-$(head -c 9 /dev/urandom | base64 | tr -d '/+=')}"
tmp="$(mktemp -d)"
skopeo=(podman run --rm --network host --add-host aus.e2e.test:127.0.0.1
        -v "$tmp/certs.d:/etc/containers/certs.d:ro,Z" quay.io/skopeo/stable:latest)

cleanup() {
    if [ -z "${KEEP:-}" ]; then
        podman rm -f "$name" >/dev/null 2>&1 || true
        [ -n "${AUS_E2E_VOLUME:-}" ] || podman volume rm -f "$vol" >/dev/null 2>&1 || true
    fi
    rm -rf "$tmp"
}
trap cleanup EXIT
step() { printf '\n\033[1;35m== %s\033[0m\n' "$*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

step "build"
podman build --format docker -q -t "$img" "$here" >/dev/null

step "run (rootless podman)"
podman rm -f "$name" >/dev/null 2>&1 || true
podman run -d --name "$name" -p "$web:8443" -p "$reg:5000" \
    -e AUS_SERVER_NAMES=aus.e2e.test -e AUS_ADMIN_PASSWORD="$pw" -e AUS_PUBLIC_REGISTRY_PORT="$reg" \
    -v "$vol:/data:Z" "$img" >/dev/null
for _ in $(seq 60); do curl -sfk "https://127.0.0.1:$web/healthz" >/dev/null && break; sleep 1; done
podman healthcheck run "$name" >/dev/null || fail "container not healthy"
echo "healthy"

step "sign in, wait for the first poll"
B="https://127.0.0.1:$web"; jar="$tmp/jar"
# The first-run password only applies to a new volume.
pwfile="$(podman exec "$name" cat /data/secrets/initial-admin-password 2>/dev/null || true)"
code=$(curl -sk -c "$jar" -o /dev/null -w '%{http_code}' --data-urlencode "password=$pw" "$B/login")
[ "$code" = 303 ] || [ -z "$pwfile" ] || code=$(curl -sk -c "$jar" -o /dev/null -w '%{http_code}' --data-urlencode "password=$pwfile" "$B/login")
[ "$code" = 303 ] || fail "login ($code); on a reused volume set AUS_E2E_PASSWORD"
state() { podman exec "$name" python3 -c "import json,sys;s=json.load(open('/data/state.json'));$1"; }
for _ in $(seq 120); do state 'sys.exit(0 if s["images"]["afterglow"]["upstream"] else 1)' && break; sleep 2; done
digest=$(state 'print(s["images"]["afterglow"]["upstream"][0]["digest"])')
version=$(state 'print(s["images"]["afterglow"]["upstream"][0]["version"])')
echo "newest afterglow: $version $digest"

step "approve (copy from ghcr.io, digest preserved)"
page=$(curl -sk -b "$jar" "$B/")
csrf=$(grep -o 'name="csrf" value="[0-9a-f]*"' <<<"$page" | head -1 | cut -d'"' -f4)
[ "$(curl -sk -b "$jar" -o /dev/null -w '%{http_code}' --data "image=afterglow&digest=$digest" "$B/approve")" = 403 ] \
    || fail "approve without CSRF token was accepted"
curl -sk -b "$jar" -o /dev/null --data "csrf=$csrf&image=afterglow&digest=$digest" "$B/approve"
until state 'sys.exit(0 if s["jobs"][0]["state"] in ("done","failed") else 1)'; do sleep 10; done
state 'j=s["jobs"][0]; print(j["state"]); sys.exit(0 if j["state"]=="done" else 1)' || fail "copy failed"

step "inspect through the server like a PC (certs.d trust)"
mkdir -p "$tmp/certs.d/aus.e2e.test:$reg"
curl -sk "$B/ca.crt" > "$tmp/certs.d/aus.e2e.test:$reg/ca.crt"
via=$("${skopeo[@]}" inspect --no-tags "docker://aus.e2e.test:$reg/afterglow:stable" | python3 -c 'import json,sys;print(json.load(sys.stdin)["Digest"])')
gh=$(podman run --rm quay.io/skopeo/stable:latest inspect --no-tags "docker://ghcr.io/ej93048-cpu/afterglow@$digest" | python3 -c 'import json,sys;print(json.load(sys.stdin)["Digest"])')
echo "server stable: $via"; echo "ghcr.io:       $gh"
[ "$via" = "$digest" ] && [ "$gh" = "$digest" ] || fail "digest mismatch"
"${skopeo[@]}" copy "docker://aus.e2e.test:$reg/afterglow:stable" "docker://aus.e2e.test:$reg/afterglow:evil" >/dev/null 2>&1 \
    && fail "push to the public registry worked" || echo "push refused (read-only)"

step "PC check-ins"
key=$(podman exec "$name" python3 -c 'import json;print(json.load(open("/data/secrets/secrets.json"))["checkin_key"])')
ci() { curl -sk -H "Authorization: Bearer $key" -H 'Content-Type: application/json' --data "$1" "$B/api/checkin"; echo; }
ci "{\"id\":\"$(printf 'e%.0s' {1..32})\",\"hostname\":\"e2e-desktop\",\"edition\":\"afterglow\",\"booted_version\":\"$version\",\"booted_digest\":\"$digest\",\"source\":\"server\"}" | grep -q '"ok"' || fail "up-to-date PC"
ci "{\"id\":\"$(printf 'f%.0s' {1..32})\",\"hostname\":\"e2e-laptop\",\"edition\":\"afterglow\",\"booted_version\":\"old\",\"staged_digest\":\"$digest\",\"source\":\"server\"}" | grep -q '"pending"' || fail "staged PC"
[ "$(curl -sk -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer wrong' --data '{}' "$B/api/checkin")" = 401 ] || fail "wrong key accepted"
curl -sk -b "$jar" "$B/" | grep -q e2e-laptop || fail "dashboard doesn't list the PC"
echo "check-ins shown on the dashboard"

step "PC side against this server (trust on first use, check-in, clear)"
cd "$repo"
AUS_TEST_SERVER="127.0.0.1:$web" AUS_TEST_KEY="$key" AUS_TEST_DIGEST="$digest" \
    python3 -m unittest tests.test_updateserver.LiveServerTests.test_set_checkin_clear

step "all good"
