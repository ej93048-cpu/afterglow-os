// Halflight Dusk: a still sunset and one plain taskbar.
//
//   A  pinned & open apps ............... (downloads, controllers)  quick settings  tray  clock

var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    var desk = desktopsArray[j];
    desk.wallpaperPlugin = "org.kde.image";
    desk.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desk.writeConfig("Image", "file:///usr/share/wallpapers/HalflightDusk/");
}

var bar = new Panel;
bar.location = "bottom";
bar.lengthMode = "fill";
bar.height = Math.max(44, 2 * Math.ceil(gridUnit * 2.6 / 2));
bar.floating = false;
bar.hiding = "none";
bar.opacity = "opaque";

var start = bar.addWidget("org.afterglow.launcher");
start.currentConfigGroup = ["Shortcuts"];
start.writeConfig("global", "Alt+F1");
var tasks = bar.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:steam.desktop",
    "applications:net.lutris.Lutris.desktop",
    "applications:com.brave.Browser.desktop",
    "applications:org.kde.discover.desktop",
    "applications:org.kde.dolphin.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:org.afterglow.Settings.desktop"
]);
bar.addWidget("org.kde.plasma.panelspacer");

// These take no room until a controller runs low or a game downloads. Clips shows its
// message at the top of the screen, over the game you just clipped.
bar.addWidget("org.afterglow.controllers");
bar.addWidget("org.afterglow.downloads");
bar.addWidget("org.afterglow.clips");

if (["ja", "ko", "zh_CN", "zh_TW", "vi", "th", "hi"].indexOf(languageId) != -1) {
    bar.addWidget("org.kde.plasma.kimpanel");
}
// Quick Settings shows network and volume, so the tray keeps its own under its arrow.
bar.addWidget("org.afterglow.quicksettings");
var trayApplet = bar.addWidget("org.kde.plasma.systemtray");
// Plasma 6.8+ keeps the tray's settings on the tray widget itself; older Plasma used a
// separate inner container.
var trayInner = trayApplet.readConfig("SystrayContainmentId");
var tray = (trayInner && desktopById(trayInner)) || trayApplet;
tray.currentConfigGroup = ["General"];
tray.writeConfig("hiddenItems", ["org.kde.plasma.networkmanagement", "org.kde.plasma.volume",
                                 "org.kde.plasma.bluetooth", "org.kde.plasma.battery"]);
var clock = bar.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("dateDisplayFormat", 1);   // date beside the time
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("fontFamily", "Geist");
clock.writeConfig("fontWeight", 500);
clock.writeConfig("fontSize", 10);
