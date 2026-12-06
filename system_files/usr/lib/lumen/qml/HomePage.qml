import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page
    title: "Settings"
    padding: Kirigami.Units.largeSpacing * 3
    property var results: []

    // One line of live info under each tile, from the Quick Settings back end.
    function live(key) {
        var st = backend.status
        if (!st || !st.wifi) return ""
        if (key === "display") {
            var d = st.displays || []
            if (d.length === 1) return d[0].width + " × " + d[0].height + " · " + d[0].current + " Hz"
            if (d.length > 1) return d.length + " screens · up to " + Math.max.apply(null, d.map(x => x.current)) + " Hz"
        } else if (key === "sound" && st.volume.available) {
            return st.volume.muted ? "Muted" : "Volume " + st.volume.level + "%"
        } else if (key === "network") {
            if (st.wifi.wired) return "Connected by cable"
            if (st.wifi.ssid) return "Connected to " + st.wifi.ssid
            return st.wifi.available && !st.wifi.enabled ? "Wi-Fi is off" : "Not connected"
        } else if (key === "bluetooth") {
            return !st.bluetooth.available ? "No Bluetooth adapter" : st.bluetooth.powered ? "On" : "Off"
        } else if (key === "power" && st.profile.available) {
            var names = { "power-saver": "Power saver", "balanced": "Balanced", "performance": "Performance" }
            return (names[st.profile.active] || st.profile.active)
                 + (st.battery.present ? " · battery " + st.battery.percent + "%" : "")
        }
        return ""
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 2

        RowLayout {
            spacing: Kirigami.Units.largeSpacing * 1.5
            Kirigami.Icon {
                source: "afterglow-lumen"
                implicitWidth: Kirigami.Units.iconSizes.huge
                implicitHeight: implicitWidth
            }
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                Kirigami.Heading { text: "Settings"; level: 1; font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2.2 }
                QQC2.Label { text: "Make Afterglow OS yours"; opacity: 0.65 }
            }
        }

        Kirigami.SearchField {
            id: search
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 36
            placeholderText: "Search settings, e.g. \"refresh rate\" or \"mouse\""
            onTextChanged: page.results = backend.search(text)
            Keys.onReturnPressed: if (page.results.length) applicationWindow().openItem(page.results[0])
            Component.onCompleted: forceActiveFocus()
        }

        GridLayout {
            id: grid
            visible: search.text.length === 0
            Layout.fillWidth: true
            columns: Math.max(2, Math.min(5, Math.floor(page.width / (Kirigami.Units.gridUnit * 11))))
            rowSpacing: Kirigami.Units.largeSpacing * 1.5
            columnSpacing: rowSpacing
            Repeater {
                model: backend.tiles
                delegate: Tile {
                    required property var modelData
                    iconName: modelData.icon
                    title: modelData.name
                    subtitle: page.live(modelData.key) || modelData.description
                    outlined: !!modelData.all
                    onClicked: applicationWindow().openItem(modelData)
                }
            }
        }

        // ---- search results
        ColumnLayout {
            visible: search.text.length > 0
            Layout.fillWidth: true
            spacing: 2
            QQC2.Label {
                visible: page.results.length === 0
                text: "Nothing matches \"" + search.text + "\". Try All settings for everything KDE has."
                opacity: 0.7
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            Repeater {
                model: page.results
                delegate: QQC2.ItemDelegate {
                    required property var modelData
                    Layout.fillWidth: true
                    onClicked: applicationWindow().openItem(modelData)
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Loader {
                            sourceComponent: modelData.own ? bubble : plain
                            Component { id: bubble; IconBubble { name: modelData.icon; size: Kirigami.Units.iconSizes.medium + 4 } }
                            Component { id: plain; Kirigami.Icon { source: modelData.icon; implicitWidth: Kirigami.Units.iconSizes.medium + 4; implicitHeight: implicitWidth; fallback: "preferences-system" } }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            QQC2.Label { text: modelData.name; Layout.fillWidth: true; elide: Text.ElideRight }
                            QQC2.Label {
                                text: modelData.description + (modelData.own ? "" : "  ·  KDE settings")
                                opacity: 0.6; font: Kirigami.Theme.smallFont
                                Layout.fillWidth: true; elide: Text.ElideRight
                            }
                        }
                        Kirigami.Icon { source: modelData.own ? "go-next" : "window-new"; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth; opacity: 0.5 }
                    }
                }
            }
        }
    }
}
