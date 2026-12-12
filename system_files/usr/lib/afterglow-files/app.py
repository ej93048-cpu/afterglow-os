#!/usr/bin/python3
"""Afterglow Files: the Afterglow OS file manager (the Ember Rail design).

    afterglow-files [FOLDER]       open a window on FOLDER (default: Home)
    afterglow-files --json FOLDER  print the folder as the window sees it (doesn't load Qt)
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path
from urllib.parse import quote, unquote, urlparse

sys.path.insert(0, str(Path(__file__).resolve().parent))
import core  # noqa: E402

HERE = Path(__file__).resolve().parent
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "afterglow/files.json"


def load_settings():
    try:
        s = json.loads(CONFIG.read_text())
        return s if isinstance(s, dict) else {}
    except (OSError, ValueError):
        return {}


def save_settings(s):
    try:
        CONFIG.parent.mkdir(parents=True, exist_ok=True)
        CONFIG.write_text(json.dumps(s, indent=2))
    except OSError:
        pass


def start_folder(argv):
    """The folder (or view) to open: a path or file:// URL on the command line, else Home."""
    for a in argv[1:]:
        if a.startswith("-"):
            continue
        if a in (core.GAMES, core.PC, core.TRASH):
            return a
        p = Path(unquote(urlparse(a).path)) if a.startswith("file:") else Path(a).expanduser()
        if p.is_file():
            p = p.parent
        if p.is_dir():
            return str(p.resolve())
    return str(core.HOME)


