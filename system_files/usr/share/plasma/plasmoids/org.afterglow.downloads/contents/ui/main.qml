/*
 * Afterglow Downloads: a glowing pill just above the taskbar, at the right, while a game
 * downloads in Steam or an Afterglow OS update is on its way, in the same style as Now
 * Playing: cover art, name, a progress bar and "42% · 3.1 of 7.4 GB · 12 MB/s".
 *
 * What's downloading comes from /usr/libexec/afterglow-downloads, read every 3 seconds.
 * When a download finishes the pill says so for a few seconds, then fades away.
 * Clicking it opens Steam's downloads (or Afterglow Updates); the × hides it until the
 * next download starts.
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
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    // Afterglow colours
    readonly property color bg: "#161822"
    readonly property color violet: "#8b5cf6"
    readonly property color magenta: "#d946ef"
    readonly property color green: "#34d399"
    readonly property color textMain: "#ece9f7"
    readonly property color textDim: "#9a96b3"

    readonly property int glow: 14
    readonly property int pillW: Kirigami.Units.gridUnit * 22      // same as Now Playing
    readonly property int pillH: Kirigami.Units.gridUnit * 3
    readonly property int barPillW: Kirigami.Units.gridUnit * 17   // in the Ember Line's welcome corner

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    // "Hidden" so the taskbar gives this widget no room at all (not even the spacing
    // between widgets); its pill is a window of its own and still shows.
    // On the Ember Line (a bottom bar) the pill sits in the bar itself, in the welcome corner,
    // and takes room there only while it shows; anywhere else it's a small window of its own.
    readonly property bool docked: Plasmoid.location === PlasmaCore.Types.BottomEdge
                                   && Plasmoid.formFactor === PlasmaCore.Types.Horizontal
    readonly property bool inBar: docked && wanted
    property bool pillHovered: false
    Plasmoid.status: editing || inBar ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    preferredRepresentation: compactRepresentation
    // The widget's room on the taskbar: the pill's width while it's in the bar, a small marker
    // while editing the panel, otherwise none.
    readonly property int taskbarWidth: inBar ? barPillW : (editing ? Kirigami.Units.iconSizes.small : 0)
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
        Kirigami.Icon {
            anchors.fill: parent
            visible: root.editing && !root.inBar
            source: "download"
        }
        Loader {
            active: root.docked
            anchors.fill: parent
            anchors.topMargin: Kirigami.Units.smallSpacing
            anchors.bottomMargin: Kirigami.Units.smallSpacing
            sourceComponent: Component {
                PillBody {
                    inBarStyle: true
                    opacity: root.inBar ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
                }
            }
        }
    }

    // ------------------------------------------------------------------ readings
    readonly property string command: "/usr/libexec/afterglow-downloads"
    property var current: null          // the download on the pill
    property int others: 0              // how many more are going
    property var finished: null         // a download that just completed
    property var last: ({})             // id -> {done, t, rate}: for the speed
    property var dismissed: ({})        // ids hidden with the ×, until they finish

    P5Support.DataSource {
        id: reader
        engine: "executable"
        interval: 3000
        connectedSources: [root.command]
        onNewData: (source, data) => {
            let status;
            try { status = JSON.parse(data.stdout || "{}"); } catch (e) { return; }
            root.update(status.downloads || []);
        }
    }
    P5Support.DataSource {              // opens Steam / Afterglow Updates from the pill
        id: opener
        engine: "executable"
        onNewData: source => disconnectSource(source)
    }

    function update(list) {
        const now = Date.now();
        const seen = {};
        for (const d of list) {
            seen[d.id] = true;
            const prev = root.last[d.id];
            let rate = prev ? prev.rate : 0;
            if (prev && d.done >= prev.done && now > prev.t) {
                const instant = (d.done - prev.done) / ((now - prev.t) / 1000);
                rate = prev.rate ? prev.rate * 0.6 + instant * 0.4 : instant;   // smoothed
            }
            d.rate = d.paused ? 0 : rate;
            root.last[d.id] = { done: d.done, t: now, rate: rate };
        }
        // Something on the pill that's no longer downloading has finished.
        if (root.current && !seen[root.current.id] && !root.dismissed[root.current.id]) {
            root.finished = root.current;
            finishedTimer.restart();
        }
        for (const id in root.last) if (!seen[id]) { delete root.last[id]; delete root.dismissed[id]; }

        const visible = list.filter(d => !root.dismissed[d.id]);
        visible.sort((a, b) => (a.paused - b.paused) || (a.source === "os" ? -1 : 0));
        root.current = visible.length ? visible[0] : null;
        root.others = Math.max(0, visible.length - 1);
    }
    Timer { id: finishedTimer; interval: 6000; onTriggered: root.finished = null }

    // Now Playing's pill sits in the same corner while music plays (and isn't hidden by a
    // full-screen game or video): go above it.
    Mpris.Mpris2Model { id: mpris }
    TaskManager.TasksModel {
        id: tasks
        groupMode: TaskManager.TasksModel.GroupDisabled
        onActiveTaskChanged: root.fullscreen = !!tasks.data(tasks.activeTask, TaskManager.AbstractTasksModel.IsFullScreen)
        onDataChanged: root.fullscreen = !!tasks.data(tasks.activeTask, TaskManager.AbstractTasksModel.IsFullScreen)
    }
    property bool fullscreen: false
    readonly property bool musicUp: !!mpris.currentPlayer && !fullscreen
                                    && mpris.currentPlayer.playbackStatus === Mpris.PlaybackStatus.Playing
                                    && !!mpris.currentPlayer.track

    readonly property var shown: current || finished
    readonly property bool done: !current && !!finished
    readonly property bool wanted: !!shown && !editing

    function size(bytes) {
        if (bytes >= 1e9) return (bytes / 1e9).toFixed(1) + " GB";
        if (bytes >= 1e6) return Math.round(bytes / 1e6) + " MB";
        return Math.round(bytes / 1e3) + " kB";
    }
    function timeLeft(d) {
        if (!d.rate || !d.total || d.rate < 1000) return "";
        const s = (d.total - d.done) / d.rate;
        if (s < 90) return i18n("under 2 min left");
        if (s < 3600) return i18n("%1 min left", Math.round(s / 60));
        return i18n("%1 h %2 min left", Math.floor(s / 3600), Math.round((s % 3600) / 60));
    }
    function detail(d) {
        if (root.done) return d.source === "os" ? i18n("Ready: restart to finish") : i18n("Ready to play");
        if (d.source === "os") return i18n("Downloading and installing…");
        if (d.paused) return d.total ? i18n("Paused · %1 of %2", size(d.done), size(d.total)) : i18n("Paused");
        if (!d.total) return i18n("Starting…");
        const parts = [Math.floor(100 * d.done / d.total) + "%", size(d.done) + " " + i18n("of") + " " + size(d.total)];
        if (d.rate >= 1000) parts.push(size(d.rate) + "/s");
        return parts.join(" · ");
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

        readonly property rect screen: Plasmoid.containment ? Plasmoid.containment.screenGeometry : Qt.rect(0, 0, 0, 0)
        readonly property rect avail: Plasmoid.containment ? Plasmoid.containment.availableScreenRect : Qt.rect(0, 0, 0, 0)
        // Bottom right; above Now Playing's pill when music is playing.
        x: screen.x + avail.x + avail.width - width - Kirigami.Units.gridUnit + root.glow
        y: screen.y + avail.y + avail.height - height + root.glow - Kirigami.Units.smallSpacing
           - (root.musicUp ? root.pillH + Kirigami.Units.largeSpacing : 0)
        Behavior on y { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }

        mainItem: Item {
            id: frame
            width: root.pillW + 2 * root.glow
            height: root.pillH + 2 * root.glow


            opacity: 0
            property real lift: 10
            states: State {
                name: "shown"; when: root.wanted && !root.docked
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
                color: root.frame_tone
                visible: false
            }
            MultiEffect {
                source: glowSource
                anchors.fill: glowSource
                blurEnabled: true
                blur: 1.0
                blurMax: 24
                opacity: root.pillHovered ? 0.55 : 0.38
            }

            PillBody {
                id: body
                x: root.glow
                y: root.glow + frame.lift
            }
        }
    }

    // What the pill shows (used both in the bar and in the pill window)
    readonly property var frame_d: root.shown || ({})
    readonly property color frame_tone: root.done ? root.green : root.violet
    readonly property real frame_progress: root.frame_d.total ? Math.min(1, root.frame_d.done / root.frame_d.total) : 0

    component PillBody: Rectangle {
        id: body
        // In the taskbar the pill is shorter than the bar (about 44 px), so it shows the name
        // over the progress line, without the line of details under it.
        property bool inBarStyle: false
        width: root.pillW
        height: root.pillH
        radius: height / 2
        color: root.bg
        border.width: 1
        border.color: Qt.rgba(root.frame_tone.r, root.frame_tone.g, root.frame_tone.b, 0.9)
        clip: true

        HoverHandler { id: pillHover; onHoveredChanged: root.pillHovered = hovered; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            onTapped: {
                if (closeHover.hovered) return;          // the × handles its own click
                opener.connectSource(root.frame_d.source === "os" ? "afterglow-updates"
                                                             : "steam steam://open/downloads");
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.smallSpacing + 2
            anchors.rightMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            // cover art (round, like Now Playing), or an icon
            Item {
                Layout.preferredWidth: body.height - 2 * (Kirigami.Units.smallSpacing + 2)
                Layout.preferredHeight: Layout.preferredWidth
                Image {
                    id: art
                    anchors.fill: parent
                    source: root.frame_d.art ? "file://" + root.frame_d.art : ""
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                    asynchronous: true
                }
                Rectangle { id: artMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
                MultiEffect {
                    anchors.fill: parent
                    source: art
                    maskEnabled: true
                    maskSource: artMask
                    visible: art.status === Image.Ready
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    visible: art.status !== Image.Ready
                    color: Qt.rgba(root.frame_tone.r, root.frame_tone.g, root.frame_tone.b, 0.25)
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: parent.width * 0.55; height: width
                        source: root.done ? "checkmark" : (root.frame_d.source === "os" ? "system-software-update" : "download")
                        color: root.textMain
                        isMask: true
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Text {
                        Layout.fillWidth: true
                        text: root.frame_d.name || ""
                        color: root.textMain
                        font.pixelSize: Kirigami.Units.gridUnit * 0.75
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: root.others > 0 && !root.done
                        text: i18n("+%1 more", root.others)
                        color: root.textDim
                        font.pixelSize: Kirigami.Units.gridUnit * 0.6
                    }
                }
                // progress bar: a moving shimmer when the size isn't known
                Rectangle {
                    id: track
                    Layout.fillWidth: true
                    Layout.preferredHeight: 4
                    radius: 2
                    color: Qt.rgba(1, 1, 1, 0.12)
                    clip: true
                    readonly property bool unknown: !root.done && !root.frame_d.total
                    onUnknownChanged: if (!unknown) bar.x = 0
                    Rectangle {
                        id: bar
                        height: parent.height
                        radius: 2
                        width: root.done ? parent.width : track.unknown ? parent.width * 0.3 : parent.width * Math.max(0.02, root.frame_progress)
                        Behavior on width { enabled: !track.unknown; NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                        opacity: root.frame_d.paused ? 0.45 : 1
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: root.done ? root.green : root.violet }
                            GradientStop { position: 1; color: root.done ? root.green : root.magenta }
                        }
                        SequentialAnimation on x {
                            running: track.unknown && (pill.visible || root.inBar)
                            loops: Animation.Infinite
                            NumberAnimation { from: -track.width * 0.3; to: track.width; duration: 1400; easing.type: Easing.InOutSine }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: !body.inBarStyle
                    Text {
                        Layout.fillWidth: true
                        text: root.shown ? root.detail(root.frame_d) : ""
                        color: root.done ? root.green : root.textDim
                        font.pixelSize: Kirigami.Units.gridUnit * 0.62
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: !root.done && text.length > 0
                        text: root.shown && !root.frame_d.paused ? root.timeLeft(root.frame_d) : ""
                        color: root.textDim
                        font.pixelSize: Kirigami.Units.gridUnit * 0.62
                    }
                }
            }

            // × : hide until the next download
            Rectangle {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 1.2
                Layout.preferredHeight: Layout.preferredWidth
                radius: width / 2
                color: closeHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                opacity: pillHover.hovered ? 1 : 0.5
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: parent.width * 0.6; height: width
                    source: "window-close-symbolic"
                    color: root.textMain
                    isMask: true
                }
                HoverHandler { id: closeHover }
                TapHandler {
                    onTapped: {
                        if (root.done) { root.finished = null; return; }
                        if (root.current) root.dismissed[root.current.id] = true;
                        root.current = null;
                    }
                }
            }
        }
    }
}
