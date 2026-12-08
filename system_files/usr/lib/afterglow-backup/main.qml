import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: win
    title: "Afterglow Backup"
    width: Kirigami.Units.gridUnit * 36
    height: Kirigami.Units.gridUnit * 42
    minimumWidth: Kirigami.Units.gridUnit * 28
    minimumHeight: Kirigami.Units.gridUnit * 28
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None

    readonly property color accent: "#8b5cf6"
    readonly property color magenta: "#d946ef"
    readonly property color warn: "#f59e0b"
    function tint(a) { return Qt.rgba(accent.r, accent.g, accent.b, a) }
    property int tab: backend.startOnRestore ? 1 : 0

    FolderDialog {
        id: folderDialog
        property bool forRestore: false
        title: forRestore ? "Where is your backup?" : "Where should backups go?"
        onAccepted: forRestore ? backend.findBackups(selectedFolder.toString()) : backend.setDestination(selectedFolder.toString())
    }

    component Card: Rectangle {
        default property alias content: inner.data
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + Kirigami.Units.largeSpacing * 3
        radius: 14
        color: win.tint(0.08)
        border.color: win.tint(0.35)
        ColumnLayout {
            id: inner
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing * 1.5
            spacing: Kirigami.Units.largeSpacing
        }
    }

    pageStack.initialPage: Kirigami.ScrollablePage {
        padding: Kirigami.Units.largeSpacing * 2

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing * 2

            // ---- header
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon { source: "afterglow-backup"; implicitWidth: Kirigami.Units.iconSizes.large; implicitHeight: implicitWidth }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    Kirigami.Heading { text: "Backup"; level: 1 }
                    QQC2.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        opacity: 0.7
                        color: backend.lastFailed ? win.warn : Kirigami.Theme.textColor
                        text: backend.lastText
                    }
                }
            }

            QQC2.TabBar {
                Layout.fillWidth: true
                currentIndex: win.tab
                onCurrentIndexChanged: win.tab = currentIndex
                QQC2.TabButton { text: "Back up"; icon.name: "document-save" }
                QQC2.TabButton { text: "Restore"; icon.name: "document-revert" }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: backend.message.length > 0
                type: backend.ok ? Kirigami.MessageType.Positive : Kirigami.MessageType.Warning
                text: backend.message
                actions: [
                    Kirigami.Action {
                        visible: !backend.ok && backend.message.indexOf("key") >= 0
                        text: "Set up key login"
                        icon.name: "dialog-password"
                        onTriggered: backend.setupKey()
                    },
                    Kirigami.Action {
                        visible: backend.restored && win.tab === 1
                        text: "Log out"
                        icon.name: "system-log-out"
                        onTriggered: backend.logOut()
                    }
                ]
            }

            RowLayout {
                visible: backend.busy === "backup" || backend.busy === "restore"
                QQC2.BusyIndicator { running: parent.visible; implicitHeight: Kirigami.Units.iconSizes.medium }
                QQC2.Label { Layout.fillWidth: true; text: backend.status; elide: Text.ElideRight }
            }

            // =========================================================== Back up
            ColumnLayout {
                visible: win.tab === 0
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing * 2

                Card {
                    Kirigami.Heading { text: "Where"; level: 3 }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.7; font: Kirigami.Theme.smallFont
                        text: "A USB drive, a second drive, or a server (type user@server:/path; it needs SSH key login)."
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        QQC2.TextField {
                            id: destField
                            Layout.fillWidth: true
                            text: backend.destination
                            placeholderText: "/run/media/you/MyDrive  or  you@nas:/backups"
                            onEditingFinished: backend.setDestination(text)
                        }
                        QQC2.Button {
                            text: "Choose…"
                            icon.name: "folder-open"
                            onClicked: { folderDialog.forRestore = false; folderDialog.open() }
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        visible: backend.drives.length > 0
                        Repeater {
                            model: backend.drives
                            delegate: QQC2.Button {
                                required property var modelData
                                flat: true
                                icon.name: "drive-removable-media-usb"
                                text: modelData.name
                                onClicked: backend.setDestination(modelData.path)
                            }
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        visible: backend.destinationProblem.length > 0
                        wrapMode: Text.Wrap
                        color: win.warn
                        text: backend.destinationProblem
                    }
                    RowLayout {
                        visible: backend.remote
                        QQC2.Button { text: "Set up key login"; icon.name: "dialog-password"; onClicked: backend.setupKey() }
                    }
                }

                Card {
                    Kirigami.Heading { text: "What"; level: 3 }
                    QQC2.CheckBox {
                        text: "Your files"
                        checked: backend.sections.files
                        onToggled: backend.setSection("files", checked)
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                        visible: backend.sections.files
                        spacing: Kirigami.Units.largeSpacing
                        Repeater {
                            model: backend.folders
                            delegate: QQC2.CheckBox {
                                required property var modelData
                                text: modelData.name
                                checked: modelData.on
                                onToggled: backend.setFolder(modelData.name, checked)
                            }
                        }
                    }
                    QQC2.CheckBox {
                        text: "Game saves"
                        checked: backend.sections.saves
                        onToggled: backend.setSection("saves", checked)
                    }
                    QQC2.Label {
                        Layout.fillWidth: true; Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                        wrapMode: Text.Wrap; opacity: 0.65; font: Kirigami.Theme.smallFont
                        text: "Steam's per-account data, and the save folders inside Proton and Heroic prefixes, for games without cloud saves."
                    }
                    QQC2.CheckBox {
                        text: "App and desktop settings"
                        checked: backend.sections.settings
                        onToggled: backend.setSection("settings", checked)
                    }
                    QQC2.Label {
                        Layout.fillWidth: true; Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                        wrapMode: Text.Wrap; opacity: 0.65; font: Kirigami.Theme.smallFont
                        text: "Your desktop, taskbar and app settings, plus the list of your apps so a restore installs them again. SSH keys and passwords are not included."
                    }
                }

                Card {
                    Kirigami.Heading { text: "When"; level: 3 }
                    RowLayout {
                        Layout.fillWidth: true
                        Repeater {
                            model: [{ key: "daily", label: "Every day" }, { key: "weekly", label: "Every week" }, { key: "off", label: "Only when I click" }]
                            delegate: QQC2.RadioButton {
                                required property var modelData
                                text: modelData.label
                                checked: backend.schedule === modelData.key
                                onToggled: if (checked) backend.setSchedule(modelData.key)
                            }
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.65; font: Kirigami.Theme.smallFont
                        text: "Runs in the background while you're logged in. Only what changed is copied, and files it replaces are kept for the last " + 5 + " backups."
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Button {
                        visible: !backend.remote && backend.destination.length > 0 && backend.destinationProblem.length === 0
                        text: "Open backup folder"
                        icon.name: "folder-open"
                        onClicked: backend.openBackup()
                    }
                    Item { Layout.fillWidth: true }
                    QQC2.Button {
                        highlighted: true
                        enabled: backend.busy === "" && backend.destination.length > 0
                        icon.name: "document-save"
                        text: backend.busy === "backup" ? "Backing up…" : "Back up now"
                        onClicked: { backend.setDestination(destField.text); backend.backUpNow() }
                    }
                }
            }

            // =========================================================== Restore
            ColumnLayout {
                visible: win.tab === 1
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing * 2

                Card {
                    Kirigami.Heading { text: "Find your backup"; level: 3 }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.7; font: Kirigami.Theme.smallFont
                        text: "Plug in the backup drive and pick it, or type the server where your backups are (user@server:/path)."
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        Repeater {
                            model: backend.drives
                            delegate: QQC2.Button {
                                required property var modelData
                                flat: true
                                icon.name: "drive-removable-media-usb"
                                text: modelData.name + (modelData.backups.length ? "  ·  backup found" : "")
                                onClicked: backend.findBackups(modelData.path)
                            }
                        }
                        QQC2.Button {
                            flat: true
                            icon.name: "view-refresh"
                            text: "Look for drives"
                            onClicked: backend.refreshDrives()
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        QQC2.TextField {
                            id: sourceField
                            Layout.fillWidth: true
                            text: backend.source || backend.destination
                            placeholderText: "/run/media/you/MyDrive  or  you@nas:/backups"
                            onAccepted: backend.findBackups(text)
                        }
                        QQC2.Button {
                            text: "Choose…"
                            icon.name: "folder-open"
                            onClicked: { folderDialog.forRestore = true; folderDialog.open() }
                        }
                        QQC2.Button {
                            text: "Look"
                            icon.name: "search"
                            enabled: backend.busy === "" && sourceField.text.length > 0
                            onClicked: backend.findBackups(sourceField.text)
                        }
                    }
                    QQC2.BusyIndicator { visible: running; running: backend.busy === "find" }
                    QQC2.Label {
                        Layout.fillWidth: true
                        visible: backend.findError.length > 0 && backend.busy !== "find"
                        wrapMode: Text.Wrap
                        color: win.warn
                        text: backend.findError
                    }
                    QQC2.Button {
                        visible: backend.findError.indexOf("key") >= 0
                        text: "Set up key login"
                        icon.name: "dialog-password"
                        onClicked: backend.setupKey()
                    }
                }

                QQC2.ButtonGroup { id: pick }
                Repeater {
                    model: backend.found
                    delegate: Card {
                        id: found
                        required property var modelData
                        required property int index
                        border.color: choice.checked ? win.accent : win.tint(0.35)
                        RowLayout {
                            Layout.fillWidth: true
                            QQC2.RadioButton { id: choice; QQC2.ButtonGroup.group: pick; checked: found.index === 0; property string path: found.modelData.path }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Kirigami.Heading { level: 3; text: found.modelData.host + "  ·  " + found.modelData.user }
                                QQC2.Label {
                                    Layout.fillWidth: true; opacity: 0.7; elide: Text.ElideRight
                                    text: ["Backed up " + found.modelData.when, found.modelData.release, found.modelData.sizeText,
                                           found.modelData.apps ? found.modelData.apps + " apps" : ""].filter(s => s).join("  ·  ")
                                }
                                QQC2.Label {
                                    visible: found.modelData.complete === false
                                    color: win.warn
                                    font: Kirigami.Theme.smallFont
                                    text: "This backup didn't finish last time; some files may be missing."
                                }
                            }
                        }
                    }
                }

                Card {
                    visible: backend.found.length > 0
                    Kirigami.Heading { text: "Bring back"; level: 3 }
                    QQC2.CheckBox { id: rFiles; text: "Files"; checked: true }
                    QQC2.CheckBox { id: rSaves; text: "Game saves"; checked: true }
                    QQC2.CheckBox { id: rSettings; text: "App and desktop settings (log out afterwards to see them)"; checked: true }
                    QQC2.CheckBox { id: rApps; text: "Install my apps again"; checked: true }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.65; font: Kirigami.Theme.smallFont
                        text: "Nothing on this PC is deleted. Files with the same name are replaced by the backup's copy."
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Item { Layout.fillWidth: true }
                        QQC2.Button {
                            highlighted: true
                            enabled: backend.busy === "" && pick.checkedButton !== null && (rFiles.checked || rSaves.checked || rSettings.checked || rApps.checked)
                            icon.name: "document-revert"
                            text: backend.busy === "restore" ? "Restoring…" : "Restore"
                            onClicked: backend.restore(pick.checkedButton.path,
                                [rFiles.checked ? "files" : "", rSaves.checked ? "saves" : "",
                                 rSettings.checked ? "settings" : "", rApps.checked ? "apps" : ""].filter(s => s))
                        }
                    }
                }
            }
        }
    }
}
