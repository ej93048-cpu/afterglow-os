// A control centre tile: icon, name and state; blue when on.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami

MouseArea {
    id: tile
    property string icon
    property string title
    property string subtitle
    property bool on: false
    property bool available: true
    signal toggled()

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: Kirigami.Units.gridUnit * 3.2
    enabled: available
    opacity: available ? 1 : 0.45
    hoverEnabled: true
    activeFocusOnTab: true
    onClicked: toggled()
    Keys.onSpacePressed: toggled()
    Keys.onReturnPressed: toggled()
    Accessible.role: Accessible.Button
    Accessible.name: title + ", " + subtitle

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: tile.on ? (tile.containsMouse ? "#447da8" : "#3a6d94") : Qt.rgba(1, 1, 1, tile.containsMouse ? 0.11 : 0.06)
        border.width: tile.activeFocus ? 2 : 0
        border.color: "#7fb2d9"
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
    }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
        anchors.rightMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: tile.icon
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: implicitWidth
            color: tile.on ? "white" : Kirigami.Theme.textColor
            isMask: true
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            PC3.Label {
                Layout.fillWidth: true
                text: tile.title
                font.weight: Font.Medium
                color: tile.on ? "white" : Kirigami.Theme.textColor
                elide: Text.ElideRight
            }
            PC3.Label {
                Layout.fillWidth: true
                visible: text !== ""
                text: tile.subtitle
                font: Kirigami.Theme.smallFont
                color: tile.on ? "white" : Kirigami.Theme.textColor
                opacity: 0.75
                elide: Text.ElideRight
            }
        }
    }
}
