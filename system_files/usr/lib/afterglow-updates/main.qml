import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: win
    title: "Afterglow Updates"
    width: Kirigami.Units.gridUnit * 34
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 26
    minimumHeight: Kirigami.Units.gridUnit * 26
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None

    readonly property color accent: "#8b5cf6"
    readonly property int pending: (backend.osUpdate ? 1 : 0) + backend.apps.length

    pageStack.initialPage: Kirigami.ScrollablePage {
        id: page
        padding: Kirigami.Units.largeSpacing * 2

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing * 2

            // ---- header
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "afterglow-updates"; implicitWidth: Kirigami.Units.iconSizes.large; implicitHeight: implicitWidth }
                ColumnLayout {
                    spacing: 0
                    Kirigami.Heading { text: "Afterglow Updates"; level: 1 }
                    QQC2.Label {
                        visible: codename.length > 0
                        text: codename.toUpperCase()
                        color: "#a78bfa"
                        font.letterSpacing: 3
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                    QQC2.Label { text: backend.currentVersion; opacity: 0.7 }
                }
            }

            // ---- status card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: status.implicitHeight + Kirigami.Units.largeSpacing * 4
                radius: 14
                color: Qt.rgba(win.accent.r, win.accent.g, win.accent.b, 0.10)
                border.color: Qt.rgba(win.accent.r, win.accent.g, win.accent.b, 0.45)

                RowLayout {
                    id: status
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing * 2
                    spacing: Kirigami.Units.largeSpacing * 1.5

                    Item {
                        implicitWidth: Kirigami.Units.iconSizes.medium
                        implicitHeight: implicitWidth
                        QQC2.BusyIndicator { anchors.fill: parent; running: backend.busy; visible: running }
                        Kirigami.Icon {
                            anchors.fill: parent
                            visible: !backend.busy
                            source: backend.error ? "dialog-warning"
                                  : backend.staged && !backend.osUpdate ? "system-reboot"
                                  : win.pending ? "update-high" : "checkmark"
                            color: win.pending || backend.staged ? win.accent : Kirigami.Theme.positiveTextColor
                            isMask: !backend.error
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Kirigami.Heading {
                            Layout.fillWidth: true
                            level: 3
                            wrapMode: Text.Wrap
                            text: backend.phase === "checking" ? "Checking for updates…"
                                : backend.phase === "updating" ? "Updating…"
                                : backend.error ? "Couldn't check for updates"
                                : backend.summary ? backend.summary
                                : backend.checked ? "You're up to date" : "Checking for updates…"
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            opacity: 0.7
                            text: backend.error ? backend.error
                                : backend.phase === "updating" ? "You can keep using your PC. System updates finish on the next restart."
                                : "Last checked " + backend.lastChecked
                        }
                    }
                    QQC2.Button {
                        visible: !!backend.staged && !backend.busy
                        text: "Restart now"
                        icon.name: "system-reboot"
                        onClicked: backend.restart()
                    }
                }
            }

            // ---- what's available
            ColumnLayout {
                Layout.fillWidth: true
                visible: win.pending > 0
                spacing: 0
                Kirigami.Heading { text: "Available"; level: 4; Layout.bottomMargin: Kirigami.Units.smallSpacing }

                Kirigami.Separator { Layout.fillWidth: true; visible: !!backend.osUpdate }
                UpdateRow {
                    visible: !!backend.osUpdate
                    icon: "afterglow-logo"
                    title: "Afterglow OS " + backend.osUpdate
                    subtitle: "System update · finishes when you restart"
                }
                Repeater {
                    model: backend.apps
                    delegate: ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Kirigami.Separator { Layout.fillWidth: true }
                        UpdateRow {
                            icon: modelData.id
                            title: modelData.name
                            subtitle: (modelData.version ? modelData.version + " · " : "") + (modelData.id.indexOf("Platform") >= 0 || modelData.id.indexOf(".GL.") >= 0 || modelData.id.indexOf(".Locale") >= 0 ? "Runtime" : "App")
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                QQC2.Button {
                    text: "Check now"
                    icon.name: "view-refresh"
                    enabled: !backend.busy
                    onClicked: backend.check()
                }
                Item { Layout.fillWidth: true }
                QQC2.Button {
                    visible: win.pending > 0
                    enabled: !backend.busy
                    highlighted: true
                    text: win.pending === 1 ? "Update" : "Update all"
                    icon.name: "update-none"
                    onClicked: backend.updateAll()
                }
            }

            // ---- progress output
            QQC2.ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 7
                visible: backend.log.length > 0
                QQC2.TextArea {
                    readOnly: true
                    wrapMode: Text.WrapAnywhere
                    font.family: "monospace"
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    text: backend.log
                    onTextChanged: cursorPosition = length
                }
            }

            // ---- settings
            Kirigami.Heading { text: "Settings"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
            Kirigami.FormLayout {
                Layout.fillWidth: true

                QQC2.Switch {
                    Kirigami.FormData.label: "Notifications:"
                    text: "Tell me when updates are available"
                    QQC2.ToolTip.text: "With this off, updates still show as an icon on the taskbar, without a pop-up."
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: 600
                    checked: backend.notify
                    onToggled: backend.setNotify(checked)
                }
                QQC2.ComboBox {
                    id: freq
                    Kirigami.FormData.label: "Check for updates:"
                    textRole: "text"
                    valueRole: "value"
                    model: [
                        { value: "6h", text: "Every 6 hours" },
                        { value: "daily", text: "Daily" },
                        { value: "weekly", text: "Weekly" },
                        { value: "monthly", text: "Monthly" }
                    ]
                    Component.onCompleted: currentIndex = indexOfValue(backend.frequency)
                    onActivated: backend.setFrequency(currentValue)
                }
                QQC2.Switch {
                    Kirigami.FormData.label: "Background downloads:"
                    text: "Download updates automatically overnight"
                    checked: backend.autoDownload
                    enabled: !backend.busy
                    onToggled: backend.setAutoDownload(checked)
                }
                QQC2.Label {
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 20
                    wrapMode: Text.Wrap
                    opacity: 0.6
                    font: Kirigami.Theme.smallFont
                    text: backend.autoDownload
                        ? "Updates download in the background and install the next time you restart. You'll still be told when one is ready."
                        : "Nothing downloads until you press Update."
                }
                // Afterglow Update Server (server/README.md): approved updates from your own network.
                RowLayout {
                    Kirigami.FormData.label: "Update server:"
                    QQC2.TextField {
                        id: serverField
                        placeholderText: "Not set (use GitHub)"
                        text: backend.serverAddress
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                    }
                    QQC2.TextField {
                        id: serverKey
                        placeholderText: "Key"
                        echoMode: TextInput.Password
                        visible: serverField.text.length > 0
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                    }
                    QQC2.Button {
                        text: serverField.text.length > 0 ? "Connect" : "Use GitHub"
                        enabled: !backend.busy && (serverField.text !== backend.serverAddress || serverKey.text.length > 0)
                        onClicked: backend.setServer(serverField.text, serverKey.text)
                    }
                }
                QQC2.Label {
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 20
                    wrapMode: Text.Wrap
                    opacity: 0.6
                    font: Kirigami.Theme.smallFont
                    text: backend.serverStatus
                }
            }
        }
    }

    component UpdateRow: RowLayout {
        property alias icon: ic.source
        property alias title: t.text
        property alias subtitle: s.text
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon { id: ic; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth; fallback: "application-x-executable" }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            QQC2.Label { id: t; Layout.fillWidth: true; elide: Text.ElideRight }
            QQC2.Label { id: s; Layout.fillWidth: true; elide: Text.ElideRight; opacity: 0.6; font: Kirigami.Theme.smallFont }
        }
    }
}
