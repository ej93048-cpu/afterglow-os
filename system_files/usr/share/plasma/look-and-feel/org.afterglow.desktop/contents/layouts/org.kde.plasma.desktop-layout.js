// Afterglow OS default desktop: wallpaper + one floating bottom taskbar with centered icons.
//
//   [ Welcome Ed ][ spacer ][ start | pinned & open apps ][ spacer ][ tray | clock ]

var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    var desk = desktopsArray[j];
    // "Afterglow (living)": the Afterglow wallpaper with a slowly breathing glow that
    // follows the time of day. Pick "Image" in wallpaper settings for a still picture.
    desk.wallpaperPlugin = "org.afterglow.living";
}

var panel = new Panel;
panel.location = "bottom";
panel.height = 2 * Math.ceil(gridUnit * 2.6 / 2);
panel.floating = true;
panel.hiding = "none";

// "Welcome <name>" at the far left.
panel.addWidget("org.afterglow.welcome");

// Flexible spacer on each side pushes the start button + apps into the middle.
// With two flexible spacers Plasma centres what's between them on the panel itself,
// so the welcome text and the tray don't push the apps off-centre.
panel.addWidget("org.kde.plasma.panelspacer");

var start = panel.addWidget("org.afterglow.launcher");
start.currentConfigGroup = ["Shortcuts"];
start.writeConfig("global", "Alt+F1");

var tasks = panel.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:steam.desktop",
    "applications:net.lutris.Lutris.desktop",
    "applications:com.brave.Browser.desktop",
    "applications:org.kde.dolphin.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:systemsettings.desktop"
].join(","));

panel.addWidget("org.kde.plasma.panelspacer");

// Now Playing: takes no room on the taskbar; while music plays it shows a glowing pill
// centred just above it.
panel.addWidget("org.afterglow.nowplaying");

// Controller alerts: also no room on the taskbar; a pill when a controller connects or
// its battery runs low.
panel.addWidget("org.afterglow.controllers");

// Downloads: also no room on the taskbar; a pill at the bottom right while a game
// downloads in Steam or an OS update is on its way.
panel.addWidget("org.afterglow.downloads");

if (["ja", "ko", "zh_CN", "zh_TW", "vi", "th", "hi"].indexOf(languageId) != -1) {
    panel.addWidget("org.kde.plasma.kimpanel");
}
// Quick Settings (Wi-Fi, Bluetooth, performance, volume, refresh rate) sits before the
// tray, so the tray doesn't also show its own network/volume/Bluetooth icons (they stay
// one click away under the tray's arrow).
panel.addWidget("org.afterglow.quicksettings");
var trayApplet = panel.addWidget("org.kde.plasma.systemtray");
// Plasma 6.8+ keeps the tray's settings on the tray widget itself; older Plasma used a
// separate inner container.
var trayInner = trayApplet.readConfig("SystrayContainmentId");
var tray = (trayInner && desktopById(trayInner)) || trayApplet;
tray.currentConfigGroup = ["General"];
tray.writeConfig("hiddenItems", ["org.kde.plasma.networkmanagement", "org.kde.plasma.volume",
                                 "org.kde.plasma.bluetooth", "org.kde.plasma.battery"]);

// Compact two-line clock: fixed small font instead of filling the panel height.
var clock = panel.addWidget("org.kde.plasma.digitalclock");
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
panel.addWidget("org.kde.plasma.marginsseparator");
