#!/usr/bin/env python3
"""Check a track from tools/gen_music.py for faults that can be measured.

    check_track.py title                          # the file in assets/music/
    check_track.py title --dir DIR --stems DIR    # a trial render

It cannot tell whether the music is good: only a person listening can.
Exits with 1 when something is a fault; "look" lines need a judgement.
"""

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(REPO / "tools"))
import gen_music as gm  # noqa: E402

NAMES = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
# Chords are in these parts, so a clash between them is the chord itself.
BACKING = {"guitar", "epiano", "strings", "pad", "bass"}
UNPITCHED = {"brush", "shaker", "piece"}
faults = 0


def name(note):
    return f"{NAMES[note % 12]}{note // 12 - 1}"


def report(ok, text, fault="FAULT"):
    global faults
    faults += not ok and fault == "FAULT"
    print(f"{'ok' if ok else fault:5}  {text}")


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le",
                          "-ac", "2", "-ar", str(gm.RATE), "-"], check=True, capture_output=True)
    return np.frombuffer(raw.stdout, "<f4").reshape(-1, 2).T.astype(float)


def db(x):
    return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-9)


def highpass(x, cut):
    f = np.fft.rfftfreq(x.shape[-1], 1 / gm.RATE)
    gain = (f / cut) ** 4 / (1 + (f / cut) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * gain, x.shape[-1])


def check_file(path, track):
    score, _, beat_ms, _, target = track
    intro, intro_bars, body, body_bars = score()
    bar = gm.BEATS * beat_ms / 1000
    if not body_bars:
        return check_jingle(path, gm.seconds(intro_bars * bar + gm.RING / 1000), target)
    jump = gm.seconds((intro_bars + gm.OVERLAP) * bar)
    length = gm.seconds((intro_bars + body_bars + gm.OVERLAP) * bar)
    sidecar = Path(f"{path}.import")
    if sidecar.exists():
        settings = dict(row.split("=", 1) for row in sidecar.read_text().splitlines() if "=" in row)
        report(settings.get("loop") == "true"
               and abs(float(settings.get("loop_offset", 0)) - jump / gm.RATE) < 1e-6,
               f"{sidecar.name} has loop=true and loop_offset={jump / gm.RATE:g}")
    x = decode(path)
    report(x.shape[1] == length, f"length {x.shape[1]} samples, expected {length}")
    report(np.abs(x).max() < 0.9, f"peak {np.abs(x).max():.2f}")
    level = gm.loudness(x)
    report(abs(level - target) < 1, f"loudness {level:.1f} LUFS, wanted {target}")
    # Before the end and before the place it jumps to, the sound must agree.
    n = gm.seconds(1.0)
    # TiMidity drifts by a sample or so over a minute, which nobody can hear.
    a = x[:, length - n: length - 4]
    apart = min(db(a - x[:, jump - n + lag: jump - 4 + lag]) for lag in range(-4, 5)) - db(a)
    # Vorbis coding noise alone gives about -18 dB; the mix before it, -40 dB.
    report(apart < -15, f"loop seam: the two sides differ by {apart:.0f} dB (want under -15)")
    # A step at the jump itself would click.
    step = np.abs(x[:, jump] - x[:, -1]).max()
    usual = np.percentile(np.abs(np.diff(x[:, length - n:])), 99.9)
    report(step <= usual * 2, f"step at the jump {step:.4f}, usual steps up to {usual:.4f}")


def check_jingle(path, length, target):
    """A track that plays once: it must not loop, and must end in silence."""
    sidecar = Path(f"{path}.import")
    if sidecar.exists():
        report("loop=false" in sidecar.read_text().splitlines(), f"{sidecar.name} has loop=false")
    x = decode(path)
    report(x.shape[1] == length, f"length {x.shape[1] / gm.RATE:.1f} s, expected {length / gm.RATE:.1f} s")
    report(np.abs(x).max() < 0.9, f"peak {np.abs(x).max():.2f}")
    level = gm.loudness(x)
    report(abs(level - target) < 1, f"loudness {level:.1f} LUFS, wanted {target}")
    end = db(x[:, -gm.seconds(0.1):]) - db(x)
    report(end < -25, f"the last 0.1 s is {end:.0f} dB under the rest (want under -25)")


