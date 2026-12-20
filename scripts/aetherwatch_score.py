"""Render the three legacy Aetherwatch arena loops with NumPy and SoX."""

from pathlib import Path
import subprocess
import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parents[1] / "artifacts" / "legacy-score"
# Chord roots, thirds, fifths, colour tones and two-bar lead phrases in MIDI.
SCORES = [
    (
        "meridian",
        96,
        [
            (38, 4, 7, 11),
            (33, 4, 7, 14),
            (35, 3, 7, 10),
            (31, 4, 7, 11),
            (40, 3, 7, 10),
            (35, 3, 7, 10),
            (31, 4, 7, 14),
            (33, 4, 7, 14),
        ],
        [
            [69, 74, 78, 76, 73, 69],
            [71, 78, 81, 79, 78, 74],
            [76, 79, 83, 81, 78, 76],
            [74, 71, 69, 73, 76, 81],
        ],
    ),
    (
        "viaduct",
        108,
        [
            (30, 3, 7, 10),
            (38, 4, 7, 11),
            (33, 4, 7, 11),
            (40, 4, 7, 14),
            (35, 3, 7, 10),
            (38, 4, 7, 11),
            (30, 3, 7, 14),
            (37, 4, 7, 10),
        ],
        [
            [73, 69, 68, 66, 69, 73],
            [76, 73, 71, 68, 66, 64],
            [66, 69, 73, 74, 78, 76],
            [73, 76, 81, 80, 77, 73],
        ],
    ),
    (
        "engine",
        120,
        [
            (38, 3, 7, 14),
            (34, 4, 7, 11),
            (29, 4, 7, 14),
            (36, 4, 7, 14),
            (31, 3, 7, 10),
            (38, 3, 7, 10),
            (34, 4, 7, 11),
            (33, 4, 7, 10),
        ],
        [
            [74, 77, 81, 82, 81, 77],
            [72, 77, 81, 79, 76, 72],
            [79, 82, 86, 81, 77, 74],
            [77, 74, 70, 69, 73, 76],
        ],
    ),
]


