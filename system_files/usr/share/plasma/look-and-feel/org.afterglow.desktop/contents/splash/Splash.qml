/*
 * Afterglow login splash: shown between signing in and the desktop appearing.
 * Picks up where the boot splash left off: the "A" on black, its violet glow
 * breathing, a thin progress line that fills as Plasma starts, then a quick fade.
 */
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: root
    color: "black"

    property int stage      // set by Plasma: 1 (starting) .. 6 (desktop ready)

    onStageChanged: {
        if (stage === 2) intro.start();
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: 0

        Image {
            id: halo
            anchors.centerIn: logo
            source: "images/halo.png"
            width: logo.width * 2.35
            height: width
            smooth: true
            SequentialAnimation on opacity {
                loops: Animation.Infinite
                running: Kirigami.Units.longDuration > 1
                NumberAnimation { from: 0.35; to: 1.0; duration: 1100; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.0; to: 0.35; duration: 1100; easing.type: Easing.InOutSine }
            }
        }

        Image {
            id: logo
            readonly property real size: Kirigami.Units.gridUnit * 7
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -parent.height * 0.05
            source: "images/logo.png"
            width: size
            height: size
            smooth: true
            mipmap: true
        }

        // Progress: a thin violet line under the logo that fills stage by stage.
        Rectangle {
            id: track
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: logo.bottom
            anchors.topMargin: Kirigami.Units.gridUnit * 3
            width: Kirigami.Units.gridUnit * 10
            height: 3
            radius: 1.5
            color: "#241b3a"
            Rectangle {
                height: parent.height
                radius: parent.radius
                width: parent.width * Math.min(1, Math.max(0, (root.stage - 1) / 5))
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#8b5cf6" }
                    GradientStop { position: 1; color: "#d946ef" }
                }
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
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
