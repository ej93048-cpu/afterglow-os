// The live USB desktop: our wallpaper and a taskbar with the installer on it.
var desktopsArray = desktopsForActivity(currentActivity());
for (var j = 0; j < desktopsArray.length; j++) {
    desktopsArray[j].wallpaperPlugin = "org.kde.image";
    desktopsArray[j].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desktopsArray[j].writeConfig("Image", "file:///usr/local/share/halflight/wallpaper.jpg");
}

var bar = new Panel;
bar.location = "bottom";
bar.height = 48;
bar.floating = false;
bar.opacity = "translucent";
bar.addWidget("org.kde.plasma.panelspacer");
var start = bar.addWidget("org.kde.plasma.kickoff");
start.currentConfigGroup = ["General"];
start.writeConfig("icon", "/usr/local/share/halflight/mark.svg");
var tasks = bar.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", ["applications:halflight-install.desktop", "applications:org.kde.dolphin.desktop"]);
bar.addWidget("org.kde.plasma.panelspacer");
bar.addWidget("org.kde.plasma.systemtray");
bar.addWidget("org.kde.plasma.digitalclock");
