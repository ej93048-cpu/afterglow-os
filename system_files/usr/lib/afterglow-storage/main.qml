import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: win
    title: "Afterglow Storage"
    width: Kirigami.Units.gridUnit * 36
    height: Kirigami.Units.gridUnit * 40
    minimumWidth: Kirigami.Units.gridUnit * 28
    minimumHeight: Kirigami.Units.gridUnit * 26
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None

    readonly property color accent: "#8b5cf6"
    readonly property color magenta: "#d946ef"
    readonly property color warn: "#f59e0b"
    function tint(a) { return Qt.rgba(accent.r, accent.g, accent.b, a) }

    pageStack.initialPage: Kirigami.ScrollablePage {
        padding: Kirigami.Units.largeSpacing * 2

        footer: QQC2.ToolBar {
            visible: backend.categories.length > 0
            contentItem: RowLayout {
                QQC2.Label {
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing
                    opacity: 0.75
                    text: backend.selectedCount === 0 ? "Nothing ticked" : "Ticked: " + backend.selectedText
                }
                QQC2.BusyIndicator { visible: running; running: backend.busy === "clean"; implicitHeight: Kirigami.Units.iconSizes.medium }
                QQC2.Button {
                    highlighted: true
                    enabled: backend.busy === "" && backend.selectedCount > 0
                    icon.name: "edit-clear-all"
                    text: backend.busy === "clean" ? "Freeing…" : "Free up space"
                    onClicked: backend.clean()
                }
            }
        }

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing * 2

            // ---- header
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "afterglow-storage"; implicitWidth: Kirigami.Units.iconSizes.large; implicitHeight: implicitWidth }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    Kirigami.Heading { text: "Storage"; level: 1 }
                    QQC2.Label {
                        opacity: 0.7
                        text: backend.busy === "scan" ? "Looking for space to free…"
                            : backend.totalText ? backend.totalText + " can be freed" : "Nothing big to free right now"
                    }
                }
                QQC2.ToolButton {
                    icon.name: "view-refresh"
                    enabled: backend.busy === ""
                    onClicked: backend.rescan()
                    QQC2.ToolTip.text: "Look again"; QQC2.ToolTip.visible: hovered
                }
            }

            // ---- disks: violet-to-magenta bar of used space
            Repeater {
                model: backend.disks
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    RowLayout {
                        QQC2.Label { text: backend.disks.length > 1 ? modelData.label : "This PC"; font.weight: Font.DemiBold }
                        Item { Layout.fillWidth: true }
                        QQC2.Label { text: modelData.text; opacity: 0.7 }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 8
                        radius: 4
                        color: Qt.rgba(1, 1, 1, 0.10)
                        Rectangle {
                            height: parent.height
                            radius: 4
                            width: parent.width * Math.max(0.02, 1 - modelData.free / Math.max(1, modelData.total))
                            Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration } }
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: win.accent }
                                GradientStop { position: 1; color: modelData.free / modelData.total < 0.1 ? win.warn : win.magenta }
                            }
                        }
                    }
                }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: backend.message.length > 0
                type: backend.ok ? Kirigami.MessageType.Positive : Kirigami.MessageType.Warning
                text: backend.message
            }

            QQC2.BusyIndicator {
                Layout.alignment: Qt.AlignHCenter
                visible: backend.busy === "scan" && backend.categories.length === 0
                running: visible
            }

            // ---- categories
            Repeater {
                model: backend.categories
                delegate: Rectangle {
                    id: card
                    required property var modelData
                    readonly property var cat: modelData
                    readonly property bool allOn: cat.items.every(i => i.checked)
                    property bool open: cat.items.length <= 3
                    Layout.fillWidth: true
                    implicitHeight: cardCol.implicitHeight + Kirigami.Units.largeSpacing * 3
                    radius: 14
                    color: win.tint(0.08)
                    border.color: win.tint(0.35)

                    ColumnLayout {
                        id: cardCol
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing * 1.5
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.CheckBox {
                                checkState: card.allOn ? Qt.Checked : card.cat.items.some(i => i.checked) ? Qt.PartiallyChecked : Qt.Unchecked
                                enabled: backend.busy === ""
                                onClicked: backend.setCategory(card.cat.key, !card.allOn)
                            }
                            Kirigami.Heading { Layout.fillWidth: true; level: 3; text: card.cat.title; elide: Text.ElideRight }
                            QQC2.Label { text: card.cat.sizeText; font.weight: Font.DemiBold; color: win.magenta }
                            QQC2.ToolButton {
                                visible: card.cat.items.length > 3
                                icon.name: card.open ? "go-up" : "go-down"
                                text: card.open ? "" : card.cat.items.length + " items"
                                onClicked: card.open = !card.open
                            }
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            opacity: 0.7
                            font: Kirigami.Theme.smallFont
                            text: card.cat.description
                        }
                        Repeater {
                            model: card.open ? card.cat.items : []
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.leftMargin: Kirigami.Units.gridUnit
                                QQC2.CheckBox {
                                    checked: modelData.checked
                                    enabled: backend.busy === ""
                                    onClicked: backend.toggle(modelData.id)
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    QQC2.Label { Layout.fillWidth: true; text: modelData.name; elide: Text.ElideRight }
                                    QQC2.Label {
                                        Layout.fillWidth: true
                                        visible: text.length > 0
                                        elide: Text.ElideRight
                                        font: Kirigami.Theme.smallFont
                                        opacity: 0.65
                                        color: modelData.saves ? win.warn : Kirigami.Theme.textColor
                                        text: modelData.saves ? "May hold game saves" : modelData.installed ? "Installed: rebuilt when you play" : (modelData.detail || "")
                                    }
                                }
                                QQC2.Label { text: modelData.sizeText; opacity: 0.8 }
                            }
                        }
                    }
                }
            }

            Kirigami.PlaceholderMessage {
                Layout.fillWidth: true
                visible: backend.busy === "" && backend.categories.length === 0
                icon.name: "afterglow-storage"
                text: "All tidy"
                explanation: "There's nothing to free up right now."
            }
        }
    }
}
