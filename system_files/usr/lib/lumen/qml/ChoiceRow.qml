import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// One of a few choices (a sound output, a power mode...): the chosen one is lit.
QQC2.AbstractButton {
    id: root
    property string iconName
    property string title
    property string description
    property bool busy: false
    checkable: false
    default property alias extra: extraSlot.data
    Layout.fillWidth: true
    implicitHeight: Math.max(Kirigami.Units.gridUnit * 3, row.implicitHeight + Kirigami.Units.largeSpacing * 2)
    hoverEnabled: true
    Accessible.role: Accessible.RadioButton
    Accessible.name: title
    Accessible.checked: checked

    background: Rectangle {
        radius: 14
        color: root.checked ? Qt.rgba(0.545, 0.361, 0.965, 0.18) : Qt.rgba(0.545, 0.361, 0.965, root.hovered ? 0.10 : 0.05)
        border.width: root.visualFocus ? 2 : 1
        border.color: Qt.rgba(0.545, 0.361, 0.965, root.checked || root.visualFocus ? 0.8 : 0.2)
    }
    contentItem: RowLayout {
        id: row
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            visible: root.iconName.length > 0
            source: root.iconName
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: implicitWidth
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            QQC2.Label { text: root.title; font.weight: root.checked ? Font.DemiBold : Font.Normal; Layout.fillWidth: true; elide: Text.ElideRight }
            QQC2.Label { text: root.description; visible: text.length > 0; opacity: 0.65; font: Kirigami.Theme.smallFont; Layout.fillWidth: true; wrapMode: Text.Wrap }
        }
        RowLayout { id: extraSlot; spacing: Kirigami.Units.smallSpacing }
        QQC2.BusyIndicator { visible: root.busy; running: visible; implicitWidth: Kirigami.Units.iconSizes.smallMedium; implicitHeight: implicitWidth }
        Kirigami.Icon {
            visible: root.checked && !root.busy
            source: "checkmark-symbolic"
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: implicitWidth
            isMask: true
            color: "#fb923c"
        }
    }
    leftPadding: Kirigami.Units.largeSpacing * 1.5
    rightPadding: leftPadding
}
