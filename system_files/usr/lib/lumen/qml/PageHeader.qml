import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Title row for our pages: back button, gradient icon, title and a short line under it.
RowLayout {
    id: root
    property string title
    property string subtitle
    property string icon
    property bool back: false
    default property alias extra: extraSlot.data
    Layout.fillWidth: true
    spacing: Kirigami.Units.largeSpacing

    QQC2.ToolButton {
        visible: root.back
        icon.name: "go-previous"
        display: QQC2.AbstractButton.IconOnly
        text: "Back"
        QQC2.ToolTip.text: text
        QQC2.ToolTip.visible: hovered
        onClicked: applicationWindow().openPage("home")
    }
    IconBubble { name: root.icon; size: Kirigami.Units.gridUnit * 2.6 }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        Kirigami.Heading { text: root.title; level: 1; Layout.fillWidth: true; elide: Text.ElideRight }
        QQC2.Label {
            text: root.subtitle
            visible: text.length > 0
            opacity: 0.7
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
    }
    RowLayout { id: extraSlot }
}