def window():
    from PyQt6.QtCore import (QFileSystemWatcher, QMimeData, QObject, QSize, QTimer, QUrl,
                              pyqtProperty, pyqtSignal, pyqtSlot)
    from PyQt6.QtGui import QDesktopServices, QFont, QGuiApplication, QIcon, QImage, QImageReader
    from PyQt6.QtNetwork import QLocalServer, QLocalSocket
    from PyQt6.QtQml import QQmlApplicationEngine
    from PyQt6.QtQuick import QQuickImageProvider

    # One window only: a second launch opens its folder in the first window.
    name = f"afterglow-files-{os.getuid()}"
    first = start_folder(sys.argv)
    sock = QLocalSocket()
    sock.connectToServer(name)
    if sock.waitForConnected(300):
        sock.write(json.dumps({"path": first, "token": os.environ.get("XDG_ACTIVATION_TOKEN", "")}).encode())
        sock.waitForBytesWritten(300)
        return 0

    # ---- pictures for QML: theme icons and thumbnails
    class IconProvider(QQuickImageProvider):
        def __init__(self):
            super().__init__(QQuickImageProvider.ImageType.Image)

        def requestImage(self, ident, requested):
            px = max(requested.width(), requested.height(), 16) if requested.isValid() else 64
            icon = QIcon.fromTheme(unquote(ident))
            if icon.isNull():
                icon = QIcon.fromTheme("application-octet-stream")
            img = icon.pixmap(QSize(px, px)).toImage()
            return img, img.size()

    class ThumbProvider(QQuickImageProvider):
        """Pictures are scaled straight from the file; anything else uses the thumbnail
        Dolphin/Glow already made (~/.cache/thumbnails), if there is one."""
        CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "thumbnails"

        def __init__(self):
            super().__init__(QQuickImageProvider.ImageType.Image)

        def requestImage(self, ident, requested):
            path = unquote(ident)
            want = requested if requested.isValid() else QSize(256, 256)
            uri = QUrl.fromLocalFile(path).toString(QUrl.ComponentFormattingOption.FullyEncoded)
            digest = hashlib.md5(uri.encode()).hexdigest()
            for sub in ("x-large", "large", "normal"):
                t = self.CACHE / sub / f"{digest}.png"
                if t.is_file():
                    img = QImage(str(t))
                    if not img.isNull():
                        return img, img.size()
            reader = QImageReader(path)
            reader.setAutoTransform(True)
            if reader.canRead():
                s = reader.size()
                if s.isValid() and (s.width() > want.width() or s.height() > want.height()):
                    reader.setScaledSize(s.scaled(want, Qt_KeepAspectRatioByExpanding))
                img = reader.read()
                if not img.isNull():
                    return img, img.size()
            img = QImage(1, 1, QImage.Format.Format_ARGB32)
            img.fill(0)
            return img, img.size()

    from PyQt6.QtCore import Qt
    Qt_KeepAspectRatioByExpanding = Qt.AspectRatioMode.KeepAspectRatioByExpanding

    class Backend(QObject):
        changed = pyqtSignal()          # the folder, its contents or the selection
        sideChanged = pyqtSignal()      # sidebar: places and drives
        jobsChanged = pyqtSignal()
        gamesChanged = pyqtSignal()
        toast = pyqtSignal(str, bool)   # message, ok
        renameRequested = pyqtSignal(str)
        _done = pyqtSignal(object, object)

        def __init__(self, path):
            super().__init__()
            self._settings = load_settings()
            self._path = ""
            self._entries, self._error = [], ""
            self._selected, self._anchor = [], ""
            self._history, self._future = [], []
            self._search, self._searchDone = "", True
            self._view = self._settings.get("view", "grid")
            self._sort = self._settings.get("sort", "name")
            self._hidden = bool(self._settings.get("hidden", False))
            self._details = bool(self._settings.get("details", True))
            self._places, self._drives = [], []
            self._jobs, self._jobid = [], 0
            self._games, self._gamesBusy = [], False
            self._done.connect(lambda cb, r: cb(r))
            self._watch = QFileSystemWatcher()
            self._reload = QTimer(singleShot=True, interval=250)
            self._reload.timeout.connect(self.refresh)
            self._watch.directoryChanged.connect(lambda _p: self._reload.start())
            self._drivesTimer = QTimer(interval=5000)
            self._drivesTimer.timeout.connect(self._refreshSide)
            self._drivesTimer.start()
            self._refreshSide()
            self._go(path, remember=False)

        def _bg(self, fn, cb):
            threading.Thread(target=lambda: self._done.emit(cb, fn()), daemon=True).start()

        def _save(self):
            self._settings.update(view=self._view, sort=self._sort, hidden=self._hidden, details=self._details)
            save_settings(self._settings)

        # ---------------------------------------------------------- the folder
        def _decorate(self, e):
            e = dict(e)
            e["sizeText"] = "" if e["dir"] else core.human(e["size"])
            e["dateText"] = core.when(e.get("deleted") or e["mtime"])
            e["thumb"] = e["cat"] in ("image", "video") or e["ext"] in ("pdf",)
            e["url"] = quote(e["path"])
            e["selected"] = e["path"] in self._selectedSet
            return e

        def _load(self):
            self._error = ""
            p = self._path
            try:
                if p == core.TRASH:
                    items = core.trashed()
                elif p in (core.GAMES, core.PC):
                    items = []
                elif self._search:
                    items, self._searchDone = core.search(p, self._search, self._hidden)
                else:
                    items = core.list_dir(p, self._hidden, self._sort)
            except PermissionError:
                items, self._error = [], "You don't have permission to see what's in this folder."
            except OSError as e:
                items, self._error = [], f"This folder can't be opened ({e.strerror})."
            self._raw = items
            paths = {e["path"] for e in items}
            self._selected = [s for s in self._selected if s in paths]
            self._rebuild()

        def _rebuild(self):
            self._selectedSet = set(self._selected)
            self._entries = [self._decorate(e) for e in self._raw]
            self.changed.emit()

        def _go(self, path, remember=True):
            if remember and self._path and path != self._path:
                self._history.append(self._path)
                self._future.clear()
            if self._watch.directories():
                self._watch.removePaths(self._watch.directories())
            self._path = path
            self._search, self._searchDone = "", True
            self._selected, self._anchor = [], ""
            if path not in (core.GAMES, core.PC, core.TRASH) and os.path.isdir(path):
                self._watch.addPath(path)
            elif path == core.TRASH:
                (core.trash_dir() / "files").mkdir(parents=True, exist_ok=True)
                self._watch.addPath(str(core.trash_dir() / "files"))
            elif path == core.GAMES:
                self.loadGames()
            self._load()

        @pyqtProperty(str, notify=changed)
        def path(self): return self._path

        @pyqtProperty(str, notify=changed)
        def viewKind(self):
            return {core.GAMES: "games", core.PC: "pc", core.TRASH: "trash"}.get(self._path, "folder")

        @pyqtProperty(str, notify=changed)
        def title(self):
            if self._path == core.GAMES: return "Games"
            if self._path == core.PC: return "This PC"
            if self._path == core.TRASH: return "Trash"
            if self._search: return f"Results for “{self._search}”"
            return "Home" if self._path == str(core.HOME) else (Path(self._path).name or "Computer")

        @pyqtProperty("QVariantList", notify=changed)
        def crumbs(self):
            if self.viewKind != "folder":
                return [{"name": self.title, "path": self._path}]
            return core.crumbs(self._path)

        @pyqtProperty("QVariantList", notify=changed)
        def entries(self): return self._entries

        @pyqtProperty(str, notify=changed)
        def error(self): return self._error

        @pyqtProperty(str, notify=changed)
        def summary(self):
            if self.viewKind == "games":
                return f"{len(self._games)} games · {core.human(sum(g['size'] for g in self._games))}" if self._games else ""
            if self.viewKind == "pc":
                return f"{len(self._drives)} drives"
            n = len(self._entries)
            size = sum(e["size"] for e in self._entries)
            more = "" if self._searchDone else " so far"
            return (f"{n} item{'s' if n != 1 else ''}{more}" + (f" · {core.human(size)}" if size else "")) if n else ""

        @pyqtProperty(bool, notify=changed)
        def canBack(self): return bool(self._history)

        @pyqtProperty(bool, notify=changed)
        def canForward(self): return bool(self._future)

        @pyqtProperty(bool, notify=changed)
        def canUp(self): return self.viewKind == "folder" and self._path != "/"

        @pyqtProperty(str, notify=changed)
        def search(self): return self._search

        @pyqtProperty(str, notify=changed)
        def view(self): return self._view

        @pyqtProperty(str, notify=changed)
        def sortBy(self): return self._sort

        @pyqtProperty(bool, notify=changed)
        def showHidden(self): return self._hidden

        @pyqtProperty(bool, notify=changed)
        def showDetails(self): return self._details

        @pyqtSlot(str)
        def go(self, path):
            if path == self._path and not self._search:
                return
            self._go(path)

        @pyqtSlot(str)
        def open(self, path):
            """A folder opens here; a file opens in its app."""
            if os.path.isdir(path) and self._path != core.TRASH:
                self._go(path)
            elif os.path.exists(path):
                QDesktopServices.openUrl(QUrl.fromLocalFile(path))

        @pyqtSlot()
        def openSelected(self):
            sel = list(self._selected)
            if len(sel) == 1:
                self.open(sel[0])
            else:
                for p in sel:
                    if not os.path.isdir(p):
                        QDesktopServices.openUrl(QUrl.fromLocalFile(p))

        @pyqtSlot()
        def back(self):
            if self._history:
                self._future.append(self._path)
                self._go(self._history.pop(), remember=False)

        @pyqtSlot()
        def forward(self):
            if self._future:
                self._history.append(self._path)
                self._go(self._future.pop(), remember=False)

        @pyqtSlot()
        def up(self):
            if self.canUp:
                old = self._path
                self._go(str(Path(self._path).parent))
                if old in {e["path"] for e in self._raw}:
                    self._selected = [old]
                    self._rebuild()

        @pyqtSlot()
        def refresh(self):
            self._load()

        @pyqtSlot(str)
        def setSearch(self, text):
            text = text.strip()
            if text == self._search or self.viewKind != "folder":
                return
            self._search = text
            self._selected = []
            self._load()

        @pyqtSlot(str)
        def setView(self, v):
            self._view = v
            self._save()
            self.changed.emit()

        @pyqtSlot(str)
        def setSort(self, by):
            self._sort = by if by in core.SORTS else "name"
            self._save()
            self._load()

        @pyqtSlot()
        def toggleHidden(self):
            self._hidden = not self._hidden
            self._save()
            self._load()

        @pyqtSlot()
        def toggleDetails(self):
            self._details = not self._details
            self._save()
            self.changed.emit()

        @pyqtSlot(str, result=bool)
        def goTyped(self, text):
            """The path bar, typed into: a folder path, ~ or a file:// URL."""
            p = start_folder(["", text.strip()]) if text.strip() else ""
            if p and (p != str(core.HOME) or text.strip() in ("~", str(core.HOME))):
                self._go(p)
                return True
            return False

        # ---------------------------------------------------------- selection
        @pyqtSlot(str, str)
        def select(self, path, mode):
            """mode: 'only' (a click), 'toggle' (Ctrl+click), 'range' (Shift+click), 'keep'
            (right-click: keep the selection if the item is in it)."""
            order = [e["path"] for e in self._raw]
            if mode == "toggle":
                if path in self._selected:
                    self._selected.remove(path)
                else:
                    self._selected.append(path)
                self._anchor = path
            elif mode == "range" and self._anchor in order and path in order:
                a, b = sorted((order.index(self._anchor), order.index(path)))
                self._selected = order[a:b + 1]
            elif mode == "keep" and path in self._selected:
                pass
            else:
                self._selected, self._anchor = [path], path
            self._rebuild()

        @pyqtSlot(int)
        def moveCursor(self, step):
            """Arrow keys: step through the items (columns × rows in the grid)."""
            order = [e["path"] for e in self._raw]
            if not order:
                return
            cur = self._selected[-1] if self._selected else None
            i = order.index(cur) + step if cur in order else 0
            i = max(0, min(len(order) - 1, i))
            self._selected, self._anchor = [order[i]], order[i]
            self._rebuild()

        @pyqtSlot()
        def selectAll(self):
            self._selected = [e["path"] for e in self._raw]
            self._rebuild()

        @pyqtSlot()
        def clearSelection(self):
            if self._selected:
                self._selected = []
                self._rebuild()

        @pyqtProperty(int, notify=changed)
        def selectedCount(self): return len(self._selected)

        @pyqtProperty("QVariantList", notify=changed)
        def selectedPaths(self): return list(self._selected)

        @pyqtProperty(int, notify=changed)
        def cursorIndex(self):
            order = [e["path"] for e in self._raw]
            return order.index(self._selected[-1]) if self._selected and self._selected[-1] in order else -1

        @pyqtProperty("QVariantMap", notify=changed)
        def current(self):
            """The details panel: the one selected item, a summary of several, or the folder."""
            sel = [e for e in self._entries if e["selected"]]
            if len(sel) == 1:
                e = dict(sel[0])
                rows = []
                if e["dir"]:
                    n = core.count_items(e["path"], self._hidden)
                    rows.append(["Contains", "Can't be read" if n is None else f"{n} item{'s' if n != 1 else ''}"])
                else:
                    rows.append(["Size", e["sizeText"]])
                rows.append(["Kind", e["kind"]])
                rows.append(["Modified", e["dateText"] if not e.get("deleted") else core.when(e["mtime"])])
                if e.get("origin"):
                    rows.append(["From", str(Path(e["origin"]).parent).replace(str(core.HOME), "Home", 1)])
                elif self._search or self.viewKind == "trash":
                    rows.append(["Where", str(Path(e["path"]).parent).replace(str(core.HOME), "Home", 1)])
                if e["link"]:
                    try:
                        rows.append(["Points to", os.readlink(e["path"])])
                    except OSError:
                        pass
                e["rows"] = rows
                e["many"] = False
                return e
            if len(sel) > 1:
                size = sum(x["size"] for x in sel)
                return {"many": True, "name": f"{len(sel)} items selected", "icon": "edit-select-all",
                        "kind": "", "rows": [["Size", core.human(size)]] if size else [], "thumb": False,
                        "path": "", "dir": False, "cat": "", "url": "", "ext": ""}
            return {}

        # ---------------------------------------------------------- sidebar
        def _refreshSide(self):
            places, drives = core.places(), core.drives()
            if places != self._places or [(d["path"], d["freeText"]) for d in drives] != \
                    [(d["path"], d["freeText"]) for d in self._drives]:
                self._places, self._drives = places, drives
                self.sideChanged.emit()
                if self.viewKind == "pc":
                    self.changed.emit()

        @pyqtProperty("QVariantList", notify=sideChanged)
        def places(self): return self._places

        @pyqtProperty("QVariantList", notify=sideChanged)
        def drives(self): return self._drives

        @pyqtProperty(str, notify=sideChanged)
        def systemFree(self):
            return f"System drive · {self._drives[0]['freeText']}" if self._drives else ""

        @pyqtProperty(str, notify=changed)
        def trashSize(self):
            return core.human(core.trash_size()) if self._path == core.TRASH else ""

        # ---------------------------------------------------------- games
        @pyqtSlot()
        def loadGames(self):
            if self._gamesBusy:
                return
            self._gamesBusy = True
            self.gamesChanged.emit()
            self._bg(core.games, self._gamesLoaded)

        def _gamesLoaded(self, games):
            for g in games:
                g["sizeText"] = core.human(g["size"]) if g["size"] else ""
                g["cacheText"] = f"Shader cache {core.human(g['cache'])}" if g["cache"] else ""
            self._games, self._gamesBusy = games, False
            self.gamesChanged.emit()
            self.changed.emit()

        @pyqtProperty("QVariantList", notify=gamesChanged)
        def games(self): return self._games

        @pyqtProperty(bool, notify=gamesChanged)
        def gamesBusy(self): return self._gamesBusy

        @pyqtProperty(str, notify=gamesChanged)
        def cacheTotal(self):
            total = sum(g["cache"] for g in self._games)
            return core.human(total) if total > 200_000_000 else ""

        # ---------------------------------------------------------- actions
        def _here(self):
            return self._path if self.viewKind == "folder" and not self._search else ""

        @pyqtProperty(bool, notify=changed)
        def canPaste(self):
            md = QGuiApplication.clipboard().mimeData()
            return bool(self._here()) and md is not None and md.hasUrls()

        @pyqtSlot()
        def newFolder(self):
            here = self._here()
            if not here:
                return
            try:
                p = core.new_folder(here)
            except (OSError, ValueError) as e:
                self.toast.emit(f"Couldn't make a folder: {getattr(e, 'strerror', None) or e}", False)
                return
            self._load()
            self._selected, self._anchor = [p], p
            self._rebuild()
            self.renameRequested.emit(p)

        @pyqtSlot(str, str, result=str)
        def rename(self, path, new):
            """'' when it worked, else why not."""
            try:
                p = core.rename(path, new.strip())
            except ValueError as e:
                return str(e)
            except OSError as e:
                return e.strerror or str(e)
            self._load()
            self._selected, self._anchor = [p], p
            self._rebuild()
            return ""

        def _clip(self, cut):
            if not self._selected:
                return
            md = QMimeData()
            md.setUrls([QUrl.fromLocalFile(p) for p in self._selected])
            md.setText("\n".join(self._selected))
            md.setData("application/x-kde-cutselection", b"1" if cut else b"0")
            QGuiApplication.clipboard().setMimeData(md)
            n = len(self._selected)
            self.toast.emit(f"{'Cut' if cut else 'Copied'} {n} item{'s' if n != 1 else ''}", True)
            self.changed.emit()

        @pyqtSlot()
        def copy(self): self._clip(False)

        @pyqtSlot()
        def cut(self): self._clip(True)

        @pyqtSlot()
        def copyPath(self):
            if self._selected:
                QGuiApplication.clipboard().setText("\n".join(self._selected))
                self.toast.emit("Path copied", True)

        @pyqtSlot()
        def paste(self):
            here = self._here()
            md = QGuiApplication.clipboard().mimeData()
            if not here or md is None or not md.hasUrls():
                return
            srcs = [u.toLocalFile() for u in md.urls() if u.isLocalFile()]
            cut = bytes(md.data("application/x-kde-cutselection")) == b"1"
            if srcs:
                self.transfer(srcs, here, cut)
                if cut:
                    QGuiApplication.clipboard().clear()

        @pyqtSlot("QVariantList", str, bool)
        def transfer(self, sources, dest, move):
            """Copy or move in the background, with a progress card."""
            sources = [str(s) for s in sources]
            total, files, err = core.plan(sources, dest)
            if err:
                self.toast.emit(err, False)
                return
            self._jobid += 1
            where = "Home" if dest == str(core.HOME) else Path(dest).name
            what = Path(sources[0]).name if len(sources) == 1 else f"{len(sources)} items"
            job = {"id": self._jobid, "title": f"{'Moving' if move else 'Copying'} {what} to {where}",
                   "done": 0, "total": max(total, 1), "start": time.monotonic(), "detail": "",
                   "cancel": False, "move": move}
            self._jobs.append(job)
            ticker = QTimer(self, interval=200)

            def tick():
                secs = max(time.monotonic() - job["start"], 0.001)
                speed = job["done"] / secs
                left = (job["total"] - job["done"]) / speed if speed > 0 else 0
                job["detail"] = (f"{core.human(job['done'])} of {core.human(job['total'])}"
                                 + (f" · {core.human(speed)}/s" if secs > 0.5 else ""))
                job["left"] = "" if secs < 1 else ("About 1 second left" if left < 1.5 else
                                                   f"About {int(left + 0.5)} seconds left" if left < 90 else
                                                   f"About {int(left / 60 + 0.5)} minutes left")
                self.jobsChanged.emit()
            ticker.timeout.connect(tick)
            ticker.start()

            def progress(n):
                job["done"] += n

            def work():
                return core.transfer(sources, dest, move, progress, lambda: job["cancel"])

            def finished(result):
                ticker.stop()
                done, errors = result
                self._jobs = [j for j in self._jobs if j is not job]
                self.jobsChanged.emit()
                if errors:
                    self.toast.emit(" ".join(errors[:3]) + (" …" if len(errors) > 3 else ""), False)
                elif len(self._jobs) == 0:
                    self.toast.emit(f"{'Moved' if move else 'Copied'} {what} to {where}", True)
                self._load()
            self.jobsChanged.emit()
            self._bg(work, finished)

        @pyqtSlot(int)
        def cancelJob(self, jid):
            for j in self._jobs:
                if j["id"] == jid:
                    j["cancel"] = True

        @pyqtProperty("QVariantList", notify=jobsChanged)
        def jobs(self):
            return [{"id": j["id"], "title": j["title"], "detail": j["detail"], "left": j.get("left", ""),
                     "progress": min(j["done"] / j["total"], 1.0)} for j in self._jobs]

        @pyqtSlot()
        def trashSelected(self):
            if not self._selected or self.viewKind != "folder":
                return
            sel = list(self._selected)
            errors = core.trash(sel)
            n = len(sel) - len(errors)
            if errors:
                self.toast.emit(" ".join(errors[:3]), False)
            elif n:
                self.toast.emit(f"Moved {n} item{'s' if n != 1 else ''} to the Trash", True)
            self._selected = []
            self._load()

        @pyqtSlot()
        def restoreSelected(self):
            errors = []
            for p in list(self._selected):
                try:
                    core.restore(p)
                except (OSError, ValueError) as e:
                    errors.append(f"{Path(p).name}: {getattr(e, 'strerror', None) or e}")
            self.toast.emit(" ".join(errors) if errors else "Put back", not errors)
            self._selected = []
            self._load()

        @pyqtSlot()
        def emptyTrash(self):
            errors = core.empty_trash()
            self.toast.emit(" ".join(errors[:3]) if errors else "Trash emptied", not errors)
            self._load()

        def _run(self, cmd, cwd=None):
            try:
                subprocess.Popen(cmd, cwd=cwd, start_new_session=True,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return True
            except OSError:
                return False

        @pyqtProperty(bool, constant=True)
        def hasArk(self): return shutil.which("ark") is not None

        @pyqtSlot()
        def compress(self):
            here = self._here()
            if self._selected and here and self.hasArk:
                self._run(["ark", "--batch", "--add", "--autofilename", "zip", "--changetodir", *self._selected], here)

        @pyqtSlot()
        def extract(self):
            if self._selected and self.hasArk:
                self._run(["ark", "--batch", "--autosubfolder", "--destination",
                           str(Path(self._selected[0]).parent), *self._selected])

        @pyqtSlot()
        def openTerminal(self):
            here = self._here() or str(core.HOME)
            if len(self._selected) == 1 and os.path.isdir(self._selected[0]):
                here = self._selected[0]
            if not self._run(["konsole", "--workdir", here], here):
                self.toast.emit("No terminal app found", False)

        @pyqtSlot()
        def openInGlow(self):
            self._run(["dolphin", "--new-window", self._here() or str(core.HOME)])

        @pyqtSlot(str)
        def launch(self, cmd):
            """Afterglow apps the views link to (Storage, Backup)."""
            if cmd in ("afterglow-storage", "afterglow-backup"):
                self._run([cmd])

    # Afterglow Files draws its own controls, so not the desktop's Qt Quick style.
    os.environ["QT_QUICK_CONTROLS_STYLE"] = "Basic"
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Afterglow Files")
    app.setDesktopFileName("org.afterglow.Files")
    # Icons come from the desktop's theme (Papirus in Afterglow); outside Plasma Qt may not
    # know where themes live, so add the standard folders and Afterglow's theme.
    paths = QIcon.themeSearchPaths()
    for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":"):
        if d and f"{d}/icons" not in paths:
            paths.append(f"{d}/icons")
    QIcon.setThemeSearchPaths(paths)
    if QIcon.themeName() in ("", "hicolor"):
        QIcon.setThemeName("Papirus-Dark")
    app.setWindowIcon(QIcon.fromTheme("afterglow-files"))
    font = QFont("Geist")
    font.setPointSizeF(max(app.font().pointSizeF(), 10))
    app.setFont(font)

    server = QLocalServer()
    QLocalServer.removeServer(name)
    server.listen(name)

    backend = Backend(first)
    engine = QQmlApplicationEngine()
    engine.addImageProvider("icon", IconProvider())
    engine.addImageProvider("thumb", ThumbProvider())
    engine.rootContext().setContextProperty("backend", backend)
    engine.load(QUrl.fromLocalFile(str(HERE / "main.qml")))
    if not engine.rootObjects():
        return 1
    win = engine.rootObjects()[0]

    def from_second_launch():
        conn = server.nextPendingConnection()
        conn.waitForReadyRead(300)
        try:
            msg = json.loads(bytes(conn.readAll()).decode() or "{}")
        except ValueError:
            msg = {}
        if msg.get("token"):
            os.environ["XDG_ACTIVATION_TOKEN"] = msg["token"]
        if msg.get("path"):
            backend.go(msg["path"])
        win.show()
        win.raise_()
        win.requestActivate()
    server.newConnection.connect(from_second_launch)
    rc = app.exec()
    del engine                            # the window goes before the backend it reads
    return rc


if __name__ == "__main__":
    if "--json" in sys.argv:
        print(json.dumps(core.list_dir(start_folder([a for a in sys.argv if a != "--json"])), indent=2))
        sys.exit(0)
    sys.exit(window())
