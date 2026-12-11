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
import org.kde.plasma.components as PlasmaComponents3
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Effects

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
    // of the bar the Start button is on: on the Horizon bar it drops from the bright middle
    // of the horizon, and on the islands taskbar it sits just above the left island. The compact button publishes the marker here;
    // FullView hands it to the popup window.
    property Item centreAnchor: null

    // Width of the open menu's window (FullView reports it). On the islands taskbar the
    // Search box stretches so the left island is exactly this wide, and the menu opens
    // flush on top of it. Until the menu has opened once, a close estimate.
    property real menuWidth: Kirigami.Units.gridUnit * 30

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

        // With "showSearch" on (the Afterglow islands taskbar) the button is the logo
        // plus a "Search" box; clicking either opens the menu with the search field
        // focused, so you can just start typing.
        readonly property bool withSearch: Plasmoid.configuration.showSearch
                                           && Plasmoid.formFactor === PlasmaCore.Types.Horizontal
        // Extra width for the Search box so the whole bar matches the menu's width.
        property real extra: 0
        function fitToMenu() {
            const w = Window.window;
            if (!withSearch || !w) return;
            // A floating panel's window includes its floating gap on both sides.
            const d = root.menuWidth + 2 * Kirigami.Units.largeSpacing - w.width;
            if (Math.abs(d) > 1) extra = Math.max(0, extra + d);
        }
        Connections {
            target: button.Window.window
            function onWidthChanged() { Qt.callLater(button.fitToMenu) }
        }
        Connections {
            target: root
            function onMenuWidthChanged() { Qt.callLater(button.fitToMenu) }
        }
        onWithSearchChanged: Qt.callLater(fitToMenu)

        // On the Horizon bar (top edge, no Search box) Start is the Ember Orb: a round
        // button sitting on the horizon line, the line running through its lower part like
        // the sun touching the horizon. It fills with ember while the menu is open.
        readonly property bool orbStyle: !withSearch && Plasmoid.location === PlasmaCore.Types.TopEdge
        // Distance from the button's bottom to the bar window's bottom edge (the horizon
        // line), so the orb can sit on the line whatever the panel margins are.
        property real toLine: 0
        function measureLine() {
            const w = Window.window;
            if (!w) return;
            const p = button.mapToItem(null, 0, button.height);
            toLine = Math.max(0, w.height - p.y);
        }
        onHeightChanged: Qt.callLater(measureLine)
        onYChanged: Qt.callLater(measureLine)
        Connections {
            target: button.Window.window
            function onHeightChanged() { Qt.callLater(button.measureLine) }
        }
        readonly property real orbSize: Math.round(height + toLine * 0.9)

        Layout.minimumWidth: withSearch ? height + Kirigami.Units.smallSpacing + searchBox.width
                             : orbStyle ? orbSize + 2 * Kirigami.Units.smallSpacing : height
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: Layout.minimumWidth

        onPressed: wasExpanded = root.expanded
        onClicked: root.expanded = !wasExpanded

        // ── The Ember Orb ───────────────────────────────────────────────────
        Item {
            id: orb
            visible: button.orbStyle
            readonly property bool lit: button.containsMouse || root.expanded
            width: button.orbSize
            height: width
            anchors.horizontalCenter: parent.horizontalCenter
            // A quarter of the orb drops below the horizon line (the bar's bottom edge),
            // where the bar window cuts it off.
            y: button.height + button.toLine - height * 0.78

            // The glow is the disc's own shadow: violet-magenta at rest, ember while open.
            // It only changes with hover or opening Start, never while you play.
            Rectangle {
                id: disc
                anchors.fill: parent
                radius: width / 2
                color: root.expanded ? "#fb923c" : button.pressed ? "#2a1f3d" : "#1a1526"
                border.width: 2
                border.color: root.expanded ? "#fdba74" : orb.lit ? "#e879f9" : "#c026d3"
                Behavior on color { ColorAnimation { duration: Kirigami.Units.longDuration } }
                Behavior on border.color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                layer.enabled: true
                layer.effect: MultiEffect {
                    autoPaddingEnabled: true
                    shadowEnabled: true
                    shadowColor: root.expanded ? "#fb923c" : "#c026d3"
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 0
                    shadowBlur: 1.0
                    blurMax: 24
                    shadowOpacity: root.expanded ? 0.9 : orb.lit ? 0.7 : 0.45
                }
            }
            // The logo, centred in the part of the orb above the line.
            Kirigami.Icon {
                readonly property real above: orb.height * 0.78
                width: Math.round(orb.width * 0.5)
                height: width
                x: (orb.width - width) / 2
                y: (above - height) / 2 + orb.height * 0.04
                // The Afterglow logo is a full-colour rounded square, which tinting turns
                // into a plain white block, so the Orb uses the bare "A" (images/orb-mark.svg)
                // unless someone picked their own Start icon.
                readonly property bool own: !!Plasmoid.configuration.icon && Plasmoid.configuration.icon !== "afterglow-logo"
                source: own ? Plasmoid.icon : Qt.resolvedUrl("../images/orb-mark.svg")
                isMask: !own
                color: root.expanded ? "#1a0b2e" : "white"
            }
        }

        Kirigami.Icon {
            id: logo
            visible: !button.orbStyle
            readonly property int pad: Math.round(parent.height * 0.08)
            x: pad
            width: parent.height - 2 * pad
            height: width
            anchors.verticalCenter: parent.verticalCenter
            source: Plasmoid.icon
            active: button.containsMouse || root.expanded

            // Afterglow violet glow around the logo on hover; while the menu is open it burns
            // ember, like the seam where the menu meets the horizon.
            readonly property bool lit: button.containsMouse || root.expanded
            property real glow: lit ? 1 : 0
            Behavior on glow { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
            layer.enabled: true
            layer.effect: MultiEffect {
                autoPaddingEnabled: true
                shadowEnabled: true
                shadowColor: root.expanded ? "#fb923c" : "#8b5cf6"
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
                shadowBlur: 1.0
                blurMax: 32
                shadowScale: 1.25
                shadowOpacity: logo.glow
                brightness: logo.glow * 0.12
            }
        }

        Rectangle {
            id: searchBox
            visible: button.withSearch
            anchors.left: logo.right
            anchors.leftMargin: Kirigami.Units.smallSpacing
            anchors.verticalCenter: parent.verticalCenter
            width: Kirigami.Units.gridUnit * 11 + button.extra
            height: Math.round(parent.height * 0.66)
            radius: height / 2
            color: Qt.rgba(1, 1, 1, button.containsMouse || root.expanded ? 0.12 : 0.07)
            border.width: 1
            border.color: root.expanded ? Qt.rgba(0.545, 0.361, 0.965, 0.8) : Qt.rgba(1, 1, 1, 0.1)
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
            Behavior on border.color { ColorAnimation { duration: Kirigami.Units.shortDuration } }

            Kirigami.Icon {
                id: glass
                anchors.left: parent.left
                anchors.leftMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                width: Kirigami.Units.iconSizes.small
                height: width
                source: "search"
                opacity: 0.75
            }
            PlasmaComponents3.Label {
                anchors.left: glass.right
                anchors.leftMargin: Kirigami.Units.smallSpacing * 1.5
                anchors.right: parent.right
                anchors.rightMargin: Kirigami.Units.largeSpacing
                anchors.verticalCenter: parent.verticalCenter
                text: i18n("Search")
                opacity: 0.6
                elide: Text.ElideRight
            }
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
        Window.onWindowChanged: { makeMarker(); Qt.callLater(fitToMenu); Qt.callLater(measureLine); }
        Component.onCompleted: { makeMarker(); Qt.callLater(fitToMenu); Qt.callLater(measureLine); }
        function makeMarker() {
            if (root.centreAnchor || !Window.window || !Window.window.contentItem) return;
            root.centreAnchor = markerComponent.createObject(Window.window.contentItem);
        }
    }

    fullRepresentation: FullView {
        launcher: root
    }
}
