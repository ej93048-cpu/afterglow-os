/* The steps down the left side, on a strip of the Dusk sky. */
import io.calamares.ui 1.0
import io.calamares.core 1.0
import QtQuick 2.15

Rectangle {
    id: bar
    width: 230
    height: parent ? parent.height : 700
    color: Branding.styleString(Branding.SidebarBackground)

    Image {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 210
        source: "file:/usr/local/share/halflight/horizon.png"
        fillMode: Image.PreserveAspectCrop
    }

    Row {
        id: brand
        x: 22; y: 26; spacing: 12
        Image {
            width: 34; height: 34
            source: "file:/" + Branding.imagePath(Branding.ProductLogo)
            sourceSize.width: 68; sourceSize.height: 68
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            Text { text: "Halflight OS"; color: "#e8e8ec"; font.pixelSize: 17; font.weight: Font.DemiBold }
            Text { text: Branding.string(Branding.Version); color: "#a6a8b3"; font.pixelSize: 12 }
        }
    }

    Column {
        anchors { top: brand.bottom; topMargin: 30; left: parent.left; right: parent.right; leftMargin: 12; rightMargin: 12 }
        spacing: 2
        Repeater {
            model: ViewManager
            Rectangle {
                readonly property bool current: index === ViewManager.currentStepIndex
                width: parent.width; height: 38; radius: 7
                color: current ? Branding.styleString(Branding.SidebarBackgroundCurrent) : "transparent"
                Rectangle {
                    visible: parent.current
                    x: 0; width: 3; height: 18; radius: 1.5; color: "#a898dc"
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    text: display
                    elide: Text.ElideRight
                    color: Branding.styleString(parent.current ? Branding.SidebarTextCurrent : Branding.SidebarText)
                    font.pixelSize: 14
                    font.weight: parent.current ? Font.Medium : Font.Normal
                }
            }
        }
    }
}
