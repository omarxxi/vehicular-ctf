#!/usr/bin/env python3
"""Procedural Retro-Military .wav SFX Synthesizer for Vehicular CTF (v0.6.0).
Uses Python standard library ONLY (wave, math, random, struct, os).
Generates 19 crisp 16-bit mono PCM .wav files into assets/audio/sfx/.
"""
import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050
OUT_DIR = os.path.join("assets", "audio", "sfx")


def write_wav(filename: str, samples: list[float]) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.88 / peak if peak > 0.88 else 1.0
    pcm = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s * scale))
        pcm += struct.pack("<h", int(v * 32767.0))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(bytes(pcm))


def env_exp(t: float, decay: float) -> float:
    return math.exp(-t * decay)


def lowpass(samples: list[float], alpha: float) -> list[float]:
    out = []
    prev = 0.0
    for s in samples:
        prev = prev + alpha * (s - prev)
        out.append(prev)
    return out


def gen_mg_fire() -> list[float]:
    rng = random.Random(101)
    n = int(0.11 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        crack = rng.uniform(-1.0, 1.0) * env_exp(t, 42.0)
        punch = math.sin(2.0 * math.pi * (240.0 - 150.0 * (t / 0.11)) * t) * env_exp(t, 28.0)
        out.append(0.65 * crack + 0.55 * punch)
    return lowpass(out, 0.55)


def gen_tank_cannon() -> list[float]:
    rng = random.Random(102)
    n = int(0.45 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 135.0 * math.exp(-t * 6.0) + 38.0
        boom = math.sin(2.0 * math.pi * freq * t) * env_exp(t, 6.2)
        blast = rng.uniform(-1.0, 1.0) * env_exp(t, 12.0)
        snap = math.sin(2.0 * math.pi * 620.0 * t) * env_exp(t, 55.0)
        out.append(0.75 * boom + 0.65 * blast + 0.30 * snap)
    return lowpass(out, 0.38)


def gen_missile_launch() -> list[float]:
    rng = random.Random(103)
    n = int(0.38 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.03)
        decay = env_exp(max(0.0, t - 0.03), 5.5)
        whoosh = rng.uniform(-1.0, 1.0) * attack * decay
        whine = math.sin(2.0 * math.pi * (320.0 + 780.0 * t) * t) * 0.25 * attack * decay
        out.append(0.75 * whoosh + whine)
    return lowpass(out, 0.42)


def gen_aa_lock_beep() -> list[float]:
    n = int(0.24 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        if (0.0 <= t < 0.08) or (0.12 <= t < 0.22):
            f = 1320.0 if t < 0.10 else 1760.0
            s = (math.sin(2.0 * math.pi * f * t) + 0.25 * math.sin(2.0 * math.pi * f * 2.0 * t)) * 0.65
            out.append(s)
        else:
            out.append(0.0)
    return out


def gen_explosion_small() -> list[float]:
    rng = random.Random(105)
    n = int(0.34 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        sub = math.sin(2.0 * math.pi * (110.0 * math.exp(-t * 7.0) + 32.0) * t) * env_exp(t, 8.5)
        noise = rng.uniform(-1.0, 1.0) * env_exp(t, 10.5)
        out.append(0.65 * sub + 0.70 * noise)
    return lowpass(out, 0.35)


def gen_explosion_large() -> list[float]:
    rng = random.Random(106)
    n = int(0.78 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        sub = math.sin(2.0 * math.pi * (95.0 * math.exp(-t * 4.0) + 26.0) * t) * env_exp(t, 3.6)
        rumble = rng.uniform(-1.0, 1.0) * env_exp(t, 4.8)
        crackle = rng.uniform(-1.0, 1.0) * (1.0 if (i % 19 == 0) else 0.2) * env_exp(t, 7.0)
        out.append(0.80 * sub + 0.75 * rumble + 0.25 * crackle)
    return lowpass(out, 0.28)


def gen_hit_armor() -> list[float]:
    rng = random.Random(107)
    n = int(0.16 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        ping = math.sin(2.0 * math.pi * (1180.0 - 420.0 * t) * t) * env_exp(t, 24.0)
        thud = math.sin(2.0 * math.pi * 160.0 * t) * env_exp(t, 32.0)
        grit = rng.uniform(-1.0, 1.0) * env_exp(t, 40.0)
        out.append(0.55 * ping + 0.45 * thud + 0.30 * grit)
    return out


def gen_capture_tick() -> list[float]:
    n = int(0.14 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        s = math.sin(2.0 * math.pi * 980.0 * t) * env_exp(t, 26.0)
        out.append(0.60 * s)
    return out


def gen_capture_complete() -> list[float]:
    notes = [(523.25, 0.0, 0.11), (659.25, 0.10, 0.12), (783.99, 0.20, 0.26)]
    n = int(0.48 * SAMPLE_RATE)
    out = [0.0] * n
    for freq, start, dur in notes:
        i0 = int(start * SAMPLE_RATE)
        i1 = min(n, int((start + dur) * SAMPLE_RATE))
        for i in range(i0, i1):
            lt = (i - i0) / SAMPLE_RATE
            e = min(1.0, lt / 0.01) * env_exp(lt, 5.5)
            out[i] += (math.sin(2.0 * math.pi * freq * lt) + 0.35 * math.sin(2.0 * math.pi * freq * 2.0 * lt)) * 0.45 * e
    return out


def gen_flag_pickup() -> list[float]:
    notes = [(440.0, 0.0, 0.09), (587.33, 0.08, 0.09), (880.0, 0.16, 0.22)]
    n = int(0.40 * SAMPLE_RATE)
    out = [0.0] * n
    for freq, start, dur in notes:
        i0 = int(start * SAMPLE_RATE)
        i1 = min(n, int((start + dur) * SAMPLE_RATE))
        for i in range(i0, i1):
            lt = (i - i0) / SAMPLE_RATE
            e = min(1.0, lt / 0.008) * env_exp(lt, 7.0)
            out[i] += (math.sin(2.0 * math.pi * freq * lt) + 0.3 * math.sin(2.0 * math.pi * freq * 1.5 * lt)) * 0.5 * e
    return out


def gen_flag_score() -> list[float]:
    notes = [(523.25, 0.0, 0.10), (659.25, 0.09, 0.10), (783.99, 0.18, 0.12), (1046.5, 0.29, 0.36)]
    n = int(0.68 * SAMPLE_RATE)
    out = [0.0] * n
    for freq, start, dur in notes:
        i0 = int(start * SAMPLE_RATE)
        i1 = min(n, int((start + dur) * SAMPLE_RATE))
        for i in range(i0, i1):
            lt = (i - i0) / SAMPLE_RATE
            e = min(1.0, lt / 0.01) * env_exp(lt, 4.2)
            saw = 0.0
            for h in (1, 2, 3):
                saw += math.sin(2.0 * math.pi * freq * h * lt) / h
            out[i] += saw * 0.38 * e
    return out


def gen_bailout() -> list[float]:
    rng = random.Random(112)
    n = int(0.32 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        pop = math.sin(2.0 * math.pi * (380.0 - 220.0 * t) * t) * env_exp(t, 28.0)
        hiss = rng.uniform(-1.0, 1.0) * env_exp(t, 9.0)
        out.append(0.55 * pop + 0.55 * hiss)
    return lowpass(out, 0.45)


def gen_vehicle_loss_laugh() -> list[float]:
    # Classic arcade brassy descending "HA-HA-HA-HAAA!" riff
    syllables = [
        (392.0, 0.00, 0.11),
        (349.2, 0.13, 0.11),
        (311.1, 0.26, 0.11),
        (261.6, 0.39, 0.34),
    ]
    n = int(0.76 * SAMPLE_RATE)
    out = [0.0] * n
    for freq, start, dur in syllables:
        i0 = int(start * SAMPLE_RATE)
        i1 = min(n, int((start + dur) * SAMPLE_RATE))
        for i in range(i0, i1):
            lt = (i - i0) / SAMPLE_RATE
            vib = 1.0 + 0.025 * math.sin(2.0 * math.pi * 16.0 * lt)
            f = freq * vib * (1.0 - 0.08 * (lt / dur))
            e = min(1.0, lt / 0.012) * math.exp(-lt * (3.2 if dur > 0.2 else 7.5))
            brass = (
                math.sin(2.0 * math.pi * f * lt)
                + 0.55 * math.sin(2.0 * math.pi * f * 2.0 * lt)
                + 0.30 * math.sin(2.0 * math.pi * f * 3.0 * lt)
            )
            out[i] += brass * 0.32 * e
    return lowpass(out, 0.50)


def gen_ui_hover() -> list[float]:
    n = int(0.035 * SAMPLE_RATE)
    return [0.45 * math.sin(2.0 * math.pi * 1240.0 * (i / SAMPLE_RATE)) * env_exp(i / SAMPLE_RATE, 95.0) for i in range(n)]


def gen_ui_click() -> list[float]:
    n = int(0.065 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        s = (math.sin(2.0 * math.pi * 920.0 * t) + 0.4 * math.sin(2.0 * math.pi * 1840.0 * t)) * env_exp(t, 55.0)
        out.append(0.55 * s)
    return out


def gen_ui_deploy() -> list[float]:
    n = int(0.24 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 220.0 + 540.0 * (t / 0.24)
        e = min(1.0, t / 0.015) * env_exp(t, 7.5)
        s = (math.sin(2.0 * math.pi * f * t) + 0.35 * math.sin(2.0 * math.pi * f * 2.0 * t)) * 0.5 * e
        out.append(s)
    return out


def gen_ui_back() -> list[float]:
    n = int(0.09 * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 780.0 - 380.0 * (t / 0.09)
        out.append(0.5 * math.sin(2.0 * math.pi * f * t) * env_exp(t, 36.0))
    return out


def gen_heli_rotor_loop() -> list[float]:
    # Seamless 0.50s (4 blades = 8 Hz chop) soft low-pass thump loop
    rng = random.Random(118)
    dur = 0.50
    n = int(dur * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        chop = 0.5 + 0.5 * math.sin(2.0 * math.pi * 8.0 * t)
        thump = math.sin(2.0 * math.pi * 48.0 * t) * (0.35 + 0.65 * chop)
        air = rng.uniform(-1.0, 1.0) * 0.25 * chop
        out.append(0.45 * thump + air)
    return lowpass(out, 0.16)


def gen_engine_hum_loop() -> list[float]:
    # Seamless 0.50s warm diesel engine hum loop
    dur = 0.50
    n = int(dur * SAMPLE_RATE)
    out = []
    for i in range(n):
        t = i / SAMPLE_RATE
        s = (
            0.55 * math.sin(2.0 * math.pi * 56.0 * t)
            + 0.30 * math.sin(2.0 * math.pi * 112.0 * t)
            + 0.15 * math.sin(2.0 * math.pi * 168.0 * t)
        )
        out.append(0.40 * s)
    return lowpass(out, 0.22)


def main() -> None:
    generators = {
        "mg_fire.wav": gen_mg_fire,
        "tank_cannon.wav": gen_tank_cannon,
        "missile_launch.wav": gen_missile_launch,
        "aa_lock_beep.wav": gen_aa_lock_beep,
        "explosion_small.wav": gen_explosion_small,
        "explosion_large.wav": gen_explosion_large,
        "hit_armor.wav": gen_hit_armor,
        "capture_tick.wav": gen_capture_tick,
        "capture_complete.wav": gen_capture_complete,
        "flag_pickup.wav": gen_flag_pickup,
        "flag_score.wav": gen_flag_score,
        "bailout.wav": gen_bailout,
        "vehicle_loss_laugh.wav": gen_vehicle_loss_laugh,
        "ui_hover.wav": gen_ui_hover,
        "ui_click.wav": gen_ui_click,
        "ui_deploy.wav": gen_ui_deploy,
        "ui_back.wav": gen_ui_back,
        "heli_rotor_loop.wav": gen_heli_rotor_loop,
        "engine_hum_loop.wav": gen_engine_hum_loop,
    }
    for fname, fn in generators.items():
        write_wav(fname, fn())
    print(f"Generated {len(generators)} procedural retro-military .wav SFX files in {OUT_DIR}/")


if __name__ == "__main__":
    main()
