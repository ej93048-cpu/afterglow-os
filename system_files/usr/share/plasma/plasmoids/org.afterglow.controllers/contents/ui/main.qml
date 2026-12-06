/*
 * Afterglow Controller Alerts: a small glowing pill just above the taskbar, in the same
 * style as Now Playing, when a game controller connects ("DualSense connected · 85%")
 * or its battery runs low (amber, at the level chosen in Afterglow Controllers).
 *
 * Controllers and batteries come from `afterglow-controllers --json`, read every few
 * seconds. When Now Playing's pill is up, this one sits just above it. Clicking the pill
 * opens Afterglow Controllers; it can be turned off there.
 *
 * The widget itself takes no room on the taskbar; the pill is its own small window.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris

PlasmoidItem {
    id: root

    // Afterglow colours
    readonly property color bg: "#161822"
    readonly property color violet: "#8b5cf6"
    readonly property color magenta: "#d946ef"
    readonly property color amber: "#f59e0b"
    readonly property color textMain: "#ece9f7"
    readonly property color textDim: "#9a96b3"

    readonly property int glow: 14
    readonly property int pillW: Kirigami.Units.gridUnit * 15
    readonly property int pillH: Kirigami.Units.gridUnit * 2.4
    readonly property int nowPlayingH: Kirigami.Units.gridUnit * 3     // Now Playing's pill

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: compactRepresentation

    readonly property bool editing: Plasmoid.containment && Plasmoid.containment.corona
                                    && Plasmoid.containment.corona.editMode
    compactRepresentation: Item {
        readonly property int size: root.editing ? Kirigami.Units.iconSizes.small : 0
        implicitWidth: size
        implicitHeight: size
        Layout.minimumWidth: size
        Layout.preferredWidth: size
        Layout.maximumWidth: size
        Kirigami.Icon { anchors.fill: parent; visible: root.editing; source: "input-gaming" }
    }

    // ------------------------------------------------------------------ controllers
    readonly property string command: "afterglow-controllers --json"
    property var known: ({})            // id -> was low, for the controllers seen last time
    property bool first: true           // the first reading, at login

    P5Support.DataSource {
        id: reader
        engine: "executable"
        interval: 4000
        connectedSources: [root.command]
        onNewData: (source, data) => {
            let status;
            try { status = JSON.parse(data.stdout || "{}"); } catch (e) { return; }
            root.update(status);
        }
    }

    P5Support.DataSource {                 // opens Afterglow Controllers from the pill
        id: opener
        engine: "executable"
        onNewData: source => disconnectSource(source)
    }

    function update(status) {
        const pads = status.controllers || [];
        const now = {};
        let event = null;
        for (const c of pads) {
            now[c.id] = c.low;
            if (root.first) {                // already there at login: only warn if low
                if (c.low) event = { pad: c, low: true, text: "Battery low" };
                continue;
            }
            if (!(c.id in root.known)) {
                event = { pad: c, low: c.low, text: c.low ? "Battery low" : "Connected" };
            } else if (c.low && !root.known[c.id]) {
                event = { pad: c, low: true, text: "Battery low" };
            }
        }
        root.known = now;
        root.first = false;
        if (event && status.pill !== false) show(event);
    }

    // ------------------------------------------------------------------ show / hide
    property var shown: null            // {pad, low, text} while the pill is up
    property bool active: false
    readonly property bool wanted: active && !!shown && !editing

    function show(event) {
        shown = event;
        active = true;
        hideTimer.interval = event.low ? 12000 : 6000;
        hideTimer.restart();
    }
    Timer {
        id: hideTimer
        onTriggered: {
            if (pillHover.hovered) restart();
            else root.active = false;
        }
    }

    // Sit above Now Playing's pill while music plays (it's in the same spot).
    Mpris.Mpris2Model { id: mpris }
    readonly property bool musicUp: !!mpris.currentPlayer
                                    && mpris.currentPlayer.playbackStatus === Mpris.PlaybackStatus.Playing
                                    && !!mpris.currentPlayer.track

    // ------------------------------------------------------------------ the pill
    PlasmaCore.Dialog {
        id: pill
        type: PlasmaCore.Dialog.Notification
        location: PlasmaCore.Types.Floating
        flags: Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        backgroundHints: PlasmaCore.Dialog.NoBackground
        hideOnWindowDeactivate: false
        visible: false

        readonly property rect screen: Plasmoid.containment ? Plasmoid.containment.screenGeometry : Qt.rect(0, 0, 0, 0)
        readonly property rect avail: Plasmoid.containment ? Plasmoid.containment.availableScreenRect : Qt.rect(0, 0, 0, 0)
        x: screen.x + avail.x + Math.round((avail.width - width) / 2)
        y: screen.y + avail.y + avail.height - height + root.glow - Kirigami.Units.smallSpacing
           - (root.musicUp ? root.nowPlayingH + Kirigami.Units.largeSpacing : 0)

        mainItem: Item {
            id: frame
            width: root.pillW + 2 * root.glow
            height: root.pillH + 2 * root.glow

            readonly property var pad: root.shown ? root.shown.pad : ({})
            readonly property bool low: !!root.shown && root.shown.low
            readonly property color tone: low ? root.amber : root.violet
            readonly property bool hasBattery: pad.battery !== null && pad.battery !== undefined

            opacity: 0
            property real lift: 10
            states: State {
                name: "shown"; when: root.wanted
                PropertyChanges { frame.opacity: 1; frame.lift: 0 }
            }
            transitions: [
                Transition {
                    to: "shown"
                    ScriptAction { script: pill.visible = true }
                    NumberAnimation { properties: "opacity,lift"; duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic }
                },
                Transition {
                    from: "shown"
                    SequentialAnimation {
                        NumberAnimation { properties: "opacity,lift"; duration: Kirigami.Units.longDuration; easing.type: Easing.InCubic }
                        ScriptAction { script: pill.visible = false }
                    }
                }
            ]

            Rectangle {
                id: glowSource
                x: body.x; y: body.y
                width: body.width; height: body.height
                radius: height / 2
                color: frame.tone
                visible: false
            }
            MultiEffect {
                source: glowSource
                anchors.fill: glowSource
                blurEnabled: true
                blur: 1.0
                blurMax: 24
                opacity: pillHover.hovered ? 0.55 : 0.38
            }

            Rectangle {
                id: body
                x: root.glow
                y: root.glow + frame.lift
                width: root.pillW
                height: root.pillH
                radius: height / 2
                color: root.bg
                border.width: 1
                border.color: Qt.rgba(frame.tone.r, frame.tone.g, frame.tone.b, 0.9)
                clip: true

                HoverHandler { id: pillHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        opener.connectSource("afterglow-controllers");
                        root.active = false;
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.smallSpacing + 1
                    anchors.rightMargin: Kirigami.Units.largeSpacing * 1.5
                    spacing: Kirigami.Units.largeSpacing

                    Rectangle {
                        Layout.preferredWidth: body.height - 2 * (Kirigami.Units.smallSpacing + 1)
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: width / 2
                        color: Qt.rgba(frame.tone.r, frame.tone.g, frame.tone.b, 0.25)
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: parent.width * 0.6; height: width
                            source: "input-gaming"
                            color: frame.low ? root.amber : root.textMain
                            isMask: true
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: frame.pad.name || ""
                            color: root.textMain
                            font.pixelSize: Kirigami.Units.gridUnit * 0.75
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.shown ? root.shown.text : ""
                            color: frame.low ? root.amber : root.textDim
                            font.pixelSize: Kirigami.Units.gridUnit * 0.64
                            elide: Text.ElideRight
                        }
                    }
                    // battery: a small bar with the number beside it
                    ColumnLayout {
                        visible: frame.hasBattery || !!frame.pad.level
                        spacing: 2
                        Text {
                            Layout.alignment: Qt.AlignRight
                            text: frame.hasBattery ? frame.pad.battery + "%" : (frame.pad.level || "")
                            color: frame.low ? root.amber : root.textMain
                            font.pixelSize: Kirigami.Units.gridUnit * 0.7
                            font.weight: Font.Medium
                        }
                        Rectangle {
                            visible: frame.hasBattery
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                            Layout.preferredHeight: 4
                            radius: 2
                            color: Qt.rgba(1, 1, 1, 0.12)
                            Rectangle {
                                height: parent.height
                                radius: 2
                                width: frame.hasBattery ? parent.width * Math.max(0.05, frame.pad.battery / 100) : 0
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: frame.low ? root.amber : root.violet }
                                    GradientStop { position: 1; color: frame.low ? root.amber : root.magenta }
                                }
                            }
                        }
                    }
                    Kirigami.Icon {
                        visible: !!frame.pad.charging
                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                        Layout.preferredHeight: Layout.preferredWidth
                        source: "battery-charging-symbolic"
                        color: root.magenta
                        isMask: true
                    }
                }
            }
        }
    }
}
