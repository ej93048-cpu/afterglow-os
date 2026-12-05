/*
 * Afterglow OS Launcher: the Start button and its popup.
 * The app/search/favourite data comes from Plasma's own "kicker" engine,
 * the same one KDE's built-in menus use; only the look is Afterglow OS's.
 */
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker
import QtQuick.Window

PlasmoidItem {
    id: root

    readonly property var favoritesModel: rootModel.favoritesModel
    // Row 0 of the root model is "All Applications": every app, flattened, A–Z.
    // Re-evaluated whenever the model refreshes (count changes), e.g. after installs.
    readonly property var allAppsModel: rootModel.count > 0 ? rootModel.modelForRow(0) : null
    readonly property alias runnerModel: runnerModel

    preferredRepresentation: compactRepresentation

    hideOnWindowDeactivate: true

    // The menu uses Plasma's normal applet popup, but anchored to a marker at the middle
    // of the taskbar instead of the Start button (which sits left of centre), so it opens
    // centred on the screen. The compact button publishes the marker here; FullView
    // hands it to the popup window.
    property Item centreAnchor: null

    toolTipMainText: i18n("Start")
    toolTipSubText: ""

    Plasmoid.icon: Plasmoid.configuration.icon || "afterglow-logo"

    // Owns the favourites ("Pinned") list and the flat "All Applications" list,
    // configured the same way KDE's own Kickoff menu does it.
    Kicker.RootModel {
        id: rootModel
        autoPopulate: false
        appletInterface: root
        flat: true
        sorted: true
        showSeparators: false
        showTopLevelItems: true
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        showFavoritesPlaceholder: false

        Component.onCompleted: {
            favoritesModel.initForClient("org.afterglow.launcher.favorites.instance-" + Plasmoid.id);
            if (!Plasmoid.configuration.favoritesInitialized) {
                favoritesModel.portOldFavorites(Plasmoid.configuration.defaultFavorites);
                Plasmoid.configuration.favoritesInitialized = true;
            }
            rootModel.refresh();
        }
    }

    // Search: apps, settings pages, files, calculator, unit conversion.
    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        mergeResults: true
        favoritesModel: rootModel.favoritesModel
        runners: ["krunner_services", "krunner_systemsettings", "calculator",
                  "unitconverter", "baloosearch", "krunner_sessions", "locations"]
    }

    compactRepresentation: MouseArea {
        id: button
        hoverEnabled: true
        property bool wasExpanded: false
        Accessible.name: i18n("Start")
        Accessible.role: Accessible.Button

        onPressed: wasExpanded = root.expanded
        onClicked: root.expanded = !wasExpanded

        Kirigami.Icon {
            anchors.fill: parent
            anchors.margins: Math.round(parent.height * 0.08)
            source: Plasmoid.icon
            active: button.containsMouse || root.expanded
        }

        // 1-px marker at the middle of the taskbar window; the popup centres on it.
        // Created on the taskbar window's content item (not inside this button) once
        // the button is on screen, so it never affects the button's own size.
        Component {
            id: markerComponent
            Item {
                x: parent ? Math.round(parent.width / 2) : 0
                width: 1
                height: parent ? parent.height : 0
            }
        }
        Window.onWindowChanged: makeMarker()
        Component.onCompleted: makeMarker()
        function makeMarker() {
            if (root.centreAnchor || !Window.window || !Window.window.contentItem) return;
            root.centreAnchor = markerComponent.createObject(Window.window.contentItem);
        }
    }

    fullRepresentation: FullView {
        launcher: root
    }
}
