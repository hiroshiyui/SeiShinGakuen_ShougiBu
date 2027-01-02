#!/usr/bin/env python3
"""Synthesise the wooden sound effects: click, move and capture.

    ./tools/gen_sounds.py              # rewrite them in assets/sounds/
    ./tools/gen_sounds.py --out DIR    # write somewhere else, to compare

No recordings are used. promote, check and checkmate have instruments in
them and come from gen_midi_sounds.py.

Needs numpy. The output is the same on every run (fixed random seeds), so
the files can always be made again from this script.

How it works: a struck object rings at a few fixed frequencies ("modes"),
each dying away at its own speed. strike() hits such a set of modes with a
very short push and a little noise. A shogi board is a thick, soft block
with many low, quickly dying modes; the piece is small and hard.

Keep the cues short: an earlier set of 1-2 s koto phrases was dropped
because it got in the way of the game.
"""

import argparse
import wave
from pathlib import Path

import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds"

# (frequency in Hz, level, seconds to fall to 1/e)
BOARD = [(236, 0.35, .032), (412, 0.50, .030), (655, 0.75, .026), (930, 0.90, .022),
         (1290, 1.00, .019), (1780, 1.00, .015), (2450, 0.90, .011), (3350, 0.70, .008)]
# The piece itself: small and hard, so high and gone at once.
PIECE = [(2900, 0.80, .009), (4300, 0.80, .007), (6100, 0.60, .005)]


def seconds(t: float) -> int:
    return int(round(t * RATE))


def convolve(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    n = len(a) + len(b) - 1
    return np.fft.irfft(np.fft.rfft(a, n) * np.fft.rfft(b, n), n)


def strike(modes, length, rng, contact=0.00025, noise=0.5, pitch=1.0, ring=1.0):
    """Hit `modes`. A longer `contact` (s) is a softer, duller hit."""
    t = np.arange(seconds(length)) / RATE
    body = np.zeros_like(t)
    for freq, level, decay in modes:
        # No two hits on wood are the same: nudge each mode a little.
        f = freq * pitch * (1 + rng.uniform(-0.003, 0.003))
        body += level * np.exp(-t / (decay * ring)) * np.sin(2 * np.pi * f * t)
    push = np.sin(np.pi * np.arange(seconds(contact)) / seconds(contact))
    push /= push.sum()
    grit = rng.standard_normal(seconds(0.006)) * np.exp(-np.arange(seconds(0.006)) / seconds(0.0012))
    grit *= noise / np.sqrt(np.sum(grit ** 2))
    hit = convolve(body, push) + 0.5 * convolve(body, grit)[: len(body) + len(push) - 1]
    return hit[: len(t)]


def mix(length, *parts):
    """Lay (start, gain, samples) on top of each other."""
    out = np.zeros(seconds(length))
    for start, gain, samples in parts:
        at = seconds(start)
        n = min(len(samples), len(out) - at)
        out[at: at + n] += gain * samples[:n]
    return out


def room(dry, rng, level=0.10, size=0.035):
    """A quiet, small clubroom around the sound."""
    n = seconds(size * 4)
    tail = rng.standard_normal(n) * np.exp(-np.arange(n) / seconds(size))
    tail = np.convolve(tail, np.ones(6) / 6, mode="same")  # soft walls
    tail[: seconds(0.004)] = 0
    tail /= np.sqrt(np.sum(tail ** 2))
    return dry + level * convolve(dry, tail)[: len(dry)]


def finish(x, loudness, peak=0.75):
    """Scale so that the loudest 30 ms have this RMS, then fade the end."""
    x = x - x.mean()
    win = seconds(0.03)
    power = np.convolve(np.pad(x ** 2, (0, win)), np.ones(win) / win, mode="valid")
    x = x * loudness / np.sqrt(power.max())
    top = np.abs(x).max()
    if top > peak:
        x = x * peak / top
    fade = min(seconds(0.03), len(x) // 4)
    x[-fade:] *= np.linspace(1, 0, fade) ** 2
    return x


def snap(rng, length=0.2, **kw):
    """パチッ: a piece set down hard on the board."""
    return mix(length, (0, 1.0, strike(BOARD, length, rng, **kw)),
               (0, 0.90, strike(PIECE, 0.05, rng, contact=0.0001, noise=0.8)),
               # The back edge lands just after the front edge.
               (0.011, 0.30, strike(BOARD, length, rng, pitch=1.12, ring=0.7)))


def click(rng):
    # Buttons: a fingernail on wood. Heard all the time, so barely there.
    return finish(strike(PIECE + BOARD[3:6], 0.06, rng, contact=0.0002, pitch=0.8, ring=0.6), 0.055)


def move(rng):
    return finish(room(snap(rng), rng), 0.12)


def capture(rng):
    # The taken piece is knocked away first, then ours lands, a bit heavier.
    return finish(room(mix(0.28, (0, 0.50, strike(PIECE + BOARD[4:], 0.06, rng, pitch=0.85, ring=1.4)),
                           (0.070, 1.0, snap(rng, pitch=0.90, ring=1.15))), rng), 0.16)


SOUNDS = [click, move, capture]


def write_wav(path: Path, samples: np.ndarray) -> None:
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(np.round(samples * 32767).astype("<i2").tobytes())
    print(f"{path.name:14} {len(samples) / RATE:.2f} s  peak {np.abs(samples).max():.2f}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", type=Path, default=OUT, help="folder to write to")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for seed, make in enumerate(SOUNDS, start=1):
        write_wav(args.out / f"{make.__name__}.wav", make(np.random.default_rng(seed)))


if __name__ == "__main__":
    main()
