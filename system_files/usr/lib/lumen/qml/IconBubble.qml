import QtQuick
import org.kde.kirigami as Kirigami

// A white symbolic icon on the violet-to-magenta Afterglow gradient.
Rectangle {
    id: root
    property string name
    property real size: Kirigami.Units.gridUnit * 2.4
    property bool muted: false
    implicitWidth: size
    implicitHeight: size
    radius: size * 0.3
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: root.muted ? "#3b3550" : "#8b5cf6" }
        GradientStop { position: 1; color: root.muted ? "#4a3d5c" : "#d946ef" }
    }
    Kirigami.Icon {
        anchors.centerIn: parent
        width: root.size * 0.55
        height: width
        source: root.name
        isMask: true
        color: "white"
    }
}
