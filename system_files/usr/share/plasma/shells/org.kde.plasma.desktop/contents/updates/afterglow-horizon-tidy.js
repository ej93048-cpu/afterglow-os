// Afterglow OS 27.03.3: tidy the Horizon bar.
//
// 1. Start back in the middle. On some PCs 27.03.1 didn't recognise the bar's existing
//    spacer as a stretching one and added a second, so Start sat between two spacers on
//    its left and one on its right, about two thirds of the way across. Each side of Start
//    now keeps exactly one stretching spacer (the one next to Start); extra ones go.
// 2. At least 44 px tall. 27.03.2 sized the bar from the grid unit alone, which gives
//    40 px where the grid unit is 16 px.
//
// Only a top bar holding Afterglow's Start button and nothing but Afterglow's own widgets
// is touched. Plasma runs this once per user, before the bars are drawn, so the new order
// is written to the bar's saved order and read when the bar loads.
var ours = ["org.afterglow.welcome", "org.kde.plasma.panelspacer", "org.afterglow.launcher",
            "org.afterglow.nowplaying", "org.afterglow.controllers", "org.afterglow.downloads",
            "org.afterglow.clips", "org.kde.plasma.kimpanel", "org.afterglow.quicksettings",
            "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock",
            "org.kde.plasma.marginsseparator"];
var SPACER = "org.kde.plasma.panelspacer";
var height = Math.max(44, 2 * Math.ceil(gridUnit * 2.4 / 2));

function isStretchSpacer(w) {
    if (w.type != SPACER) return false;
    w.currentConfigGroup = ["General"];
    var e = w.readConfig("expanding");
    return e !== false && e !== "false";
}

panels().forEach(function (bar) {
    if (bar.location != "top") return;
    var widgets = bar.widgets();
    if (!widgets.every(function (w) { return ours.indexOf(w.type) >= 0; })) return;
    var start = null, byId = {};
    widgets.forEach(function (w) {
        byId[w.id] = w;
        if (w.type == "org.afterglow.launcher") start = w;
    });
    if (!start) return;

    if (bar.height < height) bar.height = height;

    // The bar's order as it was last drawn; widgets missing from it come last.
    bar.currentConfigGroup = ["General"];
    var order = [];
    String(bar.readConfig("AppletOrder") || "").split(";").forEach(function (s) {
        var id = parseInt(s, 10);
        if (byId[id] && order.indexOf(id) < 0) order.push(id);
    });
    widgets.forEach(function (w) { if (order.indexOf(w.id) < 0) order.push(w.id); });

    var at = order.indexOf(start.id);
    var keep = function (i) { return i >= 0 && i < order.length && isStretchSpacer(byId[order[i]]); };
    // Only tidy a bar where Start already sits between two stretching spacers.
    if (!keep(at - 1) || !keep(at + 1)) return;
    var drop = [];
    order.forEach(function (id, i) {
        if (i != at - 1 && i != at + 1 && isStretchSpacer(byId[id])) drop.push(id);
    });
    if (drop.length == 0) return;
    drop.forEach(function (id) { byId[id].remove(); });
    order = order.filter(function (id) { return drop.indexOf(id) < 0; });
    bar.currentConfigGroup = ["General"];
    bar.writeConfig("AppletOrder", order.join(";"));
});
