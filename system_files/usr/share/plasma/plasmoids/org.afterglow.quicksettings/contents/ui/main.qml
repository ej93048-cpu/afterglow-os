/*
 * Quick Settings: one taskbar button (network / volume / battery icons, plus a microphone
 * while an app is using it) that opens a flyout with toggles and sliders. Everything goes
 * through afterglow-quicksettings.
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCMUtils

PlasmoidItem {
    id: root

    readonly property string helper: "/usr/libexec/afterglow-quicksettings"
    readonly property string statusCommand: helper + " status"
    readonly property string micCommand: helper + " mic"
    property var st: ({ wifi: {}, bluetooth: {}, volume: {}, outputs: [], dnd: {}, mic: { inUse: [] }, nightlight: {},
                        profile: {}, displays: [], battery: {} })
    property bool volumeDragging: false

    function refresh() { exec.connectSource(statusCommand) }
    function act(args) {
        exec.connectSource(helper + " " + args);
    }

    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 10
    hideOnWindowDeactivate: true
    toolTipMainText: i18n("Quick Settings")
    toolTipSubText: netText + (st.volume.available ? " · " + i18n("Volume %1%", st.volume.level) : "")
                    + (st.battery.present ? " · " + i18n("Battery %1%", st.battery.percent) : "")
                    + (micInUse ? "\n" + micText : "")

    readonly property string netIcon: st.wifi.wired ? "network-wired-activated"
        : !st.wifi.enabled ? "network-wireless-disconnected"
        : st.wifi.ssid ? (st.wifi.signal > 75 ? "network-wireless-signal-excellent" : st.wifi.signal > 50 ? "network-wireless-signal-good"
                          : st.wifi.signal > 25 ? "network-wireless-signal-ok" : "network-wireless-signal-weak")
        : "network-wireless-disconnected"
    readonly property string netText: st.wifi.wired ? i18n("Wired") : st.wifi.ssid ? st.wifi.ssid
        : st.wifi.enabled ? i18n("Not connected") : i18n("Wi-Fi off")
    readonly property string volIcon: st.volume.muted || st.volume.level === 0 ? "audio-volume-muted"
        : st.volume.level < 34 ? "audio-volume-low" : st.volume.level < 67 ? "audio-volume-medium" : "audio-volume-high"
    readonly property string batIcon: {
        const p = st.battery.percent || 0;
        const lvl = p >= 90 ? "100" : p >= 70 ? "080" : p >= 50 ? "060" : p >= 30 ? "040" : p >= 15 ? "020" : "010";
        return "battery-" + lvl + (st.battery.charging ? "-charging" : "");
    }
    // Apps recording from the microphone right now (e.g. Discord in a voice channel)
    readonly property var micApps: (st.mic && st.mic.inUse) || []
    readonly property bool micInUse: micApps.length > 0
    readonly property string micAppsText: micApps.length > 2 ? i18n("%1 and %2 more", micApps[0], micApps.length - 1)
                                         : micApps.join(i18n(" and "))
    readonly property string micText: !micInUse ? "" : st.mic.muted ? i18n("Microphone muted · %1 is listening", micAppsText)
                                      : i18n("%1 is using the microphone", micAppsText)
    readonly property var profileNames: ({ "power-saver": i18n("Power saver"), "balanced": i18n("Balanced"), "performance": i18n("Performance") })

    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            if (source === root.statusCommand) {
                try { root.st = JSON.parse(data.stdout); } catch (e) {}
            } else if (source === root.micCommand) {
                try {
                    const s = Object.assign({}, root.st);
                    s.mic = JSON.parse(data.stdout);
                    root.st = s;
                } catch (e) {}
            } else {
                // an action finished: show its effect
                root.refresh();
            }
            disconnectSource(source);
        }
    }
    Timer { interval: root.expanded ? 3000 : 20000; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.refresh() }
    // The taskbar's microphone indicator needs to show up quickly when an app starts
    // recording, so the microphone alone is checked more often than everything else.
    Timer { interval: 2000; repeat: true; running: !root.expanded; onTriggered: exec.connectSource(root.micCommand) }
    onExpandedChanged: if (expanded) refresh()

    compactRepresentation: MouseArea {
        id: button
        hoverEnabled: true
        property bool wasExpanded: false
        onPressed: wasExpanded = root.expanded
        onClicked: root.expanded = !wasExpanded
        Layout.minimumWidth: icons.implicitWidth + Kirigami.Units.largeSpacing * 2
        Layout.preferredWidth: Layout.minimumWidth

        Rectangle {
            anchors.fill: parent
            anchors.topMargin: Kirigami.Units.smallSpacing
            anchors.bottomMargin: Kirigami.Units.smallSpacing
            radius: Kirigami.Units.cornerRadius * 2
            color: Qt.rgba(1, 1, 1, button.containsMouse || root.expanded ? 0.08 : 0)
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        }
        RowLayout {
            id: icons
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing * 1.5
            readonly property int size: Kirigami.Units.iconSizes.small
            Kirigami.Icon { source: root.netIcon; implicitWidth: icons.size; implicitHeight: icons.size }
            Kirigami.Icon { source: root.volIcon; implicitWidth: icons.size; implicitHeight: icons.size; visible: !!root.st.volume.available }
            Kirigami.Icon { source: root.batIcon; implicitWidth: icons.size; implicitHeight: icons.size; visible: !!root.st.battery.present }
            // Microphone in use: shows only while an app records from it. Click it to
            // mute or unmute without opening the flyout.
            Kirigami.Icon {
                id: micIndicator
                visible: root.micInUse
                source: root.st.mic.muted ? "microphone-sensitivity-muted" : "audio-input-microphone"
                implicitWidth: icons.size; implicitHeight: icons.size
                color: root.st.mic.muted ? Kirigami.Theme.textColor : "#ff6b8b"
                isMask: !root.st.mic.muted
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -Kirigami.Units.smallSpacing
                    hoverEnabled: true
                    onClicked: root.act("mic-mute")
                    PlasmaComponents3.ToolTip.text: root.micText + "\n" + (root.st.mic.muted ? i18n("Click to unmute") : i18n("Click to mute"))
                    PlasmaComponents3.ToolTip.visible: containsMouse
                }
            }
        }
        // Scroll over the button to change the volume, like the stock volume icon.
        onWheel: wheel => {
            const step = wheel.angleDelta.y > 0 ? 5 : -5;
            root.act("volume " + Math.max(0, Math.min(100, (root.st.volume.level || 0) + step)));
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        spacing: Kirigami.Units.largeSpacing

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            rowSpacing: Kirigami.Units.largeSpacing
            columnSpacing: Kirigami.Units.largeSpacing

            Tile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                icon: "network-wireless"
                title: i18n("Wi-Fi")
                available: !!root.st.wifi.available
                on: !!root.st.wifi.enabled && !!root.st.wifi.available
                subtitle: !root.st.wifi.available ? i18n("No Wi-Fi adapter") : !root.st.wifi.enabled ? i18n("Off")
                          : root.st.wifi.ssid ? root.st.wifi.ssid : i18n("Not connected")
                onToggled: root.act("wifi " + (on ? "off" : "on"))
            }
            Tile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                icon: "network-bluetooth"
                title: i18n("Bluetooth")
                available: !!root.st.bluetooth.available
                on: !!root.st.bluetooth.powered
                subtitle: !root.st.bluetooth.available ? i18n("Not available") : on ? i18n("On") : i18n("Off")
                onToggled: root.act("bluetooth " + (on ? "off" : "on"))
            }
            Tile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                icon: "speedometer"
                title: i18n("Performance")
                available: !!root.st.profile.available
                on: root.st.profile.active === "performance"
                subtitle: root.profileNames[root.st.profile.active] || ""
                // Click cycles: balanced -> performance -> power saver -> balanced
                onToggled: {
                    const order = ["balanced", "performance", "power-saver"].filter(p => (root.st.profile.choices || []).indexOf(p) >= 0);
                    const next = order[(order.indexOf(root.st.profile.active) + 1) % order.length];
                    if (next) root.act("profile " + next);
                }
            }
            // Do Not Disturb: no pop-ups or notification sounds until switched off again.
            // Full-screen games get it by themselves (plasmanotifyrc WhenFullscreen).
            Tile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                icon: root.st.dnd.on ? "notifications-disabled" : "notifications"
                title: i18n("Do Not Disturb")
                on: !!root.st.dnd.on
                subtitle: on ? i18n("On") : root.st.dnd.whenFullscreen ? i18n("Auto in full screen") : i18n("Off")
                onToggled: root.act("dnd " + (on ? "off" : "on"))
            }
            // Night Light: warmer colours, easier on the eyes at night. On here means on
            // until switched off; a schedule set in System Settings shows as Scheduled.
            Tile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                icon: "redshift-status-on"
                title: i18n("Night Light")
                available: root.st.nightlight.available !== false
                on: !!root.st.nightlight.warm
                subtitle: !available ? i18n("Not available")
                          : !root.st.nightlight.on ? i18n("Off")
                          : root.st.nightlight.constant ? (on ? i18n("On") : i18n("Paused"))
                          : on ? i18n("On until morning") : i18n("Scheduled for tonight")
                // Lit tile: switch off. Otherwise (off, or scheduled for later): on now.
                onToggled: root.act("nightlight " + (on ? "off" : "on"))
            }
            // Mute the microphone, e.g. in a Discord call. While an app uses it, a mic
            // shows on the taskbar button too.
            Tile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                icon: on ? "microphone-sensitivity-muted" : "audio-input-microphone"
                title: i18n("Mute mic")
                available: !!root.st.mic.available
                on: !!root.st.mic.muted
                subtitle: !available ? i18n("No microphone") : on ? i18n("Muted")
                          : root.micInUse ? i18n("In use: %1", root.micAppsText) : i18n("Mic on")
                onToggled: root.act("mic-mute")
            }
            Tile {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                icon: "view-fullscreen"
                title: i18n("Big Picture")
                subtitle: i18n("Steam, controller-friendly")
                onToggled: {
                    exec.connectSource("steam steam://open/bigpicture");
                    root.expanded = false;
                }
            }
            // Switch to Afterglow Game Mode (signs out and straight back in to it).
            // Asks for a second click first, because open apps close.
            Tile {
                id: gameModeTile
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                property bool confirming: false
                icon: "input-gaming"
                title: confirming ? i18n("Click again to switch") : i18n("Game Mode")
                subtitle: confirming ? i18n("Open apps will close") : i18n("Steam, full screen")
                on: confirming
                onToggled: {
                    if (!confirming) {
                        confirming = true;
                        confirmTimer.restart();
                        return;
                    }
                    confirming = false;
                    root.expanded = false;
                    exec.connectSource("afterglow-session gamemode");
                }
                Timer { id: confirmTimer; interval: 4000; onTriggered: gameModeTile.confirming = false }
                Connections {
                    target: root
                    function onExpandedChanged() { if (!root.expanded) gameModeTile.confirming = false; }
                }
            }
        }

        // Volume
        RowLayout {
            Layout.fillWidth: true
            visible: !!root.st.volume.available
            spacing: Kirigami.Units.smallSpacing
            PlasmaComponents3.ToolButton {
                icon.name: root.volIcon
                onClicked: root.act("mute")
                PlasmaComponents3.ToolTip.text: root.st.volume.muted ? i18n("Unmute") : i18n("Mute")
                PlasmaComponents3.ToolTip.visible: hovered
            }
            PlasmaComponents3.Slider {
                id: vol
                Layout.fillWidth: true
                from: 0; to: 100; stepSize: 1
                value: root.st.volume.level || 0
                onMoved: volTimer.restart()
                Timer { id: volTimer; interval: 60; onTriggered: root.act("volume " + Math.round(vol.value)) }
            }
            PlasmaComponents3.Label {
                text: Math.round(vol.value) + "%"
                Layout.minimumWidth: Kirigami.Units.gridUnit * 2
                horizontalAlignment: Text.AlignRight
                opacity: 0.8
            }
        }

        // Sound output: speakers, headset, HDMI screen, Bluetooth... (only with more than one)
        RowLayout {
            Layout.fillWidth: true
            visible: (root.st.outputs || []).length > 1
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                readonly property var cur: (root.st.outputs || []).find(o => o.default)
                source: cur ? cur.icon : "audio-speakers"
                implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth
                Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                Layout.rightMargin: Kirigami.Units.smallSpacing * 2
            }
            PlasmaComponents3.ComboBox {
                id: outputBox
                Layout.fillWidth: true
                Accessible.name: i18n("Sound output")
                model: (root.st.outputs || []).map(o => o.label)
                currentIndex: (root.st.outputs || []).findIndex(o => o.default)
                onActivated: index => root.act("output " + root.st.outputs[index].id)
            }
        }

        // Refresh rate per screen (only screens that offer more than one rate)
        Repeater {
            model: (root.st.displays || []).filter(d => d.rates.length > 1)
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Kirigami.Icon { source: "video-display"; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: i18n("%1 refresh rate", modelData.name)
                    elide: Text.ElideRight
                }
                PlasmaComponents3.ComboBox {
                    model: modelData.rates.map(r => r.hz + " Hz")
                    currentIndex: modelData.rates.findIndex(r => r.id === modelData.currentId)
                    onActivated: index => root.act("mode " + modelData.name + " " + modelData.rates[index].id)
                }
            }
        }

        Kirigami.Separator { Layout.fillWidth: true; opacity: 0.5 }

        RowLayout {
            Layout.fillWidth: true
            Kirigami.Icon {
                visible: !!root.st.battery.present
                source: root.batIcon
                implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth
            }
            PlasmaComponents3.Label {
                visible: !!root.st.battery.present
                text: (root.st.battery.percent || 0) + "%" + (root.st.battery.charging ? i18n(" · charging") : "")
                opacity: 0.8
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents3.ToolButton {
                icon.name: "network-wired"
                text: i18n("Network")
                display: PlasmaComponents3.AbstractButton.IconOnly
                PlasmaComponents3.ToolTip.text: i18n("Network settings")
                PlasmaComponents3.ToolTip.visible: hovered
                onClicked: { KCMUtils.KCMLauncher.openSystemSettings("kcm_networkmanagement"); root.expanded = false; }
            }
            PlasmaComponents3.ToolButton {
                icon.name: "configure"
                text: i18n("All settings")
                onClicked: { KCMUtils.KCMLauncher.openSystemSettings(""); root.expanded = false; }
            }
        }
    }
}
