#!/usr/bin/python3
"""Afterglow goodbye: the "cooling ember" shut down / restart animation.

    afterglow-goodbye shutdown | reboot [--preview]

The desktop fades to black, the Afterglow logo lights up in a violet ring with
"See you soon, <name>" (or "Back in a moment"), and Esc or Cancel stops it for the
first few seconds. Then Plasma closes the apps and shuts down or restarts, while the
ring slowly cools to an ember. An app can't stop it: whatever hasn't closed after a few
seconds is force-closed (afterglow-power). The boot splash's shutdown screen takes over from there.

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
        """The cancel window is over: close everything and power off.

        afterglow-power asks Plasma to close the apps, then shuts down anyway if one of
        them holds it up. It runs as its own user unit so it outlives this window and the
        apps Plasma closes."""
        if self._preview:
            return
        cmd = ["/usr/libexec/afterglow-power", self._action]
        try:
            subprocess.run(["systemd-run", "--user", "--quiet", "--collect",
                            "--unit", f"afterglow-power-{os.getpid()}", *cmd],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5, check=True)
        except (OSError, subprocess.SubprocessError):
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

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
