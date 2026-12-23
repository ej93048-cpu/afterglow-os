// Halflight Dusk: a still sunset, and a taskbar of floating islands in the middle.
//
//   ( Start )  ( pinned & open apps )  ( music, downloads, controllers )  ( status  clock )
//
// The third one is only there while something is happening. org.afterglow.islands is the gap
// between two islands.

var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    var desk = desktopsArray[j];
    desk.wallpaperPlugin = "org.kde.image";
    desk.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desk.writeConfig("Image", "file:///usr/share/wallpapers/HalflightDusk/");
}

var bar = new Panel;
bar.location = "bottom";
bar.alignment = "center";
bar.lengthMode = "fit";
bar.height = Math.max(54, 2 * Math.ceil(gridUnit * 3 / 2));
bar.floating = true;
bar.hiding = "none";
bar.opacity = "translucent";

var start = bar.addWidget("org.afterglow.launcher");
start.currentConfigGroup = ["Shortcuts"];
start.writeConfig("global", "Alt+F1");
bar.addWidget("org.afterglow.islands");
var tasks = bar.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:steam.desktop",
    "applications:com.heroicgameslauncher.hgl.desktop",
    "applications:com.brave.Browser.desktop",
    "applications:org.kde.dolphin.desktop",
    "applications:com.discordapp.Discord.desktop",
    "applications:com.anthropic.Claude.desktop",
    "applications:com.protonvpn.www.desktop",
    "applications:org.kde.discover.desktop"
]);
bar.addWidget("org.afterglow.islands");

// These take no room until music plays, a controller runs low or a game downloads. Clips shows its
// message at the top of the screen, over the game you just clipped.
bar.addWidget("org.afterglow.nowplaying");
bar.addWidget("org.afterglow.controllers");
bar.addWidget("org.afterglow.downloads");
bar.addWidget("org.afterglow.clips");
bar.addWidget("org.afterglow.islands");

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
