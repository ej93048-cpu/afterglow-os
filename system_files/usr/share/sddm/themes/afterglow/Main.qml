/*
 * Afterglow OS login screen (SDDM).
 *
 * The wallpaper with a slowly breathing violet glow, a big clock, and a frosted-glass
 * card: your photo inside a turning violet ring, your name, the password box. Session
 * choice (Plasma / Game Mode) bottom left, Sleep / Restart / Shut Down bottom right.
 *
 * Uses SDDM's theme API: sddm, userModel, sessionModel, keyboard, config.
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
    readonly property real u: Math.max(0.6, Math.min(width / 1920, height / 1080))   // scale unit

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

        // Two breathing pools of violet light, like the living wallpaper.
        RadialGradient {
            id: glowA
            width: parent.width * 0.9; height: width
            x: -width * 0.35; y: parent.height - height * 0.55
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
            width: parent.width * 0.7; height: width
            x: parent.width - width * 0.6; y: -height * 0.45
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.851, 0.275, 0.937, 0.30) }
                GradientStop { position: 0.5; color: "transparent" }
            }
            SequentialAnimation on opacity {
                loops: Animation.Infinite
                NumberAnimation { from: 1.0; to: 0.5; duration: 9000; easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.5; to: 1.0; duration: 9000; easing.type: Easing.InOutSine }
            }
        }
        // Gentle vignette so text stays readable on any wallpaper.
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.05, 0.06, 0.08, 0.35) }
                GradientStop { position: 0.45; color: Qt.rgba(0.05, 0.06, 0.08, 0.10) }
                GradientStop { position: 1.0; color: Qt.rgba(0.05, 0.06, 0.08, 0.55) }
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

        // -------------------------------------------------------------- clock
        Column {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 90 * root.u
            spacing: 4 * root.u
            property date now: new Date()
            Timer { interval: 1000; running: true; repeat: true; onTriggered: clock.now = new Date() }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(clock.now, "HH:mm")
                color: "white"
                font.family: root.fontFamily
                font.weight: Font.Light
                font.pixelSize: 128 * root.u
                font.letterSpacing: -2 * root.u
                layer.enabled: true
                layer.effect: Glow { radius: 24; samples: 33; color: Qt.rgba(0.545, 0.361, 0.965, 0.55); spread: 0.1 }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(clock.now, "dddd, d MMMM")
                color: Qt.rgba(1, 1, 1, 0.78)
                font.family: root.fontFamily
                font.pixelSize: 26 * root.u
            }
        }

        // -------------------------------------------------------------- glass card
        Item {
            id: card
            width: 420 * root.u
            height: cardColumn.implicitHeight + 64 * root.u
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 80 * root.u

            transform: Translate { id: shakeX }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: shakeX; property: "x"; to: -14; duration: 60 }
                NumberAnimation { target: shakeX; property: "x"; to: 12; duration: 70 }
                NumberAnimation { target: shakeX; property: "x"; to: -8; duration: 70 }
                NumberAnimation { target: shakeX; property: "x"; to: 5; duration: 70 }
                NumberAnimation { target: shakeX; property: "x"; to: 0; duration: 60 }
            }

            // Violet halo behind the card
            RectangularGlow {
                anchors.fill: glass
                glowRadius: 36 * root.u
                spread: 0.05
                color: Qt.rgba(0.545, 0.361, 0.965, 0.22)
                cornerRadius: glass.radius + glowRadius
            }
            // Frosted glass: the scene behind the card, blurred, clipped to the card
            ShaderEffectSource {
                id: behind
                sourceItem: scene
                sourceRect: Qt.rect(card.x + shakeX.x, card.y, card.width, card.height)
                anchors.fill: parent
                visible: false
            }
            FastBlur {
                id: blurred
                anchors.fill: parent
                source: behind
                radius: 64
                visible: false
            }
            OpacityMask {
                anchors.fill: parent
                source: blurred
                maskSource: Rectangle { width: card.width; height: card.height; radius: glass.radius }
            }
            Rectangle {
                id: glass
                anchors.fill: parent
                radius: 28 * root.u
                color: Qt.rgba(0.07, 0.06, 0.11, 0.62)
                border.width: 1
                border.color: Qt.rgba(0.545, 0.361, 0.965, 0.45)
                // a faint highlight along the top edge
                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
                    height: parent.height * 0.4
                    radius: parent.radius
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.06) }
                        GradientStop { position: 1; color: "transparent" }
                    }
                }
            }

            ColumnLayout {
                id: cardColumn
                anchors.top: parent.top
                anchors.topMargin: 36 * root.u
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 64 * root.u
                spacing: 14 * root.u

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
                        Layout.preferredHeight: 50 * root.u
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        placeholderText: "Password"
                        placeholderTextColor: Qt.rgba(1, 1, 1, 0.45)
                        color: "white"
                        selectionColor: root.accent
                        font.family: root.fontFamily
                        font.pixelSize: 17 * root.u
                        leftPadding: 20 * root.u
                        rightPadding: 20 * root.u
                        enabled: !root.busy
                        focus: true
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
                        Component.onCompleted: forceActiveFocus()
                    }

                    // Go
                    Item {
                        Layout.preferredWidth: 50 * root.u
                        Layout.preferredHeight: 50 * root.u
                        Rectangle {
                            id: go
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
            }
        }

        // -------------------------------------------------------------- bottom left: session
        Item {
            id: sessionPicker
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 36 * root.u
            width: sessionRow.implicitWidth + 36 * root.u
            height: 44 * root.u

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Qt.rgba(0.07, 0.06, 0.11, sessionArea.containsMouse || sessionMenu.visible ? 0.75 : 0.5)
                border.width: 1
                border.color: sessionMenu.visible ? root.accent : Qt.rgba(1, 1, 1, 0.14)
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
                y: -height - 10 * root.u
                width: Math.max(240 * root.u, sessionPicker.width)
                padding: 6 * root.u
                onClosed: password.forceActiveFocus()
                background: Rectangle {
                    radius: 16 * root.u
                    color: Qt.rgba(0.07, 0.06, 0.11, 0.92)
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

        // -------------------------------------------------------------- bottom centre: brand
        // Release codename (set at build time in theme.conf) under the wordmark.
        Text {
            id: codenameText
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 30 * root.u
            visible: text.length > 0
            text: config.codename ? String(config.codename).toUpperCase() : ""
            color: "#a78bfa"
            opacity: 0.8
            font.family: root.fontFamily
            font.pixelSize: 10 * root.u
            font.letterSpacing: 4 * root.u
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: codenameText.visible ? codenameText.top : parent.bottom
            anchors.bottomMargin: codenameText.visible ? 6 * root.u : 44 * root.u
            spacing: 10 * root.u
            opacity: 0.55
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 24 * root.u; height: width
                source: config.logo ? "file://" + config.logo : ""
                sourceSize: Qt.size(64, 64)
                smooth: true
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * root.u
                Text {
                    text: "AFTERGLOW OS"
                    color: "white"
                    font.family: root.fontFamily
                    font.pixelSize: 13 * root.u
                    font.letterSpacing: 4 * root.u
                }
                Text {
                    text: "Imagined by Jones Tech"
                    color: "white"
                    opacity: 0.7
                    font.family: root.fontFamily
                    font.pixelSize: 10 * root.u
                    font.letterSpacing: 1 * root.u
                }
            }
        }

        // -------------------------------------------------------------- bottom right: power
        Row {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 36 * root.u
            spacing: 14 * root.u
            PowerButton { u: root.u; accent: root.accent; label: "Sleep"; icon: "icons/sleep.svg"; visible: sddm.canSuspend; onClicked: sddm.suspend() }
            PowerButton { u: root.u; accent: root.accent; label: "Restart"; icon: "icons/restart.svg"; visible: sddm.canReboot; onClicked: sddm.reboot() }
            PowerButton { u: root.u; accent: root.accent; label: "Shut Down"; icon: "icons/power.svg"; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
        }
    }
}
