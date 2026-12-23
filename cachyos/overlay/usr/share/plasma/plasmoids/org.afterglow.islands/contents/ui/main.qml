/*
 * Halflight Islands: a gap in the taskbar. Whatever sits between two gaps shares one floating
 * island. The first gap switches off the taskbar's own background and draws the islands
 * behind the other widgets; every gap only takes room when there is an island on both sides,
 * so the "happening now" island comes and goes with what it holds.
 *
 * Remove the gaps and the taskbar gets its normal background back.
 */
import QtQuick
import QtQuick.Layouts
import QtQml
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property int gap: 10                                  // between two islands
    readonly property int pad: Kirigami.Units.smallSpacing * 2     // between an island's edge and its widgets

    readonly property bool horizontal: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
    readonly property bool editing: !!Plasmoid.containment && !!Plasmoid.containment.corona
                                    && Plasmoid.containment.corona.editMode

    // The taskbar puts each widget in a container, side by side in one layout.
    readonly property Item cell: root.parent
    readonly property Item row: cell ? cell.parent : null

    function isGap(c) { return c.applet.plasmoid.pluginName === Plasmoid.pluginName; }
    // Every widget's container, in order. Bindings that call this follow all of them.
    function cells() {
        if (!row) return [];
        const found = [];
        for (const c of row.children)
            if (c && c.applet && c.applet.plasmoid) found.push(c);
        return found.sort((a, b) => a.index - b.index);
    }
    readonly property var ordered: cells()
    readonly property bool first: {
        for (const c of ordered) if (isGap(c)) return c === cell;
        return false;
    }
    // Is there anything to the left at all, and between here and the next gap?
    readonly property bool needed: {
        const at = ordered.indexOf(cell);
        let before = false, after = false;
        for (let i = 0; i < at; i++) before = before || (!isGap(ordered[i]) && ordered[i].visible);
        for (let i = at + 1; i < ordered.length && !isGap(ordered[i]); i++) after = after || ordered[i].visible;
        return before && after;
    }
    Plasmoid.status: needed || editing ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    // Plasma 6.8 ignores a compact representation that has no full one beside it.
    preferredRepresentation: fullRepresentation
    fullRepresentation: Item {
        readonly property int room: root.gap + 2 * root.pad - 2 * (root.row ? root.row.columnSpacing : 0)
        implicitWidth: room
        Layout.minimumWidth: room
        Layout.preferredWidth: room
        Layout.maximumWidth: room
    }

    // [{x, width}] of every island, in the layout's coordinates
    readonly property var islands: {
        if (!first || !horizontal) return [];
        const out = [];
        let current = null;
        for (const c of ordered) {
            if (isGap(c)) { current = null; continue; }
            if (!c.visible || c.width <= 0) continue;
            if (!current) { current = { x: c.x - pad, end: 0 }; out.push(current); }
            current.end = c.x + c.width + pad;
        }
        return out;
    }

    Instantiator {
        model: root.islands.length
        delegate: Rectangle {
            required property int index
            readonly property var place: root.islands[index] || { x: 0, end: 0 }
            parent: root.row ? root.row.parent : null
            z: -1
            x: (root.row ? root.row.x : 0) + place.x
            width: place.end - place.x
            height: parent ? parent.height : 0
            radius: 16
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.95)
            border.width: 1
            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.17)
            Behavior on width { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
        }
    }

    // The taskbar's own background, off while there are islands.
    readonly property bool drawing: first && horizontal
    function dress(on) {
        if (Plasmoid.containment)
            Plasmoid.containment.backgroundHints = on ? PlasmaCore.Types.NoBackground : PlasmaCore.Types.StandardBackground;
    }
    onDrawingChanged: dress(drawing)
    Component.onCompleted: if (drawing) dress(true)
    Component.onDestruction: if (drawing) dress(false)
}
