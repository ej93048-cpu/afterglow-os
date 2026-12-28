/*
 * Halflight's control centre: one taskbar button (network, volume and battery icons, and a
 * microphone while an app is using it) that opens a panel in two halves, this PC and games.
 * It goes through afterglow-quicksettings, afterglow-controllers, afterglow-clips and
 * halflight-fps and halflight-game-mode. Meta+C opens it.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils

PlasmoidItem {
    id: root

    readonly property string helper: "/usr/libexec/afterglow-quicksettings"
    readonly property string statusCommand: helper + " status"
    readonly property string micCommand: helper + " mic"
    property var st: ({ wifi: {}, bluetooth: {}, volume: {}, outputs: [], dnd: {}, mic: { inUse: [] }, nightlight: {},
                        profile: {}, displays: [], battery: {} })
    readonly property string screensCommand: helper + " screens"
    readonly property string padsCommand: "afterglow-controllers --json"
    readonly property string fps: "/usr/libexec/halflight-fps"
    readonly property string fpsCommand: fps + " status"
    property var screens: []            // those whose brightness can be changed
    property var pads: []
    property var hud: ({ on: false, ready: true })
    readonly property string gaming: "/usr/libexec/halflight-game-mode"
    readonly property string gamingCommand: gaming + " status"
    property var game: ({ on: true, playing: false, game: "" })
    // The other half of the panel, read only while it is open.
    function refreshMore() {
        exec.connectSource(screensCommand);
        exec.connectSource(padsCommand);
        exec.connectSource(fpsCommand);
        exec.connectSource(gamingCommand);
    }

    function refresh() { exec.connectSource(statusCommand) }
    function act(args) {
        exec.connectSource(helper + " " + args);
    }

    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 10
    hideOnWindowDeactivate: true
    toolTipMainText: i18n("Control centre")
    toolTipSubText: netText + (st.volume.available ? " · " + i18n("Volume %1%", st.volume.level) : "")
                    + (st.battery.present ? " · " + i18n("Battery %1%", st.battery.percent) : "")
                    + (micInUse ? "\n" + micText : "")

    readonly property string netIcon: st.wifi.wired ? "network-wired-activated"
        : !st.wifi.enabled ? "network-wireless-disconnected"
        : st.wifi.ssid ? (st.wifi.signal > 75 ? "network-wireless-signal-excellent" : st.wifi.signal > 50 ? "network-wireless-signal-good"
                          : st.wifi.signal > 25 ? "network-wireless-signal-ok" : "network-wireless-signal-weak")
        : "network-wireless-disconnected"
    readonly property string netText: st.wifi.wired ? i18n("Wired") : st.wifi.ssid ? st.wifi.ssid
        : st.wifi.enabled ? i18n("Not connected") : i18n("Wi-Fi off")
    readonly property string volIcon: st.volume.muted || st.volume.level === 0 ? "audio-volume-muted"
        : st.volume.level < 34 ? "audio-volume-low" : st.volume.level < 67 ? "audio-volume-medium" : "audio-volume-high"
    readonly property string batIcon: {
        const p = st.battery.percent || 0;
        const lvl = p >= 90 ? "100" : p >= 70 ? "080" : p >= 50 ? "060" : p >= 30 ? "040" : p >= 15 ? "020" : "010";
        return "battery-" + lvl + (st.battery.charging ? "-charging" : "");
    }
    // Apps recording from the microphone right now (e.g. Discord in a voice channel)
    readonly property var micApps: (st.mic && st.mic.inUse) || []
    readonly property bool micInUse: micApps.length > 0
    readonly property string micAppsText: micApps.length > 2 ? i18n("%1 and %2 more", micApps[0], micApps.length - 1)
                                         : micApps.join(i18n(" and "))
    readonly property string micText: !micInUse ? "" : st.mic.muted ? i18n("Microphone muted · %1 is listening", micAppsText)
                                      : i18n("%1 is using the microphone", micAppsText)
    readonly property var profileNames: ({ "power-saver": i18n("Quiet"), "balanced": i18n("Balanced"), "performance": i18n("Fast") })

    // Keep the mixer in the existing control centre window. It only reads playback
    // streams while open; neither opening it nor refreshing it changes audio routing.
    property bool mixerOpen: false
    property bool mixerAvailable: false
    readonly property string mixerCommand: "/usr/libexec/halflight-mixer"
    ListModel { id: mixerStreams }
    function refreshMixer() {
        if (root.expanded && root.mixerOpen) exec.connectSource(mixerCommand + " list");
    }
    function updateMixer(data) {
        root.mixerAvailable = data.available === true;
        const incoming = data.streams || [];
        // Preserve existing delegates during a refresh so dragging a slider is uninterrupted.
        for (let i = mixerStreams.count - 1; i >= 0; --i) {
            if (!incoming.some(s => s.id === mixerStreams.get(i).streamId)) mixerStreams.remove(i);
        }
        for (const stream of incoming) {
            let index = -1;
            for (let i = 0; i < mixerStreams.count; ++i) {
                if (mixerStreams.get(i).streamId === stream.id) { index = i; break; }
            }
            const row = { streamId: stream.id, appName: stream.name, streamLevel: stream.level, streamMuted: stream.muted };
            if (index < 0) mixerStreams.append(row);
            else mixerStreams.set(index, row);
        }
    }
    Timer { interval: 2000; repeat: true; running: root.expanded && root.mixerOpen; triggeredOnStart: true; onTriggered: root.refreshMixer() }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            if (source === root.mixerCommand + " list") {
                try { root.updateMixer(JSON.parse(data.stdout)); } catch (e) { root.updateMixer({available: false, streams: []}); }
            } else if (source.startsWith(root.mixerCommand + " ")) {
                // The next poll reads the updated stream without touching master volume.
            } else if (source === root.statusCommand) {
                try { root.st = JSON.parse(data.stdout); } catch (e) {}
            } else if (source === root.micCommand) {
                try {
                    const s = Object.assign({}, root.st);
                    s.mic = JSON.parse(data.stdout);
                    root.st = s;
                } catch (e) {}
            } else if (source === root.screensCommand) {
                try { root.screens = JSON.parse(data.stdout).screens.filter(s => s.enabled && s.brightnessCapable); } catch (e) {}
            } else if (source === root.padsCommand) {
                try { root.pads = JSON.parse(data.stdout).controllers; } catch (e) {}
            } else if (source === root.fpsCommand) {
                try { root.hud = JSON.parse(data.stdout); } catch (e) {}
            } else if (source === root.gamingCommand) {
                try { root.game = JSON.parse(data.stdout); } catch (e) {}
            } else {
                // an action finished: show its effect
                root.refresh();
                if (source.startsWith(root.fps)) exec.connectSource(root.fpsCommand);
                if (source.startsWith(root.gaming)) exec.connectSource(root.gamingCommand);
            }
            disconnectSource(source);
        }
    }
    Timer { interval: root.expanded ? 3000 : 20000; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.refresh() }
    // The taskbar's microphone indicator needs to show up quickly when an app starts
    // recording, so the microphone alone is checked more often than everything else.
    Timer { interval: 2000; repeat: true; running: !root.expanded; onTriggered: exec.connectSource(root.micCommand) }
    Timer { interval: 6000; repeat: true; running: root.expanded; onTriggered: { exec.connectSource(root.padsCommand); exec.connectSource(root.gamingCommand); } }
    onExpandedChanged: { if (root.expanded) { refresh(); refreshMore(); } else { root.mixerOpen = false; } }

    Mpris.Mpris2Model { id: mpris }
    readonly property var player: mpris.currentPlayer
    readonly property bool hasTrack: !!player && !!player.track

    component Heading: PlasmaComponents3.Label {
        font.weight: Font.DemiBold
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    component Tiles: GridLayout {
        Layout.fillWidth: true
        columns: 2
        rowSpacing: Kirigami.Units.largeSpacing
        columnSpacing: Kirigami.Units.largeSpacing
    }

    compactRepresentation: MouseArea {
        id: button
        hoverEnabled: true
        property bool wasExpanded: false
        onPressed: wasExpanded = root.expanded
        onClicked: root.expanded = !wasExpanded
        Layout.minimumWidth: icons.implicitWidth + Kirigami.Units.largeSpacing * 2
        Layout.preferredWidth: Layout.minimumWidth

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: Kirigami.Units.smallSpacing
            anchors.bottomMargin: Kirigami.Units.smallSpacing
            radius: Kirigami.Units.cornerRadius * 2
            color: Qt.rgba(1, 1, 1, button.containsMouse || root.expanded ? 0.08 : 0)
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        }
        RowLayout {
            id: icons
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing * 1.5
            readonly property int size: Kirigami.Units.iconSizes.small
            Kirigami.Icon { source: root.netIcon; implicitWidth: icons.size; implicitHeight: icons.size }
            Kirigami.Icon { source: root.volIcon; implicitWidth: icons.size; implicitHeight: icons.size; visible: !!root.st.volume.available }
            Kirigami.Icon { source: root.batIcon; implicitWidth: icons.size; implicitHeight: icons.size; visible: !!root.st.battery.present }
            // Microphone in use: shows only while an app records from it. Click it to
            // mute or unmute without opening the flyout.
            Kirigami.Icon {
                id: micIndicator
                visible: root.micInUse
                source: root.st.mic.muted ? "microphone-sensitivity-muted" : "audio-input-microphone"
                implicitWidth: icons.size; implicitHeight: icons.size
                color: root.st.mic.muted ? Kirigami.Theme.textColor : "#e6a95c"
                isMask: !root.st.mic.muted
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -Kirigami.Units.smallSpacing
                    hoverEnabled: true
                    onClicked: root.act("mic-mute")
                    PlasmaComponents3.ToolTip.text: root.micText + "\n" + (root.st.mic.muted ? i18n("Click to unmute") : i18n("Click to mute"))
                    PlasmaComponents3.ToolTip.visible: containsMouse
                }
            }
        }
        // Scroll over the button to change the volume, like the stock volume icon.
        onWheel: wheel => {
            const step = wheel.angleDelta.y > 0 ? 5 : -5;
            root.act("volume " + Math.max(0, Math.min(100, (root.st.volume.level || 0) + step)));
        }
    }

    fullRepresentation: Item {
        id: panel
        readonly property int pad: Kirigami.Units.gridUnit
        implicitWidth: Kirigami.Units.gridUnit * 42
        implicitHeight: halves.implicitHeight
        Layout.preferredWidth: implicitWidth
        Layout.minimumWidth: implicitWidth
        Layout.maximumWidth: implicitWidth
        Layout.preferredHeight: implicitHeight
        Layout.minimumHeight: implicitHeight
        Layout.maximumHeight: implicitHeight

        RowLayout {
            id: halves
            width: parent.width
            spacing: panel.pad
            uniformCellSizes: true

            // ---------------------------------------------------------- This PC
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                Layout.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing

                Heading { text: i18n("This PC") }

                Rectangle {
                    Layout.fillWidth: true
                    visible: root.hasTrack
                    implicitHeight: Kirigami.Units.gridUnit * 3.4
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.05)
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing
                        spacing: Kirigami.Units.largeSpacing
                        Image {
                            visible: status === Image.Ready
                            source: root.player ? (root.player.artUrl || "") : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(96, 96)
                            asynchronous: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: height
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            PlasmaComponents3.Label {
                                Layout.fillWidth: true
                                text: root.player ? (root.player.track || "") : ""
                                textFormat: Text.PlainText
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            PlasmaComponents3.Label {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: root.player ? (root.player.artist || root.player.identity || "") : ""
                                textFormat: Text.PlainText
                                font: Kirigami.Theme.smallFont
                                opacity: 0.75
                                elide: Text.ElideRight
                            }
                        }
                        PlasmaComponents3.ToolButton {
                            icon.name: "media-skip-backward"
                            Accessible.name: i18n("Previous")
                            enabled: !!root.player && root.player.canGoPrevious
                            onClicked: root.player.Previous()
                        }
                        PlasmaComponents3.ToolButton {
                            readonly property bool playing: !!root.player && root.player.playbackStatus === Mpris.PlaybackStatus.Playing
                            icon.name: playing ? "media-playback-pause" : "media-playback-start"
                            Accessible.name: playing ? i18n("Pause") : i18n("Play")
                            onClicked: root.player.PlayPause()
                        }
                        PlasmaComponents3.ToolButton {
                            icon.name: "media-skip-forward"
                            Accessible.name: i18n("Next")
                            enabled: !!root.player && root.player.canGoNext
                            onClicked: root.player.Next()
                        }
                    }
                }

                Tiles {
                    Tile {
                        icon: root.st.wifi.wired && !root.st.wifi.available ? "network-wired" : "network-wireless"
                        title: root.st.wifi.wired && !root.st.wifi.available ? i18n("Network") : i18n("Wi-Fi")
                        available: !!root.st.wifi.available || !!root.st.wifi.wired
                        on: root.st.wifi.available ? !!root.st.wifi.enabled : !!root.st.wifi.wired
                        subtitle: !available ? i18n("No adapter") : !root.st.wifi.available ? i18n("Wired")
                                  : !root.st.wifi.enabled ? i18n("Off") : root.st.wifi.ssid || i18n("Not connected")
                        // A PC with only a cable has nothing to switch off here.
                        onToggled: {
                            if (root.st.wifi.available) root.act("wifi " + (on ? "off" : "on"));
                            else { KCMUtils.KCMLauncher.openSystemSettings("kcm_networkmanagement"); root.expanded = false; }
                        }
                    }
                    Tile {
                        icon: "network-bluetooth"
                        title: i18n("Bluetooth")
                        available: !!root.st.bluetooth.available
                        on: !!root.st.bluetooth.powered
                        subtitle: !available ? i18n("No adapter") : on ? i18n("On") : i18n("Off")
                        onToggled: root.act("bluetooth " + (on ? "off" : "on"))
                    }
                    Tile {
                        icon: on ? "notifications-disabled" : "notifications"
                        title: i18n("Do Not Disturb")
                        on: !!root.st.dnd.on
                        subtitle: on ? i18n("On") : root.game.playing ? i18n("On while you play") : root.st.dnd.whenFullscreen ? i18n("On in full screen") : i18n("Off")
                        onToggled: root.act("dnd " + (on ? "off" : "on"))
                    }
                    Tile {
                        icon: "redshift-status-on"
                        title: i18n("Night Light")
                        available: root.st.nightlight.available !== false
                        on: !!root.st.nightlight.warm
                        subtitle: !available ? i18n("Not available") : on ? i18n("On")
                                  : root.st.nightlight.on ? (root.st.nightlight.constant ? i18n("Paused") : i18n("Scheduled")) : i18n("Off")
                        onToggled: root.act("nightlight " + (on ? "off" : "on"))
                    }
                }

                Level {
                    visible: !!root.st.volume.available
                    icon: root.volIcon
                    name: i18n("Volume")
                    value: root.st.volume.level || 0
                    onIconClicked: root.act("mute")
                    onMoved: v => root.act("volume " + v)
                }
                PlasmaComponents3.Button {
                    Layout.fillWidth: true
                    text: i18n("Application volumes")
                    Accessible.description: root.mixerOpen ? i18n("Hide application volume controls") : i18n("Show application volume controls")
                    icon.name: root.mixerOpen ? "go-up" : "go-down"
                    onClicked: root.mixerOpen = !root.mixerOpen
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    visible: root.mixerOpen && (!root.mixerAvailable || mixerStreams.count === 0)
                    text: root.mixerAvailable ? i18n("No applications are playing audio") : i18n("No audio streams available")
                    wrapMode: Text.WordWrap
                    opacity: 0.75
                }
                ListView {
                    id: appVolumes
                    PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {}
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(contentHeight, Kirigami.Units.gridUnit * 10)
                    visible: root.mixerOpen && root.mixerAvailable && mixerStreams.count > 0
                    clip: true
                    spacing: Kirigami.Units.smallSpacing
                    model: mixerStreams
                    delegate: ColumnLayout {
                        required property int streamId
                        required property string appName
                        required property int streamLevel
                        required property bool streamMuted
                        width: appVolumes.width
                        spacing: Kirigami.Units.smallSpacing
                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            text: appName
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Level {
                            icon: streamMuted ? "audio-volume-muted" : "audio-volume-high"
                            name: appName
                            actionName: streamMuted ? i18n("Unmute %1", appName) : i18n("Mute %1", appName)
                            value: streamLevel
                            onIconClicked: exec.connectSource(root.mixerCommand + " mute " + streamId)
                            onMoved: v => exec.connectSource(root.mixerCommand + " volume " + streamId + " " + v)
                        }
                    }
                }
                Level {
                    visible: root.screens.length > 0
                    icon: "brightness-high-symbolic"
                    name: i18n("Brightness")
                    tint: "#f0a868"
                    from: 5
                    value: root.screens.length ? root.screens[0].brightness : 100
                    onMoved: v => {
                        root.act("screen-set " + root.screens.map(s => "output." + s.name + ".brightness." + v).join(" "));
                        root.screens = root.screens.map(s => Object.assign({}, s, { brightness: v }));
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing
                    PlasmaComponents3.ComboBox {
                        Layout.fillWidth: true
                        visible: (root.st.outputs || []).length > 0
                        Accessible.name: i18n("Play sound through")
                        model: (root.st.outputs || []).map(o => o.label)
                        currentIndex: (root.st.outputs || []).findIndex(o => o.default)
                        onActivated: index => root.act("output " + root.st.outputs[index].id)
                    }
                    PlasmaComponents3.ToolButton {
                        visible: !!root.st.mic.available
                        icon.name: root.st.mic.muted ? "microphone-sensitivity-muted" : "audio-input-microphone"
                        checked: !!root.st.mic.muted
                        text: root.st.mic.muted ? i18n("Mic muted") : i18n("Mic on")
                        onClicked: root.act("mic-mute")
                        PlasmaComponents3.ToolTip.text: root.micInUse ? root.micText : root.st.mic.muted ? i18n("Unmute the microphone") : i18n("Mute the microphone")
                        PlasmaComponents3.ToolTip.visible: hovered
                    }
                }

                Item { Layout.fillHeight: true }
                RowLayout {
                    Layout.fillWidth: true
                    Kirigami.Icon {
                        visible: !!root.st.battery.present
                        source: root.batIcon
                        implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth
                    }
                    PlasmaComponents3.Label {
                        visible: !!root.st.battery.present
                        text: (root.st.battery.percent || 0) + "%" + (root.st.battery.charging ? i18n(", charging") : "")
                        opacity: 0.8
                    }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents3.ToolButton {
                        icon.name: "network-wired-symbolic"
                        text: i18n("Network")
                        onClicked: { KCMUtils.KCMLauncher.openSystemSettings("kcm_networkmanagement"); root.expanded = false; }
                    }
                    PlasmaComponents3.ToolButton {
                        icon.name: "configure"
                        text: i18n("Settings")
                        onClicked: { exec.connectSource("afterglow-settings"); root.expanded = false; }
                    }
                }
            }

            // ---------------------------------------------------------- Games
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                implicitHeight: games.implicitHeight + Kirigami.Units.gridUnit * 2
                radius: 12
                color: "#161c22"

                ColumnLayout {
                    id: games
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.gridUnit
                    spacing: Kirigami.Units.largeSpacing

                    Heading { text: i18n("Games") }

                    // Quiet, Balanced, Fast
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: Kirigami.Units.gridUnit * 2.4
                        visible: !!root.st.profile.available
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.06)
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 0
                            Repeater {
                                model: ["power-saver", "balanced", "performance"].filter(p => (root.st.profile.choices || []).indexOf(p) >= 0)
                                delegate: MouseArea {
                                    id: speed
                                    required property string modelData
                                    readonly property bool chosen: root.st.profile.active === modelData
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.preferredWidth: 1
                                    hoverEnabled: true
                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.RadioButton
                                    Accessible.name: root.profileNames[modelData]
                                    Accessible.checked: chosen
                                    Keys.onSpacePressed: clicked(null)
                                    onClicked: root.act("profile " + modelData)
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        color: speed.containsMouse && !speed.chosen ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                                        border.width: speed.activeFocus ? 2 : 0
                                        border.color: "#7fb2d9"
                                    }
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 7
                                        visible: speed.chosen
                                        gradient: Gradient {
                                            GradientStop { position: 0; color: "#f0a868" }
                                            GradientStop { position: 1; color: "#e18545" }
                                        }
                                    }
                                    PlasmaComponents3.Label {
                                        anchors.centerIn: parent
                                        text: root.profileNames[speed.modelData]
                                        color: speed.chosen ? "#1c1410" : Kirigami.Theme.textColor
                                        font.weight: speed.chosen ? Font.DemiBold : Font.Normal
                                    }
                                }
                            }
                        }
                    }

                    // Fast, quiet and no updates while a game runs
                    Tile {
                        icon: "input-gaming"
                        title: i18n("Game mode")
                        on: !!root.game.on
                        subtitle: !on ? i18n("Off") : !root.game.playing ? i18n("Turns on when you start a game")
                                  : root.game.game ? i18n("Playing %1", root.game.game) : i18n("On, a game is running")
                        onToggled: exec.connectSource(root.gaming + (on ? " off" : " on"))
                    }

                    Tiles {
                        Tile {
                            icon: "camera-video-symbolic"
                            title: i18n("Save a clip")
                            subtitle: i18n("The last 30 seconds")
                            onToggled: { exec.connectSource("/usr/libexec/afterglow-clips save"); root.expanded = false; }
                        }
                        Tile {
                            icon: "speedometer"
                            title: i18n("Show FPS")
                            on: !!root.hud.on
                            // Steam hands its own settings on to games, so the first time needs a new sign-in.
                            subtitle: !on ? i18n("Off") : root.hud.ready ? i18n("On in games") : i18n("After you next sign in")
                            onToggled: exec.connectSource(root.fps + (on ? " off" : " on"))
                        }
                        Tile {
                            Layout.columnSpan: 2
                            icon: "view-fullscreen"
                            title: i18n("Big Picture")
                            subtitle: i18n("Steam, full screen")
                            onToggled: { exec.connectSource("steam steam://open/bigpicture"); root.expanded = false; }
                        }
                    }

                    // Controllers and their batteries
                    Tiles {
                        columns: root.pads.length > 1 ? 2 : 1
                        Repeater {
                            model: root.pads.slice(0, 4)
                            delegate: Rectangle {
                                id: pad
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: Kirigami.Units.gridUnit * 3.2
                                radius: 10
                                color: Qt.rgba(1, 1, 1, 0.06)
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
                                    anchors.rightMargin: Kirigami.Units.largeSpacing * 1.5
                                    spacing: Kirigami.Units.largeSpacing
                                    Kirigami.Icon {
                                        source: "input-gaming"
                                        isMask: true
                                        color: Kirigami.Theme.textColor
                                        implicitWidth: Kirigami.Units.iconSizes.smallMedium
                                        implicitHeight: implicitWidth
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: Kirigami.Units.smallSpacing
                                        RowLayout {
                                            PlasmaComponents3.Label {
                                                Layout.fillWidth: true
                                                text: pad.modelData.name
                                                textFormat: Text.PlainText
                                                elide: Text.ElideRight
                                            }
                                            PlasmaComponents3.Label {
                                                text: pad.modelData.battery === null ? pad.modelData.batteryText : pad.modelData.battery + "%"
                                                font: Kirigami.Theme.smallFont
                                                opacity: 0.75
                                            }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true
                                            visible: pad.modelData.battery !== null
                                            implicitHeight: 4
                                            radius: 2
                                            color: Qt.rgba(1, 1, 1, 0.14)
                                            Rectangle {
                                                width: parent.width * (pad.modelData.battery || 0) / 100
                                                height: 4
                                                radius: 2
                                                color: pad.modelData.low ? "#e6a95c" : "#7fb2d9"
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Tile {
                            visible: root.pads.length === 0
                            icon: "input-gaming"
                            title: i18n("No controller connected")
                            subtitle: i18n("Connect one")
                            onToggled: { exec.connectSource("afterglow-controllers"); root.expanded = false; }
                        }
                    }

                    Repeater {
                        model: (root.st.displays || []).filter(d => d.rates.length > 1)
                        delegate: RowLayout {
                            id: rate
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.largeSpacing
                            Kirigami.Icon { source: "video-display"; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth }
                            PlasmaComponents3.Label {
                                Layout.fillWidth: true
                                text: root.st.displays.length > 1 ? i18n("Refresh rate, %1", rate.modelData.name) : i18n("Refresh rate")
                                elide: Text.ElideRight
                            }
                            PlasmaComponents3.ComboBox {
                                model: rate.modelData.rates.map(r => r.hz + " Hz")
                                currentIndex: rate.modelData.rates.findIndex(r => r.id === rate.modelData.currentId)
                                onActivated: index => root.act("mode " + rate.modelData.name + " " + rate.modelData.rates[index].id)
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }
        }
    }
}
