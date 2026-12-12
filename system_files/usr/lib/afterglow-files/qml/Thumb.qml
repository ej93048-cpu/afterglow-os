import QtQuick

// A file's picture: its thumbnail when it has one, else its icon on a soft tile.
Rectangle {
    id: t
    property var item: ({})
    property int iconSize: 40
    radius: 9
    clip: true
    color: item.dir ? Qt.rgba(0.545, 0.361, 0.965, 0.14) : Qt.rgba(1, 1, 1, 0.05)

    Image {
        id: pic
        anchors.fill: parent
        visible: status === Image.Ready && implicitWidth > 1
        asynchronous: true
        cache: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 256
        sourceSize.height: 256
        source: t.item.thumb ? "image://thumb/" + t.item.url : ""
    }
    Ico {
        anchors.centerIn: parent
        visible: !pic.visible
        name: t.item.icon || "application-octet-stream"
        size: t.iconSize
    }
    Rectangle {
        visible: !!t.item.ext && t.width > 80
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 6
        radius: 4
        color: Qt.rgba(0, 0, 0, 0.55)
        width: extText.implicitWidth + 10
        height: extText.implicitHeight + 4
        Text {
            id: extText
            anchors.centerIn: parent
            text: (t.item.ext || "").toUpperCase()
            font.family: "Geist Mono"
            font.pixelSize: 9
            color: "#d8d4e8"
        }
    }
}
