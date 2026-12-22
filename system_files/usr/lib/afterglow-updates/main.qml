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
                            source: backend.failed || backend.error ? "dialog-warning"
                                  : backend.needsRestart ? "system-reboot"
                                  : win.pending ? "update-high" : "checkmark"
                            color: win.pending || backend.needsRestart ? win.accent : Kirigami.Theme.positiveTextColor
                            isMask: !backend.failed && !backend.error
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
                                : backend.phase === "rollback" ? "Getting the other version ready…"
                                : backend.failed ? backend.failed
                                : backend.error ? "Couldn't check for updates"
                                : backend.summary ? backend.summary
                                : backend.checked ? "You're up to date" : "Checking for updates…"
                        }
                        QQC2.Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            opacity: 0.7
                            text: backend.failed ? (backend.packaged
                                    ? "Nothing may have changed. To see why, run sudo pacman -Syu in Konsole."
                                    : "Try again in a moment. If it keeps happening, restart your PC and try again.")
                                : backend.error ? backend.error
                                : backend.phase === "updating" ? (backend.packaged
                                    ? "You can keep using your PC, but don't turn it off until this is done."
                                    : "You can keep using your PC. System updates finish on the next restart.")
                                : backend.goingBack ? "Your files, apps and games stay as they are."
                                : "Last checked " + backend.lastChecked
                        }
                    }
                    QQC2.Button {
                        // Undo a rollback that hasn't happened yet: keep this version.
                        visible: !!backend.goingBack && !backend.busy
                        text: "Undo"
                        icon.name: "edit-undo"
                        onClicked: backend.rollback()
                    }
                    QQC2.Button {
                        visible: (!!backend.staged || !!backend.goingBack) && !backend.busy
                        text: "Restart now"
                        icon.name: "system-reboot"
                        onClicked: backend.restart()
                    }
                }
            }

            // ---- What's new: once after restarting into a new version (or after going back)
            Rectangle {
                id: whatsNew
                readonly property var card: backend.whatsNew
                Layout.fillWidth: true
                visible: !!card.key
                implicitHeight: wn.implicitHeight + Kirigami.Units.largeSpacing * 4
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.04)
                border.color: Qt.rgba(win.accent.r, win.accent.g, win.accent.b, 0.30)

                ColumnLayout {
                    id: wn
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing * 2
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.largeSpacing
                        Kirigami.Icon {
                            source: whatsNew.card.rolled_back ? "edit-undo" : "afterglow-logo"
                            implicitWidth: Kirigami.Units.iconSizes.medium
                            implicitHeight: implicitWidth
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Kirigami.Heading {
                                Layout.fillWidth: true
                                level: 3
                                wrapMode: Text.Wrap
                                text: whatsNew.card.rolled_back
                                    ? "You're back on Afterglow OS " + whatsNew.card.version
                                    : "What's new in Afterglow OS " + whatsNew.card.version
                            }
                            QQC2.Label {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                opacity: 0.7
                                text: (whatsNew.card.rolled_back ? "Went back from " : "Updated from ")
                                      + whatsNew.card.from
                                      + (whatsNew.card.changes ? " · " + whatsNew.card.changes : "")
                            }
                        }
                    }

                    Repeater {
                        model: whatsNew.card.notes || []
                        delegate: ColumnLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: Kirigami.Units.smallSpacing
                            spacing: 2
                            QQC2.Label {
                                // Version headings only when the update skipped releases.
                                visible: (whatsNew.card.notes || []).length > 1
                                text: modelData.version
                                color: "#a78bfa"
                                font.bold: true
                            }
                            Repeater {
                                model: modelData.items
                                delegate: QQC2.Label {
                                    Layout.fillWidth: true
                                    wrapMode: Text.Wrap
                                    text: "•  " + modelData
                                }
                            }
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        visible: !whatsNew.card.rolled_back && !(whatsNew.card.notes || []).length
                        wrapMode: Text.Wrap
                        text: "No new Afterglow features in this one: it brings the latest fixes from "
                              + (backend.packaged ? "CachyOS" : "Fedora") + ", KDE and the graphics drivers."
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        QQC2.Button {
                            // The link to roll back (or to return to the newer version).
                            visible: !!backend.rollbackTarget && !backend.packaged
                            flat: true
                            enabled: !backend.busy
                            icon.name: "edit-undo"
                            text: (whatsNew.card.rolled_back ? "Return to " : "Go back to ") + backend.rollbackTarget
                            onClicked: rollbackDialog.open()
                        }
                        Item { Layout.fillWidth: true }
                        QQC2.Button {
                            text: "Got it"
                            onClicked: backend.dismissWhatsNew()
                        }
                    }
                }
            }

            // ---- the optional move to Halflight OS, until it's dismissed
            Rectangle {
                Layout.fillWidth: true
                visible: !!backend.offer.id
                implicitHeight: offer.implicitHeight + Kirigami.Units.largeSpacing * 4
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.04)
                border.color: Qt.rgba(1, 1, 1, 0.12)

                ColumnLayout {
                    id: offer
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing * 2
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Heading {
                        Layout.fillWidth: true
                        level: 3
                        wrapMode: Text.Wrap
                        text: "Try " + (backend.offer.name || "")
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        text: "The same apps with a calmer look, built on CachyOS. It's optional, and this PC keeps getting "
                              + "updates either way. Moving erases this PC and installs from a USB stick, so back up first."
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        QQC2.Button { text: "Not now"; flat: true; onClicked: backend.dismissOffer() }
                        Item { Layout.fillWidth: true }
                        QQC2.Button { text: "Open Afterglow Backup"; onClicked: backend.openBackup() }
                        QQC2.Button { text: "How to move"; onClicked: Qt.openUrlExternally(backend.offer.guide) }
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
                    subtitle: backend.packaged ? "System update" : "System update · finishes when you restart"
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

            // ---- apps that updating can't fix: they run on something out of support
            ColumnLayout {
                Layout.fillWidth: true
                visible: backend.endOfLife.length > 0
                spacing: 0
                Kirigami.Heading { text: "Waiting on their developers"; level: 4; Layout.bottomMargin: Kirigami.Units.smallSpacing }
                Repeater {
                    model: backend.endOfLife
                    delegate: ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        readonly property var names: modelData.apps
                        readonly property string list: names.length > 1
                            ? names.slice(0, -1).join(", ") + " and " + names[names.length - 1]
                            : names[0]
                        readonly property bool appItself: names.length === 1 && names[0] === modelData.name
                        Kirigami.Separator { Layout.fillWidth: true }
                        UpdateRow {
                            icon: "dialog-information"
                            title: appItself
                                ? modelData.name + " is no longer supported"
                                : list + (names.length > 1 ? " use " : " uses ") + modelData.name + ", which no longer gets fixes"
                            subtitle: appItself
                                ? "Still works, but it won't get fixes anymore."
                                : "Up to date and still working. Updates arrive once the developer moves to a newer version."
                            QQC2.ToolTip.text: modelData.reason
                            QQC2.ToolTip.visible: eolHover.hovered
                            HoverHandler { id: eolHover }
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
                // One-click rollback: bootc keeps the version from before the last update.
                QQC2.Button {
                    Kirigami.FormData.label: backend.packaged ? "Restore point:" : "Previous version:"
                    visible: !!backend.rollbackTarget
                    text: backend.packaged ? "Choose a restore point…" : "Go back to " + backend.rollbackTarget
                    icon.name: "edit-undo"
                    enabled: !backend.busy
                    onClicked: backend.packaged ? backend.rollback() : rollbackDialog.open()
                }
                QQC2.Label {
                    visible: !!backend.rollbackTarget
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 20
                    wrapMode: Text.Wrap
                    opacity: 0.6
                    font: Kirigami.Theme.smallFont
                    text: backend.packaged
                        ? "Newest: " + backend.rollbackTarget + ". Going back changes the system, not the files in your home folder. If the PC won't start, pick a snapshot in the boot menu."
                        : "If something broke after an update, start the version you had before. Your files, apps and games aren't touched."
                }
                QQC2.Label {
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 20
                    wrapMode: Text.Wrap
                    opacity: 0.6
                    font: Kirigami.Theme.smallFont
                    text: backend.autoDownload
                        ? (backend.packaged
                           ? "System updates download in the background, ready to install. App updates install by themselves."
                           : "Updates download in the background and install the next time you restart. You'll still be told when one is ready.")
                        : "Nothing downloads until you press Update."
                }
                // Afterglow Update Server (server/README.md): approved updates from your own network.
                RowLayout {
                    visible: !backend.packaged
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
                    visible: !backend.packaged
                    Layout.maximumWidth: Kirigami.Units.gridUnit * 20
                    wrapMode: Text.Wrap
                    opacity: 0.6
                    font: Kirigami.Theme.smallFont
                    text: backend.serverStatus
                }
            }
        }
    }

    Kirigami.PromptDialog {
        id: rollbackDialog
        title: "Switch to Afterglow OS " + backend.rollbackTarget + "?"
        subtitle: "Your PC starts Afterglow OS " + backend.rollbackTarget + " the next time it restarts. "
                  + "Your files, apps, games and settings aren't touched, and you can switch back the same way."
                  + (backend.autoDownload
                     ? "\n\nBackground downloads are on, so the newest version downloads again overnight. "
                       + "Turn them off in Settings to stay on " + backend.rollbackTarget + "."
                     : "")
        standardButtons: Kirigami.Dialog.NoButton
        customFooterActions: [
            Kirigami.Action {
                text: "Switch"
                icon.name: "edit-undo"
                onTriggered: { rollbackDialog.close(); backend.rollback() }
            },
            Kirigami.Action {
                text: "Cancel"
                icon.name: "dialog-cancel"
                onTriggered: rollbackDialog.close()
            }
        ]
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
