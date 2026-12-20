"""Render original interface and battle cues with the Python standard library."""
import array
import math
from pathlib import Path
import random
import sys
import wave

OUT = Path(__file__).resolve().parents[1] / "games" / "aetherwatch"
RATE = 44100
TAU = math.tau


def render(name, duration, peak, bells=(), horns=(), drums=()):
    rng = random.Random(name)
    mix = [0.0] * int(duration * RATE)
    for start, note, decay, gain in bells:
        offset = round(start * RATE)
        freq = 440 * 2 ** ((note - 69) / 12)
        for i in range(min(len(mix) - offset, round(7 * decay * RATE))):
            t = i / RATE
            a = TAU * freq * t
            body = math.sin(a) + 0.23 * math.sin(2.73 * a) * math.exp(-3 * t / decay)
            click = rng.uniform(-1, 1) * math.exp(-750 * t)
            mix[offset + i] += gain * (body * math.exp(-t / decay) + click)
    for start, note, length, gain in horns:
        offset = round(start * RATE)
        freq = 440 * 2 ** ((note - 69) / 12)
        for i in range(min(len(mix) - offset, round((length + 0.45) * RATE))):
            t = i / RATE
            a = TAU * freq * (t - 0.0007 * (1 - math.exp(-55 * t)))
            env = min(1, t / 0.024) * math.exp(-12 * max(0, t - length))
            reed = math.sin(a) + 0.48 * math.sin(2.006 * a) + 0.14 * math.sin(3 * a)
            mix[offset + i] += gain * env * (reed + 0.08 * math.sin(4 * a) * env)
    for start, gain in drums:
        offset = round(start * RATE)
        for i in range(min(len(mix) - offset, RATE // 2)):
            t = i / RATE
            skin = math.sin(TAU * (82 * t + 2.4 * (1 - math.exp(-73 * t))))
            mix[offset + i] += gain * (skin * math.exp(-14 * t)
                                       + rng.uniform(-1, 1) * math.exp(-31 * t) * 0.68)
    if horns:
        for delay, gain in [(0.037, 0.18), (0.063, 0.13), (0.113, 0.11)]:
            n = round(delay * RATE)
            for i in range(n, len(mix)):
                mix[i] += gain * mix[i - n]
    # Round the sharp oscillator edges and tuck the metallic attack behind the score.
    low = 0.0
    for i, sample in enumerate(mix):
        low += (0.19 if horns else 0.27) * (sample - low)
        mix[i] = low
    scale = peak * 32767 / max(map(abs, mix))
    pcm = array.array("h", (round(x * scale * min(1, i / 15, (len(mix) - i - 1) / 400))
                            for i, x in enumerate(mix)))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(OUT / (name + ".wav")), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", ""))
        stream.writeframes(pcm.tobytes())


if __name__ == "__main__":
    render("hover", 0.083, 0.16, [(0, 81, 0.016, 1), (0.006, 69, 0.012, 0.45)])
    render("confirm", 0.34, 0.32, [(0, 69, 0.045, 1), (0.065, 81, 0.06, 0.84)],
           drums=[(0, 0.42)])
    render("deploy", 1.18, 0.46, [(0.26, 81, 0.13, 0.48)],
           [(0, 50, 0.14, 0.8), (0.26, 57, 0.43, 0.9), (0.26, 38, 0.46, 0.68)],
           [(0, 1), (0.125, 0.54), (0.26, 1.3)])
    render("victory", 2.08, 0.53, [(0, 81, 0.12, 0.55), (0.66, 86, 0.23, 0.76)],
           [(0, 50, 0.54, 0.6), (0, 57, 0.18, 0.95), (0.23, 62, 0.12, 0.98),
            (0.41, 66, 0.16, 1), (0.66, 69, 0.76, 0.92), (0.66, 54, 0.8, 0.6),
            (0.66, 38, 0.87, 0.76)], [(0, 1.15), (0.41, 0.64), (0.53, 0.68), (0.66, 1.4)])
    render("defeat", 1.85, 0.44, [(0.58, 62, 0.21, 0.41)],
           [(0, 57, 0.24, 0.85), (0.29, 53, 0.21, 0.84), (0.58, 50, 0.71, 0.85),
            (0.58, 38, 0.8, 0.78)], [(0, 0.79), (0.58, 1)])
