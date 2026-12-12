import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: "About this PC"
    padding: Kirigami.Units.largeSpacing * 3
    readonly property var a: backend.about
    property string message: ""
    Component.onCompleted: backend.refreshAbout()
    Connections {
        target: backend
        function onAboutMessage(m) { page.message = m }
    }
    function summary() {
        return [a.os, "Processor: " + a.cpu, "Graphics: " + (a.gpus || []).join(", "),
                "Memory: " + a.memory + " GB", "Kernel: " + a.kernel, "KDE Plasma: " + a.plasma].join("\n")
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        // The logo on the sunset line
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                source: "afterglow-logo"
                fallback: "afterglow-lumen"
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: Kirigami.Units.gridUnit * 5
                implicitHeight: implicitWidth
            }
            Kirigami.Heading {
                text: page.a.os || "Afterglow OS"
                level: 1
                Layout.alignment: Qt.AlignHCenter
            }
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                Layout.preferredHeight: 2
                radius: 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.3; color: "#8b5cf6" }
                    GradientStop { position: 0.65; color: "#d946ef" }
                    GradientStop { position: 0.9; color: "#f97316" }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            QQC2.Label { text: "Imagined by Jones Tech"; opacity: 0.6; Layout.alignment: Qt.AlignHCenter }
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: page.message.length > 0
            text: page.message
            showCloseButton: true
            onVisibleChanged: if (!visible) page.message = ""
        }

        SettingRow {
            title: "PC name"
            description: "How this PC shows up on your network and to Bluetooth devices"
            QQC2.TextField {
                id: host
                text: page.a.hostname || ""
                implicitWidth: Kirigami.Units.gridUnit * 12
                onAccepted: backend.renamePc(text)
            }
            QQC2.Button { text: "Rename"; enabled: host.text !== page.a.hostname && host.text.length > 0; onClicked: backend.renamePc(host.text) }
        }
        SettingRow { title: "Processor"; QQC2.Label { text: page.a.cpu || "…"; textFormat: Text.PlainText } }
        SettingRow { title: "Graphics"; QQC2.Label { text: (page.a.gpus || []).join("\n") || "…"; horizontalAlignment: Text.AlignRight } }
        SettingRow { title: "Memory"; QQC2.Label { text: page.a.memory ? page.a.memory + " GB" : "…" } }
        SettingRow {
            title: "Storage"
            QQC2.Label { text: page.a.disk && page.a.disk.total ? page.a.disk.free + " GB free of " + page.a.disk.total + " GB" : "…" }
        }
        SettingRow { title: "Kernel"; QQC2.Label { text: page.a.kernel || "…" } }
        SettingRow { title: "KDE Plasma"; QQC2.Label { text: page.a.plasma || "…" } }

        RowLayout {
            Layout.topMargin: Kirigami.Units.largeSpacing
            QQC2.Button {
                text: "Copy these details"
                icon.name: "edit-copy-symbolic"
                onClicked: { backend.copyText(page.summary()); page.message = "Copied. Paste them into a bug report or a forum post." }
            }
            QQC2.Button {
                text: "Everything about the hardware"
                icon.name: "window-new-symbolic"
                flat: true
                onClicked: backend.runAppAction("kinfocenter")
            }
        }
    }
}
