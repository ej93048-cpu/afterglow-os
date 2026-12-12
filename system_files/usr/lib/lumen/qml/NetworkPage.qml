import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Wi-Fi networks in range (join, leave, forget), cable and VPN.
Kirigami.ScrollablePage {
    id: page
    title: "Network"
    padding: Kirigami.Units.largeSpacing * 3
    readonly property var wifi: backend.status.wifi || ({ available: false, enabled: false, ssid: "" })
    property string asking: ""        // network whose password field is open
    property string error: ""

    Component.onCompleted: { backend.refreshStatus(); backend.refreshNetworks() }
    Timer { interval: 15000; repeat: true; running: page.visible && page.wifi.enabled; onTriggered: backend.refreshNetworks() }
    Connections {
        target: backend
        function onNetworkMessage(m) { page.error = m }
    }

    function bars(signal) {
        return signal > 75 ? "network-wireless-signal-excellent-symbolic"
             : signal > 50 ? "network-wireless-signal-good-symbolic"
             : signal > 25 ? "network-wireless-signal-ok-symbolic" : "network-wireless-signal-weak-symbolic"
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader {
            title: "Network"
            subtitle: page.wifi.wired ? "Connected by cable" : page.wifi.ssid ? "Connected to " + page.wifi.ssid : "Not connected"
            icon: "network-wireless-symbolic"
            QQC2.ToolButton {
                icon.name: "view-refresh-symbolic"; text: "Look again"
                display: QQC2.AbstractButton.IconOnly
                QQC2.ToolTip.text: text; QQC2.ToolTip.visible: hovered
                enabled: !backend.scanning
                onClicked: backend.refreshNetworks()
            }
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: page.error.length > 0
            type: Kirigami.MessageType.Error
            text: page.error
            showCloseButton: true
            onVisibleChanged: if (!visible) page.error = ""
        }

        // ---- cable
        Repeater {
            model: backend.wiredPorts
            delegate: SettingRow {
                required property var modelData
                title: "Ethernet"
                description: modelData.connected ? "Connected" + (modelData.name ? " (" + modelData.name + ")" : "") : "Cable not plugged in"
                Kirigami.Icon { source: modelData.connected ? "network-wired-activated" : "network-wired-disconnected"; implicitWidth: Kirigami.Units.iconSizes.smallMedium; implicitHeight: implicitWidth }
            }
        }

        // ---- Wi-Fi
        SettingRow {
            visible: page.wifi.available
            title: "Wi-Fi"
            description: page.wifi.enabled ? "Pick a network below to join it" : "Off"
            QQC2.Switch { checked: page.wifi.enabled; onToggled: backend.setWifiEnabled(checked) }
        }

        RowLayout {
            visible: page.wifi.enabled
            Layout.topMargin: Kirigami.Units.largeSpacing
            Kirigami.Heading { text: "Networks nearby"; level: 4; Layout.fillWidth: true }
            QQC2.BusyIndicator { running: backend.scanning; visible: running; implicitWidth: Kirigami.Units.iconSizes.smallMedium; implicitHeight: implicitWidth }
        }
        QQC2.Label {
            visible: page.wifi.enabled && !backend.scanning && backend.networks.length === 0
            text: "No networks found yet."
            opacity: 0.7
        }

        Repeater {
            model: page.wifi.enabled ? backend.networks : []
            delegate: ColumnLayout {
                id: net
                required property var modelData
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                ChoiceRow {
                    iconName: page.bars(net.modelData.signal)
                    title: net.modelData.ssid
                    description: net.modelData.active ? "Connected" : backend.joining === net.modelData.ssid ? "Joining…"
                               : net.modelData.known ? "Saved" : net.modelData.secure ? "Needs a password" : "Open network"
                    checked: net.modelData.active
                    busy: backend.joining === net.modelData.ssid
                    onClicked: {
                        if (net.modelData.active) return
                        page.error = ""
                        if (net.modelData.secure && !net.modelData.known) page.asking = net.modelData.ssid
                        else backend.joinWifi(net.modelData.ssid, "")
                    }
                    Kirigami.Icon {
                        visible: net.modelData.secure
                        source: "object-locked-symbolic"
                        implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth
                        opacity: 0.6
                    }
                    QQC2.Button {
                        visible: net.modelData.active
                        text: "Disconnect"
                        flat: true
                        onClicked: backend.leaveWifi()
                    }
                    QQC2.ToolButton {
                        visible: net.modelData.known
                        icon.name: "edit-delete-symbolic"
                        text: "Forget this network"
                        display: QQC2.AbstractButton.IconOnly
                        QQC2.ToolTip.text: text; QQC2.ToolTip.visible: hovered
                        onClicked: backend.forgetWifi(net.modelData.ssid)
                    }
                }

                // password, under the network it's for
                RowLayout {
                    visible: page.asking === net.modelData.ssid
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.gridUnit * 2
                    Kirigami.PasswordField {
                        id: pw
                        Layout.fillWidth: true
                        placeholderText: "Password for " + net.modelData.ssid
                        onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                        onAccepted: join.clicked()
                    }
                    QQC2.Button {
                        id: join
                        text: "Join"
                        highlighted: true
                        enabled: pw.text.length >= 8
                        onClicked: { backend.joinWifi(net.modelData.ssid, pw.text); pw.text = ""; page.asking = "" }
                    }
                    QQC2.Button { text: "Cancel"; flat: true; onClicked: page.asking = "" }
                }
            }
        }

        // ---- VPN
        Kirigami.Heading { text: "VPN"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing; visible: backend.vpnList.length > 0 }
        Repeater {
            model: backend.vpnList
            delegate: SettingRow {
                required property var modelData
                title: modelData.name
                description: modelData.active ? "Connected" : "Off"
                QQC2.Switch { checked: modelData.active; onToggled: backend.setVpn(modelData.name, checked) }
            }
        }

        MoreLink { kcm: "kcm_networkmanagement"; label: "Add a VPN, hidden networks, hotspot and advanced options" }
    }
}
