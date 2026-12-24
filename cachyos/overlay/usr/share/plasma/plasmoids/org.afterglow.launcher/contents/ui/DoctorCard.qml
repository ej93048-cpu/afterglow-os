/*
 * The game that crashed last, big above the others in Start: what happened, why, and the
 * fix from Game doctor (/usr/libexec/halflight-game-doctor).
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

Item {
    id: card
    property var game: ({})
    property string whenText
    signal fix()
    signal dismiss()

    readonly property color amber: "#f0a35e"
    readonly property int pad: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing
    implicitHeight: picture.height + words.implicitHeight + 2 * pad

    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.cornerRadius * 2
        color: "#161c22"
    }
    Item {
        id: picture
        width: parent.width
        height: Kirigami.Units.gridUnit * 6
        Rectangle {
            anchors.fill: parent
            topLeftRadius: Kirigami.Units.cornerRadius * 2
            topRightRadius: topLeftRadius
            color: "#2b333d"
        }
        Kirigami.ShadowedImage {
            anchors.fill: parent
            corners.topLeftRadius: Kirigami.Units.cornerRadius * 2
            corners.topRightRadius: Kirigami.Units.cornerRadius * 2
            color: "transparent"
            readonly property string path: card.game.wide || card.game.art || ""
            source: path ? "file://" + path : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: width * 2
        }
        Rectangle {
            anchors.fill: parent
            topLeftRadius: Kirigami.Units.cornerRadius * 2
            topRightRadius: topLeftRadius
            gradient: Gradient {
                GradientStop { position: 0.2; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0.04, 0.05, 0.07, 0.88) }
            }
        }
        Rectangle {
            visible: !!card.game.fixable
            x: Kirigami.Units.largeSpacing
            y: Kirigami.Units.largeSpacing
            width: ready.implicitWidth + height
            height: Math.round(Kirigami.Units.gridUnit * 1.4)
            radius: height / 2
            color: card.amber
            PlasmaComponents3.Label {
                id: ready
                anchors.centerIn: parent
                text: i18n("Fix ready")
                color: "#1d130b"
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
        }
        PlasmaComponents3.ToolButton {
            anchors { right: parent.right; top: parent.top; margins: Kirigami.Units.smallSpacing }
            icon.name: "window-close"
            display: PlasmaComponents3.AbstractButton.IconOnly
            text: i18n("Stop showing this")
            PlasmaComponents3.ToolTip.text: text
            PlasmaComponents3.ToolTip.visible: hovered
            onClicked: card.dismiss()
        }
        ColumnLayout {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: card.pad; bottomMargin: Kirigami.Units.largeSpacing }
            spacing: 0
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: card.game.title || ""
                textFormat: Text.PlainText
                color: "white"
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
                elide: Text.ElideRight
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: [card.game.happened, card.whenText].filter(s => !!s).join(", ")
                textFormat: Text.PlainText
                color: Qt.rgba(1, 0.93, 0.84, 0.85)
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
            }
        }
    }
    RowLayout {
        id: words
        anchors { left: parent.left; right: parent.right; top: picture.bottom; margins: card.pad }
        spacing: Kirigami.Units.gridUnit
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: card.game.why || ""
            textFormat: Text.PlainText
            color: "#cdd5dc"
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
        Rectangle {
            id: button
            implicitWidth: label.implicitWidth + Kirigami.Units.gridUnit * 2
            implicitHeight: Math.round(Kirigami.Units.gridUnit * 2.1)
            radius: 8
            gradient: Gradient {
                GradientStop { position: 0; color: over.hovered ? "#f7b87c" : "#f3ab69" }
                GradientStop { position: 1; color: over.hovered ? "#eb9a5d" : "#e58d4d" }
            }
            border.width: activeFocus ? 2 : 0
            border.color: "#ffffff"
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: label.text
            Accessible.onPressAction: card.fix()
            Keys.onReturnPressed: card.fix()
            Keys.onEnterPressed: card.fix()
            Keys.onSpacePressed: card.fix()
            PlasmaComponents3.Label {
                id: label
                anchors.centerIn: parent
                text: card.game.fixable ? i18n("Fix and play") : i18n("Play again")
                color: "#1d130b"
                font.weight: Font.DemiBold
            }
            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: card.fix() }
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.cornerRadius * 2
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(card.amber.r, card.amber.g, card.amber.b, 0.75)
    }
}
