#!/usr/bin/python3
"""Afterglow Updates.

    afterglow-updates            open the window
    afterglow-updates --check    background check (run hourly by a user timer); notifies
                                 when updates are waiting, as often as the user chose
"""
import json
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import core  # noqa: E402

LOG = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "afterglow" / "updates.log"


# ---------------------------------------------------------------- background check
def background_check(force=False):
    conf = core.load()
    # Checks run even with notifications off: the taskbar icon still shows what's waiting.
    recent = time.time() - conf["last_check"] < core.FREQUENCIES[conf["frequency"]]
    if recent and not force and not core.state_outdated():
        return 0
    result = core.check_all(conf["seen_deployment"])
    conf["last_check"] = result["time"]
    text = core.summary(result)
    # Same updates as last time: don't nag again.
    key = f'{result["os"]}|{result["staged"]}|{result["going_back"]}|' + \
        ",".join(sorted(a["id"] + a["version"] for a in result["apps"]))
    card = result["whats_new"]
    note = None
    if text and key != conf["last_notified"] and conf["notify"]:
        conf["last_notified"] = key
        title = "Restart to finish updating" if core.needs_restart(result) else "Updates available"
        note = (title, text, "View updates")
    elif card and card["key"] != conf["whats_new_notified"] and conf["notify"]:
        # Once per update: the first check after restarting into a new version.
        conf["whats_new_notified"] = card["key"]
        if card["rolled_back"]:
            note = (f"Back on Afterglow OS {card['version']}",
                    f"This PC went back from {card['from']}.", "Details")
        else:
            note = (f"Updated to Afterglow OS {card['version']}",
                    "See what changed, or go back to the version before if something isn't right.",
                    "What's new")
    if not text:
        conf["last_notified"] = ""
    core.save(conf)
    if note:
        title, body, action = note
        p = subprocess.run(
            ["notify-send", "--app-name=Afterglow Updates", "--icon=afterglow-updates",
             f"--action=open={action}", "--wait", "--expire-time=0", title, body],
            capture_output=True, text=True)
        if p.stdout.strip() == "open":
            subprocess.Popen(["afterglow-updates"], start_new_session=True)
    return 0


def release_codename():
    """The release codename (e.g. "Byzantium"), shown under the Afterglow name."""
    try:
        import json
        with open("/usr/share/afterglow/image-info.json") as f:
            return str(json.load(f).get("codename", ""))
    except (OSError, ValueError):
        return ""


