/*
 * Afterglow (living): the Afterglow wallpaper with
 *  - soft violet/magenta glows that breathe very slowly (one breath ~ 14 s), and
 *  - a time-of-day grade: brighter around midday, warmer at sunrise/sunset,
 *    deeper at night. Re-checked every minute; changes fade over a few seconds.
 * Both can be switched off in the wallpaper settings. Animation stops while the
 * desktop is hidden (e.g. under a full-screen game), so it costs nothing in game.
 */
import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import org.kde.plasma.plasmoid

WallpaperItem {
    id: root

    readonly property bool animate: root.configuration.Animate !== false
    readonly property bool followTime: root.configuration.FollowTime !== false

    accentColor: "#8b5cf6"

    // 0 (middle of the night) .. 1 (early afternoon), and warmth peaking at ~7:00 / ~19:00.
    property real daylight: 0.6
    property real warmth: 0.3
    function updateTime() {
        if (!followTime) { daylight = 0.6; warmth = 0.3; return; }
        const d = new Date();
        const h = d.getHours() + d.getMinutes() / 60;
        daylight = 0.5 + 0.5 * Math.cos(2 * Math.PI * (h - 13.5) / 24);
        const near = (centre) => Math.exp(-Math.pow((h - centre) / 1.6, 2));
        warmth = Math.min(1, near(7) + near(19.5) + 0.25 * daylight);
    }
    onFollowTimeChanged: updateTime()
    Component.onCompleted: updateTime()
    Timer { interval: 60000; repeat: true; running: true; onTriggered: root.updateTime() }

    Behavior on daylight { NumberAnimation { duration: 4000; easing.type: Easing.InOutSine } }
    Behavior on warmth { NumberAnimation { duration: 4000; easing.type: Easing.InOutSine } }

    // Slow breath 0..1
    property real breath: 0.5
    SequentialAnimation on breath {
        running: root.animate && root.visible && Window.window && Window.window.visibility !== Window.Hidden
        loops: Animation.Infinite
        NumberAnimation { from: 0.0; to: 1.0; duration: 7000; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.0; to: 0.0; duration: 7000; easing.type: Easing.InOutSine }
    }

    Rectangle { anchors.fill: parent; color: "#0d0f14" }

    Image {
        anchors.fill: parent
        source: "file:///usr/share/wallpapers/Afterglow/contents/images/3840x2160.png"
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: Math.min(3840, root.width * Screen.devicePixelRatio)
        asynchronous: true
        smooth: true
    }

    // A soft radial glow: colour fading to nothing.
    component Glow: Shape {
        id: g
        property color tint
        property real strength
        property real cx
        property real cy
        property real radius
        anchors.fill: parent
        opacity: strength
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: g.cx; centerY: g.cy; centerRadius: g.radius
                focalX: g.cx; focalY: g.cy
                GradientStop { position: 0.0; color: Qt.rgba(g.tint.r, g.tint.g, g.tint.b, 0.55) }
                GradientStop { position: 0.45; color: Qt.rgba(g.tint.r, g.tint.g, g.tint.b, 0.18) }
                GradientStop { position: 1.0; color: "transparent" }
            }
            startX: 0; startY: 0
            PathLine { x: g.width; y: 0 }
            PathLine { x: g.width; y: g.height }
            PathLine { x: 0; y: g.height }
            PathLine { x: 0; y: 0 }
        }
    }

    // Night: deepen everything a little.
    Rectangle {
        anchors.fill: parent
        color: "#05030c"
        opacity: 0.42 * (1 - root.daylight)
    }

    // The breathing violet glow behind the neon strokes (lower right) ...
    Glow {
        tint: "#8b5cf6"
        cx: root.width * 0.62; cy: root.height * 0.62
        radius: Math.max(root.width, root.height) * (0.30 + 0.04 * root.breath)
        strength: (0.22 + 0.30 * root.breath) * (0.65 + 0.35 * root.daylight)
    }
    // ... a magenta ember in the top right that warms at sunrise/sunset ...
    Glow {
        tint: "#d946ef"
        cx: root.width * 0.88; cy: root.height * 0.06
        radius: Math.max(root.width, root.height) * 0.32
        strength: 0.10 + 0.45 * root.warmth * (0.75 + 0.25 * root.breath)
    }
    // ... and a low violet haze bottom left, out of step with the main glow.
    Glow {
        tint: "#7c3aed"
        cx: root.width * 0.16; cy: root.height * 0.98
        radius: Math.max(root.width, root.height) * 0.42
        strength: (0.18 + 0.22 * (1 - root.breath)) * (0.7 + 0.3 * root.daylight)
    }

    // Midday: a faint lift.
    Rectangle {
        anchors.fill: parent
        color: "#b9a6ff"
        opacity: 0.035 * Math.max(0, root.daylight - 0.6) / 0.4
    }
}
