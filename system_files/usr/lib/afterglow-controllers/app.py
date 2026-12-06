#!/usr/bin/python3
"""Afterglow Controllers.

    afterglow-controllers          open the window
    afterglow-controllers --json   print connected controllers and batteries (for the
                                   taskbar pill; doesn't load Qt)
"""
import json
import os
import subprocess
import sys
import threading
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import core  # noqa: E402

SEARCH_SECONDS = 25


def window():
    from PyQt6.QtCore import QObject, QTimer, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
    from PyQt6.QtGui import QGuiApplication, QIcon
    from PyQt6.QtNetwork import QLocalServer, QLocalSocket
    from PyQt6.QtQml import QQmlApplicationEngine

    # One window only: a second launch brings the first one to the front.
    name = f"afterglow-controllers-{os.getuid()}"
    sock = QLocalSocket()
    sock.connectToServer(name)
    if sock.waitForConnected(300):
        sock.write(os.environ.get("XDG_ACTIVATION_TOKEN", "").encode() or b"-")
        sock.waitForBytesWritten(300)
        return 0

    class Backend(QObject):
        changed = pyqtSignal()
        _done = pyqtSignal(object)

        def __init__(self):
            super().__init__()
            self._conf = core.load()
            self._pads = []
            self._bt = []
            self._adapter, self._powered = None, False
            self._searching = False
            self._busy = ""              # D-Bus path of the device being paired / changed
            self._message = ""
            self._done.connect(self._finish)
            self._timer = QTimer(self, interval=2000, timeout=self.refresh)
            self._timer.start()
            self._stop = QTimer(self, singleShot=True, interval=SEARCH_SECONDS * 1000, timeout=self.stopSearch)
            self.refresh()

        # --- properties for QML
        @pyqtProperty("QVariantList", notify=changed)
        def controllers(self): return self._pads
        @pyqtProperty("QVariantList", notify=changed)
        def nearby(self):
            """Bluetooth controllers that aren't connected: found by a search, or paired before."""
            return [d for d in self._bt if not d["connected"]]
        @pyqtProperty(bool, notify=changed)
        def hasBluetooth(self): return self._adapter is not None
        @pyqtProperty(bool, notify=changed)
        def bluetoothOn(self): return self._powered
        @pyqtProperty(bool, notify=changed)
        def searching(self): return self._searching
        @pyqtProperty(str, notify=changed)
        def busy(self): return self._busy
        @pyqtProperty(str, notify=changed)
        def message(self): return self._message
        @pyqtProperty("QVariantList", constant=True)
        def tips(self): return [{"brand": b, "text": t} for b, t in core.PAIRING_TIPS]
        @pyqtProperty(bool, notify=changed)
        def pill(self): return self._conf["pill"]
        @pyqtProperty(int, notify=changed)
        def low(self): return self._conf["low"]

        # --- refresh
        @pyqtSlot()
        def refresh(self):
            self._adapter, self._powered = core.adapter()
            self._bt = core.bt_devices() if self._adapter else []
            pads = core.status()["controllers"]
            paths = {d["mac"]: d["path"] for d in self._bt}
            for c in pads:
                c["path"] = paths.get(c["mac"], "") if c["mac"] else ""
            self._pads = pads
            self.changed.emit()

        # --- Bluetooth actions (in a thread: pairing can take a while)
        def _run(self, path, fn):
            if self._busy:
                return
            self._busy, self._message = path, ""
            self.changed.emit()
            threading.Thread(target=lambda: self._done.emit(fn()), daemon=True).start()

        def _finish(self, error):
            self._busy = ""
            self._message = error or ""
            self.refresh()

        @pyqtSlot()
        def turnOnBluetooth(self):
            self._run("adapter", lambda: core.set_powered(True) or "")

        @pyqtSlot()
        def search(self):
            core.discovery(True)
            self._searching, self._message = True, ""
            self._stop.start()
            self.changed.emit()

        @pyqtSlot()
        def stopSearch(self):
            core.discovery(False)
            self._searching = False
            self._stop.stop()
            self.changed.emit()

        @pyqtSlot(str)
        def pair(self, path):
            self._run(path, lambda: core.pair(path))

        @pyqtSlot(str)
        def disconnect(self, path):
            self._run(path, lambda: core.disconnect(path))

        @pyqtSlot(str)
        def forget(self, path):
            self._run(path, lambda: core.forget(path))

        @pyqtSlot()
        def openSteamControllerSettings(self):
            subprocess.Popen(["xdg-open", "steam://open/settings/controller"], start_new_session=True)

        @pyqtSlot()
        def openBluetoothSettings(self):
            subprocess.Popen(["systemsettings", "kcm_bluetooth"], start_new_session=True)

        @pyqtSlot(bool)
        def setPill(self, on):
            self._conf["pill"] = bool(on)
            core.save(self._conf)
            self.changed.emit()

        @pyqtSlot(int)
        def setLow(self, percent):
            self._conf["low"] = int(percent)
            core.save(self._conf)
            self.refresh()

        def stopAll(self):
            if self._searching:
                core.discovery(False)

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Afterglow Controllers")
    app.setDesktopFileName("org.afterglow.Controllers")
    app.setWindowIcon(QIcon.fromTheme("afterglow-controllers"))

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
    app.aboutToQuit.connect(backend.stopAll)
    return app.exec()


if __name__ == "__main__":
    if "--json" in sys.argv:
        print(json.dumps(core.status()))
        sys.exit(0)
    sys.exit(window())
