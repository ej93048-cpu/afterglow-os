/*
 * Halflight's lock and sign-in screens: a large clock behind the hills. It is a wallpaper, so
 * KDE's own screens still do the unlocking and signing in; SignIn.qml arranges their password
 * box. If KDE ever changes the parts this looks for, its normal box simply stays.
 * KDE's clock is off in kscreenlockerrc and plasmalogin's settings.
 */
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import "Place.js" as Place

WallpaperItem {
    id: root

    property date now: new Date()
    readonly property bool night: now.getHours() < 6
    readonly property bool locked: typeof authenticator !== "undefined"
    property Item fader: null           // KDE's blur over the wallpaper

    Timer { interval: 1000; repeat: true; running: true; onTriggered: root.now = new Date() }

    function find(item, wanted, depth) {
        if (!item || depth > 6) return null;
        if (wanted(item)) return item;
        for (const child of item.children) {
            const hit = child === root ? null : find(child, wanted, depth + 1);
            if (hit) return hit;
        }
        return null;
    }
    onParentChanged: {
        if (!parent || fader) return;
        // At sign-in the blur is next to the wallpaper's own parent.
        const found = find(locked ? parent : parent.parent, i => i.factor !== undefined && i.lightColorScheme !== undefined, 0);
        if (!found) return;
        fader = found;
        found.visible = false;              // the hills stay sharp
        if (locked && found.mainStack)
            attach.setSource("Attach.qml", { stack: found.mainStack, footer: found.footer, locked: true });
    }
    Loader { id: attach }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#18232e" }
            GradientStop { position: 0.34; color: "#2a4356" }
            GradientStop { position: 0.54; color: "#5f7f8e" }
            GradientStop { position: 0.64; color: "#b9a684" }
            GradientStop { position: 0.74; color: "#e2ab6c" }
        }
    }
    Rectangle {
        anchors.fill: parent
        opacity: root.night ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 2000 } }
        gradient: Gradient {
            GradientStop { position: 0; color: "#0c1219" }
            GradientStop { position: 0.4; color: "#13212e" }
            GradientStop { position: 0.62; color: "#22394a" }
            GradientStop { position: 0.74; color: "#47626f" }
        }
    }

    // The clock: digits as the mask of a gradient, standing a little below the ridge.
    Item {
        id: clock
        // Hours as the person's region writes them, without am and pm: there is only room for the time.
        readonly property bool twelve: /a/i.test(Qt.locale().timeFormat(Locale.ShortFormat))
        readonly property string hour: twelve ? String(root.now.getHours() % 12 || 12) : String(root.now.getHours()).padStart(2, "0")
        readonly property string minute: String(root.now.getMinutes()).padStart(2, "0")
        readonly property real size: Place.clock(root.width, root.height)
        anchors.fill: parent

        component Digits: Text {
            color: "white"
            font.family: "Geist"
            font.weight: Font.Bold
            font.pixelSize: clock.size
            font.letterSpacing: -clock.size * 0.046
            renderType: Text.CurveRendering
        }
        // Digits have some room in front of them; this is how much.
        TextMetrics { id: ink; font: hours.font; text: clock.hour }
        Item {
            id: digits
            anchors.fill: parent
            visible: GraphicsInfo.api === GraphicsInfo.Software
            layer.enabled: !visible
            Row {
                x: Place.left(root.width, root.height) - ink.tightBoundingRect.x
                y: root.height * 0.679 - hours.baselineOffset
                Digits { id: hours; text: clock.hour }
                Digits { text: ":"; y: -clock.size * 0.13 }
                Digits { text: clock.minute }
            }
        }
        Rectangle {
            anchors.fill: parent
            visible: !digits.visible
            gradient: Gradient {
                GradientStop { position: 0.34; color: root.night ? "#d6e4ec" : "#dfe5ea" }
                GradientStop { position: 0.66; color: root.night ? "#7fb2d9" : "#ffd9a0" }
            }
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: digits
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }
    }

    component Hill: Shape {
        id: hill
        property color dusk
        property color dark
        property string line
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { xScale: root.width / 1440; yScale: root.height / 900 }
        ShapePath {
            strokeWidth: -1
            fillColor: root.night ? hill.dark : hill.dusk
            PathSvg { path: hill.line + "V910H0Z" }
        }
    }
    Hill { dusk: "#2c3c49"; dark: "#17232d"; line: "M0 611C180 567 300 598 470 573C640 549 800 522 980 562C1160 602 1260 544 1440 580" }
    Hill { dusk: "#212d38"; dark: "#111a22"; line: "M0 696C240 647 420 711 660 680C900 649 1080 622 1440 696" }
    Hill { dusk: "#182028"; dark: "#0c1218"; line: "M0 789C300 744 620 802 900 769C1180 736 1280 744 1440 778" }

    Text {
        x: Place.left(root.width, root.height)
        y: root.height * 0.139
        text: Qt.formatDate(root.now, Qt.locale().dateFormat(Locale.LongFormat).replace(/,?\s*y+/, ""))
        color: "#eef3f6"
        font.family: "Geist"
        font.weight: Font.Medium
        font.pixelSize: Math.max(12, root.height * 0.0296)
    }

    // Extras that need more of KDE. If one can't load, the rest still shows.
    Loader {
        source: "Status.qml"
        active: !!root.fader
        anchors { top: parent.top; topMargin: root.height * 0.05; right: parent.right; rightMargin: Place.left(root.width, root.height) }
    }
    Loader {
        source: "Music.qml"
        active: root.locked && !!root.fader && config.showMediaControls
        // Above everything, so that its buttons can be clicked.
        parent: root.fader ? root.fader.parent : root
        z: 1
        anchors { bottom: parent.bottom; bottomMargin: root.height * 0.15; right: parent.right; rightMargin: Place.left(root.width, root.height) }
    }
}
