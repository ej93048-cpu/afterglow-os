#!/usr/bin/python3
"""Afterglow Settings (it began life as "Lumen"): every setting of Afterglow OS.

    afterglow-settings                      open on Home
    afterglow-settings display|sound|...    open on that page
    afterglow-settings kcm_mouse            a KDE module, in its own window
    systemsettings ...                      the same: KDE's System Settings is gone and its
                                            command leads here (see 40-lumen.sh)

A second start (KDE's "Configure Display Settings…", a taskbar button...) hands its page
to the window that's already open, over D-Bus, instead of opening another window.
"""
import os
import shutil
import subprocess
import sys
import threading
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import core  # noqa: E402
import catalog  # noqa: E402
import settings_sys as ss  # noqa: E402

from PyQt6.QtCore import QObject, QTimer, QUrl, pyqtProperty, pyqtSignal, pyqtSlot, pyqtClassInfo  # noqa: E402
from PyQt6.QtDBus import QDBusConnection, QDBusInterface  # noqa: E402
from PyQt6.QtGui import QGuiApplication, QIcon  # noqa: E402
from PyQt6.QtQml import QQmlApplicationEngine  # noqa: E402

REVERT_SECONDS = 15

DBUS_NAME = "org.afterglow.Settings"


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
        self._networks, self._wired, self._vpns = [], [], []
        self._scanning, self._joining = False, ""
        self._devices, self._bt_present, self._bt_on = [], False, False
        self._searching, self._bt_busy = False, ""
        self._bt_timer = QTimer(self)                 # while searching: list what turns up
        self._bt_timer.setInterval(3000)
        self._bt_timer.timeout.connect(self.refreshDevices)
        self._look, self._walls, self._about = {}, [], {}

    def _bg(self, fn, cb):
        threading.Thread(target=lambda: self._done.emit(cb, fn()), daemon=True).start()

    # ---------------------------------------------------------- sidebar, home, search
    @pyqtProperty("QVariantList", constant=True)
    def sidebar(self):
        return catalog.sidebar(self._installed())

    def _installed(self):
        if self._modules is None:
            self._modules = core.kde_modules()
        return {m["id"] for m in self._modules} if self._modules else None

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
        self._installed()
        own = [dict(i, own=True) for i in catalog.own_items() if i["key"] != "home"]
        names = {i["kcm"]: i["name"] for s in catalog.sidebar(None) for i in s["items"] if i.get("more")}
        mods = [dict(m, name=names.get(m["id"], m["name"]),
                     keywords=m["keywords"] + " " + catalog.MORE_KEYWORDS.get(m["id"], ""))
                for m in (self._modules or []) if m["id"] not in catalog.KCM_TO_PAGE]
        return core.search(text, own, mods)

    @pyqtSlot("QVariantMap")
    def openItem(self, item):
        """Open a sidebar entry or search result that isn't one of our pages."""
        if hasattr(item, "toVariant"):
            item = item.toVariant()
        if item.get("app"):
            if not core.launch(item["app"]):
                core.open_store(item["app"])
        elif item.get("kcm"):
            core.open_kcm(item["kcm"])
        elif item.get("id"):
            core.open_kcm(item["id"])

    @pyqtSlot(str)
    def openKcm(self, kid): core.open_kcm(kid)

    @pyqtSlot(str)
    def launchApp(self, app_id):
        if not core.launch(app_id):
            core.open_store(app_id)

    # Another start of the app asked for a page (D-Bus, see main()).
    pageRequested = pyqtSignal(str)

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


    # ---------------------------------------------------------- quick settings actions
    def _qs(self, *args):
        self._bg(lambda: core.run([core.QS, *args]), lambda r: self.refreshStatus())

    @pyqtSlot(int)
    def setVolume(self, v): self._qs("volume", str(max(0, min(150, int(v)))))

    @pyqtSlot()
    def toggleMute(self): self._qs("mute")

    @pyqtSlot()
    def toggleMic(self): self._qs("mic-mute")

    @pyqtSlot(str)
    def setOutput(self, node_id): self._qs("output", str(node_id))

    @pyqtSlot(bool)
    def setDnd(self, on): self._qs("dnd", "on" if on else "off")

    @pyqtSlot(bool)
    def setNightLight(self, on): self._qs("nightlight", "on" if on else "off")

    @pyqtSlot(str)
    def setProfile(self, p):
        if p in ("power-saver", "balanced", "performance"):
            self._qs("profile", p)

    @pyqtSlot(bool)
    def setWifiEnabled(self, on):
        self._bg(lambda: core.run([core.QS, "wifi", "on" if on else "off"]),
                 lambda r: (self.refreshStatus(), self.refreshNetworks()))

    @pyqtSlot(bool)
    def setBluetoothEnabled(self, on):
        self._bg(lambda: (ss.bt_power(on), core.run([core.QS, "bluetooth", "on" if on else "off"])),
                 lambda r: (self.refreshStatus(), self.refreshDevices()))

    # ---------------------------------------------------------- network
    networksChanged = pyqtSignal()
    networkMessage = pyqtSignal(str)

    @pyqtProperty("QVariantList", notify=networksChanged)
    def networks(self): return self._networks

    @pyqtProperty("QVariantList", notify=networksChanged)
    def wiredPorts(self): return self._wired

    @pyqtProperty("QVariantList", notify=networksChanged)
    def vpnList(self): return self._vpns

    @pyqtProperty(bool, notify=networksChanged)
    def scanning(self): return self._scanning

    @pyqtProperty(str, notify=networksChanged)
    def joining(self): return self._joining

    @pyqtSlot()
    def refreshNetworks(self):
        if self._scanning:
            return
        self._scanning = True
        self.networksChanged.emit()

        def done(r):
            self._networks, self._wired, self._vpns = r
            self._scanning = False
            self.networksChanged.emit()
        self._bg(lambda: (ss.wifi_networks(), ss.wired(), ss.vpns()), done)

    @pyqtSlot(str, str)
    def joinWifi(self, ssid, password):
        self._joining = ssid
        self.networksChanged.emit()

        def done(err):
            self._joining = ""
            self.networksChanged.emit()
            if err:
                self.networkMessage.emit(err)
            self.refreshStatus()
            self.refreshNetworks()
        self._bg(lambda: ss.wifi_connect(ssid, password), done)

    @pyqtSlot()
    def leaveWifi(self):
        self._bg(ss.wifi_disconnect, lambda r: (self.refreshStatus(), self.refreshNetworks()))

    @pyqtSlot(str)
    def forgetWifi(self, ssid):
        self._bg(lambda: ss.wifi_forget(ssid), lambda r: self.refreshNetworks())

    @pyqtSlot(str, bool)
    def setVpn(self, name, on):
        def done(err):
            if err:
                self.networkMessage.emit(err)
            self.refreshNetworks()
        self._bg(lambda: ss.set_vpn(name, on), done)

    # ---------------------------------------------------------- bluetooth
    devicesChanged = pyqtSignal()
    bluetoothMessage = pyqtSignal(str)

    @pyqtProperty("QVariantList", notify=devicesChanged)
    def devices(self): return self._devices

    @pyqtProperty(bool, notify=devicesChanged)
    def hasBluetooth(self): return self._bt_present

    @pyqtProperty(bool, notify=devicesChanged)
    def bluetoothOn(self): return self._bt_on

    @pyqtProperty(bool, notify=devicesChanged)
    def searching(self): return self._searching

    @pyqtProperty(str, notify=devicesChanged)
    def btBusy(self): return self._bt_busy

    @pyqtSlot()
    def refreshDevices(self):
        def done(r):
            (path, on), devs = r
            self._bt_present, self._bt_on, self._devices = bool(path), bool(on), devs
            self.devicesChanged.emit()
        self._bg(lambda: (ss.bt_adapter(), ss.bt_devices()), done)

    @pyqtSlot(bool)
    def setSearching(self, on):
        self._searching = bool(on)
        self.devicesChanged.emit()
        self._bg(lambda: ss.bt_discovery(on), lambda r: self.refreshDevices())
        if on:
            self._bt_timer.start()
        else:
            self._bt_timer.stop()

    def _bt_device(self, path, fn):
        self._bt_busy = path
        self.devicesChanged.emit()

        def done(err):
            self._bt_busy = ""
            if err:
                self.bluetoothMessage.emit(err)
            self.refreshDevices()
        self._bg(lambda: fn(path), done)

    @pyqtSlot(str)
    def connectDevice(self, path): self._bt_device(path, ss.bt_connect)

    @pyqtSlot(str)
    def disconnectDevice(self, path): self._bt_device(path, ss.bt_disconnect)

    @pyqtSlot(str)
    def forgetDevice(self, path): self._bt_device(path, ss.bt_forget)

    # ---------------------------------------------------------- appearance
    appearanceChanged = pyqtSignal()

    @pyqtProperty("QVariantMap", notify=appearanceChanged)
    def look(self): return self._look

    @pyqtProperty("QVariantList", constant=True)
    def accents(self): return ss.ACCENTS

    @pyqtProperty("QVariantList", notify=appearanceChanged)
    def wallpapers(self): return self._walls

    @pyqtSlot()
    def refreshAppearance(self):
        def done(r):
            self._look, self._walls = r
            self.appearanceChanged.emit()
        self._bg(lambda: (ss.appearance(), ss.wallpapers()), done)

    def _set_look(self, key, value):
        self._look = dict(self._look, **{key: value})
        self.appearanceChanged.emit()

    @pyqtSlot(str)
    def setAccent(self, colour):
        ss.set_accent(colour)
        self._set_look("accent", colour)

    @pyqtSlot(float)
    def setAnimation(self, factor):
        self._bg(lambda: ss.set_animation(factor), lambda r: None)
        self._set_look("animation", factor)

    @pyqtSlot(bool)
    def setSingleClick(self, on):
        self._bg(lambda: ss.set_single_click(on), lambda r: None)
        self._set_look("singleClick", on)

    @pyqtSlot(str, bool)
    def setScene(self, scene, living):
        self._bg(lambda: ss.set_wallpaper(scene=scene, living=living), lambda r: self.refreshAppearance())
        self._set_look("wallpaper", {"plugin": ss.LIVING if living else "org.kde.image",
                                     "scene": scene, "image": ""})

    @pyqtSlot(str)
    def setWallpaperImage(self, path):
        if hasattr(path, "toString"):
            path = path.toString()
        path = str(path)
        if path.startswith("file://"):
            path = path[len("file://"):]
        if not os.path.isfile(path) and not os.path.isdir(path):
            return
        if os.path.isdir(path):
            imgs = sorted(Path(path, "contents/images").glob("*"))
            path = str(imgs[-1]) if imgs else ""
        self._bg(lambda: ss.set_wallpaper(path=path), lambda r: self.refreshAppearance())

    # ---------------------------------------------------------- about
    aboutChanged = pyqtSignal()
    aboutMessage = pyqtSignal(str)

    @pyqtProperty("QVariantMap", notify=aboutChanged)
    def about(self): return self._about

    @pyqtSlot()
    def refreshAbout(self):
        def done(r):
            self._about = r
            self.aboutChanged.emit()
        self._bg(ss.about, done)

    @pyqtSlot(str)
    def renamePc(self, name):
        def done(err):
            self.aboutMessage.emit(err or "Renamed. Other devices see the new name from now on.")
            self.refreshAbout()
        self._bg(lambda: ss.rename_pc(name), done)

    @pyqtSlot(str)
    def runAppAction(self, cmd):
        """Buttons that open a small helper (KDE's info centre...)."""
        allowed = {"kinfocenter": ["kinfocenter"], "plasma-systemmonitor": ["plasma-systemmonitor"]}
        if cmd in allowed and shutil.which(allowed[cmd][0]):
            subprocess.Popen(allowed[cmd], start_new_session=True)


