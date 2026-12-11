/*
 * Afterglow OS login screen (SDDM): "Horizon" layout.
 *
 *                              14:32
 *                       Friday, 11 December
 *
 *     ━━━━━━━━━━━━━━━━━━━━━━━━━━━━ ( you ) ━━━━━━━━━━━━━━━━━━━━━━━━━━━━   the horizon
 *                                Boss
 *                        [ Password        → ]
 *                             Plasma ⌄
 *     ▲ AFTERGLOW OS                                   Sleep  Restart  Shut Down
 *
 * The same sunset line that runs under the Horizon taskbar crosses the screen, and your
 * photo sits on it like the sun, with a warm glow rising behind it. Above the line is
 * the sky (the wallpaper, with the time); below it the ground is frosted glass holding
 * the password box, the session choice (Plasma / Game Mode) and the power buttons.
 *
 * The line sits exactly where the boot and sign-in splashes draw theirs (45% down the
 * screen, plus 80 px), so after you sign in the screen fades to black around the line
 * and the sign-in splash carries on from the same spot.
 *
 * Sized from the screen's height, so on an ultrawide (3440x1440) everything stays a
 * comfortable size and the line simply runs further. Only the primary monitor gets the
 * clock and the login; other monitors show the wallpaper and the horizon.
 *
 * Uses SDDM's theme API: sddm, userModel, sessionModel, keyboard, config, primaryScreen.
 */
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#0d0f14"

    readonly property color accent: config.accent || "#8b5cf6"
    readonly property color accent2: config.accent2 || "#d946ef"
    readonly property color ember: config.ember || "#f97316"
    readonly property string fontFamily: config.font || "Inter"
    // Scale unit from the height: an ultrawide is as tall as a normal screen, just wider.
    readonly property real u: Math.max(0.6, Math.min(height / 1080, width / 1500))
    // SDDM draws this file once per monitor; only the primary one gets the login.
    readonly property bool primary: typeof primaryScreen === "undefined" || primaryScreen
    // The horizon: where the boot and sign-in splashes draw their line too.
    readonly property real horizonY: Math.round(height * 0.45 + 80)

    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property bool busy: false
    property string message: ""

    function login() {
        if (busy || !users.currentItem) return;
        busy = true;
        message = "";
        sddm.login(users.currentItem.userName, password.text, sessionIndex);
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            root.message = "That password didn't work. Try again.";
            password.text = "";
            password.forceActiveFocus();
            shake.restart();
        }
        function onLoginSucceeded() {
            handOff.start();
        }
    }

    // ------------------------------------------------------------------ sky and ground
    Item {
        id: scene
        anchors.fill: parent

        Image {
            id: wallpaper
            anchors.fill: parent
            source: config.background ? "file://" + config.background : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: false
            smooth: true
        }
        // Dusk: the sky darkens towards the top so the clock reads on any wallpaper.
        Rectangle {
            width: parent.width
            height: root.horizonY
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.05, 0.04, 0.08, 0.55) }
                GradientStop { position: 1.0; color: Qt.rgba(0.05, 0.04, 0.08, 0.05) }
            }
        }
    }

    // The ground below the horizon: the wallpaper seen through frosted glass.
    Item {
        id: ground
        y: root.horizonY
        width: parent.width
        height: parent.height - y
        opacity: 0
        ShaderEffectSource {
            id: behind
            anchors.fill: parent
            sourceItem: scene
            sourceRect: Qt.rect(0, ground.y, ground.width, ground.height)
            visible: false
        }
        FastBlur {
            anchors.fill: parent
            source: behind
            radius: 64
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.04, 0.035, 0.07, 0.62) }
                GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.025, 0.05, 0.86) }
            }
        }
    }

    // The sun: warm light rising behind your photo, only in the sky (a faint
    // reflection spills onto the ground). Breathes slowly.
    Item {
        id: sun
        width: parent.width
        height: root.horizonY
        clip: true
        opacity: 0
        Item {
            id: sunLight
            width: 900 * root.u; height: 520 * root.u
            x: (root.width - width) / 2
            y: root.horizonY - height / 2
            RadialGradient {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.00; color: Qt.rgba(0.976, 0.451, 0.086, 0.42) }
                    GradientStop { position: 0.18; color: Qt.rgba(0.753, 0.149, 0.827, 0.30) }
                    GradientStop { position: 0.38; color: Qt.rgba(0.545, 0.361, 0.965, 0.14) }
                    GradientStop { position: 0.50; color: "transparent" }
                }
            }
            SequentialAnimation on opacity {
                loops: Animation.Infinite
                NumberAnimation { from: 0.7; to: 1.0; duration: 5000; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.0; to: 0.7; duration: 5000; easing.type: Easing.InOutSine }
            }
        }
    }
    // A faint warm reflection on the ground, just under the line. The gradient is twice
    // as tall as the strip that shows it, so it has faded out by the strip's edge.
    Item {
        width: parent.width
        y: root.horizonY
        height: 60 * root.u
        clip: true
        opacity: sun.opacity * 0.5
        RadialGradient {
            width: 760 * root.u; height: 120 * root.u
            x: (root.width - width) / 2
            y: -height / 2
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.976, 0.451, 0.086, 0.30) }
                GradientStop { position: 0.25; color: Qt.rgba(0.753, 0.149, 0.827, 0.16) }
                GradientStop { position: 0.5; color: "transparent" }
            }
        }
    }

    // ------------------------------------------------------------------ the horizon line
    Item {
        id: horizon
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.horizonY - 6
        height: 8
        width: parent.width
        // Under your photo normally; above the fade to black after you sign in.
        z: night.opacity > 0 ? 2 : 0
        transform: Scale { id: lineScale; origin.x: horizon.width / 2; xScale: 0 }

        component Band: Rectangle {
            width: parent.width
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.00; color: "transparent" }
                GradientStop { position: 0.10; color: root.accent }
                GradientStop { position: 0.34; color: "#c026d3" }
                GradientStop { position: 0.50; color: root.ember }
                GradientStop { position: 0.66; color: "#c026d3" }
                GradientStop { position: 0.90; color: root.accent }
                GradientStop { position: 1.00; color: "transparent" }
            }
        }
        // Light rising off the line, then the line itself.
        Band { y: 0; height: 2; opacity: 0.08 }
        Band { y: 2; height: 2; opacity: 0.18 }
        Band { y: 4; height: 2; opacity: 0.32 }
        Band { y: 6; height: 2; opacity: 0.95 }
    }

    // Coming in: the line draws out from the middle, the sun rises behind it, then the
    // ground frosts over and the login comes up from below the line.
    SequentialAnimation {
        running: true
        ParallelAnimation {
            NumberAnimation { target: lineScale; property: "xScale"; from: 0; to: 1; duration: 900; easing.type: Easing.OutCubic }
            NumberAnimation { target: sun; property: "opacity"; to: 1; duration: 1100; easing.type: Easing.OutCubic }
            SequentialAnimation {
                PauseAnimation { duration: 200 }
                ParallelAnimation {
                    NumberAnimation { target: ground; property: "opacity"; to: 1; duration: 600; easing.type: Easing.OutCubic }
                    NumberAnimation { target: ui; property: "opacity"; to: 1; duration: 700; easing.type: Easing.OutCubic }
                    NumberAnimation { target: rise; property: "y"; from: 24 * root.u; to: 0; duration: 700; easing.type: Easing.OutCubic }
                }
            }
        }
    }

    // Signed in: everything but the horizon fades to black and the line draws back in to
    // the length the sign-in splash starts with, so the splash picks up from here.
    Rectangle {
        id: night
        anchors.fill: parent
        color: "black"
        opacity: 0
        z: 1
    }
    ParallelAnimation {
        id: handOff
        NumberAnimation { target: ui; property: "opacity"; to: 0; duration: 250 }
        NumberAnimation { target: night; property: "opacity"; to: 1; duration: 450; easing.type: Easing.InCubic }
        NumberAnimation { target: lineScale; property: "xScale"; to: Math.min(1, 800 / Math.max(1, root.width)); duration: 450; easing.type: Easing.InOutCubic }
    }
    Item {
        id: ui
        anchors.fill: parent
        opacity: 0
        visible: root.primary

        // -------------------------------------------------------------- clock, in the sky
        Column {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: -(root.horizonY - 130 * root.u)
            spacing: 0
            property date now: new Date()
            Timer { interval: 1000; running: root.primary; repeat: true; onTriggered: clock.now = new Date() }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(clock.now, "HH:mm")
                color: "white"
                font.family: root.fontFamily
                font.weight: Font.Light
                font.pixelSize: 132 * root.u
                font.letterSpacing: -3 * root.u
                font.features: ({ "tnum": 1 })
                layer.enabled: true
                layer.effect: Glow { radius: 24; samples: 33; color: Qt.rgba(0.753, 0.149, 0.827, 0.45); spread: 0.1 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(clock.now, "dddd, d MMMM")
                color: Qt.rgba(1, 0.95, 0.92, 0.8)
                font.family: root.fontFamily
                font.pixelSize: 24 * root.u
            }
        }

        // -------------------------------------------------------------- you, on the line
        ListView {
            id: users
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.horizonY - height / 2
            width: Math.min(parent.width, 720 * root.u)
            height: 150 * root.u
            orientation: ListView.Horizontal
            interactive: false
            model: userModel
            currentIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: width / 2 - 70 * root.u
            preferredHighlightEnd: width / 2 + 70 * root.u
            highlightMoveDuration: 300
            spacing: 10 * root.u
            delegate: Avatar {
                required property int index
                required property string name
                required property string realName
                required property string icon
                readonly property string userName: name
                readonly property string displayName: realName || name
                width: 140 * root.u
                height: 150 * root.u
                selected: ListView.isCurrentItem
                source: icon
                initial: displayName.charAt(0).toUpperCase()
                u: root.u
                accent: root.accent
                accent2: root.accent2
                ember: root.ember
                onClicked: { users.currentIndex = index; password.forceActiveFocus(); }
            }
        }

        // -------------------------------------------------------------- the login, on the ground
        Item {
            id: rise
            width: parent.width
            height: parent.height

            ColumnLayout {
                id: form
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.horizonY + 72 * root.u
                width: Math.min(parent.width - 80 * root.u, 420 * root.u)
                spacing: 12 * root.u

                transform: Translate { id: shakeX }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: shakeX; property: "x"; to: -14; duration: 60 }
                    NumberAnimation { target: shakeX; property: "x"; to: 12; duration: 70 }
                    NumberAnimation { target: shakeX; property: "x"; to: -8; duration: 70 }
                    NumberAnimation { target: shakeX; property: "x"; to: 5; duration: 70 }
                    NumberAnimation { target: shakeX; property: "x"; to: 0; duration: 60 }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: users.currentItem ? users.currentItem.displayName : ""
                    color: "white"
                    font.family: root.fontFamily
                    font.weight: Font.DemiBold
                    font.pixelSize: 26 * root.u
                }

                // Password + go button
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6 * root.u
                    spacing: 10 * root.u

                    TextField {
                        id: password
                        Layout.fillWidth: true
                        Layout.preferredHeight: 52 * root.u
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        placeholderText: "Password"
                        placeholderTextColor: Qt.rgba(1, 1, 1, 0.45)
                        color: "white"
                        selectionColor: root.accent
                        font.family: root.fontFamily
                        font.pixelSize: 17 * root.u
                        leftPadding: 22 * root.u
                        rightPadding: 22 * root.u
                        enabled: !root.busy
                        focus: root.primary
                        background: Rectangle {
                            radius: height / 2
                            color: Qt.rgba(1, 1, 1, password.activeFocus ? 0.09 : 0.06)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, password.activeFocus ? 0.0 : 0.14)
                            // Focused: an ember seam along the bottom, like the horizon.
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                width: parent.width - parent.radius * 2
                                height: 2
                                radius: 1
                                opacity: password.activeFocus ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 150 } }
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 0.25; color: "#c026d3" }
                                    GradientStop { position: 0.5; color: root.ember }
                                    GradientStop { position: 0.75; color: "#c026d3" }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: "transparent"
                                border.width: 1
                                border.color: Qt.rgba(0.753, 0.149, 0.827, 0.55)
                                opacity: password.activeFocus ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 150 } }
                            }
                        }
                        Keys.onReturnPressed: root.login()
                        Keys.onEnterPressed: root.login()
                        Keys.onEscapePressed: { text = ""; root.message = ""; }
                        onTextChanged: if (text.length) root.message = ""
                        Component.onCompleted: if (root.primary) forceActiveFocus()
                    }

                    // Go
                    Item {
                        Layout.preferredWidth: 52 * root.u
                        Layout.preferredHeight: 52 * root.u
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            scale: goArea.pressed ? 0.94 : (goArea.containsMouse ? 1.06 : 1.0)
                            Behavior on scale { NumberAnimation { duration: 120 } }
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "#c026d3" }
                                GradientStop { position: 1; color: root.ember }
                            }
                            layer.enabled: true
                            layer.effect: Glow { radius: goArea.containsMouse ? 18 : 10; samples: 25; color: Qt.rgba(0.976, 0.451, 0.086, 0.55) }
                        }
                        Image {
                            anchors.centerIn: parent
                            width: 22 * root.u; height: width
                            source: "icons/arrow.svg"
                            sourceSize: Qt.size(width * 2, height * 2)
                            visible: !root.busy
                        }
                        // Spinner while signing in
                        Rectangle {
                            anchors.centerIn: parent
                            width: 22 * root.u; height: width; radius: width / 2
                            color: "transparent"
                            border.width: 3; border.color: Qt.rgba(1, 1, 1, 0.3)
                            visible: root.busy
                            Rectangle {
                                width: 6; height: 6; radius: 3; color: "white"
                                x: parent.width / 2 - 3; y: -1.5
                            }
                            RotationAnimation on rotation { from: 0; to: 360; duration: 800; loops: Animation.Infinite; running: root.busy }
                        }
                        MouseArea {
                            id: goArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.login()
                        }
                    }
                }

                // Caps Lock / error line
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22 * root.u
                    Row {
                        anchors.centerIn: parent
                        spacing: 8 * root.u
                        visible: root.message.length > 0 || (keyboard && keyboard.capsLock === true)
                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.message.length === 0
                            width: 16 * root.u; height: width
                            source: "icons/caps.svg"
                            sourceSize: Qt.size(32, 32)
                        }
                        Text {
                            text: root.message.length ? root.message : "Caps Lock is on"
                            color: root.message.length ? "#fda4af" : Qt.rgba(1, 1, 1, 0.75)
                            font.family: root.fontFamily
                            font.pixelSize: 14 * root.u
                        }
                    }
                }

                // Session (Plasma / Game Mode)
                Item {
                    id: sessionPicker
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: sessionRow.implicitWidth + 40 * root.u
                    Layout.preferredHeight: 40 * root.u

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, sessionArea.containsMouse || sessionMenu.visible ? 0.09 : 0.04)
                        border.width: 1
                        border.color: sessionMenu.visible ? root.accent2 : Qt.rgba(1, 1, 1, 0.12)
                    }
                    Row {
                        id: sessionRow
                        anchors.centerIn: parent
                        spacing: 10 * root.u
                        Image { anchors.verticalCenter: parent.verticalCenter; width: 18 * root.u; height: width; source: "icons/session.svg"; sourceSize: Qt.size(36, 36); opacity: 0.85 }
                        Text {
                            id: sessionName
                            anchors.verticalCenter: parent.verticalCenter
                            color: "white"
                            font.family: root.fontFamily
                            font.pixelSize: 15 * root.u
                            text: "Plasma"
                        }
                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14 * root.u; height: width; source: "icons/chevron.svg"; sourceSize: Qt.size(28, 28); opacity: 0.7
                            rotation: sessionMenu.visible ? 0 : 180
                            Behavior on rotation { NumberAnimation { duration: 150 } }
                        }
                    }
                    MouseArea {
                        id: sessionArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sessionMenu.visible ? sessionMenu.close() : sessionMenu.open()
                    }

                    Popup {
                        id: sessionMenu
                        width: Math.max(260 * root.u, sessionPicker.width)
                        x: (sessionPicker.width - width) / 2
                        y: sessionPicker.height + 10 * root.u
                        padding: 6 * root.u
                        onClosed: password.forceActiveFocus()
                        background: Rectangle {
                            radius: 16 * root.u
                            color: Qt.rgba(0.07, 0.06, 0.11, 0.95)
                            border.width: 1
                            border.color: Qt.rgba(0.753, 0.149, 0.827, 0.45)
                        }
                        contentItem: Column {
                            spacing: 2
                            Repeater {
                                model: sessionModel
                                delegate: Rectangle {
                                    required property int index
                                    required property string name
                                    width: sessionMenu.availableWidth
                                    height: 40 * root.u
                                    radius: 10 * root.u
                                    color: index === root.sessionIndex ? Qt.rgba(0.753, 0.149, 0.827, 0.32)
                                         : (rowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                                    Component.onCompleted: if (index === root.sessionIndex) sessionName.text = name
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.leftMargin: 14 * root.u
                                        text: name
                                        color: "white"
                                        font.family: root.fontFamily
                                        font.pixelSize: 15 * root.u
                                    }
                                    MouseArea {
                                        id: rowArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { root.sessionIndex = index; sessionName.text = name; sessionMenu.close(); }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---------------------------------------------------------- brand, bottom left
            Row {
                x: 64 * root.u
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 48 * root.u
                spacing: 14 * root.u
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 36 * root.u; height: width
                    source: config.logo ? "file://" + config.logo : ""
                    sourceSize: Qt.size(96, 96)
                    smooth: true
                    opacity: 0.9
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3 * root.u
                    Text {
                        text: "AFTERGLOW OS"
                        color: "white"
                        font.family: root.fontFamily
                        font.pixelSize: 15 * root.u
                        font.letterSpacing: 5 * root.u
                    }
                    Text {
                        text: (config.codename ? String(config.codename).toUpperCase() + "  ·  " : "") + "Imagined by Jones Tech"
                        color: "#fdba74"
                        opacity: 0.7
                        font.family: root.fontFamily
                        font.pixelSize: 12 * root.u
                        font.letterSpacing: 1.5 * root.u
                    }
                }
            }

            // ---------------------------------------------------------- power, bottom right
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 56 * root.u
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 36 * root.u
                spacing: 10 * root.u
                PowerButton { u: root.u; accent: root.accent2; label: "Sleep"; icon: "icons/sleep.svg"; visible: sddm.canSuspend; onClicked: sddm.suspend() }
                PowerButton { u: root.u; accent: root.accent2; label: "Restart"; icon: "icons/restart.svg"; visible: sddm.canReboot; onClicked: sddm.reboot() }
                PowerButton { u: root.u; accent: root.accent2; label: "Shut Down"; icon: "icons/power.svg"; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
            }
        }
    }
}
