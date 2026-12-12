import QtQuick
import QtQuick.Controls as QQC2

// Typing a new name in place (F2, or a new folder). Enter saves, Esc cancels.
QQC2.TextField {
    id: f
    property string path: ""
    property string original: ""
    signal finished()
    text: original
    font.pixelSize: 12
    color: win.textColor
    selectionColor: win.ember
    selectedTextColor: "#1a0b02"
    leftPadding: 6; rightPadding: 6; topPadding: 4; bottomPadding: 4
    background: Rectangle { radius: 6; color: "#1b1230"; border.color: win.ember; border.width: 1 }

    Component.onCompleted: {
        forceActiveFocus()
        const dot = original.lastIndexOf(".")
        if (dot > 0 && !original.startsWith(".")) select(0, dot); else selectAll()
    }
    function save() {
        const err = text === original ? "" : backend.rename(path, text)
        if (err) { win.say(err, false); forceActiveFocus(); return }
        finished()
    }
    Keys.onReturnPressed: save()
    Keys.onEnterPressed: save()
    Keys.onEscapePressed: finished()
    onActiveFocusChanged: if (!activeFocus && win.renaming === path) save()
}
