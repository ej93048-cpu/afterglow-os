// Afterglow OS 27.03.2: a taller Horizon bar. 27.03 made it 1.9 grid units (32 px on most
// screens), which looked cramped next to the Welcome picture, Quick Settings and the clock;
// it's now 2.4 (44 px). Only a top bar holding the Afterglow Start button and still thinner
// than that is changed, so a height someone picked by hand that's taller stays as it is.
// Plasma runs this once per user, in no fixed order with afterglow-horizon.js (which
// already makes new Horizon bars this tall).
var height = Math.max(44, 2 * Math.ceil(gridUnit * 2.4 / 2));
panels().forEach(function (p) {
    if (p.location != "top") return;
    if (p.widgets("org.afterglow.launcher").length == 0) return;
    if (p.height >= height) return;
    p.height = height;
});
