// Afterglow OS 27.02.9: turn the islands taskbar (or the older one-piece Afterglow taskbar)
// into the Horizon taskbar:
//
//   Welcome                         ( Start )                     quick settings  tray  clock
//   ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ the horizon ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
//
//                                  ( pinned & open apps )
//
// The bar holding Start becomes the Horizon bar, so the Start menu keeps its pinned apps
// and shortcut. The apps island stays and becomes the app island that slips away when a
// window touches it. Pinned taskbar apps, hidden tray icons and clock settings are kept.
// A screen whose bottom taskbars hold any widget Afterglow didn't put there, or that
// already has a top panel, is left alone. Plasma runs this once per user, in no fixed
// order with the other updates; afterglow-islands.js leaves a taskbar moved to the top alone.
var ours = ["org.afterglow.welcome", "org.kde.plasma.panelspacer", "org.afterglow.launcher",
            "org.kde.plasma.icontasks", "org.kde.plasma.taskmanager", "org.afterglow.nowplaying",
            "org.afterglow.controllers", "org.afterglow.downloads", "org.afterglow.clips",
            "org.kde.plasma.kimpanel", "org.afterglow.quicksettings", "org.kde.plasma.systemtray",
            "org.kde.plasma.digitalclock", "org.kde.plasma.marginsseparator"];
var pills = ["org.afterglow.nowplaying", "org.afterglow.controllers", "org.afterglow.downloads",
             "org.afterglow.clips"];
var clockKeys = ["use24hFormat", "showSeconds", "showDate", "dateFormat", "customDateFormat",
                 "selectedTimeZones", "displayTimezoneFormat", "showLocalTimezone",
                 "lastSelectedTimezone", "wheelChangesTimezone"];

function types(p) { return p.widgets().map(function (w) { return w.type; }); }
function onlyOurs(p) { return types(p).every(function (t) { return ours.indexOf(t) >= 0; }); }
function trayConfig(applet) {
    var inner = applet.readConfig("SystrayContainmentId");
    var t = (inner && desktopById(inner)) || applet;
    t.currentConfigGroup = ["General"];
    return t;
}

panels().forEach(function (home) {
    if (home.location != "bottom") return;
    if (types(home).indexOf("org.afterglow.launcher") < 0) return;
    var screen = home.screen;
    var mine = panels().filter(function (p) { return p.screen == screen; });
    if (mine.some(function (p) { return p.location == "top"; })) return;
    var bottom = mine.filter(function (p) { return p.location == "bottom"; });
    if (!bottom.every(onlyOurs)) return;

    // Remember what the user set before anything moves.
    var launchers = null, hidden = null, shown = null, kimpanel = false, clock = {};
    var dock = null;
    bottom.forEach(function (p) {
        p.widgets().forEach(function (w) {
            if (w.type == "org.kde.plasma.icontasks" || w.type == "org.kde.plasma.taskmanager") {
                w.currentConfigGroup = ["General"];
                launchers = w.readConfig("launchers");
                if (p.id != home.id && !dock) dock = p;
            } else if (w.type == "org.kde.plasma.systemtray") {
                var t = trayConfig(w);
                hidden = t.readConfig("hiddenItems");
                shown = t.readConfig("shownItems");
            } else if (w.type == "org.kde.plasma.digitalclock") {
                w.currentConfigGroup = ["Appearance"];
                clockKeys.forEach(function (k) {
                    var v = w.readConfig(k);
                    if (v !== undefined && v !== null) clock[k] = v;
                });
            } else if (w.type == "org.kde.plasma.kimpanel") {
                kimpanel = true;
            }
        });
    });
    var islandHeight = (dock || home).height;

    // The app island: the islands' apps bar, down to just the apps; or a new one.
    if (dock) {
        dock.widgets().forEach(function (w) {
            if (w.type != "org.kde.plasma.icontasks" && w.type != "org.kde.plasma.taskmanager") w.remove();
        });
    } else {
        dock = new Panel;
        dock.screen = screen;
        var tasks = dock.addWidget("org.kde.plasma.icontasks");
        if (launchers) {
            tasks.currentConfigGroup = ["General"];
            tasks.writeConfig("launchers", launchers);
        }
    }
    dock.location = "bottom";
    dock.alignment = "center";
    dock.lengthMode = "fit";
    dock.height = islandHeight;
    dock.floating = true;
    dock.hiding = "dodgewindows";

    // Every other bottom bar (the status island) goes; its widgets come back on the bar.
    bottom.forEach(function (p) { if (p.id != home.id && p.id != dock.id) p.remove(); });

    // The Horizon bar: the bar with Start on it, down to Welcome and Start. Start goes in
    // the middle (27.03.1), with no search box: typing in the open menu searches.
    var start = null, welcome = null;
    home.widgets().forEach(function (w) {
        if (w.type == "org.afterglow.launcher") {
            start = w;
            w.currentConfigGroup = ["General"];
            w.writeConfig("showSearch", false);
        } else if (w.type == "org.afterglow.welcome") {
            welcome = w;
        } else {
            w.remove();
        }
    });
    home.location = "top";
    home.alignment = "center";
    home.lengthMode = "fill";
    home.height = Math.max(44, 2 * Math.ceil(gridUnit * 2.4 / 2));
    home.floating = false;
    home.hiding = "none";

    // Order: Welcome, pills, spacer, Start, spacer, status. Kept Start comes first in the
    // panel's saved order, so the order is written out below; the panel reads it when its
    // view loads, after this script.
    var order = welcome ? [welcome.id] : [];
    pills.forEach(function (t) { order.push(home.addWidget(t).id); });
    order.push(home.addWidget("org.kde.plasma.panelspacer").id);
    order.push(start.id);
    order.push(home.addWidget("org.kde.plasma.panelspacer").id);
    if (kimpanel) order.push(home.addWidget("org.kde.plasma.kimpanel").id);
    order.push(home.addWidget("org.afterglow.quicksettings").id);
    var trayApplet = home.addWidget("org.kde.plasma.systemtray");
    order.push(trayApplet.id);
    var tray = trayConfig(trayApplet);
    tray.writeConfig("hiddenItems", hidden || ["org.kde.plasma.networkmanagement", "org.kde.plasma.volume",
                                               "org.kde.plasma.bluetooth", "org.kde.plasma.battery"]);
    if (shown) tray.writeConfig("shownItems", shown);
    var c = home.addWidget("org.kde.plasma.digitalclock");
    order.push(c.id);
    home.currentConfigGroup = ["General"];
    home.writeConfig("AppletOrder", order.join(";"));
    c.currentConfigGroup = ["Appearance"];
    c.writeConfig("autoFontAndSize", false);
    c.writeConfig("fontFamily", "Inter");
    c.writeConfig("fontWeight", 500);
    c.writeConfig("fontStyleName", "Medium");
    c.writeConfig("boldText", false);
    c.writeConfig("italicText", false);
    c.writeConfig("fontSize", 10);
    c.writeConfig("dateDisplayFormat", 1);   // date beside the time
    for (var k in clock) c.writeConfig(k, clock[k]);
});
