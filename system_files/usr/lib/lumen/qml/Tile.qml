import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// A big home-page tile.
QQC2.AbstractButton {
    id: root
    property string iconName
    property string title
    property string subtitle
    property bool outlined: false
    Layout.fillWidth: true
    Layout.preferredHeight: Kirigami.Units.gridUnit * 6.5
    hoverEnabled: true
    Accessible.name: title
    Accessible.description: subtitle

    background: Rectangle {
        radius: 18
        color: Qt.rgba(0.545, 0.361, 0.965, root.outlined ? 0.02 : (root.hovered ? 0.16 : 0.08))
        border.width: root.visualFocus ? 2 : 1
        border.color: Qt.rgba(0.545, 0.361, 0.965, root.hovered || root.visualFocus ? 0.75 : 0.25)
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        IconBubble { name: root.iconName; muted: root.outlined }
        Item { Layout.fillHeight: true }
        QQC2.Label {
            text: root.title
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
            font.weight: Font.DemiBold
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        QQC2.Label {
            text: root.subtitle
            opacity: 0.65
            font: Kirigami.Theme.smallFont
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
    }
    leftPadding: Kirigami.Units.largeSpacing * 1.5
    rightPadding: leftPadding
    topPadding: leftPadding
    bottomPadding: leftPadding
}
