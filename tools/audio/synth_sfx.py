"""Synthesizes the game's original sound effects (no samples, no licences): python tools/audio/synth_sfx.py

Writes 16-bit mono WAVs to assets/Sounds/. Every sound is generated from sine partials and filtered noise with a
fixed seed, so reruns are identical. Upload with tools/upload/upload_assets.py; ids go in AssetIds.Sounds.
"""
import math
import os
import random
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "Sounds")


def write(name, samples):
    os.makedirs(OUT, exist_ok=True)
    peak = max(1e-6, max(abs(s) for s in samples))
    gain = 0.89 / peak
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * gain)) * 32767)) for s in samples))
    print("wrote", path, round(len(samples) / RATE, 2), "s")


def lowpass(samples, cutoff):
    rc = 1 / (2 * math.pi * cutoff)
    a = (1 / RATE) / (rc + 1 / RATE)
    out, y = [], 0.0
    for s in samples:
        y += a * (s - y)
        out.append(y)
    return out


def highpass(samples, cutoff):
    low = lowpass(samples, cutoff)
    return [s - l for s, l in zip(samples, low)]


def fade(samples, seconds=0.01):
    n = int(seconds * RATE)
    for i in range(min(n, len(samples))):
        samples[i] *= i / n
        samples[-1 - i] *= i / n
    return samples


rng = random.Random(1225)


def bell(freq, t, decay):
    partials = [(1.0, 1.0), (2.0, 0.6), (2.76, 0.4), (5.4, 0.25), (8.93, 0.12)]
    return sum(a * math.sin(2 * math.pi * freq * m * t) * math.exp(-t * decay * (0.6 + m * 0.25)) for m, a in partials)


# Station bell: two strikes of a big brass bell.
def station_bell():
    n = int(2.6 * RATE)
    out = [0.0] * n
    for strike in (0.0, 0.7):
        start = int(strike * RATE)
        for i in range(n - start):
            out[start + i] += bell(660, i / RATE, 1.6)
    return fade(out)


# Brake squeal: a thin metal whine with vibrato over a hiss of friction.
def brake_squeal():
    n = int(1.6 * RATE)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        f = 2600 + 400 * (t / 1.6) + 70 * math.sin(2 * math.pi * 9 * t)
        phase += 2 * math.pi * f / RATE
        env = min(1, t / 0.08) * (1 - t / 1.6) ** 0.6
        out.append(env * (0.6 * math.sin(phase) + 0.25 * math.sin(2 * phase)))
    hiss = highpass([rng.uniform(-1, 1) for _ in range(n)], 3000)
    return fade([o + 0.15 * h * (1 - i / n) for i, (o, h) in enumerate(zip(out, hiss))])


# Snow crunch: a footstep of packed snow — a cluster of tiny crackles under soft compressed noise.
def snow_crunch():
    n = int(0.32 * RATE)
    body = lowpass([rng.uniform(-1, 1) for _ in range(n)], 1800)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1, t / 0.015) * math.exp(-t * 11)
        out.append(body[i] * env)
    for _ in range(70):
        at = int(rng.uniform(0, 0.22) * RATE)
        for k in range(int(0.004 * RATE)):
            if at + k < n:
                out[at + k] += rng.uniform(-0.8, 0.8) * math.exp(-k / (0.001 * RATE))
    return fade(highpass(out, 200), 0.005)


# Steam chuff: one puff of the stack — a burst of low, breathy noise.
def steam_chuff():
    n = int(0.45 * RATE)
    noise = lowpass(highpass([rng.uniform(-1, 1) for _ in range(n)], 120), 1400)
    return fade([noise[i] * min(1, (i / RATE) / 0.02) * math.exp(-(i / RATE) * 7) for i in range(n)], 0.005)


# Sleigh bells: a loopable 1.2 s jingle of small bells shaken at a trot.
def sleigh_bells():
    n = int(1.2 * RATE)
    out = [0.0] * n
    for beat in range(8):
        for _ in range(4):
            at = int((beat * 0.15 + rng.uniform(0, 0.04)) * RATE)
            freq = rng.uniform(2300, 3300)
            for k in range(int(0.25 * RATE)):
                if at + k < n:
                    out[at + k] += 0.4 * bell(freq, k / RATE, 14)
    jingle = highpass([rng.uniform(-1, 1) for _ in range(n)], 6000)
    return fade([o + 0.05 * j * (0.5 + 0.5 * math.sin(2 * math.pi * i / RATE / 0.15)) for i, (o, j) in enumerate(zip(out, jingle))])


# Thunder: a sharp crack that rolls into a long low rumble.
def thunder():
    n = int(4.0 * RATE)
    crack = highpass([rng.uniform(-1, 1) for _ in range(n)], 1500)
    rumble = lowpass(lowpass([rng.uniform(-1, 1) for _ in range(n)], 160), 120)
    out = []
    for i in range(n):
        t = i / RATE
        roll = 0.6 + 0.4 * math.sin(2 * math.pi * 0.9 * t) * math.sin(2 * math.pi * 0.37 * t)
        out.append(crack[i] * math.exp(-t * 18) * 0.7 + rumble[i] * 14 * min(1, t / 0.15) * math.exp(-t * 0.9) * roll)
    return fade(out)


# Siege alarm: a hand-cranked siren winding up and down twice.
def siege_alarm():
    n = int(3.0 * RATE)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        f = 380 + 520 * (0.5 - 0.5 * math.cos(2 * math.pi * t / 1.5))
        phase += 2 * math.pi * f / RATE
        saw = 2 * ((phase / (2 * math.pi)) % 1) - 1
        out.append(0.55 * math.sin(phase) + 0.25 * saw)
    return fade(lowpass(out, 2500))


if __name__ == "__main__":
    write("StationBell", station_bell())
    write("BrakeSqueal", brake_squeal())
    write("SnowCrunch", snow_crunch())
    write("SteamChuff", steam_chuff())
    write("SleighBells", sleigh_bells())
    write("ThunderCrack", thunder())
    write("SiegeAlarm", siege_alarm())
