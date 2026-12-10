#!/usr/bin/env python3
"""Sketch & Scavenge soundtrack (owner item 23): our own music, synthesized here, no samples, no licences.

    python3 tools/make_music.py            # writes assets/music/{hub,raid,tide}.ogg (needs numpy, scipy, ffmpeg)
    python3 tools/make_music.py --wav DIR  # also keeps the 16-bit WAV masters in DIR (for listening tests)

Deterministic (fixed seeds). Every track is rendered with a tail that is folded back onto its start,
so the loop seam is inaudible. "tide" has the same tempo, key and length as "raid": the game starts both
together and fades the tide layer in over the last minute of a raid.
"""
import argparse
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy.signal import fftconvolve, butter, sosfilt

SR = 44100
NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7,
        "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def midi(name):
    """'C#5' -> 73."""
    pitch = name[:-1]
    return 12 * (int(name[-1]) + 1) + NOTE[pitch]


def hz(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def env_ad(n, attack, decay):
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-t / decay)


# ---------- instruments (each returns a mono numpy array) ----------

def marimba(f, dur, vel=1.0):
    n = int((dur + 1.8) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, amp, dec in ((1.0, 1.0, 1.4), (3.99, 0.28, 0.3), (9.9, 0.06, 0.08), (2.0, 0.05, 0.6)):
        if f * ratio < SR / 2.2:
            out += amp * np.sin(2 * np.pi * f * ratio * t) * env_ad(n, 0.002, dec)
    return out * vel


def pluck(f, dur, vel=1.0, bright=1.0, decay=0.9):
    """Harp-like pluck: additive harmonics, higher ones die first."""
    n = int((dur + 1.4) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k in range(1, 10):
        if f * k > SR / 2.3:
            break
        amp = bright ** (k - 1) / k ** 1.25
        out += amp * np.sin(2 * np.pi * f * k * t + 0.3 * k) * env_ad(n, 0.003, decay / (1 + 0.55 * (k - 1)))
    return out * vel


def pad(freqs, dur, vel=1.0):
    """Soft chord pad: detuned additive saws with a slow swell."""
    n = int((dur + 1.0) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f in freqs:
        for cents in (-6.0, 0.0, 6.0):
            ff = f * 2 ** (cents / 1200.0)
            for k in range(1, 7):
                out += (0.6 ** k) / k * np.sin(2 * np.pi * ff * k * t + cents)
    swell = np.clip(t / 0.7, 0, 1) * np.clip((dur + 1.0 - t) / 1.0, 0, 1)
    trem = 1.0 + 0.06 * np.sin(2 * np.pi * 0.25 * t)
    return out * swell * trem * vel / (len(freqs) * 3)


def bass(f, dur, vel=1.0):
    n = int((dur + 0.25) * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) + 0.12 * np.sin(2 * np.pi * 3 * f * t)
    e = np.clip(t / 0.006, 0, 1) * np.exp(-t / (dur * 0.9 + 0.08)) * np.clip((dur + 0.25 - t) / 0.06, 0, 1)
    return np.tanh(1.4 * tone * e) * vel * 0.8


def strings(f, dur, vel=1.0):
    """Staccato low strings for the tide layer."""
    n = int((dur + 0.3) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    vib = 0.003 * np.sin(2 * np.pi * 5.5 * t)
    for k in range(1, 12):
        if f * k > 5000:
            break
        out += np.sin(2 * np.pi * f * k * (t + vib / k)) / k
    e = np.clip(t / 0.012, 0, 1) * np.exp(-t / (dur * 0.7 + 0.05))
    return out * e * vel * 0.5


def kick(vel=1.0):
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    freq = 45 + 85 * np.exp(-t / 0.045)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    return np.sin(phase) * np.exp(-t / 0.18) * vel


def tom(vel=1.0, low=1.0, rng=None):
    n = int(0.7 * SR)
    t = np.arange(n) / SR
    freq = (85 + 90 * np.exp(-t / 0.06)) * low
    body = np.sin(2 * np.pi * np.cumsum(freq) / SR) * np.exp(-t / 0.28)
    skin = rng.standard_normal(n) * np.exp(-t / 0.03) * 0.25
    return (body + lowpass(skin, 1800)) * vel


def noise_hit(rng, length, decay, lo, hi, vel=1.0):
    n = int(length * SR)
    t = np.arange(n) / SR
    x = rng.standard_normal(n)
    sos = butter(2, [lo, hi], btype="band", fs=SR, output="sos")
    return sosfilt(sos, x) * np.exp(-t / decay) * vel


def lowpass(x, cutoff):
    return sosfilt(butter(2, cutoff, fs=SR, output="sos"), x)


# ---------- mixing ----------

class Track:
    def __init__(self, bpm, bars, tail=3.0):
        self.bpm = bpm
        self.beat = 60.0 / bpm
        self.length = int(round(bars * 4 * self.beat * SR))
        self.buf = np.zeros((self.length + int(tail * SR), 2))

    def at(self, beats):
        return int(round(beats * self.beat * SR))

    def add(self, sig, beats, pan=0.0, gain=1.0):
        start = self.at(beats)
        if start < 0:
            start += self.length  # a note pushed before the loop start sounds at the very end instead
        end = min(start + len(sig), len(self.buf))
        if end <= start:
            return
        left = np.cos((pan + 1) * np.pi / 4) * gain
        right = np.sin((pan + 1) * np.pi / 4) * gain
        self.buf[start:end, 0] += sig[: end - start] * left
        self.buf[start:end, 1] += sig[: end - start] * right

    def finish(self, reverb, seed, peak_db=-1.5):
        rng = np.random.default_rng(seed)
        ir_len = int(1.8 * SR)
        t = np.arange(ir_len) / SR
        wet = np.zeros_like(self.buf)
        for ch in range(2):
            ir = lowpass(rng.standard_normal(ir_len), 5000) * np.exp(-t / 0.45)
            ir[: int(0.012 * SR)] = 0.0  # a short pre-delay keeps the attacks dry and clear
            ir /= np.sqrt(np.sum(ir ** 2))
            wet[:, ch] = fftconvolve(self.buf[:, ch], ir)[: len(self.buf)]
        mix = self.buf + reverb * wet
        # fold everything that rings past the loop end back onto the start: a seamless loop
        out = mix[: self.length].copy()
        tail = mix[self.length:]
        out[: len(tail)] += tail
        out = np.tanh(out / np.max(np.abs(out)) * 1.15)  # gentle glue
        out *= 10 ** (peak_db / 20.0) / np.max(np.abs(out))
        return out


# ---------- the pieces ----------

def chord_notes(name, octave):
    """'Dm' / 'Bb' / 'A' / 'C' -> MIDI notes of the triad from the given octave."""
    minor = name.endswith("m")
    root = midi(name.rstrip("m") + str(octave))
    return [root, root + (3 if minor else 4), root + 7]


def hub(seed=1):
    """Title and airship: warm marimba over a pad, 84 BPM, F major, 16 bars."""
    tr = Track(84, 16)
    rng = np.random.default_rng(seed)
    chords = ["F", "Dm", "Bb", "C", "F", "Dm", "Gm", "C", "Dm", "Bb", "F", "C", "Bb", "C", "F", "F"]
    melody = [
        [(0, 1, "A4"), (1, 1, "C5"), (2, 1.5, "F5"), (3.5, .5, "E5")],
        [(0, 1.5, "D5"), (1.5, .5, "C5"), (2, 2, "A4")],
        [(0, 1, "Bb4"), (1, 1, "D5"), (2, 1, "F5"), (3, 1, "D5")],
        [(0, 1.5, "E5"), (1.5, .5, "D5"), (2, 1, "C5"), (3, 1, "G4")],
        [(0, 1, "A4"), (1, 1, "C5"), (2, 1, "F5"), (3, 1, "A5")],
        [(0, 1, "G5"), (1, .5, "F5"), (1.5, .5, "E5"), (2, 2, "D5")],
        [(0, 1, "Bb4"), (1, 1, "D5"), (2, 1.5, "G5"), (3.5, .5, "F5")],
        [(0, 2, "E5"), (2, 1, "C5")],
        [(0, 1, "F5"), (1, .5, "E5"), (1.5, .5, "D5"), (2, 2, "A4")],
        [(0, 1, "D5"), (1, 1, "F5"), (2, 1.5, "Bb5"), (3.5, .5, "A5")],
        [(0, 1, "A5"), (1, .5, "G5"), (1.5, .5, "F5"), (2, 2, "C5")],
        [(0, 1, "D5"), (1, 1, "E5"), (2, 2, "G5")],
        [(0, 1.5, "F5"), (1.5, .5, "D5"), (2, 2, "Bb4")],
        [(0, 1, "C5"), (1, 1, "E5"), (2, 1, "G5"), (3, 1, "E5")],
        [(0, 3, "F5")],
        [(2, 1, "A4"), (3, 1, "C5")],
    ]
    for bar, (chord, notes) in enumerate(zip(chords, melody)):
        b0 = bar * 4
        triad = chord_notes(chord, 3)
        tr.add(pad([hz(m) for m in triad], 4 * tr.beat), b0, 0.0, 0.16)
        tr.add(bass(hz(triad[0] - 12), 1.6 * tr.beat), b0, 0.0, 0.32)
        tr.add(bass(hz(triad[0] - 12 + (7 if bar % 2 else 0)), 1.4 * tr.beat), b0 + 2, 0.0, 0.24)
        # soft kalimba-like arpeggio, eighth notes, chord tones rising and falling
        arp = [triad[0] + 12, triad[1] + 12, triad[2] + 12, triad[1] + 24, triad[2] + 12, triad[1] + 12, triad[0] + 12, triad[2]]
        for i, m in enumerate(arp):
            tr.add(pluck(hz(m), 0.5 * tr.beat, 0.55 + 0.1 * rng.random(), 0.5, 0.5), b0 + i * 0.5, -0.35 + 0.1 * (i % 3), 0.20)
        for beat, length, name in notes:
            tr.add(marimba(hz(midi(name)), length * tr.beat, 0.9 + 0.1 * rng.random()), b0 + beat, 0.2, 0.42)
        if bar >= 8:  # second half: a light shaker gives it a walking pace
            for i in range(8):
                tr.add(noise_hit(rng, 0.05, 0.015, 3500, 8000, 0.5 if i % 2 else 0.25), b0 + i * 0.5, 0.4, 0.11)
    return tr.finish(0.28, seed)


RAID_CHORDS = ["Dm", "Bb", "F", "C"] * 4 + ["Gm", "Bb", "Dm", "C", "Gm", "Bb", "A", "A"]


def raid(seed=2):
    """Exploring the island: bright plucks, syncopated bass, light drums. 112 BPM, D minor, 24 bars."""
    tr = Track(112, 24)
    rng = np.random.default_rng(seed)
    a = [
        [(0, .5, "D5"), (.5, .5, "F5"), (1, 1, "A5"), (2, .5, "G5"), (2.5, .5, "F5"), (3, 1, "E5")],
        [(0, 1.5, "D5"), (1.5, .5, "F5"), (2, 1, "D5"), (3, 1, "Bb4")],
        [(0, .5, "C5"), (.5, .5, "F5"), (1, 1, "A5"), (2, 1, "C6"), (3, 1, "A5")],
        [(0, 1.5, "G5"), (1.5, .5, "E5"), (2, 2, "C5")],
        [(0, .5, "D5"), (.5, .5, "F5"), (1, 1, "A5"), (2, 1, "D6"), (3, .5, "C6"), (3.5, .5, "A5")],
        [(0, 1, "Bb5"), (1, .5, "A5"), (1.5, .5, "G5"), (2, 1, "F5"), (3, 1, "D5")],
        [(0, .5, "F5"), (.5, .5, "G5"), (1, 1, "A5"), (2, .5, "F5"), (2.5, .5, "A5"), (3, 1, "C6")],
        [(0, 1, "E5"), (1, 1, "G5"), (2, 1, "E5"), (3, .5, "C5"), (3.5, .5, "E5")],
    ]
    a2 = a[:4] + [
        [(0, 1, "F5"), (1, 1, "A5"), (2, 1.5, "D6"), (3.5, .5, "C6")],
        [(0, 1, "D6"), (1, .5, "C6"), (1.5, .5, "Bb5"), (2, 2, "F5")],
        [(0, 1, "A5"), (1, .5, "G5"), (1.5, .5, "F5"), (2, 1, "C5"), (3, 1, "F5")],
        [(0, 2, "E5"), (2, 1, "G5"), (3, 1, "C5")],
    ]
    b = [
        [(0, 1.5, "G5"), (1.5, .5, "Bb5"), (2, 1, "A5"), (3, 1, "G5")],
        [(0, 1.5, "F5"), (1.5, .5, "D5"), (2, 2, "F5")],
        [(0, 1, "A5"), (1, 1, "F5"), (2, 1, "D5"), (3, 1, "F5")],
        [(0, 1.5, "E5"), (1.5, .5, "G5"), (2, 2, "C6")],
        [(0, 1, "D6"), (1, 1, "Bb5"), (2, 1, "G5"), (3, 1, "Bb5")],
        [(0, 1, "A5"), (1, 1, "F5"), (2, 1, "D5"), (3, 1, "F5")],
        [(0, 1, "E5"), (1, 1, "C#5"), (2, 1, "E5"), (3, 1, "A5")],
        [(0, .5, "G5"), (.5, .5, "F5"), (1, .5, "E5"), (1.5, .5, "C#5"), (2, 1, "E5"), (3, 1, "A4")],
    ]
    melody = a + a2 + b
    for bar, (chord, notes) in enumerate(zip(RAID_CHORDS, melody)):
        b0 = bar * 4
        triad = chord_notes(chord, 3)
        root = triad[0] - 12
        # bass: root on 1, push on the "and" of 2, fifth on 3, octave pickup
        b_section = bar >= 16
        for beat, m, length, v in ((0, root, .9, 1.0), (1.5, root, .4, .65), (2, root + 7, .9, .8), (3.5, root + 12, .4, .6)):
            tr.add(lowpass(bass(hz(m), length * tr.beat, v), 900), b0 + beat, 0.0, 0.3)
        # off-beat chord stabs: two per bar in the A sections (room to breathe), four in the B section's lift
        for beat in ((0.5, 1.5, 2.5, 3.5) if b_section else (1.5, 3.5)):
            for m in triad:
                tr.add(pluck(hz(m + 12), 0.3 * tr.beat, 0.5, 0.3, 0.22), b0 + beat, -0.3, 0.07)
        tr.add(pad([hz(m) for m in triad], 4 * tr.beat), b0, 0.0, 0.08)
        for i, (beat, length, name) in enumerate(notes):
            m = midi(name)
            push = rng.uniform(-0.012, 0.012) / tr.beat  # a played feel: a few ms early or late
            accent = 1.0 if beat in (0, 2) else 0.82 + 0.1 * rng.random()
            tr.add(pluck(hz(m), length * tr.beat, accent, 0.6, 0.95), b0 + beat + push, 0.22, 0.36)
            if b_section:
                tr.add(marimba(hz(m - 12), length * tr.beat, 0.4), b0 + beat + push, -0.15, 0.09)
        # drums: soft, a little roomy; the B section lifts with a busier kick
        tr.add(kick(0.9), b0, 0, 0.4)
        tr.add(kick(0.7), b0 + 2, 0, 0.4)
        if bar % 2 or b_section:
            tr.add(kick(0.5), b0 + 2.75, 0, 0.4)
        for beat in (1, 3):
            tr.add(noise_hit(rng, 0.25, 0.06, 700, 3800, 0.8), b0 + beat, 0.1, 0.11)
        for i in range(8):
            tr.add(noise_hit(rng, 0.05, 0.014, 4000, 9000, 0.55 if i % 2 else 0.28), b0 + i * 0.5, 0.45, 0.12)
    return tr.finish(0.24, seed)


def tide(seed=3):
    """Tide layer, same grid as raid: ticking clock, driving low strings, taiko hits. Mixed on top in the last minute."""
    tr = Track(112, 24)
    rng = np.random.default_rng(seed)
    for bar, chord in enumerate(RAID_CHORDS):
        b0 = bar * 4
        root = chord_notes(chord, 2)[0]
        pattern = [root, root, root + 12, root, root, root + 7, root + 12, root + 7]
        for i, m in enumerate(pattern):
            tr.add(strings(hz(m), 0.42 * tr.beat, 1.0 if i % 4 == 0 else 0.7), b0 + i * 0.5, -0.2, 0.26)
        for i in range(16):  # the clock: sixteenth ticks, accent on each beat
            tr.add(noise_hit(rng, 0.03, 0.006, 2200, 5500, 1.0 if i % 4 == 0 else 0.4), b0 + i * 0.25, 0.5, 0.13)
        for beat, low in ((0, 1.0), (2, 1.0), (3, 1.35)):
            tr.add(tom(0.9, low, rng), b0 + beat, -0.1 + 0.1 * low, 0.3)
        if bar % 4 == 3:  # a rising swell into every fourth bar line
            n = int(4 * tr.beat * SR)
            t = np.arange(n) / SR
            swell = lowpass(rng.standard_normal(n), 1400) * (t / t[-1]) ** 2
            tr.add(swell, b0, 0.0, 0.05)
    return tr.finish(0.12, seed)


def write_wav(path, data):
    pcm = np.clip(data * 32767, -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "..", "assets", "music"))
    parser.add_argument("--wav", default="")
    args = parser.parse_args()
    os.makedirs(args.out, exist_ok=True)
    for name, fn, quality in (("hub", hub, "1"), ("raid", raid, "1"), ("tide", tide, "0")):
        data = fn()
        with tempfile.TemporaryDirectory() as tmp:
            wav = os.path.join(args.wav or tmp, name + ".wav")
            if args.wav:
                os.makedirs(args.wav, exist_ok=True)
            write_wav(wav, data)
            ogg = os.path.join(args.out, name + ".ogg")
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", quality,
                            "-map_metadata", "-1", "-fflags", "+bitexact", ogg], check=True)
        print("%s: %.2f s, %d KB" % (name, len(data) / SR, os.path.getsize(ogg) // 1024))


if __name__ == "__main__":
    sys.exit(main())
