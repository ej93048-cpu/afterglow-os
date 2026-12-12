import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

// A sidebar place: icon and name, with the ember marker when it's the open one.
QQC2.AbstractButton {
    id: s
    property string label: ""
    property string iconName: ""
    property bool current: false
    property string dropPath: ""
    Layout.fillWidth: true
    Layout.leftMargin: 10
    Layout.rightMargin: 10
    implicitHeight: 34
    hoverEnabled: true
    Accessible.name: label

    background: Rectangle {
        radius: 8
        color: s.current ? Qt.rgba(0.976, 0.451, 0.086, 0.12) : s.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
        Rectangle {
            visible: s.current
            x: 0; y: 9
            width: 2; height: parent.height - 18
            radius: 1
            color: win.ember
        }
    }
    contentItem: RowLayout {
        spacing: 10
        Item { implicitWidth: 0 }
        Ico { name: s.iconName; size: 16 }
        Text { Layout.fillWidth: true; text: s.label; color: s.current ? "white" : "#d8d4e8"; font.pixelSize: 13; elide: Text.ElideRight }
    }
}
