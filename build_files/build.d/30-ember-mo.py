#!/usr/bin/python3
"""Brand plasma-systemmonitor as "Ember" through its translation catalogs.

The app's window title, About page and dialogs take the name from
i18n("System Monitor"), so rewriting that entry in each locale's
plasma-systemmonitor.mo renames the app without patching the binary. Every
other translation is kept as is. KDE never translates US English, so an English catalog is
created as "en@ember", which /usr/bin/ember puts first for English users.
Usage: 30-ember-mo.py [locale-root]   (default /usr/share/locale)
"""
import glob, os, struct, sys

DOMAIN = "plasma-systemmonitor"
OLD, NEW = b"System Monitor", b"Ember"

def read_mo(path):
    data = open(path, "rb").read()
    magic, = struct.unpack("<I", data[:4])
    e = "<" if magic == 0x950412de else ">"
    _, n, ko, vo = struct.unpack(e + "4I", data[4:20])
    entries = {}
    for i in range(n):
        kl, kp = struct.unpack(e + "2I", data[ko + 8 * i: ko + 8 * i + 8])
        vl, vp = struct.unpack(e + "2I", data[vo + 8 * i: vo + 8 * i + 8])
        entries[data[kp:kp + kl]] = data[vp:vp + vl]
    return entries

def write_mo(path, entries):
    keys = sorted(entries)   # .mo lookup needs msgids sorted
    n = len(keys)
    ko, vo = 28, 28 + 8 * n
    pos = vo + 8 * n
    ktab, vtab, blob = [], [], b""
    for k in keys:
        ktab += [len(k), pos + len(blob)]; blob += k + b"\0"
    for k in keys:
        v = entries[k]
        vtab += [len(v), pos + len(blob)]; blob += v + b"\0"
    out = struct.pack("<7I", 0x950412de, 0, n, ko, vo, 0, 0)
    out += struct.pack(f"<{2 * n}I", *ktab) + struct.pack(f"<{2 * n}I", *vtab) + blob
    tmp = path + ".tmp"
    open(tmp, "wb").write(out)
    os.replace(tmp, path)

def msgid(key):
    return key.split(b"\x04", 1)[-1].split(b"\0", 1)[0]

root = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/locale"
paths = set(glob.glob(f"{root}/*/LC_MESSAGES/{DOMAIN}.mo"))
paths.add(f"{root}/en@ember/LC_MESSAGES/{DOMAIN}.mo")
for path in sorted(paths):
    lang = path.split("/")[-3]
    entries = read_mo(path) if os.path.exists(path) else {
        b"": b"Content-Type: text/plain; charset=UTF-8\nLanguage: en\n"}
    english = lang == "en" or lang.startswith(("en_", "en@"))
    for key in list(entries):
        mid = msgid(key)
        if mid == OLD:
            entries[key] = NEW
        elif mid == b"About " + OLD and english:
            entries[key] = b"About " + NEW
        elif english and OLD in mid and b"\0" not in key:
            entries[key] = mid.replace(OLD, NEW)
    if english:   # en@ember starts empty: give it the strings that carry the name
        entries.setdefault(OLD, NEW)
        for ctx in (b"@action", b"@menu-action"):
            entries.setdefault(ctx + b"\x04About " + OLD, b"About " + NEW)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    write_mo(path, entries)
print(f"ember-mo: branded {len(paths)} catalogs")
