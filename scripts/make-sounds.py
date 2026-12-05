#!/usr/bin/env python3
"""Generate the Afterglow sound theme: soft, warm chimes synthesised from scratch.

Every sound is built from sine "bell" voices (a few quiet overtones, soft attack,
long exponential tail) plus a light stereo echo, so they sit gently on top of games
and music. Needs ffmpeg (in the OS image):

    podman run --rm -v "$PWD":/src:Z -w /src localhost/afterglow:latest python3 scripts/make-sounds.py
"""
import array
import math
import random
import subprocess
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "system_files/usr/share/sounds/afterglow"
RATE = 48000

# Note frequencies (equal temperament, A4 = 440 Hz)
def n(name):
    names = {"C": -9, "C#": -8, "Db": -8, "D": -7, "D#": -6, "Eb": -6, "E": -5, "F": -4,
             "F#": -3, "Gb": -3, "G": -2, "G#": -1, "Ab": -1, "A": 0, "A#": 1, "Bb": 1, "B": 2}
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((names[pitch] + 12 * (octave - 4)) / 12)


def bell(buf, t0, freq, dur, amp, attack=0.008, bright=1.0, pan=0.0):
    """Add one soft bell voice to a stereo buffer (list of [L, R])."""
    partials = [(1.0, 1.0), (2.0, 0.28 * bright), (3.01, 0.10 * bright), (4.2, 0.04 * bright)]
    start = int(t0 * RATE)
    length = int(dur * RATE)
    lg, rg = math.cos((pan + 1) * math.pi / 4), math.sin((pan + 1) * math.pi / 4)
    for i in range(length):
        idx = start + i
        if idx >= len(buf):
            break
        t = i / RATE
        env = min(1.0, t / attack) * math.exp(-t * 4.2 / dur)
        s = 0.0
        for mult, a in partials:
            # higher overtones fade faster: warm, not tinny
            s += a * math.exp(-t * mult * 1.6 / dur) * math.sin(2 * math.pi * freq * mult * t)
        s *= amp * env
        buf[idx][0] += s * lg
        buf[idx][1] += s * rg


def pad(buf, t0, freqs, dur, amp):
    """Slow swell of soft detuned sines (the 'glow' under the login chime)."""
    start = int(t0 * RATE)
    for i in range(int(dur * RATE)):
        idx = start + i
        if idx >= len(buf):
            break
        t = i / RATE
        env = math.sin(math.pi * min(1.0, t / dur)) ** 2
        s = 0.0
        for f in freqs:
            s += math.sin(2 * math.pi * f * t) + 0.6 * math.sin(2 * math.pi * f * 1.003 * t + 1.0)
        s *= amp * env / len(freqs)
        buf[idx][0] += s
        buf[idx][1] += s * 0.96


def noise_sweep(buf, t0, dur, amp, rising=True):
    """Filtered noise 'whoosh' (trash, screenshot)."""
    rnd = random.Random(7)
    lp = 0.0
    start = int(t0 * RATE)
    for i in range(int(dur * RATE)):
        t = i / RATE
        x = t / dur
        cutoff = 0.02 + 0.25 * (x if rising else 1 - x)
        lp += cutoff * (rnd.uniform(-1, 1) - lp)
        env = math.sin(math.pi * x) ** 1.5
        idx = start + i
        if idx < len(buf):
            buf[idx][0] += lp * amp * env
            buf[idx][1] += lp * amp * env * (0.8 + 0.2 * x)


def echo(buf, delay=0.13, feedback=0.32, mix=0.35):
    """Ping-pong echo for a sense of space."""
    d = int(delay * RATE)
    out = [[l, r] for l, r in buf]
    for i in range(d, len(out)):
        out[i][0] += mix * out[i - d][1] * feedback * 2
        out[i][1] += mix * out[i - d][0] * feedback * 2
    return out


def render(name, length, build, gain=0.9):
    buf = [[0.0, 0.0] for _ in range(int(length * RATE))]
    build(buf)
    buf = echo(buf)
    peak = max(max(abs(l), abs(r)) for l, r in buf) or 1.0
    scale = gain / peak
    # short fade-out so nothing clicks at the end
    fade = int(0.05 * RATE)
    data = array.array("h")
    for i, (l, r) in enumerate(buf):
        f = min(1.0, (len(buf) - i) / fade)
        data.append(int(max(-1, min(1, l * scale * f)) * 32767))
        data.append(int(max(-1, min(1, r * scale * f)) * 32767))
    with tempfile.NamedTemporaryFile(suffix=".wav") as tmp:
        with wave.open(tmp.name, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(data.tobytes())
        dest = OUT / "stereo" / f"{name}.oga"
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp.name, "-c:a", "libvorbis",
                        "-q:a", "4", "-map_metadata", "-1", "-fflags", "+bitexact", str(dest)], check=True)
    print(dest.relative_to(ROOT))


def seq(notes, step, dur, amp, bright=1.0, spread=0.5):
    """Notes one after another, panned gently left to right."""
    def build(buf):
        for i, note in enumerate(notes):
            pan = -spread + 2 * spread * i / max(1, len(notes) - 1)
            bell(buf, 0.02 + i * step, n(note), dur, amp, bright=bright, pan=pan)
    return build


