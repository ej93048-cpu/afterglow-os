// Afterglow OS 26.12.4 (and 27.01): add Afterglow Now Playing (the glowing pill above the taskbar
// while music plays) to taskbars set up before it existed. Plasma runs this once per user.
panels().forEach(function (panel) {
    if (panel.location != "bottom") return;
    if (panel.widgets("org.afterglow.nowplaying").length > 0) return;
    panel.addWidget("org.afterglow.nowplaying");
});
