import QtQuick
import QtQuick.Controls as QQC2
import QtCore
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Wallpaper (living or still), accent colour, Night Light, animation speed and clicks.
Kirigami.ScrollablePage {
    id: page
    title: "Appearance"
    padding: Kirigami.Units.largeSpacing * 3
    readonly property var look: backend.look
    readonly property var wall: look.wallpaper || ({ plugin: "", scene: "", image: "" })
    readonly property bool living: wall.plugin === "org.afterglow.living"
    readonly property var nl: backend.status.nightlight || ({ available: false, on: false })
    // Animation speed: KDE's duration factor, shown as a speed (left slow, right instant).
    readonly property var speeds: [4, 2, 1, 0.75, 0.5, 0.25, 0]
    function speedIndex(f) {
        var best = 0
        for (var i = 0; i < speeds.length; i++)
            if (Math.abs(speeds[i] - f) < Math.abs(speeds[best] - f)) best = i
        return best
    }
    Component.onCompleted: { backend.refreshAppearance(); backend.refreshStatus() }

    FileDialog {
        id: picker
        title: "Choose a picture"
        nameFilters: ["Pictures (*.png *.jpg *.jpeg *.webp *.avif *.jxl)"]
        currentFolder: "file://" + StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        onAccepted: backend.setWallpaperImage(selectedFile.toString())
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader { title: "Appearance"; subtitle: "Wallpaper, accent colour, animations and Night Light"; icon: "draw-brush" }

        // ---- wallpaper
        RowLayout {
            Kirigami.Heading { text: "Wallpaper"; level: 4; Layout.fillWidth: true }
            QQC2.Button { text: "Your own picture…"; icon.name: "document-open-symbolic"; flat: true; onClicked: picker.open() }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(2, Math.min(4, Math.floor(page.width / (Kirigami.Units.gridUnit * 12))))
            uniformCellWidths: true
            rowSpacing: Kirigami.Units.largeSpacing
            columnSpacing: rowSpacing
            Repeater {
                model: backend.wallpapers
                delegate: QQC2.AbstractButton {
                    id: thumb
                    required property var modelData
                    readonly property bool chosen: modelData.scene ? page.wall.scene === modelData.scene && page.wall.plugin !== "org.kde.image"
                                                                   : page.wall.image.indexOf(modelData.path) >= 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: width * 9 / 16 + Kirigami.Units.gridUnit * 1.6
                    hoverEnabled: true
                    Accessible.name: modelData.name
                    onClicked: modelData.scene ? backend.setScene(modelData.scene, page.living || page.wall.plugin === "")
                                               : backend.setWallpaperImage(modelData.path)
                    contentItem: ColumnLayout {
                        spacing: Kirigami.Units.smallSpacing
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: width * 9 / 16
                            radius: 12
                            color: "#0b0b12"
                            border.width: thumb.chosen ? 2 : (thumb.hovered || thumb.visualFocus ? 1 : 0)
                            border.color: thumb.chosen ? "#fb923c" : "#8b5cf6"
                            Image {
                                anchors.fill: parent
                                anchors.margins: thumb.chosen ? 3 : 1
                                source: thumb.modelData.preview
                                sourceSize.width: 480
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                layer.enabled: true
                            }
                        }
                        QQC2.Label {
                            text: thumb.modelData.name.replace(/^Afterglow /, "")
                            font: Kirigami.Theme.smallFont
                            opacity: thumb.chosen ? 1 : 0.75
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
        SettingRow {
            title: "Living wallpaper"
            description: "The Afterglow wallpapers' glow slowly breathes and follows the time of day. Uses next to no power, and pauses under full-screen games."
            enabled: !!page.wall.scene
            QQC2.Switch {
                checked: page.living
                onToggled: backend.setScene(page.wall.scene || "Afterglow", checked)
            }
        }

        // ---- accent
        Kirigami.Heading { text: "Accent colour"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Repeater {
                model: backend.accents
                delegate: QQC2.AbstractButton {
                    id: sw
                    required property var modelData
                    readonly property bool chosen: !!page.look.accent && Qt.colorEqual(page.look.accent, modelData.colour)
                    width: Kirigami.Units.gridUnit * 2.4; height: width
                    hoverEnabled: true
                    Accessible.name: modelData.name
                    QQC2.ToolTip.text: modelData.name
                    QQC2.ToolTip.visible: hovered
                    onClicked: backend.setAccent(modelData.colour)
                    background: Rectangle {
                        radius: width / 2
                        color: sw.modelData.colour
                        border.width: sw.chosen ? 3 : (sw.hovered || sw.visualFocus ? 2 : 0)
                        border.color: "white"
                    }
                }
            }
        }

        // ---- comfort
        Kirigami.Heading { text: "Comfort"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            visible: page.nl.available !== false
            title: "Night Light"
            description: "Warmer colours that are easier on the eyes at night."
            QQC2.Switch { checked: page.nl.on; onToggled: backend.setNightLight(checked) }
        }
        SettingRow {
            title: "Animation speed"
            description: ["Slow", "Relaxed", "Normal", "Afterglow (a little quicker)", "Quick", "Very quick", "No animations"][speed.value]
            wide: true
            RowLayout {
                Layout.fillWidth: true
                QQC2.Label { text: "Slow"; opacity: 0.6; font: Kirigami.Theme.smallFont }
                QQC2.Slider {
                    id: speed
                    Layout.fillWidth: true
                    from: 0; to: page.speeds.length - 1; stepSize: 1; snapMode: QQC2.Slider.SnapAlways
                    value: page.speedIndex(page.look.animation === undefined ? 0.75 : page.look.animation)
                    onMoved: backend.setAnimation(page.speeds[value])
                }
                QQC2.Label { text: "Instant"; opacity: 0.6; font: Kirigami.Theme.smallFont }
            }
        }
        SettingRow {
            title: "Open files and folders with one click"
            description: page.look.singleClick ? "One click opens. Select by clicking an item's marker." : "Click to select, double-click to open."
            QQC2.Switch { checked: !!page.look.singleClick; onToggled: backend.setSingleClick(checked) }
        }

        // ---- the rest of KDE's look settings
        Kirigami.Heading { text: "More looks"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: [
                    { kcm: "kcm_fonts", name: "Fonts" }, { kcm: "kcm_icons", name: "Icons" },
                    { kcm: "kcm_cursortheme", name: "Cursors" }, { kcm: "kcm_lookandfeel", name: "Global theme" },
                    { kcm: "kcm_colors", name: "Colour schemes" }, { kcm: "kcm_kwindecoration", name: "Title bars" }
                ]
                delegate: QQC2.Button {
                    required property var modelData
                    text: modelData.name
                    icon.name: "window-new-symbolic"
                    onClicked: backend.openKcm(modelData.kcm)
                }
            }
        }
    }
}
