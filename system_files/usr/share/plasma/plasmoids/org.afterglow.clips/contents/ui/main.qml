/*
 * Afterglow Clips: a glowing "Clip saved" pill at the top of the screen when Meta+Alt+G
 * saves the last 30 seconds (afterglow-clips save), with an Open button that plays the
 * clip. It shows over full-screen games too, and fades away after a few seconds.
 *
 * What to show comes from $XDG_RUNTIME_DIR/afterglow-clips.json, written by
 * /usr/libexec/afterglow-clips ({id, state, path}); a new id means something happened.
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
    readonly property int pillW: Kirigami.Units.gridUnit * 16
    readonly property int pillH: Kirigami.Units.gridUnit * 2.4

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    // "Hidden" so the taskbar gives this widget no room at all; its pill is a window of
    // its own and still shows.
    Plasmoid.status: editing ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    preferredRepresentation: compactRepresentation
    // The widget's room on the taskbar: a small marker while editing the panel, otherwise none.
    readonly property int taskbarWidth: editing ? Kirigami.Units.iconSizes.small : 0
    Layout.minimumWidth: taskbarWidth
    Layout.preferredWidth: taskbarWidth
    Layout.maximumWidth: taskbarWidth

    readonly property bool editing: Plasmoid.containment && Plasmoid.containment.corona
                                    && Plasmoid.containment.corona.editMode
    // Plasma doesn't build a separate taskbar part for a widget that starts hidden and with
    // no size, as these do, so there's none: the widget draws its taskbar part itself, below.
    compactRepresentation: Item {}
    Item {
        anchors.fill: parent
        Kirigami.Icon { anchors.fill: parent; visible: root.editing; source: "media-record" }
    }

    // ------------------------------------------------------------------ state
    readonly property string command: 'cat "$XDG_RUNTIME_DIR/afterglow-clips.json" 2>/dev/null; true'
    property var lastId: undefined      // the id seen last; undefined until the first read

    P5Support.DataSource {
        id: reader
        engine: "executable"
        interval: 1000
        connectedSources: [root.command]
        onNewData: (source, data) => {
            let s;
            try { s = JSON.parse(data.stdout || "{}"); } catch (e) { return; }
            const first = root.lastId === undefined;
            const id = s.id || 0;
            if (id === root.lastId) return;
            root.lastId = id;
            if (!first && id) root.show(s);    // at login: don't replay an old save
        }
    }

    P5Support.DataSource {              // runs Open / Turn on from the pill
        id: runner
        engine: "executable"
        onNewData: source => disconnectSource(source)
    }
    function run(args) {
        runner.connectSource("/usr/libexec/afterglow-clips " + args);
    }
    function quote(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }

    // ------------------------------------------------------------------ show / hide
    property var shown: null            // {state, path} while the pill is up
    property bool active: false
    readonly property bool wanted: active && !!shown && !editing

    function show(s) {
        shown = s;
        active = true;
        hideTimer.interval = s.state === "saving" ? 6000 : 7000;
        hideTimer.restart();
    }
    Timer {
        id: hideTimer
        onTriggered: {
            if (root.shown && root.shown.state === "saving") {
                // No word from the recorder: say so instead of spinning forever.
                root.show({ state: "failed", path: "" });
            } else if (pillHover.hovered) restart();
            else root.active = false;
        }
    }

    readonly property var texts: ({
        saving:  { title: "Saving clip…",            sub: "The last 30 seconds" },
        saved:   { title: "Clip saved",              sub: "The last 30 seconds · Videos › Clips" },
        failed:  { title: "Couldn't save the clip",  sub: "Try again in a moment" },
        off:     { title: "Clips are off",           sub: "Turn on to keep the last 30 seconds" },
        missing: { title: "Clips aren't available",  sub: "The recorder isn't installed" }
    })

    // ------------------------------------------------------------------ the pill
    PlasmaCore.Dialog {
        id: pill
        // Shown above full-screen games (plain notifications sit underneath them).
        type: PlasmaCore.Dialog.CriticalNotification
        location: PlasmaCore.Types.Floating
        flags: Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        backgroundHints: PlasmaCore.Dialog.NoBackground
        hideOnWindowDeactivate: false
        visible: false

        // Top centre of the screen: out of the way of the taskbar's pills and, in a game,
        // of the health bars and minimaps that usually sit in the corners.
        readonly property rect screen: Plasmoid.containment ? Plasmoid.containment.screenGeometry : Qt.rect(0, 0, 0, 0)
        x: screen.x + Math.round((screen.width - width) / 2)
        y: screen.y + Kirigami.Units.largeSpacing * 2 - root.glow

        mainItem: Item {
            id: frame
            width: root.pillW + 2 * root.glow
            height: root.pillH + 2 * root.glow

            readonly property string state_: root.shown ? root.shown.state : ""
            readonly property var text: root.texts[state_] || root.texts.failed
            readonly property bool warn: state_ === "failed" || state_ === "off" || state_ === "missing"
            readonly property color tone: warn ? root.amber : root.violet
            readonly property string action: state_ === "saved" ? "Open"
                                           : state_ === "off" ? "Turn on" : ""

            opacity: 0
            property real lift: -10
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

                HoverHandler { id: pillHover }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.smallSpacing + 1
                    anchors.rightMargin: Kirigami.Units.smallSpacing + 1
                    spacing: Kirigami.Units.largeSpacing

                    // record dot, pulsing while saving
                    Rectangle {
                        Layout.preferredWidth: body.height - 2 * (Kirigami.Units.smallSpacing + 1)
                        Layout.preferredHeight: Layout.preferredWidth
                        radius: width / 2
                        color: Qt.rgba(frame.tone.r, frame.tone.g, frame.tone.b, 0.25)
                        Rectangle {
                            id: dot
                            anchors.centerIn: parent
                            visible: !frame.warn
                            width: parent.width * 0.38; height: width; radius: width / 2
                            gradient: Gradient {
                                GradientStop { position: 0; color: root.violet }
                                GradientStop { position: 1; color: root.magenta }
                            }
                            SequentialAnimation on opacity {
                                running: frame.state_ === "saving" && root.wanted
                                loops: Animation.Infinite
                                onRunningChanged: if (!running) dot.opacity = 1
                                NumberAnimation { to: 0.35; duration: 450; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1; duration: 450; easing.type: Easing.InOutSine }
                            }
                        }
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            visible: frame.warn
                            width: parent.width * 0.6; height: width
                            source: "media-record"
                            color: root.amber
                            isMask: true
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: frame.text.title
                            color: root.textMain
                            font.pixelSize: Kirigami.Units.gridUnit * 0.75
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: frame.text.sub
                            color: frame.warn ? root.amber : root.textDim
                            font.pixelSize: Kirigami.Units.gridUnit * 0.64
                            elide: Text.ElideRight
                        }
                    }
                    // Open (play the clip) or Turn on
                    Rectangle {
                        visible: frame.action !== ""
                        Layout.preferredHeight: body.height - 2 * (Kirigami.Units.smallSpacing + 1)
                        Layout.preferredWidth: actionLabel.implicitWidth + Kirigami.Units.largeSpacing * 3
                        radius: height / 2
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: actionHover.hovered ? Qt.lighter(root.violet, 1.15) : root.violet }
                            GradientStop { position: 1; color: actionHover.hovered ? Qt.lighter(root.magenta, 1.15) : root.magenta }
                        }
                        Text {
                            id: actionLabel
                            anchors.centerIn: parent
                            text: frame.action
                            color: "white"
                            font.pixelSize: Kirigami.Units.gridUnit * 0.7
                            font.weight: Font.DemiBold
                        }
                        HoverHandler { id: actionHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (frame.state_ === "saved") root.run("open " + root.quote(root.shown.path));
                                else root.run("on");
                                root.active = false;
                            }
                        }
                    }
                }
            }
        }
    }
}
