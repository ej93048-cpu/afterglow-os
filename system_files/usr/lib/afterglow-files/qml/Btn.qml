import QtQuick
import QtQuick.Controls as QQC2

// Afterglow Files' button: quiet (glass), primary (ember) or an icon alone.
QQC2.AbstractButton {
    id: b
    property string iconName: ""
    property bool primary: false
    property bool active: false        // a toggle that's on
    property string tip: ""
    property int iconSize: 16
    implicitHeight: 34
    implicitWidth: text ? row.implicitWidth + 28 : implicitHeight
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    opacity: enabled ? 1 : 0.4
    Accessible.name: text || tip

    background: Rectangle {
        radius: b.text ? 9 : 8
        color: b.primary ? (b.down ? "#ea580c" : b.hovered ? "#fb923c" : win.ember)
             : b.active ? Qt.rgba(0.976, 0.451, 0.086, 0.16)
             : b.down ? Qt.rgba(1, 1, 1, 0.12) : b.hovered ? Qt.rgba(1, 1, 1, 0.08)
             : (b.text ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
        border.width: b.visualFocus ? 1 : 0
        border.color: win.ember
        Behavior on color { ColorAnimation { duration: 90 } }
    }
    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8
            Ico {
                anchors.verticalCenter: parent.verticalCenter
                visible: b.iconName !== ""
                name: b.iconName
                size: b.iconSize
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: b.text !== ""
                text: b.text
                font.pixelSize: 12
                font.weight: b.primary ? Font.DemiBold : Font.Normal
                color: b.primary ? "#1a0b02" : b.active ? "#fed7aa" : win.textColor
            }
        }
    }
    QQC2.ToolTip.visible: tip !== "" && hovered
    QQC2.ToolTip.text: tip
    QQC2.ToolTip.delay: 600
}
