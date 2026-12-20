"""Render The Iron Procession, the 30-second Aetherwatch prologue cue.

Requires NumPy and FFmpeg with libvorbis. Ten bars in 4/4 at 80 bpm give
each shot two bars. All instruments and the hall response are synthesized.
"""

from pathlib import Path
import subprocess

import numpy as np

RATE = 44100
BEAT = 0.75
TAU = 2 * np.pi
OUT = Path(__file__).resolve().parents[1] / "games/aetherwatch/vigil.ogg"


def clock(duration):
    return np.arange(round(duration * RATE)) / RATE


def hall(send, rng):
    """Stone nave with distinct early reflections and a diffuse stereo tail."""
    wet = np.zeros((len(send), 2))
    for left_ms, right_ms, gain in [(29, 36, 0.21), (54, 47, 0.16), (73, 86, 0.11)]:
        for ch, delay in enumerate((left_ms, right_ms)):
            offset = round(RATE * delay / 1000)
            wet[offset:, ch] += gain * send[:-offset]

    # Bass rolls off below 160 Hz to leave the pulse of the drums clear.
    # The mids ring for 3.8 seconds. High frequencies decay twice as fast.
    t = clock(4)
    n = 1 << (len(t) + len(send)).bit_length()
    hz = np.fft.rfftfreq(n, 1 / RATE)
    source = np.fft.rfft(send, n) * hz**2 / (hz**2 + 160**2)
    age = np.maximum(t - 0.052, 0)
    buildup = 1 - np.exp(-age / 0.044)
    diffuse = np.zeros_like(wet)
    for ch in range(2):
        scatter = rng.normal(size=len(t)) * buildup
        mids = np.fft.rfft(scatter * np.exp(-1.82 * age), n)
        highs = np.fft.rfft(scatter * np.exp(-3.64 * age), n)
        blend = 1 / (1 + (hz / 2400) ** 2)
        response = (mids * blend + highs * (1 - blend)) / (1 + (hz / 7800) ** 2)
        tail = np.fft.irfft(source * response, n)[: len(send)]
        diffuse[:, ch] = tail * (0.55 * send.std() / tail.std())
    # Spread the late return while preserving the mono mix and initial hits.
    side = (diffuse[:, 0] - diffuse[:, 1]) * 0.36
    diffuse[:, 0] += side
    diffuse[:, 1] -= side
    return wet + diffuse