@pyqtClassInfo("D-Bus Interface", "org.afterglow.Settings")
class DBusService(QObject):
    """org.afterglow.Settings /Settings: Open(page) shows the window on that page."""

    def __init__(self, handler):
        super().__init__()
        self._handler = handler

    @pyqtSlot(str)
    def Open(self, page):
        self._handler(str(page))


def main():
    where = catalog.route(sys.argv[1:])
    if where[0] == "kcm":                      # a KDE module: its own window, nothing else
        core.open_kcm(where[1], where[2])
        return 0
    page = where[1] if where[0] == "page" else "home"

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "org.kde.desktop")
    app = QGuiApplication(sys.argv)
    app.setApplicationName("afterglow-settings")
    app.setApplicationDisplayName("Settings")
    app.setDesktopFileName("org.afterglow.Settings")
    app.setWindowIcon(QIcon.fromTheme("afterglow-lumen"))

    # Already open? Show that window on the page asked for, and stop here.
    bus = QDBusConnection.sessionBus()
    if bus.isConnected() and not bus.registerService(DBUS_NAME):
        iface = QDBusInterface(DBUS_NAME, "/Settings", "org.afterglow.Settings", bus)
        if iface.isValid():
            iface.call("Open", page)
            return 0

    backend = Backend()
    service = DBusService(lambda name: backend.pageRequested.emit(name if name in catalog.OWN_PAGES else "home"))
    if bus.isConnected():
        bus.registerObject("/Settings", service, QDBusConnection.RegisterOption.ExportAllSlots)

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.rootContext().setContextProperty("startPage", page)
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
