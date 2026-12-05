// Round glass button with an icon and a label underneath; glows violet on hover.
import QtQuick
import Qt5Compat.GraphicalEffects

Item {
    id: btn
    property real u: 1
    property color accent: "#8b5cf6"
    property string label: ""
    property string icon: ""
    signal clicked()

    width: 76 * u
    height: 84 * u

    Rectangle {
        id: circle
        width: 52 * btn.u; height: width
        radius: width / 2
        anchors.horizontalCenter: parent.horizontalCenter
        color: area.containsMouse ? Qt.rgba(0.545, 0.361, 0.965, 0.35) : Qt.rgba(0.07, 0.06, 0.11, 0.55)
        border.width: 1
        border.color: area.containsMouse ? btn.accent : Qt.rgba(1, 1, 1, 0.16)
        scale: area.pressed ? 0.93 : 1
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on scale { NumberAnimation { duration: 100 } }
        layer.enabled: area.containsMouse
        layer.effect: Glow { radius: 14; samples: 21; color: Qt.rgba(0.545, 0.361, 0.965, 0.6) }
        Image {
            anchors.centerIn: parent
            width: 22 * btn.u; height: width
            source: btn.icon
            sourceSize: Qt.size(44, 44)
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: circle.bottom
        anchors.topMargin: 8 * btn.u
        text: btn.label
        color: Qt.rgba(1, 1, 1, area.containsMouse ? 1 : 0.75)
        font.family: "Inter"
        font.pixelSize: 13 * btn.u
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
