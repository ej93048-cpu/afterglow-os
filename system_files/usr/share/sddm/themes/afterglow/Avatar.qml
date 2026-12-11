// A user's photo in a circle. The selected user sits on the horizon like the sun: a slowly
// turning violet, magenta and ember ring with a warm glow. Others are smaller and dimmed.
// No photo: the first letter of the name.
import QtQuick
import Qt5Compat.GraphicalEffects

Item {
    id: avatar
    property bool selected: false
    property string source: ""
    property string initial: "?"
    property real u: 1
    property color accent: "#8b5cf6"
    property color accent2: "#d946ef"
    property color ember: "#f97316"
    signal clicked()

    readonly property real size: (selected ? 118 : 64) * u
    readonly property bool hasPhoto: photo.status === Image.Ready && source.indexOf("/sddm/faces/") < 0

    Item {
        id: disc
        width: avatar.size; height: width
        anchors.centerIn: parent
        anchors.verticalCenterOffset: selected ? 0 : 10 * avatar.u
        opacity: selected ? 1 : (area.containsMouse ? 0.9 : 0.55)
        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 200 } }

        // Glowing ring (selected only)
        Item {
            id: ring
            anchors.centerIn: parent
            width: parent.width + 14 * avatar.u; height: width
            visible: avatar.selected
            ConicalGradient {
                id: conic
                anchors.fill: parent
                visible: false
                angle: 0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: avatar.accent }
                    GradientStop { position: 0.33; color: avatar.accent2 }
                    GradientStop { position: 0.5; color: avatar.ember }
                    GradientStop { position: 0.67; color: avatar.accent2 }
                    GradientStop { position: 1.0; color: avatar.accent }
                }
                NumberAnimation on angle { from: 0; to: 360; duration: 9000; loops: Animation.Infinite }
            }
            Rectangle {
                id: ringMask
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: 3 * avatar.u
                visible: false
            }
            OpacityMask { id: ringShape; anchors.fill: parent; source: conic; maskSource: ringMask }
            Glow {
                anchors.fill: parent
                source: ringShape
                radius: 16; samples: 25; spread: 0.2
                color: Qt.rgba(0.851, 0.275, 0.937, 0.75)
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation { from: 0.5; to: 1; duration: 2200; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1; to: 0.5; duration: 2200; easing.type: Easing.InOutSine }
                }
            }
        }

        // Photo or initial
        Rectangle {
            id: fallback
            anchors.fill: parent
            radius: width / 2
            visible: !avatar.hasPhoto
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.darker(avatar.accent, 1.3) }
                GradientStop { position: 1; color: Qt.darker(avatar.accent2, 1.6) }
            }
            Text {
                anchors.centerIn: parent
                text: avatar.initial
                color: "white"
                font.family: "Inter"
                font.weight: Font.DemiBold
                font.pixelSize: parent.width * 0.42
            }
        }
        Image {
            id: photo
            anchors.fill: parent
            source: avatar.source ? (avatar.source.indexOf("/") === 0 ? "file://" + avatar.source : avatar.source) : ""
            sourceSize: Qt.size(256, 256)
            fillMode: Image.PreserveAspectCrop
            visible: false
            cache: false
        }
        OpacityMask {
            anchors.fill: parent
            visible: avatar.hasPhoto
            source: photo
            maskSource: Rectangle { width: disc.width; height: disc.height; radius: width / 2 }
        }
    }

    MouseArea {
        id: area
        anchors.fill: disc
        hoverEnabled: true
        cursorShape: avatar.selected ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: avatar.clicked()
    }
}
