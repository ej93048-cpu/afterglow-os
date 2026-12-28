// Halflight Dusk: a still sunset, and a full-width taskbar with Start and the apps in the middle.
//
//   Performance  (music)                 Start  pinned & open apps                 (downloads)  tray  settings  clock  bell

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
bar.height = Math.max(48, 2 * Math.ceil(gridUnit * 2.7 / 2));
bar.floating = false;
bar.hiding = "none";
bar.opacity = "translucent";

// The left corner: performance stays visible; music only appears while playing.
bar.addWidget("org.halflight.performance");
bar.addWidget("org.afterglow.nowplaying");
// The two spacers keep what is between them in the middle of the screen.
bar.addWidget("org.kde.plasma.panelspacer");

var start = bar.addWidget("org.afterglow.launcher");
start.currentConfigGroup = ["Shortcuts"];
start.writeConfig("global", "Alt+F1");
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
bar.addWidget("org.kde.plasma.panelspacer");

// These take no room until a controller runs low or a game downloads. Clips shows its
// message at the top of the screen, over the game you just clipped.
bar.addWidget("org.afterglow.controllers");
bar.addWidget("org.afterglow.downloads");
bar.addWidget("org.afterglow.clips");

if (["ja", "ko", "zh_CN", "zh_TW", "vi", "th", "hi"].indexOf(languageId) != -1) {
    bar.addWidget("org.kde.plasma.kimpanel");
}
// The control centre shows network and volume, so the tray keeps its own under its arrow.
var trayApplet = bar.addWidget("org.kde.plasma.systemtray");
// Plasma 6.8+ keeps the tray's settings on the tray widget itself; older Plasma used a
// separate inner container.
var trayInner = trayApplet.readConfig("SystrayContainmentId");
var tray = (trayInner && desktopById(trayInner)) || trayApplet;
tray.currentConfigGroup = ["General"];
tray.writeConfig("hiddenItems", ["org.kde.plasma.networkmanagement", "org.kde.plasma.volume",
                                 "org.kde.plasma.bluetooth", "org.kde.plasma.battery"]);
// Our own notifications (last on the bar) take the place of KDE's in the tray.
var kdeNotes = "org.kde.plasma.notifications";
function list(key) { var v = tray.readConfig(key, ""); return (Array.isArray(v) ? v : String(v).split(",")).filter(function (i) { return i !== ""; }); }
var known = list("knownItems");
tray.writeConfig("knownItems", known.indexOf(kdeNotes) < 0 ? known.concat([kdeNotes]) : known);
tray.writeConfig("extraItems", list("extraItems").filter(function (i) { return i !== kdeNotes; }));
var controls = bar.addWidget("org.afterglow.quicksettings");
controls.currentConfigGroup = ["Shortcuts"];
controls.writeConfig("global", "Meta+C");
var clock = bar.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("dateDisplayFormat", 2);   // date under the time
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("fontFamily", "Geist");
clock.writeConfig("fontWeight", 500);
clock.writeConfig("fontSize", 10);
var bell = bar.addWidget("org.afterglow.notifications");
bell.currentConfigGroup = ["Shortcuts"];
bell.writeConfig("global", "Meta+N");

