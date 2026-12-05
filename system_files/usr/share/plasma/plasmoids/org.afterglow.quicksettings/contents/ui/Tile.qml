// A Quick Settings toggle tile: icon + name + state line; violet when on.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

MouseArea {
    id: tile
    property string icon
    property string title
    property string subtitle
    property bool on: false
    property bool available: true
    signal toggled()

    enabled: available
    opacity: available ? 1 : 0.45
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    implicitHeight: Kirigami.Units.gridUnit * 3.4
    onClicked: toggled()

    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.cornerRadius * 2.5
        color: tile.on ? Qt.rgba(0.545, 0.361, 0.965, tile.containsMouse ? 0.95 : 0.85)
                       : Qt.rgba(1, 1, 1, tile.containsMouse ? 0.10 : 0.06)
        border.width: 1
        border.color: tile.on ? Qt.rgba(0.85, 0.8, 1, 0.35) : Qt.rgba(1, 1, 1, 0.08)
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
    }
    RowLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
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
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: tile.title
                font.weight: Font.DemiBold
                color: tile.on ? "white" : Kirigami.Theme.textColor
                elide: Text.ElideRight
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: tile.subtitle
                font: Kirigami.Theme.smallFont
                color: tile.on ? "white" : Kirigami.Theme.textColor
                opacity: 0.75
                elide: Text.ElideRight
                visible: text.length > 0
            }
        }
    }
}
