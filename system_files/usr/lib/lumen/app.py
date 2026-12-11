#!/usr/bin/python3
"""Lumen: Afterglow OS settings.

    lumen                 open the home page
    lumen display|games   open straight on that page
"""
import os
import subprocess
import sys
import threading
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import core  # noqa: E402

from PyQt6.QtCore import QObject, QTimer, QUrl, pyqtProperty, pyqtSignal, pyqtSlot  # noqa: E402
from PyQt6.QtGui import QGuiApplication, QIcon  # noqa: E402
from PyQt6.QtQml import QQmlApplicationEngine  # noqa: E402

REVERT_SECONDS = 15

# Home page tiles. "page" opens one of ours; "kcm" a KDE module; "app" an application.
TILES = [
    {"key": "display", "name": "Display", "icon": "video-display-symbolic", "page": "display",
     "description": "Refresh rate, resolution, size and arrangement",
     "keywords": "screen monitor resolution refresh rate hz scale size rotation hdr vrr freesync brightness"},
    {"key": "sound", "name": "Sound", "icon": "audio-volume-high-symbolic", "kcm": "kcm_pulseaudio",
     "description": "Speakers, headsets and microphones", "keywords": "audio volume speaker headphones microphone"},
    {"key": "network", "name": "Network", "icon": "network-wireless-symbolic", "kcm": "kcm_networkmanagement",
     "description": "Wi-Fi, Ethernet and VPN", "keywords": "wifi wireless ethernet internet vpn connection"},
    {"key": "bluetooth", "name": "Bluetooth", "icon": "bluetooth-active-symbolic", "kcm": "kcm_bluetooth",
     "description": "Controllers, headphones and other devices", "keywords": "pair controller headset devices"},
    {"key": "appearance", "name": "Appearance", "icon": "preferences-desktop-appearance-symbolic",
     "kcm": "kcm_lookandfeel", "description": "Theme, colours, wallpaper and fonts",
     "keywords": "theme dark light colour color wallpaper icons fonts look"},
    {"key": "games", "name": "Games", "icon": "input-gaming-symbolic", "page": "games",
     "description": "Launchers, Game Mode and the performance overlay",
     "keywords": "steam heroic proton protondb compatibility rating protonup mangohud overlay fps gamemode gamemoderun boost priority controller"},
    {"key": "updates", "name": "Updates", "icon": "software-update-available-symbolic", "app": "org.afterglow.Updates",
     "description": "Keep Afterglow OS and your apps up to date", "keywords": "upgrade software system flatpak"},
    {"key": "storage", "name": "Storage", "icon": "drive-harddisk-symbolic", "app": "org.afterglow.Storage",
     "description": "See what's using space and free it up", "keywords": "disk space clean cleaner free shader cache proton prefix runtime"},
    {"key": "backup", "name": "Backup", "icon": "document-save-symbolic", "app": "org.afterglow.Backup",
     "description": "Back up files, game saves and settings, and restore them", "keywords": "backup restore saves copy drive usb nas server"},
    {"key": "accounts", "name": "Accounts", "icon": "system-users-symbolic", "kcm": "kcm_users",
     "description": "Your account, password and picture", "keywords": "user users password login avatar"},
    {"key": "power", "name": "Power", "icon": "battery-full-charging-symbolic", "kcm": "kcm_powerdevilprofilesconfig",
     "description": "Sleep, screen off and battery", "keywords": "energy battery sleep suspend screen off performance"},
    {"key": "all", "name": "All settings", "icon": "view-app-grid-symbolic", "all": True,
     "description": "Every KDE setting, in System Settings", "keywords": "system settings kde advanced more"},
]


