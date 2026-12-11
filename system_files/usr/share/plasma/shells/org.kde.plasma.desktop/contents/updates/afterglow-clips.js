// Afterglow OS 27.02.7: add Afterglow Clips (the "Clip saved" pill after Meta+Alt+G) to
// taskbars set up before it existed. Plasma runs this once per user.
panels().forEach(function (panel) {
    if (panel.location != "bottom") return;
    if (panel.widgets("org.afterglow.clips").length > 0) return;
    panel.addWidget("org.afterglow.clips");
});
