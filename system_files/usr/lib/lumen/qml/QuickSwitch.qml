import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// A switch card on Home: lit violet-to-magenta when on, like Quick Settings on the taskbar.
QQC2.AbstractButton {
    id: root
    property string iconName
    property string label
    property string detail
    property bool on: false
    signal switched(bool value)
    Layout.fillWidth: true
    Layout.preferredHeight: Kirigami.Units.gridUnit * 3.4
    hoverEnabled: true
    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.checked: on
    onClicked: switched(!on)

    background: Rectangle {
        radius: 14
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.on ? "#7c4ff0" : Qt.rgba(1, 1, 1, root.hovered ? 0.08 : 0.05) }
            GradientStop { position: 1; color: root.on ? "#c23fd9" : Qt.rgba(1, 1, 1, root.hovered ? 0.08 : 0.05) }
        }
        border.width: root.visualFocus ? 2 : 1
        border.color: root.on ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0.545, 0.361, 0.965, root.visualFocus ? 0.9 : 0.22)
    }
    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: root.iconName
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: implicitWidth
            isMask: true
            color: "white"
        }
        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true
            QQC2.Label { text: root.label; color: "white"; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
            QQC2.Label { text: root.detail; color: root.on ? Qt.rgba(1, 1, 1, 0.85) : "#9a96b3"; font: Kirigami.Theme.smallFont; elide: Text.ElideRight; Layout.fillWidth: true }
        }
    }
    leftPadding: Kirigami.Units.largeSpacing * 1.4
    rightPadding: Kirigami.Units.largeSpacing
}
