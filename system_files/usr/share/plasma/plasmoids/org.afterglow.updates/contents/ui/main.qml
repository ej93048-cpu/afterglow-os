/*
 * Afterglow Updates in the system tray. Hidden while everything is up to date; shows
 * (with a violet dot) when an Afterglow OS or app update is waiting, or a restart is
 * needed to finish one. Click to open Afterglow Updates.
 *
 * It never checks the network itself: it reads the status the update check saves
 * (~/.cache/afterglow/updates-state.json, written by afterglow-updates).
 */
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property string readCommand: "cat \"${XDG_CACHE_HOME:-$HOME/.cache}/afterglow/updates-state.json\" 2>/dev/null"
    property var state: ({ available: false, restart: false, summary: "" })

    Plasmoid.status: state.available ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus
    Plasmoid.icon: "afterglow-updates"
    toolTipMainText: state.restart ? i18n("Restart to finish updating") : state.available ? i18n("Updates available") : i18n("Afterglow OS is up to date")
    toolTipSubText: state.summary ? state.summary + "\n" + i18n("Click to open Afterglow Updates") : ""
    preferredRepresentation: compactRepresentation

    function openUpdates() { exec.connectSource("setsid -f afterglow-updates >/dev/null 2>&1") }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: [root.readCommand]
        interval: 60000              // re-read the saved status every minute
        onNewData: (source, data) => {
            if (source === root.readCommand) {
                try { root.state = JSON.parse(data.stdout); }
                catch (e) { root.state = { available: false, restart: false, summary: "" }; }
            } else {
                disconnectSource(source);
            }
        }
    }

    compactRepresentation: MouseArea {
        hoverEnabled: true
        onClicked: root.openUpdates()
        Kirigami.Icon {
            anchors.fill: parent
            source: "afterglow-updates"
            active: parent.containsMouse
        }
        // Violet "something's waiting" dot (magenta when a restart is needed)
        Rectangle {
            width: Math.max(6, parent.width * 0.34)
            height: width
            radius: width / 2
            anchors.right: parent.right
            anchors.top: parent.top
            color: root.state.restart ? "#d946ef" : "#8b5cf6"
            border.width: 1.5
            border.color: Kirigami.Theme.backgroundColor
            visible: root.state.available
        }
    }
}
