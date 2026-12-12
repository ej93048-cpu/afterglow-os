import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

// The folder's contents, as big tiles (grid) or rows (list). Selection lives in the
// backend; this only reports clicks and keys.
FocusScope {
    id: view
    signal itemMenu(var item)
    signal emptyMenu()
    property bool grid: backend.view === "grid"
    readonly property int columns: grid ? Math.max(1, Math.floor(gridView.width / 150)) : 1

    function clickItem(item, mouse) {
        view.forceActiveFocus()
        if (mouse.button === Qt.RightButton) {
            backend.select(item.path, "keep")
            itemMenu(item)
        } else if (mouse.modifiers & Qt.ControlModifier) backend.select(item.path, "toggle")
        else if (mouse.modifiers & Qt.ShiftModifier) backend.select(item.path, "range")
        else backend.select(item.path, "only")
    }

    Keys.onPressed: (e) => {
        if (win.renaming) return
        let step = 0
        if (e.key === Qt.Key_Up) step = -columns
        else if (e.key === Qt.Key_Down) step = columns
        else if (grid && e.key === Qt.Key_Left) step = -1
        else if (grid && e.key === Qt.Key_Right) step = 1
        if (step !== 0) {
            backend.moveCursor(step)
            e.accepted = true
        } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
            if (backend.viewKind !== "trash") backend.openSelected()
            e.accepted = true
        } else if (e.key === Qt.Key_Backspace) {
            backend.up(); e.accepted = true
        } else if (e.key === Qt.Key_Escape) {
            backend.clearSelection(); e.accepted = true
        }
    }

    // Keep the cursor's item in sight.
    Connections {
        target: backend
        function onChanged() {
            const i = backend.cursorIndex
            if (i >= 0) (grid ? gridView : listView).positionViewAtIndex(i, ListView.Contain)
        }
    }

    // ---- empty folder / error
    ColumnLayout {
        anchors.centerIn: parent
        visible: backend.entries.length === 0
        spacing: 10
        Ico { Layout.alignment: Qt.AlignHCenter; name: backend.error ? "dialog-warning" : backend.search ? "edit-find" : backend.viewKind === "trash" ? "user-trash" : "folder-open"; size: 48; opacity: 0.6 }
        Text {
            Layout.alignment: Qt.AlignHCenter
            color: win.dim
            font.pixelSize: 13
            text: backend.error ? backend.error
                : backend.search ? "Nothing here matches “" + backend.search + "”"
                : backend.viewKind === "trash" ? "The Trash is empty" : "This folder is empty"
        }
    }

    // Clicks on empty space clear the selection; right-click there is the folder's menu.
    function emptyPress(m) {
        view.forceActiveFocus()
        if (!(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) backend.clearSelection()
        if (m.button === Qt.RightButton) view.emptyMenu()
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: (m) => view.emptyPress(m)
    }

    // ---- grid
    GridView {
        id: gridView
        anchors.fill: parent
        visible: view.grid
        clip: true
        model: view.grid ? backend.entries : []
        cellWidth: Math.floor(width / view.columns)
        cellHeight: 172
        boundsBehavior: Flickable.StopAtBounds
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        MouseArea {
            parent: gridView.contentItem
            z: -1
            width: gridView.width
            height: Math.max(gridView.height, gridView.contentHeight)
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: (m) => view.emptyPress(m)
        }
        delegate: Item {
            required property var modelData
            width: gridView.cellWidth
            height: gridView.cellHeight
            Rectangle {
                id: tile
                anchors.fill: parent
                anchors.margins: 5
                radius: 12
                color: modelData.selected ? Qt.rgba(0.976, 0.451, 0.086, 0.10) : hover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
                border.width: 1
                border.color: modelData.selected ? Qt.rgba(0.976, 0.451, 0.086, 0.55) : "transparent"
                opacity: modelData.hidden ? 0.6 : 1
                HoverHandler { id: hover }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6
                    Thumb {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 96
                        item: modelData
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: win.renaming !== modelData.path
                        text: modelData.name
                        color: win.textColor
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        elide: Text.ElideMiddle
                        horizontalAlignment: Text.AlignLeft
                    }
                    Loader {
                        Layout.fillWidth: true
                        active: win.renaming === modelData.path
                        visible: active
                        sourceComponent: RenameField { path: modelData.path; original: modelData.name; onFinished: win.stopRename() }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.dir ? modelData.dateText : modelData.sizeText
                        color: win.faint
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: win.renaming !== modelData.path
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (m) => view.clickItem(modelData, m)
                    onDoubleClicked: (m) => { if (m.button === Qt.LeftButton && backend.viewKind !== "trash") backend.open(modelData.path) }
                }
            }
        }
    }

    // ---- list
    ColumnLayout {
        anchors.fill: parent
        visible: !view.grid
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 12; Layout.rightMargin: 12
            Layout.preferredHeight: 34
            spacing: 16
            Repeater {
                model: [["Name", "name", -1], ["Size", "size", 100], ["Modified", "newest", 150], ["Kind", "kind", 130]]
                delegate: Text {
                    required property var modelData
                    Layout.fillWidth: modelData[2] < 0
                    Layout.preferredWidth: modelData[2] < 0 ? -1 : modelData[2]
                    text: modelData[0] + (backend.sortBy === modelData[1] ? (modelData[1] === "name" || modelData[1] === "kind" ? "  ↑" : "  ↓") : "")
                    color: backend.sortBy === modelData[1] ? "#fdba74" : win.faint
                    font.pixelSize: 10
                    font.letterSpacing: 1.6
                    font.weight: Font.Medium
                    font.capitalization: Font.AllUppercase
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.setSort(modelData[1]) }
                }
            }
        }
        Rectangle { Layout.fillWidth: true; height: 1; color: win.line }
        ListView {
            id: listView
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: view.grid ? [] : backend.entries
            boundsBehavior: Flickable.StopAtBounds
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            MouseArea {
                parent: listView.contentItem
                z: -1
                width: listView.width
                height: Math.max(listView.height, listView.contentHeight)
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: (m) => view.emptyPress(m)
            }
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: listView.width
                height: 40
                radius: 8
                opacity: modelData.hidden ? 0.6 : 1
                color: modelData.selected ? Qt.rgba(0.976, 0.451, 0.086, 0.14)
                     : rowHover.hovered ? Qt.rgba(1, 1, 1, 0.05)
                     : index % 2 ? Qt.rgba(1, 1, 1, 0.02) : "transparent"
                HoverHandler { id: rowHover }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12; anchors.rightMargin: 12
                    spacing: 16
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Ico { name: modelData.icon; size: 18 }
                        Text {
                            Layout.fillWidth: true
                            visible: win.renaming !== modelData.path
                            text: modelData.name
                            color: win.textColor
                            font.pixelSize: 13
                            elide: Text.ElideMiddle
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: win.renaming === modelData.path
                            visible: active
                            sourceComponent: RenameField { path: modelData.path; original: modelData.name; onFinished: win.stopRename() }
                        }
                    }
                    Text { Layout.preferredWidth: 100; text: modelData.sizeText || "—"; color: win.dim; font.family: "Geist Mono"; font.pixelSize: 12 }
                    Text { Layout.preferredWidth: 150; text: modelData.dateText; color: win.dim; font.pixelSize: 12; elide: Text.ElideRight }
                    Text { Layout.preferredWidth: 130; text: modelData.kind; color: win.dim; font.pixelSize: 12; elide: Text.ElideRight }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: win.renaming !== modelData.path
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (m) => view.clickItem(modelData, m)
                    onDoubleClicked: (m) => { if (m.button === Qt.LeftButton && backend.viewKind !== "trash") backend.open(modelData.path) }
                }
            }
        }
    }
}
