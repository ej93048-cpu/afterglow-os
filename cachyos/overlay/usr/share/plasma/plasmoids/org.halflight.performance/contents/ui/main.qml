import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    readonly property color amber: "#e6a95c"
    readonly property string helper: "/usr/libexec/halflight-performance"
    readonly property string statusCommand: helper + " status"
    readonly property string snapshotCommand: helper + " snapshot"
    readonly property var profileNames: ({"power-saver": i18n("Quiet"), "balanced": i18n("Balanced"), "performance": i18n("Fast")})
    property var stats: ({profile: null, game: null})
    property var sample: ({cpu: {}, memory: {}, gpu: null})
    property bool pending: false
    property bool failed: false
    readonly property bool playing: !!stats.game && stats.game.playing === true
    readonly property string profile: profileNames[stats.profile] || i18n("Unavailable")

    switchWidth: Kirigami.Units.gridUnit * 8
    switchHeight: Kirigami.Units.gridUnit * 8
    preferredRepresentation: compactRepresentation
    hideOnWindowDeactivate: true
    toolTipMainText: i18n("Performance Centre")
    toolTipSubText: playing ? i18n("Game Mode active") : profile

    function exists(value) { return typeof value === "number" && isFinite(value); }
    function textPercent(value) { return exists(value) ? Math.round(value) + "%" : i18n("Unavailable"); }
    function temp(value) { return exists(value) ? value + " °C" : ""; }
    function gib(value) { return (value / 1073741824).toFixed(1) + " GiB"; }
    function capacity(value) {
        return value && exists(value.used) && exists(value.total) ? gib(value.used) + " / " + gib(value.total) : "";
    }
    function refresh() {
        if (pending) return;
        pending = true;
        exec.connectSource(expanded ? snapshotCommand : statusCommand);
    }
    P5Support.DataSource {
        id: exec
        engine: "executable"
        onNewData: (source, data) => {
            root.pending = false;
            try {
                const result = JSON.parse(data.stdout);
                root.stats = {profile: result.profile, game: result.game};
                if (source === root.snapshotCommand) { root.sample = result; root.failed = false; }
            } catch (e) {
                if (source === root.snapshotCommand) { root.sample = {cpu: {}, memory: {}, gpu: null}; root.failed = true; }
                root.stats = {profile: null, game: null};
            }
            disconnectSource(source);
            if (root.expanded && source === root.statusCommand) root.refresh();
        }
    }
    Timer {
        interval: root.expanded ? 3000 : 15000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    onExpandedChanged: if (expanded) { sample = {cpu: {}, memory: {}, gpu: null}; failed = false; refresh(); }

    compactRepresentation: PC3.Button {
        id: pill
        readonly property bool horizontal: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
        Layout.minimumWidth: horizontal ? contentRow.implicitWidth + Kirigami.Units.largeSpacing * 2 : Kirigami.Units.iconSizes.medium
        Layout.preferredWidth: Layout.minimumWidth
        Layout.minimumHeight: Kirigami.Units.iconSizes.small
        Accessible.name: i18n("Performance Centre")
        Accessible.description: root.playing ? i18n("Game Mode active") : root.profile
        onClicked: root.expanded = !root.expanded
        background: Rectangle {
            anchors.fill: parent
            anchors.topMargin: Kirigami.Units.smallSpacing
            anchors.bottomMargin: Kirigami.Units.smallSpacing
            radius: Kirigami.Units.cornerRadius * 2
            color: Qt.rgba(1, 1, 1, pill.hovered || root.expanded ? 0.10 : 0.045)
            border.color: pill.activeFocus ? root.amber : "transparent"
        }
        contentItem: RowLayout {
            id: contentRow
            spacing: Kirigami.Units.smallSpacing * 1.5
            Kirigami.Icon {
                source: "utilities-system-monitor"
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
                color: root.amber; isMask: true
            }
            PC3.Label { text: i18n("Performance"); visible: pill.horizontal }
            PC3.Label {
                text: root.playing ? i18n("Gaming") : root.profile
                visible: pill.horizontal
                font: Kirigami.Theme.smallFont
                color: root.playing || root.stats.profile === "performance" ? root.amber : Kirigami.Theme.disabledTextColor
            }
            Kirigami.Icon { source: "go-up"; visible: pill.horizontal; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth }
        }
    }

    component Meter: ColumnLayout {
        id: meter
        required property string label
        property var percentage: null
        property string detail: ""
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        RowLayout {
            Layout.fillWidth: true
            PC3.Label { text: meter.label; font.weight: Font.Medium }
            Item { Layout.fillWidth: true }
            PC3.Label { text: meter.detail; opacity: 0.8; font: Kirigami.Theme.smallFont; visible: text.length > 0 }
            PC3.Label { text: root.textPercent(meter.percentage); color: root.exists(meter.percentage) ? root.amber : Kirigami.Theme.disabledTextColor }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            radius: 3
            color: Qt.rgba(1, 1, 1, 0.12)
            Rectangle {
                height: parent.height
                width: parent.width * (root.exists(meter.percentage) ? Math.max(0, Math.min(100, meter.percentage)) / 100 : 0)
                radius: 3; color: root.amber
                Behavior on width { NumberAnimation { duration: Kirigami.Units.shortDuration } }
            }
        }
    }

    fullRepresentation: Item {
        implicitWidth: Kirigami.Units.gridUnit * 20
        implicitHeight: body.implicitHeight + 2 * Kirigami.Units.largeSpacing
        Layout.preferredWidth: implicitWidth
        Layout.preferredHeight: implicitHeight
        Layout.minimumWidth: implicitWidth
        Layout.minimumHeight: implicitHeight
        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing
            RowLayout {
                Kirigami.Icon { source: "utilities-system-monitor"; color: root.amber; isMask: true; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                PC3.Label { text: i18n("Performance Centre"); font.weight: Font.DemiBold; font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15; Layout.fillWidth: true }
            }
            PC3.Label {
                Layout.fillWidth: true
                text: root.failed ? i18n("Hardware information unavailable") : i18n("Power profile: %1", root.profile)
                opacity: 0.8
            }
            Meter { label: i18n("CPU"); percentage: root.sample.cpu.percent; detail: root.temp(root.sample.cpu.temperature) }
            Meter { label: i18n("GPU"); percentage: root.sample.gpu ? root.sample.gpu.percent : null; detail: root.sample.gpu ? root.temp(root.sample.gpu.temperature) : "" }
            PC3.Label {
                Layout.fillWidth: true
                text: root.sample.gpu ? root.sample.gpu.name : i18n("No supported GPU metrics")
                textFormat: Text.PlainText; elide: Text.ElideRight; opacity: 0.7; font: Kirigami.Theme.smallFont
            }
            Meter { label: i18n("Memory"); percentage: root.sample.memory.percent; detail: root.capacity(root.sample.memory) }
            Meter { label: i18n("VRAM"); percentage: root.sample.gpu ? root.sample.gpu.vram.percent : null; detail: root.sample.gpu ? root.capacity(root.sample.gpu.vram) : "" }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Qt.rgba(1, 1, 1, 0.12) }
            RowLayout {
                PC3.Label { text: i18n("Game Mode"); font.weight: Font.Medium }
                Item { Layout.fillWidth: true }
                PC3.Label { text: !root.stats.game ? i18n("Unavailable") : root.playing ? i18n("Active") : root.stats.game.on ? i18n("Inactive") : i18n("Off"); color: root.playing ? root.amber : Kirigami.Theme.textColor }
            }
            PC3.Label {
                Layout.fillWidth: true
                visible: root.playing && !!root.stats.game.game
                text: root.playing && root.stats.game ? root.stats.game.game : ""
                textFormat: Text.PlainText; elide: Text.ElideRight; opacity: 0.75
            }
        }
    }
}
