#!/usr/bin/python3
"""Fetch Anthropic's official Claude Desktop .deb and unpack its files.

Usage: claude-desktop-fetch.py ARCH DEST
  ARCH  Debian architecture name (amd64 or arm64)
  DEST  empty directory; the package's files land under DEST/usr/...

Reads the newest claude-desktop entry from Anthropic's apt repository index,
downloads it, checks its SHA-256 against the index and unpacks its data member
with tar (which handles both the .tar.xz and .tar.zst members Anthropic has
shipped). No dpkg needed. Prints the version it unpacked.
"""
import hashlib
import subprocess
import sys
import tempfile
import time
import urllib.request

REPO = "https://downloads.claude.ai/claude-desktop/apt/stable"


def fetch(url, attempts=4, delay=15):
    # The index can list a new version a few minutes before the CDN serves it.
    for attempt in range(1, attempts + 1):
        try:
            with urllib.request.urlopen(url, timeout=120) as resp:
                return resp.read()
        except OSError as err:
            if attempt == attempts:
                raise
            print(f"claude-desktop: {url} failed ({err}), retrying in {delay} s", file=sys.stderr)
            time.sleep(delay)
            delay *= 2


def version_key(version):
    return [int(p) if p.isdigit() else p for p in version.replace("-", ".").split(".")]


def newest_entry(index):
    best = None
    for stanza in index.split("\n\n"):
        fields = {}
        for line in stanza.splitlines():
            if ":" in line and not line.startswith(" "):
                key, _, value = line.partition(":")
                fields[key] = value.strip()
        if fields.get("Package") != "claude-desktop":
            continue
        if best is None or version_key(fields["Version"]) > version_key(best["Version"]):
            best = fields
    if best is None:
        sys.exit("claude-desktop: no claude-desktop package in the repository index")
    return best


def data_member(deb):
    """Return (name, bytes) of the data.tar.* member of a .deb (an ar archive)."""
    if not deb.startswith(b"!<arch>\n"):
        sys.exit("claude-desktop: download is not a .deb")
    pos = 8
    while pos + 60 <= len(deb):
        header = deb[pos:pos + 60]
        name = header[:16].decode().strip().rstrip("/")
        size = int(header[48:58].decode().strip())
        body = deb[pos + 60:pos + 60 + size]
        if name.startswith("data.tar"):
            return name, body
        pos += 60 + size + (size % 2)
    sys.exit("claude-desktop: .deb has no data.tar member")


def main():
    arch, dest = sys.argv[1], sys.argv[2]
    index = fetch(f"{REPO}/dists/stable/main/binary-{arch}/Packages").decode()
    entry = newest_entry(index)
    deb = fetch(f"{REPO}/{entry['Filename']}")
    digest = hashlib.sha256(deb).hexdigest()
    if digest != entry["SHA256"]:
        sys.exit(f"claude-desktop: SHA-256 mismatch for {entry['Filename']}: {digest}")
    name, body = data_member(deb)
    with tempfile.NamedTemporaryFile(suffix="-" + name) as tarball:
        tarball.write(body)
        tarball.flush()
        subprocess.run(["tar", "-xpf", tarball.name, "-C", dest, "--no-same-owner"], check=True)
    print(entry["Version"])


if __name__ == "__main__":
    main()
