/*
 * Afterglow (living): any Afterglow wallpaper, brought to life.
 *  - Glow: soft violet/magenta pools of light that breathe (one breath ~ 9 s) and
 *    slowly drift around the scene.
 *  - Sparks: small embers that rise and sway across the screen.
 *  - Time of day: brighter around midday, warmer at sunrise/sunset, deeper at night.
 *    Re-checked every minute; changes fade over a few seconds.
 * Each can be switched off in the wallpaper settings, and the scene can be any of the
 * Afterglow wallpapers. When the desktop is covered (e.g. by a full-screen game) the
 * compositor stops asking it for frames, so it costs nothing in game.
 */
import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import org.kde.plasma.plasmoid

WallpaperItem {
    id: root

    readonly property bool animate: root.configuration.Animate !== false
    readonly property bool sparks: root.configuration.Sparks !== false
    readonly property bool followTime: root.configuration.FollowTime !== false
    readonly property string scene: root.configuration.Scene || "Afterglow"
    readonly property bool moving: root.animate && root.visible

    accentColor: "#8b5cf6"

    // 0 (middle of the night) .. 1 (early afternoon), and warmth peaking at ~7:00 / ~19:30.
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

    // Breath 0..1, and a slow drift phase 0..2π that moves the glows around.
    property real breath: 0.5
    SequentialAnimation on breath {
        running: root.moving
        loops: Animation.Infinite
        NumberAnimation { from: 0.0; to: 1.0; duration: 4500; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.0; to: 0.0; duration: 4500; easing.type: Easing.InOutSine }
    }
    property real drift: 0
    NumberAnimation on drift {
        running: root.moving
        loops: Animation.Infinite
        from: 0; to: 2 * Math.PI; duration: 40000
    }

    Rectangle { anchors.fill: parent; color: "#0d0f14" }

    Image {
        anchors.fill: parent
        source: "file:///usr/share/wallpapers/" + root.scene + "/contents/images/3840x2160.png"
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
        opacity: Math.min(1, strength)
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: g.cx; centerY: g.cy; centerRadius: g.radius
                focalX: g.cx; focalY: g.cy
                GradientStop { position: 0.0; color: Qt.rgba(g.tint.r, g.tint.g, g.tint.b, 0.75) }
                GradientStop { position: 0.4; color: Qt.rgba(g.tint.r, g.tint.g, g.tint.b, 0.28) }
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

    readonly property real span: Math.max(root.width, root.height)

    // The breathing violet glow (lower right), wandering in a slow loop ...
    Glow {
        tint: "#8b5cf6"
        cx: root.width * (0.62 + 0.07 * Math.sin(root.drift))
        cy: root.height * (0.62 + 0.06 * Math.sin(2 * root.drift))
        radius: root.span * (0.26 + 0.10 * root.breath)
        strength: (0.10 + 0.80 * root.breath) * (0.65 + 0.35 * root.daylight)
    }
    // ... a magenta ember in the top right that warms at sunrise/sunset ...
    Glow {
        tint: "#d946ef"
        cx: root.width * (0.86 - 0.06 * Math.cos(root.drift))
        cy: root.height * (0.08 + 0.05 * Math.sin(root.drift))
        radius: root.span * (0.28 + 0.05 * (1 - root.breath))
        strength: (0.15 + 0.55 * root.warmth) * (0.45 + 0.55 * (1 - root.breath))
    }
    // ... and a low violet haze bottom left, out of step with the main glow.
    Glow {
        tint: "#7c3aed"
        cx: root.width * (0.16 + 0.08 * Math.cos(root.drift))
        cy: root.height * (0.95 - 0.05 * Math.sin(root.drift))
        radius: root.span * (0.36 + 0.08 * (1 - root.breath))
        strength: (0.15 + 0.65 * (1 - root.breath)) * (0.7 + 0.3 * root.daylight)
    }

    // Sparks: small embers rising from the bottom, swaying as they go.
    Item {
        anchors.fill: parent
        visible: root.sparks
        Repeater {
            model: root.sparks ? 26 : 0
            delegate: Item {
                id: spark
                // Fixed per-spark randomness, so each one has its own path and pace.
                readonly property real seed: Math.random()
                readonly property real size: 3 + 5 * Math.random()
                readonly property real startX: root.width * Math.random()
                readonly property real sway: 20 + 60 * Math.random()
                readonly property int lifetime: 9000 + Math.round(11000 * Math.random())
                readonly property real offset: Math.random()
                property real phase: 0
                readonly property real t: (phase + offset) % 1   // 0 = bottom, 1 = top
                x: startX + sway * Math.sin(2 * Math.PI * (t * 2 + seed))
                y: root.height * (1.04 - 1.1 * t)
                width: size; height: size
                // Fades in near the bottom, out near the top.
                opacity: Math.min(1, t * 6, (1 - t) * 2.5) * (0.55 + 0.45 * root.breath)

                NumberAnimation on phase {
                    running: root.moving
                    loops: Animation.Infinite
                    from: 0; to: 1
                    duration: spark.lifetime
                }

                Rectangle {   // soft halo, two layers so it fades out
                    anchors.centerIn: parent
                    width: spark.size * 4.5; height: width; radius: width / 2
                    color: spark.seed > 0.5 ? "#d946ef" : "#8b5cf6"
                    opacity: 0.08
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: spark.size * 2.4; height: width; radius: width / 2
                    color: spark.seed > 0.5 ? "#d946ef" : "#8b5cf6"
                    opacity: 0.2
                }
                Rectangle {   // bright core
                    anchors.fill: parent
                    radius: width / 2
                    color: spark.seed > 0.5 ? "#f5d0fe" : "#ddd6fe"
                }
            }
        }
    }

    // Midday: a faint lift.
    Rectangle {
        anchors.fill: parent
        color: "#b9a6ff"
        opacity: 0.035 * Math.max(0, root.daylight - 0.6) / 0.4
    }
}
