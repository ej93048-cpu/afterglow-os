import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Kirigami.FormLayout {
    id: root
    twinFormLayouts: parentLayout
    property alias formLayout: root
    property alias cfg_Animate: animate.checked
    property alias cfg_FollowTime: followTime.checked

    QQC2.CheckBox {
        id: animate
        Kirigami.FormData.label: "Glow:"
        text: "Breathe slowly"
    }
    QQC2.CheckBox {
        id: followTime
        Kirigami.FormData.label: "Time of day:"
        text: "Brighter by day, warm at sunrise and sunset, deeper at night"
    }
}
