/*
 * Afterglow goodbye ("cooling ember"): one full-screen window per monitor.
 *
 *   0.0 s  the desktop fades to black
 *   0.6 s  the logo lights up in a violet ring, "See you soon, <name>"
 *   0-3 s  Esc or Cancel stops it
 *   3.0 s  Plasma closes the apps and shuts down; the ring cools to an ember
 *
 * Only the main monitor shows the logo; the others just go dark. If the session is
 * still running long after (an app asking to save its work), the overlay fades away
 * so that question can be seen.
 */
import QtQuick
import QtQuick.Window
import QtQuick.Effects
import QtQml.Models

QtObject {
    id: root

    readonly property bool reboot: goodbye.action === "reboot"
    readonly property int cancelMs: 3000

    // Shared timeline (0..1 each)
    property real dark: 0
    property real lit: 0
    property real cool: 0
    property bool cancelable: true
    property bool leaving: false     // cancelled or gave up: fade everything out

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }
    readonly property color violet: "#a855f7"
    readonly property color magenta: "#d946ef"
    readonly property color ember: "#c2410c"
    readonly property color ringColor: mix(magenta, ember, cool)
    readonly property color glowColor: mix(violet, Qt.color("#9a3412"), cool)

    function cancel() {
        if (!cancelable || leaving) return;
        timeline.stop();
        leaving = true;
        fadeOut.start();
    }

    property var timeline: SequentialAnimation {
        running: true
        NumberAnimation { target: root; property: "dark"; to: 1; duration: 700; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "lit"; to: 1; duration: 900; easing.type: Easing.OutCubic }
        PauseAnimation { duration: root.cancelMs - 1600 }
        ScriptAction { script: { root.cancelable = false; goodbye.go(); } }
        NumberAnimation { target: root; property: "cool"; to: 1; duration: 5000; easing.type: Easing.InOutSine }
    }
    property var fadeOut: ParallelAnimation {
        NumberAnimation { target: root; property: "dark"; to: 0; duration: 500; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "lit"; to: 0; duration: 300 }
        onFinished: goodbye.quit()
    }
    // Still here 25 s after asking? Something is waiting on the user: get out of the way.
    property var giveUp: Timer {
        interval: root.cancelMs + 25000
        running: true
        onTriggered: { root.leaving = true; root.fadeOut.start(); }
    }

    property var windows: Instantiator {
        model: Qt.application.screens
        delegate: Window {
            id: win
            required property var modelData
            readonly property bool main: modelData.name === goodbye.primaryScreen
            readonly property real u: Math.max(0.6, Math.min(height / 1080, width / 1500))

            screen: modelData
            x: modelData.virtualX
            y: modelData.virtualY
            width: modelData.width
            height: modelData.height
            visibility: Window.FullScreen
            flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
            color: "transparent"
            title: "Afterglow"
            visible: true

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: root.dark
            }

            Item {
                id: stage
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -40 * win.u
                width: 220 * win.u
                height: width
                visible: win.main
                opacity: root.lit
                scale: 0.92 + 0.08 * root.lit

                // The ring, with its glow
                Rectangle {
                    id: ring
                    anchors.centerIn: parent
                    width: 170 * win.u
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: Math.max(2, 3 * win.u)
                    border.color: root.ringColor
                    opacity: 1 - 0.55 * root.cool
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        autoPaddingEnabled: true
                        shadowEnabled: true
                        shadowColor: root.glowColor
                        shadowHorizontalOffset: 0
                        shadowVerticalOffset: 0
                        shadowBlur: 1.0
                        blurMax: 48
                        shadowScale: 1.08
                        shadowOpacity: 1 - 0.5 * root.cool
                    }
                }

                Image {
                    anchors.centerIn: parent
                    width: 88 * win.u
                    height: width
                    source: "file:///usr/share/plasma/look-and-feel/org.afterglow.desktop/contents/splash/images/logo.png"
                    sourceSize: Qt.size(256, 256)
                    smooth: true
                    opacity: 1 - 0.6 * root.cool
                }
            }

            Column {
                visible: win.main
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: stage.bottom
                anchors.topMargin: 36 * win.u
                spacing: 14 * win.u
                opacity: root.lit * (1 - 0.4 * root.cool)

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.reboot ? qsTr("Back in a moment")
                                      : goodbye.name ? qsTr("See you soon, %1").arg(goodbye.name) : qsTr("See you soon")
                    color: "white"
                    font.family: "Inter"
                    font.weight: Font.Light
                    font.pixelSize: 34 * win.u
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.cancelable ? qsTr("Press Esc or click to cancel")
                                          : root.reboot ? qsTr("Restarting") : qsTr("Shutting down")
                    color: "#c4b5fd"
                    font.family: "Inter"
                    font.pixelSize: 14 * win.u
                    font.letterSpacing: 1.5 * win.u
                    opacity: 0.8
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.cancelable
                cursorShape: root.cancelable ? Qt.PointingHandCursor : Qt.BlankCursor
                onClicked: root.cancel()
            }
            Item {
                focus: true
                Keys.onEscapePressed: root.cancel()
            }
        }
    }
}
