import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Home: the switches people flip most, then a tile per page with a live line under it.
Kirigami.ScrollablePage {
    id: page
    title: "Home"
    padding: Kirigami.Units.largeSpacing * 3

    readonly property var st: backend.status
    readonly property var tiles: {
        var out = []
        var s = backend.sidebar
        for (var i = 0; i < s.length; i++)
            if (!s[i].more) for (var j = 0; j < s[i].items.length; j++)
                if (s[i].items[j].key !== "home") out.push(s[i].items[j])
        return out
    }
    Component.onCompleted: backend.refreshStatus()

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
        } else if (key === "notifications" && st.dnd) {
            return st.dnd.on ? "Do Not Disturb is on" : ""
        } else if (key === "power" && st.profile.available) {
            var names = { "power-saver": "Power saver", "balanced": "Balanced", "performance": "Performance" }
            return (names[st.profile.active] || st.profile.active)
                 + (st.battery.present ? " · battery " + st.battery.percent + "%" : "")
        }
        return ""
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 2

        ColumnLayout {
            spacing: 0
            Kirigami.Heading { text: "Make Afterglow yours"; level: 1; font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2 }
            QQC2.Label { text: "Everything about your PC, in one place"; opacity: 0.65 }
        }

        // ---- quick switches
        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(2, Math.min(5, Math.floor(page.width / (Kirigami.Units.gridUnit * 10))))
            rowSpacing: Kirigami.Units.largeSpacing
            columnSpacing: rowSpacing
            QuickSwitch {
                visible: !!(page.st.wifi && page.st.wifi.available)
                iconName: "network-wireless-symbolic"; label: "Wi-Fi"
                detail: page.st.wifi ? (page.st.wifi.ssid || (page.st.wifi.enabled ? "Not connected" : "Off")) : ""
                on: !!(page.st.wifi && page.st.wifi.enabled)
                onSwitched: (v) => backend.setWifiEnabled(v)
            }
            QuickSwitch {
                visible: !!(page.st.bluetooth && page.st.bluetooth.available)
                iconName: "network-bluetooth-symbolic"; label: "Bluetooth"
                detail: on ? "On" : "Off"
                on: !!(page.st.bluetooth && page.st.bluetooth.powered)
                onSwitched: (v) => backend.setBluetoothEnabled(v)
            }
            QuickSwitch {
                iconName: "redshift-status-on"; label: "Night Light"
                detail: on ? "Warmer colours" : "Off"
                on: !!(page.st.nightlight && page.st.nightlight.on)
                onSwitched: (v) => backend.setNightLight(v)
            }
            QuickSwitch {
                iconName: "notifications-disabled-symbolic"; label: "Do Not Disturb"
                detail: on ? "Notifications held" : "Off"
                on: !!(page.st.dnd && page.st.dnd.on)
                onSwitched: (v) => backend.setDnd(v)
            }
            QuickSwitch {
                visible: !!(page.st.profile && page.st.profile.available)
                iconName: "speedometer"; label: "Performance"
                detail: on ? "Full speed" : "Balanced"
                on: !!(page.st.profile && page.st.profile.active === "performance")
                onSwitched: (v) => backend.setProfile(v ? "performance" : "balanced")
            }
        }

        // ---- every page
        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(2, Math.min(4, Math.floor(page.width / (Kirigami.Units.gridUnit * 12))))
            rowSpacing: Kirigami.Units.largeSpacing * 1.5
            columnSpacing: rowSpacing
            Repeater {
                model: page.tiles
                delegate: Tile {
                    required property var modelData
                    iconName: modelData.icon
                    title: modelData.name
                    subtitle: page.live(modelData.key) || modelData.description
                    onClicked: applicationWindow().openItem(modelData)
                }
            }
        }
    }
}
