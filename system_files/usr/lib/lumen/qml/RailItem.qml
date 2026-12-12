import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// One entry in the rail. The open page glows violet; things that open another window
// (an Afterglow app or a KDE module) carry a small arrow instead.
QQC2.AbstractButton {
    id: root
    property var item: ({})
    property bool active: false
    readonly property bool opensWindow: !item.page
    implicitHeight: Kirigami.Units.gridUnit * (item.more ? 1.8 : 2.2)
    hoverEnabled: true
    Accessible.name: item.name + (opensWindow ? ", opens in its own window" : "")

    background: Rectangle {
        radius: 8
        color: root.active ? Qt.rgba(0.976, 0.451, 0.086, 0.12)
             : root.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: "#f97316"
        Behavior on color { ColorAnimation { duration: 120 } }

        // the ember dot of the open page
        Rectangle {
            visible: root.active
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: Kirigami.Units.largeSpacing
            width: 6; height: 6; radius: 3
            color: "#fb923c"
        }
    }
    contentItem: RowLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            visible: !root.item.more
            source: root.item.icon || "preferences-system"
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: implicitWidth
            isMask: true
            color: root.active ? "#fdba74" : "#ece9f5"
        }
        QQC2.Label {
            text: root.item.name || ""
            color: root.active ? "#ffffff" : (root.item.more ? "#a8a2bd" : "#ece9f5")
            font.weight: root.active ? Font.DemiBold : Font.Normal
            font.pointSize: root.item.more ? Kirigami.Theme.smallFont.pointSize * 1.08 : Kirigami.Theme.defaultFont.pointSize
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Kirigami.Icon {
            visible: root.opensWindow && root.hovered
            source: "window-new-symbolic"
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: implicitWidth
            isMask: true
            color: "#9a96b3"
        }
    }
    leftPadding: Kirigami.Units.largeSpacing * (item.more ? 1.6 : 1)
    rightPadding: Kirigami.Units.largeSpacing * 2
}
