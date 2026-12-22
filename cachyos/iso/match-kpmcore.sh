#!/usr/bin/bash
# CachyOS's installer is built against one version of KDE's partition library (kpmcore), and
# stops working for a while each time Arch moves to the next. This finds the newest kpmcore
# that fits, and puts it in a small repository at FOLDER when it isn't the current one:
#   match-kpmcore.sh FOLDER
set -euo pipefail
mkdir -p "$1"; cd "$1"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
pacman -Swdd --noconfirm --cachedir "$tmp" cachyos-calamares kpmcore >/dev/null
mkdir "$tmp/calamares"; bsdtar -xf "$tmp"/cachyos-calamares-*.pkg.tar.zst -C "$tmp/calamares" usr
command -v readelf >/dev/null || { echo "match-kpmcore: binutils is missing"; exit 1; }
need="$({ find "$tmp/calamares/usr" -type f \( -name '*.so*' -o -name calamares \) -exec readelf -d {} + 2>/dev/null || true; } \
    | { grep -o 'libkpmcore\.so\.[0-9]*' || true; } | sort -Vu | tail -1)"
[ -n "$need" ] || { echo "match-kpmcore: can't tell which kpmcore the installer uses"; exit 1; }
has() { [ "$(bsdtar -tf "$1" | grep -c "usr/lib/$need\$")" -gt 0 ]; }
if has "$tmp"/kpmcore-*.pkg.tar.zst; then echo "kpmcore fits the installer ($need)"; exit 0; fi

archive=https://archive.archlinux.org/packages/k/kpmcore
for file in $(curl -fsSL --retry 3 "$archive/" | grep -o 'kpmcore-[0-9][^"<>]*x86_64\.pkg\.tar\.zst' | sort -Vru | head -12); do
    curl -fsSL --retry 3 -o "$tmp/$file" "$archive/$file"
    if has "$tmp/$file"; then
        curl -fsSL --retry 3 -o "$tmp/$file.sig" "$archive/$file.sig"
        pacman-key --verify "$tmp/$file.sig" "$tmp/$file"
        mv "$tmp/$file" .; repo-add -q matched.db.tar.gz "$file"
        echo "The installer needs $need: using $file"; exit 0
    fi
done
echo "No kpmcore with $need found"; exit 1
