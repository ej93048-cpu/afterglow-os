// A recently played game in Start's "Jump back in": its art fills a rounded card, with
// the title on a dark fade at the bottom and its ProtonDB rating (how well it runs on
// Linux) as a small badge. The hero card (the last game played) is bigger and also says
// when it was played, with a Play pill.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

MouseArea {
    id: card
    property var game: ({})
    property bool hero: false
    signal activated()

    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    activeFocusOnTab: true
    onClicked: activated()
    Keys.onReturnPressed: activated()
    Keys.onEnterPressed: activated()
    Keys.onSpacePressed: activated()
    Accessible.role: Accessible.Button
    Accessible.name: i18n("Play %1", game.title || "")
    Accessible.description: ratingText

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
    // "Played 2 h ago", from the launcher's last-played time (seconds since 1970).
    readonly property string playedText: {
        const ts = game.lastPlayed || 0;
        if (ts <= 0) return "";
        const mins = Math.max(0, Math.floor((Date.now() / 1000 - ts) / 60));
        if (mins < 2) return i18n("Played just now");
        if (mins < 60) return i18n("Played %1 min ago", mins);
        const hours = Math.floor(mins / 60);
        if (hours < 24) return i18n("Played %1 h ago", hours);
        const days = Math.floor(hours / 24);
        return days === 1 ? i18n("Played yesterday") : i18n("Played %1 days ago", days);
    }
    // Wide art (Steam's library hero or header) suits these landscape cards; the portrait
    // cover is the fallback.
    readonly property string artPath: game.wide || game.art || ""

    PlasmaComponents3.ToolTip.text: game.title + (game.source === "heroic" ? i18n(" · Heroic") : i18n(" · Steam"))
                                    + (ratingText ? "\n" + ratingText : "")
    PlasmaComponents3.ToolTip.visible: containsMouse && !hero
    PlasmaComponents3.ToolTip.delay: Kirigami.Units.toolTipDelay

    readonly property real cornerRadius: Kirigami.Units.cornerRadius * (hero ? 3 : 2)

    // Glow ring on hover or keyboard focus
    Rectangle {
        anchors.fill: parent
        anchors.margins: -2
        radius: card.cornerRadius + 2
        color: "transparent"
        border.width: 2
        border.color: card.hero ? "#fb923c" : Kirigami.Theme.highlightColor
        opacity: card.containsMouse || card.activeFocus ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
    }

    Item {
        anchors.fill: parent
        scale: card.pressed ? 0.98 : 1.0
        Behavior on scale { NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }

        // No art yet: a warm sunset tile (ember for the hero, violet for the rest).
        Rectangle {
            anchors.fill: parent
            radius: card.cornerRadius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: card.hero ? "#7c2d12" : "#2e1065" }
                GradientStop { position: 1; color: card.hero ? "#c2410c" : "#6d28d9" }
            }
        }
        Kirigami.ShadowedImage {
            id: art
            anchors.fill: parent
            radius: card.cornerRadius
            color: "transparent"
            source: card.artPath ? "file://" + card.artPath : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: width * 2
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -Kirigami.Units.gridUnit * 0.6
            width: card.hero ? Kirigami.Units.iconSizes.large : Kirigami.Units.iconSizes.medium
            height: width
            visible: !card.artPath || art.status === Image.Error
            source: "input-gaming"
            opacity: 0.5
        }
        // Dark fade along the bottom so the title reads on any art.
        Rectangle {
            anchors.fill: parent
            radius: card.cornerRadius
            gradient: Gradient {
                GradientStop { position: card.hero ? 0.35 : 0.2; color: "transparent" }
                GradientStop { position: 1; color: Qt.rgba(0.04, 0.03, 0.07, 0.88) }
            }
        }

        // ProtonDB tier badge (Steam games with a rating), top right.
        Rectangle {
            visible: card.tier !== "" && card.tier !== "pending"
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.smallSpacing * (card.hero ? 2 : 1)
            width: Math.min(parent.width - anchors.margins * 2, badgeText.implicitWidth + height)
            height: Math.round(Kirigami.Units.gridUnit * 0.9)
            radius: height / 2
            color: Qt.rgba(0.05, 0.04, 0.09, 0.82)
            border.width: 1
            border.color: card.tierColors[card.tier] || "transparent"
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

        RowLayout {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Kirigami.Units.smallSpacing * (card.hero ? 3 : 2)
            spacing: Kirigami.Units.largeSpacing

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: card.game.title || ""
                    color: "white"
                    font.weight: Font.DemiBold
                    font.pointSize: card.hero ? Kirigami.Theme.defaultFont.pointSize * 1.25
                                              : Kirigami.Theme.smallFont.pointSize
                    elide: Text.ElideRight
                }
                PlasmaComponents3.Label {
                    visible: card.hero && text.length > 0
                    Layout.fillWidth: true
                    text: card.playedText
                    color: Qt.rgba(1, 0.93, 0.84, 0.85)
                    font: Kirigami.Theme.smallFont
                    elide: Text.ElideRight
                }
            }
            // The Play pill: the whole card launches the game, this just says so.
            Rectangle {
                visible: card.hero
                implicitWidth: playRow.implicitWidth + 2 * Kirigami.Units.largeSpacing
                implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.7)
                radius: height / 2
                color: card.containsMouse ? "#fdba74" : "white"
                Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                RowLayout {
                    id: playRow
                    anchors.centerIn: parent
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: "media-playback-start-symbolic"
                        isMask: true
                        color: "#111111"
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: implicitWidth
                    }
                    PlasmaComponents3.Label { text: i18n("Play"); color: "#111111"; font.weight: Font.DemiBold }
                }
            }
        }
    }
}
