// Afterglow OS 27.03.1: move Start to the middle of the Horizon bar, right on the bright
// middle of the horizon line, and drop the Search box beside it (typing in the open
// Start menu searches).
//
//   before:  Welcome  Start  [ Search ]  pills          ...        quick settings  tray  clock
//   after:   Welcome  pills          ...   ( Start )   ...        quick settings  tray  clock
//
// Start goes between two stretching spacers, which Plasma sizes so whatever sits between
// them is centred on the whole bar. Start itself is moved, not re-added, so its pinned apps
// and shortcut stay. Only a top bar holding nothing but Afterglow's own widgets is touched;
// a bar that already has Start between two spacers just loses the Search box. Plasma runs
// this once per user, before the bars are drawn, so the new order is written to the bar's
// saved order and read when the bar loads. A Horizon bar made later by afterglow-horizon.js
// is laid out this way already.
var ours = ["org.afterglow.welcome", "org.kde.plasma.panelspacer", "org.afterglow.launcher",
            "org.afterglow.nowplaying", "org.afterglow.controllers", "org.afterglow.downloads",
            "org.afterglow.clips", "org.kde.plasma.kimpanel", "org.afterglow.quicksettings",
            "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock",
            "org.kde.plasma.marginsseparator"];
var SPACER = "org.kde.plasma.panelspacer";

function isStretchSpacer(w) {
    if (w.type != SPACER) return false;
    w.currentConfigGroup = ["General"];
    // A spacer stretches unless it was set not to. Before the bar is drawn, an unset
    // value can read back as undefined, null or "" depending on the Plasma version.
    var e = w.readConfig("expanding");
    return e !== false && e !== "false";
}

panels().forEach(function (bar) {
    if (bar.location != "top") return;
    var widgets = bar.widgets();
    if (!widgets.every(function (w) { return ours.indexOf(w.type) >= 0; })) return;
    var start = null;
    var byId = {};
    widgets.forEach(function (w) {
        byId[w.id] = w;
        if (w.type == "org.afterglow.launcher") start = w;
    });
    if (!start) return;

    start.currentConfigGroup = ["General"];
    start.writeConfig("showSearch", false);

    // The bar's order as it was last drawn; widgets missing from it come last, as Plasma
    // places them.
    bar.currentConfigGroup = ["General"];
    var order = [];
    String(bar.readConfig("AppletOrder") || "").split(";").forEach(function (s) {
        var id = parseInt(s, 10);
        if (byId[id] && order.indexOf(id) < 0) order.push(id);
    });
    widgets.forEach(function (w) { if (order.indexOf(w.id) < 0) order.push(w.id); });

    var at = order.indexOf(start.id);
    var before = at > 0 && isStretchSpacer(byId[order[at - 1]]);
    var after = at < order.length - 1 && isStretchSpacer(byId[order[at + 1]]);
    if (before && after) return;   // already in the middle

    // Start goes just after the first stretching spacer (the one between the pills and
    // the status widgets), with a new spacer after it.
    order.splice(at, 1);
    var first = -1;
    for (var i = 0; i < order.length; i++) {
        if (isStretchSpacer(byId[order[i]])) { first = i; break; }
    }
    if (first < 0) {
        // No spacer at all: put one after Welcome and the pills, i.e. before Quick Settings,
        // the tray or the clock, whichever comes first.
        var status = ["org.kde.plasma.kimpanel", "org.afterglow.quicksettings",
                      "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock"];
        first = order.length;
        for (var j = 0; j < order.length; j++) {
            if (status.indexOf(byId[order[j]].type) >= 0) { first = j; break; }
        }
        order.splice(first, 0, bar.addWidget(SPACER).id);
    }
    order.splice(first + 1, 0, start.id, bar.addWidget(SPACER).id);

    bar.currentConfigGroup = ["General"];
    bar.writeConfig("AppletOrder", order.join(";"));
});
