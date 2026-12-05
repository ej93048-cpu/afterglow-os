import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// One setting as a rounded card: title and plain-words description on the left,
// the control on the right (or below, with `wide: true`).
Rectangle {
    id: root
    property string title
    property string description
    property bool wide: false
    default property alias control: slot.data
    Layout.fillWidth: true
    implicitHeight: grid.implicitHeight + Kirigami.Units.largeSpacing * 3
    radius: 14
    color: Qt.rgba(0.545, 0.361, 0.965, 0.06)
    border.color: Qt.rgba(0.545, 0.361, 0.965, 0.22)
    border.width: 1

    GridLayout {
        id: grid
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 1.5
        columns: root.wide ? 1 : 2
        columnSpacing: Kirigami.Units.largeSpacing * 2
        rowSpacing: Kirigami.Units.largeSpacing
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            QQC2.Label { text: root.title; font.weight: Font.DemiBold; Layout.fillWidth: true; wrapMode: Text.Wrap }
            QQC2.Label {
                text: root.description
                visible: text.length > 0
                opacity: 0.65
                font: Kirigami.Theme.smallFont
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
        }
        RowLayout {
            id: slot
            Layout.alignment: root.wide ? Qt.AlignLeft : (Qt.AlignRight | Qt.AlignVCenter)
            Layout.fillWidth: root.wide
            spacing: Kirigami.Units.smallSpacing
        }
    }
}
