import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

// This PC: every drive with how full it is, plus Afterglow Backup and Storage.
QQC2.ScrollView {
    id: pc
    clip: true
    contentWidth: availableWidth

    ColumnLayout {
        width: pc.availableWidth
        spacing: 14

        GridLayout {
            Layout.fillWidth: true
            columns: pc.availableWidth > 760 ? 2 : 1
            columnSpacing: 14
            rowSpacing: 14
            Repeater {
                model: backend.drives
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool low: modelData.used > 0.85
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    implicitHeight: col.implicitHeight + 36
                    radius: 14
                    color: Qt.rgba(1, 1, 1, driveHover.hovered ? 0.06 : 0.04)
                    border.color: low ? Qt.rgba(0.976, 0.451, 0.086, 0.35) : Qt.rgba(0.769, 0.710, 0.992, 0.08)
                    HoverHandler { id: driveHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: backend.go(modelData.path) }
                    ColumnLayout {
                        id: col
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: 18
                        spacing: 14
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Rectangle {
                                implicitWidth: 40; implicitHeight: 40; radius: 10
                                color: Qt.rgba(0.545, 0.361, 0.965, 0.16)
                                Ico { anchors.centerIn: parent; name: modelData.removable ? "drive-removable-media" : "drive-harddisk"; size: 22 }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Text { text: modelData.name; color: win.textColor; font.pixelSize: 15; font.weight: Font.DemiBold }
                                Text { text: modelData.path; color: win.dim; font.pixelSize: 12; font.family: "Geist Mono" }
                            }
                            ColumnLayout {
                                spacing: 0
                                Text { Layout.alignment: Qt.AlignRight; text: modelData.freeText.replace(" free", ""); color: low ? "#fdba74" : win.textColor; font.pixelSize: 18; font.weight: Font.DemiBold }
                                Text { Layout.alignment: Qt.AlignRight; text: "free of " + modelData.totalText; color: win.faint; font.pixelSize: 11 }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 10
                            radius: 5
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Rectangle {
                                width: parent.width * modelData.used
                                height: parent.height
                                radius: 5
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: low ? win.magenta : win.violet }
                                    GradientStop { position: 1; color: low ? win.ember : win.magenta }
                                }
                            }
                        }
                        RowLayout {
                            visible: low
                            Text { Layout.fillWidth: true; text: "Running low on space."; color: "#fdba74"; font.pixelSize: 12 }
                            Btn { text: "Free up space"; onClicked: backend.launch("afterglow-storage") }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 72
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.04)
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18; anchors.rightMargin: 14
                spacing: 14
                Ico { name: "afterglow-backup"; size: 24 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text { text: "Afterglow Backup"; color: win.textColor; font.pixelSize: 13; font.weight: Font.Medium }
                    Text { text: "Copies your files, game saves and settings to another drive or a server"; color: win.dim; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                }
                Btn { text: "Open Backup"; onClicked: backend.launch("afterglow-backup") }
            }
        }
        Text {
            Layout.fillWidth: true
            text: "Plug in a USB drive and it appears here and in the sidebar."
            color: win.faint
            font.pixelSize: 12
        }
    }
}
