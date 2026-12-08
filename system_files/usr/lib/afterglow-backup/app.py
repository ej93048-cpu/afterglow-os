#!/usr/bin/python3
"""Afterglow Backup.

    afterglow-backup                 open the window
    afterglow-backup --restore [AT]  open it on the Restore page (AT: a drive folder or
                                     user@server:/path to look in; Afterglow Welcome uses this)
    afterglow-backup --now           back up now, without a window
    afterglow-backup --scheduled     what the hourly user timer runs: backs up when due
"""
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import core  # noqa: E402


def window(restore_at=None):
    from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
    from PyQt6.QtGui import QGuiApplication, QIcon
    from PyQt6.QtNetwork import QLocalServer, QLocalSocket
    from PyQt6.QtQml import QQmlApplicationEngine

    name = f"afterglow-backup-{os.getuid()}"
    sock = QLocalSocket()
    sock.connectToServer(name)
    if sock.waitForConnected(300):
        sock.write(os.environ.get("XDG_ACTIVATION_TOKEN", "").encode() or b"-")
        sock.waitForBytesWritten(300)
        return 0

    class Backend(QObject):
        changed = pyqtSignal()
        _progress = pyqtSignal(str)
        _done = pyqtSignal(object, object)

        def __init__(self):
            super().__init__()
            self._conf = core.load()
            self._drives = core.drives()
            self._busy = ""                    # "backup", "find" or "restore"
            self._status = ""
            self._message, self._ok = "", True
            self._found, self._findError = [], ""
            self._restored = False
            self._source = restore_at or ""
            self._progress.connect(self._set_status)
            self._done.connect(lambda cb, r: cb(r))
            if restore_at:
                self.findBackups(restore_at)

        def _bg(self, kind, fn, cb):
            if self._busy:
                return
            self._busy, self._message = kind, ""
            self.changed.emit()
            threading.Thread(target=lambda: self._done.emit(cb, fn()), daemon=True).start()

        def _set_status(self, text):
            self._status = text
            self.changed.emit()

        # --- settings
        @pyqtProperty(str, notify=changed)
        def destination(self): return self._conf["destination"]
        @pyqtProperty(str, notify=changed)
        def destinationProblem(self):
            d = core.Destination(self._conf["destination"])
            p = d.problem()
            if p or not d.text:
                return p
            return "" if d.available() else "The drive isn't plugged in. The backup runs when it is."
        @pyqtProperty(bool, notify=changed)
        def remote(self): return core.Destination(self._conf["destination"]).remote
        @pyqtProperty(str, notify=changed)
        def schedule(self): return self._conf["schedule"]
        @pyqtProperty("QVariantMap", notify=changed)
        def sections(self): return {s: self._conf[s] for s in core.SECTIONS}
        @pyqtProperty("QVariantList", notify=changed)
        def folders(self):
            return [{"name": f, "on": f in self._conf["folders"]} for f in core.FOLDERS]
        @pyqtProperty("QVariantList", notify=changed)
        def drives(self): return self._drives
        @pyqtProperty(str, notify=changed)
        def lastText(self):
            c = self._conf
            if not c["last_ok"] and not c["last_try"]:
                return "No backup yet"
            text = f"Last backup: {core.when(c['last_ok'])}"
            if c["last_try"] > c["last_ok"] and c["last_message"]:
                text += f". Last try didn't finish: {c['last_message']}"
            return text
        @pyqtProperty(bool, notify=changed)
        def lastFailed(self): return self._conf["last_try"] > self._conf["last_ok"]

        @pyqtSlot(str)
        def setDestination(self, text):
            text = text.strip()
            if text.startswith("file://"):
                text = QUrl(text).toLocalFile()
            self._conf["destination"] = text
            core.save(self._conf)
            self.changed.emit()

        @pyqtSlot(str)
        def setSchedule(self, key):
            if key in core.SCHEDULES:
                self._conf["schedule"] = key
                core.save(self._conf)
                self.changed.emit()

        @pyqtSlot(str, bool)
        def setSection(self, key, on):
            if key in core.SECTIONS:
                self._conf[key] = bool(on)
                core.save(self._conf)
                self.changed.emit()

        @pyqtSlot(str, bool)
        def setFolder(self, folder, on):
            fs = [f for f in self._conf["folders"] if f != folder]
            if on and folder in core.FOLDERS:
                fs.append(folder)
            self._conf["folders"] = [f for f in core.FOLDERS if f in fs]
            core.save(self._conf)
            self.changed.emit()

        @pyqtSlot()
        def refreshDrives(self):
            self._drives = core.drives()
            self.changed.emit()

        # --- backing up
        @pyqtProperty(str, notify=changed)
        def busy(self): return self._busy
        @pyqtProperty(str, notify=changed)
        def status(self): return self._status
        @pyqtProperty(str, notify=changed)
        def message(self): return self._message
        @pyqtProperty(bool, notify=changed)
        def ok(self): return self._ok

        @pyqtSlot()
        def backUpNow(self):
            conf = dict(self._conf)
            self._bg("backup", lambda: (core.backup(conf, progress=self._progress.emit), time.time()),
                     self._backed_up)

        def _backed_up(self, result):
            (ok, message), now = result
            self._conf = core.load()
            self._conf["last_try"] = int(now)
            self._conf["last_message"] = message
            if ok:
                self._conf["last_ok"] = int(now)
            core.save(self._conf)
            self._busy, self._status = "", ""
            self._ok, self._message = ok, message
            self.changed.emit()

        @pyqtSlot()
        def setupKey(self):
            d = core.Destination(self._conf["destination"] or self._source)
            if d.remote:
                subprocess.Popen(["konsole", "--hide-menubar", "-e", "bash", "-c", core.setup_key_command(d)],
                                 start_new_session=True)

        @pyqtSlot()
        def openBackup(self):
            d = core.Destination(self._conf["destination"])
            if not d.remote:
                target = Path(d.path) / core.DIRNAME
                subprocess.Popen(["xdg-open", str(target if target.is_dir() else d.path)], start_new_session=True)

        # --- restoring
        @pyqtProperty(str, notify=changed)
        def source(self): return self._source
        @pyqtProperty("QVariantList", notify=changed)
        def found(self): return self._found
        @pyqtProperty(str, notify=changed)
        def findError(self): return self._findError
        @pyqtProperty(bool, notify=changed)
        def restored(self): return self._restored
        @pyqtProperty(bool, constant=True)
        def startOnRestore(self): return restore_at is not None

        @pyqtSlot(str)
        def findBackups(self, text):
            text = text.strip()
            if text.startswith("file://"):
                text = QUrl(text).toLocalFile()
            self._source = text
            self._bg("find", lambda: core.find_backups(text), self._found_backups)

        def _found_backups(self, result):
            found, error = result
            for b in found:
                size = core.total_size(b["path"]) if not core.Destination(b["path"]).remote else 0
                b["sizeText"] = human(size) if size else ""
                b["apps"] = len(b.get("flatpaks", []))
            self._found, self._findError = found, error
            self._busy = ""
            self.changed.emit()

        @pyqtSlot(str, "QVariantList")
        def restore(self, path, sections):
            info = next((b for b in self._found if b["path"] == path), {})
            sections = [s for s in sections if s in ("files", "saves", "settings", "apps")]
            self._bg("restore", lambda: core.restore(path, sections, progress=self._progress.emit,
                                                     old_user=info.get("user")), self._restored_done)

        def _restored_done(self, result):
            ok, message = result
            self._busy, self._status = "", ""
            self._ok, self._message = ok, message
            self._restored = True
            # The restored settings may include this app's own.
            self._conf = core.load()
            self.changed.emit()

        @pyqtSlot()
        def logOut(self):
            subprocess.Popen(["qdbus-qt6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown.logout"],
                             start_new_session=True)

    def human(n):
        n = float(n)
        for unit in ("bytes", "KB", "MB", "GB", "TB"):
            if n < 1000 or unit == "TB":
                return f"{n:.1f} {unit}" if unit != "bytes" else f"{int(n)} bytes"
            n /= 1000

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Afterglow Backup")
    app.setDesktopFileName("org.afterglow.Backup")
    app.setWindowIcon(QIcon.fromTheme("afterglow-backup"))

    server = QLocalServer()
    QLocalServer.removeServer(name)
    server.listen(name)

    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.load(QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "main.qml")))
    if not engine.rootObjects():
        return 1
    win = engine.rootObjects()[0]

    def raise_window():
        conn = server.nextPendingConnection()
        conn.waitForReadyRead(300)
        token = bytes(conn.readAll()).decode().strip()
        if token and token != "-":
            os.environ["XDG_ACTIVATION_TOKEN"] = token
        win.show()
        win.raise_()
        win.requestActivate()
    server.newConnection.connect(raise_window)
    return app.exec()


def main(argv):
    if "--scheduled" in argv:
        return core.scheduled()
    if "--now" in argv:
        conf = core.load()
        ok, message = core.backup(conf, progress=print)
        conf = core.load()
        conf["last_try"] = int(time.time())
        conf["last_message"] = message
        if ok:
            conf["last_ok"] = conf["last_try"]
        core.save(conf)
        print(message)
        return 0 if ok else 1
    if "--restore" in argv:
        i = argv.index("--restore")
        at = argv[i + 1] if i + 1 < len(argv) and not argv[i + 1].startswith("-") else ""
        return window(at)
    return window()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
