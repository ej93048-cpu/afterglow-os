#!/usr/bin/python3
"""Afterglow Welcome: a short first-login tour.

Restore from an Afterglow Backup (when a backup drive is plugged in it's offered
straight away), pick an accent colour, open Steam to sign in, add your Proxmox servers (and set up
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
