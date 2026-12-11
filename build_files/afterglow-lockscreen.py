#!/usr/bin/python3
"""Give Plasma's lock screen the Afterglow login screen's "Horizon" look.

    python3 afterglow-lockscreen.py .../shells/org.kde.plasma.desktop/contents/lockscreen/LockScreenUi.qml

Only the look changes: the Horizon's sunset line (violet, magenta and ember, like the
line under the Horizon taskbar) crosses the screen right through the middle of your
photo, so your photo sits on it like the sun with a warm glow rising behind it. The time
sits in the sky above; below the line the ground darkens so the password box reads on
any wallpaper. While the screen is idle the line is short and the glow low; touch the
mouse or keyboard and the line spreads out to the edges. The Afterglow brand sits
bottom left. Everything that unlocks the screen (PAM, fingerprint, smart card) and
where Plasma puts the password box stay Plasma's own.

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
            anchors.horizontalCenter: parent.horizontalCenter
            // In the sky: its foot a little above the top of your photo's glow.
            y: Math.max(Kirigami.Units.gridUnit, afterglowHorizon.lineY - 130 * afterglowHorizon.u - height)
            width: clockColumn.implicitWidth
            height: clockColumn.implicitHeight

            PlasmaClock.Clock { id: timeSource }

            Column {
                id: clockColumn
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(clock.now, Qt.locale().timeFormat(Locale.ShortFormat).replace(/[: ]?s+/, ""))
                    color: "white"
                    font.family: "Inter"
                    font.weight: Font.Light
                    font.pixelSize: 132 * afterglowHorizon.u
                    font.letterSpacing: -3 * afterglowHorizon.u
                    font.features: ({ "tnum": 1 })
                    layer.enabled: !lockScreenUi.softwareRendering
                    layer.effect: Glow { radius: 24; samples: 33; color: Qt.rgba(0.753, 0.149, 0.827, 0.45); spread: 0.1 }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(clock.now, "dddd, d MMMM")
                    color: Qt.rgba(1, 0.95, 0.92, 0.8)
                    font.family: "Inter"
                    font.pixelSize: 24 * afterglowHorizon.u
                }
            }
        }
'''

HORIZON = r'''        // ---- Afterglow: the Horizon behind the password stack, brand bottom left
        Item {
            id: afterglowHorizon
            anchors.fill: parent
            // Sized from the screen's height, like the login screen.
            readonly property real u: Math.max(0.6, Math.min(lockScreenRoot.height / 1080, lockScreenRoot.width / 1500))
            // Through the middle of your photo (Plasma's avatar is 7 grid units, at the top
            // of the user list); where the login screen and splashes draw it otherwise.
            readonly property real lineY: Math.round(mainBlock.userList.visible
                ? mainStack.y + mainBlock.userList.y + Kirigami.Units.gridUnit * 3.5
                : lockScreenRoot.height * 0.45 + 80)
            // 0 while idle, 1 once you touch the mouse or keyboard (follows the password box).
            readonly property real awake: mainStack.opacity

            // The ground: darker below the line so the password box reads on any wallpaper.
            Rectangle {
                y: afterglowHorizon.lineY
                width: parent.width
                height: parent.height - y
                opacity: afterglowHorizon.awake
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0.04, 0.035, 0.07, 0.55) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.025, 0.05, 0.85) }
                }
            }
            // The sun: warm light rising behind your photo, only in the sky.
            Item {
                width: parent.width
                height: afterglowHorizon.lineY
                clip: true
                visible: !lockScreenUi.softwareRendering
                opacity: 0.35 + 0.65 * afterglowHorizon.awake
                RadialGradient {
                    width: 900 * afterglowHorizon.u; height: 520 * afterglowHorizon.u
                    x: (parent.width - width) / 2
                    y: afterglowHorizon.lineY - height / 2
                    gradient: Gradient {
                        GradientStop { position: 0.00; color: Qt.rgba(0.976, 0.451, 0.086, 0.42) }
                        GradientStop { position: 0.18; color: Qt.rgba(0.753, 0.149, 0.827, 0.30) }
                        GradientStop { position: 0.38; color: Qt.rgba(0.545, 0.361, 0.965, 0.14) }
                        GradientStop { position: 0.50; color: "transparent" }
                    }
                }
            }
            // The line, with light rising off it. Short while idle, edge to edge when awake.
            Item {
                id: afterglowLine
                y: afterglowHorizon.lineY - 6
                width: parent.width
                height: 8
                transform: Scale { origin.x: afterglowLine.width / 2; xScale: 0.45 + 0.55 * afterglowHorizon.awake }
                component Band: Rectangle {
                    width: parent.width
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.00; color: "transparent" }
                        GradientStop { position: 0.10; color: "#8b5cf6" }
                        GradientStop { position: 0.34; color: "#c026d3" }
                        GradientStop { position: 0.50; color: "#f97316" }
                        GradientStop { position: 0.66; color: "#c026d3" }
                        GradientStop { position: 0.90; color: "#8b5cf6" }
                        GradientStop { position: 1.00; color: "transparent" }
                    }
                }
                Band { y: 0; height: 2; opacity: 0.08 }
                Band { y: 2; height: 2; opacity: 0.18 }
                Band { y: 4; height: 2; opacity: 0.32 }
                Band { y: 6; height: 2; opacity: 0.95 }
            }

            Row {
                x: Math.round(64 * afterglowHorizon.u)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 48 * afterglowHorizon.u
                spacing: 14 * afterglowHorizon.u
                opacity: afterglowHorizon.awake * 0.9
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 36 * afterglowHorizon.u; height: width
                    source: "file:///usr/share/plasma/look-and-feel/org.afterglow.desktop/contents/splash/images/logo.png"
                    sourceSize: Qt.size(96, 96)
                    smooth: true
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3 * afterglowHorizon.u
                    Text {
                        text: "AFTERGLOW OS"
                        color: "white"
                        font.family: "Inter"
                        font.pixelSize: 15 * afterglowHorizon.u
                        font.letterSpacing: 5 * afterglowHorizon.u
                    }
                    Text {
                        text: "Imagined by Jones Tech"
                        color: "#fdba74"
                        opacity: 0.7
                        font.family: "Inter"
                        font.pixelSize: 12 * afterglowHorizon.u
                        font.letterSpacing: 1.5 * afterglowHorizon.u
                    }
                }
            }
        }

'''

changes = [
    # 1. Our clock replaces Breeze's (same id and "shadow" property, which the
    #    wallpaper fader uses to fade it).
    (re.compile(r"        Clock \{\n            id: clock\n.*?\n        \}\n", re.S), CLOCK),
    # 2. The Horizon and brand go just before the password stack, so they sit behind
    #    it (your photo covers the middle of the line).
    (re.compile(r"(?=        StackView \{\n            id: mainStack\n)"), HORIZON),
    # 3. Our clock needs the time source.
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
