#!/usr/bin/bash
# Build the packages and their pacman repository into OUT (used by GitHub Actions).
#   build-repo.sh OUT        run as a normal user on Arch or CachyOS
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(mkdir -p "$1" && cd "$1" && pwd)"
. "$here/edition.conf"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export PKGDEST="$out" BUILDDIR="$work/build"

(cd "$here" && makepkg -df --noconfirm)

# Fetched first, because the version becomes the package's version.
mkdir "$work/claude"
version="$(python3 -I "$here/../build_files/claude-desktop-fetch.py" amd64 "$work/claude")"
test -x "$work/claude/usr/lib/claude-desktop/claude-desktop"
(cd "$here/claude-desktop" && CLAUDE_VERSION="${version//-/.}" CLAUDE_FILES="$work/claude" makepkg -df --noconfirm)

cd "$out"
repo-add "$REPO_NAME.db.tar.gz" ./*.pkg.tar.*
# Release downloads can't be links.
for f in db files; do rm -f "$REPO_NAME.$f"; cp "$REPO_NAME.$f.tar.gz" "$REPO_NAME.$f"; rm -f "$REPO_NAME.$f.tar.gz"; done
ls -la
