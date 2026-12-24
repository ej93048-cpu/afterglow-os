#!/usr/bin/bash
# CachyOS's installer also stops working each time Arch moves to the next Boost, until CachyOS
# builds it again. This puts the Boost libraries it was built with in FOLDER when the current
# package no longer has them. Their names hold the full version, so both fit side by side:
#   match-boost.sh FOLDER
set -euo pipefail
mkdir -p "$1"; to="$(cd "$1" && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
command -v readelf >/dev/null || { echo "match-boost: binutils is missing"; exit 1; }
pacman -Swdd --noconfirm --cachedir "$tmp" cachyos-calamares boost-libs >/dev/null
mkdir "$tmp/calamares" "$tmp/now" "$tmp/old"
bsdtar -xf "$tmp"/cachyos-calamares-*.pkg.tar.zst -C "$tmp/calamares" usr
bsdtar -xf "$tmp"/boost-libs-*.pkg.tar.zst -C "$tmp/now" usr/lib
# The Boost libraries that the files in a folder ask for.
needs() { { find "$1" -type f \( -name '*.so*' -o -name calamares \) -exec readelf -d {} + 2>/dev/null || true; } \
    | { grep NEEDED || true; } | { grep -o 'libboost_[a-z0-9_]*\.so\.[0-9.]*' || true; } | sort -u; }
missing() { needs "$1" | while read -r lib; do [ -e "$tmp/now/usr/lib/$lib" ] || [ -e "$tmp/old/$lib" ] || echo "$lib"; done; }
[ -n "$(needs "$tmp/calamares")" ] || { echo "The installer doesn't use Boost"; exit 0; }
want="$(missing "$tmp/calamares")"
[ -n "$want" ] || { echo "Boost fits the installer"; exit 0; }

file="$(bsdtar -xOf "$tmp"/cachyos-calamares-*.pkg.tar.zst .BUILDINFO | sed -n 's/^installed = \(boost-libs-[0-9].*-x86_64\)$/\1.pkg.tar.zst/p')"
[ -n "$file" ] || { echo "match-boost: can't tell which Boost the installer was built with"; exit 1; }
mkdir "$tmp/got"
for part in "$file" "$file.sig"; do
    curl -fsSL --retry 3 -o "$tmp/got/$part" "https://archive.archlinux.org/packages/b/boost-libs/$part"
done
pacman-key --verify "$tmp/got/$file.sig" "$tmp/got/$file"
while [ -n "$want" ]; do            # and what those libraries ask for themselves
    for lib in $want; do bsdtar -xOf "$tmp/got/$file" "usr/lib/$lib" > "$tmp/old/$lib"; done
    want="$(missing "$tmp/old")"
done
install -m755 "$tmp"/old/* "$to/"
echo "The installer needs an older Boost: added $(cd "$tmp/old" && echo *) from $file"