SOUNDS = {
    # Login: a rising Cmaj9 shimmer over a slow glow.
    "desktop-login": (2.6, lambda b: (pad(b, 0.0, [n("C3"), n("G3"), n("E4")], 2.4, 0.22),
                                     seq(["C5", "E5", "G5", "B5", "D6"], 0.11, 1.6, 0.30)(b))),
    "desktop-logout": (1.9, lambda b: (pad(b, 0.0, [n("C3"), n("G3")], 1.6, 0.16),
                                      seq(["D6", "B5", "G5", "E5", "C5"], 0.10, 1.2, 0.26, bright=0.7)(b))),
    "message-new-instant": (1.1, seq(["G5", "D6"], 0.10, 0.8, 0.5)),
    "message-new-email": (1.3, seq(["E5", "G5", "C6"], 0.09, 0.8, 0.45)),
    "message-sent-instant": (0.7, seq(["D6"], 0.0, 0.45, 0.4, bright=0.6)),
    "message-highlight": (1.1, seq(["A5", "E6"], 0.09, 0.8, 0.5)),
    "message-attention": (1.2, seq(["E5", "A5", "E5"], 0.12, 0.7, 0.45)),
    "dialog-information": (0.9, seq(["E6"], 0.0, 0.7, 0.45, bright=0.8)),
    "dialog-question": (1.0, seq(["E5", "A5"], 0.12, 0.7, 0.45)),
    "dialog-warning": (1.1, seq(["A4", "F4"], 0.14, 0.8, 0.55, bright=0.8)),
    "dialog-warning-auth": (1.0, seq(["C5", "G4"], 0.12, 0.7, 0.5)),
    "dialog-error": (1.2, lambda b: (bell(b, 0.02, n("E4"), 0.9, 0.4, bright=0.5, pan=-0.2),
                                    bell(b, 0.02, n("F4"), 0.9, 0.3, bright=0.5, pan=0.2),
                                    bell(b, 0.18, n("C4"), 0.9, 0.45, bright=0.5))),
    "dialog-error-critical": (1.4, seq(["E4", "C4", "A3"], 0.14, 0.9, 0.5, bright=0.5)),
    "dialog-error-serious": (1.2, seq(["E4", "C4"], 0.14, 0.9, 0.5, bright=0.5)),
    "bell": (0.6, seq(["C6"], 0.0, 0.4, 0.5, bright=0.7)),
    "bell-window-system": (0.6, seq(["G5"], 0.0, 0.4, 0.5, bright=0.7)),
    "completion-success": (1.0, seq(["C5", "E5", "G5", "C6"], 0.075, 0.7, 0.4)),
    "outcome-success": (1.0, seq(["C5", "E5", "G5", "C6"], 0.075, 0.7, 0.4)),
    "complete-media-burn": (1.0, seq(["C5", "E5", "G5", "C6"], 0.075, 0.7, 0.4)),
    "completion-partial": (0.9, seq(["C5", "E5", "G5"], 0.08, 0.6, 0.4)),
    "completion-fail": (1.0, seq(["G4", "Eb4"], 0.13, 0.8, 0.5, bright=0.6)),
    "outcome-failure": (1.0, seq(["G4", "Eb4"], 0.13, 0.8, 0.5, bright=0.6)),
    "complete-media-error": (1.0, seq(["G4", "Eb4"], 0.13, 0.8, 0.5, bright=0.6)),
    "device-added": (0.7, seq(["C5", "G5"], 0.07, 0.45, 0.45)),
    "device-removed": (0.7, seq(["G5", "C5"], 0.07, 0.45, 0.45, bright=0.7)),
    "service-login": (0.7, seq(["E5", "B5"], 0.07, 0.45, 0.4)),
    "service-logout": (0.7, seq(["B5", "E5"], 0.07, 0.45, 0.4, bright=0.7)),
    "power-plug": (0.8, seq(["E5", "B5"], 0.08, 0.55, 0.45)),
    "power-unplug": (0.8, seq(["B5", "E5"], 0.08, 0.55, 0.45, bright=0.7)),
    "battery-low": (1.0, seq(["A5", "A5"], 0.22, 0.4, 0.45, bright=0.6)),
    "battery-caution": (1.2, seq(["A5", "F5", "A5", "F5"], 0.16, 0.4, 0.45, bright=0.6)),
    "battery-full": (0.9, seq(["E5", "A5", "E6"], 0.08, 0.6, 0.4)),
    "audio-volume-change": (0.25, seq(["A6"], 0.0, 0.08, 0.35, bright=0.3)),
    "button-pressed": (0.2, seq(["E6"], 0.0, 0.05, 0.3, bright=0.2)),
    "button-pressed-modifier": (0.2, seq(["B5"], 0.0, 0.05, 0.3, bright=0.2)),
    "alarm-clock-elapsed": (2.6, seq(["E5", "B5", "E6", "E5", "B5", "E6"], 0.18, 0.9, 0.45)),
    "phone-incoming-call": (2.4, seq(["G5", "D6", "G5", "D6", "G5", "D6"], 0.2, 0.8, 0.45)),
    "trash-empty": (0.8, lambda b: noise_sweep(b, 0.0, 0.6, 2.4, rising=False)),
    "screen-capture": (0.5, lambda b: (noise_sweep(b, 0.0, 0.14, 2.2), bell(b, 0.03, n("E6"), 0.3, 0.25, bright=0.4))),
    "theme-demo": (2.6, lambda b: (pad(b, 0.0, [n("C3"), n("G3"), n("E4")], 2.4, 0.22),
                                  seq(["C5", "E5", "G5", "B5", "D6"], 0.11, 1.6, 0.30)(b))),
}


def main():
    (OUT / "stereo").mkdir(parents=True, exist_ok=True)
    (OUT / "index.theme").write_text(
        "[Sound Theme]\nName=Afterglow\nComment=Soft, warm chimes for Afterglow OS\n"
        "Inherits=freedesktop\nDirectories=stereo\n\n[stereo]\nOutputProfile=stereo\n")
    for name, (length, build) in SOUNDS.items():
        render(name, length, build)


if __name__ == "__main__":
    main()
