import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: "Notifications"
    padding: Kirigami.Units.largeSpacing * 3
    readonly property var dnd: backend.status.dnd || ({ on: false, whenFullscreen: true })
    Component.onCompleted: backend.refreshStatus()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader { title: "Notifications"; subtitle: "Do Not Disturb and app notifications"; icon: "notifications-symbolic" }

        SettingRow {
            title: "Do Not Disturb"
            description: "Hold every notification until you switch it off. They wait for you in the notification list."
            QQC2.Switch { checked: page.dnd.on; onToggled: backend.setDnd(checked) }
        }
        SettingRow {
            title: "Quiet during full-screen games"
            description: page.dnd.whenFullscreen === false
                         ? "Off: notifications pop up over games."
                         : "On: nothing pops up while a game or video fills the screen."
            QQC2.Label { text: page.dnd.whenFullscreen === false ? "Off" : "On"; opacity: 0.7 }
        }

        MoreLink { kcm: "kcm_notifications"; label: "Per-app notifications, sounds and popup position" }
    }
}
