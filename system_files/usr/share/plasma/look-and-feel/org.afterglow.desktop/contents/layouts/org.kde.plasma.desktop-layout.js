// Afterglow OS default desktop: wallpaper + one floating bottom taskbar with centered icons.
//
//   [ Welcome Ed ][ spacer ][ start | pinned & open apps ][ spacer ][ tray | clock ]

var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    var desk = desktopsArray[j];
    desk.wallpaperPlugin = "org.kde.image";
    desk.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desk.writeConfig("Image", "file:///usr/share/wallpapers/Afterglow/");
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
    "applications:org.mozilla.firefox.desktop",
    "applications:org.kde.dolphin.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:systemsettings.desktop"
].join(","));

panel.addWidget("org.kde.plasma.panelspacer");

if (["ja", "ko", "zh_CN", "zh_TW", "vi", "th", "hi"].indexOf(languageId) != -1) {
    panel.addWidget("org.kde.plasma.kimpanel");
}
panel.addWidget("org.kde.plasma.systemtray");

// Compact two-line clock: fixed small font instead of filling the panel height.
var clock = panel.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("fontFamily", "Noto Sans");
clock.writeConfig("fontWeight", 500);        // Qt 6 scale: 400 normal, 500 medium
clock.writeConfig("fontStyleName", "Medium");
clock.writeConfig("boldText", false);
clock.writeConfig("italicText", false);
clock.writeConfig("fontSize", 10);
clock.writeConfig("dateDisplayFormat", 2);   // date below the time

// No show-desktop button: Meta+D does the same thing.
panel.addWidget("org.kde.plasma.marginsseparator");
