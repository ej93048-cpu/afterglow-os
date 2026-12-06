// Afterglow OS 27.02 "Charoite": turn the one-piece Afterglow taskbar into the "islands" taskbar,
// three small floating bars with the desktop showing between them:
//
//   ( Welcome  Start  Search )     ( pinned & open apps )     ( quick settings  tray  clock )
//
// The existing bar becomes the left island, so the Start menu keeps its pinned apps and
// shortcut; the centre island gets the same pinned taskbar apps. A taskbar holding any
// widget Afterglow didn't put there is left alone. Plasma runs this once per user.
var ours = ["org.afterglow.welcome", "org.kde.plasma.panelspacer", "org.afterglow.launcher",
            "org.kde.plasma.icontasks", "org.kde.plasma.taskmanager", "org.afterglow.nowplaying",
            "org.afterglow.controllers", "org.afterglow.downloads", "org.kde.plasma.kimpanel",
            "org.afterglow.quicksettings", "org.kde.plasma.systemtray", "org.kde.plasma.digitalclock",
            "org.kde.plasma.marginsseparator"];

function island(alignment, screen, height) {
    var p = new Panel;
    p.screen = screen;
    p.location = "bottom";
    p.alignment = alignment;
    p.lengthMode = "fit";
    p.height = height;
    p.floating = true;
    p.hiding = "none";
    return p;
}

panels().forEach(function (old) {
    if (old.location != "bottom" || old.lengthMode == "fit") return;
    var widgets = old.widgets();
    var types = widgets.map(function (w) { return w.type; });
    if (types.indexOf("org.afterglow.launcher") < 0) return;
    if (types.some(function (t) { return ours.indexOf(t) < 0; })) return;

    // Remember what the user set before anything moves.
    var launchers = null;
    widgets.forEach(function (w) {
        if (w.type == "org.kde.plasma.icontasks" || w.type == "org.kde.plasma.taskmanager") {
            w.currentConfigGroup = ["General"];
            launchers = w.readConfig("launchers");
        }
    });
    var screen = old.screen, height = old.height;

    // Left island: the old bar, down to Welcome and Start (+ Search).
    widgets.forEach(function (w) {
        if (w.type == "org.afterglow.launcher") {
            w.currentConfigGroup = ["General"];
            w.writeConfig("showSearch", true);
        } else if (w.type != "org.afterglow.welcome") {
            w.remove();
        }
    });
    old.alignment = "left";
    old.lengthMode = "fit";
    old.floating = true;

    // Centre island: apps, plus the pills that take no room.
    var centre = island("center", screen, height);
    var tasks = centre.addWidget("org.kde.plasma.icontasks");
    if (launchers) {
        tasks.currentConfigGroup = ["General"];
        tasks.writeConfig("launchers", launchers);
    }
    centre.addWidget("org.afterglow.nowplaying");
    centre.addWidget("org.afterglow.controllers");
    centre.addWidget("org.afterglow.downloads");

    // Right island: status.
    var right = island("right", screen, height);
    if (types.indexOf("org.kde.plasma.kimpanel") >= 0) right.addWidget("org.kde.plasma.kimpanel");
    right.addWidget("org.afterglow.quicksettings");
    var trayApplet = right.addWidget("org.kde.plasma.systemtray");
    var trayInner = trayApplet.readConfig("SystrayContainmentId");
    var tray = (trayInner && desktopById(trayInner)) || trayApplet;
    tray.currentConfigGroup = ["General"];
    tray.writeConfig("hiddenItems", ["org.kde.plasma.networkmanagement", "org.kde.plasma.volume",
                                     "org.kde.plasma.bluetooth", "org.kde.plasma.battery"]);
    var clock = right.addWidget("org.kde.plasma.digitalclock");
    clock.currentConfigGroup = ["Appearance"];
    clock.writeConfig("autoFontAndSize", false);
    clock.writeConfig("fontFamily", "Inter");
    clock.writeConfig("fontWeight", 500);
    clock.writeConfig("fontStyleName", "Medium");
    clock.writeConfig("boldText", false);
    clock.writeConfig("italicText", false);
    clock.writeConfig("fontSize", 10);
    clock.writeConfig("dateDisplayFormat", 2);
});
