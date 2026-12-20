"""Master the nine downloaded fal.ai MP3s for Aetherwatch. Requires NumPy and FFmpeg."""

import subprocess
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "artifacts/battle-audio/raw"
OUT = ROOT / "games/aetherwatch"
RATE = 44100


def read(name):
    pcm = subprocess.check_output(
        [
            "ffmpeg",
            "-v",
            "error",
            "-i",
            str(RAW / (name + ".mp3")),
            "-ar",
            str(RATE),
            "-ac",
            "2",
            "-f",
            "f32le",
            "-",
        ]
    )
    return np.frombuffer(pcm, "<f4").reshape(-1, 2)


def write(name, data, *options):
    assert np.isfinite(data).all() and np.max(np.abs(data)) < 1
    subprocess.run(
        [
            "ffmpeg",
            "-v",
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
            *options,
            str(OUT / name),
        ],
        input=data.astype("<f4").tobytes(),
        check=True,
    )


def loop(name, gain_db):
    # 60 seconds spans 24, 27 and 30 complete bars at 96, 108 and 120 bpm.
    # Crossfade the next downbeat over the opening, avoiding the closing tails.
    source = read(name)
    length = RATE * 60
    width = RATE // 2
    body = source[:length].copy()
    angle = np.linspace(0, np.pi / 2, width)[:, None]
    body[:width] = source[length : length + width] * np.cos(angle) + body[
        :width
    ] * np.sin(angle)
    body *= 10 ** (gain_db / 20)
    # Sound::Stream skips the first 20 ms on rewind after overlapping them.
    write(
        name + ".ogg", np.vstack([body[-882:], body]), "-c:a", "libvorbis", "-q:a", "7"
    )


def hit(name, start_ms, end_ms, peak_db):
    sound = read(name)[
        round(start_ms * RATE / 1000) : round(end_ms * RATE / 1000)
    ].copy()
    sound[:44] *= np.linspace(0, 1, 44)[:, None]
    sound[-882:] *= np.linspace(1, 0, 882)[:, None]
    sound *= 10 ** (peak_db / 20) / np.max(np.abs(sound))
    write(("strike" if name == "blade" else name) + ".wav", sound, "-c:a", "pcm_s16le")


if __name__ == "__main__":
    loop("meridian", -1)
    loop("viaduct", -3)
    loop("engine", -4.5)
    hit("lance", 16, 520, -8)
    hit("blade", 151, 552, -9)
    hit("heavy", 0, 620, -9)
    hit("cast", 0, 285, -14)
    hit("burst", 0, 590, -8)
    hit("step", 17, 186, -15)
