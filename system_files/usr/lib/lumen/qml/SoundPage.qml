import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Volume, where sound plays, and the microphone. Everything changes straight away.
Kirigami.ScrollablePage {
    id: page
    title: "Sound"
    padding: Kirigami.Units.largeSpacing * 3
    readonly property var st: backend.status
    readonly property var vol: st.volume || ({ available: false, level: 0, muted: false })
    readonly property var outs: st.outputs || []
    readonly property var mic: st.mic || ({ available: false, muted: false, inUse: [] })
    Component.onCompleted: backend.refreshStatus()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader { title: "Sound"; subtitle: "Speakers, headsets and microphones"; icon: "audio-volume-high-symbolic" }

        SettingRow {
            title: "Volume"
            description: !page.vol.available ? "No sound output found" : page.vol.muted ? "Muted" : ""
            wide: true
            enabled: page.vol.available
            RowLayout {
                Layout.fillWidth: true
                QQC2.ToolButton {
                    icon.name: page.vol.muted ? "audio-volume-muted-symbolic" : "audio-volume-high-symbolic"
                    text: page.vol.muted ? "Unmute" : "Mute"
                    display: QQC2.AbstractButton.IconOnly
                    QQC2.ToolTip.text: text; QQC2.ToolTip.visible: hovered
                    onClicked: backend.toggleMute()
                }
                QQC2.Slider {
                    id: volume
                    Layout.fillWidth: true
                    from: 0; to: 100; stepSize: 1
                    value: page.vol.level
                    onMoved: volTimer.restart()
                    Timer { id: volTimer; interval: 120; onTriggered: backend.setVolume(volume.value) }
                }
                QQC2.Label { text: Math.round(volume.value) + "%"; Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5; horizontalAlignment: Text.AlignRight }
            }
        }

        Kirigami.Heading { text: "Play sound through"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing; visible: page.outs.length > 0 }
        Repeater {
            model: page.outs
            delegate: ChoiceRow {
                required property var modelData
                iconName: modelData.icon
                title: modelData.label
                checked: modelData["default"]
                onClicked: backend.setOutput(modelData.id)
            }
        }

        Kirigami.Heading { text: "Microphone"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            title: "Microphone on"
            description: !page.mic.available ? "No microphone found"
                       : page.mic.inUse.length ? "In use by " + page.mic.inUse.join(", ") : "Apps can hear you when they ask to"
            enabled: page.mic.available
            QQC2.Switch { checked: !page.mic.muted; onToggled: backend.toggleMic() }
        }

        MoreLink { kcm: "kcm_pulseaudio"; label: "Inputs, app volumes and more" }
    }
}
