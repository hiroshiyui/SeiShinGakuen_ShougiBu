#!/usr/bin/env python3
"""Play promote, check and checkmate as tiny MIDI scores, through TiMidity++.

    ./tools/gen_midi_sounds.py               # rewrite them in assets/sounds/
    ./tools/gen_midi_sounds.py --out DIR     # write somewhere else, to compare
    ./tools/gen_midi_sounds.py --midi DIR    # keep the .mid files too

The plain wooden sounds come from gen_sounds.py.

Needs numpy, timidity and the FluidR3 GM soundfont (Debian/Ubuntu:
`timidity fluid-soundfont-gm`). The scores below are ours; the instrument
samples are FluidR3's (Frank Wen, MIT licence: assets/sounds/LICENSE-FluidR3.txt). The soundfont is named here
on purpose instead of taken from the system's timidity.cfg, which may point
at one under another licence.
"""

import argparse
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np

from gen_sounds import OUT, RATE, finish, room, seconds, write_wav

SOUNDFONT = Path("/usr/share/sounds/sf2/FluidR3_GM.sf2")

# General MIDI programs (from 0), one channel each. Channel 9 is the drum kit.
SHAMISEN, KOTO, TAIKO = 106, 107, 116
CHANNELS = {SHAMISEN: 0, KOTO: 1, TAIKO: 2}
DRUMS = 9
SIDE_STICK, CLAVES, LO_BLOCK = 37, 75, 77

# name: (length in s, loudness, [(start ms, instrument, note, velocity, hold ms)])
# Loudness is the same measure, and the same values, as in gen_sounds.py.
SCORES = {
    # A rising fifth on the koto: D5, A5.
    "promote": (0.60, 0.14, [
        (0, DRUMS, LO_BLOCK, 100, 80), (0, DRUMS, SIDE_STICK, 80, 80),
        (60, KOTO, 74, 95, 400), (140, KOTO, 81, 105, 400)]),
    # Claves for 拍子木, over an open fifth on the shamisen: E4, B4.
    "check": (0.60, 0.19, [
        (0, DRUMS, LO_BLOCK, 70, 80), (0, DRUMS, SIDE_STICK, 50, 80),
        (90, DRUMS, CLAVES, 127, 200),
        (90, SHAMISEN, 64, 120, 350), (90, SHAMISEN, 71, 110, 350)]),
    # Two claps, as at the end of a kabuki play, and the koto closes on the
    # 都節 half step, F4 to E4, with the low E and the drum under it.
    "checkmate": (1.60, 0.20, [
        (0, DRUMS, LO_BLOCK, 70, 80), (0, DRUMS, SIDE_STICK, 50, 80),
        (140, DRUMS, CLAVES, 95, 200), (140, KOTO, 69, 90, 250),
        (270, KOTO, 65, 95, 250),
        (420, DRUMS, CLAVES, 120, 300), (420, TAIKO, 55, 100, 500),
        (420, KOTO, 64, 110, 1100), (420, KOTO, 52, 100, 1100)]),
}


def varlen(n: int) -> bytes:
    out = [n & 0x7F]
    while n := n >> 7:
        out.append(n & 0x7F | 0x80)
    return bytes(reversed(out))


def midi(score) -> bytes:
    """A format 0 file. 480 ticks a beat and 480 ms a beat: 1 tick = 1 ms."""
    events = [(0, 0, b"\xff\x51\x03" + (480_000).to_bytes(3, "big"))]
    for program, channel in CHANNELS.items():
        events.append((0, 1, bytes([0xC0 | channel, program])))
    for start, instrument, note, velocity, hold in score:
        channel = CHANNELS.get(instrument, DRUMS)
        events.append((start, 3, bytes([0x90 | channel, note, velocity])))
        events.append((start + hold, 2, bytes([0x80 | channel, note, 0])))
    track, now = b"", 0
    for at, _, data in sorted(events):
        track += varlen(at - now) + data
        now = at
    track += varlen(1000) + b"\xff\x2f\x00"  # room for the last note to ring
    return (b"MThd" + struct.pack(">IHHH", 6, 0, 1, 480)
            + b"MTrk" + struct.pack(">I", len(track)) + track)


def render(mid: Path) -> np.ndarray:
    """Dry and mono; gen_sounds.room() adds the room, as for the other set."""
    with tempfile.TemporaryDirectory() as tmp:
        cfg, out = Path(tmp) / "timidity.cfg", Path(tmp) / "out.wav"
        cfg.write_text(f'soundfont "{SOUNDFONT}"\n')
        subprocess.run(["timidity", "-c", str(cfg), "-OwM1sl", "-s", str(RATE), "-A60",
                        "-EFreverb=0", "-EFchorus=0", "-o", str(out), str(mid)],
                       check=True, stdout=subprocess.DEVNULL)
        with wave.open(str(out)) as f:
            return np.frombuffer(f.readframes(f.getnframes()), "<i2") / 32768


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", type=Path, default=OUT, help="folder for the .wav files")
    parser.add_argument("--midi", type=Path, help="folder to keep the .mid files in")
    args = parser.parse_args()
    if not SOUNDFONT.exists():
        parser.error(f"{SOUNDFONT} is missing: install fluid-soundfont-gm")
    args.out.mkdir(parents=True, exist_ok=True)
    if args.midi:
        args.midi.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for seed, (name, (length, loudness, score)) in enumerate(SCORES.items(), start=4):
            mid = (args.midi or Path(tmp)) / f"{name}.mid"
            mid.write_bytes(midi(score))
            x = render(mid)
            start = np.argmax(np.abs(x) > 0.01 * np.abs(x).max())  # drop the silence before
            x = x[start: start + seconds(length)]
            x = np.pad(x, (0, seconds(length) - len(x)))
            x = finish(room(x, np.random.default_rng(seed)), loudness)
            write_wav(args.out / f"{name}.wav", x)


if __name__ == "__main__":
    main()
