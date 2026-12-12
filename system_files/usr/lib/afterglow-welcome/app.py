#!/usr/bin/python3
"""Afterglow Welcome: a short first-login tour.

Restore from an Afterglow Backup (when a backup drive is plugged in it's offered
straight away), pick an accent colour, get the screen's best refresh rate and adaptive
sync in one click, open Steam to sign in, add your Proxmox servers (and set up
SSH key login for them), then a few tips. Opens once, at the first login; it's also
in the Start menu as "Afterglow Welcome".
"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
from PyQt6.QtGui import QGuiApplication, QIcon
from PyQt6.QtQml import QQmlApplicationEngine

CONFIG = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
SERVERS = CONFIG / "afterglow" / "servers.json"
DONE = CONFIG / "afterglow" / "welcome-done"
HOST_RE = re.compile(r"^[A-Za-z0-9.\-]+$")
MAC_RE = re.compile(r"^([0-9A-Fa-f]{2}[:\-]){5}[0-9A-Fa-f]{2}$")
BACKUP_LIB = "/usr/lib/afterglow-backup"
NAME_RE = re.compile(r"^[^\"\\]{1,40}$")
COLOUR_RE = re.compile(r"^#[0-9a-fA-F]{6}$")
QS = "/usr/libexec/afterglow-quicksettings"


def load_servers():
    try:
        data = json.loads(SERVERS.read_text())
        return data if isinstance(data.get("servers"), list) else {"servers": []}
    except (OSError, ValueError, AttributeError):
        return {"servers": []}



def release_codename():
    """The release codename (e.g. "Byzantium"), shown under the Afterglow name."""
    try:
        import json
        with open("/usr/share/afterglow/image-info.json") as f:
            return str(json.load(f).get("codename", ""))
    except (OSError, ValueError):
        return ""

def qs_json(*args, timeout=20):
    try:
        out = subprocess.run([QS, *args], capture_output=True, text=True, timeout=timeout).stdout
        return json.loads(out)
    except (OSError, subprocess.TimeoutExpired, ValueError):
        return None


def found_backups():
    """Afterglow backups on the drives that are plugged in, newest first."""
    try:
        if BACKUP_LIB not in sys.path:
            sys.path.insert(0, BACKUP_LIB)
        import core as backup
        found = [dict(b, drive=d["name"]) for d in backup.drives() for b in d["backups"]]
    except Exception:          # Welcome must open even if Backup has a problem
        return []
    return sorted(found, key=lambda b: -b.get("time", 0))


class Backend(QObject):
    changed = pyqtSignal()

    def __init__(self):
        super().__init__()
        self._data = load_servers()
        self._message = ""
        self._backups = found_backups()
        self._screens = qs_json("best-screens") or []
        self._undo = []           # settings that put the screens back, while "Keep?" is asked
        self._screen_message = ""

    # --- restore from Afterglow Backup
    @pyqtProperty("QVariantList", notify=changed)
    def backups(self):
        return self._backups

    @pyqtSlot()
    def lookForBackups(self):
        self._backups = found_backups()
        self.changed.emit()

    @pyqtSlot(str)
    def restoreFrom(self, path):
        """Open Afterglow Backup's Restore page on this backup (or to look for one)."""
        cmd = ["afterglow-backup", "--restore"] + ([path] if path else [])
        subprocess.Popen(cmd, start_new_session=True)

    # --- your screen: best refresh rate and adaptive sync
    @pyqtProperty("QVariantList", notify=changed)
    def screens(self):
        return self._screens

    @pyqtProperty(str, notify=changed)
    def screenMessage(self):
        return self._screen_message

    @pyqtProperty(bool, notify=changed)
    def screensPending(self):
        return bool(self._undo)

    def _screen_set(self, settings):
        if not settings:
            return True
        r = qs_json("screen-set", *settings, timeout=30) or {}
        return bool(r.get("ok"))

    @pyqtSlot(result=bool)
    def useBestScreens(self):
        """Apply every screen's best settings; QML then asks "Keep?" and calls
        keepScreens() or undoScreens() (also done by itself after 15 seconds)."""
        apply = [a for s in self._screens for a in s["apply"]]
        revert = [r for s in self._screens for r in s["revert"]]
        ok = self._screen_set(apply)
        self._undo = revert if ok else []
        self._screen_message = "" if ok else \
            "That didn't work on this screen. You can try again in Settings › Display."
        if not ok:
            self._screen_set(revert)
        self.changed.emit()
        return ok

    @pyqtSlot()
    def keepScreens(self):
        self._undo = []
        self._screens = qs_json("best-screens") or self._screens
        self._screen_message = "Done. Your screen is set up for games."
        self.changed.emit()

    @pyqtSlot()
    def undoScreens(self):
        undo, self._undo = self._undo, []
        self._screen_set(undo)
        self._screen_message = "Put back as it was."
        self.changed.emit()

    @pyqtSlot()
    def openDisplaySettings(self):
        subprocess.Popen(["afterglow-settings", "display"], start_new_session=True)

    @pyqtProperty(str, constant=True)
    def userName(self):
        import pwd
        full = pwd.getpwuid(os.getuid()).pw_gecos.split(",")[0].strip()
        return full.split()[0] if full else os.environ.get("USER", "")

    @pyqtProperty("QVariantList", notify=changed)
    def nodes(self):
        return [s for s in self._data["servers"] if s.get("type") != "service"]

    @pyqtProperty(str, notify=changed)
    def message(self):
        return self._message

    @pyqtProperty(bool, constant=True)
    def hasKey(self):
        return (Path.home() / ".ssh/id_ed25519.pub").exists() or (Path.home() / ".ssh/id_rsa.pub").exists()

    def _say(self, text):
        self._message = text
        self.changed.emit()

    @pyqtSlot(str)
    def setAccent(self, colour):
        if COLOUR_RE.match(colour):
            subprocess.Popen(["plasma-apply-colorscheme", "--accent-color", colour])

    @pyqtSlot()
    def openSteam(self):
        subprocess.Popen(["steam"], start_new_session=True)

    @pyqtSlot(str, str, str)
    def addNode(self, name, host, mac):
        name, host, mac = name.strip(), host.strip(), mac.strip()
        if not HOST_RE.match(host):
            return self._say("That address doesn't look right (e.g. 192.168.1.10).")
        if mac and not MAC_RE.match(mac):
            return self._say("That MAC address doesn't look right (e.g. aa:bb:cc:dd:ee:ff). Leave it empty if unsure.")
        if name and not NAME_RE.match(name):
            return self._say("Please use a shorter name without quotes.")
        if any(s.get("host") == host for s in self._data["servers"]):
            return self._say(f"{host} is already in your list.")
        entry = {"name": name or host, "host": host, "role": "Proxmox node", "sshUser": "root"}
        if mac:
            entry["mac"] = mac.lower().replace("-", ":")
        self._data["servers"].append(entry)
        self._save()
        self._say(f"Added {entry['name']}. Set up key login below so Shut down and service discovery work.")

    @pyqtSlot(str)
    def removeNode(self, host):
        self._data["servers"] = [s for s in self._data["servers"] if s.get("host") != host]
        self._save()
        self._say("")

    def _save(self):
        SERVERS.parent.mkdir(parents=True, exist_ok=True)
        SERVERS.write_text(json.dumps(self._data, indent=4) + "\n")
        self.changed.emit()

    @pyqtSlot(str)
    def setupKey(self, host):
        """Make an SSH key if there isn't one, then copy it to the node in a terminal
        (it asks for the node's root password once)."""
        if not HOST_RE.match(host):
            return
        key = Path.home() / ".ssh/id_ed25519"
        script = ""
        if not key.exists() and not (Path.home() / ".ssh/id_rsa").exists():
            script += f"ssh-keygen -t ed25519 -N '' -f '{key}' -q && "
        script += (f"echo 'Enter the root password for {host} (only needed this once):' && "
                   f"ssh-copy-id -o StrictHostKeyChecking=accept-new root@{host}; "
                   "echo; read -rp 'Press Enter to close…'")
        subprocess.Popen(["konsole", "--hide-menubar", "-e", "bash", "-c", script], start_new_session=True)

    @pyqtSlot()
    def finish(self):
        if self._undo:               # closed while "Keep these settings?" was showing
            self.undoScreens()
        DONE.parent.mkdir(parents=True, exist_ok=True)
        DONE.touch()
        QGuiApplication.quit()


def main():
    if "--first-login" in sys.argv and DONE.exists():
        return 0
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Afterglow Welcome")
    app.setDesktopFileName("org.afterglow.Welcome")
    app.setWindowIcon(QIcon.fromTheme("afterglow-logo"))
    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.rootContext().setContextProperty("codename", release_codename())
    engine.load(QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "main.qml")))
    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
