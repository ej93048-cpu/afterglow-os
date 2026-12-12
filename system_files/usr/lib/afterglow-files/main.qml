import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import "qml"

// Afterglow Files, the "Ember Rail" design: places and drives on the left, the folder in
// the middle, details on the right, the violet-to-ember sunset line along the bottom.
QQC2.ApplicationWindow {
    id: win
    title: backend.title + " — Files"
    width: 1200
    height: 720
    minimumWidth: 640
    minimumHeight: 420
    visible: true
    color: "#100b1c"

    // ---- Afterglow colours (the Ember Line taskbar's)
    readonly property color textColor: "#ece9f5"
    readonly property color dim: "#a8a2bd"
    readonly property color faint: "#8d87a3"
    readonly property color line: Qt.rgba(0.769, 0.710, 0.992, 0.10)
    readonly property color violet: "#8b5cf6"
    readonly property color magenta: "#c026d3"
    readonly property color ember: "#f97316"

    property string renaming: ""
    function startRename() {
        if (backend.selectedCount === 1 && backend.viewKind === "folder") renaming = backend.selectedPaths[0]
    }
    function stopRename() { renaming = ""; content.forceActiveFocus() }
    function say(text, ok) { toast.show(text, ok) }

    Connections {
        target: backend
        function onToast(text, ok) { win.say(text, ok) }
        function onRenameRequested(path) { win.renaming = path }
        function onPathChanged() { }
    }

    background: Rectangle {
        gradient: Gradient {
            GradientStop { position: 0; color: "#130d22" }
            GradientStop { position: 1; color: "#0d0a16" }
        }
    }

    // ---- keyboard
    Shortcut { sequences: [StandardKey.Back, "Alt+Left"]; onActivated: backend.back() }
    Shortcut { sequences: [StandardKey.Forward, "Alt+Right"]; onActivated: backend.forward() }
    Shortcut { sequence: "Alt+Up"; onActivated: backend.up() }
    Shortcut { sequence: "Alt+Home"; onActivated: backend.go(backend.places[0].path) }
    Shortcut { sequences: [StandardKey.Refresh]; onActivated: backend.refresh() }
    Shortcut { sequences: [StandardKey.Find]; onActivated: { search.forceActiveFocus(); search.selectAll() } }
    Shortcut { sequence: "Ctrl+L"; onActivated: pathBar.edit() }
    Shortcut { sequence: "Ctrl+H"; onActivated: backend.toggleHidden() }
    Shortcut { sequence: "Ctrl+1"; onActivated: backend.setView("grid") }
    Shortcut { sequence: "Ctrl+2"; onActivated: backend.setView("list") }
    Shortcut { sequence: "F9"; onActivated: backend.toggleDetails() }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !win.renaming; onActivated: backend.newFolder() }
    Shortcut { sequence: "F2"; enabled: !win.renaming; onActivated: win.startRename() }
    Shortcut { sequence: "F4"; onActivated: backend.openTerminal() }
    Shortcut { sequences: [StandardKey.SelectAll]; enabled: !win.renaming && !search.activeFocus; onActivated: backend.selectAll() }
    Shortcut { sequences: [StandardKey.Copy]; enabled: !win.renaming && !search.activeFocus; onActivated: backend.copy() }
    Shortcut { sequences: [StandardKey.Cut]; enabled: !win.renaming && !search.activeFocus; onActivated: backend.cut() }
    Shortcut { sequences: [StandardKey.Paste]; enabled: !win.renaming && !search.activeFocus; onActivated: backend.paste() }
    Shortcut { sequence: "Delete"; enabled: !win.renaming && !search.activeFocus; onActivated: backend.trashSelected() }
    Shortcut { sequence: "Ctrl+Alt+C"; onActivated: backend.copyPath() }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ================================================================ header
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            Layout.leftMargin: 12; Layout.rightMargin: 12
            spacing: 10
            Row {
                spacing: 2
                Btn { iconName: "go-previous"; tip: "Back (Alt+Left)"; enabled: backend.canBack; onClicked: backend.back() }
                Btn { iconName: "go-next"; tip: "Forward (Alt+Right)"; enabled: backend.canForward; onClicked: backend.forward() }
                Btn { iconName: "go-up"; tip: "Up a folder (Alt+Up)"; enabled: backend.canUp; onClicked: backend.up() }
            }

            // Path bar: click a part to go there, click the empty end (or Ctrl+L) to type a path.
            Rectangle {
                id: pathBar
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 9
                color: Qt.rgba(1, 1, 1, 0.05)
                border.width: typed.visible ? 1 : 0
                border.color: win.ember
                function edit() {
                    if (backend.viewKind !== "folder") return
                    typed.text = backend.path
                    typed.visible = true
                    typed.forceActiveFocus()
                    typed.selectAll()
                }
                MouseArea { anchors.fill: parent; onClicked: pathBar.edit(); cursorShape: Qt.IBeamCursor }
                ListView {
                    id: crumbs
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    visible: !typed.visible
                    orientation: ListView.Horizontal
                    interactive: false
                    clip: true
                    model: backend.crumbs
                    onCountChanged: positionViewAtEnd()
                    onWidthChanged: positionViewAtEnd()
                    delegate: Row {
                        required property var modelData
                        required property int index
                        height: crumbs.height
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: index > 0
                            text: "  /  "
                            color: "#5d5775"
                            font.pixelSize: 13
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: crumbText.implicitWidth + 12
                            height: 26
                            radius: 6
                            color: crumbHover.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                            HoverHandler { id: crumbHover; cursorShape: Qt.PointingHandCursor }
                            Text {
                                id: crumbText
                                anchors.centerIn: parent
                                text: modelData.name
                                color: index === crumbs.count - 1 ? win.textColor : win.dim
                                font.pixelSize: 13
                                font.weight: index === crumbs.count - 1 ? Font.Medium : Font.Normal
                            }
                            TapHandler { onTapped: backend.go(modelData.path) }
                        }
                    }
                }
                QQC2.TextField {
                    id: typed
                    anchors.fill: parent
                    visible: false
                    color: win.textColor
                    font.pixelSize: 13
                    font.family: "Geist Mono"
                    leftPadding: 12
                    selectionColor: win.ember
                    selectedTextColor: "#1a0b02"
                    background: null
                    onAccepted: {
                        if (backend.goTyped(text)) { visible = false; content.forceActiveFocus() }
                        else win.say("There's no folder at " + text, false)
                    }
                    Keys.onEscapePressed: { visible = false; content.forceActiveFocus() }
                    onActiveFocusChanged: if (!activeFocus) visible = false
                }
            }

            // Search: as you type, in this folder and everything under it.
            Rectangle {
                Layout.preferredWidth: 260
                Layout.preferredHeight: 34
                radius: 9
                visible: backend.viewKind === "folder"
                color: Qt.rgba(1, 1, 1, 0.05)
                border.width: 1
                border.color: search.activeFocus ? win.ember : Qt.rgba(0.769, 0.710, 0.992, 0.12)
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12; anchors.rightMargin: 8
                    spacing: 8
                    Ico { name: "edit-find"; size: 14; opacity: 0.8 }
                    QQC2.TextField {
                        id: search
                        Layout.fillWidth: true
                        placeholderText: "Search " + (backend.search ? "" : backend.title)
                        placeholderTextColor: win.faint
                        color: win.textColor
                        font.pixelSize: 13
                        background: null
                        leftPadding: 0; rightPadding: 0
                        selectionColor: win.ember
                        selectedTextColor: "#1a0b02"
                        onTextEdited: searchDelay.restart()
                        Keys.onEscapePressed: { text = ""; backend.setSearch(""); content.forceActiveFocus() }
                        Keys.onDownPressed: content.forceActiveFocus()
                        Connections { target: backend; function onChanged() { if (!backend.search && !search.activeFocus) search.text = "" } }
                        Timer { id: searchDelay; interval: 250; onTriggered: backend.setSearch(search.text) }
                    }
                    Rectangle {
                        visible: !search.text
                        radius: 4
                        color: "transparent"
                        border.color: Qt.rgba(0.769, 0.710, 0.992, 0.18)
                        implicitWidth: keyHint.implicitWidth + 10
                        implicitHeight: keyHint.implicitHeight + 4
                        Text { id: keyHint; anchors.centerIn: parent; text: "Ctrl F"; font.family: "Geist Mono"; font.pixelSize: 10; color: win.faint }
                    }
                }
            }

            Rectangle {
                visible: backend.viewKind === "folder" || backend.viewKind === "trash"
                implicitWidth: viewRow.implicitWidth + 6
                implicitHeight: 34
                radius: 9
                color: Qt.rgba(1, 1, 1, 0.05)
                Row {
                    id: viewRow
                    anchors.centerIn: parent
                    Btn { implicitHeight: 28; implicitWidth: 30; iconName: "view-list-icons"; iconSize: 14; tip: "Tiles (Ctrl+1)"; active: backend.view === "grid"; onClicked: backend.setView("grid") }
                    Btn { implicitHeight: 28; implicitWidth: 30; iconName: "view-list-details"; iconSize: 14; tip: "List (Ctrl+2)"; active: backend.view === "list"; onClicked: backend.setView("list") }
                }
            }
            Btn { iconName: "view-right-new"; tip: "Details panel (F9)"; active: backend.showDetails; visible: backend.viewKind === "folder" || backend.viewKind === "trash"; onClicked: backend.toggleDetails() }
            Btn { id: moreBtn; iconName: "application-menu"; tip: "More"; onClicked: moreMenu.popup(moreBtn, 0, moreBtn.height + 4) }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: win.line }

        // ================================================================ body
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ---- sidebar
            QQC2.ScrollView {
                Layout.preferredWidth: 216
                Layout.fillHeight: true
                contentWidth: availableWidth
                ColumnLayout {
                    width: 216
                    spacing: 2
                    SectionLabel { text: "Places"; Layout.leftMargin: 20; Layout.topMargin: 16; Layout.bottomMargin: 6 }
                    Repeater {
                        model: backend.places
                        delegate: SideItem {
                            required property var modelData
                            label: modelData.name
                            iconName: modelData.icon
                            current: backend.path === modelData.path && !backend.search
                            onClicked: backend.go(modelData.path)
                            dropPath: modelData.path
                        }
                    }
                    SectionLabel { text: "Drives"; Layout.leftMargin: 20; Layout.topMargin: 18; Layout.bottomMargin: 6 }
                    SideItem { label: "This PC"; iconName: "computer"; current: backend.viewKind === "pc"; onClicked: backend.go("pc:") }
                    Repeater {
                        model: backend.drives
                        delegate: QQC2.AbstractButton {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.leftMargin: 10; Layout.rightMargin: 10
                            implicitHeight: 48
                            hoverEnabled: true
                            onClicked: backend.go(modelData.path)
                            background: Rectangle {
                                radius: 8
                                color: backend.path === modelData.path && modelData.name !== "System" ? Qt.rgba(0.976, 0.451, 0.086, 0.12) : parent.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                            }
                            contentItem: ColumnLayout {
                                spacing: 6
                                RowLayout {
                                    Layout.leftMargin: 10; Layout.rightMargin: 10
                                    Text { Layout.fillWidth: true; text: modelData.name; color: win.textColor; font.pixelSize: 13; elide: Text.ElideRight }
                                    Text { text: modelData.freeText; color: win.faint; font.pixelSize: 11 }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 10; Layout.rightMargin: 10
                                    implicitHeight: 4
                                    radius: 2
                                    color: Qt.rgba(1, 1, 1, 0.08)
                                    Rectangle {
                                        width: parent.width * modelData.used
                                        height: 4
                                        radius: 2
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0; color: modelData.used > 0.85 ? win.magenta : win.violet }
                                            GradientStop { position: 1; color: modelData.used > 0.85 ? win.ember : win.violet }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Item { Layout.preferredHeight: 12 }
                }
            }
            Rectangle { Layout.fillHeight: true; width: 1; color: Qt.rgba(0.769, 0.710, 0.992, 0.08) }

            // ---- the folder / view
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 18
                Layout.leftMargin: 22; Layout.rightMargin: 22
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text { text: backend.title; color: "white"; font.pixelSize: 22; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.maximumWidth: 520 }
                    Text { text: backend.summary; color: win.faint; font.pixelSize: 12; Layout.alignment: Qt.AlignBaseline }
                    Item { Layout.fillWidth: true }
                    Btn {
                        visible: backend.viewKind === "folder" && !backend.search
                        text: "Sort: " + ({ name: "Name", newest: "Newest", size: "Biggest", kind: "Kind" })[backend.sortBy]
                        onClicked: sortMenu.popup(this, 0, height + 4)
                    }
                    Btn { visible: backend.viewKind === "folder" && !backend.search; text: "New folder"; primary: true; onClicked: backend.newFolder() }
                    Btn { visible: backend.viewKind === "trash" && backend.selectedCount > 0; text: "Put back"; onClicked: backend.restoreSelected() }
                    Btn { visible: backend.viewKind === "trash" && backend.entries.length > 0; text: "Empty Trash"; primary: true; onClicked: emptyConfirm.open() }
                }

                FileView {
                    id: content
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: backend.viewKind === "folder" || backend.viewKind === "trash"
                    focus: true
                    onItemMenu: (item) => (backend.viewKind === "trash" ? trashMenu : itemMenu).popup()
                    onEmptyMenu: if (backend.viewKind === "folder") folderMenu.popup()
                }
                GamesView { Layout.fillWidth: true; Layout.fillHeight: true; visible: backend.viewKind === "games" }
                PcView { Layout.fillWidth: true; Layout.fillHeight: true; visible: backend.viewKind === "pc" }
            }

            // ---- details panel
            Rectangle {
                Layout.fillHeight: true; width: 1; color: Qt.rgba(0.769, 0.710, 0.992, 0.08)
                visible: details.visible
            }
            Details {
                id: details
                Layout.preferredWidth: 268
                Layout.fillHeight: true
                visible: backend.showDetails && (backend.viewKind === "folder" || backend.viewKind === "trash") && win.width > 900
            }
        }

        // ================================================================ status line
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                height: 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0.545, 0.361, 0.965, 0) }
                    GradientStop { position: 0.4; color: win.magenta }
                    GradientStop { position: 0.5; color: win.ember }
                    GradientStop { position: 0.6; color: win.magenta }
                    GradientStop { position: 1.0; color: Qt.rgba(0.545, 0.361, 0.965, 0) }
                }
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16; anchors.rightMargin: 16
                Text {
                    text: backend.selectedCount ? backend.selectedCount + " selected" + (backend.current.rows && backend.current.rows.length && backend.current.rows[0][0] === "Size" ? " · " + backend.current.rows[0][1] : "")
                        : backend.trashSize ? "Trash uses " + backend.trashSize : ""
                    color: win.faint; font.pixelSize: 11
                }
                Item { Layout.fillWidth: true }
                Text { text: backend.systemFree; color: win.faint; font.pixelSize: 11 }
            }
        }
    }

    // ================================================================ menus
    component MenuEntry: QQC2.MenuItem {
        id: me
        property string keys: ""
        property string iconName: ""
        property bool danger: false
        implicitWidth: 260
        implicitHeight: visible ? 34 : 0
        contentItem: RowLayout {
            spacing: 10
            Ico { name: me.iconName; size: 16; visible: me.iconName !== ""; opacity: me.enabled ? 1 : 0.4 }
            Text { Layout.fillWidth: true; text: me.text; color: me.danger ? "#fca5a5" : win.textColor; opacity: me.enabled ? 1 : 0.4; font.pixelSize: 13 }
            Text { text: me.keys; color: win.faint; font.family: "Geist Mono"; font.pixelSize: 10 }
        }
        background: Rectangle { radius: 7; color: me.highlighted ? Qt.rgba(0.976, 0.451, 0.086, 0.16) : "transparent" }
    }
    component GlowMenu: QQC2.Menu {
        padding: 6
        background: Rectangle {
            implicitWidth: 264
            radius: 12
            color: "#1b1230"
            border.color: Qt.rgba(1, 1, 1, 0.14)
        }
    }
    component Line: QQC2.MenuSeparator {
        height: visible ? implicitHeight : 0
        contentItem: Rectangle { implicitHeight: 1; color: win.line }
    }

    GlowMenu {
        id: itemMenu
        readonly property var cur: backend.current
        readonly property bool one: backend.selectedCount === 1
        readonly property bool archive: one && cur.cat === "archive"
        MenuEntry { text: itemMenu.one && itemMenu.cur.dir ? "Open" : "Open"; iconName: "document-open"; keys: "Enter"; onTriggered: backend.openSelected() }
        MenuEntry { text: "Open terminal here"; iconName: "utilities-terminal"; keys: "F4"; visible: itemMenu.one && !!itemMenu.cur.dir; onTriggered: backend.openTerminal() }
        Line {}
        MenuEntry { text: "Copy"; iconName: "edit-copy"; keys: "Ctrl C"; onTriggered: backend.copy() }
        MenuEntry { text: "Cut"; iconName: "edit-cut"; keys: "Ctrl X"; onTriggered: backend.cut() }
        MenuEntry { text: "Rename"; iconName: "edit-rename"; keys: "F2"; enabled: itemMenu.one && !backend.search; onTriggered: win.startRename() }
        MenuEntry { text: "Copy path"; iconName: "edit-copy-path"; keys: "Ctrl Alt C"; onTriggered: backend.copyPath() }
        Line { visible: backend.hasArk }
        MenuEntry { text: "Compress to .zip"; iconName: "archive-insert"; visible: backend.hasArk && !itemMenu.archive && !backend.search; onTriggered: backend.compress() }
        MenuEntry { text: "Extract here"; iconName: "archive-extract"; visible: backend.hasArk && itemMenu.archive; onTriggered: backend.extract() }
        Line {}
        MenuEntry { text: "Move to Trash"; iconName: "user-trash"; keys: "Del"; danger: true; onTriggered: backend.trashSelected() }
    }
    GlowMenu {
        id: folderMenu
        MenuEntry { text: "New folder"; iconName: "folder-new"; keys: "Ctrl Shift N"; onTriggered: backend.newFolder() }
        MenuEntry { text: "Paste"; iconName: "edit-paste"; keys: "Ctrl V"; enabled: backend.canPaste; onTriggered: backend.paste() }
        Line {}
        MenuEntry { text: "Select all"; iconName: "edit-select-all"; keys: "Ctrl A"; onTriggered: backend.selectAll() }
        MenuEntry { text: backend.showHidden ? "Hide hidden files" : "Show hidden files"; iconName: "view-hidden"; keys: "Ctrl H"; onTriggered: backend.toggleHidden() }
        MenuEntry { text: "Open terminal here"; iconName: "utilities-terminal"; keys: "F4"; onTriggered: backend.openTerminal() }
    }
    GlowMenu {
        id: trashMenu
        MenuEntry { text: "Put back"; iconName: "edit-undo"; onTriggered: backend.restoreSelected() }
        Line {}
        MenuEntry { text: "Empty Trash"; iconName: "trash-empty"; danger: true; onTriggered: emptyConfirm.open() }
    }
    GlowMenu {
        id: sortMenu
        MenuEntry { text: "Name"; keys: backend.sortBy === "name" ? "●" : ""; onTriggered: backend.setSort("name") }
        MenuEntry { text: "Newest first"; keys: backend.sortBy === "newest" ? "●" : ""; onTriggered: backend.setSort("newest") }
        MenuEntry { text: "Biggest first"; keys: backend.sortBy === "size" ? "●" : ""; onTriggered: backend.setSort("size") }
        MenuEntry { text: "Kind"; keys: backend.sortBy === "kind" ? "●" : ""; onTriggered: backend.setSort("kind") }
    }
    GlowMenu {
        id: moreMenu
        MenuEntry { text: backend.showHidden ? "Hide hidden files" : "Show hidden files"; iconName: "view-hidden"; keys: "Ctrl H"; onTriggered: backend.toggleHidden() }
        MenuEntry { text: "Type a path"; iconName: "edit-text"; keys: "Ctrl L"; onTriggered: pathBar.edit() }
        MenuEntry { text: "Open terminal here"; iconName: "utilities-terminal"; keys: "F4"; onTriggered: backend.openTerminal() }
        Line {}
        MenuEntry { text: "Open this folder in Glow"; iconName: "org.afterglow.glow"; onTriggered: backend.openInGlow() }
    }

    QQC2.Dialog {
        id: emptyConfirm
        anchors.centerIn: parent
        modal: true
        padding: 22
        background: Rectangle { radius: 14; color: "#1b1230"; border.color: Qt.rgba(1, 1, 1, 0.14) }
        contentItem: ColumnLayout {
            spacing: 16
            Text { text: "Empty the Trash?"; color: "white"; font.pixelSize: 16; font.weight: Font.DemiBold }
            Text { text: "Everything in it is deleted for good. This can't be undone."; color: win.dim; font.pixelSize: 13 }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8
                Btn { text: "Cancel"; onClicked: emptyConfirm.close() }
                Btn { text: "Empty Trash"; primary: true; onClicked: { emptyConfirm.close(); backend.emptyTrash() } }
            }
        }
    }

    // ================================================================ copy progress cards
    Column {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 18
        anchors.bottomMargin: 44
        spacing: 10
        Repeater {
            model: backend.jobs
            delegate: Rectangle {
                required property var modelData
                width: 340
                height: jobCol.implicitHeight + 28
                radius: 14
                color: "#1b1230"
                border.color: Qt.rgba(1, 1, 1, 0.16)
                ColumnLayout {
                    id: jobCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 10
                    RowLayout {
                        spacing: 10
                        Ico { name: "edit-copy"; size: 18 }
                        Text { Layout.fillWidth: true; text: modelData.title; color: win.textColor; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideMiddle }
                        Btn { implicitHeight: 28; iconName: "dialog-cancel"; iconSize: 12; tip: "Stop"; onClicked: backend.cancelJob(modelData.id) }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 6
                        radius: 3
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Rectangle {
                            width: parent.width * modelData.progress
                            height: 6
                            radius: 3
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: win.magenta }
                                GradientStop { position: 1; color: win.ember }
                            }
                            Behavior on width { NumberAnimation { duration: 180 } }
                        }
                    }
                    RowLayout {
                        Text { Layout.fillWidth: true; text: modelData.detail; color: win.dim; font.pixelSize: 11 }
                        Text { text: modelData.left; color: win.dim; font.pixelSize: 11 }
                    }
                }
            }
        }
    }

    // ================================================================ toast
    Rectangle {
        id: toast
        property bool ok: true
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 46
        width: Math.min(toastText.implicitWidth + 36, win.width - 80)
        height: 38
        radius: 19
        color: "#1b1230"
        border.color: ok ? Qt.rgba(0.976, 0.451, 0.086, 0.45) : Qt.rgba(0.988, 0.647, 0.647, 0.6)
        opacity: 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        function show(text, isOk) { toastText.text = text; ok = isOk; opacity = 1; hide.restart() }
        Text { id: toastText; anchors.centerIn: parent; width: parent.width - 36; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; color: toast.ok ? win.textColor : "#fecaca"; font.pixelSize: 13 }
        Timer { id: hide; interval: 3200; onTriggered: toast.opacity = 0 }
    }
}
