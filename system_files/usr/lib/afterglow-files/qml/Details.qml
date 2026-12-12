import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

// The details panel: a big preview, the facts, and quick actions for what's selected.
Item {
    id: d
    readonly property var cur: backend.current

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 14
        visible: !!d.cur.name

        Thumb {
            Layout.fillWidth: true
            Layout.preferredHeight: 150
            radius: 12
            item: d.cur.many ? { icon: "edit-select-all", dir: false } : d.cur
            iconSize: 64
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Text { Layout.fillWidth: true; text: d.cur.name || ""; color: win.textColor; font.pixelSize: 14; font.weight: Font.DemiBold; wrapMode: Text.WrapAnywhere; maximumLineCount: 3; elide: Text.ElideRight }
            Text { text: d.cur.kind || ""; color: win.dim; font.pixelSize: 12; visible: text !== "" }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 12
            rowSpacing: 8
            Repeater {
                model: (d.cur.rows || []).filter(r => r[0] !== "Kind")
                delegate: Text {
                    required property var modelData
                    required property int index
                    text: modelData[0]
                    color: win.faint
                    font.pixelSize: 12
                    Layout.row: index
                    Layout.column: 0
                }
            }
            Repeater {
                model: (d.cur.rows || []).filter(r => r[0] !== "Kind")
                delegate: Text {
                    required property var modelData
                    required property int index
                    text: modelData[1]
                    color: win.textColor
                    font.pixelSize: 12
                    Layout.row: index
                    Layout.column: 1
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideMiddle
                }
            }
        }
        Item { Layout.fillHeight: true }
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 8
            visible: backend.viewKind === "folder"
            Btn { Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Open"; onClicked: backend.openSelected() }
            Btn { Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Rename"; enabled: !d.cur.many && !backend.search; onClicked: win.startRename() }
            Btn { Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Copy"; onClicked: backend.copy() }
            Btn { Layout.fillWidth: true; Layout.preferredWidth: 1; text: "Move to Trash"; onClicked: backend.trashSelected() }
        }
        Btn { Layout.fillWidth: true; visible: backend.viewKind === "trash"; text: "Put back"; onClicked: backend.restoreSelected() }
    }

    // Nothing selected: what this place is.
    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - 36
        visible: !d.cur.name
        spacing: 8
        Ico { Layout.alignment: Qt.AlignHCenter; name: "folder-open"; size: 40; opacity: 0.5 }
        Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: "Select something to see its details"; color: win.faint; font.pixelSize: 12 }
    }
}