def render():
    rng = np.random.default_rng(1907)
    mix = np.zeros((30 * RATE, 2))

    send = np.zeros(len(mix))

    def put(beat, signal, gain, pan=0, depth=1):
        start = round(beat * BEAT * RATE)
        dest = mix[start : start + len(signal)]
        send[start : start + len(dest)] += gain * depth * signal[: len(dest)]
        dest += gain * signal[: len(dest), None] * np.sqrt([1 - pan, 1 + pan])

    def section(beat, note, beats, gain, pan, brass=False):
        # Slightly different intonation, breath and vibrato for each desk.
        length = beats * BEAT
        attack = min(0.18 if not brass else 0.085, length * 0.32)
        t = clock(length + 0.3)
        env = np.minimum(1, t / attack) ** 1.4
        env *= np.clip(1 - (t - length) / 0.3, 0, 1) ** 2
        env *= 0.68 + 0.32 * np.sin(np.pi * np.minimum(t / length, 1))
        freq = 440 * 2 ** ((note - 69) / 12)
        for i in range(4):
            hz = freq * (1 + rng.normal(0, 0.003))
            vib = np.sin(TAU * rng.uniform(4.4, 5.6) * t + rng.uniform(0, TAU))
            phase = TAU * hz * (t + 0.00009 * vib + 0.0006 * np.exp(-24 * t))
            phase += rng.uniform(0, TAU)
            # Brass opens into the accent. Strings retain bow rasp at low levels.
            if brass:
                voice = np.sin(phase + (0.28 + 0.54 * env) * np.sin(phase))
                voice += 0.29 * env * np.sin(3 * phase + 0.68 * np.sin(phase))
                # A little upper brass bite on the accented notes.
                voice += 0.13 * env**2 * np.sin(6 * phase + 0.85 * np.sin(phase))
            else:
                voice = np.zeros_like(t)
                for n in range(1, 13):
                    voice += np.sin(phase * n + 0.6 * n) / n**1.18
                voice += 0.017 * rng.normal(size=len(t))
            put(
                beat + rng.uniform(0, 0.026),
                env * voice,
                gain * (0.59 if brass else 0.5),
                pan + 0.11 * (i - 1.5),
                depth=0.85 if brass else 1.1,
            )

    def drum(beat, gain, snare=False):
        t = clock(0.42 if snare else 1.6)
        noise = rng.normal(size=len(t))
        if snare:
            wire = np.convolve(noise, [0.3, 0.4, 0.1, -0.36, -0.32], "same")
            drumhead = np.sin(TAU * (182 * t - 0.54 * np.exp(-40 * t)))
            sound = wire * np.exp(-17 * t) + drumhead * np.exp(-32 * t)
        else:
            ph = TAU * (52 * t - 0.69 * np.exp(-38 * t))
            sound = (
                np.sin(ph) + 0.52 * np.sin(ph * 1.51) + 0.27 * np.sin(ph * 2.07)
            ) * np.exp(-4 * t)
            sound += 0.27 * noise * np.exp(-56 * t)
        put(
            beat,
            sound * np.minimum(1, t * 900),
            gain * 1.09,
            0.25 if snare else -0.06,
            depth=0.73 if snare else 0.45,
        )

    def bell(beat, note, gain):
        t = clock(5)
        ph = TAU * 440 * 2 ** ((note - 69) / 12) * t
        tone = sum(
            np.sin(r * ph) * np.exp(-(0.63 + r * 0.31) * t) / r**0.68
            for r in (1, 2.01, 2.39, 3.03, 4.16, 5.42, 6.83)
        )
        put(beat, tone * np.minimum(1, t * 200), gain, -0.32, depth=1.45)

    # A low D pedal, a descending lament, then an unresolved fifth.
    chords = [
        (38, 45, 53),
        (38, 46, 52),
        (38, 45, 53),
        (34, 41, 50),
        (31, 43, 50),
        (33, 40, 49),
        (38, 45, 53),
        (39, 46, 55),
        (33, 40, 49),
        (38, 45, 50),
    ]
    for bar, (bass, mid, top) in enumerate(chords):
        b = bar * 4
        section(b, bass - 12, 3.82, 0.16, -0.12)
        section(b, mid, 3.85, 0.126, 0.53)
        section(b, top, 3.72, 0.103, -0.55)
        if 2 <= bar < 9:
            for j in range(8):
                section(
                    b + j / 2,
                    bass + (12 if j % 4 == 3 else 0),
                    0.23,
                    0.135 if j % 2 == 0 else 0.071,
                    -0.37,
                )
        drum(b, 0.69)
        if bar < 9:
            drum(b + 2, 0.43)
        if 1 <= bar <= 8:
            # Flams and alternating strokes, increasing to a roll before each cut.
            for offset, vol in [
                (0, 0.23),
                (0.75, 0.093),
                (1, 0.32),
                (1.5, 0.12),
                (2, 0.22),
                (2.75, 0.11),
                (3, 0.34),
            ]:
                if offset in (1, 3):
                    drum(b + offset - 0.035, 0.087, True)
                drum(b + offset, vol * (0.5 if bar == 1 else 1), True)
            count = 8 if bar in (3, 5, 7, 8) else 3
            for i in range(count):
                drum(b + 3 + (i + 1) / (count + 1), 0.074 + 0.11 * i / count, True)

    for beat, note, length in [
        (0, 50, 2.65),
        (3, 45, 0.8),
        (4, 46, 1.75),
        (6, 45, 1.7),
        (8, 50, 1.4),
        (9.5, 50, 0.4),
        (10, 57, 1.75),
        (12, 58, 2.65),
        (15, 53, 0.78),
        (16, 55, 2.6),
        (19, 53, 0.7),
        (20, 52, 1.8),
        (22, 49, 1.76),
        (24, 50, 1.4),
        (25.5, 57, 0.42),
        (26, 62, 1.62),
        (28, 63, 2.7),
        (31, 58, 0.7),
        (32, 57, 1.38),
        (33.5, 52, 0.42),
        (34, 49, 1.69),
        (36, 50, 3.1),
    ]:
        section(beat, note, length, 0.19 if beat < 8 else 0.27, 0.16, True)
        if beat >= 8:
            section(beat, note - 12, length, 0.18, -0.23, True)
    for beat, note in [(0, 50), (24, 50), (28, 57), (32, 52), (36, 38)]:
        bell(beat, note, 0.22)

    mix += hall(send, rng)
    # Leave space in the opening vigil and swell into the ignition at 21 s.
    mix *= np.interp(
        clock(30),
        [0, 5, 6, 12, 18, 20.9, 21, 24, 27, 28.6, 30],
        [0.51, 0.56, 0.78, 0.68, 0.91, 0.78, 1.16, 1.04, 1, 0.84, 0],
    )[:, None]
    mix = 0.87 * np.tanh(0.197 * mix / mix.std())
    subprocess.run(
        [
            "ffmpeg",
            "-loglevel",
            "error",
            "-y",
            "-f",
            "f32le",
            "-ar",
            str(RATE),
            "-ac",
            "2",
            "-i",
            "-",
            "-c:a",
            "libvorbis",
            "-q:a",
            "6",
            str(OUT),
        ],
        input=mix.astype("<f4").tobytes(),
        check=True,
    )


if __name__ == "__main__":
    render()
