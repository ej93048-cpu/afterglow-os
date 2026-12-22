/* Shown while it installs: one still picture, with a line that changes every 20 seconds. */
import QtQuick 2.15

Item {
    id: show
    property int page: 0
    readonly property var pages: [
        ["Installing Halflight OS", "The newest packages are being downloaded, so the time this takes depends on your internet speed."],
        ["Go back when an update goes wrong", "Halflight Updates saves a restore point before every system update. You can also pick one in the boot menu."],
        ["Coming from Afterglow?", "Plug in your backup drive after you sign in. Welcome offers to put your files, game saves and settings back."],
        ["Steam is ready to go", "Sign in once and your library is in the Start menu. Epic, GOG and Amazon games open in Heroic."]
    ]
    function onActivate() { page = 0; timer.start() }
    function onLeave() { timer.stop() }

    Image {
        anchors.fill: parent
        source: "file:/usr/local/share/halflight/wallpaper.jpg"
        sourceSize.width: 1600
        fillMode: Image.PreserveAspectCrop
    }
    Column {
        x: 48; y: 48; width: parent.width - 96; spacing: 12
        Text {
            width: parent.width; wrapMode: Text.WordWrap
            text: show.pages[show.page][0]; color: "#ffffff"
            font.pixelSize: 30; font.weight: Font.DemiBold
        }
        Text {
            width: Math.min(parent.width, 560); wrapMode: Text.WordWrap
            text: show.pages[show.page][1]; color: "#e6eaee"
            font.pixelSize: 16; lineHeight: 1.35
        }
    }
    Timer { id: timer; interval: 20000; repeat: true; onTriggered: show.page = (show.page + 1) % show.pages.length }
}
