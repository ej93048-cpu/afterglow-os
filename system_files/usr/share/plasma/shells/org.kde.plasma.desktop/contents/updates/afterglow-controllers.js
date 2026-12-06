// Afterglow OS 26.12.7: add Afterglow Controller Alerts (a pill above the taskbar when a
// controller connects or runs low) to taskbars set up before it existed. Plasma runs this
// once per user.
panels().forEach(function (panel) {
    if (panel.location != "bottom") return;
    if (panel.widgets("org.afterglow.controllers").length > 0) return;
    panel.addWidget("org.afterglow.controllers");
});
