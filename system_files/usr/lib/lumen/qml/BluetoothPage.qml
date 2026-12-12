import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Your Bluetooth devices, and new ones to pair. Pairing questions ("Does this code
// match?") are asked by Plasma's own Bluetooth helper, as before.
Kirigami.ScrollablePage {
    id: page
    title: "Bluetooth"
    padding: Kirigami.Units.largeSpacing * 3
    property string error: ""
    readonly property var mine: backend.devices.filter(d => d.paired)
    readonly property var nearby: backend.devices.filter(d => !d.paired)

    Component.onCompleted: backend.refreshDevices()
    Component.onDestruction: if (backend.searching) backend.setSearching(false)
    Connections {
        target: backend
        function onBluetoothMessage(m) { page.error = m }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader { title: "Bluetooth"; subtitle: "Headphones, controllers and other devices"; icon: "network-bluetooth-symbolic" }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: page.error.length > 0
            type: Kirigami.MessageType.Error
            text: page.error
            showCloseButton: true
            onVisibleChanged: if (!visible) page.error = ""
        }

        QQC2.Label {
            visible: !backend.hasBluetooth
            text: "This PC has no Bluetooth adapter. A small USB Bluetooth dongle adds it."
            wrapMode: Text.Wrap
            opacity: 0.75
            Layout.fillWidth: true
        }

        SettingRow {
            visible: backend.hasBluetooth
            title: "Bluetooth"
            description: backend.bluetoothOn ? "On. Your devices connect by themselves." : "Off"
            QQC2.Switch { checked: backend.bluetoothOn; onToggled: backend.setBluetoothEnabled(checked) }
        }

        Kirigami.Heading { text: "Your devices"; level: 4; visible: backend.bluetoothOn && page.mine.length > 0; Layout.topMargin: Kirigami.Units.largeSpacing }
        Repeater {
            model: backend.bluetoothOn ? page.mine : []
            delegate: ChoiceRow {
                required property var modelData
                iconName: modelData.icon
                title: modelData.name
                description: modelData.kind + (modelData.connected ? " · Connected" : " · Not connected")
                             + (modelData.battery >= 0 ? " · Battery " + modelData.battery + "%" : "")
                checked: modelData.connected
                busy: backend.btBusy === modelData.path
                onClicked: if (!modelData.connected && backend.btBusy === "") backend.connectDevice(modelData.path)
                QQC2.Button {
                    text: modelData.connected ? "Disconnect" : "Connect"
                    flat: true
                    enabled: backend.btBusy === ""
                    onClicked: modelData.connected ? backend.disconnectDevice(modelData.path) : backend.connectDevice(modelData.path)
                }
                QQC2.ToolButton {
                    icon.name: "edit-delete-symbolic"
                    text: "Forget " + modelData.name
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: text; QQC2.ToolTip.visible: hovered
                    enabled: backend.btBusy === ""
                    onClicked: backend.forgetDevice(modelData.path)
                }
            }
        }

        RowLayout {
            visible: backend.bluetoothOn
            Layout.topMargin: Kirigami.Units.largeSpacing
            Kirigami.Heading { text: "Add a device"; level: 4; Layout.fillWidth: true }
            QQC2.BusyIndicator { running: backend.searching; visible: running; implicitWidth: Kirigami.Units.iconSizes.smallMedium; implicitHeight: implicitWidth }
            QQC2.Button {
                text: backend.searching ? "Stop looking" : "Look for devices"
                icon.name: backend.searching ? "media-playback-stop-symbolic" : "edit-find-symbolic"
                highlighted: !backend.searching
                onClicked: backend.setSearching(!backend.searching)
            }
        }
        QQC2.Label {
            visible: backend.bluetoothOn && backend.searching && page.nearby.length === 0
            text: "Put your device in pairing mode. It shows up here in a few seconds."
            opacity: 0.7
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Repeater {
            model: backend.bluetoothOn ? page.nearby : []
            delegate: ChoiceRow {
                required property var modelData
                iconName: modelData.icon
                title: modelData.name
                description: modelData.kind + " · Click to pair"
                busy: backend.btBusy === modelData.path
                enabled: backend.btBusy === ""
                onClicked: backend.connectDevice(modelData.path)
            }
        }

        RowLayout {
            Layout.topMargin: Kirigami.Units.largeSpacing
            QQC2.Button {
                flat: true
                text: "Game controllers and their batteries"
                icon.name: "input-gamepad-symbolic"
                onClicked: backend.launchApp("org.afterglow.Controllers")
            }
            MoreLink { kcm: "kcm_bluetooth"; label: "Advanced Bluetooth options"; Layout.topMargin: 0 }
        }
    }
}
