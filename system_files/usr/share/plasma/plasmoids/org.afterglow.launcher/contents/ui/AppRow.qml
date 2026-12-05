// One app (or search result) in a list: icon, name, and a short description.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

MouseArea {
    id: row

    required property int index
    required property var model
    property bool isCurrent: false

    signal activated()
    signal contextRequested()

    implicitHeight: Kirigami.Units.gridUnit * 2.6
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => mouse.button === Qt.RightButton ? contextRequested() : activated()

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: Kirigami.Units.cornerRadius * 2
        readonly property color accent: Kirigami.Theme.highlightColor
        color: Qt.rgba(accent.r, accent.g, accent.b, row.pressed ? 0.35 : 0.18)
        visible: row.containsMouse || row.isCurrent
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.rightMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Icon {
            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            source: row.model.decoration
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: row.model.display
                elide: Text.ElideRight
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                visible: text.length > 0 && text !== row.model.display
                text: row.model.description || ""
                elide: Text.ElideRight
                opacity: 0.6
                font: Kirigami.Theme.smallFont
            }
        }
    }
}
