/*
 * Afterglow Welcome: "Welcome <first name>" at the left end of the taskbar, with the
 * account picture in a round frame with a violet ring (initials if there's no picture).
 * Click it to change the picture or name (System Settings > Users).
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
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

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    toolTipMainText: kuser.fullName || kuser.loginName
    toolTipSubText: i18n("Click to change your picture or name")

    fullRepresentation: MouseArea {
        id: area
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Layout.minimumWidth: row.implicitWidth
        Layout.preferredWidth: row.implicitWidth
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
