// A recently played game: cover art with rounded corners, title underneath.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

MouseArea {
    id: card
    property var game: ({})
    signal activated()

    width: Kirigami.Units.gridUnit * 3.9
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: activated()

    PlasmaComponents3.ToolTip.text: game.title + (game.source === "heroic" ? i18n(" · Heroic") : i18n(" · Steam"))
    PlasmaComponents3.ToolTip.visible: containsMouse
    PlasmaComponents3.ToolTip.delay: Kirigami.Units.toolTipDelay

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Violet glow ring on hover
            Rectangle {
                anchors.fill: parent
                anchors.margins: -2
                radius: Kirigami.Units.cornerRadius * 2 + 2
                color: "transparent"
                border.width: 2
                border.color: Kirigami.Theme.highlightColor
                opacity: card.containsMouse ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
            }
            Kirigami.ShadowedImage {
                id: art
                anchors.fill: parent
                radius: Kirigami.Units.cornerRadius * 2
                color: Qt.rgba(1, 1, 1, 0.06)
                source: card.game.art ? "file://" + card.game.art : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.height: height * 2
                scale: card.pressed ? 0.97 : card.containsMouse ? 1.03 : 1.0
                Behavior on scale { NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
            }
            // No cover art: a gamepad on the card instead.
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Kirigami.Units.iconSizes.large
                height: width
                visible: !card.game.art || art.status === Image.Error
                source: "input-gaming"
                opacity: 0.6
            }
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: card.game.title || ""
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            opacity: card.containsMouse ? 1 : 0.8
        }
    }
}
