#!/usr/bin/python3
"""Make Halflight's system sounds: make-sounds.py (needs numpy and ffmpeg)

Soft mallet notes with a little breath and a roomy echo, synthesised here from sine waves and
noise. They replace the shared Afterglow sounds of the same names.
"""
import subprocess
import wave
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np

OUT = Path(__file__).resolve().parent.parent / "overlay/usr/share/sounds/afterglow"
RATE = 48000
random = np.random.default_rng(4)
STEPS = {"C": -9, "C#": -8, "D": -7, "Eb": -6, "E": -5, "F": -4, "F#": -3, "G": -2, "G#": -1, "A": 0, "Bb": 1, "B": 2}


def pitch(name):
    return 440 * 2 ** ((STEPS[name[:-1]] + 12 * (int(name[-1]) - 4)) / 12)


def times(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(seconds, low, high):
    x = random.standard_normal(int(seconds * RATE))
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(np.fft.rfft(x) * (1 / (1 + (f / high) ** 4)) * (1 - 1 / (1 + (f / low) ** 4)), len(x))


def mix(out, start, sound, level=1.0):
    if sound.ndim == 1:
        sound = np.stack([sound, sound]) * np.sqrt(.5)
    at = int(start * RATE)
    size = min(sound.shape[1], out.shape[1] - at)
    out[:, at:at + size] += level * sound[:, :size]


def note(name, length, bright):
    """A soft mallet on something hollow."""
    t, f, sides = times(length), pitch(name), []
    for detune, phase in ((-.0009, 0), (.0009, .6)):
        q = 2 * np.pi * f * (1 + detune) * t
        s = np.sin(q + phase) * np.exp(-t * 4.2 / length)
        s += .24 * bright * np.sin(2 * q) * np.exp(-t * 8 / length)
        s += .09 * bright * np.sin(3 * q + phase) * np.exp(-t * 13 / length)
        if f * 5.4 < 9000:
            s += .10 * bright * np.sin(5.4 * q) * np.exp(-t * 45)
        size = min(int(.09 * RATE), len(t))
        s[:size] += .11 * (noise(.09, f * 1.2, f * 3) * np.sin(np.pi * np.arange(int(.09 * RATE)) / int(.09 * RATE)) ** 2)[:size]
        sides.append(s)
    s, start, end = np.stack(sides), int(.009 * RATE), min(int(.1 * RATE), len(t) // 2)
    s[:, :start] *= np.linspace(0, 1, start) ** .7
    s[:, -end:] *= np.linspace(1, 0, end)
    return s


def notes(names, step=0.0, length=1.3, bright=1.0):
    """Notes one after another; "E4+B4" is two at once."""
    def play(out):
        for i, group in enumerate(names):
            for name in group.split("+"):
                mix(out, .01 + i * step, note(name, length, bright))
    return play


def halo(names, length, level):
    """The slow light behind a longer sound."""
    def play(out):
        t = times(length)
        swell = np.clip(t / (.28 * length), 0, 1) ** 1.5 * np.clip((length - t) / (.7 * length), 0, 1) ** 2
        s = np.zeros((2, len(t)))
        for i, name in enumerate(names):
            q = 2 * np.pi * pitch(name) * t
            for side, detune in enumerate((-.0015, .0015)):
                s[side] += np.sin(q * (1 + detune) + i) + .25 * np.sin(2 * q + side) + .12 * np.sin(3.003 * q + 2 * side)
        mix(out, 0, s * swell / len(names), level=level)
    return play


def shutter(level):
    def play(out):
        for start, part in ((.01, 1), (.085, .7)):
            mix(out, start, noise(.05, 1200, 7000) * np.exp(-times(.05) * 110), level=level * part)
    return play


def rustle(out):
    s = noise(.55, 500, 3000)
    mix(out, .01, s * np.sin(np.pi * np.linspace(0, 1, len(s)) ** .6) ** 1.5, level=.8)


def room(out, seconds=1.5, level=.42):
    t = times(seconds)
    for side in range(2):
        f = np.fft.rfftfreq(len(t), 1 / RATE)
        echo = np.fft.irfft(np.fft.rfft(random.standard_normal(len(t))) / (1 + (f / 5200) ** 4), len(t)) * np.exp(-t * 6 / seconds)
        echo /= np.sqrt((echo ** 2).sum())
        size = out.shape[1] + len(t)
        out[side] += level * np.fft.irfft(np.fft.rfft(out[side], size) * np.fft.rfft(echo, size), size)[:out.shape[1]]


SIGN_IN = (4.0, .55, halo(["E3", "B3", "F#4"], 3.6, .55), notes(["E4+B4", "F#4", "B4", "G#5"], .21, 2.4))
DONE = (2.1, .46, halo(["E4", "B4"], 1.6, .25), notes(["E5", "G#5", "B5"], .10, 1.3))
WARNING = (1.7, .50, notes(["F#5", "C#5+F#4"], .17, 1.1))
ERROR = (1.9, .55, notes(["C#4+G4", "A3+E4"], .18, 1.3, .6))
FAILED = (1.7, .50, notes(["B4", "G4"], .16, 1.1, .7))
PLUGGED = (1.2, .42, notes(["E5", "B5"], .09, .75))
UNPLUGGED = (1.2, .40, notes(["B5", "E5"], .09, .75, .7))

# How long, how loud, and what plays.
SOUNDS = {
    "desktop-login": SIGN_IN,
    "theme-demo": SIGN_IN,
    "desktop-logout": (3.4, .48, halo(["E3", "B3"], 2.8, .5), notes(["G#5", "F#5", "B4", "E4"], .19, 1.9)),
    "message-new-instant": (1.7, .42, notes(["B4+F#5", "G#5"], .12, 1.1)),
    "message-new-email": (1.7, .42, notes(["B4+E5", "F#5"], .12, 1.1)),
    "message-sent-instant": (.9, .32, notes(["G#5"], 0, .6, .6)),
    "message-highlight": (1.7, .44, notes(["B4+F#5", "B5"], .12, 1.1)),
    "message-attention": (1.8, .46, notes(["G#5", "B4+F#5", "G#5"], .13, 1.0)),
    "dialog-information": (1.4, .40, notes(["E5+B5"], 0, 1.0, .8)),
    "dialog-question": (1.6, .42, notes(["E5", "F#5+B4"], .13, 1.0)),
    "dialog-warning": WARNING,
    "dialog-warning-auth": (1.6, .46, notes(["C#5", "F#4+B4"], .15, 1.0)),
    "dialog-error": ERROR,
    "dialog-error-serious": ERROR,
    "dialog-error-critical": (2.2, .58, notes(["C#4+G4", "A3+E4", "G3+C#4"], .18, 1.3, .6)),
    "bell": (.9, .36, notes(["B4"], 0, .6, .6)),
    "bell-window-system": (.9, .36, notes(["F#4"], 0, .6, .6)),
    "completion-success": DONE,
    "outcome-success": DONE,
    "complete-media-burn": DONE,
    "completion-partial": (1.8, .42, notes(["E5", "F#5"], .11, 1.1)),
    "completion-fail": FAILED,
    "outcome-failure": FAILED,
    "complete-media-error": FAILED,
    "device-added": PLUGGED,
    "device-removed": UNPLUGGED,
    "service-login": (1.2, .34, notes(["F#5", "B5"], .09, .7, .7)),
    "service-logout": (1.2, .34, notes(["B5", "F#5"], .09, .7, .6)),
    "power-plug": (1.3, .42, notes(["B4", "E5+G#5"], .10, .85)),
    "power-unplug": (1.3, .40, notes(["E5+G#5", "B4"], .10, .85, .7)),
    "battery-low": (1.6, .48, notes(["F#5", "F#5"], .24, .9, .7)),
    "battery-caution": (1.9, .52, notes(["F#5", "C#5", "F#5", "C#5"], .18, .9, .7)),
    "battery-full": (1.7, .40, notes(["B4", "E5", "B5"], .10, 1.0)),
    "audio-volume-change": (.5, .26, notes(["B5"], 0, .24, .5)),
    "button-pressed": (.25, .20, notes(["B5"], 0, .1, .3)),
    "button-pressed-modifier": (.25, .20, notes(["F#5"], 0, .1, .3)),
    "alarm-clock-elapsed": (3.4, .56, notes(["E5", "G#5", "B5", "E5+B4", "E5", "G#5", "B5", "E5+B4"], .24, 1.2)),
    "phone-incoming-call": (3.0, .52, notes(["B4+F#5", "G#5", "B4+F#5", "G#5", "E5+B5"], .28, 1.2)),
    "screen-capture": (.9, .38, shutter(.7), notes(["F#6"], 0, .4, .3)),
    "trash-empty": (1.0, .34, rustle),
}


def main():
    (OUT / "stereo").mkdir(parents=True, exist_ok=True)
    (OUT / "index.theme").write_text(
        "[Sound Theme]\nName=Halflight\nComment=Soft, airy notes for Halflight OS\n"
        "Inherits=freedesktop\nDirectories=stereo\n\n[stereo]\nOutputProfile=stereo\n")
    with TemporaryDirectory() as folder:
        for name, (length, level, *parts) in SOUNDS.items():
            out = np.zeros((2, int(length * RATE)))
            for part in parts:
                part(out)
            room(out)
            out *= level / np.abs(out).max()
            end = min(int(.06 * RATE), out.shape[1] // 3)
            out[:, -end:] *= np.linspace(1, 0, end)
            with wave.open(f"{folder}/{name}.wav", "wb") as w:
                w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
                w.writeframes((out.T * 32767).astype("<i2").tobytes())
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", f"{folder}/{name}.wav", "-c:a", "libvorbis", "-q:a", "5",
                            "-map_metadata", "-1", "-fflags", "+bitexact", OUT / f"stereo/{name}.oga"], check=True)


main()
