import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: win
    title: "Welcome to Afterglow OS"
    width: Kirigami.Units.gridUnit * 38
    height: Kirigami.Units.gridUnit * 30
    minimumWidth: Kirigami.Units.gridUnit * 30
    minimumHeight: Kirigami.Units.gridUnit * 26
    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.None

    readonly property color accent: Kirigami.Theme.highlightColor
    property int page: 0
    readonly property int pages: 7

    pageStack.initialPage: Kirigami.Page {
        padding: 0

        // Soft violet glow in the corner, like the wallpaper.
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.545, 0.361, 0.965, 0.10) }
                GradientStop { position: 0.6; color: "transparent" }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.gridUnit * 2
            spacing: Kirigami.Units.largeSpacing * 2

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: win.page

                // 0 — Hello
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing * 2
                    Item { Layout.fillHeight: true }
                    Kirigami.Icon {
                        Layout.alignment: Qt.AlignHCenter
                        source: "afterglow-logo"
                        implicitWidth: Kirigami.Units.gridUnit * 6
                        implicitHeight: implicitWidth
                    }
                    Kirigami.Heading {
                        Layout.alignment: Qt.AlignHCenter
                        text: backend.userName ? "Welcome, " + backend.userName : "Welcome"
                        level: 1
                    }
                    QQC2.Label {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: -Kirigami.Units.largeSpacing
                        visible: codename.length > 0
                        text: "AFTERGLOW OS · " + codename.toUpperCase()
                        color: "#a78bfa"
                        font.letterSpacing: 3
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                    QQC2.Label {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        opacity: 0.75
                        text: "Afterglow OS is ready to play. Let's take a minute to make it yours: a colour, your games and your servers."
                    }
                    Item { Layout.fillHeight: true }
                    QQC2.Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Imagined by Jones Tech"
                        font: Kirigami.Theme.smallFont
                        opacity: 0.45
                    }
                }

                // 1 — Restore from Afterglow Backup
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing * 1.5
                    Kirigami.Heading { text: "Bring your stuff over"; level: 2 }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.75
                        text: backend.backups.length > 0
                            ? "Found an Afterglow Backup on your drive. Restore it to get your files, game saves, settings and apps back in one go."
                            : "Coming from another Afterglow PC, or reinstalling? Plug in your backup drive, or point Afterglow Backup at your server, to get your files, game saves, settings and apps back. New here? Skip this."
                    }
                    Repeater {
                        model: backend.backups
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: bRow.implicitHeight + Kirigami.Units.largeSpacing * 2
                            radius: 12
                            color: Qt.rgba(0.545, 0.361, 0.965, 0.10)
                            border.color: Qt.rgba(0.545, 0.361, 0.965, 0.45)
                            RowLayout {
                                id: bRow
                                anchors.fill: parent
                                anchors.margins: Kirigami.Units.largeSpacing
                                spacing: Kirigami.Units.largeSpacing
                                Kirigami.Icon { source: "afterglow-backup"; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    QQC2.Label { Layout.fillWidth: true; text: modelData.host + "  ·  " + modelData.user; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                    QQC2.Label { Layout.fillWidth: true; text: "On " + modelData.drive + ", backed up " + modelData.when; opacity: 0.7; elide: Text.ElideRight }
                                }
                                QQC2.Button {
                                    highlighted: true
                                    text: "Restore"
                                    icon.name: "document-revert"
                                    onClicked: backend.restoreFrom(modelData.path)
                                }
                            }
                        }
                    }
                    RowLayout {
                        QQC2.Button {
                            text: backend.backups.length > 0 ? "Restore from somewhere else…" : "Restore from a backup…"
                            icon.name: "document-revert"
                            onClicked: backend.restoreFrom("")
                        }
                        QQC2.Button {
                            flat: true
                            text: "Look for drives again"
                            icon.name: "view-refresh"
                            onClicked: backend.lookForBackups()
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.6
                        font: Kirigami.Theme.smallFont
                        text: "The restore runs in Afterglow Backup; you can carry on here meanwhile. Log out and back in when it's done to see your settings."
                    }
                    Item { Layout.fillHeight: true }
                }

                // 2 — Accent colour
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing * 2
                    Kirigami.Heading { text: "Pick your glow"; level: 2 }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.75
                        text: "The accent colour lights up buttons, highlights and the taskbar. It changes as soon as you click."
                    }
                    GridLayout {
                        columns: 3
                        rowSpacing: Kirigami.Units.largeSpacing * 2
                        columnSpacing: Kirigami.Units.largeSpacing * 2
                        Repeater {
                            model: [
                                { name: "Afterglow violet", colour: "#8b5cf6" },
                                { name: "Neon magenta", colour: "#d946ef" },
                                { name: "Electric blue", colour: "#3b82f6" },
                                { name: "Cyber teal", colour: "#14b8a6" },
                                { name: "Sunset amber", colour: "#f59e0b" },
                                { name: "Rose", colour: "#f43f5e" }
                            ]
                            delegate: ColumnLayout {
                                required property var modelData
                                spacing: Kirigami.Units.smallSpacing
                                MouseArea {
                                    id: swatch
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitWidth: Kirigami.Units.gridUnit * 3.2
                                    implicitHeight: implicitWidth
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.setAccent(modelData.colour)
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: parent.width * (swatch.containsMouse ? 1.0 : 0.88)
                                        height: width
                                        radius: width / 2
                                        color: modelData.colour
                                        border.width: Qt.colorEqual(win.accent, modelData.colour) ? 3 : 0
                                        border.color: "white"
                                        Behavior on width { NumberAnimation { duration: Kirigami.Units.shortDuration } }
                                    }
                                }
                                QQC2.Label { Layout.alignment: Qt.AlignHCenter; text: modelData.name; font: Kirigami.Theme.smallFont; opacity: 0.8 }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }

                // 3 — Your screen: best refresh rate and adaptive sync in one click
                ColumnLayout {
                    id: screenPage
                    spacing: Kirigami.Units.largeSpacing * 1.5
                    readonly property var toImprove: backend.screens.filter(s => s.apply.length > 0)
                    property int countdown: 0

                    Kirigami.Heading { text: "Your screen"; level: 2 }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.75
                        text: screenPage.toImprove.length > 0
                            ? "Many gaming monitors start out slower than they can go. One click sets the fastest refresh rate your screen supports and turns on adaptive sync (VRR), so games look smoother and don't tear."
                            : backend.screens.length > 0
                                ? "Your screen is already set up for games: fastest refresh rate" + (backend.screens.some(s => s.vrrCapable) ? " and adaptive sync on." : ".")
                                : "Screen settings are in Lumen's Display page."
                    }
                    Repeater {
                        model: backend.screens
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.largeSpacing
                            Kirigami.Icon { source: "video-display"; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                QQC2.Label { Layout.fillWidth: true; text: modelData.label; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                QQC2.Label {
                                    Layout.fillWidth: true; opacity: 0.75; elide: Text.ElideRight
                                    text: modelData.width + " × " + modelData.height + " at " + modelData.hz + " Hz"
                                        + (modelData.bestHz > modelData.hz ? "  →  " + modelData.bestHz + " Hz" : "")
                                        + (modelData.turnOnVrr ? "  ·  adaptive sync off  →  on"
                                           : modelData.vrrCapable && modelData.vrr !== "never" ? "  ·  adaptive sync on" : "")
                                }
                            }
                            Kirigami.Icon {
                                visible: modelData.apply.length === 0
                                source: "checkmark"
                                color: Kirigami.Theme.positiveTextColor
                                implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth
                            }
                        }
                    }
                    RowLayout {
                        visible: !backend.screensPending
                        QQC2.Button {
                            visible: screenPage.toImprove.length > 0
                            highlighted: true
                            text: "Make it smoother"
                            icon.name: "video-display"
                            onClicked: if (backend.useBestScreens()) { screenPage.countdown = 15; keepTimer.restart(); }
                        }
                        QQC2.Button {
                            text: "Display settings…"
                            icon.name: "configure"
                            flat: screenPage.toImprove.length > 0
                            onClicked: backend.openDisplaySettings()
                        }
                    }
                    // Like Lumen and System Settings: if the screen goes black, it comes back by itself.
                    Kirigami.InlineMessage {
                        Layout.fillWidth: true
                        visible: backend.screensPending
                        type: Kirigami.MessageType.Information
                        text: "Keep these settings? Going back in " + screenPage.countdown + " s."
                        actions: [
                            Kirigami.Action { text: "Keep"; icon.name: "dialog-ok-apply"; onTriggered: { keepTimer.stop(); backend.keepScreens(); } },
                            Kirigami.Action { text: "Go back"; icon.name: "edit-undo"; onTriggered: { keepTimer.stop(); backend.undoScreens(); } }
                        ]
                    }
                    Timer {
                        id: keepTimer
                        interval: 1000; repeat: true
                        onTriggered: {
                            screenPage.countdown--;
                            if (screenPage.countdown <= 0) { stop(); backend.undoScreens(); }
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap
                        visible: backend.screenMessage.length > 0 && !backend.screensPending
                        text: backend.screenMessage
                        color: backend.screenMessage.indexOf("Done") === 0 ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.neutralTextColor
                    }
                    Item { Layout.fillHeight: true }
                }

                // 4 — Games
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing * 2
                    Kirigami.Heading { text: "Your games"; level: 2 }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.75
                        text: "Steam is built in. Sign in once and your library is here; games you play show up under \"Jump back in\" in the Start menu."
                    }
                    QQC2.Button {
                        text: "Open Steam to sign in"
                        icon.name: "steam"
                        onClicked: backend.openSteam()
                    }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.75
                        text: "Epic, GOG and Amazon games: open Heroic Games Launcher from the Start menu. For other Proton versions (e.g. Proton-GE), use ProtonUp-Qt."
                    }
                    Item { Layout.fillHeight: true }
                }

                // 5 — Servers
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Heading { text: "Your servers"; level: 2 }
                    QQC2.Label {
                        Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.75
                        text: "Got Proxmox at home? Add your nodes and the Start menu's Servers tab shows their status, wakes and shuts them down, and lists the services running on them. Skip this if you don't."
                    }
                    Repeater {
                        model: backend.nodes
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Kirigami.Icon { source: "network-server"; implicitWidth: Kirigami.Units.iconSizes.smallMedium; implicitHeight: implicitWidth }
                            QQC2.Label { Layout.fillWidth: true; text: modelData.name + "  ·  " + modelData.host + (modelData.mac ? "  ·  " + modelData.mac : ""); elide: Text.ElideRight }
                            QQC2.Button { text: "Set up key login"; icon.name: "dialog-password"; onClicked: backend.setupKey(modelData.host) }
                            QQC2.ToolButton { icon.name: "edit-delete"; onClicked: backend.removeNode(modelData.host)
                                QQC2.ToolTip.text: "Remove"; QQC2.ToolTip.visible: hovered }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        QQC2.TextField { id: nName; placeholderText: "Name (pve)"; Layout.preferredWidth: Kirigami.Units.gridUnit * 6 }
                        QQC2.TextField { id: nHost; placeholderText: "IP address"; Layout.fillWidth: true }
                        QQC2.TextField { id: nMac; placeholderText: "MAC (for Wake, optional)"; Layout.fillWidth: true }
                        QQC2.Button {
                            text: "Add"
                            icon.name: "list-add"
                            enabled: nHost.text.length > 0
                            onClicked: { backend.addNode(nName.text, nHost.text, nMac.text); if (backend.message.indexOf("Added") === 0) { nName.text = ""; nHost.text = ""; nMac.text = ""; } }
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        visible: backend.message.length > 0
                        text: backend.message
                        wrapMode: Text.Wrap
                        color: backend.message.indexOf("Added") === 0 ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.neutralTextColor
                    }
                    Item { Layout.fillHeight: true }
                }

                // 6 — Tips
                ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing * 1.5
                    Kirigami.Heading { text: "You're all set"; level: 2 }
                    Repeater {
                        model: [
                            { icon: "afterglow-updates", title: "Afterglow Updates", text: "Tells you when updates are ready. Choose how often it checks in its settings." },
                            { icon: "afterglow-backup", title: "Afterglow Backup", text: "Back up your files, game saves and settings to a drive or server every day. Afterglow Storage frees up space in one click." },
                            { icon: "configure", title: "Quick Settings", text: "Click the network/volume icons on the taskbar for Wi-Fi, Bluetooth, sound output, Do Not Disturb, performance mode and refresh rate." },
                            { icon: "input-gaming", title: "Jump back in", text: "Your recently played games sit at the top of the Start menu." },
                            { icon: "preferences-desktop-wallpaper", title: "Living wallpaper", text: "The glow breathes and drifts, sparks rise, and it follows the time of day. Right-click the desktop to pick a scene." }
                        ]
                        delegate: RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.largeSpacing
                            Kirigami.Icon { source: modelData.icon; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                QQC2.Label { text: modelData.title; font.weight: Font.DemiBold }
                                QQC2.Label { Layout.fillWidth: true; text: modelData.text; wrapMode: Text.Wrap; opacity: 0.75 }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            // Navigation
            RowLayout {
                Layout.fillWidth: true
                QQC2.Button {
                    text: "Back"
                    icon.name: "go-previous"
                    visible: win.page > 0
                    onClicked: win.page--
                }
                Item { Layout.fillWidth: true }
                Row {
                    spacing: Kirigami.Units.smallSpacing * 1.5
                    Repeater {
                        model: win.pages
                        Rectangle {
                            required property int index
                            width: index === win.page ? 18 : 7; height: 7; radius: 3.5
                            color: index === win.page ? win.accent : Qt.rgba(1, 1, 1, 0.25)
                            Behavior on width { NumberAnimation { duration: Kirigami.Units.shortDuration } }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                QQC2.Button {
                    highlighted: true
                    text: win.page === win.pages - 1 ? "Start playing" : "Next"
                    icon.name: win.page === win.pages - 1 ? "dialog-ok-apply" : "go-next"
                    onClicked: win.page === win.pages - 1 ? backend.finish() : win.page++
                }
            }
        }
    }
    onClosing: backend.finish()
}
