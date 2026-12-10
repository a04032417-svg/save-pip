"""Synthesize the game's sound effects (SS-M5.1): mono 22.05 kHz 16-bit WAV, CC0 by construction.

No downloads and no keys: every sound is built from sine/noise envelopes here, so the files can be
rebuilt and changed in review. Run: python3 games/sketch/tools/make_sfx.py
"""
import pathlib
import wave

import numpy as np

RATE = 22050
OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "sfx"
rng = np.random.default_rng(1513)


def t(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def env(n, attack=0.005, release=0.08, total=None):
    """Attack/decay envelope over n samples."""
    total = total or n / RATE
    x = np.arange(n) / RATE
    a = np.clip(x / max(attack, 1e-4), 0, 1)
    r = np.clip((total - x) / max(release, 1e-4), 0, 1)
    return a * r


def tone(freq, seconds, kind="sine"):
    x = t(seconds)
    f = np.broadcast_to(freq, x.shape) if np.ndim(freq) else np.full(x.shape, freq)
    phase = 2 * np.pi * np.cumsum(f) / RATE
    if kind == "square":
        return np.sign(np.sin(phase)) * 0.6
    if kind == "tri":
        return 2 / np.pi * np.arcsin(np.sin(phase))
    return np.sin(phase)


def noise(seconds):
    return rng.uniform(-1, 1, int(RATE * seconds))


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / RATE)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def bandpass(x, low, high):
    return lowpass(x, high) - lowpass(x, low)


def save(name, x, gain=0.8):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) or 1.0
    pcm = (x / peak * gain * 32767).astype(np.int16)
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def chalk():
    # A short scratchy stroke: band-limited noise with a little wobble.
    d = 0.32
    x = bandpass(noise(d), 1800, 6500) * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t(d)))
    return x * env(len(x), 0.01, 0.12)


def bridge():
    # A soft wooden pop, then a rising two-note chime: "it worked".
    d = 0.5
    pop = lowpass(noise(d), 900) * env(int(RATE * d), 0.002, 0.45) * np.exp(-t(d) * 18)
    chime = (tone(660, d, "tri") * (t(d) < 0.16) + tone(990, d, "tri") * (t(d) >= 0.12)) * 0.5
    return pop + chime * env(int(RATE * d), 0.01, 0.25)


def pickup():
    d = 0.36
    x = tone(784, d) * (t(d) < 0.12) + tone(1175, d) * (t(d) >= 0.1)
    return x * env(len(x), 0.004, 0.22)


def hit():
    # A cartoon bonk: falling square blip plus a thump.
    d = 0.3
    f = np.linspace(520, 160, int(RATE * d))
    x = tone(f, d, "square") * 0.5 + lowpass(noise(d), 300) * np.exp(-t(d) * 25)
    return x * env(len(x), 0.002, 0.2)


def horn(freq=196, d=1.1):
    # Tide horn: two detuned saws approximated by harmonics, slow swell.
    x = sum(tone(freq * k, d) / k for k in range(1, 6)) + sum(tone(freq * 1.006 * k, d) / k for k in range(1, 6))
    return lowpass(x, 1400) * env(len(x), 0.15, 0.35)


def success():
    notes = [523, 659, 784, 1047]
    parts = []
    for i, f in enumerate(notes):
        d = 0.16 if i < 3 else 0.5
        parts.append(tone(f, d, "tri") * env(int(RATE * d), 0.005, 0.12 if i < 3 else 0.4))
    return np.concatenate(parts)


def fail():
    notes = [392, 330, 262]
    parts = []
    for i, f in enumerate(notes):
        d = 0.22 if i < 2 else 0.6
        parts.append(tone(f, d, "tri") * env(int(RATE * d), 0.01, 0.15 if i < 2 else 0.5))
    return np.concatenate(parts)


def click():
    d = 0.05
    return tone(1500, d) * np.exp(-t(d) * 90)


def ocean():
    # A seamless 8 s loop of surf: low noise swelling with slow waves; ends match because the
    # swell period divides the loop and the noise is cross-faded with itself.
    d = 8.0
    n = int(RATE * d)
    base = lowpass(lowpass(noise(d + 1.0), 500), 700)
    head, body = base[: int(RATE)], base[int(RATE): int(RATE) + n]
    fade = np.linspace(0, 1, int(RATE))
    body[: int(RATE)] = body[: int(RATE)] * fade + head * (1 - fade)
    swell = 0.55 + 0.45 * np.sin(2 * np.pi * t(d) / 4.0) ** 2
    return body * swell


if __name__ == "__main__":
    for name, fn in [("chalk", chalk), ("bridge", bridge), ("pickup", pickup), ("hit", hit),
                     ("horn", horn), ("success", success), ("fail", fail), ("click", click)]:
        save(name, fn())
    save("ocean", ocean(), gain=0.45)
    for f in sorted(OUT.glob("*.wav")):
        print(f.name, f.stat().st_size)
