/*
 * Afterglow window animations (KWin scripted effect).
 *
 *   open:   the window rises slightly from 95% size and fades in, starting bright and
 *           settling to normal, so it seems to light up into place
 *   close:  it brightens and shrinks a little as it fades away
 *   focus:  a quick, soft brightness pulse on the window you switch to
 *   notifications: they drop down out of the Horizon bar (pop-ups sit top right, just
 *           under its sunset line) with a warm flash, and rise back into it when they
 *           go; urgent ones (low battery and the like) glow twice to catch your eye.
 *           KWin's own popup fade still does the fading; this only adds the movement
 *           and the light, so the two never fight over a notification.
 *
 * Together with Breeze's violet shadow (breezerc) this is the "Afterglow" look.
 * Based on KWin's own Scale effect (same rules for which windows get animated).
 */
"use strict";

const blacklist = {
    "ksmserver ksmserver": [],
    "ksmserver-logout-greeter ksmserver-logout-greeter": [],
    "ksplashqml ksplashqml": [],
    "spectacle org.kde.spectacle": ["region-editor"],
};

class AfterglowEffect {
    constructor() {
        effect.configChanged.connect(this.loadConfig.bind(this));
        effect.animationEnded.connect(this.slotAnimationEnded.bind(this));
        effects.windowAdded.connect(this.slotWindowAdded.bind(this));
        effects.windowClosed.connect(this.slotWindowClosed.bind(this));
        effects.windowActivated.connect(this.slotWindowActivated.bind(this));
        effects.windowDataChanged.connect(this.slotWindowDataChanged.bind(this));
        this.loadConfig();
    }

    loadConfig() {
        this.openDuration = animationTime(effect.readConfig("OpenDuration", 280));
        this.closeDuration = animationTime(effect.readConfig("CloseDuration", 200));
        this.pulseDuration = animationTime(effect.readConfig("PulseDuration", 380));
        this.glow = effect.readConfig("Glow", 1.45);          // brightness at the start of opening
        this.pulse = effect.readConfig("Pulse", 1.08);        // brightness of the focus pulse
        this.dropDuration = animationTime(effect.readConfig("DropDuration", 260));
        this.drop = effect.readConfig("Drop", 22);            // px a notification drops from
    }

    static animated(window) {
        if (window.windowClass == "plasmashell plasmashell"
                || window.windowClass == "plasmashell org.kde.plasmashell") {
            return window.hasDecoration;
        }
        const tags = blacklist[window.windowClass];
        if (tags && (tags.length === 0 || tags.includes(window.tag))) {
            return false;
        }
        if (window.hasDecoration) {
            return true;
        }
        if (window.popupWindow || window.lockScreen || window.outline || !window.managed) {
            return false;
        }
        return window.normalWindow || window.dialog;
    }

    setupForcedRoles(window) {
        window.setData(Effect.WindowForceBackgroundContrastRole, true);
        window.setData(Effect.WindowForceBlurRole, true);
    }

    cleanupForcedRoles(window) {
        window.setData(Effect.WindowForceBackgroundContrastRole, null);
        window.setData(Effect.WindowForceBlurRole, null);
    }

    slotAnimationEnded(window, id) {
        this.cleanupForcedRoles(window);
        // forget finished animations, so a later focus pulse isn't skipped
        for (const anim of ["afterglowIn", "afterglowPulse", "afterglowOut", "afterglowDrop"]) {
            if (window[anim] === id) {
                delete window[anim];
            }
        }
        if (window.afterglowAlert) {
            window.afterglowAlert = window.afterglowAlert.filter(a => a !== id);
            if (window.afterglowAlert.length === 0) {
                delete window.afterglowAlert;
            }
        }
    }

    static isNotification(window) {
        return window.notification || window.criticalNotification;
    }