def check_midi(path, ogg, track):
    """Play the .mid by itself: it must be the same piece as the .ogg."""
    score, _, beat_ms, _, _ = track
    intro, intro_bars, _, body_bars = score()
    if not path.exists():
        return report(False, f"{path.name} is missing")
    with tempfile.TemporaryDirectory() as tmp:
        cfg, wav = Path(tmp) / "timidity.cfg", Path(tmp) / "out.wav"
        cfg.write_text(f'soundfont "{gm.SOUNDFONT}"\n')
        subprocess.run(["timidity", "-c", str(cfg), "-OwS1sl", "-s", str(gm.RATE), "-A40",
                        "-EFreverb=0", "-EFchorus=0", "-o", str(wav), str(path)],
                       check=True, stdout=subprocess.DEVNULL)
        midi = decode(wav)
    # TiMidity leaves out the silence before the first note.
    rest = min(note[0] for notes in intro.values() for note in notes) * beat_ms / 1000
    midi = np.pad(midi, ((0, 0), (gm.seconds(rest), 0)))
    length = gm.seconds((intro_bars + body_bars) * gm.BEATS * beat_ms / 1000)
    report(abs(midi.shape[1] - length) < 4 * gm.RATE,
           f"{path.name} plays {midi.shape[1] / gm.RATE:.1f} s, the piece once is {length / gm.RATE:.1f} s")

    def notes_heard(x):
        """How strong each of the 12 notes is, in every half beat."""
        hop = gm.seconds(beat_ms / 2000)
        x = x[:, : length // hop * hop].mean(axis=0)
        frames = np.abs(np.fft.rfft(x.reshape(-1, hop) * np.hanning(hop), 1 << 15))
        freq = np.fft.rfftfreq(1 << 15, 1 / gm.RATE)
        use = (freq > 200) & (freq < 2000)
        which = np.round(69 + 12 * np.log2(freq[use] / 440)).astype(int) % 12
        return np.array([frames[:, use][:, which == k].sum(axis=1) for k in range(12)])

    midi = np.pad(midi, ((0, 0), (0, max(0, length - midi.shape[1]))))
    # Only the .ogg has the room, which fills the gaps in a sparse piece.
    walls = gm.room(np.random.default_rng(7))
    midi += 0.35 * np.array([gm.convolve(m, w)[: midi.shape[1]] for m, w in zip(midi, walls)])
    a, b = notes_heard(midi), notes_heard(decode(ogg))
    alike = np.corrcoef(a.ravel(), b.ravel())[0, 1]
    report(alike > 0.8, f"{path.name} against the .ogg, note by note: {alike:.2f} (want over 0.8)")


def check_score(track):
    """Notes a semitone apart that sound together for a beat or more."""
    score = track[0]
    intro, _, body, _ = score()
    for where, parts in (("intro", intro), ("body", body)):
        notes = [(p, *n) for p, ns in parts.items() if p not in UNPITCHED for n in ns]
        clashes = set()
        for p, at, note, _, hold in notes:
            if p in BACKING:
                continue
            for q, at2, note2, _, hold2 in notes:
                if q == p:
                    continue
                shared = min(at + min(hold, 4), at2 + hold2) - max(at, at2)
                # A minor second or ninth; a major seventh is part of the style.
                if shared >= 0.9 and (note2 - note in (1, 13) or note - note2 in (1, 13)):
                    clashes.add((int(at // gm.BEATS) + 1, at % gm.BEATS + 1, p, name(note), q, name(note2)))
        for bar, beat, p, a, q, b in sorted(clashes):
            report(False, f"{where} bar {bar} beat {beat:g}: {p} {a} against {q} {b}", "look")
        if not clashes:
            report(True, f"{where}: no long semitone clashes")
        for p, ns in parts.items():
            if p not in UNPITCHED | BACKING and ns:
                print(f"       {where} {p}: {name(min(n[1] for n in ns))} to {name(max(n[1] for n in ns))}")


def check_sound(track):
    """Does each instrument sound at the written pitch, and start on time?"""
    for part, (program, *_rest) in track[1].items():
        if part in UNPITCHED:
            continue
        cents, late = [], []
        intro, _, body, _ = track[0]()
        used = sorted({n[1] for n in intro.get(part, []) + body.get(part, [])})
        for note in used[:: max(1, len(used) // 5)]:
            x = gm.play(program, [(0, note, 84, 900)], gm.seconds(1.5))
            part_x = x[gm.seconds(0.15): gm.seconds(0.85)] * np.hanning(gm.seconds(0.7))
            spectrum = np.abs(np.fft.rfft(part_x, 1 << 18))
            freq = np.fft.rfftfreq(1 << 18, 1 / gm.RATE)
            want = 440 * 2 ** ((note - 69) / 12)
            # Each octave near the written note: where is the lowest strong peak?
            strong = spectrum > 0.08 * spectrum.max()
            best = None
            for k in (-12, 0, 12):
                f0 = want * 2 ** (k / 12)
                near = (freq > f0 * 0.96) & (freq < f0 * 1.04)
                if (strong & near).any():
                    best = k * 100 + 1200 * np.log2(freq[near][spectrum[near].argmax()] / f0)
                    break
            if best is None:
                report(False, f"{part} {name(note)}: no clear pitch", "look")
                continue
            cents.append(best)
            loud = np.sqrt(np.convolve(x ** 2, np.ones(441) / 441, "same"))
            late.append(np.argmax(loud > 0.5 * loud.max()) / gm.RATE * 1000)
        if cents:
            report(max(map(abs, cents)) < 25,
                   f"{part}: tuning {min(cents):+.0f} to {max(cents):+.0f} cents, "
                   f"half loud after {min(late):.0f}-{max(late):.0f} ms", "look")


def check_balance(stems, track_name, track):
    """How far the tune stands above the rest, also on a phone speaker."""
    stems = stems / track_name
    parts = {p: decode(stems / f"{p}.wav") for p in track[1] if (stems / f"{p}.wav").exists()}
    bar = gm.seconds(gm.BEATS * track[2] / 1000)
    lead = sum(parts[p] for p in parts if track[1][p][1] >= 0)
    rest = sum(parts[p] for p in parts if track[1][p][1] < 0)
    for label, cut in (("full range", 30), ("phone speaker (over 350 Hz)", 350)):
        a, b = highpass(lead, cut), highpass(rest, cut)
        margin = [db(a[:, i: i + bar]) - db(b[:, i: i + bar])
                  for i in range(0, a.shape[1] - bar + 1, bar)]
        sung = [m for m, i in zip(margin, range(0, a.shape[1], bar)) if db(a[:, i: i + bar]) > -45]
        report(np.median(sung) > 0,
               f"tune over backing, {label}: median {np.median(sung):+.1f} dB, lowest bar {min(sung):+.1f} dB", "look")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("track", choices=gm.TRACKS)
    parser.add_argument("--dir", type=Path, default=gm.OUT)
    parser.add_argument("--stems", type=Path)
    args = parser.parse_args()
    track = gm.TRACKS[args.track]
    check_file(args.dir / f"{args.track}.ogg", track)
    check_midi(args.dir / f"{args.track}.mid", args.dir / f"{args.track}.ogg", track)
    check_score(track)
    check_sound(track)
    if args.stems:
        check_balance(args.stems, args.track, track)
    sys.exit(1 if faults else 0)


if __name__ == "__main__":
    main()
