/*
 * Afterglow Now Playing: a glowing pill that floats just above the middle of the taskbar
 * while music plays (album art, song, artist, previous / play-pause / next and a
 * progress line), then fades away a few seconds after you pause.
 *
 * It follows whichever player Plasma's media controls are following (MPRIS): Spotify,
 * Celluloid, Brave / YouTube, and Downtify's web player, which Brave passes on with the
 * song, artist and cover art. Browsers don't say which site is playing, so Downtify is
 * recognised by its window or tab title ("Downtify").
 *
 * The widget itself takes no room on the taskbar; the pill is its own small window.
 * It stays out of the way of full-screen games and videos, and its x hides it until the
 * next song.
 */
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    // Afterglow colours
    readonly property color bg: "#161822"
    readonly property color artBg: "#2a1d4a"
    readonly property color violet: "#8b5cf6"
    readonly property color lilac: "#a78bfa"
    readonly property color magenta: "#d946ef"
    readonly property color textMain: "#ece9f7"
    readonly property color textDim: "#9a96b3"

    readonly property int hideDelay: 8000          // ms after pausing
    readonly property int glow: 14                 // room around the pill for its glow
    readonly property int pillW: Kirigami.Units.gridUnit * 22
    readonly property int pillH: Kirigami.Units.gridUnit * 3

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: compactRepresentation

    // Nothing on the taskbar itself, except a small marker while editing the panel.
    readonly property bool editing: Plasmoid.containment && Plasmoid.containment.corona
                                    && Plasmoid.containment.corona.editMode
    compactRepresentation: Item {
        readonly property int size: root.editing ? Kirigami.Units.iconSizes.small : 0
        implicitWidth: size
        implicitHeight: size
        Layout.minimumWidth: size
        Layout.preferredWidth: size
        Layout.maximumWidth: size
        Kirigami.Icon {
            anchors.fill: parent
            visible: root.editing
            source: "media-playback-start"
        }
    }

    // ------------------------------------------------------------------ player
    Mpris.Mpris2Model { id: mpris }
    readonly property var player: mpris.currentPlayer
    readonly property bool playing: !!player && player.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property string title: player ? (player.track || "") : ""
    readonly property string artist: player ? (player.artist || "") : ""
    readonly property string artUrl: player ? (player.artUrl || "") : ""
    readonly property bool hasTrack: title !== ""

    readonly property bool isBrowser: !!player && /brave|chrom|firefox|vivaldi|edge|opera|librewolf|zen/i
                                          .test((player.identity || "") + " " + (player.desktopEntry || ""))
    property bool downtifyOpen: false
    readonly property string source: !player ? "" : (isBrowser && downtifyOpen ? "Downtify" : (player.identity || ""))

    // Window titles (to spot Downtify, as a browser tab or an installed web app) and
    // whether a full-screen game or video has the screen.
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupDisabled
        onActiveTaskChanged: root.checkWindows()
        onDataChanged: root.checkWindows()
        onCountChanged: root.checkWindows()
    }
    property bool fullscreenActive: false
    function checkWindows() {
        let downtify = false;
        for (let i = 0; i < tasks.count; i++) {
            if (/downtify/i.test(String(tasks.data(tasks.index(i, 0), Qt.DisplayRole) || ""))) {
                downtify = true;
                break;
            }
        }
        downtifyOpen = downtify;
        fullscreenActive = !!tasks.data(tasks.activeTask, TaskManager.AbstractTasksModel.IsFullScreen);
    }

    // ------------------------------------------------------------------ show / hide
    property bool active: false          // the pill should be up
    property string dismissed: ""        // closed with its x: stay away until the song changes
    readonly property string trackKey: title + "|" + artist
    readonly property bool wanted: active && hasTrack && !fullscreenActive && !editing && dismissed !== trackKey

    function refresh() {
        if (playing && hasTrack) {
            hideTimer.stop();
            active = true;
        } else if (!player || !hasTrack) {
            active = false;
        } else if (active && !hideTimer.running) {
            hideTimer.restart();
        }
    }
    onPlayingChanged: refresh()
    onHasTrackChanged: refresh()
    onPlayerChanged: refresh()
    onTrackKeyChanged: { if (dismissed !== trackKey) dismissed = ""; refresh(); }
    Component.onCompleted: { checkWindows(); refresh(); }

    Timer {
        id: hideTimer
        interval: root.hideDelay
        onTriggered: {
            if (root.playing) return;
            if (pillHover.hovered) restart();      // not while the mouse is on it
            else root.active = false;
        }
    }
    Timer {                                        // keep the progress line moving
        interval: 1000
        repeat: true
        running: root.wanted && root.playing
        onTriggered: if (root.player) root.player.updatePosition()
    }

    // ------------------------------------------------------------------ the pill
    PlasmaCore.Dialog {
        id: pill
        type: PlasmaCore.Dialog.Notification
        location: PlasmaCore.Types.Floating
        flags: Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        backgroundHints: PlasmaCore.Dialog.NoBackground
        hideOnWindowDeactivate: false
        visible: false

        // Centred on the screen, just above the taskbar.
        readonly property rect screen: Plasmoid.containment ? Plasmoid.containment.screenGeometry : Qt.rect(0, 0, 0, 0)
        readonly property rect avail: Plasmoid.containment ? Plasmoid.containment.availableScreenRect : Qt.rect(0, 0, 0, 0)
        x: screen.x + avail.x + Math.round((avail.width - width) / 2)
        y: screen.y + avail.y + avail.height - height + root.glow - Kirigami.Units.smallSpacing

        mainItem: Item {
            id: frame
            width: root.pillW + 2 * root.glow
            height: root.pillH + 2 * root.glow

            // fade and rise in, fade and sink out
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

            // soft violet glow behind the pill
            Rectangle {
                id: glowSource
                x: body.x; y: body.y
                width: body.width; height: body.height
                radius: height / 2
                color: root.violet
                visible: false
            }
            MultiEffect {
                source: glowSource
                anchors.fill: glowSource
                blurEnabled: true
                blur: 1.0
                blurMax: 24
                opacity: pillHover.hovered ? 0.55 : (root.playing ? 0.38 : 0.2)
                Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration } }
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
                border.color: Qt.rgba(root.violet.r, root.violet.g, root.violet.b, root.playing ? 0.9 : 0.5)
                clip: true

                HoverHandler { id: pillHover }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.smallSpacing + 1
                    anchors.rightMargin: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.largeSpacing

                    // round album art (the Afterglow disc, spinning while playing, if there's none)
                    Item {
                        id: artBox
                        Layout.preferredWidth: body.height - 2 * (Kirigami.Units.smallSpacing + 1)
                        Layout.preferredHeight: Layout.preferredWidth
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: root.artBg
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: parent.width * 0.6; height: width
                                source: "media-optical-audio"
                                color: root.magenta
                                isMask: true
                                visible: art.status !== Image.Ready
                                RotationAnimator on rotation {
                                    from: 0; to: 360; duration: 12000; loops: Animation.Infinite
                                    running: root.playing && root.wanted && parent.visible
                                }
                            }
                        }
                        Image {
                            id: art
                            anchors.fill: parent
                            source: root.artUrl
                            sourceSize: Qt.size(128, 128)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            visible: false
                        }
                        Rectangle { id: artMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
                        MultiEffect {
                            anchors.fill: parent
                            source: art
                            maskEnabled: true
                            maskSource: artMask
                            visible: art.status === Image.Ready
                        }
                        TapHandler { onTapped: root.raisePlayer() }
                        HoverHandler { cursorShape: root.canRaise ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: root.title
                            color: root.textMain
                            font.pixelSize: Kirigami.Units.gridUnit * 0.8
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: [root.artist, root.source].filter(s => s).join("  ·  ")
                            color: root.textDim
                            font.pixelSize: Kirigami.Units.gridUnit * 0.68
                            elide: Text.ElideRight
                        }
                        TapHandler { onTapped: root.raisePlayer() }
                        HoverHandler { cursorShape: root.canRaise ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    }

                    PillButton {
                        icon: "media-skip-backward"
                        enabled: !!root.player && root.player.canGoPrevious
                        onClicked: root.player.Previous()
                    }
                    PillButton {
                        icon: root.playing ? "media-playback-pause" : "media-playback-start"
                        primary: true
                        enabled: !!root.player && (root.playing ? root.player.canPause : root.player.canPlay)
                        onClicked: root.player.PlayPause()
                    }
                    PillButton {
                        icon: "media-skip-forward"
                        enabled: !!root.player && root.player.canGoNext
                        onClicked: root.player.Next()
                    }
                }

                // x: hides the pill until the next song
                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: body.radius * 0.3
                    anchors.topMargin: 2
                    width: Kirigami.Units.gridUnit * 0.8; height: width; radius: width / 2
                    color: closeHover.hovered ? root.violet : "#2b2740"
                    opacity: pillHover.hovered ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
                    Kirigami.Icon { anchors.centerIn: parent; width: parent.width * 0.7; height: width; source: "window-close"; color: root.textMain; isMask: true }
                    HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.dismissed = root.trackKey }
                }

                // progress line along the bottom edge, magenta into violet
                Rectangle {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    height: 2
                    visible: !!root.player && root.player.length > 0
                    width: visible ? parent.width * Math.min(1, root.player.position / root.player.length) : 0
                    Behavior on width { NumberAnimation { duration: 900 } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: root.magenta }
                        GradientStop { position: 1; color: root.violet }
                    }
                }
            }
        }
    }

    readonly property bool canRaise: !!player && player.canRaise
    function raisePlayer() { if (canRaise) player.Raise(); }

    component PillButton: Rectangle {
        id: btn
        property string icon
        property bool primary: false
        signal clicked()
        readonly property int size: primary ? Kirigami.Units.gridUnit * 1.9 : Kirigami.Units.gridUnit * 1.5
        Layout.preferredWidth: size
        Layout.preferredHeight: size
        radius: size / 2
        opacity: enabled ? 1 : 0.35
        color: primary ? (hover.hovered ? root.lilac : root.violet)
                       : (hover.hovered ? "#2b2740" : "transparent")
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        scale: tap.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 80 } }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: btn.size * 0.55; height: width
            source: btn.icon
            color: btn.primary ? "#ffffff" : root.textMain
            isMask: true
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: tap; enabled: btn.enabled; onTapped: btn.clicked() }
    }
}