# ---------------------------------------------------------------- window
def window():
    from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
    from PyQt6 import QtQuick  # noqa: F401  (so the root object comes back as a QQuickWindow)
    from PyQt6.QtGui import QGuiApplication, QIcon, QWindow
    from PyQt6.QtQml import QQmlApplicationEngine

    class Backend(QObject):
        changed = pyqtSignal()
        _done = pyqtSignal(object)      # results from worker threads -> main thread

        def __init__(self):
            super().__init__()
            self._conf = core.load()
            self._busy = False
            self._phase = ""             # "checking" | "updating" | ""
            self._result = {"current": core.current_version(), "os": "", "staged": "",
                            "going_back": "", "rollback": "", "whats_new": None,
                            "apps": [], "end_of_life": [], "error": "", "time": self._conf["last_check"]}
            self._failed = ""            # what an update or rollback couldn't finish
            self._checked = False
            self._auto = core.auto_download_enabled()
            self._server = core.updateserver.status()
            self._serverMsg = ""
            self._offer = None
            self._done.connect(self._finish)

        # --- properties for QML
        @pyqtProperty(bool, constant=True)
        def packaged(self): return core.packaged is not None
        @pyqtProperty(bool, notify=changed)
        def busy(self): return self._busy
        @pyqtProperty(str, notify=changed)
        def phase(self): return self._phase
        @pyqtProperty(bool, notify=changed)
        def checked(self): return self._checked
        @pyqtProperty(str, notify=changed)
        def currentVersion(self): return self._result["current"]
        @pyqtProperty(str, notify=changed)
        def osUpdate(self): return self._result["os"]
        @pyqtProperty(str, notify=changed)
        def staged(self): return self._result["staged"]
        @pyqtProperty(str, notify=changed)
        def goingBack(self): return self._result["going_back"]
        @pyqtProperty(str, notify=changed)
        def rollbackTarget(self): return self._result["rollback"]
        @pyqtProperty("QVariantMap", notify=changed)
        def whatsNew(self): return self._result["whats_new"] or {}
        @pyqtProperty("QVariantMap", notify=changed)
        def offer(self): return self._offer or {}
        @pyqtProperty(bool, notify=changed)
        def needsRestart(self): return core.needs_restart(self._result)
        @pyqtProperty("QVariantList", notify=changed)
        def apps(self): return self._result["apps"]
        @pyqtProperty("QVariantList", notify=changed)
        def endOfLife(self): return self._result.get("end_of_life", [])
        @pyqtProperty(str, notify=changed)
        def error(self): return self._result["error"]
        @pyqtProperty(str, notify=changed)
        def summary(self): return core.summary(self._result)
        @pyqtProperty(str, notify=changed)
        def lastChecked(self):
            t = self._result["time"]
            return time.strftime("%-d %b, %H:%M", time.localtime(t)) if t else "never"
        @pyqtProperty(str, notify=changed)
        def failed(self): return self._failed
        @pyqtProperty(bool, notify=changed)
        def notify(self): return self._conf["notify"]
        @pyqtProperty(str, notify=changed)
        def frequency(self): return self._conf["frequency"]
        @pyqtProperty(bool, notify=changed)
        def autoDownload(self): return self._auto
        @pyqtProperty(str, notify=changed)
        def serverAddress(self): return self._server["server"]
        @pyqtProperty(str, notify=changed)
        def serverStatus(self):
            return self._serverMsg or self._server["text"] or ("Not set: updates come straight from GitHub."
                                                              if not self._server["server"] else "")

        # --- actions
        def _start(self, phase, fn):
            if self._busy:
                return
            self._busy, self._phase = True, phase
            self.changed.emit()
            threading.Thread(target=lambda: self._done.emit(fn()), daemon=True).start()

        def _finish(self, result):
            self._busy, self._phase = False, ""
            if isinstance(result, dict):
                self._result = result
                self._checked = True
                self._conf["last_check"] = result["time"]
                core.save(self._conf)
            self.changed.emit()

        def _stream(self, cmd):
            """Run a step, keeping its output in ~/.cache/afterglow/updates.log (for
            troubleshooting; the window doesn't show it). True if it worked."""
            try:
                LOG.parent.mkdir(parents=True, exist_ok=True)
                big = LOG.exists() and LOG.stat().st_size > 512 * 1024    # start over now and then
                with open(LOG, "w" if big else "a") as log:
                    log.write(time.strftime("\n[%Y-%m-%d %H:%M:%S] $ ") + " ".join(cmd) + "\n")
                    log.flush()
                    return subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT).returncode == 0
            except OSError:
                return False

        def _check(self):
            self._offer = core.check_offer(self._conf["offer_dismissed"])
            return core.check_all(self._conf["seen_deployment"], packages=True)

        @pyqtSlot()
        def check(self):
            self._failed = ""
            self._start("checking", self._check)

        @pyqtSlot()
        def updateAll(self):
            def work():
                failed = []
                upgrade = core.packaged.UPDATE if core.packaged else ["rpm-ostree", "upgrade"]
                if self._result["os"] and not self._stream(upgrade):
                    failed.append("the system update")
                ok = True
                if any(a["scope"] == "system" for a in self._result["apps"]):
                    ok &= self._stream(["flatpak", "update", "--system", "-y", "--noninteractive"])
                if any(a["scope"] == "user" for a in self._result["apps"]):
                    ok &= self._stream(["flatpak", "update", "--user", "-y", "--noninteractive"])
                if not ok:
                    failed.append("app updates")
                self._failed = "Couldn't finish " + " or ".join(failed) if failed else ""
                return self._check()
            self._failed = ""
            self._start("updating", work)

        @pyqtSlot()
        def rollback(self):
            """Boot the version kept from before the last update (or, after a rollback,
            the newer one again) on the next restart. rpm-ostree asks for the password."""
            if core.packaged:
                core.packaged.open_restore()
                return
            def work():
                if not self._stream(["rpm-ostree", "rollback"]):
                    self._failed = "Couldn't get the other version ready"
                return self._check()
            self._failed = ""
            self._start("rollback", work)

        @pyqtSlot()
        def dismissWhatsNew(self):
            card = self._result["whats_new"]
            if card:
                self._conf["seen_deployment"] = self._conf["whats_new_notified"] = card["key"]
                core.save(self._conf)
                self._result["whats_new"] = None
                self.changed.emit()

        @pyqtSlot()
        def dismissOffer(self):
            if self._offer:
                self._conf["offer_dismissed"] = self._offer["id"]
                core.save(self._conf)
                self._offer = None
                self.changed.emit()

        @pyqtSlot()
        def openBackup(self):
            subprocess.Popen(["afterglow-backup"], start_new_session=True)

        @pyqtSlot()
        def restart(self):
            subprocess.Popen(["systemctl", "reboot"])

        @pyqtSlot(bool)
        def setNotify(self, on):
            self._conf["notify"] = bool(on)
            core.save(self._conf)
            self.changed.emit()

        @pyqtSlot(str)
        def setFrequency(self, key):
            if key in core.FREQUENCIES:
                self._conf["frequency"] = key
                core.save(self._conf)
                self.changed.emit()

        @pyqtSlot(bool)
        def setAutoDownload(self, on):
            def work():
                core.run(["pkexec", "/usr/libexec/afterglow-updates-admin", "auto-download", "on" if on else "off"])
                self._auto = core.auto_download_enabled()
                return None
            self._start("settings", work)

        @pyqtSlot(str, str)
        def setServer(self, address, key):
            """Empty address: stop using an update server. Needs admin rights (pkexec)."""
            def work():
                if address.strip():
                    cmd = ["pkexec", "/usr/libexec/afterglow-updates-admin", "update-server", "set", address.strip()]
                else:
                    cmd = ["pkexec", "/usr/libexec/afterglow-updates-admin", "update-server", "clear"]
                try:
                    p = subprocess.run(cmd, input=key.strip() + "\n", capture_output=True, text=True, timeout=600)
                    reply = json.loads(p.stdout.strip().splitlines()[-1]) if p.stdout.strip() else {}
                except (OSError, ValueError, subprocess.TimeoutExpired) as e:
                    reply = {"error": str(e)}
                self._server = core.updateserver.status()
                if reply.get("error"):
                    self._serverMsg = "Couldn't set the update server: " + reply["error"]
                elif reply.get("fingerprint"):
                    self._serverMsg = (f'{reply.get("text", "")} Server certificate: {reply["fingerprint"]}'
                                       + (f' (check-in: {reply["checkin_error"]})' if reply.get("checkin_error") else ""))
                else:
                    self._serverMsg = reply.get("text", "") or (p.stderr.strip().splitlines() or [""])[-1]
                return None
            self._start("settings", work)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    app = QGuiApplication(sys.argv)

    # One window only: if Afterglow Updates is already open, bring that window forward
    # instead (two windows could both start an update).
    from PyQt6.QtNetwork import QLocalServer, QLocalSocket
    name = f"afterglow-updates-{os.getuid()}"
    other = QLocalSocket()
    other.connectToServer(name)
    if other.waitForConnected(500):
        # Pass on the launcher's activation token so Plasma lets the window come forward.
        other.write((os.environ.get("XDG_ACTIVATION_TOKEN", "") + "\n").encode())
        other.waitForBytesWritten(500)
        other.disconnectFromServer()
        return 0
    QLocalServer.removeServer(name)          # left over from a window that crashed
    server = QLocalServer()
    server.setSocketOptions(QLocalServer.SocketOption.UserAccessOption)
    server.listen(name)

    app.setApplicationName("Afterglow Updates")
    app.setDesktopFileName("org.afterglow.Updates")
    app.setWindowIcon(QIcon.fromTheme("afterglow-updates"))
    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.rootContext().setContextProperty("codename", release_codename())
    engine.load(QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "main.qml")))
    if not engine.rootObjects():
        return 1
    win = engine.rootObjects()[0]

    def bring_forward():
        sock = server.nextPendingConnection()
        if not sock:
            return
        def read():
            token = bytes(sock.readAll()).decode(errors="ignore").strip()
            if token:
                os.environ["XDG_ACTIVATION_TOKEN"] = token   # Qt uses it on the next requestActivate
            win.show()
            if win.visibility() == QWindow.Visibility.Minimized:
                win.showNormal()
            win.raise_()
            win.requestActivate()
            sock.deleteLater()
        sock.readyRead.connect(read)
        sock.disconnected.connect(lambda: sock.bytesAvailable() and read())

    server.newConnection.connect(bring_forward)
    backend.check()
    return app.exec()


if __name__ == "__main__":
    if "--check" in sys.argv:
        sys.exit(background_check(force="--force" in sys.argv))
    sys.exit(window())
