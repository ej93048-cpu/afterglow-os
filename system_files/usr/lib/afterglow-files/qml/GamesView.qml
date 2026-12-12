import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

// Games: every installed game from Steam, Heroic and Lutris, with its size, what it runs
// on and its shader cache. Clicking a game opens its install folder.
ColumnLayout {
    id: gv
    spacing: 16
    property string filter: "All"
    readonly property var shown: backend.games.filter(g => filter === "All" || g.source === filter)

    function art(name) {
        // A steady colour pair per game when Steam has no picture for it.
        const pairs = [["#312e81", "#7e22ce"], ["#0f172a", "#1d4ed8"], ["#4a044e", "#be185d"], ["#134e4a", "#0d9488"],
                       ["#7c2d12", "#ea580c"], ["#1e1b4b", "#6d28d9"], ["#3f3f46", "#a21caf"]]
        let h = 0
        for (let i = 0; i < name.length; i++) h = (h * 31 + name.charCodeAt(i)) % 9973
        return pairs[h % pairs.length]
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 4
        Repeater {
            model: ["All", "Steam", "Heroic", "Lutris"]
            delegate: Btn {
                required property string modelData
                text: modelData
                active: gv.filter === modelData
                implicitHeight: 30
                onClicked: gv.filter = modelData
            }
        }
        Item { Layout.fillWidth: true }
        QQC2.BusyIndicator { running: backend.gamesBusy; visible: running; implicitWidth: 24; implicitHeight: 24 }
        Btn { iconName: "view-refresh"; tip: "Look again"; onClicked: backend.loadGames() }
    }

    // Space banner (Afterglow Storage does the cleaning).
    Rectangle {
        Layout.fillWidth: true
        visible: backend.cacheTotal !== ""
        implicitHeight: 64
        radius: 12
        color: Qt.rgba(0.976, 0.451, 0.086, 0.08)
        border.color: Qt.rgba(0.976, 0.451, 0.086, 0.3)
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16; anchors.rightMargin: 12
            spacing: 14
            Ico { name: "edit-clear-all"; size: 22 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: "Shader caches use " + backend.cacheTotal; color: win.textColor; font.pixelSize: 13; font.weight: Font.Medium }
                Text { Layout.fillWidth: true; text: "Afterglow Storage can clear old caches and leftover Proton files. Your saves are never touched."; color: win.dim; font.pixelSize: 12; elide: Text.ElideRight }
            }
            Btn { text: "Free up space"; primary: true; onClicked: backend.launch("afterglow-storage") }
        }
    }

    Text {
        visible: !backend.gamesBusy && backend.games.length === 0
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: 40
        text: "No installed games found in Steam, Heroic or Lutris"
        color: win.dim
        font.pixelSize: 13
    }

    GridView {
        id: grid
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: gv.shown
        readonly property int cols: Math.max(1, Math.floor(width / 220))
        cellWidth: Math.floor(width / cols)
        cellHeight: 200
        boundsBehavior: Flickable.StopAtBounds
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        delegate: Item {
            required property var modelData
            width: grid.cellWidth
            height: grid.cellHeight
            Rectangle {
                anchors.fill: parent
                anchors.margins: 7
                radius: 12
                clip: true
                color: Qt.rgba(1, 1, 1, cardHover.hovered ? 0.07 : 0.04)
                border.color: cardHover.hovered ? Qt.rgba(0.976, 0.451, 0.086, 0.5) : Qt.rgba(0.769, 0.710, 0.992, 0.08)
                opacity: modelData.exists ? 1 : 0.55
                HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 100
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: gv.art(modelData.name)[0] }
                            GradientStop { position: 1; color: gv.art(modelData.name)[1] }
                        }
                        Image {
                            anchors.fill: parent
                            visible: modelData.art !== ""
                            source: modelData.art ? "file://" + modelData.art : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 460
                        }
                        Rectangle {
                            x: 8; y: 8
                            radius: 99
                            color: Qt.rgba(0, 0, 0, 0.5)
                            width: src.implicitWidth + 14
                            height: src.implicitHeight + 4
                            Text { id: src; anchors.centerIn: parent; text: modelData.source; color: "#e5e7eb"; font.pixelSize: 10 }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.margins: 12
                        spacing: 5
                        Text { Layout.fillWidth: true; text: modelData.name; color: win.textColor; font.pixelSize: 13; font.weight: Font.Medium; elide: Text.ElideRight }
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: modelData.sizeText || "—"; color: win.dim; font.pixelSize: 11 }
                            Item { Layout.fillWidth: true }
                            Text { text: modelData.runner; color: win.dim; font.pixelSize: 11 }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: !modelData.exists ? "Folder not found" : modelData.cacheText || " "
                            color: modelData.exists ? win.faint : "#fdba74"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: modelData.exists
                    onClicked: backend.go(modelData.path)
                }
            }
        }
    }
}
