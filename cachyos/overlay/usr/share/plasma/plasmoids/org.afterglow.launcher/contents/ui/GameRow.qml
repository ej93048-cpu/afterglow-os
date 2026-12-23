// A game played before the last one, in Start: a small picture, its name and when it was played.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

MouseArea {
    id: row
    property var game: ({})
    property string playedText
    signal activated()

    implicitHeight: Kirigami.Units.gridUnit * 3
    hoverEnabled: true
    activeFocusOnTab: true
    onClicked: activated()
    Keys.onReturnPressed: activated()
    Keys.onEnterPressed: activated()
    Keys.onSpacePressed: activated()
    Accessible.role: Accessible.Button
    Accessible.name: i18n("Play %1", game.title || "")

    Rectangle {
        anchors.fill: parent
        radius: 9
        color: Qt.rgba(1, 1, 1, row.containsMouse ? 0.08 : 0)
        border.width: row.activeFocus ? 2 : 0
        border.color: Kirigami.Theme.highlightColor
    }
    RowLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.smallSpacing
        anchors.rightMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: height * 1.45
            radius: 6
            color: "#2f4658"
            Kirigami.Icon { anchors.centerIn: parent; width: 22; height: 22; source: "input-gaming-symbolic"; isMask: true; color: "#a9c4d8" }
            Kirigami.ShadowedImage {
                readonly property string art: row.game.wide || row.game.art || ""
                anchors.fill: parent
                radius: 6
                color: "transparent"
                source: art ? "file://" + art : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 160
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: row.game.title || ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: row.playedText
                font: Kirigami.Theme.smallFont
                opacity: 0.7
                elide: Text.ElideRight
            }
        }
        Kirigami.Icon {
            visible: row.containsMouse || row.activeFocus
            source: "media-playback-start-symbolic"
            isMask: true
            color: "#f0a868"
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: implicitWidth
        }
    }
}
