/*
 * Afterglow OS login screen (SDDM): "side panel" layout.
 *
 * The wallpaper with slowly breathing violet light fills the screen, with the time
 * top left and the Afterglow brand bottom left. A frosted panel slides in on the right
 * with your photo inside a turning violet ring, your name, the password box, the
 * session choice (Plasma / Game Mode) and Sleep / Restart / Shut Down.
 *
 * Sized from the screen's height, so on an ultrawide (3440x1440) the panel stays a
 * comfortable width and the extra room goes to the wallpaper. Only the primary monitor
 * gets the clock and the panel; other monitors just show the wallpaper.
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
    readonly property string fontFamily: config.font || "Inter"
    // Scale unit from the height: an ultrawide is as tall as a normal screen, just wider.
    readonly property real u: Math.max(0.6, Math.min(height / 1080, width / 1500))
    // SDDM draws this file once per monitor; only the primary one gets the login.
    readonly property bool primary: typeof primaryScreen === "undefined" || primaryScreen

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
            fadeOut.start();
        }
    }

    // The area left of the panel (the whole screen on other monitors).
    readonly property real stageWidth: primary ? width - panel.width : width

    // ------------------------------------------------------------------ background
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

        // Two breathing pools of violet light, like the living wallpaper: one rising
        // from the bottom left, one where the panel meets the wallpaper.
        RadialGradient {
            width: Math.max(root.stageWidth, root.height) * 0.9; height: width
            x: -width * 0.3; y: parent.height - height * 0.5
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.545, 0.361, 0.965, 0.42) }
                GradientStop { position: 0.5; color: "transparent" }
            }
            SequentialAnimation on opacity {
                loops: Animation.Infinite
                NumberAnimation { from: 0.55; to: 1.0; duration: 7000; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.0; to: 0.55; duration: 7000; easing.type: Easing.InOutSine }
            }
        }
        RadialGradient {
            width: root.height * 1.3; height: width
            x: root.stageWidth - width * 0.5; y: (parent.height - height) / 2
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.851, 0.275, 0.937, 0.28) }
                GradientStop { position: 0.5; color: "transparent" }
            }
            SequentialAnimation on opacity {
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.5; duration: 9000; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.5; to: 1.0; duration: 9000; easing.type: Easing.InOutSine }
            }
        }
        // Darker top left and bottom so the clock and brand read on any wallpaper.
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.05, 0.06, 0.08, 0.40) }
                GradientStop { position: 0.4; color: Qt.rgba(0.05, 0.06, 0.08, 0.08) }
                GradientStop { position: 1.0; color: Qt.rgba(0.05, 0.06, 0.08, 0.50) }
            }
        }
    }

    Item {
        id: ui
        anchors.fill: parent
        opacity: 0
        Component.onCompleted: fadeIn.start()
        NumberAnimation { id: fadeIn; target: ui; property: "opacity"; to: 1; duration: 700; easing.type: Easing.OutCubic }
        NumberAnimation { id: fadeOut; target: ui; property: "opacity"; to: 0; duration: 350 }

        // -------------------------------------------------------------- clock, top left
        Column {
            id: clock
            visible: root.primary
            x: 96 * root.u
            y: 80 * root.u
            spacing: 2 * root.u
            property date now: new Date()
            Timer { interval: 1000; running: root.primary; repeat: true; onTriggered: clock.now = new Date() }

            Text {
                text: Qt.formatTime(clock.now, "HH:mm")
                color: "white"
                font.family: root.fontFamily
                font.weight: Font.Light
                font.pixelSize: 150 * root.u
                font.letterSpacing: -3 * root.u
                layer.enabled: true
                layer.effect: Glow { radius: 24; samples: 33; color: Qt.rgba(0.545, 0.361, 0.965, 0.55); spread: 0.1 }
            }
            Text {
                leftPadding: 6 * root.u
                text: Qt.formatDate(clock.now, "dddd, d MMMM")
                color: Qt.rgba(1, 1, 1, 0.8)
                font.family: root.fontFamily
                font.pixelSize: 28 * root.u
            }
        }

        // -------------------------------------------------------------- brand, bottom left
        Row {
            visible: root.primary
            x: 100 * root.u
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 64 * root.u
            spacing: 14 * root.u
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 40 * root.u; height: width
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
                    font.pixelSize: 16 * root.u
                    font.letterSpacing: 5 * root.u
                }
                Text {
                    text: (config.codename ? String(config.codename).toUpperCase() + "  ·  " : "") + "Imagined by Jones Tech"
                    color: "#c4b5fd"
                    opacity: 0.75
                    font.family: root.fontFamily
                    font.pixelSize: 12 * root.u
                    font.letterSpacing: 1.5 * root.u
                }
            }
        }

        // -------------------------------------------------------------- the panel
        Item {
            id: panel
            visible: root.primary
            // Sized from the height: a 1080p screen gets ~600 px, a 1440p ultrawide ~800 px.
            width: Math.min(600 * root.u, root.width * 0.45)
            height: parent.height
            x: root.width - width
            Component.onCompleted: slideIn.start()
            NumberAnimation {
                id: slideIn; target: panel; property: "x"
                from: root.width; to: root.width - panel.width
                duration: 650; easing.type: Easing.OutCubic
            }

            // Frosted glass: the scene behind the panel, blurred
            ShaderEffectSource {
                id: behind
                sourceItem: scene
                sourceRect: Qt.rect(panel.x, 0, panel.width, panel.height)
                anchors.fill: parent
                visible: false
            }
            FastBlur {
                anchors.fill: parent
                source: behind
                radius: 64
            }
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0.04, 0.035, 0.07, 0.72)
            }
            // A soft violet light spilling from the panel's edge onto the glass
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 90 * root.u
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(0.545, 0.361, 0.965, 0.14) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
            // The glowing edge line
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: Math.max(1, 1.5 * root.u)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 0.3; color: root.accent }
                    GradientStop { position: 0.7; color: root.accent2 }
                    GradientStop { position: 1.0; color: "transparent" }
                }
                layer.enabled: true
                layer.effect: Glow { radius: 10; samples: 21; color: Qt.rgba(0.545, 0.361, 0.965, 0.8) }
            }

            ColumnLayout {
                id: form
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -30 * root.u
                width: Math.min(panel.width - 120 * root.u, 420 * root.u)
                spacing: 14 * root.u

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
                    Layout.bottomMargin: 6 * root.u
                    text: "WELCOME BACK"
                    color: "#c4b5fd"
                    font.family: root.fontFamily
                    font.pixelSize: 13 * root.u
                    font.letterSpacing: 5 * root.u
                }

                // Users: the selected one is big; others (if any) are small and clickable.
                ListView {
                    id: users
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: parent.width
                    Layout.preferredHeight: 150 * root.u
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
                        onClicked: { users.currentIndex = index; password.forceActiveFocus(); }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: users.currentItem ? users.currentItem.displayName : ""
                    color: "white"
                    font.family: root.fontFamily
                    font.weight: Font.DemiBold
                    font.pixelSize: 28 * root.u
                }

                // Password + go button
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 10 * root.u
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
                            border.width: password.activeFocus ? 2 : 1
                            border.color: password.activeFocus ? root.accent : Qt.rgba(1, 1, 1, 0.14)
                            Behavior on border.color { ColorAnimation { duration: 150 } }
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
                                GradientStop { position: 0; color: root.accent }
                                GradientStop { position: 1; color: root.accent2 }
                            }
                            layer.enabled: true
                            layer.effect: Glow { radius: goArea.containsMouse ? 18 : 10; samples: 25; color: Qt.rgba(0.545, 0.361, 0.965, 0.7) }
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
                    Layout.topMargin: 6 * root.u
                    Layout.preferredWidth: sessionRow.implicitWidth + 40 * root.u
                    Layout.preferredHeight: 42 * root.u

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, sessionArea.containsMouse || sessionMenu.visible ? 0.09 : 0.04)
                        border.width: 1
                        border.color: sessionMenu.visible ? root.accent : Qt.rgba(1, 1, 1, 0.12)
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
                            border.color: Qt.rgba(0.545, 0.361, 0.965, 0.45)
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
                                    color: index === root.sessionIndex ? Qt.rgba(0.545, 0.361, 0.965, 0.35)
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

            // Power, at the foot of the panel
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 48 * root.u
                spacing: 18 * root.u
                PowerButton { u: root.u; accent: root.accent; label: "Sleep"; icon: "icons/sleep.svg"; visible: sddm.canSuspend; onClicked: sddm.suspend() }
                PowerButton { u: root.u; accent: root.accent; label: "Restart"; icon: "icons/restart.svg"; visible: sddm.canReboot; onClicked: sddm.reboot() }
                PowerButton { u: root.u; accent: root.accent; label: "Shut Down"; icon: "icons/power.svg"; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
            }
        }
    }
}
