import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Kirigami.FormLayout {
    id: root
    twinFormLayouts: parentLayout
    property alias formLayout: root
    property string cfg_Scene
    property alias cfg_Animate: animate.checked
    property alias cfg_Sparks: sparks.checked
    property alias cfg_FollowTime: followTime.checked

    readonly property var scenes: [
        { id: "Afterglow", name: "Afterglow Neon" },
        { id: "Afterglow-Aurora", name: "Aurora" },
        { id: "Afterglow-Embers", name: "Embers" },
        { id: "Afterglow-Horizon", name: "Horizon" },
        { id: "Afterglow-Nebula", name: "Nebula" },
        { id: "Afterglow-Prism", name: "Prism" },
        { id: "Afterglow-Ripple", name: "Ripple" }
    ]

    QQC2.ComboBox {
        id: scene
        Kirigami.FormData.label: "Scene:"
        model: root.scenes
        textRole: "name"
        valueRole: "id"
        Component.onCompleted: currentIndex = Math.max(0, indexOfValue(root.cfg_Scene || "Afterglow"))
        onActivated: root.cfg_Scene = currentValue
    }
    QQC2.CheckBox {
        id: animate
        Kirigami.FormData.label: "Glow:"
        text: "Breathe and drift"
    }
    QQC2.CheckBox {
        id: sparks
        Kirigami.FormData.label: "Sparks:"
        text: "Embers rise across the screen"
    }
    QQC2.CheckBox {
        id: followTime
        Kirigami.FormData.label: "Time of day:"
        text: "Brighter by day, warm at sunrise and sunset, deeper at night"
    }
}
