/*
 * Afterglow Updates in the system tray. Hidden while everything is up to date, also behind
 * the tray's arrow; shows (with a violet dot) when an Afterglow OS or app update is waiting,
 * or a restart is needed to finish one. Click to open Afterglow Updates.
 *
 * It never checks the network itself: it reads the status the update check saves
 * (~/.cache/afterglow/updates-state.json, written by afterglow-updates).
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

PlasmoidItem {
    id: root

    readonly property string readCommand: "cat \"${XDG_CACHE_HOME:-$HOME/.cache}/afterglow/updates-state.json\" 2>/dev/null"
    property var info: ({ available: false, restart: false, summary: "" })

    Plasmoid.status: info.available ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    Plasmoid.icon: "afterglow-updates"
    toolTipMainText: info.restart ? i18n("Restart to finish updating") : info.available ? i18n("Updates available") : i18n("Afterglow OS is up to date")
    toolTipSubText: info.summary ? info.summary + "\n" + i18n("Click to open Afterglow Updates") : ""
    // Clicking the tray icon opens Afterglow Updates straight away (see the compact
    // view); the small panel below is what the tray's "show hidden icons" popup uses.
    // Without a fullRepresentation the tray treats the item as always expanded and
    // never shows the compact icon at all.
    preferredRepresentation: compactRepresentation
    activationTogglesExpanded: false

    function openUpdates() { exec.connectSource("setsid -f afterglow-updates >/dev/null 2>&1") }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: [root.readCommand]
        interval: 60000              // re-read the saved status every minute
        onNewData: (source, data) => {
            if (source === root.readCommand) {
                try { root.info = JSON.parse(data.stdout); }
                catch (e) { root.info = { available: false, restart: false, summary: "" }; }
            } else {
                disconnectSource(source);
            }
        }
    }

    // The tray sizes its items from their implicit/Layout size; a bare MouseArea has
    // none, so it would get 0x0 and draw nothing (only its tooltip would work).
    compactRepresentation: MouseArea {
        implicitWidth: Kirigami.Units.iconSizes.smallMedium
        implicitHeight: Kirigami.Units.iconSizes.smallMedium
        Layout.minimumWidth: Kirigami.Units.iconSizes.small
        Layout.minimumHeight: Kirigami.Units.iconSizes.small
        hoverEnabled: true
        onClicked: root.openUpdates()
        Kirigami.Icon {
            id: picture
            // On a tall taskbar the icon stays square, and the dot stays on its corner.
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            source: "afterglow-updates"
            active: parent.containsMouse
        }
        // Violet "something's waiting" dot (magenta when a restart is needed)
        Rectangle {
            width: Math.max(6, picture.width * 0.34)
            height: width
            radius: width / 2
            anchors.right: picture.right
            anchors.top: picture.top
            color: root.info.restart ? "#d946ef" : "#8b5cf6"
            border.width: 1.5
            border.color: Kirigami.Theme.backgroundColor
            visible: root.info.available
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Heading {
            level: 3
            text: root.toolTipMainText
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }
        PlasmaComponents.Label {
            text: root.info.summary || i18n("Nothing to install right now.")
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            opacity: 0.8
        }
        PlasmaComponents.Button {
            text: i18n("Open Afterglow Updates")
            icon.name: "afterglow-updates"
            Layout.alignment: Qt.AlignRight
            onClicked: { root.expanded = false; root.openUpdates(); }
        }
    }
}
