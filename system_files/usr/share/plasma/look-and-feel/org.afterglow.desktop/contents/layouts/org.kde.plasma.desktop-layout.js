// Afterglow OS default desktop: wallpaper + the "islands" taskbar, three small floating
// bars along the bottom with the desktop showing between them.
//
//   ( Welcome Ed  [logo] [ Search ] )     ( pinned & open apps )     ( quick settings  tray  clock )

var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    var desk = desktopsArray[j];
    // "Afterglow (living)": the Afterglow wallpaper with a slowly breathing glow that
    // follows the time of day. Pick "Image" in wallpaper settings for a still picture.
    desk.wallpaperPlugin = "org.afterglow.living";
}

// One island: a floating bottom panel only as wide as what's on it.
function island(alignment) {
    var p = new Panel;
    p.location = "bottom";
    p.alignment = alignment;
    p.lengthMode = "fit";
    p.height = 2 * Math.ceil(gridUnit * 2.6 / 2);
    p.floating = true;
    p.hiding = "none";
    return p;
}

// ---- Left island: who's signed in, Start and Search
var left = island("left");
left.addWidget("org.afterglow.welcome");
var start = left.addWidget("org.afterglow.launcher");
start.currentConfigGroup = ["General"];
start.writeConfig("showSearch", true);
start.currentConfigGroup = ["Shortcuts"];
start.writeConfig("global", "Alt+F1");

// ---- Centre island: pinned and open apps
var centre = island("center");
var tasks = centre.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:steam.desktop",
    "applications:net.lutris.Lutris.desktop",
    "applications:com.brave.Browser.desktop",
    "applications:org.kde.dolphin.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:systemsettings.desktop"
]);

// Now Playing, controller alerts, downloads and clips take no room on the taskbar; each
// shows a glowing pill when there's something to show.
centre.addWidget("org.afterglow.nowplaying");
centre.addWidget("org.afterglow.controllers");
centre.addWidget("org.afterglow.downloads");
centre.addWidget("org.afterglow.clips");

// ---- Right island: status
var right = island("right");
if (["ja", "ko", "zh_CN", "zh_TW", "vi", "th", "hi"].indexOf(languageId) != -1) {
    right.addWidget("org.kde.plasma.kimpanel");
}
// Quick Settings (Wi-Fi, Bluetooth, performance, volume, refresh rate) sits before the
// tray, so the tray doesn't also show its own network/volume/Bluetooth icons (they stay
// one click away under the tray's arrow).
right.addWidget("org.afterglow.quicksettings");
var trayApplet = right.addWidget("org.kde.plasma.systemtray");
// Plasma 6.8+ keeps the tray's settings on the tray widget itself; older Plasma used a
// separate inner container.
var trayInner = trayApplet.readConfig("SystrayContainmentId");
var tray = (trayInner && desktopById(trayInner)) || trayApplet;
tray.currentConfigGroup = ["General"];
tray.writeConfig("hiddenItems", ["org.kde.plasma.networkmanagement", "org.kde.plasma.volume",
                                 "org.kde.plasma.bluetooth", "org.kde.plasma.battery"]);

// Compact two-line clock: fixed small font instead of filling the panel height.
var clock = right.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("fontFamily", "Inter");
clock.writeConfig("fontWeight", 500);        // Qt 6 scale: 400 normal, 500 medium
clock.writeConfig("fontStyleName", "Medium");
clock.writeConfig("boldText", false);
clock.writeConfig("italicText", false);
clock.writeConfig("fontSize", 10);
clock.writeConfig("dateDisplayFormat", 2);   // date below the time
// No show-desktop button: Meta+D does the same thing.
