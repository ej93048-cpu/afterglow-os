/*
 * Afterglow Welcome: "Welcome <first name>" at the left end of the taskbar,
 * with the account picture (or a plain person symbol) beside it.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons

PlasmoidItem {
    id: root

    KCoreAddons.KUser { id: kuser }

    // First word of the full name ("Alex Smith" -> "Alex"); login name if none is set.
    readonly property string firstName: {
        const full = (kuser.fullName || "").trim();
        return full.length > 0 ? full.split(/\s+/)[0] : kuser.loginName;
    }

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"
    toolTipMainText: kuser.fullName || kuser.loginName
    toolTipSubText: ""

    fullRepresentation: RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth

        Item { Layout.preferredWidth: Kirigami.Units.smallSpacing }   // breathing room from the panel edge

        Kirigami.Icon {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            // Account picture if there is one, otherwise a monochrome person symbol.
            source: kuser.faceIconUrl.toString() !== "" ? kuser.faceIconUrl : "avatar-default-symbolic"
        }

        PlasmaComponents3.Label {
            Layout.alignment: Qt.AlignVCenter
            text: i18n("Welcome %1", root.firstName)
            opacity: 0.9
        }

        Item { Layout.preferredWidth: Kirigami.Units.smallSpacing }
    }
}
