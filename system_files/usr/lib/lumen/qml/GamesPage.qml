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

    // ProtonDB's own tier colours, so they read the same as on protondb.com.
    readonly property var tierColors: ({ platinum: "#b4c7dc", gold: "#cfb53b", silver: "#a6a6a6",
                                         bronze: "#cd7f32", borked: "#ff4d4d", pending: "#8a8a99" })
    readonly property var tierNotes: ({
        platinum: "Runs perfectly out of the box",
        gold: "Runs perfectly after small tweaks",
        silver: "Runs, with minor issues",
        bronze: "Runs, but often crashes or has issues",
        borked: "Doesn't start or isn't playable",
        pending: "Not enough reports yet"
    })
    function tierName(t) { return t === "pending" ? "Not rated" : t.charAt(0).toUpperCase() + t.slice(1) }
    Component.onCompleted: backend.refreshProtonGames()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader { title: "Games"; subtitle: "Launchers, how your games run, Game Mode and the performance overlay"; icon: "applications-games-symbolic" }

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

        Kirigami.Heading { text: "How your games run on Linux"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            text: "Ratings for your installed Steam games from ProtonDB, where players report how well "
                + "each game runs with Proton. Games that run worst are listed first; click one to read "
                + "its reports and tips."
        }
        QQC2.Label {
            visible: backend.protonGames.length === 0
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.65
            text: backend.protonState === "loading" ? "Checking ProtonDB…"
                : backend.installed("steam") ? "No installed Steam games found."
                : "Install Steam and some games to see how they run."
        }
        Repeater {
            model: backend.protonGames
            delegate: QQC2.ItemDelegate {
                id: row
                required property var modelData
                readonly property var rating: modelData.protondb || null
                readonly property string tier: rating ? rating.tier : ""
                Layout.fillWidth: true
                hoverEnabled: true
                onClicked: Qt.openUrlExternally(modelData.url)
                QQC2.ToolTip.text: "Open " + modelData.title + " on ProtonDB"
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                contentItem: RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Rectangle {
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 5
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 1.3
                        radius: height / 2
                        color: "transparent"
                        border.width: 1
                        border.color: row.tier ? page.tierColors[row.tier] : Kirigami.Theme.disabledTextColor
                        QQC2.Label {
                            anchors.centerIn: parent
                            text: row.tier ? page.tierName(row.tier) : "Unknown"
                            color: row.tier ? page.tierColors[row.tier] : Kirigami.Theme.disabledTextColor
                            font.weight: Font.DemiBold
                            font.pixelSize: Math.round(parent.height * 0.55)
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        QQC2.Label { text: row.modelData.title; Layout.fillWidth: true; elide: Text.ElideRight }
                        QQC2.Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            opacity: 0.65
                            font: Kirigami.Theme.smallFont
                            text: {
                                if (!row.rating) return "Couldn't reach ProtonDB; we'll try again later";
                                let s = page.tierNotes[row.tier] || "";
                                if (row.rating.trending && row.rating.trending !== row.tier && row.tier !== "pending")
                                    s += " · lately " + page.tierName(row.rating.trending);
                                if (row.rating.reports)
                                    s += " · " + row.rating.reports + (row.rating.reports === 1 ? " report" : " reports");
                                return s;
                            }
                        }
                    }
                    Kirigami.Icon { source: "internet-web-browser-symbolic"; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth; opacity: row.hovered ? 0.8 : 0.35 }
                }
            }
        }
        QQC2.Label {
            visible: backend.protonGames.length > 0
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.5
            font: Kirigami.Theme.smallFont
            text: "Ratings from protondb.com, checked every few days. Games that run natively on Linux "
                + "may still show a Proton rating."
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
