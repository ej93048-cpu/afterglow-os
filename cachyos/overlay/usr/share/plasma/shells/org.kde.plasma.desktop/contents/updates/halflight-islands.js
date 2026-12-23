// Halflight 27.04: the plain taskbar becomes the floating islands, for people who already have
// an account. Plasma runs this once per person, and not for new accounts.
//
// Pinned apps, hidden tray icons and the clock's settings stay. A taskbar is left alone when
// it isn't along the bottom, doesn't hold Start, or has a widget Halflight didn't put there.
var ours = ["org.afterglow.launcher", "org.kde.plasma.icontasks", "org.kde.plasma.panelspacer",
            "org.afterglow.controllers", "org.afterglow.downloads", "org.afterglow.clips",
            "org.kde.plasma.kimpanel", "org.afterglow.quicksettings", "org.kde.plasma.systemtray",
            "org.kde.plasma.digitalclock"];
var oldPins = "applications:steam.desktop,applications:net.lutris.Lutris.desktop,applications:com.brave.Browser.desktop,"
            + "applications:org.kde.discover.desktop,applications:org.kde.dolphin.desktop,applications:org.kde.konsole.desktop,"
            + "applications:org.afterglow.Settings.desktop";
var newPins = ["applications:steam.desktop", "applications:com.heroicgameslauncher.hgl.desktop",
               "applications:com.brave.Browser.desktop", "applications:org.kde.dolphin.desktop",
               "applications:com.discordapp.Discord.desktop", "applications:com.anthropic.Claude.desktop",
               "applications:com.protonvpn.www.desktop", "applications:org.kde.discover.desktop"];

panels().forEach(function (bar) {
    var widgets = bar.widgets(), has = {};
    widgets.forEach(function (w) { has[w.type] = w; });
    if (bar.location != "bottom" || !has["org.afterglow.launcher"] || !has["org.kde.plasma.icontasks"]) return;
    if (!widgets.every(function (w) { return ours.indexOf(w.type) >= 0; })) return;

    widgets.forEach(function (w) { if (w.type == "org.kde.plasma.panelspacer") w.remove(); });
    var tasks = has["org.kde.plasma.icontasks"];
    tasks.currentConfigGroup = ["General"];
    if (String(tasks.readConfig("launchers")) == oldPins) tasks.writeConfig("launchers", newPins);

    // Start | apps | what is happening | status
    var order = [];
    function keep(type) { if (has[type]) order.push(has[type].id); }
    function add(type) { order.push(bar.addWidget(type).id); }
    keep("org.afterglow.launcher");
    add("org.afterglow.islands");
    keep("org.kde.plasma.icontasks");
    add("org.afterglow.islands");
    add("org.afterglow.nowplaying");
    ["org.afterglow.controllers", "org.afterglow.downloads", "org.afterglow.clips"].forEach(keep);
    add("org.afterglow.islands");
    ["org.kde.plasma.kimpanel", "org.afterglow.quicksettings", "org.kde.plasma.systemtray",
     "org.kde.plasma.digitalclock"].forEach(keep);
    bar.currentConfigGroup = ["General"];
    bar.writeConfig("AppletOrder", order.join(";"));

    bar.alignment = "center";
    bar.lengthMode = "fit";
    bar.height = Math.max(54, 2 * Math.ceil(gridUnit * 3 / 2));
    bar.floating = true;
    bar.opacity = "translucent";

    var theme = ConfigFile("plasmarc");
    theme.group = "Theme";
    theme.writeEntry("name", "halflight");
});
