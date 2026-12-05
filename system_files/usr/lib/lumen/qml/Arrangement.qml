import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// A picture of the screens that are on, laid out as they are. Click one to pick it,
// drag one to move it: it snaps to the side of the nearest other screen.
Rectangle {
    id: root
    property var page                     // DisplayPage: geometry and edits live there
    readonly property var shown: page.enabledScreens()
    Layout.fillWidth: true
    implicitHeight: Kirigami.Units.gridUnit * 13
    radius: 18
    color: Qt.rgba(0, 0, 0, 0.18)
    border.color: Qt.rgba(0.545, 0.361, 0.965, 0.22)

    // Fit the bounding box of all screens into the card.
    readonly property real margin: Kirigami.Units.gridUnit * 1.5
    readonly property var box: {
        var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9
        for (var i = 0; i < shown.length; i++) {
            var g = page.geo(shown[i])
            minX = Math.min(minX, g.x); minY = Math.min(minY, g.y)
            maxX = Math.max(maxX, g.x + g.w); maxY = Math.max(maxY, g.y + g.h)
        }
        if (shown.length === 0) return { x: 0, y: 0, w: 1, h: 1 }
        return { x: minX, y: minY, w: maxX - minX, h: maxY - minY }
    }
    readonly property real factor: Math.min((width - 2 * margin) / box.w, (height - 2 * margin) / box.h)
    readonly property real ox: (width - box.w * factor) / 2
    readonly property real oy: (height - box.h * factor) / 2

    Repeater {
        model: root.shown
        delegate: Rectangle {
            id: scr
            required property var modelData
            required property int index
            readonly property var g: root.page.geo(modelData)
            readonly property bool selected: root.page.selected === modelData.name
            x: root.ox + (g.x - root.box.x) * root.factor
            y: root.oy + (g.y - root.box.y) * root.factor
            width: g.w * root.factor - 4
            height: g.h * root.factor - 4
            radius: 10
            z: drag.drag.active ? 10 : (selected ? 2 : 1)
            border.width: selected ? 2 : 1
            border.color: selected ? "#c4b5fd" : Qt.rgba(1, 1, 1, 0.25)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: scr.selected ? Qt.rgba(0.545, 0.361, 0.965, 0.55) : Qt.rgba(1, 1, 1, 0.07) }
                GradientStop { position: 1; color: scr.selected ? Qt.rgba(0.851, 0.275, 0.937, 0.45) : Qt.rgba(1, 1, 1, 0.04) }
            }

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.smallSpacing * 2
                spacing: 0
                QQC2.Label {
                    text: scr.index + 1
                    font.pixelSize: Math.min(scr.height * 0.32, Kirigami.Units.gridUnit * 2.2)
                    font.weight: Font.Bold
                    color: "white"
                    Layout.alignment: Qt.AlignHCenter
                }
                QQC2.Label {
                    text: scr.modelData.label
                    color: "white"
                    visible: scr.height > Kirigami.Units.gridUnit * 3.5
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: root.page.modeText(scr.modelData)
                    color: "white"
                    opacity: 0.75
                    font: Kirigami.Theme.smallFont
                    visible: scr.height > Kirigami.Units.gridUnit * 4.5
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    Layout.fillWidth: true
                }
            }
            Rectangle {
                visible: !!scr.modelData.primary && root.shown.length > 1
                anchors { top: parent.top; right: parent.right; margins: 6 }
                width: star.implicitWidth + 10; height: star.implicitHeight + 4; radius: height / 2
                color: Qt.rgba(0, 0, 0, 0.35)
                QQC2.Label { id: star; anchors.centerIn: parent; text: "Main"; color: "white"; font: Kirigami.Theme.smallFont }
            }

            MouseArea {
                id: drag
                anchors.fill: parent
                cursorShape: root.shown.length > 1 ? (drag.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
                drag.target: root.shown.length > 1 ? scr : null
                drag.threshold: 6
                onPressed: root.page.selected = scr.modelData.name
                onReleased: {
                    if (!drag.drag.active && scr.x === root.ox + (scr.g.x - root.box.x) * root.factor) return
                    var lx = (scr.x - root.ox) / root.factor + root.box.x
                    var ly = (scr.y - root.oy) / root.factor + root.box.y
                    root.page.dropScreen(scr.modelData.name, lx, ly)
                    // put the bindings back (the drop changed the edits they read)
                    scr.x = Qt.binding(function () { return root.ox + (scr.g.x - root.box.x) * root.factor })
                    scr.y = Qt.binding(function () { return root.oy + (scr.g.y - root.box.y) * root.factor })
                }
            }
        }
    }

    QQC2.Label {
        anchors { bottom: parent.bottom; left: parent.left; margins: Kirigami.Units.largeSpacing }
        visible: root.shown.length > 1
        text: "Drag screens to match where they sit on your desk"
        opacity: 0.55
        font: Kirigami.Theme.smallFont
    }
}
