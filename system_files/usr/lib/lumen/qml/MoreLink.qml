import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// "More options" at the foot of a page: the KDE module behind it, in its own window,
// for the rarely used corners we don't draw ourselves.
QQC2.Button {
    property string kcm
    property string label: "More options"
    Layout.topMargin: Kirigami.Units.largeSpacing
    flat: true
    text: label
    icon.name: "window-new-symbolic"
    onClicked: backend.openKcm(kcm)
    QQC2.ToolTip.text: "Opens in its own window"
    QQC2.ToolTip.visible: hovered
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
}
