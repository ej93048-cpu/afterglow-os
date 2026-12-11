/*
 * Afterglow sign-in splash: shown between signing in and the desktop appearing.
 *
 * Picks up exactly where the boot splash left off: the "A" sitting on the Horizon (the
 * violet, magenta and orange sunset line that runs under the Horizon taskbar), with the
 * sun's warm glow swelling behind it. As Plasma starts, the line spreads out to the
 * edges of the screen and the "A" rises a little, like a sunrise; by the time the
 * desktop appears the line runs edge to edge, the way it does along the top bar.
 *
 * Only opacity, width and position animate: next to nothing for the GPU.
 */
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: root
    color: "black"

    property int stage      // set by Plasma: 1 (starting) .. 6 (desktop ready)
    readonly property real progress: Math.min(1, Math.max(0, (stage - 1) / 5))
    readonly property bool animate: Kirigami.Units.longDuration > 1

    // Where the boot splash draws its line (Plymouth centres its 340 px picture at 45%
    // of the screen, with the line 80 px below the centre), so nothing jumps.
    readonly property real lineY: Math.round(height * 0.45 + 80)

    onStageChanged: {
        if (stage === 2) intro.start();
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: 0

        // The sun's glow (same picture as the boot splash's, line at y = 250 of 340).
        Image {
            id: halo
            source: "images/halo.png"
            x: Math.round((root.width - width) / 2)
            y: root.lineY - 250
            width: 800
            height: 340
            opacity: 0.6 + 0.4 * root.progress
            SequentialAnimation on scale {
                loops: Animation.Infinite
                running: root.animate
                NumberAnimation { from: 0.96; to: 1.04; duration: 1400; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.04; to: 0.96; duration: 1400; easing.type: Easing.InOutSine }
            }
        }

        Image {
            id: logo
            anchors.horizontalCenter: parent.horizontalCenter
            // Foot 26 px above the line, rising another 18 px as Plasma gets ready.
            y: root.lineY - 26 - height - 18 * root.progress
            source: "images/logo.png"
            width: 112
            height: 112
            smooth: true
            mipmap: true
            Behavior on y { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
        }

        // The Horizon: it starts as long as the boot splash's and spreads out to both
        // edges of the screen as the stages go by.
        Item {
            id: horizon
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.lineY - 6
            height: 8
            width: Math.max(800, root.width * (0.42 + 0.58 * root.progress))
            Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }

            component Band: Rectangle {
                width: parent.width
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.00; color: "transparent" }
                    GradientStop { position: 0.18; color: "#8b5cf6" }
                    GradientStop { position: 0.36; color: "#c026d3" }
                    GradientStop { position: 0.50; color: "#f97316" }
                    GradientStop { position: 0.64; color: "#c026d3" }
                    GradientStop { position: 0.82; color: "#8b5cf6" }
                    GradientStop { position: 1.00; color: "transparent" }
                }
            }
            // Light rising off the line, then the line itself.
            Band { y: 0; height: 2; opacity: 0.08 }
            Band { y: 2; height: 2; opacity: 0.18 }
            Band { y: 4; height: 2; opacity: 0.32 }
            Band { y: 6; height: 2; opacity: 0.95 }
        }

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: parent.height * 0.06
            source: "images/wordmark.png"
            opacity: 0.6
        }
    }

    OpacityAnimator {
        id: intro
        target: content
        from: 0
        to: 1
        duration: 600
        easing.type: Easing.OutQuad
    }
}
