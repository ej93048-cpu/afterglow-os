import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: win
    title: "Lumen"
    width: Kirigami.Units.gridUnit * 50
    height: Kirigami.Units.gridUnit * 40
    minimumWidth: Kirigami.Units.gridUnit * 26
    minimumHeight: Kirigami.Units.gridUnit * 26
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
    pageStack.columnView.columnResizeMode: Kirigami.ColumnView.SingleColumn

    // Afterglow colours
    readonly property color accent: "#8b5cf6"
    readonly property color magenta: "#d946ef"
    function tint(a) { return Qt.rgba(accent.r, accent.g, accent.b, a) }

    pageStack.initialPage: HomePage {}

    Component { id: displayPage; DisplayPage {} }
    Component { id: gamesPage; GamesPage {} }

    function openPage(name) {
        while (pageStack.depth > 1) pageStack.pop()
        if (name === "display") pageStack.push(displayPage)
        else if (name === "games") pageStack.push(gamesPage)
    }
    function openItem(item) {
        if (item.page) openPage(item.page)
        else backend.openItem(item)
    }

    Component.onCompleted: if (startPage) openPage(startPage)

    // ---- "Keep these display settings?" (reverts by itself, like KDE)
    QQC2.Popup {
        id: keep
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        closePolicy: QQC2.Popup.NoAutoClose
        visible: backend.revertSeconds > 0
        padding: Kirigami.Units.largeSpacing * 2
        width: Math.min(win.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 24)
        background: Rectangle {
            radius: 18
            color: Kirigami.Theme.backgroundColor
            border.color: win.tint(0.6)
            border.width: 1
        }
        contentItem: ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Rectangle {
                    implicitWidth: Kirigami.Units.gridUnit * 3; implicitHeight: implicitWidth; radius: width / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: win.accent }
                        GradientStop { position: 1; color: win.magenta }
                    }
                    QQC2.Label {
                        anchors.centerIn: parent
                        text: backend.revertSeconds
                        color: "white"
                        font.pixelSize: parent.height * 0.42
                        font.weight: Font.Bold
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Kirigami.Heading { text: "Keep these display settings?"; level: 3; Layout.fillWidth: true; wrapMode: Text.Wrap }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: 0.75
                        text: "If you can't see this properly, just wait: your old settings come back in "
                              + backend.revertSeconds + (backend.revertSeconds === 1 ? " second." : " seconds.")
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                QQC2.Button { text: "Go back"; icon.name: "edit-undo"; onClicked: backend.revertDisplay() }
                QQC2.Button { text: "Keep"; icon.name: "dialog-ok"; highlighted: true; onClicked: backend.keepDisplay() }
            }
        }
    }
}
