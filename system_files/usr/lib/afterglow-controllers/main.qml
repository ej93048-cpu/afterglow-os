import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: win
    title: "Afterglow Controllers"
    width: Kirigami.Units.gridUnit * 34
    height: Kirigami.Units.gridUnit * 38
    minimumWidth: Kirigami.Units.gridUnit * 26
    minimumHeight: Kirigami.Units.gridUnit * 26
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None

    readonly property color accent: "#8b5cf6"
    readonly property color magenta: "#d946ef"
    readonly property color warn: "#f59e0b"
    function tint(a) { return Qt.rgba(accent.r, accent.g, accent.b, a) }

    pageStack.initialPage: Kirigami.ScrollablePage {
        padding: Kirigami.Units.largeSpacing * 2

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing * 2

            // ---- header
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "afterglow-controllers"; implicitWidth: Kirigami.Units.iconSizes.large; implicitHeight: implicitWidth }
                ColumnLayout {
                    spacing: 0
                    Kirigami.Heading { text: "Controllers"; level: 1 }
                    QQC2.Label {
                        opacity: 0.7
                        text: backend.controllers.length === 0 ? "None connected"
                            : backend.controllers.length === 1 ? "1 connected" : backend.controllers.length + " connected"
                    }
                }
            }

            // ---- connected controllers
            Repeater {
                model: backend.controllers
                delegate: Rectangle {
                    id: card
                    required property var modelData
                    readonly property var pad: modelData
                    readonly property bool hasBattery: pad.battery !== null && pad.battery !== undefined
                    Layout.fillWidth: true
                    implicitHeight: cardRow.implicitHeight + Kirigami.Units.largeSpacing * 3
                    radius: 14
                    color: win.tint(0.10)
                    border.color: pad.low ? win.warn : win.tint(0.45)

                    RowLayout {
                        id: cardRow
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing * 1.5
                        spacing: Kirigami.Units.largeSpacing * 1.5

                        Rectangle {
                            implicitWidth: Kirigami.Units.iconSizes.large
                            implicitHeight: implicitWidth
                            radius: width / 2
                            color: win.tint(0.22)
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: parent.width * 0.6; height: width
                                source: "input-gaming"
                                color: "white"
                                isMask: true
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Heading { Layout.fillWidth: true; level: 3; text: card.pad.name; elide: Text.ElideRight }
                            QQC2.Label {
                                Layout.fillWidth: true
                                opacity: 0.7
                                elide: Text.ElideRight
                                text: [card.pad.connection, card.pad.batteryText || (card.pad.connection === "Bluetooth" ? "battery unknown" : "")]
                                      .filter(s => s).join("  ·  ")
                            }
                            // battery bar: violet into magenta, amber when low
                            Rectangle {
                                visible: card.hasBattery
                                Layout.fillWidth: true
                                Layout.maximumWidth: Kirigami.Units.gridUnit * 14
                                implicitHeight: 6
                                radius: 3
                                color: Qt.rgba(1, 1, 1, 0.10)
                                Rectangle {
                                    height: parent.height
                                    radius: 3
                                    width: card.hasBattery ? parent.width * Math.max(0.03, card.pad.battery / 100) : 0
                                    Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration } }
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: card.pad.low ? win.warn : win.accent }
                                        GradientStop { position: 1; color: card.pad.low ? win.warn : win.magenta }
                                    }
                                }
                            }
                        }
                        QQC2.BusyIndicator { visible: running; running: backend.busy !== "" && backend.busy === card.pad.path }
                        QQC2.Button {
                            visible: card.pad.path !== ""
                            enabled: backend.busy === ""
                            text: "Disconnect"
                            icon.name: "network-disconnect"
                            onClicked: backend.disconnect(card.pad.path)
                        }
                    }
                }
            }
            Kirigami.PlaceholderMessage {
                visible: backend.controllers.length === 0
                Layout.fillWidth: true
                icon.name: "input-gaming"
                text: "No controllers connected"
                explanation: backend.hasBluetooth
                    ? "Plug one in with a USB cable, or pair one over Bluetooth below."
                    : "Plug one in with a USB cable or its wireless receiver."
            }

            // ---- pairing
            Kirigami.Heading { text: "Pair a controller"; level: 2; Layout.topMargin: Kirigami.Units.largeSpacing }
            QQC2.Label {
                visible: !backend.hasBluetooth
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.75
                text: "This PC has no Bluetooth. Use a USB cable or the controller's own wireless receiver, or add a USB Bluetooth adapter."
            }
            RowLayout {
                visible: backend.hasBluetooth
                spacing: Kirigami.Units.largeSpacing
                QQC2.Button {
                    visible: !backend.bluetoothOn
                    highlighted: true
                    text: "Turn Bluetooth on"
                    icon.name: "network-bluetooth"
                    onClicked: backend.turnOnBluetooth()
                }
                QQC2.Button {
                    visible: backend.bluetoothOn
                    highlighted: !backend.searching
                    text: backend.searching ? "Stop searching" : "Search for controllers"
                    icon.name: backend.searching ? "process-stop" : "edit-find"
                    onClicked: backend.searching ? backend.stopSearch() : backend.search()
                }
                QQC2.BusyIndicator { visible: running; running: backend.searching; implicitHeight: Kirigami.Units.iconSizes.medium }
                QQC2.Label {
                    visible: backend.searching
                    opacity: 0.7
                    text: "Put your controller in pairing mode…"
                }
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: backend.message !== ""
                type: Kirigami.MessageType.Warning
                text: backend.message
            }
            Repeater {
                model: backend.nearby
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon { source: "input-gaming"; implicitWidth: Kirigami.Units.iconSizes.smallMedium; implicitHeight: implicitWidth }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        QQC2.Label { Layout.fillWidth: true; text: modelData.name; elide: Text.ElideRight }
                        QQC2.Label { text: modelData.paired ? "Paired, not connected" : "Ready to pair"; opacity: 0.6; font: Kirigami.Theme.smallFont }
                    }
                    QQC2.BusyIndicator { visible: running; running: backend.busy === modelData.path; implicitHeight: Kirigami.Units.iconSizes.medium }
                    QQC2.Button {
                        enabled: backend.busy === ""
                        highlighted: true
                        text: modelData.paired ? "Connect" : "Pair"
                        onClicked: backend.pair(modelData.path)
                    }
                    QQC2.Button {
                        visible: modelData.paired
                        enabled: backend.busy === ""
                        text: "Forget"
                        onClicked: backend.forget(modelData.path)
                    }
                }
            }
            // how to put each kind of controller in pairing mode
            ColumnLayout {
                visible: backend.hasBluetooth
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: backend.tips
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.largeSpacing
                        QQC2.Label {
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                            Layout.alignment: Qt.AlignTop
                            text: modelData.brand
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                        }
                        QQC2.Label { Layout.fillWidth: true; text: modelData.text; wrapMode: Text.Wrap; opacity: 0.75 }
                    }
                }
            }

            // ---- button layout
            Kirigami.Heading { text: "Buttons"; level: 2; Layout.topMargin: Kirigami.Units.largeSpacing }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.75
                text: "Remap buttons, swap A/B for Nintendo-style layouts and set up gyro aiming with Steam Input. It works in every game you start from Steam, including Heroic games added to Steam."
            }
            QQC2.Button {
                text: "Open Steam controller settings"
                icon.name: "steam"
                onClicked: backend.openSteamControllerSettings()
            }

            // ---- taskbar pill
            Kirigami.Heading { text: "Battery alerts"; level: 2; Layout.topMargin: Kirigami.Units.largeSpacing }
            QQC2.Switch {
                text: "Show a pill above the taskbar when a controller connects or runs low"
                checked: backend.pill
                onToggled: backend.setPill(checked)
            }
            RowLayout {
                enabled: backend.pill
                spacing: Kirigami.Units.largeSpacing
                QQC2.Label { text: "Warn when the battery is at" }
                QQC2.ComboBox {
                    id: lowBox
                    readonly property var values: [10, 15, 20, 25, 30]
                    model: values.map(v => v + "%")
                    currentIndex: Math.max(0, values.indexOf(backend.low))
                    onActivated: index => backend.setLow(values[index])
                }
            }
            Item { implicitHeight: Kirigami.Units.largeSpacing }
        }
    }
}
