// A recently played game: cover art with rounded corners, title underneath, and its
// ProtonDB rating (how well it runs on Linux) as a small badge on the cover.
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

    // ProtonDB's own tier colours, so the badge reads the same as on protondb.com.
    readonly property var tierColors: ({ platinum: "#b4c7dc", gold: "#cfb53b", silver: "#a6a6a6",
                                         bronze: "#cd7f32", borked: "#ff4d4d", pending: "#6c6c7a" })
    readonly property string tier: (game.protondb && game.protondb.tier) || ""
    function tierName(t) {
        return t === "pending" ? i18n("Not rated yet") : t.charAt(0).toUpperCase() + t.slice(1);
    }
    readonly property string ratingText: {
        if (!tier) return "";
        let s = i18n("ProtonDB: %1", tierName(tier));
        const trend = game.protondb.trending;
        if (trend && trend !== tier && tier !== "pending")
            s += i18n(" (lately %1)", tierName(trend));
        return s;
    }

    PlasmaComponents3.ToolTip.text: game.title + (game.source === "heroic" ? i18n(" · Heroic") : i18n(" · Steam"))
                                    + (ratingText ? "\n" + ratingText : "")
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
            // ProtonDB tier badge (Steam games with a rating), bottom left of the cover.
            Rectangle {
                visible: card.tier !== "" && card.tier !== "pending"
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: Kirigami.Units.smallSpacing
                width: Math.min(parent.width - anchors.margins * 2, badgeText.implicitWidth + height)
                height: Math.round(Kirigami.Units.gridUnit * 0.9)
                radius: height / 2
                color: Qt.rgba(0.05, 0.04, 0.09, 0.82)
                border.width: 1
                border.color: card.tierColors[card.tier] || "transparent"
                Accessible.name: card.ratingText
                PlasmaComponents3.Label {
                    id: badgeText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - parent.height / 2)
                    text: card.tier ? card.tierName(card.tier) : ""
                    color: card.tierColors[card.tier] || Kirigami.Theme.textColor
                    font.pixelSize: Math.round(parent.height * 0.62)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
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
