/*
 * Halflight's Start menu: apps on the left, games on the right, and the power buttons along
 * the bottom. All apps, Servers and search results take the place of the pinned apps.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons
import org.kde.plasma.private.sessions as Sessions

Item {
    id: view

    property var launcher   // the PlasmoidItem from main.qml

    readonly property bool searching: searchField.text.length > 0
    readonly property var searchResults: launcher.runnerModel.count > 0
                                         ? launcher.runnerModel.modelForRow(0) : null

    // The menu meets the taskbar at its bottom edge when Start is on the Ember Line.
    readonly property bool fromBottom: Plasmoid.location === PlasmaCore.Types.BottomEdge

    Layout.preferredWidth: Kirigami.Units.gridUnit * 46
    Layout.preferredHeight: Kirigami.Units.gridUnit * 30
    Layout.minimumWidth: Kirigami.Units.gridUnit * 38
    Layout.minimumHeight: Kirigami.Units.gridUnit * 26

    function launch(model, index) {
        if (model) {
            model.trigger(index, "", null);
            launcher.expanded = false;
        }
    }

    function reset() {
        searchField.text = "";
        page = 0;
        searchField.forceActiveFocus();
        // servers.json is re-read (and the servers checked) each time Servers is opened,
        // so edits show up without a re-login and nothing is pinged while you game.
        runner.connectSource(recentCommand);
        runner.connectSource(statusCommand);
    }

    Connections {
        target: view.launcher
        function onExpandedChanged() {
            if (view.launcher.expanded) { view.centrePopup(); view.reset(); view.playOpen(); }
        }
    }

    Component.onCompleted: { reset(); centrePopup(); }

    // Point Plasma's popup window at the taskbar-centre marker instead of the Start button.
    function centrePopup() {
        const w = view.Window.window;
        const anchor = launcher.centreAnchor;
        if (w && anchor && w.visualParent !== undefined && w.visualParent !== anchor) {
            w.visualParent = anchor;
        }
    }
    Window.onWindowChanged: { centrePopup(); reportWidth(); }
    // Tell the Start button how wide the menu is (the islands taskbar matches it).
    function reportWidth() {
        const w = view.Window.window;
        if (w && w.width > 0) launcher.menuWidth = w.width;
    }
    Connections {
        target: view.Window.window
        function onWidthChanged() { view.reportWidth() }
    }
    Connections {
        target: view.launcher
        function onCentreAnchorChanged() { view.centrePopup() }
    }

    // ── Recently played games (Steam + Heroic) ──────────────
    property var recentGames: []
    readonly property string recentCommand: "/usr/libexec/afterglow-recent-games"
    // Footer status: seconds since boot on the first line, then Halflight Updates' state.
    readonly property string statusCommand: "cut -d' ' -f1 /proc/uptime; cat \"${XDG_CACHE_HOME:-$HOME/.cache}/afterglow/updates-state.json\" 2>/dev/null"
    property string uptimeText: ""
    property var updateState: ({})
    function applyStatus(out) {
        const lines = (out || "").split("\n");
        const secs = Math.floor(parseFloat(lines[0]) || 0);
        const d = Math.floor(secs / 86400), h = Math.floor(secs % 86400 / 3600), m = Math.floor(secs % 3600 / 60);
        uptimeText = secs <= 0 ? "" : d > 0 ? i18n("Up %1 d %2 h", d, h) : h > 0 ? i18n("Up %1 h %2 min", h, m) : i18n("Up %1 min", m);
        try { updateState = JSON.parse(lines.slice(1).join("\n") || "{}"); } catch (e) { updateState = {}; }
    }
    readonly property var gameIdPattern: /^[A-Za-z0-9_.\-]+$/
    // "Played 2 h ago", from the last-played time (seconds since 1970).
    function played(game) {
        const ts = (game && game.lastPlayed) || 0;
        if (ts <= 0) return "";
        const mins = Math.max(0, Math.floor((Date.now() / 1000 - ts) / 60));
        if (mins < 2) return i18n("Played just now");
        if (mins < 60) return i18n("Played %1 min ago", mins);
        const hours = Math.floor(mins / 60);
        if (hours < 24) return i18n("Played %1 h ago", hours);
        const days = Math.floor(hours / 24);
        return days === 1 ? i18n("Played yesterday") : i18n("Played %1 days ago", days);
    }
    function openGames(command) {
        runner.connectSource("setsid -f " + command + " >/dev/null 2>&1");
        launcher.expanded = false;
    }
    function launchGame(g) {
        if (!gameIdPattern.test(g.id) || (g.runner && !gameIdPattern.test(g.runner))) return;
        if (g.source !== "steam" && g.source !== "heroic") return;
        runner.connectSource("/usr/libexec/afterglow-recent-games --launch " + g.source + " " + g.id
                             + (g.runner ? " " + g.runner : ""));
        launcher.expanded = false;
    }

    // ── Servers (optional) ────────────────────────────────────────────────
    // Read from ~/.config/afterglow/servers.json; with no servers the tab says so.
    property var servers: []
    // Proxmox nodes first, then services ("type": "service" in servers.json),
    // each tagged with the heading to show above the first entry of its group.
    readonly property var groupedServers: {
        const isSvc = s => s.type === "service";
        const nodes = servers.filter(s => !isSvc(s));
        // Services listed by hand first, then the ones found running on the nodes.
        const svcs = servers.filter(isSvc).concat(discovered);
        const tag = (list, title) => list.map((s, i) => ({ server: s, heading: i === 0 ? title : "" }));
        return tag(nodes, i18n("Proxmox nodes")).concat(tag(svcs, i18n("Services")));
    }
    property var serverOnline: ({})

    // VMs/containers running on the Proxmox nodes, found by afterglow-discover over SSH.
    // The last scan is shown at once (--cached) while a fresh one runs in the background.
    property var discovered: []
    property var discoveryErrors: []
    readonly property string discoverCommand: "/usr/libexec/afterglow-discover"
    readonly property string discoverCachedCommand: "/usr/libexec/afterglow-discover --cached"
    property bool discovering: false
    function discover() {
        if (discovering) return;
        discovering = true;
        runner.connectSource(discoverCachedCommand);
        runner.connectSource(discoverCommand);
    }
    function applyDiscovery(stdout) {
        try {
            const d = JSON.parse(stdout || "{}");
            discovered = Array.isArray(d.services) ? d.services : [];
            discoveryErrors = Array.isArray(d.errors) ? d.errors : [];
        } catch (e) {
            console.warn("afterglow-launcher: bad discovery output:", e);
        }
    }
    readonly property string loadCommand: "cat \"$HOME/.config/afterglow/servers.json\" 2>/dev/null; true"

    readonly property var hostPattern: /^[A-Za-z0-9.:\-]+$/
    readonly property var macPattern: /^([0-9A-Fa-f]{2}[:\-]){5}[0-9A-Fa-f]{2}$/
    readonly property var userPattern: /^[a-z_][a-z0-9_\-]*$/

    function loadServers() {
        runner.connectSource(loadCommand);
    }

    // command string -> host, so results can be matched back to a server
    property var checkCommands: ({})

    // A server counts as online if its Proxmox port (default 8006) accepts a
    // connection, or failing that, if it answers ping.
    function refreshServers() {
        const map = {};
        for (const s of servers) {
            if (!hostPattern.test(s.host)) continue;
            const port = Number.isInteger(s.port) ? s.port : 8006;
            const cmd = "timeout 2 bash -c '</dev/tcp/" + s.host + "/" + port + "' 2>/dev/null"
                      + " || ping -c1 -W1 " + s.host + " >/dev/null 2>&1";
            map[cmd] = s.host;
            runner.connectSource(cmd);
        }
        checkCommands = map;
    }

    function sshTo(s) {
        const user = userPattern.test(s.sshUser || "root") ? (s.sshUser || "root") : "root";
        if (!hostPattern.test(s.host)) return;
        runner.connectSource("setsid -f konsole -e ssh -o ConnectTimeout=5 " + user + "@" + s.host);
        launcher.expanded = false;
    }

    // host -> { text, error } : what the last Wake / Shut down did, shown on the row.
    property var serverNotes: ({})
    // command string -> { host, kind } for Wake / Shut down commands still running
    property var actionCommands: ({})

    function setNote(host, text, error) {
        const next = Object.assign({}, serverNotes);
        next[host] = { text: text, error: !!error };
        serverNotes = next;
    }

    function runAction(s, kind, cmd) {
        const map = Object.assign({}, actionCommands);
        map[cmd] = { host: s.host, kind: kind,
                     login: (userPattern.test(s.sshUser || "root") ? (s.sshUser || "root") : "root") + "@" + s.host };
        actionCommands = map;
        runner.connectSource(cmd);
    }

    function wake(s) {
        if (!macPattern.test(s.mac || "")) return;
        const bcast = hostPattern.test(s.broadcast || "") ? s.broadcast : "255.255.255.255";
        setNote(s.host, i18n("Sending wake signal…"), false);
        runAction(s, "wake", "/usr/libexec/afterglow-wake " + s.mac + " " + bcast);
    }

    // Shut down over SSH (needs key login, e.g. ssh-copy-id root@host). The default
    // powers off 3 s later so the SSH session closes cleanly first; servers.json can
    // override it per server with "shutdownCommand".
    function shutdown(s) {
        const user = userPattern.test(s.sshUser || "root") ? (s.sshUser || "root") : "root";
        if (!hostPattern.test(s.host)) return;
        const remote = (typeof s.shutdownCommand === "string" && s.shutdownCommand.length > 0)
                       ? s.shutdownCommand : "systemd-run --on-active=3 systemctl poweroff";
        const quoted = "'" + remote.replace(/'/g, "'\\''") + "'";
        setNote(s.host, i18n("Sending shut-down…"), false);
        runAction(s, "shutdown", "ssh -o BatchMode=yes -o ConnectTimeout=6 -o StrictHostKeyChecking=accept-new "
                  + user + "@" + s.host + " " + quoted + " 2>&1");
    }

    function actionFinished(action, data) {
        const ok = data["exit code"] === 0;
        const out = ((data.stdout || "") + (data.stderr || "")).trim().split("\n").pop();
        if (action.kind === "wake") {
            if (ok) setNote(action.host, i18n("Wake signal sent. It usually takes a minute or two to come up."), false);
            else setNote(action.host, i18n("Couldn't send wake signal: %1", out), true);
        } else if (ok) {
            setNote(action.host, i18n("Shutting down…"), false);
        } else if (/Permission denied|publickey/.test(out)) {
            setNote(action.host, i18n("SSH key login isn't set up. Run: ssh-copy-id %1", action.login), true);
        } else {
            setNote(action.host, i18n("Couldn't shut down: %1", out || i18n("ssh failed")), true);
        }
    }

    function openWebUi(s) {
        if (typeof s.webui === "string" && /^https?:\/\//.test(s.webui)) {
            Qt.openUrlExternally(s.webui);
            launcher.expanded = false;
            return;
        }
        if (!hostPattern.test(s.host)) return;
        Qt.openUrlExternally(s.webui || ("https://" + s.host + ":" + (Number.isInteger(s.port) ? s.port : 8006)));
        launcher.expanded = false;
    }

    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === view.statusCommand) {
                view.applyStatus(data.stdout);
            } else if (source === view.recentCommand) {
                try {
                    const games = JSON.parse(data.stdout || "[]");
                    view.recentGames = Array.isArray(games) ? games : [];
                } catch (e) {
                    view.recentGames = [];
                }
            } else if (source === view.discoverCachedCommand) {
                // Only fills the list if the fresh scan hasn't already come back.
                if (view.discovering) view.applyDiscovery(data.stdout);
            } else if (source === view.discoverCommand) {
                view.discovering = false;
                view.applyDiscovery(data.stdout);
            } else if (source === view.loadCommand) {
                try {
                    const parsed = JSON.parse(data.stdout || "{}");
                    view.servers = Array.isArray(parsed.servers) ? parsed.servers : [];
                } catch (e) {
                    console.warn("afterglow-launcher: servers.json is not valid JSON:", e);
                    view.servers = [];
                }
                view.refreshServers();
            } else if (view.actionCommands[source] !== undefined) {
                const action = view.actionCommands[source];
                const map = Object.assign({}, view.actionCommands);
                delete map[source];
                view.actionCommands = map;
                view.actionFinished(action, data);
            } else if (view.checkCommands[source] !== undefined) {
                const host = view.checkCommands[source];
                const next = Object.assign({}, view.serverOnline);
                const up = data["exit code"] === 0;
                // A wake/shut-down message has done its job once the status flips.
                if (view.serverOnline[host] !== undefined && view.serverOnline[host] !== up
                        && view.serverNotes[host] && !view.serverNotes[host].error) {
                    const notes = Object.assign({}, view.serverNotes);
                    delete notes[host];
                    view.serverNotes = notes;
                }
                next[host] = up;
                view.serverOnline = next;
            }
            disconnectSource(source);
        }
    }

    Timer {
        interval: 15000
        repeat: true
        running: view.launcher.expanded && view.page === 2 && !view.searching
        onTriggered: view.refreshServers()
    }
    // Look for new/stopped services every minute while the Servers tab is open.
    Timer {
        interval: 60000
        repeat: true
        running: view.launcher.expanded && view.page === 2 && !view.searching
        onTriggered: view.discover()
    }

    Sessions.SessionManagement { id: session }

    // What the menu shows below the search: 0 pinned, 1 all apps, 2 servers.
    // Searching shows the results over whichever it is.
    property int page: 0
    // All apps, Servers and search results are only built the first time they're opened,
    // and Servers only looks for its machines while it's showing.
    property bool allOpened: false
    property bool serversOpened: false
    property bool searchOpened: false
    onPageChanged: {
        if (page === 1) allOpened = true;
        if (page === 2) { serversOpened = true; loadServers(); discover(); }
    }
    onSearchingChanged: if (searching) searchOpened = true
    function togglePage(p) { page = (page === p ? 0 : p); }
    function focusList() {
        const l = searching ? searchLoader.item : page === 1 ? allLoader.item : page === 2 ? serversLoader.item : null;
        if (l) l.list.forceActiveFocus();
        else if (page === 0) pinnedGrid.forceActiveFocus();
    }

    // Opening: a quick fade and a short rise from the taskbar. Only opacity and
    // position move, so it costs the GPU next to nothing.
    function playOpen() {
        content.opacity = 0;
        drop.y = view.fromBottom ? Kirigami.Units.gridUnit : -Kirigami.Units.gridUnit;
        openAnim.restart();
    }
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: content; property: "opacity"; to: 1; duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic }
        NumberAnimation { target: drop; property: "y"; to: 0; duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic }
    }

    component SectionHeading: PlasmaExtras.Heading {
        level: 5
        opacity: 0.75
        leftPadding: Kirigami.Units.smallSpacing
    }

    // A pill-shaped switch for All apps / Servers next to the section heading.
    component Chip: MouseArea {
        id: chip
        property string text
        property string iconName
        property bool checked: false
        signal activated()
        onClicked: activated()
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        activeFocusOnTab: true
        Accessible.name: text
        Accessible.role: Accessible.Button
        Accessible.checkable: true
        Accessible.checked: checked
        Keys.onReturnPressed: activated()
        Keys.onSpacePressed: activated()
        implicitWidth: chipRow.implicitWidth + 2 * Kirigami.Units.largeSpacing
        implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.5)
        readonly property color accent: Kirigami.Theme.highlightColor
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: chip.checked ? Qt.rgba(chip.accent.r, chip.accent.g, chip.accent.b, 0.3)
                 : chip.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
            border.width: 1
            border.color: chip.checked || chip.activeFocus ? chip.accent : Qt.rgba(1, 1, 1, 0.16)
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        }
        RowLayout {
            id: chipRow
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                source: chip.iconName
                isMask: true
                color: Kirigami.Theme.textColor
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
            }
            PlasmaComponents3.Label { text: chip.text; font: Kirigami.Theme.smallFont }
        }
    }

    Item {
        id: content
        anchors.fill: parent
        transform: Translate { id: drop }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Kirigami.Units.gridUnit

        // ── Apps ─────────────────────────────────────────────────────────
        ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        Layout.topMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.largeSpacing

        PlasmaExtras.SearchField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: i18n("Search apps, settings and files…")
            onTextChanged: view.launcher.runnerModel.query = text
            Keys.onReturnPressed: view.launch(view.searchResults, 0)
            Keys.onEnterPressed: view.launch(view.searchResults, 0)
            Keys.onEscapePressed: {
                if (text.length > 0) text = "";
                else if (view.page !== 0) view.page = 0;
                else view.launcher.expanded = false;
            }
            Keys.onDownPressed: view.focusList()
        }

        RowLayout {
            visible: !view.searching
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            SectionHeading {
                Layout.fillWidth: true
                text: view.page === 1 ? i18n("All apps") : view.page === 2 ? i18n("Servers") : i18n("Apps")
            }
            Chip {
                text: i18n("All apps"); iconName: "view-app-grid-symbolic"
                checked: view.page === 1
                onActivated: view.togglePage(1)
            }
            Chip {
                text: i18n("Servers"); iconName: "network-server-symbolic"
                checked: view.page === 2
                onActivated: view.togglePage(2)
            }
        }

        StackLayout {
            id: pages
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: view.searching ? 3 : view.page

            // 0: Pinned
            GridView {
                id: pinnedGrid
                clip: true
                model: view.launcher.favoritesModel
                readonly property int columns: Math.max(4, Math.floor(width / (Kirigami.Units.gridUnit * 4.4)))
                cellWidth: Math.floor(width / columns)
                cellHeight: Kirigami.Units.gridUnit * 5.4
                keyNavigationEnabled: true
                highlightFollowsCurrentItem: true
                delegate: AppTile {
                    width: pinnedGrid.cellWidth
                    height: pinnedGrid.cellHeight
                    isCurrent: GridView.isCurrentItem && pinnedGrid.activeFocus
                    onActivated: view.launch(pinnedGrid.model, index)
                    onContextRequested: pinMenu.show(this, model.favoriteId, true)
                }
                Keys.onReturnPressed: view.launch(model, currentIndex)
                PlasmaExtras.PlaceholderMessage {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 4
                    visible: pinnedGrid.count === 0
                    iconName: "starred-symbolic"
                    text: i18n("Nothing pinned yet")
                    explanation: i18n("Right-click an app in All apps to pin it here.")
                }
            }

            // 1: All apps, A–Z (built the first time it's needed)
            Loader {
                id: allLoader
                active: view.allOpened
                sourceComponent: Component {
                PlasmaComponents3.ScrollView {
                    property alias list: allList
                    ListView {
                        id: allList
                        model: view.launcher.allAppsModel
                        keyNavigationEnabled: true
                        section.property: "display"
                        section.criteria: ViewSection.FirstCharacter
                        section.delegate: PlasmaExtras.Heading {
                            required property string section
                            level: 5
                            text: section.toUpperCase()
                            color: Kirigami.Theme.highlightColor
                            leftPadding: Kirigami.Units.smallSpacing
                            topPadding: Kirigami.Units.smallSpacing
                        }
                        delegate: AppRow {
                            width: allList.width
                            isCurrent: ListView.isCurrentItem && allList.activeFocus
                            onActivated: view.launch(allList.model, index)
                            onContextRequested: pinMenu.show(this, model.favoriteId, false)
                        }
                        Keys.onReturnPressed: view.launch(model, currentIndex)
                    }
                }

                }
            }

            // 2: Servers (built the first time it's needed)
            Loader {
                id: serversLoader
                active: view.serversOpened
                sourceComponent: Component {
                PlasmaComponents3.ScrollView {
                    property alias list: serverList
                    ListView {
                        id: serverList
                        model: view.groupedServers
                        spacing: Kirigami.Units.smallSpacing
                        delegate: ColumnLayout {
                            id: entry
                            required property var modelData
                            readonly property var srv: modelData.server
                            width: serverList.width
                            spacing: Kirigami.Units.smallSpacing
                            PlasmaExtras.Heading {
                                visible: entry.modelData.heading !== ""
                                level: 5
                                text: entry.modelData.heading
                                color: Kirigami.Theme.highlightColor
                                leftPadding: Kirigami.Units.smallSpacing
                                topPadding: Kirigami.Units.smallSpacing
                            }
                            ServerRow {
                                Layout.fillWidth: true
                                server: entry.srv
                                isService: entry.srv.type === "service"
                                // Discovered services are only listed while running.
                                online: entry.srv.discovered === true || view.serverOnline[entry.srv.host] === true
                                checked: entry.srv.discovered === true || view.serverOnline[entry.srv.host] !== undefined
                                canWake: view.macPattern.test(entry.srv.mac || "")
                                canShutdown: entry.srv.type !== "service" && entry.srv.shutdown !== false
                                note: view.serverNotes[entry.srv.host] ? view.serverNotes[entry.srv.host].text : ""
                                noteIsError: view.serverNotes[entry.srv.host] ? view.serverNotes[entry.srv.host].error : false
                                onOpenWebUi: view.openWebUi(entry.srv)
                                onOpenSsh: view.sshTo(entry.srv)
                                onWake: view.wake(entry.srv)
                                onShutdown: view.shutdown(entry.srv)
                            }
                        }
                        // Shown instead of the list until servers.json has at least one entry.
                        PlasmaExtras.PlaceholderMessage {
                            anchors.centerIn: parent
                            width: parent.width - Kirigami.Units.gridUnit * 4
                            visible: view.servers.length === 0 && view.discovered.length === 0
                            iconName: "network-server-symbolic"
                            text: i18n("No servers are available")
                            explanation: i18n("Add your servers to ~/.config/afterglow/servers.json")
                        }
                        footer: ColumnLayout {
                            width: serverList.width
                            visible: view.servers.length > 0
                            spacing: Kirigami.Units.smallSpacing
                            // Nodes that couldn't be asked for their services (offline nodes are skipped quietly).
                            Repeater {
                                model: view.discoveryErrors.filter(e => !/No route|timed out|Connection refused|Connection timed out/.test(e.error))
                                delegate: PlasmaComponents3.Label {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.topMargin: Kirigami.Units.smallSpacing
                                    text: i18n("Couldn't list services on %1: %2", modelData.name, modelData.error)
                                    color: Kirigami.Theme.neutralTextColor
                                    font: Kirigami.Theme.smallFont
                                    wrapMode: Text.Wrap
                                }
                            }
                            PlasmaComponents3.Label {
                                Layout.fillWidth: true
                                topPadding: Kirigami.Units.largeSpacing
                                horizontalAlignment: Text.AlignHCenter
                                opacity: 0.6
                                font: Kirigami.Theme.smallFont
                                text: view.discovering ? i18n("Looking for services on your nodes…")
                                                       : i18n("Status refreshes every 15 s · edit ~/.config/afterglow/servers.json")
                            }
                        }
                    }
                }
                }
            }

            // 3: Search results (built the first time it's needed)
            Loader {
                id: searchLoader
                active: view.searchOpened
                sourceComponent: Component {
                PlasmaComponents3.ScrollView {
                    property alias list: searchList
                    ListView {
                        id: searchList
                        model: view.searchResults
                        keyNavigationEnabled: true
                        delegate: AppRow {
                            width: searchList.width
                            isCurrent: ListView.isCurrentItem && (searchList.activeFocus || index === 0)
                            onActivated: view.launch(searchList.model, index)
                            onContextRequested: pinMenu.show(this, model.favoriteId, false)
                        }
                        Keys.onReturnPressed: view.launch(model, currentIndex)
                        PlasmaExtras.PlaceholderMessage {
                            anchors.centerIn: parent
                            width: parent.width - Kirigami.Units.gridUnit * 4
                            visible: searchList.count === 0 && !view.launcher.runnerModel.querying
                            iconName: "edit-find"
                            text: i18n("No results")
                        }
                    }
                }
                }
            }
        }

        }

        // ── Games: the last one big, with Play, and the ones before it ────
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            radius: 12
            color: "#161c22"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.largeSpacing

                RowLayout {
                    Layout.fillWidth: true
                    SectionHeading { Layout.fillWidth: true; leftPadding: 0; text: i18n("Games") }
                    Chip {
                        text: i18n("All games"); iconName: "input-gaming-symbolic"
                        onActivated: view.openGames("afterglow-files games:")
                    }
                }
                GameCard {
                    visible: view.recentGames.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.maximumHeight: Kirigami.Units.gridUnit * 13
                    hero: true
                    game: view.recentGames.length > 0 ? view.recentGames[0] : ({})
                    playedText: view.played(game)
                    onActivated: view.launchGame(game)
                }
                Repeater {
                    model: view.recentGames.slice(1, 4)
                    delegate: GameRow {
                        required property var modelData
                        Layout.fillWidth: true
                        game: modelData
                        playedText: view.played(modelData)
                        onActivated: view.launchGame(modelData)
                    }
                }
                Item { visible: view.recentGames.length > 0; Layout.fillHeight: true; Layout.preferredHeight: 0 }

                // Before the first game
                ColumnLayout {
                    visible: view.recentGames.length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Kirigami.Units.largeSpacing
                    Item { Layout.fillHeight: true }
                    Kirigami.Icon {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: Kirigami.Units.iconSizes.huge
                        implicitHeight: implicitWidth
                        source: "input-gaming-symbolic"
                        isMask: true
                        color: "#7fb2d9"
                    }
                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: i18n("Games you play show up here.")
                    }
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: Kirigami.Units.largeSpacing
                        PlasmaComponents3.Button {
                            text: i18n("Open Steam"); icon.name: "steam"
                            onClicked: view.openGames("steam")
                        }
                        PlasmaComponents3.Button {
                            text: i18n("Open Heroic"); icon.name: "com.heroicgameslauncher.hgl"
                            onClicked: view.openGames("flatpak run com.heroicgameslauncher.hgl")
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }
        }
        }

        // Footer: a status strip (how long the PC has been on, updates) on the left and
        // the power capsule on the right. Who's signed in is on the taskbar already.
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            component StatusItem: MouseArea {
                id: si
                property string icon
                property string text
                property color tint: Qt.rgba(1, 1, 1, 0.6)
                property bool clickable: false
                hoverEnabled: clickable
                cursorShape: clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
                implicitWidth: siRow.implicitWidth
                implicitHeight: siRow.implicitHeight
                RowLayout {
                    id: siRow
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        source: si.icon
                        color: si.tint
                        isMask: true
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: implicitWidth
                    }
                    PlasmaComponents3.Label {
                        text: si.text
                        color: si.tint
                        font.underline: si.clickable && si.containsMouse
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                }
            }

            StatusItem {
                icon: "chronometer"
                text: view.uptimeText
                visible: text.length > 0
            }
            StatusItem {
                readonly property var u: view.updateState
                icon: u.restart ? "system-reboot" : u.available ? "update-none" : "checkmark"
                text: u.restart ? i18n("Restart to update") : u.available ? i18n("Update ready") : i18n("Up to date")
                tint: u.restart ? "#bcd9ed" : u.available ? "#bcd9ed" : Qt.rgba(1, 1, 1, 0.45)
                clickable: true
                onClicked: { runner.connectSource("setsid -f afterglow-updates >/dev/null 2>&1"); view.launcher.expanded = false; }
            }

            Item { Layout.fillWidth: true }

            component PowerButton: PlasmaComponents3.ToolButton {
                display: PlasmaComponents3.AbstractButton.IconOnly
                flat: true
                PlasmaComponents3.ToolTip.text: text
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.delay: Kirigami.Units.toolTipDelay
            }

            // The power capsule: four icon buttons and a labelled Shut down.
            Rectangle {
                Layout.preferredWidth: capsule.implicitWidth + 2 * Kirigami.Units.smallSpacing
                Layout.preferredHeight: capsule.implicitHeight + 2 * Kirigami.Units.smallSpacing
                radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.06)

                RowLayout {
                    id: capsule
                    anchors.centerIn: parent
                    spacing: 0
                    PowerButton { text: i18n("Lock");     icon.name: "system-lock-screen"; visible: session.canLock;    onClicked: { view.launcher.expanded = false; session.lock(); } }
                    PowerButton { text: i18n("Sign out"); icon.name: "system-log-out";     visible: session.canLogout;  onClicked: session.requestLogout() }
                    PowerButton { text: i18n("Sleep");    icon.name: "system-suspend";     visible: session.canSuspend; onClicked: { view.launcher.expanded = false; session.suspend(); } }
                    PowerButton { text: i18n("Restart");  icon.name: "system-reboot";      visible: session.canReboot;  onClicked: { view.launcher.expanded = false; session.requestReboot(); } }

                    MouseArea {
                        id: shutDown
                        visible: session.canShutdown
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        implicitWidth: sdRow.implicitWidth + 2 * Kirigami.Units.largeSpacing
                        implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.8)
                        Accessible.name: i18n("Shut down")
                        Accessible.role: Accessible.Button
                        onClicked: { view.launcher.expanded = false; session.requestShutdown(); }
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: Qt.rgba(1, 1, 1, shutDown.containsMouse ? 0.12 : 0)
                        }
                        RowLayout {
                            id: sdRow
                            anchors.centerIn: parent
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                source: "system-shutdown"
                                color: "white"
                                isMask: true
                                implicitWidth: Kirigami.Units.iconSizes.small
                                implicitHeight: implicitWidth
                            }
                            PlasmaComponents3.Label { text: i18n("Shut down"); color: "white" }
                        }
                    }
                }
            }
        }
    }
    }

    // Right-click menu: pin / unpin, in Start and on the taskbar
    PlasmaExtras.Menu {
        id: pinMenu
        property string favoriteId: ""
        property bool pinned: false
        // The app's desktop file id, as the taskbar knows it (e.g. org.kde.dolphin.desktop).
        readonly property string desktopId: favoriteId.replace(/^applications:/, "")
        readonly property bool canPinTaskbar: /^[A-Za-z0-9_.+-]+\.desktop$/.test(desktopId)
        readonly property bool onTaskbar: view.taskbarPins.indexOf(desktopId) >= 0

        function show(item, favId, isPinned) {
            if (!favId) return;
            favoriteId = favId;
            pinned = isPinned || view.launcher.favoritesModel.isFavorite(favId);
            view.readTaskbarPins();
            visualParent = item;
            openRelative();
        }

        PlasmaExtras.MenuItem {
            text: pinMenu.pinned ? i18n("Unpin from Start") : i18n("Pin to Start")
            icon: pinMenu.pinned ? "window-unpin" : "window-pin"
            onClicked: {
                if (pinMenu.pinned) view.launcher.favoritesModel.removeFavorite(pinMenu.favoriteId);
                else view.launcher.favoritesModel.addFavorite(pinMenu.favoriteId);
            }
        }
        PlasmaExtras.MenuItem {
            visible: pinMenu.canPinTaskbar
            text: pinMenu.onTaskbar ? i18n("Unpin from taskbar") : i18n("Pin to taskbar")
            icon: pinMenu.onTaskbar ? "window-unpin" : "pin"
            onClicked: view.setTaskbarPin(pinMenu.desktopId, !pinMenu.onTaskbar)
        }
    }

    // ── Taskbar pins (via afterglow-taskbar-pin) ─────────────────────────
    property var taskbarPins: []
    readonly property string taskbarCommand: "/usr/libexec/afterglow-taskbar-pin"
    function readTaskbarPins() { taskbar.connectSource(taskbarCommand + " list"); }
    function setTaskbarPin(id, on) {
        if (!/^[A-Za-z0-9_.+-]+\.desktop$/.test(id)) return;
        taskbar.connectSource(taskbarCommand + (on ? " pin " : " unpin ") + id);
    }
    P5Support.DataSource {
        id: taskbar
        engine: "executable"
        onNewData: (source, data) => {
            view.taskbarPins = (data.stdout || "").split("\n").filter(l => l);
            disconnectSource(source);
        }
    }
}
