#!/usr/bin/python3
"""Give Plasma's lock screen the Afterglow login screen's "side panel" look.

    python3 afterglow-lockscreen.py .../shells/org.kde.plasma.desktop/contents/lockscreen/LockScreenUi.qml

Only the layout changes: the time moves top left (in the login screen's style), the
Afterglow brand sits bottom left, and the password box, user and buttons move into a
frosted panel that slides in on the right when you touch the mouse or keyboard.
Everything that unlocks the screen (PAM, fingerprint, smart card) stays Plasma's own.

Each change must match Plasma's file exactly once. If any doesn't (a new Plasma
rewrote the file), the file is left untouched and the stock lock screen is used:
better a plain lock screen than one that can't unlock.
"""
import re
import sys

path = sys.argv[1]
src = open(path, encoding="utf-8").read()

CLOCK = r'''        Item {
            id: clock
            property Item shadow: clockShadow
            readonly property date now: timeSource.dateTime
            visible: config.alwaysShowClock
            x: Math.round(96 * afterglowPanel.u)
            y: Math.round(80 * afterglowPanel.u)
            width: clockColumn.implicitWidth
            height: clockColumn.implicitHeight

            PlasmaClock.Clock { id: timeSource }

            Column {
                id: clockColumn
                spacing: 2 * afterglowPanel.u
                Text {
                    text: Qt.formatTime(clock.now, Qt.locale().timeFormat(Locale.ShortFormat).replace(/[: ]?s+/, ""))
                    color: "white"
                    font.family: "Inter"
                    font.weight: Font.Light
                    font.pixelSize: 150 * afterglowPanel.u
                    font.letterSpacing: -3 * afterglowPanel.u
                    font.features: ({ "tnum": 1 })
                    layer.enabled: !lockScreenUi.softwareRendering
                    layer.effect: Glow { radius: 24; samples: 33; color: Qt.rgba(0.545, 0.361, 0.965, 0.55); spread: 0.1 }
                }
                Text {
                    leftPadding: 6 * afterglowPanel.u
                    text: Qt.formatDate(clock.now, "dddd, d MMMM")
                    color: Qt.rgba(1, 1, 1, 0.8)
                    font.family: "Inter"
                    font.pixelSize: 28 * afterglowPanel.u
                }
            }
        }
'''

PANEL = r'''        // ---- Afterglow: brand bottom left, frosted panel on the right
        Row {
            x: Math.round(100 * afterglowPanel.u)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 64 * afterglowPanel.u
            spacing: 14 * afterglowPanel.u
            opacity: Math.max(clock.opacity, mainStack.opacity) * 0.9
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 40 * afterglowPanel.u; height: width
                source: "file:///usr/share/plasma/look-and-feel/org.afterglow.desktop/contents/splash/images/logo.png"
                sourceSize: Qt.size(96, 96)
                smooth: true
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3 * afterglowPanel.u
                Text {
                    text: "AFTERGLOW OS"
                    color: "white"
                    font.family: "Inter"
                    font.pixelSize: 16 * afterglowPanel.u
                    font.letterSpacing: 5 * afterglowPanel.u
                }
                Text {
                    text: "Imagined by Jones Tech"
                    color: "#c4b5fd"
                    opacity: 0.75
                    font.family: "Inter"
                    font.pixelSize: 12 * afterglowPanel.u
                    font.letterSpacing: 1.5 * afterglowPanel.u
                }
            }
        }

        Item {
            id: afterglowPanel
            // Sized from the screen's height, like the login screen: ~600 px on 1080p,
            // ~800 px on a 1440p ultrawide.
            readonly property real u: Math.max(0.6, Math.min(lockScreenRoot.height / 1080, lockScreenRoot.width / 1500))
            width: Math.min(600 * u, lockScreenRoot.width * 0.45)
            height: lockScreenRoot.height
            x: lockScreenRoot.width - (lockScreenRoot.uiVisible ? width : width * 0.35)
            opacity: mainStack.opacity
            visible: opacity > 0
            Behavior on x { NumberAnimation { duration: Kirigami.Units.veryLongDuration; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0.04, 0.035, 0.07, 0.72)
            }
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 90 * afterglowPanel.u
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(0.545, 0.361, 0.965, 0.14) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: Math.max(1, 1.5 * afterglowPanel.u)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.3; color: "#8b5cf6" }
                    GradientStop { position: 0.7; color: "#d946ef" }
                    GradientStop { position: 1.0; color: "transparent" }
                }
                layer.enabled: !lockScreenUi.softwareRendering
                layer.effect: Glow { radius: 10; samples: 21; color: Qt.rgba(0.545, 0.361, 0.965, 0.8) }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.26
                text: "LOCKED"
                color: "#c4b5fd"
                font.family: "Inter"
                font.pixelSize: 13 * afterglowPanel.u
                font.letterSpacing: 5 * afterglowPanel.u
            }
        }

'''

changes = [
    # 1. Our clock replaces Breeze's (same id and "shadow" property, which the
    #    wallpaper fader uses to fade it).
    (re.compile(r"        Clock \{\n            id: clock\n.*?\n        \}\n", re.S), CLOCK),
    # 2. The panel and brand go just before the password stack...
    (re.compile(r"(?=        StackView \{\n            id: mainStack\n)"), PANEL),
    # 3. ...and the stack itself moves into the panel.
    (re.compile(r"            anchors \{\n                left: parent\.left\n                right: parent\.right\n            \}\n"
                r"(            height: lockScreenRoot\.height)"),
     "            x: afterglowPanel.x\n            width: afterglowPanel.width\n\\1"),
    # 4. Our clock needs the time source.
    (re.compile(r"^(import org\.kde\.kirigami as Kirigami\n)", re.M),
     "\\1import org.kde.plasma.clock as PlasmaClock\n"),
]

out = src
for pattern, replacement in changes:
    out, n = pattern.subn(lambda m, r=replacement: m.expand(r) if "\\" in r else r, out, count=0)
    if n != 1:
        print(f"afterglow-lockscreen: Plasma's lock screen changed ({pattern.pattern[:50]!r} "
              f"matched {n} times); keeping the stock lock screen", file=sys.stderr)
        sys.exit(0)

open(path, "w", encoding="utf-8").write(out)
print("afterglow-lockscreen: lock screen restyled")
