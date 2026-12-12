// Afterglow OS 27.03.5: move to the Ember Line, one bar along the bottom of the screen:
//
//   ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ the horizon ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
//   Welcome Ed              ( Afterglow menu )  pinned & open apps         quick settings  tray  clock
//
// It replaces whichever Afterglow taskbar a screen has: the Horizon bar along the top with
// its app island at the bottom (27.02.9 to 27.03.4), the islands (27.02), or the older
// one-piece taskbar. The bar holding Start becomes the Ember Line, so the Start menu keeps
// its pinned apps and shortcut; Afterglow's other taskbars on that screen go, and what they
// held comes back on the Ember Line. Pinned taskbar apps, hidden and shown tray icons,
// clock settings and the input method panel are kept.
//
// Left alone: a screen whose bar holding Start has any widget Afterglow didn't put there,
// or that has another bottom panel of the user's own (two bars would stack), and a bar
// that is already the Ember Line. Plasma runs this once per user, before the bars are
// drawn, in no fixed order with the other updates; afterglow-islands.js and
// afterglow-horizon.js now do nothing, and the Horizon bar tidy-ups only touch top bars.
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
var SPACER = "org.kde.plasma.panelspacer";

function types(p) { return p.widgets().map(function (w) { return w.type; }); }
function onlyOurs(p) { return types(p).every(function (t) { return ours.indexOf(t) >= 0; }); }
function isEmberLine(p) {
    p.currentConfigGroup = ["Afterglow"];
    return p.readConfig("layout") == "ember-line";
}
function isTasks(t) { return t == "org.kde.plasma.icontasks" || t == "org.kde.plasma.taskmanager"; }
function trayConfig(applet) {
    var inner = applet.readConfig("SystrayContainmentId");
    var t = (inner && desktopById(inner)) || applet;
    t.currentConfigGroup = ["General"];
    return t;
}
function hasValue(v) { return v !== undefined && v !== null && v !== ""; }

var gone = {};   // taskbars already folded into an Ember Line
panels().forEach(function (home) {
    if (gone[home.id]) return;
    if (types(home).indexOf("org.afterglow.launcher") < 0) return;
    if (home.location != "top" && home.location != "bottom") return;
    if (isEmberLine(home) || !onlyOurs(home)) return;
    var screen = home.screen;
    var mine = panels().filter(function (p) { return p.screen == screen && p.id != home.id && !gone[p.id]; });
    // Afterglow's other taskbars on this screen: top or bottom, holding only our widgets.
    var others = mine.filter(function (p) {
        return (p.location == "top" || p.location == "bottom") && p.widgets().length > 0 && onlyOurs(p);
    });
    // Another bottom panel of the user's own: leave the screen as it is.
    if (mine.some(function (p) { return p.location == "bottom" && others.indexOf(p) < 0; })) return;

    // Remember what the user set before anything moves. The app island's apps win over a
    // second task manager elsewhere.
    var launchers = null, launchersFromDock = false, hidden = null, shown = null;
    var kimpanel = false, clock = {};
    [home].concat(others).forEach(function (p) {
        p.widgets().forEach(function (w) {
            if (isTasks(w.type)) {
                w.currentConfigGroup = ["General"];
                var l = w.readConfig("launchers");
                var fromDock = p.id != home.id && p.location == "bottom";
                if (hasValue(l) && (!launchers || (fromDock && !launchersFromDock))) {
                    launchers = l;
                    launchersFromDock = fromDock;
                }
            } else if (w.type == "org.kde.plasma.systemtray") {
                var t = trayConfig(w);
                var h = t.readConfig("hiddenItems"), s = t.readConfig("shownItems");
                if (hasValue(h) && hidden === null) hidden = h;
                if (hasValue(s) && shown === null) shown = s;
            } else if (w.type == "org.kde.plasma.digitalclock") {
                w.currentConfigGroup = ["Appearance"];
                clockKeys.forEach(function (k) {
                    var v = w.readConfig(k);
                    if (hasValue(v) && !(k in clock)) clock[k] = v;
                });
            } else if (w.type == "org.kde.plasma.kimpanel") {
                kimpanel = true;
            }
        });
    });

    others.forEach(function (p) { gone[p.id] = true; p.remove(); });

    // The bar holding Start, down to Welcome and Start; the rest is added back in order.
    var start = null, welcome = null;
    home.widgets().forEach(function (w) {
        if (w.type == "org.afterglow.launcher" && !start) {
            start = w;
            w.currentConfigGroup = ["General"];
            w.writeConfig("showSearch", false);
        } else if (w.type == "org.afterglow.welcome" && !welcome) {
            welcome = w;
        } else {
            w.remove();
        }
    });
    home.location = "bottom";
    home.alignment = "center";
    home.lengthMode = "fill";
    home.height = Math.max(48, 2 * Math.ceil(gridUnit * 2.8 / 2));
    home.floating = false;
    home.hiding = "none";
    home.currentConfigGroup = ["Afterglow"];
    home.writeConfig("layout", "ember-line");

    // Order: Welcome, pills, spacer, Start, apps, spacer, status. Kept widgets come first
    // in the bar's saved order, so the order is written out below; the bar reads it when
    // it loads, after this script.
    if (!welcome) welcome = home.addWidget("org.afterglow.welcome");
    var order = [welcome.id];
    pills.forEach(function (t) { order.push(home.addWidget(t).id); });
    order.push(home.addWidget(SPACER).id);
    order.push(start.id);
    var tasks = home.addWidget("org.kde.plasma.icontasks");
    if (launchers) {
        tasks.currentConfigGroup = ["General"];
        tasks.writeConfig("launchers", launchers);
    }
    order.push(tasks.id);
    order.push(home.addWidget(SPACER).id);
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
    c.writeConfig("fontFamily", "Geist");
    c.writeConfig("fontWeight", 500);
    c.writeConfig("fontStyleName", "Medium");
    c.writeConfig("boldText", false);
    c.writeConfig("italicText", false);
    c.writeConfig("fontSize", 10);
    c.writeConfig("dateDisplayFormat", 1);   // date beside the time
    for (var k in clock) c.writeConfig(k, clock[k]);
});
