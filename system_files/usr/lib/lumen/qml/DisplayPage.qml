import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Friendly display settings. Changes collect in `edits` until Apply; after Apply the
// window asks "Keep these display settings?" and goes back by itself after 15 seconds.
Kirigami.ScrollablePage {
    id: page
    title: "Display"
    padding: Kirigami.Units.largeSpacing * 3

    property var edits: ({})          // {name: {modeId, scale, rotation, x, y, vrr, hdr, enabled, primary}}
    property string selected: ""
    property string error: ""
    readonly property var cur: screen(selected)
    readonly property bool dirty: isDirty(edits)

    Connections {
        target: backend
        function onScreensChanged() { page.reset() }
        function onApplyFailed(message) { page.error = message }
    }
    Component.onCompleted: reset()

    // ------------------------------------------------------------ model helpers
    function reset() {
        edits = {}
        var list = backend.screens
        if (!screen(selected)) {
            var on = list.filter(s => s.enabled)
            selected = on.length ? on[0].name : (list.length ? list[0].name : "")
        }
    }
    function screen(name) {
        var list = backend.screens
        for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i]
        return null
    }
    function val(s, key) {
        if (!s) return undefined
        var e = edits[s.name]
        return (e && e[key] !== undefined) ? e[key] : s[key]
    }
    function setEdit(name, changes) {
        var all = JSON.parse(JSON.stringify(edits))
        all[name] = Object.assign(all[name] || {}, changes)
        edits = all
        error = ""
    }
    function isDirty(e) {
        for (var n in e) {
            var s = screen(n)
            if (!s) continue
            for (var k in e[n]) {
                if (k === "scale" ? Math.abs(e[n][k] - s[k]) > 0.001 : e[n][k] !== s[k]) {
                    if (k === "primary" && !e[n][k]) continue
                    return true
                }
            }
        }
        return false
    }
    function enabledScreens() { return backend.screens.filter(s => val(s, "enabled")) }

    function mode(s, id) {
        for (var i = 0; i < s.resolutions.length; i++) {
            var r = s.resolutions[i]
            for (var j = 0; j < r.rates.length; j++)
                if (r.rates[j].id === id) return { width: r.width, height: r.height, hz: r.rates[j].hz, res: r }
        }
        return { width: s.width, height: s.height, hz: s.hz, res: s.resolutions[0] }
    }
    function modeText(s) {
        var m = mode(s, val(s, "modeId"))
        return m.width + " × " + m.height + " · " + m.hz + " Hz"
    }
    // Size on the desktop (what positions are measured in): rotated, divided by scale.
    function geo(s) {
        var m = mode(s, val(s, "modeId"))
        var r = val(s, "rotation"), sc = val(s, "scale") || 1
        var side = r === "left" || r === "right"
        return { x: val(s, "x"), y: val(s, "y"),
                 w: Math.round((side ? m.height : m.width) / sc),
                 h: Math.round((side ? m.width : m.height) / sc) }
    }
    function oldGeo(s) {
        var side = s.rotation === "left" || s.rotation === "right"
        return { x: s.x, y: s.y, w: Math.round((side ? s.height : s.width) / s.scale),
                 h: Math.round((side ? s.width : s.height) / s.scale) }
    }

    // A size change on one screen: keep screens that were side by side touching.
    function relayout() {
        var list = enabledScreens().slice().sort((a, b) => a.x - b.x)
        var all = JSON.parse(JSON.stringify(edits))
        for (var i = 1; i < list.length; i++) {
            var p = list[i - 1], c = list[i], po = oldGeo(p)
            if (Math.abs(po.x + po.w - c.x) <= 2) {
                var pn = geo(p)
                all[c.name] = Object.assign(all[c.name] || {}, { x: pn.x + pn.w })
                edits = all
            }
        }
        edits = all
    }

    // Drop a dragged screen at (lx, ly): stick it to the nearest side of the nearest screen.
    function dropScreen(name, lx, ly) {
        var d = screen(name), dg = geo(d)
        dg.x = lx; dg.y = ly
        var best = null, bestDist = 1e12
        enabledScreens().forEach(function (o) {
            if (o.name === name) return
            var og = geo(o)
            var dx = (dg.x + dg.w / 2) - (og.x + og.w / 2), dy = (dg.y + dg.h / 2) - (og.y + og.h / 2)
            var dist = dx * dx + dy * dy
            if (dist < bestDist) { bestDist = dist; best = { g: og, dx: dx, dy: dy } }
        })
        if (!best) return
        var o = best.g, nx, ny
        var snap = function (v, targets, tol) {
            for (var i = 0; i < targets.length; i++) if (Math.abs(v - targets[i]) < tol) return targets[i]
            return v
        }
        if (Math.abs(best.dx) / (o.w + dg.w) >= Math.abs(best.dy) / (o.h + dg.h)) {
            nx = best.dx > 0 ? o.x + o.w : o.x - dg.w
            ny = Math.max(o.y - dg.h + 1, Math.min(o.y + o.h - 1, Math.round(dg.y)))
            ny = snap(ny, [o.y, o.y + o.h - dg.h, o.y + (o.h - dg.h) / 2], o.h * 0.15)
        } else {
            ny = best.dy > 0 ? o.y + o.h : o.y - dg.h
            nx = Math.max(o.x - dg.w + 1, Math.min(o.x + o.w - 1, Math.round(dg.x)))
            nx = snap(nx, [o.x, o.x + o.w - dg.w, o.x + (o.w - dg.w) / 2], o.w * 0.15)
        }
        setEdit(name, { x: Math.round(nx), y: Math.round(ny) })
        // Keep the top-left corner of the whole desktop at 0,0.
        var on = enabledScreens(), minX = 1e9, minY = 1e9
        on.forEach(function (s) { var g = geo(s); minX = Math.min(minX, g.x); minY = Math.min(minY, g.y) })
        if (minX !== 0 || minY !== 0) {
            var all = JSON.parse(JSON.stringify(edits))
            on.forEach(function (s) {
                var g = geo(s)
                all[s.name] = Object.assign(all[s.name] || {}, { x: g.x - minX, y: g.y - minY })
            })
            edits = all
        }
    }

    // ------------------------------------------------------------ layout
    footer: QQC2.ToolBar {
        visible: page.dirty || backend.busy
        padding: Kirigami.Units.largeSpacing
        contentItem: RowLayout {
            QQC2.BusyIndicator { running: backend.busy; visible: running; implicitHeight: Kirigami.Units.iconSizes.medium; implicitWidth: implicitHeight }
            QQC2.Label {
                text: backend.busy ? "Changing your screens…" : "You have changes that aren't applied yet"
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            QQC2.Button { text: "Undo changes"; icon.name: "edit-undo"; enabled: !backend.busy; onClicked: page.reset() }
            QQC2.Button {
                text: "Apply"
                icon.name: "dialog-ok-apply"
                highlighted: true
                enabled: !backend.busy
                onClicked: backend.applyDisplay(page.edits)
            }
        }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing * 1.5

        PageHeader {
            title: "Display"
            subtitle: backend.screens.length === 1 ? "1 screen connected" : backend.screens.length + " screens connected"
            icon: "video-display-symbolic"
            QQC2.Button {
                text: "More settings"
                icon.name: "configure"
                QQC2.ToolTip.text: "Colour profiles, overscan and everything else, in KDE's display settings"
                QQC2.ToolTip.visible: hovered
                onClicked: backend.openKcm("kcm_kscreen")
            }
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            text: page.error
            visible: page.error.length > 0
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: backend.screensLoaded && backend.screens.length === 0
            type: Kirigami.MessageType.Warning
            text: "Lumen couldn't read your screens. Display settings need a Plasma (Wayland) session."
        }

        Arrangement { page: page; visible: page.enabledScreens().length > 0 }

        // Screens that are turned off don't appear in the picture: list them.
        Flow {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: backend.screens.some(s => !page.val(s, "enabled"))
            QQC2.Label { text: "Turned off:"; opacity: 0.7; height: Kirigami.Units.gridUnit * 1.6; verticalAlignment: Text.AlignVCenter }
            Repeater {
                model: backend.screens.filter(s => !page.val(s, "enabled"))
                delegate: QQC2.Button {
                    required property var modelData
                    text: modelData.label + " (" + modelData.name + ")"
                    checkable: true
                    checked: page.selected === modelData.name
                    onClicked: page.selected = modelData.name
                }
            }
        }

        // -------------------------------------------------- the selected screen
        RowLayout {
            visible: !!page.cur
            Layout.topMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Heading { text: page.cur ? page.cur.label : ""; level: 2 }
            QQC2.Label { text: page.cur ? page.cur.name : ""; opacity: 0.55 }
            Item { Layout.fillWidth: true }
        }

        // Refresh rate: up front and big.
        SettingRow {
            visible: !!page.cur && page.val(page.cur, "enabled")
            wide: true
            title: "Refresh rate"
            description: "How many times a second the picture changes. Higher feels smoother, especially in games."
            Flow {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Repeater {
                    model: page.cur ? page.mode(page.cur, page.val(page.cur, "modeId")).res.rates : []
                    delegate: QQC2.AbstractButton {
                        id: rate
                        required property var modelData
                        readonly property bool on: page.cur && page.val(page.cur, "modeId") === modelData.id
                        width: Kirigami.Units.gridUnit * 5.5
                        height: Kirigami.Units.gridUnit * 3.6
                        hoverEnabled: true
                        checkable: true
                        checked: on
                        Accessible.name: modelData.hz + " hertz"
                        onClicked: page.setEdit(page.cur.name, { modeId: modelData.id })
                        background: Rectangle {
                            radius: 14
                            border.width: rate.on ? 0 : 1
                            border.color: Qt.rgba(0.545, 0.361, 0.965, rate.hovered ? 0.8 : 0.35)
                            color: rate.on ? "transparent" : Qt.rgba(0.545, 0.361, 0.965, rate.hovered ? 0.14 : 0.04)
                            gradient: rate.on ? onGrad : null
                            Gradient {
                                id: onGrad
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "#8b5cf6" }
                                GradientStop { position: 1; color: "#d946ef" }
                            }
                        }
                        contentItem: Row {
                            spacing: 3
                            QQC2.Label {
                                anchors.baseline: hzUnit.baseline
                                text: rate.modelData.hz
                                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 2
                                font.weight: Font.Bold
                                color: rate.on ? "white" : Kirigami.Theme.textColor
                            }
                            QQC2.Label {
                                id: hzUnit
                                y: (rate.availableHeight - height) / 2 + 4
                                text: "Hz"
                                color: rate.on ? "white" : Kirigami.Theme.textColor
                                opacity: 0.8
                            }
                            leftPadding: (rate.availableWidth - implicitWidth) / 2
                        }
                    }
                }
            }
        }

        SettingRow {
            visible: !!page.cur && page.val(page.cur, "enabled")
            title: "Resolution"
            description: "How sharp the picture is. The recommended one is your screen's own."
            QQC2.ComboBox {
                id: resBox
                Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                model: page.cur ? page.cur.resolutions.map(r => r.width + " × " + r.height + (r.preferred ? "  (recommended)" : "")) : []
                currentIndex: {
                    if (!page.cur) return -1
                    var m = page.mode(page.cur, page.val(page.cur, "modeId"))
                    return page.cur.resolutions.indexOf(m.res)
                }
                onActivated: function (i) {
                    var r = page.cur.resolutions[i]
                    var hz = page.mode(page.cur, page.val(page.cur, "modeId")).hz
                    var pick = r.rates.find(x => x.hz === hz) || r.rates[0]
                    page.setEdit(page.cur.name, { modeId: pick.id })
                    page.relayout()
                }
            }
        }

        SettingRow {
            visible: !!page.cur && page.val(page.cur, "enabled")
            title: "Text and app size"
            description: "Makes everything bigger or smaller. Go up if text is hard to read."
            QQC2.Slider {
                id: scaleSlider
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                from: 100; to: 300; stepSize: 25; snapMode: QQC2.Slider.SnapAlways
                value: page.cur ? Math.round(page.val(page.cur, "scale") * 100) : 100
                onMoved: { page.setEdit(page.cur.name, { scale: value / 100 }); page.relayout() }
                Accessible.name: "Text and app size"
            }
            QQC2.Label {
                text: page.cur ? Math.round(page.val(page.cur, "scale") * 100) + "%" : ""
                font.weight: Font.DemiBold
                Layout.preferredWidth: Kirigami.Units.gridUnit * 2.5
                horizontalAlignment: Text.AlignRight
            }
        }

        SettingRow {
            visible: !!page.cur && page.val(page.cur, "enabled")
            title: "Rotation"
            description: "Turn the picture if your screen stands on its side."
            Repeater {
                model: [
                    { key: "none", text: "Normal", icon: "go-up" },
                    { key: "left", text: "Left", icon: "object-rotate-left" },
                    { key: "right", text: "Right", icon: "object-rotate-right" },
                    { key: "inverted", text: "Upside down", icon: "go-down" }
                ]
                delegate: QQC2.Button {
                    required property var modelData
                    text: modelData.text
                    icon.name: modelData.icon
                    checkable: true
                    checked: page.cur && page.val(page.cur, "rotation") === modelData.key
                    onClicked: { page.setEdit(page.cur.name, { rotation: modelData.key }); page.relayout() }
                }
            }
        }

        SettingRow {
            visible: !!page.cur && page.val(page.cur, "enabled")
            enabled: !!page.cur && page.cur.vrrCapable
            title: "Adaptive sync (VRR)"
            description: page.cur && page.cur.vrrCapable
                ? "Matches the screen to the game's frame rate: smooth, with no tearing (FreeSync / G-Sync Compatible)."
                : "This screen or its cable doesn't support adaptive sync."
            QQC2.ComboBox {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 13
                textRole: "text"
                valueRole: "value"
                model: [
                    { value: "automatic", text: "In full-screen games" },
                    { value: "always", text: "Always" },
                    { value: "never", text: "Off" }
                ]
                currentIndex: page.cur ? Math.max(0, indexOfValue(page.val(page.cur, "vrr"))) : 0
                onActivated: page.setEdit(page.cur.name, { vrr: currentValue })
            }
        }

        SettingRow {
            visible: !!page.cur && page.val(page.cur, "enabled") && page.cur.hdrCapable
            title: "HDR"
            description: "Brighter highlights and richer colour in games and videos made for HDR."
            QQC2.Switch {
                checked: !!page.cur && page.val(page.cur, "hdr")
                onToggled: page.setEdit(page.cur.name, { hdr: checked })
                Accessible.name: "HDR"
            }
        }

        SettingRow {
            visible: !!page.cur && page.val(page.cur, "enabled") && page.cur.brightnessCapable
            title: "Brightness"
            description: "Changes straight away."
            Kirigami.Icon { source: "brightness-low"; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth }
            QQC2.Slider {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                from: 0; to: 100; stepSize: 1
                value: page.cur ? page.cur.brightness : 100
                onMoved: brightTimer.restart()
                Timer { id: brightTimer; interval: 150; onTriggered: backend.setBrightness(page.cur.name, parent.value) }
                Accessible.name: "Brightness"
            }
            Kirigami.Icon { source: "brightness-high"; implicitWidth: Kirigami.Units.iconSizes.small; implicitHeight: implicitWidth }
        }

        SettingRow {
            visible: backend.screens.length > 1 && !!page.cur && page.val(page.cur, "enabled")
            title: "Main screen"
            description: "Where the taskbar, new windows and games open."
            QQC2.Switch {
                checked: !!page.cur && ((page.edits[page.cur.name] && page.edits[page.cur.name].primary)
                                        || (page.cur.primary && !page.otherPrimary()))
                enabled: !checked
                onToggled: page.makePrimary(page.cur.name)
                Accessible.name: "Main screen"
            }
        }

        SettingRow {
            visible: backend.screens.length > 1 && !!page.cur
            title: "Use this screen"
            description: "Turn it off to leave it dark while it stays plugged in."
            QQC2.Switch {
                checked: !!page.cur && page.val(page.cur, "enabled")
                // never turn off the last screen that's on
                enabled: !checked || page.enabledScreens().length > 1
                onToggled: {
                    var ch = { enabled: checked }
                    if (checked) {
                        // put it to the right of everything else
                        var right = 0
                        page.enabledScreens().forEach(function (s) { var g = page.geo(s); right = Math.max(right, g.x + g.w) })
                        ch.x = right; ch.y = 0
                    }
                    page.setEdit(page.cur.name, ch)
                }
                Accessible.name: "Use this screen"
            }
        }

        Kirigami.Heading { text: "All screens"; level: 4; Layout.topMargin: Kirigami.Units.largeSpacing }
        SettingRow {
            title: "Allow screen tearing in full-screen games"
            description: "Cuts input lag to the minimum, at the cost of an occasional visible tear. Changes straight away."
            QQC2.Switch {
                checked: backend.tearing
                onToggled: backend.setTearing(checked)
                Accessible.name: "Allow screen tearing in full-screen games"
            }
        }
    }

    function otherPrimary() {
        for (var n in edits) if (edits[n].primary && n !== selected) return true
        return false
    }
    function makePrimary(name) {
        var all = JSON.parse(JSON.stringify(edits))
        for (var n in all) delete all[n].primary
        all[name] = Object.assign(all[name] || {}, { primary: true })
        edits = all
    }
}
