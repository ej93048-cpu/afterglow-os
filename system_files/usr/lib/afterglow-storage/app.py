#!/usr/bin/python3
"""Afterglow Storage: free up space with one click.

    afterglow-storage          open the window
    afterglow-storage --json   print what could be freed (doesn't load Qt)
"""
import json
import os
import sys
import threading
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import core  # noqa: E402


def window():
    from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSignal, pyqtSlot
    from PyQt6.QtGui import QGuiApplication, QIcon
    from PyQt6.QtNetwork import QLocalServer, QLocalSocket
    from PyQt6.QtQml import QQmlApplicationEngine

    # One window only: a second launch brings the first one to the front.
    name = f"afterglow-storage-{os.getuid()}"
    sock = QLocalSocket()
    sock.connectToServer(name)
    if sock.waitForConnected(300):
        sock.write(os.environ.get("XDG_ACTIVATION_TOKEN", "").encode() or b"-")
        sock.waitForBytesWritten(300)
        return 0

    class Backend(QObject):
        changed = pyqtSignal()
        _done = pyqtSignal(object, object)

        def __init__(self):
            super().__init__()
            self._cats, self._disks = [], core.disk()
            self._selected = set()
            self._busy = ""               # "scan" or "clean"
            self._message, self._ok = "", True
            self._done.connect(lambda cb, r: cb(r))
            self.rescan()

        def _bg(self, kind, fn, cb):
            if self._busy:
                return
            self._busy = kind
            self.changed.emit()
            threading.Thread(target=lambda: self._done.emit(cb, fn()), daemon=True).start()

        # --- properties for QML
        @pyqtProperty("QVariantList", notify=changed)
        def categories(self):
            return [dict(c, items=[dict(i, checked=i["id"] in self._selected, sizeText=core.human(i["size"]) if i["size"] else "")
                                   for i in c["items"]], sizeText=core.human(c["size"]) if c["size"] else "")
                    for c in self._cats]
        @pyqtProperty("QVariantList", notify=changed)
        def disks(self): return self._disks
        @pyqtProperty(str, notify=changed)
        def busy(self): return self._busy
        @pyqtProperty(str, notify=changed)
        def message(self): return self._message
        @pyqtProperty(bool, notify=changed)
        def ok(self): return self._ok
        @pyqtProperty(int, notify=changed)
        def selectedCount(self): return len(self._selected)

        @pyqtProperty(str, notify=changed)
        def selectedText(self):
            sizes = {i["id"]: i["size"] for c in self._cats for i in c["items"]}
            total = sum(sizes.get(i, 0) for i in self._selected)
            unknown = any(sizes.get(i, 0) == 0 for i in self._selected)
            if not self._selected:
                return ""
            return (core.human(total) if total else "") + (" + system space" if unknown and total else
                                                          "system space" if unknown else "")

        @pyqtProperty(str, notify=changed)
        def totalText(self):
            total = sum(c["size"] for c in self._cats)
            return core.human(total) if total else ""

        # --- actions
        @pyqtSlot()
        def rescan(self):
            self._bg("scan", core.scan, self._scanned)

        def _scanned(self, cats):
            self._cats = cats
            self._selected = {i["id"] for c in cats for i in c["items"] if i.get("selected")}
            self._disks = core.disk()
            self._busy = ""
            self.changed.emit()

        @pyqtSlot(str)
        def toggle(self, item_id):
            self._selected ^= {item_id}
            self.changed.emit()

        @pyqtSlot(str, bool)
        def setCategory(self, key, on):
            ids = {i["id"] for c in self._cats if c["key"] == key for i in c["items"]}
            self._selected = (self._selected | ids) if on else (self._selected - ids)
            self.changed.emit()

        @pyqtSlot()
        def clean(self):
            before = sum(d["free"] for d in core.disk())
            ids = sorted(self._selected)

            def work():
                freed, errors = core.clean(ids)
                after = sum(d["free"] for d in core.disk())
                return max(freed, after - before), errors
            self._bg("clean", work, self._cleaned)

        def _cleaned(self, result):
            freed, errors = result
            self._busy = ""
            self._ok = not errors
            done = f"Freed {core.human(freed)}." if freed > 0 else ""
            self._message = " ".join([done] + errors).strip() or "Nothing needed freeing."
            self.rescan()

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Afterglow Storage")
    app.setDesktopFileName("org.afterglow.Storage")
    app.setWindowIcon(QIcon.fromTheme("afterglow-storage"))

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


if __name__ == "__main__":
    if "--json" in sys.argv:
        print(json.dumps(core.scan(), indent=2))
        sys.exit(0)
    sys.exit(window())