def render(index, name, bpm, chords, melodies):
    rng = np.random.default_rng(421 + index)
    beat = 60 / bpm
    bars = 32
    mix = np.zeros((round(bars * 4 * beat * RATE), 2))

    def put(start, signal, gain, pan=0):
        i = round(start * beat * RATE) % len(mix)
        audio = signal[:, None] * gain * np.sqrt([1 - pan, 1 + pan])
        n = min(len(mix) - i, len(signal))
        mix[i : i + n] += audio[:n]
        mix[: len(audio) - n] += audio[n:]

    def play(start, pitch, duration, voice, gain, pan=0):
        t = np.arange(round(duration * beat * RATE)) / RATE
        phase = 2 * np.pi * 440 * 2 ** ((pitch - 69) / 12) * t
        attack, release = 0.006, 0.045
        if voice == "pad":
            attack, release = 0.38, 0.48
            s = sum(
                np.sin(phase * ratio + k) * amp
                for k, (ratio, amp) in enumerate(
                    [
                        (1, 0.6),
                        (0.997, 0.4),
                        (1.004, 0.45),
                        (2, 0.24),
                        (3, 0.14),
                        (4, 0.08),
                    ]
                )
            )
            s *= 0.82 + 0.18 * np.sin(t * 4 + pitch)
        elif voice == "bass":
            s = (
                np.sin(phase)
                + 0.34 * np.sin(phase * 2)
                + 0.21 * np.sin(phase * 3) * np.exp(-6 * t)
            ) * np.exp(-1.7 * t)
        elif voice == "bell":
            s = (
                np.sin(phase)
                + 0.48 * np.sin(2.007 * phase) * np.exp(-4 * t)
                + 0.21 * np.sin(4.21 * phase) * np.exp(-12 * t)
            ) * np.exp(-5 * t)
        else:
            attack, release = 0.046, 0.13
            phase += 0.13 * np.sin(31 * t) * np.minimum(1, 4 * t)
            s = (
                np.sin(phase)
                + 0.32 * np.sin(phase * 2.003)
                + 0.19 * np.sin(3 * phase)
                + 0.12 * np.sin(phase * 0.5)
            )
            s *= 0.64 + 0.36 * np.exp(-6 * t)
        env = np.clip(t / attack, 0, 1) * np.clip((t[-1] - t) / release, 0, 1)
        put(start, s * env, gain, pan)

    for bar in range(bars):
        base = bar * 4
        part = bar // 8
        root, third, fifth, top = chords[bar % 8]
        notes = [root + 24 + x for x in (0, third, fifth, top)]
        for j, p in enumerate(notes):
            play(base - 0.2, p, 5.2, "pad", 0.078, [-0.7, 0.48, -0.3, 0.78][j])
        pulse = [[0, 1.5, 2.5], [0, 0.75, 1.5, 2, 3.5], [0, 0.5, 1.5, 2, 2.5, 3.5]][
            index
        ]
        for j, b in enumerate(pulse):
            play(
                base + b,
                root + (12 if j % 3 == 2 else 0),
                0.47 if j else 0.73,
                "bass",
                0.23 if not j else 0.16,
            )
        arp = [
            [0, 2, 3, 1, 2, 1, 3, 2],
            [2, 1, 0, 3, 1, 0, 2, 1],
            [0, 1, 2, 3, 2, 1, 3, 2],
        ][index]
        for j, n in enumerate(arp):
            if part == 2 and j % 2 == 1:
                continue
            play(
                base + j * 0.5,
                notes[n] + (12 if j % 4 == 2 else 0),
                1.28,
                "bell",
                0.087 if j % 2 else 0.064,
                0.46 * (-1) ** j,
            )
        if bar % 2 == 0 and (part != 2 or bar % 4 == 0):
            rhythm = [
                (0, 1.35),
                (1.5, 0.45),
                (2, 1.75),
                (4, 1.4),
                (5.5, 0.45),
                (6, 1.55),
            ]
            if index == 1:
                rhythm = [
                    (0.5, 0.93),
                    (1.5, 1.3),
                    (3, 0.8),
                    (4, 1.9),
                    (6, 0.9),
                    (7, 0.7),
                ]
            if index == 2:
                rhythm = [(0, 0.7), (0.75, 0.7), (1.5, 2.2), (4, 1), (5, 0.9), (6, 1.7)]
            for j, (on, length) in enumerate(rhythm):
                note = melodies[bar % 8 // 2][j]
                play(
                    base + on,
                    note,
                    length + 0.12,
                    "bell" if part == 0 else "lead",
                    0.16,
                    -0.12,
                )
                if part == 3 or part == 1 and j == 2:
                    play(base + on + 0.02, note - 12, length + 0.1, "lead", 0.085, 0.28)
        # Gear ticks, brushed backbeat and a soft falling-pitch analog kick.
        t = np.arange(RATE // 2) / RATE
        for j in range(8):
            noise = rng.standard_normal(len(t))
            tick = np.diff(noise, prepend=0) * np.exp(-95 * t) + np.sin(
                2 * np.pi * t * (2300 if j % 2 else 1650)
            ) * np.exp(-170 * t)
            put(base + j * 0.5, tick, 0.017 if j % 2 else 0.009, 0.7 * (-1) ** j)
        if part != 2 or bar % 8 >= 6:
            for b in (
                [0, 2] if index == 0 else [0, 1.5, 2.5] if index == 1 else [0, 1, 2, 3]
            ):
                put(
                    base + b,
                    np.sin(2 * np.pi * (53 * t + 1.7 * (1 - np.exp(-37 * t))))
                    * np.exp(-11 * t),
                    0.27,
                )
            for b in (1, 3):
                brush = rng.standard_normal(len(t))
                put(
                    base + b,
                    (
                        np.convolve(brush, [0.25, 0.5, 0.25], "same")
                        + 0.3 * np.sin(t * 1170)
                    )
                    * np.exp(-18 * t),
                    0.074,
                    0.15,
                )
    # Circular delays keep the reverb in time when playback wraps.
    for delay, amount in [
        (0.75 * beat, 0.17),
        (1.5 * beat, 0.08),
        (0.041, 0.12),
        (0.063, 0.09),
        (0.109, 0.07),
    ]:
        mix += amount * np.roll(mix[:, ::-1], round(RATE * delay), axis=0)
    mix = np.tanh(0.14 * mix / mix.std())
    # The engine overlaps the first 20 ms on each rewind.
    mix = np.concatenate([mix[-882:], mix])
    subprocess.run(
        [
            "sox",
            "-t",
            "f32",
            "-r",
            str(RATE),
            "-c",
            "2",
            "-",
            "-C",
            "6",
            str(OUT / (name + ".ogg")),
        ],
        input=mix.astype("float32").tobytes(),
        check=True,
    )


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for i, score in enumerate(SCORES):
        render(i, *score)
