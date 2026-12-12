import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: "Power"
    padding: Kirigami.Units.largeSpacing * 3
    readonly property var prof: backend.status.profile || ({ available: false, active: "", choices: [] })
    readonly property var bat: backend.status.battery || ({ present: false })
    readonly property var modes: [
        { id: "performance", name: "Performance", icon: "speedometer", note: "Full speed for games. Uses more power and runs warmer. Game Mode switches to this by itself while a game runs." },
        { id: "balanced", name: "Balanced", icon: "battery-good-symbolic", note: "Fast when you need it, quiet when you don't." },
        { id: "power-saver", name: "Power saver", icon: "battery-low-symbolic", note: "Slower and cooler, for long battery life." }
    ]
    Component.onCompleted: backend.refreshStatus()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader { title: "Power"; subtitle: "Performance mode, sleep and battery"; icon: "battery-full-charging-symbolic" }

        SettingRow {
            visible: page.bat.present
            title: "Battery"
            description: page.bat.charging ? "Charging" : "On battery"
            QQC2.Label { text: page.bat.percent + "%"; font.weight: Font.DemiBold; font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.4 }
        }

        Kirigami.Heading { text: "Power mode"; level: 4; visible: page.prof.available }
        Repeater {
            model: page.prof.available ? page.modes.filter(m => !page.prof.choices.length || page.prof.choices.indexOf(m.id) >= 0) : []
            delegate: ChoiceRow {
                required property var modelData
                iconName: modelData.icon
                title: modelData.name
                description: modelData.note
                checked: page.prof.active === modelData.id
                onClicked: backend.setProfile(modelData.id)
            }
        }

        MoreLink { kcm: "kcm_powerdevilprofilesconfig"; label: "Sleep, screen off and power button" }
    }
}
