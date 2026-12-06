#!/usr/bin/python3
"""Afterglow goodbye: the "cooling ember" shut down / restart animation.

    afterglow-goodbye shutdown | reboot [--preview]

The desktop fades to black, the Afterglow logo lights up in a violet ring with
"See you soon, <name>" (or "Back in a moment"), and Esc or Cancel stops it for the
first few seconds. Then Plasma closes the apps and shuts down or restarts, while the
ring slowly cools to an ember. The boot splash's shutdown screen takes over from there.

--preview plays the animation without shutting down (for testing).
"""
import os
import pwd
import subprocess
import sys
from pathlib import Path

from PyQt6.QtCore import QObject, QUrl, pyqtProperty, pyqtSlot
from PyQt6.QtGui import QGuiApplication
from PyQt6.QtQml import QQmlApplicationEngine

HERE = Path(__file__).resolve().parent


def first_name():
    try:
        full = pwd.getpwuid(os.getuid()).pw_gecos.split(",")[0].strip()
    except KeyError:
        full = ""
    return full.split()[0] if full else os.environ.get("USER", "")


class Goodbye(QObject):
    def __init__(self, action, preview):
        super().__init__()
        self._action = action
        self._preview = preview

    @pyqtProperty(str, constant=True)
    def action(self):
        return self._action

    @pyqtProperty(str, constant=True)
    def primaryScreen(self):
        screen = QGuiApplication.primaryScreen()
        return screen.name() if screen else ""

    @pyqtProperty(str, constant=True)
    def name(self):
        return first_name()

    @pyqtSlot()
    def go(self):
        """The cancel window is over: ask Plasma to close everything and power off."""
        if self._preview:
            return
        method = "logoutAndReboot" if self._action == "reboot" else "logoutAndShutdown"
        subprocess.Popen(["qdbus-qt6", "org.kde.Shutdown", "/Shutdown", "org.kde.Shutdown." + method],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    @pyqtSlot()
    def quit(self):
        QGuiApplication.quit()


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    action = "reboot" if args and args[0] in ("reboot", "restart") else "shutdown"
    app = QGuiApplication(sys.argv)
    app.setApplicationName("afterglow-goodbye")
    app.setDesktopFileName("afterglow-goodbye")
    goodbye = Goodbye(action, "--preview" in sys.argv)
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("goodbye", goodbye)
    engine.load(QUrl.fromLocalFile(str(HERE / "main.qml")))
    if not engine.rootObjects():
        # The animation couldn't load: don't leave the user stuck, just do what they asked.
        goodbye.go()
        return 0
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
