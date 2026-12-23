/*
 * The person, password box and buttons of the lock and sign-in screens, on the hills under the
 * clock. KDE's own page still does the signing in: this hides its picture and buttons, moves its
 * password box, and draws the rest around it.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import "Place.js" as Place

Item {
    id: view
    required property Item page         // KDE's SessionManagementScreen
    property Item footer: null          // its row with the keyboard layout, along the bottom
    property bool locked: false

    anchors.fill: parent

    // KDE's page is a little taller than the screen.
    readonly property real screenHeight: Window.height
    readonly property real unit: screenHeight / 1080
    readonly property real edge: Place.left(width, screenHeight)
    readonly property real boxHeight: Math.max(54 * unit, box ? box.implicitHeight : 0)
    readonly property real boxWidth: 380 * unit
    readonly property Item box: page.mainPasswordBox || null
    readonly property var people: page.userList
    readonly property Item person: people.currentItem
    readonly property bool typesName: page.showUsernamePrompt === true
    property string asking: ""          // the button that waits for a second click
    onVisibleChanged: asking = ""
    // The lock screen hides all this when nobody is there. Come back to the password box.
    readonly property bool awake: page.lockScreenUiVisible !== false
    onAwakeChanged: backToPassword()

    function backToPassword() {
        asking = "";
        if (locked && box) box.forceActiveFocus();
    }

    component Face: Rectangle {
        id: face
        property string name
        property string picture
        // KDE's stand-in for people without a picture is left out.
        readonly property bool own: picture !== "" && !picture.endsWith("login/.face.icon")
        width: height
        radius: height / 2
        gradient: Gradient {
            GradientStop { position: 0; color: "#ffd59a" }
            GradientStop { position: 1; color: "#e9824a" }
        }
        Text {
            anchors.centerIn: parent
            text: face.name.charAt(0).toUpperCase()
            textFormat: Text.PlainText
            color: "#2a1a10"
            font.family: "Geist"
            font.weight: Font.DemiBold
            font.pixelSize: Math.max(1, face.height * 0.42)
        }
        Kirigami.ShadowedImage {
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            source: face.own ? face.picture : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(height * 2, height * 2)
        }
    }

    Face {
        id: picture
        x: view.edge
        y: 806 * view.unit
        height: 124 * view.unit
        name: heading.text
        picture: view.person && !view.typesName ? String(view.person.avatarPath || "") : ""
    }
    Text {
        id: heading
        anchors { left: picture.right; leftMargin: 26 * view.unit }
        y: 810 * view.unit
        text: view.person ? view.person.name : ""
        textFormat: Text.PlainText
        color: "#eef3f6"
        font.family: "Geist"
        font.weight: Font.DemiBold
        font.pixelSize: Math.max(12, 36 * view.unit)
    }
    // "Unlocking failed", "Caps Lock is on", what a security key asks for.
    Text {
        x: heading.x
        anchors { top: parent.top; topMargin: fields.y + view.boxHeight * (view.typesName ? 2 : 1) + 18 * view.unit }
        width: view.width - x - view.edge
        text: view.page.notificationMessage
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: "#ffc48a"
        font.family: "Geist"
        font.pixelSize: Math.max(11, 20 * view.unit)
    }
    QtObject {
        id: fields
        readonly property real y: 866 * view.unit
    }

    // Everyone else on this PC.
    Row {
        x: heading.x + view.boxWidth + 44 * view.unit
        y: 822 * view.unit
        spacing: 28 * view.unit
        Repeater {
            model: view.locked ? (others.item ? others.item.found : []) : view.typesName ? 0 : view.page.userListModel
            delegate: Item {
                id: other
                required property int index
                required property var model
                readonly property var entry: view.locked ? model.modelData : model
                readonly property string shown: entry.realName || entry.name || ""
                visible: view.locked || index !== view.people.currentIndex
                width: Math.max(face.width, label.width)
                height: face.height + label.height + 8 * view.unit
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: shown
                function choose() {
                    if (view.locked) { others.item.change(); return; }
                    view.people.currentIndex = index;
                    view.people.userSelected();
                }
                Keys.onReturnPressed: choose()
                Keys.onSpacePressed: choose()
                opacity: mouse.containsMouse || activeFocus ? 1 : 0.8
                Face {
                    id: face
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: 64 * view.unit
                    name: other.shown
                    picture: String(other.entry.icon || "")
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#ffd59a" }
                        GradientStop { position: 1; color: "#d9a06c" }
                    }
                    border { width: other.activeFocus ? 2 : 0; color: "#7fb2d9" }
                }
                Text {
                    id: label
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                    text: other.shown
                    textFormat: Text.PlainText
                    color: "#dfe6eb"
                    font.family: "Geist"
                    font.pixelSize: Math.max(11, 18 * view.unit)
                }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; onClicked: other.choose() }
            }
        }
    }
    // The lock screen only knows who locked it. These need more of KDE; without them the rest works.
    Loader { id: others; active: view.locked; source: "Others.qml" }
    Loader { id: session; active: view.locked; source: "Power.qml" }

    // Sleep, restart and shut down, ending where the clock's column does.
    readonly property var actions: {
        const found = [], buttons = page.actionItems;
        for (const icon of ["system-suspend", "system-reboot", "system-shutdown"]) {
            for (let i = 0; i < buttons.length; ++i) {
                if (buttons[i].icon.name === icon && buttons[i].visible)
                    found.push({ icon: icon, text: buttons[i].text.replace(/&(.)/g, "$1"), run: buttons[i].clicked });
            }
        }
        return session.item ? found.concat(session.item.actions) : found;
    }
    Row {
        id: power
        anchors { right: parent.right; rightMargin: view.edge }
        y: view.screenHeight - 56 * view.unit - height
        spacing: 12 * view.unit
        Keys.onEscapePressed: event => {
            event.accepted = view.asking !== "";
            view.backToPassword();
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: view.asking !== ""
            rightPadding: 12 * view.unit
            text: session.item ? session.item.warning : ""
            color: "#eef3f6"
            font.family: "Geist"
            font.pixelSize: Math.max(11, 19 * view.unit)
        }
        Repeater {
            model: view.actions
            delegate: PlasmaComponents3.ToolButton {
                required property var modelData
                readonly property bool asks: modelData.asks === true
                visible: view.asking === "" || view.asking === modelData.icon
                display: view.asking === "" ? PlasmaComponents3.AbstractButton.IconOnly : PlasmaComponents3.AbstractButton.TextBesideIcon
                text: modelData.text
                icon { name: modelData.icon + "-symbolic"; width: 26 * view.unit; height: 26 * view.unit; color: "#e6ecf0" }
                // A click leaves the typing in the password box: Enter there must never restart.
                focusPolicy: Qt.TabFocus
                PlasmaComponents3.ToolTip.text: text
                PlasmaComponents3.ToolTip.visible: hovered && view.asking === ""
                PlasmaComponents3.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: {
                    if (asks && view.asking === "") { view.asking = modelData.icon; return; }
                    view.backToPassword();
                    modelData.run();
                }
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
            }
        }
        PlasmaComponents3.ToolButton {
            visible: view.asking !== ""
            text: session.item ? session.item.cancel : ""
            focusPolicy: Qt.TabFocus
            onClicked: view.backToPassword()
        }
    }

    // Move KDE's parts. Anything that isn't there is left alone.
    Component.onCompleted: {
        people.scale = 0;
        people.enabled = false;
        const column = Array.from(page.children).find(c => c !== people && c !== view && c.children.length > 2);
        if (!column) return;
        for (const side of ["top", "bottom", "left", "right"]) column.anchors[side] = undefined;
        column.anchors.topMargin = 0;
        column.spacing = 0;
        column.x = Qt.binding(() => heading.x);
        column.y = Qt.binding(() => fields.y);
        column.width = Qt.binding(() => view.boxWidth);
        column.height = Qt.binding(() => view.height - fields.y);
        const first = page.actionItems.length ? page.actionItems[0] : null;
        for (const part of Array.from(column.children)) {
            part.Layout.maximumWidth = Qt.binding(() => view.boxWidth);
            part.Layout.topMargin = 0;
            if (part.wrapMode !== undefined && part.textFormat !== undefined) part.visible = false;    // drawn above
            if (first && first.parent && part === first.parent.parent) { part.opacity = 0; part.enabled = false; }
        }
        if (box) {
            box.Layout.preferredHeight = Qt.binding(() => view.boxHeight);
            for (const part of Array.from(box.parent.children)) {
                if (part === box || part.clicked === undefined) continue;
                part.Layout.preferredHeight = Qt.binding(() => view.boxHeight);
                part.Layout.preferredWidth = Qt.binding(() => part.text === "" ? view.boxHeight : -1);
            }
            for (const part of Array.from(box.parent.parent.children)) {
                // Which desktop to start: next to the keyboard layout.
                if (part.displayText !== undefined && part.currentIndex !== undefined) {
                    part.parent = view;
                    part.displayText = Qt.binding(() => part.currentText.replace(/^Plasma.*/, "Desktop"));
                    part.width = Qt.binding(() => part.contentItem.implicitWidth + Kirigami.Units.gridUnit * 2.5);
                    const before = footer ? Array.from(footer.children).filter(c => c.display !== undefined) : [];
                    part.x = Qt.binding(() => before.reduce((x, b) => b.visible ? Math.max(x, footer.x + b.x + b.width) : x, view.edge));
                    part.y = Qt.binding(() => view.screenHeight - 56 * unit - part.height);
                }
                // The music has its own card.
                if (part.source !== undefined && String(part.source).endsWith("MediaControls.qml")) part.active = false;
            }
        }
        if (footer) {
            footer.anchors.leftMargin = Qt.binding(() => view.edge);
            footer.anchors.rightMargin = Qt.binding(() => view.edge + power.width + 12 * view.unit);
            footer.anchors.bottomMargin = Qt.binding(() => 56 * view.unit);
            const keyboard = Array.from(footer.children).find(c => c.display !== undefined);
            if (keyboard) {
                keyboard.display = PlasmaComponents3.AbstractButton.IconOnly;
                keyboard.icon.name = "input-keyboard-virtual";
            }
        }
    }
}
