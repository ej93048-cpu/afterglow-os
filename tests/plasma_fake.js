// A stand-in for Plasma's desktop scripting API, just enough to run Afterglow's layout and
// update scripts outside Plasma. Used by test_taskbar_layout.py.
//
//   node tests/plasma_fake.js '<scenario json>' script.js [script.js ...]
//
// The scenario lists panels: {screen, location, lengthMode, floating, hiding, height,
// config: {group: {key: value}}, widgets: [{type, config: {...}}]}. Prints the panels after
// every script has run, as JSON.
"use strict";
const fs = require("fs");
const vm = require("vm");

const scenario = JSON.parse(process.argv[2]);
let nextId = 1;
const all = [];

class Configurable {
    constructor(config) {
        this.config = JSON.parse(JSON.stringify(config || {}));
        this.currentConfigGroup = ["General"];
    }
    group() {
        const g = this.currentConfigGroup.join("/");
        return (this.config[g] = this.config[g] || {});
    }
    readConfig(key) { return this.group()[key]; }
    writeConfig(key, value) { this.group()[key] = value; }
}

class Widget extends Configurable {
    constructor(panel, type, config) {
        super(config);
        this.panel = panel;
        this.type = type;
        this.id = nextId++;
        this.removed = false;
    }
    remove() {
        this.removed = true;
        this.panel._widgets = this.panel._widgets.filter((w) => w !== this);
    }
}

class Panel extends Configurable {
    constructor(spec) {
        super((spec && spec.config) || {});
        spec = spec || {};
        this.id = nextId++;
        this.screen = spec.screen !== undefined ? spec.screen : 0;
        this.location = spec.location || "bottom";
        this.alignment = spec.alignment || "center";
        this.lengthMode = spec.lengthMode || "fill";
        this.floating = !!spec.floating;
        this.hiding = spec.hiding || "none";
        this.height = spec.height || 44;
        this._widgets = [];
        (spec.widgets || []).forEach((w) => this._widgets.push(new Widget(this, w.type, w.config)));
        this.removed = false;
        all.push(this);
    }
    widgets(type) { return this._widgets.filter((w) => !type || w.type == type); }
    addWidget(type) {
        if (this.removed) throw new Error("addWidget on a removed panel");
        const w = new Widget(this, type);
        this._widgets.push(w);
        return w;
    }
    remove() { this.removed = true; }
}

const desktop = { wallpaperPlugin: "" };
const context = {
    Panel: function () { return new Panel(); },
    panels: () => all.filter((p) => !p.removed),
    desktopById: () => null,
    desktopsForActivity: () => [desktop],
    currentActivity: () => "a",
    gridUnit: scenario.gridUnit || 18,
    languageId: scenario.languageId || "en",
    print: (s) => process.stderr.write(String(s) + "\n"),
};
(scenario.panels || []).forEach((p) => new Panel(p));

for (const file of process.argv.slice(3)) {
    vm.runInNewContext(fs.readFileSync(file, "utf8"), context, { filename: file });
}

console.log(JSON.stringify(all.filter((p) => !p.removed).map((p) => ({
    id: p.id, screen: p.screen, location: p.location, alignment: p.alignment,
    lengthMode: p.lengthMode, floating: p.floating, hiding: p.hiding, height: p.height,
    config: p.config,
    widgets: p._widgets.map((w) => ({ id: w.id, type: w.type, config: w.config })),
}))));
