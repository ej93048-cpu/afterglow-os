// Afterglow OS default desktop: wallpaper + the Horizon taskbar.
//
//   Welcome Ed                         ( Start )                   quick settings  tray  clock
//   ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ the horizon ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
//
//                                  ( pinned & open apps )
//
// The Horizon bar runs along the top; its bottom edge is a sunset line in the Afterglow
// colours, brightest in the middle (the Plasma style's "north-" frame draws it). The Start
// button sits right on that bright middle, and the Start menu drops from it (typing in the
// open menu searches, so the bar needs no search box). Apps sit on a floating island at the bottom
// that slips away when a window or game touches it, and comes back at the screen edge.

var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    var desk = desktopsArray[j];
    // "Afterglow (living)": the Afterglow wallpaper with a slowly breathing glow that
    // follows the time of day. Pick "Image" in wallpaper settings for a still picture.
    desk.wallpaperPlugin = "org.afterglow.living";
}

// ---- The Horizon bar: who's signed in on the left, Start in the middle, status on the right
var bar = new Panel;
bar.location = "top";
bar.alignment = "center";
bar.lengthMode = "fill";
// 2.4 grid units, and never under 44 px (a 16 px grid unit alone would give 40).
bar.height = Math.max(44, 2 * Math.ceil(gridUnit * 2.4 / 2));
bar.floating = false;
bar.hiding = "none";

bar.addWidget("org.afterglow.welcome");

// Now Playing, controller alerts, downloads and clips take no room on the bar; each
// shows a glowing pill when there's something to show.
bar.addWidget("org.afterglow.nowplaying");
bar.addWidget("org.afterglow.controllers");
bar.addWidget("org.afterglow.downloads");
bar.addWidget("org.afterglow.clips");

// Start between two stretching spacers: Plasma sizes a pair like this so whatever sits
// between them is centred on the whole bar, right where the horizon glows brightest.
bar.addWidget("org.kde.plasma.panelspacer");
var start = bar.addWidget("org.afterglow.launcher");
start.currentConfigGroup = ["General"];
start.writeConfig("showSearch", false);
start.currentConfigGroup = ["Shortcuts"];
start.writeConfig("global", "Alt+F1");
bar.addWidget("org.kde.plasma.panelspacer");

if (["ja", "ko", "zh_CN", "zh_TW", "vi", "th", "hi"].indexOf(languageId) != -1) {
    bar.addWidget("org.kde.plasma.kimpanel");
}
// Quick Settings (Wi-Fi, Bluetooth, performance, volume, refresh rate) sits before the
// tray, so the tray doesn't also show its own network/volume/Bluetooth icons (they stay
// one click away under the tray's arrow).
bar.addWidget("org.afterglow.quicksettings");
var trayApplet = bar.addWidget("org.kde.plasma.systemtray");
// Plasma 6.8+ keeps the tray's settings on the tray widget itself; older Plasma used a
// separate inner container.
var trayInner = trayApplet.readConfig("SystrayContainmentId");
var tray = (trayInner && desktopById(trayInner)) || trayApplet;
tray.currentConfigGroup = ["General"];
tray.writeConfig("hiddenItems", ["org.kde.plasma.networkmanagement", "org.kde.plasma.volume",
                                 "org.kde.plasma.bluetooth", "org.kde.plasma.battery"]);

// Clock on one line, date beside the time, in a fixed small font.
var clock = bar.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("fontFamily", "Inter");
clock.writeConfig("fontWeight", 500);        // Qt 6 scale: 400 normal, 500 medium
clock.writeConfig("fontStyleName", "Medium");
clock.writeConfig("boldText", false);
clock.writeConfig("italicText", false);
clock.writeConfig("fontSize", 10);
clock.writeConfig("dateDisplayFormat", 1);   // date beside the time
// No show-desktop button: Meta+D does the same thing.

// ---- The app island: pinned and open apps, floating at the bottom. "Dodge windows":
// it slips away when a window (or a full-screen game) touches it, and comes back when
// the pointer reaches the bottom edge or nothing covers it.
var dock = new Panel;
dock.location = "bottom";
dock.alignment = "center";
dock.lengthMode = "fit";
dock.height = 2 * Math.ceil(gridUnit * 2.6 / 2);
dock.floating = true;
dock.hiding = "dodgewindows";
var tasks = dock.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:steam.desktop",
    "applications:net.lutris.Lutris.desktop",
    "applications:com.brave.Browser.desktop",
    "applications:org.kde.dolphin.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:systemsettings.desktop"
]);
