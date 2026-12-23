// What is playing, on the hills of the lock screen.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.mpris as Mpris

Rectangle {
    id: card
    readonly property var player: mpris.currentPlayer
    Mpris.Mpris2Model { id: mpris }

    visible: !!player && !!player.track && player.playbackStatus !== Mpris.PlaybackStatus.Stopped
    implicitWidth: Kirigami.Units.gridUnit * 21
    implicitHeight: Kirigami.Units.gridUnit * 4
    radius: 14
    color: "#d9141b22"
    border.color: "#1cffffff"

    RowLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 1.5
        spacing: Kirigami.Units.largeSpacing * 1.5
        Image {
            id: art
            visible: status === Image.Ready
            source: card.player ? (card.player.artUrl || "") : ""
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(128, 128)
            Layout.fillHeight: true
            Layout.preferredWidth: height
        }
        Kirigami.Icon {
            visible: !art.visible
            source: card.player ? (card.player.iconName || "media-playback-start") : ""
            Layout.fillHeight: true
            Layout.preferredWidth: height
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                Layout.fillWidth: true
                text: card.player ? (card.player.track || "") : ""
                textFormat: Text.PlainText
                color: "#ffffff"
                font.family: "Geist"
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: card.player ? (card.player.artist || card.player.identity || "") : ""
                textFormat: Text.PlainText
                color: "#b8c3cc"
                font.family: "Geist"
                font.pointSize: Kirigami.Theme.defaultFont.pointSize
                elide: Text.ElideRight
            }
        }
        component Control: PlasmaComponents3.ToolButton {
            display: PlasmaComponents3.AbstractButton.IconOnly
        }
        Control {
            text: "Previous"; icon.name: "media-skip-backward-symbolic"
            enabled: !!card.player && card.player.canGoPrevious
            onClicked: card.player.Previous()
        }
        Control {
            readonly property bool playing: !!card.player && card.player.playbackStatus === Mpris.PlaybackStatus.Playing
            text: playing ? "Pause" : "Play"; icon.name: playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
            onClicked: card.player.PlayPause()
        }
        Control {
            text: "Next"; icon.name: "media-skip-forward-symbolic"
            enabled: !!card.player && card.player.canGoNext
            onClicked: card.player.Next()
        }
    }
}
