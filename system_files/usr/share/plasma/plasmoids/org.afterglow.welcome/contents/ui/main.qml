/*
 * Afterglow Welcome: "Welcome <first name>" at the left end of the taskbar, with the
 * account picture in a round frame with a violet ring (initials if there's no picture).
 * Click it to change the picture or name (System Settings > Users).
 *
 * On the Ember Line it shares the bottom-left corner with the pills: while music plays, a
 * game downloads or a controller needs charging, Welcome steps aside and that pill takes
 * its place; it comes back when they're gone. The pills sit right after Welcome in the bar.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons
import org.kde.kcmutils as KCMUtils

PlasmoidItem {
    id: root

    KCoreAddons.KUser { id: kuser }

    // First word of the full name ("Alex Smith" -> "Alex"); login name if none is set.
    readonly property string firstName: {
        const full = (kuser.fullName || "").trim();
        return full.length > 0 ? full.split(/\s+/)[0] : kuser.loginName;
    }
    readonly property bool hasPicture: kuser.faceIconUrl.toString() !== ""

    // A pill on the same bar is showing (pills report Active while they're up).
    readonly property var pillTypes: ["org.afterglow.nowplaying", "org.afterglow.downloads",
                                      "org.afterglow.controllers"]
    readonly property bool editing: Plasmoid.containment && Plasmoid.containment.corona
                                    && Plasmoid.containment.corona.editMode
    readonly property bool pillUp: {
        if (editing || !Plasmoid.containment) return false;
        const applets = Plasmoid.containment.applets || [];
        for (let i = 0; i < applets.length; i++) {
            const a = applets[i];
            if (a && pillTypes.indexOf(a.pluginName) >= 0 && a.status === PlasmaCore.Types.ActiveStatus)
                return true;
        }
        return false;
    }

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    toolTipMainText: kuser.fullName || kuser.loginName
    toolTipSubText: i18n("Click to change your picture or name")

    fullRepresentation: MouseArea {
        id: area
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // Steps aside (to nothing) while a pill has the corner.
        readonly property real shownWidth: root.pillUp ? 0 : row.implicitWidth
        Layout.minimumWidth: shownWidth
        Layout.preferredWidth: shownWidth
        Layout.maximumWidth: shownWidth
        opacity: root.pillUp ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
        Layout.fillHeight: true
        onClicked: KCMUtils.KCMLauncher.openSystemSettings("kcm_users")

        // Picture fills most of the taskbar's height, whatever size the taskbar is.
        readonly property real avatarSize: Math.max(Kirigami.Units.iconSizes.small,
                                                    Math.round(height * 0.72))

        RowLayout {
            id: row
            anchors.verticalCenter: parent.verticalCenter
            spacing: Kirigami.Units.largeSpacing

            Item { Layout.preferredWidth: Kirigami.Units.smallSpacing }   // breathing room from the panel edge

            // Violet glow ring behind a round picture.
            Item {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: area.avatarSize
                Layout.preferredHeight: area.avatarSize

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Kirigami.Theme.highlightColor
                    opacity: area.containsMouse ? 1.0 : 0.7
                    Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
                }
                Kirigami.Avatar {
                    anchors.fill: parent
                    // No picture: shows initials on a violet circle.
                    source: root.hasPicture ? kuser.faceIconUrl.toString() : ""
                    name: kuser.fullName || kuser.loginName
                    cache: false            // show a newly chosen picture straight away
                    color: Kirigami.Theme.highlightColor
                }
            }

            PlasmaComponents3.Label {
                Layout.alignment: Qt.AlignVCenter
                text: i18n("Welcome %1", root.firstName)
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                font.weight: Font.DemiBold
                opacity: area.containsMouse ? 1.0 : 0.92
            }

            Item { Layout.preferredWidth: Kirigami.Units.smallSpacing }
        }
    }
}
