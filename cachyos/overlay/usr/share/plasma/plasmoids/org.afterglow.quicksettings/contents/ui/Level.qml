// An icon, a slider and its percentage. `moved` fires while dragging, a few times a second.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PC3
import org.kde.kirigami as Kirigami

RowLayout {
    id: level
    property string icon
    property string name
    property string actionName: name
    property real value: 0
    property real from: 0
    property color tint: "#7fb2d9"
    signal moved(int value)
    signal iconClicked()

    Layout.fillWidth: true
    spacing: Kirigami.Units.largeSpacing
    PC3.ToolButton {
        icon.name: level.icon
        Accessible.name: level.actionName
        onClicked: level.iconClicked()
    }
    PC3.Slider {
        id: slider
        Layout.fillWidth: true
        Accessible.name: level.name
        from: level.from; to: 100; stepSize: 1
        onMoved: { if (!wait.running) wait.start(); }
        // The real value, except while the slider is being dragged or has just been let go.
        Binding on value { when: !slider.pressed && !settle.running; value: level.value; restoreMode: Binding.RestoreNone }
        onPressedChanged: if (!pressed) settle.restart()
        Timer { id: wait; interval: 80; onTriggered: level.moved(Math.round(slider.value)) }
        Timer { id: settle; interval: 1500 }
        background: Rectangle {
            x: slider.leftPadding
            y: slider.topPadding + (slider.availableHeight - height) / 2
            width: slider.availableWidth
            height: 5
            implicitHeight: 5
            radius: 3
            color: Qt.rgba(1, 1, 1, 0.14)
            Rectangle { width: slider.visualPosition * parent.width; height: 5; radius: 3; color: level.tint }
        }
        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + (slider.availableHeight - height) / 2
            implicitWidth: 16
            implicitHeight: 16
            radius: 8
            color: "white"
            border.width: slider.activeFocus ? 3 : 0
            border.color: level.tint
        }
    }
    PC3.Label {
        text: Math.round(slider.value) + "%"
        Layout.minimumWidth: Kirigami.Units.gridUnit * 2.2
        horizontalAlignment: Text.AlignRight
        opacity: 0.75
    }
}
