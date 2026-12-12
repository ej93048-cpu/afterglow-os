// Afterglow OS default desktop: wallpaper + the Ember Line taskbar.
//
//   ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ the horizon ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
//   Welcome Ed              ( Afterglow menu )  pinned & open apps         quick settings  tray  clock
//
// One bar along the bottom of the screen, on frosted glass. Its top edge is the Afterglow
// sunset line, brightest in the middle (the Plasma style's "south-" frame draws it), and
// it lights up above each open app. Start and the apps sit together in the middle; the
// Start menu rises from the glow above them (typing in the open menu searches, so the bar
// needs no search box). The corner on the left says Welcome, and turns into a pill while
// music plays, a game downloads or a controller needs charging.

var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    var desk = desktopsArray[j];
    // "Afterglow (living)": the Afterglow wallpaper with a slowly breathing glow that
    // follows the time of day. Pick "Image" in wallpaper settings for a still picture.
    desk.wallpaperPlugin = "org.afterglow.living";
}

// ---- The Ember Line
var bar = new Panel;
bar.location = "bottom";
bar.alignment = "center";
bar.lengthMode = "fill";
// 2.8 grid units, and never under 48 px.
bar.height = Math.max(48, 2 * Math.ceil(gridUnit * 2.8 / 2));
bar.floating = false;
bar.hiding = "none";
// Marks the bar as the Ember Line, so older taskbar upgrades leave it alone.
bar.currentConfigGroup = ["Afterglow"];
bar.writeConfig("layout", "ember-line");

// Welcome, with the pills right after it: Now Playing, downloads and controller alerts take
// no room until they have something to show, and then take Welcome's place. Clips shows
// its pill at the top of the screen instead, over the game you just clipped.
bar.addWidget("org.afterglow.welcome");
bar.addWidget("org.afterglow.nowplaying");
bar.addWidget("org.afterglow.controllers");
bar.addWidget("org.afterglow.downloads");
bar.addWidget("org.afterglow.clips");

// Start and the apps between two stretching spacers: Plasma sizes a pair like this so
// whatever sits between them is centred on the whole bar, under the brightest part of the line.
bar.addWidget("org.kde.plasma.panelspacer");
var start = bar.addWidget("org.afterglow.launcher");
start.currentConfigGroup = ["General"];
start.writeConfig("showSearch", false);
start.currentConfigGroup = ["Shortcuts"];
start.writeConfig("global", "Alt+F1");
var tasks = bar.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:steam.desktop",
    "applications:net.lutris.Lutris.desktop",
    "applications:com.brave.Browser.desktop",
    "applications:org.kde.dolphin.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:org.afterglow.Settings.desktop"
]);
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
clock.writeConfig("fontFamily", "Geist");
clock.writeConfig("fontWeight", 500);        // Qt 6 scale: 400 normal, 500 medium
clock.writeConfig("fontStyleName", "Medium");
clock.writeConfig("boldText", false);
clock.writeConfig("italicText", false);
clock.writeConfig("fontSize", 10);
clock.writeConfig("dateDisplayFormat", 1);   // date beside the time
// No show-desktop button: Meta+D does the same thing.
