import QtQuick

// A theme icon (Papirus in Afterglow) by its freedesktop name, at a fixed size.
Item {
    id: ico
    property string name: "folder"
    property int size: 16
    implicitWidth: size
    implicitHeight: size
    Image {
        anchors.fill: parent
        source: ico.name ? "image://icon/" + encodeURIComponent(ico.name) : ""
        sourceSize.width: ico.size * 2
        sourceSize.height: ico.size * 2
        smooth: true
        fillMode: Image.PreserveAspectFit
    }
}