    // A notification drops out of the Horizon bar with a warm flash. Translation and
    // brightness only: KWin's popup fade owns its opacity (and the add/close grabs).
    dropIn(window) {
        window.afterglowDrop = animate({
            window: window,
            curve: QEasingCurve.OutCubic,
            duration: this.dropDuration,
            animations: [
                { type: Effect.Translation, from: { value1: 0, value2: -this.drop } },
                { type: Effect.Brightness, from: this.glow }
            ]
        });
        if (window.criticalNotification) {
            // Two slow glows, once it has landed.
            window.afterglowAlert = [0, 1].map(i => animate({
                window: window,
                curve: QEasingCurve.SineCurve,
                duration: this.pulseDuration * 2,
                delay: this.dropDuration + i * this.pulseDuration * 2,
                animations: [{ type: Effect.Brightness, from: 1.0, to: this.glow }]
            }));
        }
    }

    riseOut(window) {
        for (const anim of ["afterglowDrop", "afterglowAlert"]) {
            if (window[anim]) {
                [].concat(window[anim]).forEach(cancel);
                delete window[anim];
            }
        }
        animate({
            window: window,
            curve: QEasingCurve.InCubic,
            duration: this.closeDuration,
            animations: [{ type: Effect.Translation, to: { value1: 0, value2: -this.drop / 2 } }]
        });
    }

    slotWindowAdded(window) {
        if (AfterglowEffect.isNotification(window)) {
            if (!effects.hasActiveFullScreenEffect && window.visible) {
                this.dropIn(window);
            }
            return;
        }
        if (effects.hasActiveFullScreenEffect || !AfterglowEffect.animated(window) || !window.visible) {
            return;
        }
        if (effect.isGrabbed(window, Effect.WindowAddedGrabRole)) {
            return;
        }
        this.setupForcedRoles(window);
        window.afterglowIn = animate({
            window: window,
            curve: QEasingCurve.OutCubic,
            duration: this.openDuration,
            animations: [
                { type: Effect.Scale, from: 0.95 },
                { type: Effect.Opacity, from: 0 },
                { type: Effect.Brightness, from: this.glow },
                { type: Effect.Translation, from: { value1: 0, value2: 14 } }
            ]
        });
    }

    slotWindowClosed(window) {
        if (AfterglowEffect.isNotification(window)) {
            if (!effects.hasActiveFullScreenEffect && window.visible) {
                this.riseOut(window);
            }
            return;
        }
        if (effects.hasActiveFullScreenEffect || !AfterglowEffect.animated(window)) {
            return;
        }
        if (!window.visible || window.skipsCloseAnimation) {
            return;
        }
        if (effect.isGrabbed(window, Effect.WindowClosedGrabRole)) {
            return;
        }
        for (const anim of ["afterglowIn", "afterglowPulse"]) {
            if (window[anim]) {
                cancel(window[anim]);
                delete window[anim];
            }
        }
        this.setupForcedRoles(window);
        window.afterglowOut = animate({
            window: window,
            curve: QEasingCurve.InCubic,
            duration: this.closeDuration,
            animations: [
                { type: Effect.Scale, to: 0.96 },
                { type: Effect.Opacity, to: 0 },
                { type: Effect.Brightness, to: this.glow }
            ]
        });
    }

    slotWindowActivated(window) {
        if (!window || effects.hasActiveFullScreenEffect || !AfterglowEffect.animated(window)) {
            return;
        }
        // Not while it's still opening, and not for full-screen games and videos.
        if (window.afterglowIn || window.fullScreen || window.minimized) {
            return;
        }
        if (window.afterglowPulse) {
            cancel(window.afterglowPulse);
        }
        window.afterglowPulse = animate({
            window: window,
            curve: QEasingCurve.OutQuad,
            duration: this.pulseDuration,
            animations: [{ type: Effect.Brightness, from: this.pulse, to: 1.0 }]
        });
    }

    slotWindowDataChanged(window, role) {
        if (role == Effect.WindowAddedGrabRole) {
            if (window.afterglowIn && effect.isGrabbed(window, role)) {
                cancel(window.afterglowIn);
                delete window.afterglowIn;
                this.cleanupForcedRoles(window);
            }
        } else if (role == Effect.WindowClosedGrabRole) {
            if (window.afterglowOut && effect.isGrabbed(window, role)) {
                cancel(window.afterglowOut);
                delete window.afterglowOut;
                this.cleanupForcedRoles(window);
            }
        }
    }
}

new AfterglowEffect();
