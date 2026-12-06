// Afterglow OS 27.01.3: add Afterglow Downloads (a pill above the taskbar while a game
// downloads or the OS updates) to taskbars set up before it existed. Plasma runs this
// once per user.
panels().forEach(function (panel) {
    if (panel.location != "bottom") return;
    if (panel.widgets("org.afterglow.downloads").length > 0) return;
    panel.addWidget("org.afterglow.downloads");
});
