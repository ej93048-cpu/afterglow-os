// One server: status light, name/role/address, and Web UI / SSH / Wake / Shut down buttons.
// Services (apps such as ARM) get the Web UI button only.
// Shut down asks for confirmation inline before anything is sent.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

Rectangle {
    id: card

    property var server: ({})
    property bool online: false
    property bool checked: false     // false until the first status check has come back
    property bool canWake: false
    property bool canShutdown: false
    property bool isService: false   // an app (e.g. ARM), not a machine: web UI only
    property string note: ""         // result of the last wake/shut-down, shown under the address
    property bool noteIsError: false

    property bool confirming: false

    signal openWebUi()
    signal openSsh()
    signal wake()
    signal shutdown()

    readonly property string label: server.name || server.host

    implicitHeight: column.implicitHeight + Kirigami.Units.largeSpacing * 2
    radius: Kirigami.Units.cornerRadius * 2
    color: confirming ? Qt.rgba(Kirigami.Theme.negativeTextColor.r, Kirigami.Theme.negativeTextColor.g,
                                Kirigami.Theme.negativeTextColor.b, 0.08)
                      : Qt.rgba(1, 1, 1, 0.04)
    border.width: 1
    border.color: confirming ? Qt.rgba(Kirigami.Theme.negativeTextColor.r, Kirigami.Theme.negativeTextColor.g,
                                       Kirigami.Theme.negativeTextColor.b, 0.4)
                             : Qt.rgba(1, 1, 1, 0.06)

    // Collapse the confirmation if the server goes offline underneath it.
    onOnlineChanged: if (!online) confirming = false

    ColumnLayout {
        id: column
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            // status light
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                width: Kirigami.Units.gridUnit * 0.6
                height: width
                radius: width / 2
                color: !card.checked ? Kirigami.Theme.disabledTextColor
                     : card.online ? Kirigami.Theme.positiveTextColor
                     : Kirigami.Theme.negativeTextColor
                // soft glow when online
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 2.2
                    height: width
                    radius: width / 2
                    color: parent.color
                    opacity: card.online ? 0.25 : 0
                    z: -1
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: card.label
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: (card.server.role ? card.server.role + " · " : "")
                          + (card.server.host || i18n("no IP address"))
                          + (card.server.discovered ? "" : card.checked ? (card.online ? i18n(" · online") : i18n(" · offline")) : i18n(" · checking…"))
                    font: Kirigami.Theme.smallFont
                    opacity: 0.65
                    elide: Text.ElideRight
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    visible: card.note !== ""
                    text: card.note
                    font: Kirigami.Theme.smallFont
                    color: card.noteIsError ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.highlightColor
                    wrapMode: Text.Wrap
                }
            }

            PlasmaComponents3.ToolButton {
                icon.name: "internet-web-browser"
                text: i18n("Web UI")
                display: PlasmaComponents3.AbstractButton.IconOnly
                enabled: card.online
                // Services only get the button when they actually have a web page.
                visible: !card.isService || !!card.server.webui || Number.isInteger(card.server.port)
                PlasmaComponents3.ToolTip.text: card.isService ? i18n("Open %1", card.label)
                                                               : i18n("Open Proxmox web interface")
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: card.openWebUi()
            }
            PlasmaComponents3.ToolButton {
                icon.name: "utilities-terminal"
                text: i18n("SSH")
                display: PlasmaComponents3.AbstractButton.IconOnly
                enabled: card.online
                visible: !card.isService
                PlasmaComponents3.ToolTip.text: i18n("Open a terminal on %1", card.label)
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: card.openSsh()
            }
            PlasmaComponents3.ToolButton {
                icon.name: "system-shutdown-symbolic"
                text: i18n("Shut down")
                display: PlasmaComponents3.AbstractButton.IconOnly
                visible: card.canShutdown && card.online
                checkable: true
                checked: card.confirming
                PlasmaComponents3.ToolTip.text: i18n("Shut down %1…", card.label)
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: card.confirming = !card.confirming
            }
            PlasmaComponents3.ToolButton {
                icon.name: "system-shutdown-symbolic"
                icon.color: Kirigami.Theme.positiveTextColor
                text: i18n("Wake")
                display: PlasmaComponents3.AbstractButton.TextBesideIcon
                visible: card.canWake && card.checked && !card.online
                PlasmaComponents3.ToolTip.text: i18n("Send a Wake-on-LAN signal to %1", card.label)
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: card.wake()
            }
        }

        // Inline confirmation for Shut down.
        ColumnLayout {
            Layout.fillWidth: true
            visible: card.confirming
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: i18n("Shut down %1 now? Anything running on it will stop.", card.label)
                wrapMode: Text.Wrap
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                visible: !!card.server.shutdownWarning
                text: card.server.shutdownWarning || ""
                color: Kirigami.Theme.neutralTextColor
                font: Kirigami.Theme.smallFont
                wrapMode: Text.Wrap
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                PlasmaComponents3.Button {
                    text: i18n("Cancel")
                    onClicked: card.confirming = false
                }
                PlasmaComponents3.Button {
                    icon.name: "system-shutdown-symbolic"
                    text: i18n("Shut down")
                    onClicked: {
                        card.confirming = false;
                        card.shutdown();
                    }
                }
            }
        }
    }
}
