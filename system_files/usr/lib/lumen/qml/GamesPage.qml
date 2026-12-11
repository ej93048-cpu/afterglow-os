import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: "Games"
    padding: Kirigami.Units.largeSpacing * 3

    readonly property var launchers: [
        { id: "steam", name: "Steam", note: "Your Steam library" },
        { id: "com.heroicgameslauncher.hgl", name: "Heroic", note: "Epic, GOG and Amazon games" },
        { id: "net.lutris.Lutris", name: "Lutris", note: "Everything else, in one place" },
        { id: "net.davidotek.pupgui2", name: "ProtonUp-Qt", note: "Install Proton-GE and friends" }
    ]

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader { title: "Games"; subtitle: "Launchers, Game Mode and the performance overlay"; icon: "input-gaming-symbolic" }

        Kirigami.Heading { text: "Launchers"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(2, Math.min(4, Math.floor(page.width / (Kirigami.Units.gridUnit * 12))))
            rowSpacing: Kirigami.Units.largeSpacing
            columnSpacing: rowSpacing
            Repeater {
                model: page.launchers
                delegate: QQC2.AbstractButton {
                    id: tile
                    required property var modelData
                    readonly property bool have: backend.installed(modelData.id)
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 4.5
                    hoverEnabled: true
                    padding: Kirigami.Units.largeSpacing * 1.5
                    onClicked: backend.launch(modelData.id)
                    background: Rectangle {
                        radius: 16
                        color: Qt.rgba(0.545, 0.361, 0.965, tile.hovered ? 0.16 : 0.08)
                        border.color: Qt.rgba(0.545, 0.361, 0.965, tile.hovered ? 0.75 : 0.25)
                    }
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Kirigami.Icon {
                            source: tile.modelData.id
                            fallback: "applications-games"
                            implicitWidth: Kirigami.Units.iconSizes.large
                            implicitHeight: implicitWidth
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            QQC2.Label { text: tile.modelData.name; font.weight: Font.DemiBold; Layout.fillWidth: true; elide: Text.ElideRight }
                            QQC2.Label {
                                text: tile.have ? tile.modelData.note : "Not installed · click to get it"
                                opacity: 0.65; font: Kirigami.Theme.smallFont
                                Layout.fillWidth: true; elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }

        Kirigami.Heading { text: "Game Mode"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            title: "Play like a console"
            description: "Afterglow Game Mode runs Steam's Big Picture full screen, made for a controller, "
                       + "like a Steam Deck. Switching signs you out (open apps close) and straight into it; "
                       + "Quick Settings has the same Game Mode button. To come back, choose Switch to "
                       + "Desktop in Steam's power menu."
            QQC2.Button { text: "Switch to Game Mode"; icon.name: "input-gaming"; onClicked: backend.switchToGameMode() }
        }

        Kirigami.Heading { text: "Game boost"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            id: boostRow
            property bool copied: false
            title: "Boost Steam games"
            description: "While a game runs, Afterglow gives it priority over everything else and switches to "
                       + "the Performance power profile (GameMode). Lutris and Heroic games get this by "
                       + "themselves. For a Steam game, open its Properties and put this in Launch Options: "
                       + "gamemoderun %command%"
            QQC2.Button {
                text: boostRow.copied ? "Copied" : "Copy launch option"
                icon.name: boostRow.copied ? "checkmark" : "edit-copy"
                onClicked: { backend.copyText("gamemoderun %command%"); boostRow.copied = true; copiedTimer.restart() }
                Timer { id: copiedTimer; interval: 2500; onTriggered: boostRow.copied = false }
            }
        }

        Kirigami.Heading { text: "Performance overlay"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            title: "Show FPS and temperatures in games"
            description: backend.mangohud
                ? "MangoHud is on for every game you start from now on (fully after you next sign in). Press Right Shift + F12 in a game to hide or show it."
                : "Shows frame rate, frame times, CPU and GPU load in the corner of every game (MangoHud)."
            QQC2.Switch {
                checked: backend.mangohud
                onToggled: backend.setMangohud(checked)
                Accessible.name: "Performance overlay"
            }
        }
        SettingRow {
            title: "Choose what the overlay shows"
            description: "Position, size and which numbers to show, in GOverlay."
            QQC2.Button { text: "Customize…"; icon.name: "configure"; onClicked: backend.launch("io.github.benjamimgois.goverlay") }
        }

        Kirigami.Heading { text: "More"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            title: "Game controllers"
            description: "Test your controller's buttons and sticks."
            QQC2.Button { text: "Open"; icon.name: "input-gaming"; onClicked: backend.openKcm("kcm_gamecontroller") }
        }
        SettingRow {
            title: "Screen refresh rate, VRR and tearing"
            description: "Gaming display settings live on the Display page."
            QQC2.Button { text: "Display"; icon.name: "video-display"; onClicked: applicationWindow().openPage("display") }
        }
    }
}