class Backend(QObject):
    changed = pyqtSignal()
    screensChanged = pyqtSignal()
    statusChanged = pyqtSignal()
    revertChanged = pyqtSignal()
    gamesChanged = pyqtSignal()
    applyFailed = pyqtSignal(str)
    _done = pyqtSignal(object, object)          # (callback, result) from worker threads

    def __init__(self):
        super().__init__()
        self._screens, self._tearing = [], True
        self._loaded = False
        self._busy = False
        self._status = {}
        self._modules = None
        self._revert = []
        self._seconds = 0
        self._mangohud = core.mangohud_enabled()
        self._games, self._games_state = [], ""     # "", "loading", "done"
        self._done.connect(lambda cb, r: cb(r))
        self._timer = QTimer(self)
        self._timer.setInterval(1000)
        self._timer.timeout.connect(self._tick)

    def _bg(self, fn, cb):
        threading.Thread(target=lambda: self._done.emit(cb, fn()), daemon=True).start()

    # ---------------------------------------------------------- home
    @pyqtProperty("QVariantList", constant=True)
    def tiles(self): return TILES

    @pyqtProperty("QVariantMap", notify=statusChanged)
    def status(self): return self._status

    @pyqtSlot()
    def refreshStatus(self):
        self._bg(lambda: core.qs("status"), self._got_status)

    def _got_status(self, st):
        self._status = st or {}
        self.statusChanged.emit()

    @pyqtSlot(str, result="QVariantList")
    def search(self, text):
        if self._modules is None:
            self._modules = core.kde_modules()
        own = [dict(t, own=True) for t in TILES if not t.get("all")]
        return core.search(text, own, self._modules)

    @pyqtSlot("QVariantMap")
    def openItem(self, item):
        """Open a tile or search result that isn't one of our pages."""
        if item.get("all"):
            subprocess.Popen(["systemsettings"], start_new_session=True)
        elif item.get("app"):
            core.launch(item["app"])
        elif item.get("kcm"):
            core.open_kcm(item["kcm"])
        elif item.get("id"):
            core.open_kcm(item["id"])

    @pyqtSlot(str)
    def openKcm(self, kid): core.open_kcm(kid)

    # ---------------------------------------------------------- display
    @pyqtProperty("QVariantList", notify=screensChanged)
    def screens(self): return self._screens

    @pyqtProperty(bool, notify=screensChanged)
    def screensLoaded(self): return self._loaded

    @pyqtProperty(bool, notify=screensChanged)
    def tearing(self): return self._tearing

    @pyqtProperty(bool, notify=changed)
    def busy(self): return self._busy

    @pyqtProperty(int, notify=revertChanged)
    def revertSeconds(self): return self._seconds

    @pyqtSlot()
    def refreshScreens(self):
        self._bg(core.screens, self._got_screens)

    def _got_screens(self, r):
        self._screens, self._tearing = r
        self._loaded = True
        self.screensChanged.emit()

    def _set_busy(self, b):
        self._busy = b
        self.changed.emit()

    @pyqtSlot("QVariantMap")
    def applyDisplay(self, edits):
        if hasattr(edits, "toVariant"):          # a QJSValue (QML var property)
            edits = edits.toVariant()
        apply, revert = core.build_args(self._screens, edits)
        if not apply or self._busy:
            return
        self._set_busy(True)

        def done(r):
            self._set_busy(False)
            if r.get("ok"):
                self._revert = revert
                self._seconds = REVERT_SECONDS
                self._timer.start()
                self.revertChanged.emit()
            else:
                self.applyFailed.emit(r.get("error") or "The screen settings couldn't be changed.")
            self.refreshScreens()
        self._bg(lambda: core.screen_set(apply), done)

    def _tick(self):
        self._seconds -= 1
        self.revertChanged.emit()
        if self._seconds <= 0:
            self.revertDisplay()

    @pyqtSlot()
    def keepDisplay(self):
        self._timer.stop()
        self._revert, self._seconds = [], 0
        self.revertChanged.emit()

    @pyqtSlot()
    def revertDisplay(self):
        self._timer.stop()
        revert, self._revert, self._seconds = self._revert, [], 0
        self.revertChanged.emit()
        if revert:
            self._set_busy(True)
            self._bg(lambda: core.screen_set(revert), lambda r: (self._set_busy(False), self.refreshScreens()))

    @pyqtSlot(str, int)
    def setBrightness(self, name, value):
        """Brightness changes straight away (no "Keep these settings?")."""
        value = max(0, min(100, int(value)))
        self._bg(lambda: core.screen_set([f"output.{name}.brightness.{value}"]), lambda r: None)

    @pyqtSlot(bool)
    def setTearing(self, on):
        self._tearing = bool(on)
        self.screensChanged.emit()
        self._bg(lambda: core.run([core.QS, "tearing", "on" if on else "off"]), lambda r: None)

    # ---------------------------------------------------------- games
    @pyqtSlot(str, result=bool)
    def installed(self, app_id): return bool(core.find_desktop(app_id))

    @pyqtSlot(str)
    def launch(self, app_id):
        if not core.launch(app_id):
            core.open_store(app_id)

    @pyqtSlot()
    def signOut(self): core.sign_out()

    @pyqtSlot()
    def switchToGameMode(self): core.switch_to_game_mode()

    @pyqtSlot(str)
    def copyText(self, text): QGuiApplication.clipboard().setText(text)

    # ProtonDB ratings for installed Steam games (Games > How your games run)
    @pyqtProperty("QVariantList", notify=gamesChanged)
    def protonGames(self): return self._games

    @pyqtProperty(str, notify=gamesChanged)
    def protonState(self): return self._games_state

    @pyqtSlot()
    def refreshProtonGames(self):
        """Cached ratings straight away, then fresh ones from ProtonDB."""
        if self._games_state == "loading":
            return
        self._games_state = "loading"
        self.gamesChanged.emit()

        def cached(games):
            if games:
                self._games = games
                self.gamesChanged.emit()
            self._bg(core.protondb_library, fresh)

        def fresh(games):
            self._games = games or self._games
            self._games_state = "done"
            self.gamesChanged.emit()
        self._bg(lambda: core.protondb_library(offline=True), cached)

    @pyqtProperty(bool, notify=changed)
    def mangohud(self): return self._mangohud

    @pyqtSlot(bool)
    def setMangohud(self, on):
        core.set_mangohud(on)
        self._mangohud = core.mangohud_enabled()
        self._games, self._games_state = [], ""     # "", "loading", "done"
        self.changed.emit()


def main():
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    app = QGuiApplication(sys.argv)
    app.setApplicationName("Lumen")
    app.setApplicationDisplayName("Lumen")
    app.setDesktopFileName("org.afterglow.Lumen")
    app.setWindowIcon(QIcon.fromTheme("afterglow-lumen"))
    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    start = next((a for a in sys.argv[1:] if a in ("display", "games")), "")
    engine.rootContext().setContextProperty("startPage", start)
    engine.load(QUrl.fromLocalFile(str(Path(__file__).resolve().parent / "qml" / "Main.qml")))
    if not engine.rootObjects():
        return 1
    backend.refreshStatus()
    backend.refreshScreens()
    code = app.exec()
    del engine                                     # before the backend it uses
    return code


if __name__ == "__main__":
    sys.exit(main())
