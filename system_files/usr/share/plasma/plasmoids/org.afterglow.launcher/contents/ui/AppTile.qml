// A pinned app: big icon with its name underneath.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

MouseArea {
    id: tile

    required property int index
    required property var model
    property bool isCurrent: false

    signal activated()
    signal contextRequested()

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => mouse.button === Qt.RightButton ? contextRequested() : activated()

    Rectangle {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        radius: Kirigami.Units.cornerRadius * 2
        readonly property color accent: Kirigami.Theme.highlightColor
        color: Qt.rgba(accent.r, accent.g, accent.b, tile.pressed ? 0.35 : 0.18)
        border.width: 1
        border.color: Qt.rgba(accent.r, accent.g, accent.b, 0.6)
        visible: tile.containsMouse || tile.isCurrent
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.largeSpacing * 2
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.iconSizes.large
            Layout.preferredHeight: Kirigami.Units.iconSizes.large
            source: tile.model.decoration
            active: tile.containsMouse
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: tile.model.display
            elide: Text.ElideRight
            maximumLineCount: 2
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
        }
    }
}
