#!/usr/bin/env python3
"""Play the theme music from the scores below, through TiMidity++.

    ./tools/gen_music.py                # rewrite it in assets/music/
    ./tools/gen_music.py game           # only this track
    ./tools/gen_music.py --out DIR      # write somewhere else, to compare
    ./tools/gen_music.py --stems DIR    # keep each instrument as a .wav too

Each track is saved twice: <track>.ogg is what the game plays, and <track>.mid
is the score for a music editor or another synthesizer. Godot does not import
the .mid, so it is not in the APK. To change a track, change this script: both
files are written over.

Needs numpy, timidity, fluid-soundfont-gm and ffmpeg (with libvorbis). The
scores are ours; the instrument samples are FluidR3's (Frank Wen, MIT
licence: assets/sounds/LICENSE-FluidR3.txt), as in gen_midi_sounds.py.

How a track loops: it is an intro and a body, and the file ends OVERLAP bars
into the second time round. Godot jumps from there to the same place in the
first time round (`loop_offset` in the .import file, printed by this script).
By then the notes from before the body have died away in both, so the two
places sound the same and the jump cannot be heard.

A jingle plays once: it is an intro with no body (0 bars), and the file ends when
the last note has died away. Its .import file keeps Godot's loop=false.

Writing a part: bars are separated by "|", and a note is PITCH:BEATS, with
"r" for a rest. "C4+E4:2" is a chord.
"""

import argparse
import struct
import subprocess
import tempfile
import wave
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

from gen_midi_sounds import LO_BLOCK, SOUNDFONT, varlen
from gen_sounds import RATE, seconds

OUT = Path(__file__).resolve().parent.parent / "assets" / "music"
SOUNDS = OUT.parent / "sounds"

BEATS = 4       # in a bar
OVERLAP = 2     # bars, see above
RING = 2000     # ms for the last note of a jingle
DRUMS = 9       # the MIDI channel of the drum kit
BRUSH_KIT = 40  # program on that channel
BRUSH_TAP, CABASA = 38, 69

NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def pitch(name: str) -> int:
    """"C4" is 60; "Bb3" and "F#4" work too."""
    return (NAMES[name[0]] + name.count("#") - name[1:].count("b")
            + 12 * (int(name[-1]) + 1))


def line(text: str, velocity: int, legato: float = 0.96):
    """Read a part. Gives (beat, pitch, velocity, beats held)."""
    notes = []
    bars = [bar for bar in text.split("|") if bar.strip()]
    for index, bar in enumerate(bars):
        at = 0.0
        for word in bar.split():
            name, _, length = word.partition(":")
            length = float(length)
            if name != "r":
                # Lean on the first and third beats, as a player would.
                lean = {0.0: 6, 2.0: 3}.get(at, -4 if at % 1 else 0)
                for one in name.split("+"):
                    notes.append((index * BEATS + at, pitch(one), velocity + lean, length * legato))
            at += length
        assert at == BEATS, f"bar {index + 1} has {at} beats: {bar}"
    return notes, len(bars)


# --- 表題曲: "Welcome to the Shogi Club" --------------------------------------
#
# F major, 92 beats a minute, a little swing. The tune is nearly all on the
# five notes F G A C D (ヨナ抜き音階), so it sounds Japanese, over soft seventh
# chords, so it sounds like a warm club room after school. The title can be
# sung to its first two bars:
#
#     Wel-----come--- to the | Sho-  gi  Club----
#     A4      C5      D5 C5  | C5    A4  G4

# Each chord: bass note, then four guitar notes from low to high.
CHORDS = {
    "F":     ("F2", "F3 A3 C4 F4"),
    "Fmaj7": ("F2", "F3 A3 C4 E4"),
    "C/E":   ("E2", "E3 G3 C4 E4"),
    "Dm7":   ("D2", "D3 A3 C4 F4"),
    "Am7":   ("A1", "A3 C4 E4 G4"),
    "Bbmaj7": ("Bb1", "Bb2 F3 A3 D4"),
    "Gm7":   ("G1", "G3 Bb3 D4 F4"),
    "Csus":  ("C2", "C3 G3 Bb3 F4"),
    "C7":    ("C2", "C3 G3 Bb3 E4"),
    "Cm7":   ("C2", "C3 G3 Bb3 Eb4"),
    "F7":    ("F2", "F3 A3 C4 Eb4"),
    "C/Bb":  ("Bb1", "G3 C4 E4 G4"),
    "G/D":   ("D2", "G3 B3 D4 G4"),
}

INTRO = "Bbmaj7 | Am7 | Gm7 | Csus"
# A, A', B, A'', and four bars that lead back to A.
BODY = """
    Fmaj7 | C/E | Dm7 | Am7 | Bbmaj7 | Am7 | Gm7 | Csus C7 |
    Fmaj7 | C/E | Dm7 | Am7 | Bbmaj7 | C7 | F | F |
    Bbmaj7 | C7 | Am7 | Dm7 | Gm7 | Am7 | Bbmaj7 | Csus C7 |
    F | C/E | Dm7 | Cm7 F7 | Bbmaj7 | Am7 Dm7 | Gm7 C7 | F |
    Bbmaj7 | Am7 | Gm7 | Csus C7
"""

REST4 = "r:4 | r:4 | r:4 | r:4 |"
REST8 = REST4 * 2

TUNE_A = """
    A4:1.5 C5:1.5 D5:.5 C5:.5 | C5:1 A4:1 G4:2 |
    A4:1.5 C5:1.5 D5:.5 F5:.5 | E5:1.5 D5:.5 C5:2 |
    D5:1.5 F5:1.5 E5:.5 D5:.5 | C5:1.5 D5:.5 A4:2 |
    Bb4:1 A4:.5 G4:.5 Bb4:1 D5:1 | C5:3 r:1 |
"""
TUNE_A2 = """
    A4:1.5 C5:1.5 D5:.5 C5:.5 | C5:1 A4:1 G4:2 |
    A4:1.5 C5:1.5 D5:.5 F5:.5 | E5:1 F5:.5 E5:.5 C5:2 |
    D5:1.5 F5:1.5 G5:.5 F5:.5 | E5:1 D5:.5 C5:.5 D5:1 G4:1 |
    A4:1.5 G4:.5 F4:2 | r:4 |
"""
TUNE_B = """
    F5:1.5 D5:.5 F5:1 G5:1 | E5:2.5 D5:.5 C5:1 |
    E5:1.5 C5:.5 E5:1 G5:1 | F5:1 E5:.5 D5:.5 D5:2 |
    D5:1.5 Bb4:.5 D5:1 F5:1 | E5:2.5 D5:.5 C5:1 |
    D5:1 F5:1 A5:1 G5:1 | G5:2 E5:1 C5:1 |
"""
TUNE_A3 = """
    A4:1.5 C5:1.5 D5:.5 C5:.5 | C5:1 A4:1 G4:2 |
    A4:1.5 C5:1.5 D5:.5 F5:.5 | Eb5:1.5 D5:.5 C5:2 |
    D5:1.5 F5:1.5 G5:.5 F5:.5 | E5:1.5 C5:.5 D5:1 A4:1 |
    Bb4:1 D5:1 C5:.5 D5:.5 E5:1 | F5:3 r:1 |
"""
# The clarinet under the flute the last time.
SECOND_A3 = """
    F4:1.5 A4:1.5 Bb4:.5 A4:.5 | G4:1 E4:1 E4:2 |
    F4:1.5 A4:2.5 | G4:2 A4:2 |
    F4:1.5 A4:1.5 Bb4:.5 A4:.5 | G4:1.5 E4:.5 F4:2 |
    G4:1 Bb4:1 G4:1 Bb4:1 | A4:3 r:1 |
"""
# The koto opens the door, and answers the tune wherever it holds a note.
KOTO_INTRO = """
    D5:.5 F5:.5 A5:1 F5:.5 D5:.5 C5:1 | C5:.5 E5:.5 G5:1 E5:.5 C5:.5 A4:1 |
    Bb4:.5 D5:.5 F5:1 D5:.5 Bb4:.5 G4:1 | C5:.5 D5:.5 F5:.5 G5:.5 C6:2 |
"""
KOTO_A = """
    r:4 | r:2.5 G5:.5 C6:.5 G5:.5 | r:4 | r:2.5 E5:.5 A5:.5 G5:.5 |
    r:4 | r:2.5 E5:.5 G5:.5 A5:.5 | r:4 | r:1.5 F5:.5 G5:.5 C6:.5 G5:.5 E5:.5 |
"""
KOTO_A2 = """
    r:4 | r:2.5 G5:.5 C6:.5 G5:.5 | r:4 | r:2.5 E5:.5 A5:.5 G5:.5 |
    r:4 | r:4 | r:2.5 C5:.5 F5:.5 G5:.5 | A5:.5 C6:.5 A5:.5 G5:.5 F5:2 |
"""
KOTO_A3 = """
    r:4 | r:2.5 G5:.5 C6:.5 G5:.5 | r:4 | r:2.5 C5:.5 F5:.5 A5:.5 |
    r:4 | r:4 | r:4 | r:1 A5:.5 C6:.5 D6:.5 C6:.5 A5:1 |
"""
# The music box sings along an octave above, on the strong notes only.
BOX_A2 = """
    A5:1.5 C6:2.5 | C6:2 G5:2 | A5:1.5 C6:2.5 | E6:2 C6:2 |
    D6:1.5 F6:2.5 | E6:2 D6:2 | A5:2 F5:2 | r:4 |
"""
BOX_A3 = """
    A5:1.5 C6:2.5 | C6:2 G5:2 | A5:1.5 C6:2.5 | Eb6:2 C6:2 |
    D6:1.5 F6:2.5 | E6:2 D6:2 | Bb5:2 C6:2 | F6:4 |
"""
BOX_LINK = """
    D6:.5 F6:.5 A6:1 F6:.5 D6:.5 C6:1 | C6:.5 E6:.5 G6:1 E6:.5 C6:.5 A5:1 |
    Bb5:.5 D6:.5 F6:1 D6:.5 Bb5:.5 G5:1 | C6:1 D6:1 E6:1 G6:1 |
"""


def harmony(chords: str):
    """Guitar, electric piano, strings and bass from the chord names."""
    parts = {"guitar": [], "epiano": [], "strings": [], "bass": []}
    bars = [bar.split() for bar in chords.split("|")]
    roots = [pitch(CHORDS[bar[0]][0]) for bar in bars]
    for index, bar in enumerate(bars):
        beats = BEATS / len(bar)
        for half, name in enumerate(bar):
            at = index * BEATS + half * beats
            low, notes = CHORDS[name]
            root, notes = pitch(low), [pitch(n) for n in notes.split()]
            # Fingers 1 to 4, rolling up and back.
            fingers = [0, 1, 2, 3, 1, 2, 3, 2] if beats == 4 else [0, 1, 2, 3]
            for step, finger in enumerate(fingers):
                parts["guitar"].append((at + step / 2, notes[finger],
                                        (74, 56, 62, 60)[step % 4], min(2, beats - step / 2)))
            for note in notes[1:]:
                parts["epiano"].append((at, note, 58, beats * 0.95))
                parts["strings"].append((at, note + 12 * (note < 57), 60, beats))
            if beats == 4:
                parts["bass"] += [(at, root, 84, 1.4), (at + 1.5, root, 62, 0.45),
                                  (at + 2, root + 7, 72, 1.4)]
                # Step into the next bar from a tone above or below.
                following = roots[index + 1] if index + 1 < len(roots) else root
                if following != root:
                    near = following + (2 if following < root else -2)
                    parts["bass"].append((at + 3.5, near, 60, 0.45))
            else:
                parts["bass"] += [(at, root, 82, 1.4), (at + 1.5, root, 60, 0.45)]
    return parts, len(bars)


def title_theme():
    """{part: notes} for the intro and for the body, and their bars."""
    intro, intro_bars = harmony(INTRO)
    body, body_bars = harmony(BODY)

    def part(name, text, velocity, legato=0.96):
        notes, bars = line(text, velocity, legato)
        assert bars == body_bars, f"{name} has {bars} bars, not {body_bars}"
        body[name] = body.get(name, []) + notes

    def within(notes, *spans):
        return [n for n in notes if any(a * BEATS <= n[0] < b * BEATS for a, b in spans)]

    part("flute", TUNE_A + TUNE_A2 + REST8 + TUNE_A3 + REST4, 84)
    part("clarinet", REST8 + REST8 + TUNE_B + REST8 + REST4, 86)
    part("clarinet2", REST8 + REST8 + REST8 + SECOND_A3 + REST4, 74)
    part("koto", KOTO_A + KOTO_A2 + REST8 + KOTO_A3 + REST4, 76, 1.8)
    part("box", REST8 + BOX_A2 + REST8 + BOX_A3 + BOX_LINK, 70, 1.0)
    intro["koto"] = line(KOTO_INTRO, 84, 1.8)[0]

    # The electric piano carries A; strings join for B and the last A.
    body["strings"] = within(body["strings"], (16, 32))
    del intro["strings"]
    # The intro opens with the koto and guitar alone.
    intro["bass"] = within(intro["bass"], (2, 4))
    intro["epiano"] = within(intro["epiano"], (2, 4))

    body["shaker"], body["brush"] = [], []
    for beat in range(body_bars * BEATS):
        if 8 * BEATS <= beat < 32 * BEATS:
            body["shaker"] += [(beat, CABASA, 54, 0.2), (beat + 0.5, CABASA, 40, 0.2)]
        if beat % 2 and beat < 32 * BEATS:
            body["brush"].append((beat, BRUSH_TAP, 58, 0.5))

    # パチッ、パチッ: our own piece sound, where a phrase ends.
    intro["piece"] = [(15, 0, 84, 0), (15.5, 0, 110, 0)]
    body["piece"] = [(bar * BEATS + beat, 0, velocity, 0)
                     for bar in (7, 15, 23, 31, 35)
                     for beat, velocity in ((3, 84), (3.5, 110))]
    return intro, intro_bars, body, body_bars


# part: (program, level in dB against the tune, pan from -1 to 1, room)
TITLE_MIX = {
    "flute":     (73,  0.0,  0.00, 0.34),
    "clarinet":  (71,  0.0,  0.00, 0.34),
    "clarinet2": (71, -7.0,  0.25, 0.34),
    "koto":      (107, -5.0, 0.35, 0.34),
    "box":       (10, -11.0, -0.35, 0.45),
    "guitar":    (24, -6.0, -0.30, 0.25),
    "epiano":    (4, -11.0,  0.20, 0.30),
    "strings":   (49, -13.0, 0.00, 0.45),
    "bass":      (32, -7.0,  0.00, 0.10),
    "brush":     (None, -17.0, 0.10, 0.25),
    "shaker":    (None, -20.0, -0.20, 0.25),
    "piece":     ("piece", -7.0, 0.15, 0.40),
}

# --- 設定: "Prepare Myself" ---------------------------------------------------
#
# A quiet moment before the game. The same notes as the title theme, but at
# home on B flat instead of F, where the E is a raised fourth (Lydian) and
# sounds curious. 67 beats a minute, no swing, no drums, and F major is never
# reached: the game has not begun. The hook is its name, a breath and a step
# up, twice:
#
#     (r) pre- pare--- my- | self-------
#         D5   F5      E5  | G5

SETTINGS_INTRO = "Bbmaj7 | C/Bb"
# A: the hook three times, with a breath out between. B: a look inward. A',
# which climbs higher.
SETTINGS_BODY = """
    Bbmaj7 | C/Bb | Am7 | Dm7 | Gm7 | Am7 | Bbmaj7 | Csus |
    Dm7 | G/D | Dm7 | G/D | Bbmaj7 | Am7 | Gm7 | Csus |
    Bbmaj7 | C/Bb | Am7 | Dm7 | Gm7 | Am7 | Bbmaj7 | Csus
"""
# The kalimba has the hook; in B it only puts in a few high notes.
PREPARE = """
    r:1.5 D5:.5 F5:1.5 E5:.5 | G5:3 r:1 |
    r:1.5 C5:.5 E5:1.5 D5:.5 | F5:3 r:1 |
    D5:1.5 C5:.5 Bb4:1 A4:1 | C5:3 r:1 |
    r:1.5 D5:.5 F5:1.5 A5:.5 | G5:3 r:1 |

    r:4 | r:2.5 D5:.5 G5:.5 B5:.5 | r:4 | r:2.5 G5:.5 B5:.5 A5:.5 |
    r:4 | r:4 | r:4 | r:2.5 C5:.5 F5:.5 G5:.5 |

    r:1.5 D5:.5 F5:1.5 E5:.5 | G5:3 r:1 |
    r:1.5 C5:.5 E5:1.5 D5:.5 | A5:3 r:1 |
    D5:1.5 C5:.5 Bb4:1 A4:1 | C5:1 E5:2 r:1 |
    r:1.5 F5:.5 A5:1.5 C6:.5 | D6:3 r:1 |
"""
# The clarinet, low, over the B natural of the G chord (Dorian).
INWARD = """
    D4:1.5 E4:.5 F4:1 A4:1 | B4:3 r:1 |
    F4:1.5 G4:.5 A4:1 C5:1 | B4:3 r:1 |
    D5:1.5 C5:.5 A4:1 F4:1 | G4:1 A4:1 C5:2 |
    Bb4:1.5 A4:.5 G4:1 F4:1 | G4:3 r:1 |
"""
# The koto repeats "my-self" from further away.
ECHO = """
    r:4 | r:2.5 E5:.5 G5:1 | r:4 | r:2.5 D5:.5 F5:1 |
    r:4 | r:2.5 A4:.5 C5:1 | r:4 | r:2.5 C5:.5 G5:1 |
"""
ECHO_2 = """
    r:4 | r:2.5 E5:.5 G5:1 | r:4 | r:2.5 D5:.5 A5:1 |
    r:4 | r:2.5 C5:.5 E5:1 | r:4 | r:2.5 C5:.5 D5:1 |
"""


def slow_backing(chords, plucks, held):
    """A few plucked notes, held chords and one bass note in every bar.

    plucks: (beat, which note of the chord, velocity) for the guitar.
    held: {part: (velocity, beats)}.
    """
    parts = {"guitar": [], "bass": [], **{part: [] for part in held}}
    bars = [bar.strip() for bar in chords.split("|")]
    for index, name in enumerate(bars):
        at = index * BEATS
        low, notes = CHORDS[name]
        notes = [pitch(n) for n in notes.split()]
        for beat, finger, velocity in plucks:
            parts["guitar"].append((at + beat, notes[finger], velocity, min(2, BEATS - beat)))
        for part, (velocity, beats) in held.items():
            parts[part] += [(at, note, velocity, beats) for note in notes[1:]]
        parts["bass"].append((at, pitch(low), 70, 3))
    return parts, len(bars)


def settings_theme():
    """{part: notes} for the intro and for the body, and their bars."""
    # Two notes in the breath before the tune comes in, and two under it.
    plucks = (0, 0, 70), (0.5, 1, 56), (2, 3, 60), (3, 2, 52)
    held = {"epiano": (54, BEATS * 0.95), "pad": (56, BEATS)}
    intro, intro_bars = slow_backing(SETTINGS_INTRO, plucks, held)
    body, body_bars = slow_backing(SETTINGS_BODY, plucks, held)
    del intro["pad"], intro["bass"]
    body["pad"] = [n for n in body["pad"] if n[0] >= 8 * BEATS]  # from B on
    for name, text, velocity, legato in (
            ("kalimba", PREPARE, 78, 1.2),
            ("clarinet", REST8 + INWARD + REST8, 72, 0.98),
            ("koto", ECHO + REST8 + ECHO_2, 62, 1.8)):
        body[name], bars = line(text, velocity, legato)
        assert bars == body_bars, f"{name} has {bars} bars, not {body_bars}"
    # One パチッ where a section ends, as in the title theme.
    body["piece"] = [(bar * BEATS + 3.5, 0, 90, 0) for bar in (7, 15, 23)]
    return intro, intro_bars, body, body_bars


SETTINGS_MIX = {
    "kalimba":  (108, 0.0,  0.00, 0.42),
    "clarinet": (71, 0.0,   0.00, 0.42),
    "koto":     (107, -9.0, 0.40, 0.55),
    "guitar":   (24, -6.0, -0.30, 0.30),
    "epiano":   (4, -9.0,   0.20, 0.35),
    "pad":      (89, -14.0, 0.00, 0.45),
    "bass":     (32, -8.0,  0.00, 0.10),
    "piece":    ("piece", -9.0, 0.20, 0.50),
}

# --- 対局: "Let's Play the Game" ------------------------------------------------
#
# For thinking over, so it asks for nothing: one beat a second, few notes, and
# silence between them (間). Written the old way, with no chords: a shakuhachi
# and a koto over an open drone on D. The body is over two minutes, because a
# game is long. The hook:
#
#     Let's-- play- the | game----
#     A4      Bb4   A4  | G4
#
# The scale is 平調子, D Eb G A Bb, the koto tuning of 六段. The second eight
# bars turn to 律, D E G A B, the scale of court music, for some light.
#
# The koto also plays when a piece promotes and at 詰み, high, loud and with a
# knock of wood. Here it stays soft, and never rises from D5 to A5 as the
# promotion does. No パチッ, shamisen or claves: those mean a move or 王手.

DRONES = {"D": "D3 D4", "G": "G3 D4 G4", "Eb": "Eb3 Bb3", "A": "A3 D4",
          "A律": "A3 E4", "F": "F3 C4", "C": "C3 G3"}


def drone(text: str):
    """The notes of a drone part, one name from DRONES in each bar, and its bars."""
    bars = [bar.strip() for bar in text.split("|")]
    return [(index * BEATS, pitch(note), 54, BEATS)
            for index, name in enumerate(bars) for note in DRONES[name].split()], len(bars)


GAME_INTRO = "D | D"
GAME_BODY = """
    D | D | G | D | Eb | G | A | D |
    G | D | G | A律 | G | D | A律 | D |
    D | D | G | D | Eb | G | A | D |
    D | D | Eb | D | G | A | Eb | A
"""
GAME_SHAKUHACHI = """
    A4:2 Bb4:1.5 A4:.5 | G4:3 r:1 | G4:2 A4:1.5 Eb4:.5 | D4:3 r:1 |
    Bb4:2 D5:1.5 Bb4:.5 | A4:3 r:1 | A4:2 G4:1.5 Eb4:.5 | D4:3 r:1 |
""" + REST8 + """
    A4:2 Bb4:1.5 A4:.5 | G4:3 r:1 | G4:2 A4:1.5 Eb4:.5 | D4:3 r:1 |
    Bb4:2 D5:1.5 Eb5:.5 | D5:3 r:1 | A4:2 G4:1.5 Eb4:.5 | D4:3 r:1 |

    r:4 | r:4 | r:2 G4:2 | A4:3 r:1 |
    r:4 | r:4 | r:2 Bb4:2 | A4:3 r:1 |
"""
# Under the shakuhachi: a low string, and an answer where it breathes.
GAME_KOTO_LOW = """
    D3+A3:1 D4:3 | D3:2.5 A4:.5 G4:1 | G3:1 D4:3 | D3:2.5 G4:.5 A4:1 |
    Eb3:1 Bb3:3 | G3:2.5 D4:.5 G4:1 | A3:1 D4:3 | D3:2.5 A3:.5 D4:1 |
""" + REST8 + """
    D3+A3:1 D4:3 | D3:2.5 A4:.5 G4:1 | G3:1 D4:3 | D3:2.5 G4:.5 A4:1 |
    Eb3:1 Bb3:3 | G3:2.5 D4:.5 G4:1 | A3:1 D4:3 | D3:2.5 A3:.5 D4:1 |

    D3:4 | r:2 A4:2 | Eb3:1 Bb3:3 | D3:2 D4:2 |
    G3:4 | A3:2 D4:2 | Eb3:1 G4:3 | A3:2.5 G4:.5 A4:1 |
"""
# The koto alone, in 律.
GAME_KOTO = REST8 + """
    G3+D5:1.5 B4:.5 A4:2 | D3+A4:1 G4:.5 E4:.5 D4:2 |
    G3+B4:1.5 A4:.5 G4:2 | A3+E4:2 A4:2 |
    G3+D5:1.5 E5:.5 D5:1 B4:1 | D3+A4:2 r:2 |
    A3+G4:1 A4:1 E4:2 | D3+D4:3 r:1 |
""" + REST8 + REST8


def game_theme():
    """{part: notes} for the intro and for the body, and their bars."""
    intro, body = {}, {}
    intro["pad"], intro_bars = drone(GAME_INTRO)
    body["pad"], body_bars = drone(GAME_BODY)
    intro["koto low"] = line("D3+A3:1 D4:3 | r:2 A4:2", 50, 1.8)[0]
    for name, text, velocity, legato in (("shakuhachi", GAME_SHAKUHACHI, 52, 1.0),
                                         ("koto low", GAME_KOTO_LOW, 50, 1.8),
                                         ("koto", GAME_KOTO, 52, 1.8)):
        body[name], bars = line(text, velocity, legato)
        assert bars == body_bars, f"{name} has {bars} bars, not {body_bars}"
    return intro, intro_bars, body, body_bars


GAME_MIX = {
    "shakuhachi": (77, 0.0,  0.00, 0.60),
    "koto":     (107, 0.0,   0.15, 0.60),
    "koto low": (107, -5.0,  0.25, 0.60),
    "pad":      (89, -9.0,   0.00, 0.45),
}

# --- 詰将棋: "Searching for an Answer" -------------------------------------------
#
# For thinking over as well, and under the same rules as the game theme, since
# nearly every move here is a 王手. This time the koto has the tune, and it
# looks for something. The hook is a question:
#
#     Search- ing for an  an- | swer
#     D4      Eb4 G4  A4  G4  | A4
#
# Each try stops on another note that is not home. Only the end of the third
# eight bars comes down to D: the answer. Then the next problem begins. The
# scale is 陰旋法, which climbs D Eb G A C and comes down through Bb; the
# second eight bars, with F instead of Eb, are 民謡音階 (D F G A C).

TSUME_INTRO = "D | D"
TSUME_BODY = """
    D | D | D | G | G | Eb | Eb | A |
    D | G | G | D | F | F | D | C |
    D | D | D | D | G | D | Eb | D |
    D | D | G | G | Eb | Eb | A | A
"""
TSUME_KOTO = """
    D4:1.5 Eb4:.5 G4:.5 A4:.5 G4:1 | A4:3 r:1 |
    D4:1.5 Eb4:.5 G4:.5 A4:.5 C5:1 | G4:3 r:1 |
    G4:1.5 A4:.5 C5:.5 Bb4:.5 A4:1 | Eb4:3 r:1 |
    Eb4:1.5 G4:.5 A4:.5 G4:.5 Eb4:1 | G4:1 A4:2 r:1 |
""" + REST8 + """
    D4:1.5 Eb4:.5 G4:.5 A4:.5 G4:1 | A4:3 r:1 |
    D4:1.5 Eb4:.5 G4:.5 A4:.5 C5:1 | A4:1 C5:2 r:1 |
    G4:1.5 A4:.5 C5:.5 D5:.5 C5:1 | A4:3 r:1 |
    Eb4:1.5 G4:.5 A4:.5 G4:.5 Eb4:1 | D4:3 r:1 |

    r:4 | r:2 A4:2 | r:4 | r:1 G4:1 A4:2 |
    r:4 | r:2 Eb4:.5 G4:1.5 | r:4 | r:1 G4:1 A4:1 C5:1 |
"""
# The shakuhachi repeats the question from far away, wonders about it alone in
# the second eight bars, and agrees with the answer.
TSUME_FAR = """
    r:4 | r:2 G4:.5 A4:1.5 | r:4 | r:2 A4:.5 G4:1.5 |
    r:4 | r:2 G4:2 | r:4 | r:4 |
""" + REST8 + """
    r:4 | r:2 G4:.5 A4:1.5 | r:4 | r:4 |
    r:4 | r:2 G4:.5 A4:1.5 | r:4 | r:2 D4:2 |
    r:4 | r:4 | r:4 | r:4 | r:1 Bb4:1.5 A4:.5 G4:1 | r:4 | r:4 | r:4 |
"""
TSUME_SHAKUHACHI = REST8 + """
    r:1 A4:1 C5:1.5 A4:.5 | G4:3 r:1 | r:1 G4:1 A4:1.5 G4:.5 | F4:3 r:1 |
    r:1 F4:1 G4:1.5 A4:.5 | C5:3 r:1 | r:1 A4:1 G4:1.5 F4:.5 | G4:3 r:1 |
""" + REST8 + REST8
TSUME_KOTO_LOW = """
    D3:4 | r:4 | D3:4 | G3:4 | G3:4 | Eb3:4 | Eb3:4 | A3:4 |
    D3:2 A3:2 | G3:2.5 D4:.5 G4:1 | G3:2 D4:2 | D3:2.5 A3:.5 D4:1 |
    F3:2 C4:2 | F3:2.5 C4:.5 F4:1 | D3:2 A3:2 | C3:2.5 G3:.5 C4:1 |
    D3:4 | r:4 | D3:4 | r:4 | G3:4 | D3:4 | Eb3:4 | D3+A3:4 |
    D3:4 | r:4 | G3:4 | r:4 | Eb3:4 | r:4 | A3:4 | r:4 |
"""


def tsume_theme():
    """{part: notes} for the intro and for the body, and their bars."""
    intro, body = {}, {}
    intro["pad"], intro_bars = drone(TSUME_INTRO)
    body["pad"], body_bars = drone(TSUME_BODY)
    intro["koto low"] = line("D3+A3:4 | r:2 D4:2", 50, 1.8)[0]
    for name, text, velocity, legato in (("koto", TSUME_KOTO, 52, 1.8),
                                         ("shakuhachi", TSUME_SHAKUHACHI, 50, 1.0),
                                         ("far", TSUME_FAR, 46, 1.0),
                                         ("koto low", TSUME_KOTO_LOW, 50, 1.8)):
        body[name], bars = line(text, velocity, legato)
        assert bars == body_bars, f"{name} has {bars} bars, not {body_bars}"
    return intro, intro_bars, body, body_bars


TSUME_MIX = {
    "koto":     (107, 0.0,   0.10, 0.65),
    "shakuhachi": (77, 0.0, -0.10, 0.60),
    "far":      (77, -6.0,  -0.45, 0.95),
    "koto low": (107, -4.0,  0.20, 0.60),
    "pad":      (89, -8.0,   0.00, 0.45),
}

# --- 棋譜検討: "Looking Back" -----------------------------------------------------
#
# The title theme played backwards: each pair of bars of TUNE_A from its last
# note to its first, rhythm and chords too. Even and soft all the way, 70 beats
# a minute. The hook:
#
#     Look----- ing  back--- | ...
#     G4        A4   C5      | C5 D5 C5 A4
#
# Then it remembers the game: the second eight bars have the hook of the game
# theme, and in the last eight a music box finds the title theme the right way
# round.

REVIEW_INTRO = "Bbmaj7 | Gm7"
REVIEW_BODY = """
    C/E | Fmaj7 | Am7 | Dm7 | Am7 | Bbmaj7 | Csus | Gm7 |
    Gm7 | Csus | Am7 | Dm7 | Gm7 | Am7 | Bbmaj7 | Gm7 |
    C/E | Fmaj7 | Am7 | Dm7 | Am7 | Bbmaj7 | Csus | Gm7 |
    Dm7 | Am7 | Fmaj7 | C/E | Dm7 | Am7 | Bbmaj7 | Gm7
"""
BACKWARDS = """
    G4:2 A4:1 C5:1 | C5:.5 D5:.5 C5:1.5 A4:1.5 |
    C5:2 D5:.5 E5:1.5 | F5:.5 D5:.5 C5:1.5 A4:1.5 |
    A4:2 D5:.5 C5:1.5 | D5:.5 E5:.5 F5:1.5 D5:1.5 |
    r:1 C5:3 | D5:1 Bb4:1 G4:.5 A4:.5 Bb4:1 |
"""
REVIEW_CLARINET = BACKWARDS + REST8 + BACKWARDS + REST8
# The electric piano: the game theme, with E for its Eb. Later, single notes.
REVIEW_KEYS = REST8 + """
    A4:2 Bb4:1.5 A4:.5 | G4:3 r:1 | G4:2 A4:1.5 E4:.5 | D4:3 r:1 |
    Bb4:2 D5:1.5 Bb4:.5 | A4:3 r:1 | A4:2 G4:1.5 F4:.5 | G4:3 r:1 |
""" + REST8 + """
    r:2 A4:2 | G4:3 r:1 | r:4 | r:4 |
    r:2 D5:2 | C5:3 r:1 | r:2 A4:2 | G4:3 r:1 |
"""
# The music box: a few notes above the clarinet, then the title theme.
REVIEW_BOX = REST8 + REST8 + """
    r:4 | r:2.5 A5:1.5 | r:4 | r:2.5 A5:1.5 |
    r:4 | r:2.5 D6:1.5 | r:4 | r:4 |

    r:4 | r:4 | A5:1.5 C6:1.5 D6:.5 C6:.5 | C6:1 A5:1 G5:2 |
    r:4 | r:4 | r:4 | r:4 |
"""


def review_theme():
    """{part: notes} for the intro and for the body, and their bars."""
    plucks = (0, 0, 62), (1, 2, 50), (2, 3, 54), (3, 1, 48)
    held = {"pad": (54, BEATS)}
    intro, intro_bars = slow_backing(REVIEW_INTRO, plucks, held)
    body, body_bars = slow_backing(REVIEW_BODY, plucks, held)
    for name, text, velocity, legato in (("clarinet", REVIEW_CLARINET, 64, 0.98),
                                         ("keys", REVIEW_KEYS, 50, 1.0),
                                         ("box", REVIEW_BOX, 56, 1.0)):
        body[name], bars = line(text, velocity, legato)
        assert bars == body_bars, f"{name} has {bars} bars, not {body_bars}"
    return intro, intro_bars, body, body_bars


REVIEW_MIX = {
    "clarinet": (71, 0.0,   0.00, 0.50),
    "keys":     (4, 0.0,    0.10, 0.50),
    "box":      (10, -7.0, -0.35, 0.70),
    "guitar":   (24, -6.0, -0.25, 0.40),
    "pad":      (89, -9.0,  0.00, 0.45),
    "bass":     (32, -8.0,  0.00, 0.10),
}

# --- クレジット: "Hello, and Thank You!" -------------------------------------------
#
# Only a piano and a violin, F major, 120 beats a minute with a little bounce.
# The hook, a wave and a bow:
#
#     Hel- lo----  and  Thank | you
#     C5   F5      F5   A5    | G5
#
# It is a curtain call: in the fourth eight bars the other themes come back one
# by one, all in major now: settings, title, 詰将棋, game.

CREDITS_INTRO = "F | Gm7 | Am7 | C7"
CREDITS_BODY = """
    F | C/E | Dm7 | Am7 | Bbmaj7 | Am7 | Gm7 | C7 |
    F | C/E | Dm7 | Am7 | Bbmaj7 | C7 | F | F7 |
    Bbmaj7 | C7 | Am7 | Dm7 | Gm7 | C7 | Fmaj7 | F7 |
    Bbmaj7 | C7 | Fmaj7 | C/E | Dm7 | Am7 | Gm7 | C7 |
    F | C/E | Dm7 | Cm7 F7 | Bbmaj7 | C7 | F | C7
"""
HELLO = """
    C5:.5 F5:1.5 r:.5 F5:.5 A5:1 | G5:2 r:2 |
    D5:.5 F5:1.5 r:.5 G5:.5 A5:1 | C6:2 r:2 |
"""
CREDITS_VIOLIN = HELLO + """
    D6:1 C6:.5 A5:.5 C6:1 A5:1 | G5:1 A5:.5 G5:.5 E5:2 |
    F5:1 G5:.5 A5:.5 G5:1 D5:1 | E5:.5 F5:.5 G5:1 r:2 |
""" + REST8 + """
    D5:3 F5:1 | E5:3 G5:1 | A5:2 G5:1 E5:1 | F5:3 r:1 |
    Bb5:2 A5:1 G5:1 | G5:1 A5:.5 G5:.5 E5:2 | F5:1 A5:1 C6:2 | A5:1 G5:1 F5:1 Eb5:1 |

    r:4 | r:4 | A5:1.5 C6:1.5 D6:.5 C6:.5 | C6:1 A5:1 G5:2 |
    r:4 | r:4 | A5:2 Bb5:1.5 A5:.5 | G5:3 r:1 |
""" + HELLO + """
    D6:1 C6:.5 A5:.5 C6:1 D6:1 | C6:1 Bb5:.5 A5:.5 G5:1 E5:1 |
    F5:.5 A5:.5 C6:3 | r:4 |
"""
# The violin stands back while the piano has the tune.
CREDITS_VIOLIN_LOW = REST8 + """
    A4:4 | G4:4 | A4:4 | C5:4 | D5:4 | C5:2 Bb4:2 | A4:3 r:1 | r:4 |
""" + REST8 + REST8 + REST8
# The right hand answers the violin, and leads in the second eight bars.
CREDITS_RIGHT = """
    r:4 | r:2 E5:.5 G5:.5 C6:1 | r:4 | r:2 C6:.5 A5:.5 E5:1 |
    r:4 | r:4 | r:4 | r:2 C5:.5 D5:.5 E5:.5 G5:.5 |
""" + HELLO + """
    D6:1 C6:.5 A5:.5 F5:1 G5:1 | A5:1 G5:.5 F5:.5 G5:1 E5:1 |
    F5:3 r:1 | F5:.5 A5:.5 C6:.5 A5:.5 F5:1 r:1 |
""" + REST8 + """
    r:1.5 D5:.5 F5:1.5 E5:.5 | G5:3 r:1 | r:4 | r:4 |
    D5:1.5 E5:.5 G5:.5 A5:.5 G5:1 | A5:3 r:1 | r:4 | r:4 |

    r:4 | r:2 E5:.5 G5:.5 C6:1 | r:4 | r:4 |
    r:4 | r:4 | r:4 | r:1 C5:.5 D5:.5 E5:.5 G5:.5 C6:1 |
"""
CREDITS_RIGHT_INTRO = """
    C5:.5 F5:1.5 r:2 | D5:.5 G5:1.5 r:2 | E5:.5 A5:1.5 r:2 |
    C6:.5 A5:.5 G5:.5 E5:.5 D5:.5 E5:.5 G5:1 |
"""

# FluidR3's piano is not even: some samples are up to 7 dB softer than the next
# ones. (highest note of the range, dB to add with the finger.)
PIANO_TOUCH = [(62, -1), (66, 5), (70, -1.5), (76, 3), (84, 4), (127, 0)]


def even_touch(notes):
    def touch(note):
        return 10 ** (next(db for top, db in PIANO_TOUCH if note <= top) / 33)
    return [(at, note, velocity * touch(note), hold) for at, note, velocity, hold in notes]


def piano_left(chords, flowing):
    """Bass and chord in turn, or broken chords in the bars in `flowing`."""
    notes = []
    bars = [bar.split() for bar in chords.split("|")]
    for index, bar in enumerate(bars):
        at = index * BEATS
        if index in flowing:
            low, voices = CHORDS[bar[0]]
            voices = [pitch(n) for n in voices.split()]
            notes.append((at, pitch(low), 62, 3.5))
            notes += [(at + step / 2, voices[finger], (54, 42, 48, 46)[step % 4], 1)
                      for step, finger in enumerate((0, 1, 2, 3, 1, 2, 3, 2)) if step]
            continue
        for half in (0, 1):
            name = bar[half * len(bar) // 2]
            low, voices = CHORDS[name]
            bass = pitch(low)
            if half and len(bar) == 1:
                bass += 8 if "/" in name else 7  # the other leg
            notes.append((at + 2 * half, bass, 66 - 6 * half, 0.9))
            notes += [(at + 2 * half + 1, pitch(n), 50, 0.45) for n in voices.split()[1:]]
    return notes, len(bars)


def credits_theme():
    """{part: notes} for the intro and for the body, and their bars."""
    intro, body = {}, {}
    left, intro_bars = piano_left(CREDITS_INTRO, ())
    intro["piano left"] = even_touch(left)
    intro["piano right"] = even_touch(line(CREDITS_RIGHT_INTRO, 70)[0])
    left, body_bars = piano_left(CREDITS_BODY, range(16, 32))
    body["piano left"] = even_touch(left)
    for name, text, velocity in (("violin", CREDITS_VIOLIN, 82),
                                 ("violin low", CREDITS_VIOLIN_LOW, 64),
                                 ("piano right", CREDITS_RIGHT, 72)):
        body[name], bars = line(text, velocity)
        assert bars == body_bars, f"{name} has {bars} bars, not {body_bars}"
    # The piano plays softly along with the violin, which needs a moment to
    # speak. For the same reason the violin starts a tenth of a beat early.
    body["piano right"] = even_touch(
        body["piano right"] + [(at, note, 46, hold) for at, note, _, hold in body["violin"]])
    for name in ("violin", "violin low"):
        body[name] = [(at - 0.1, note, velocity, hold + 0.1)
                      for at, note, velocity, hold in body[name]]
    return intro, intro_bars, body, body_bars


CREDITS_MIX = {
    "violin":      (40, 0.0,   0.15, 0.50),
    "piano right": (0, 0.0,   -0.10, 0.35),
    "violin low":  (40, -8.0,  0.25, 0.55),
    "piano left":  (0, -5.0,  -0.20, 0.35),
}

# --- 対局終了: a jingle, "The Game Is Over" --------------------------------------
#
# Played once, for every result, so it is cheerful but does not cheer. Back to
# F major and the flute of the title theme. The first beat is empty: the 詰み
# sound is still ringing. It falls at the end, as a voice does:
#
#     (r) The  game is   o-  | ver---
#         C5   F5   G5   A5  | F5

GAME_OVER_FLUTE = "r:1 C5:.5 F5:1 G5:.5 A5:1 | F5:3 r:1"
GAME_OVER_KOTO = "r:4 | r:1 C5:.5 F5:.5 A5:.5 C6:1.5"
GAME_OVER_GUITAR = """
    r:1 Bb2:.5 F3:.5 D4:1 C3+Bb3+E4:1 | F3:.5 C4:.5 A4:3
"""
GAME_OVER_EPIANO = "r:1 F3+Bb3+D4:2 G3+Bb3+E4:1 | F3+A3+C4:4"
GAME_OVER_BASS = "r:1 Bb1:2 C2:1 | F2:3 r:1"


def game_over_jingle():
    """{part: notes} and their bars; no body, so it is played once."""
    parts = {}
    for name, text, velocity, legato in (("flute", GAME_OVER_FLUTE, 66, 0.96),
                                         ("koto", GAME_OVER_KOTO, 54, 1.8),
                                         ("guitar", GAME_OVER_GUITAR, 58, 1.5),
                                         ("epiano", GAME_OVER_EPIANO, 52, 0.96),
                                         ("bass", GAME_OVER_BASS, 66, 0.96)):
        parts[name], bars = line(text, velocity, legato)
        assert bars == 2, f"{name} has {bars} bars, not 2"
    return parts, 2, {}, 0


GAME_OVER_MIX = {
    "flute":  (73, 0.0,   0.00, 0.40),
    "koto":   (107, -5.0, 0.35, 0.50),
    "guitar": (24, -6.0, -0.30, 0.35),
    "epiano": (4, -9.0,   0.20, 0.35),
    "bass":   (32, -8.0,  0.00, 0.10),
}

# name: (score, mix, ms in a beat, where an off-beat quaver falls, loudness in LUFS)
TRACKS = {
    "title": (title_theme, TITLE_MIX, 650, 0.57, -22.0),
    "settings": (settings_theme, SETTINGS_MIX, 900, 0.5, -25.0),
    "game": (game_theme, GAME_MIX, 1000, 0.5, -30.0),
    "tsume": (tsume_theme, TSUME_MIX, 900, 0.5, -30.0),
    "review": (review_theme, REVIEW_MIX, 850, 0.5, -27.0),
    "credits": (credits_theme, CREDITS_MIX, 500, 0.56, -22.0),
    "game_over": (game_over_jingle, GAME_OVER_MIX, 600, 0.57, -25.0),
}


def perform(notes, beat_ms, swing, rng):
    """Beats to (start ms, pitch, velocity, hold ms), with a human touch."""
    def ms(beat):
        whole, part = divmod(beat, 1)
        bent = part * 2 * swing if part < 0.5 else swing + (part - 0.5) * 2 * (1 - swing)
        return (whole + bent) * beat_ms

    played = []
    for at, note, velocity, hold in sorted(notes):
        start = ms(at) + rng.uniform(-7, 7)
        played.append((start, note, int(np.clip(velocity + rng.integers(-4, 5), 1, 127)),
                       ms(at + hold) - ms(at)))
    return played


def ticks(ms: float) -> int:
    return round(ms * 4.41)


def note_events(channel: int, notes, to_ticks):
    """(tick, order, message) for (start ms, pitch, velocity, hold ms)."""
    events, ends = [], {}
    for start, note, velocity, hold in sorted(notes):
        start, end = to_ticks(start), to_ticks(start + max(hold, 30))
        # The same string plucked again: the first note has to stop before.
        if note in ends and ends[note][0] >= start:
            ends[note][0] = start - 1
        ends[note] = [end, note]
        events.append((start, 3, bytes([0x90 | channel, note, velocity])))
        events.append((ends[note], 2, bytes([0x80 | channel, note, 0])))
    return [(at[0] if isinstance(at, list) else at, order, data) for at, order, data in events]


def midi_track(events, rest: int) -> bytes:
    """A track chunk that ends `rest` ticks after its last event."""
    track, now = b"", 0
    for at, _, data in sorted(events):
        track += varlen(at - now) + data
        now = at
    track += varlen(rest) + b"\xff\x2f\x00"
    return b"MTrk" + struct.pack(">I", len(track)) + track


def midi(program, notes) -> bytes:
    """One instrument, for TiMidity. 441 ticks a beat and 100 ms a beat make a
    tick exactly 10 samples. With ticks of 1 ms TiMidity rounds, and the second
    time round the loop comes a sample late."""
    channel = DRUMS if program is None else 0
    events = [(0, 0, b"\xff\x51\x03" + (100_000).to_bytes(3, "big")),
              (0, 1, bytes([0xC0 | channel, BRUSH_KIT if program is None else program]))]
    events += note_events(channel, notes, ticks)
    return b"MThd" + struct.pack(">IHHH", 6, 0, 1, 441) + midi_track(events, ticks(4000))


def text_event(kind: int, text: str) -> bytes:
    return bytes([0xFF, kind]) + varlen(len(text)) + text.encode("ascii")


def score_midi(name, mix, parts, gains, beat_ms, intro_ms, total_ms) -> bytes:
    """The whole piece once (intro and body) for a music editor: a track for
    each instrument, in real bars, with the levels and places of the mix."""
    def to_ticks(ms):
        return round(ms / beat_ms * 480)

    end = to_ticks(total_ms)
    conductor = [(0, 0, text_event(3, name)),
                 (0, 0, b"\xff\x51\x03" + round(beat_ms * 1000).to_bytes(3, "big")),
                 (0, 0, b"\xff\x58\x04" + bytes([BEATS, 2, 24, 8]))]
    if total_ms > intro_ms:
        conductor += [(to_ticks(intro_ms), 1, text_event(6, "loopStart")),
                      (end, 1, text_event(6, "loopEnd"))]
    tracks = [midi_track(conductor, 0)]
    loudest = max(gains[part] for part in mix if mix[part][0] != "piece")
    channels = iter(c for c in range(16) if c != DRUMS)
    for part, (program, _, pan, _) in mix.items():
        # General MIDI volume and velocity: 40 dB for each factor of ten.
        scale = 10 ** ((gains[part] - loudest) / 40)
        notes = [n for n in parts[part] if n[0] < total_ms]
        if program is None or program == "piece":
            # These share the drum channel, so their level is in the velocity.
            channel, program = DRUMS, BRUSH_KIT
            if mix[part][0] == "piece":  # our own sound: a wood block stands in
                notes, scale = [(s, LO_BLOCK, v, h) for s, _, v, h in notes], 0.7
            notes = [(s, n, max(1, round(v * scale)), h) for s, n, v, h in notes]
            setup = []
        else:
            channel = next(channels)
            setup = [(0, 2, bytes([0xB0 | channel, 7, round(127 * scale)])),
                     (0, 2, bytes([0xB0 | channel, 10, round(64 + 63 * pan)]))]
        events = [(0, 0, text_event(3, part)), (0, 1, bytes([0xC0 | channel, program]))]
        tracks.append(midi_track(events + setup + note_events(channel, notes, to_ticks), 0))
    return b"MThd" + struct.pack(">IHHH", 6, 1, len(tracks), 480) + b"".join(tracks)


def play(program, notes, length) -> np.ndarray:
    """The dry sound of one instrument, mono."""
    out = np.zeros(length)
    if program == "piece":
        with wave.open(str(SOUNDS / "move.wav")) as f:
            hit = np.frombuffer(f.readframes(f.getnframes()), "<i2") / 32768
        for start, _, velocity, _ in notes:
            at = seconds(start / 1000)
            n = min(len(hit), length - at)
            out[at: at + n] += hit[:n] * (velocity / 127) ** 2
        return out
    with tempfile.TemporaryDirectory() as tmp:
        cfg, mid, wav = (Path(tmp) / n for n in ("timidity.cfg", "in.mid", "out.wav"))
        cfg.write_text(f'soundfont "{SOUNDFONT}"\n')
        mid.write_bytes(midi(program, notes))
        subprocess.run(["timidity", "-c", str(cfg), "-OwM1sl", "-s", str(RATE), "-A40", "-p256a",
                        "-EFreverb=0", "-EFchorus=0", "-o", str(wav), str(mid)],
                       check=True, stdout=subprocess.DEVNULL)
        with wave.open(str(wav)) as f:
            x = np.frombuffer(f.readframes(f.getnframes()), "<i2") / 32768
    # TiMidity leaves out the silence before the first note.
    at = 10 * ticks(min(n[0] for n in notes))
    n = min(len(x), length - at)
    out[at: at + n] = x[:n]
    return out


def fft_length(n: int) -> int:
    """The next 2^k, 3*2^k or 5*2^k: other lengths can be many times slower."""
    return min(m << max(0, int(np.ceil(np.log2(n / m)))) for m in (1, 3, 5))


def convolve(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    size = fft_length(len(a) + len(b) - 1)
    return np.fft.irfft(np.fft.rfft(a, size) * np.fft.rfft(b, size), size)


def loudness(x: np.ndarray) -> float:
    """LUFS (ITU-R BS.1770, gated) of a mono or (2, n) stereo signal."""
    x = np.atleast_2d(x)
    size = fft_length(x.shape[1])
    f = np.fft.rfftfreq(size, 1 / RATE)
    z = np.exp(-2j * np.pi * f / RATE)
    # The two K-weighting filters; their constants are for 48 kHz, and close
    # enough at 44.1 kHz.
    shelf = ((1.53512486 - 2.69169619 * z + 1.19839281 * z ** 2)
             / (1 - 1.69065929 * z + 0.73248077 * z ** 2))
    high = (1 - 2 * z + z ** 2) / (1 - 1.99004745 * z + 0.99007225 * z ** 2)
    y = np.fft.irfft(np.fft.rfft(x, size) * shelf * high, size)[:, : x.shape[1]]
    block = seconds(0.4)
    blocks = y[:, : y.shape[1] // block * block].reshape(len(x), -1, block)
    power = (blocks ** 2).mean(axis=2).sum(axis=0)
    level = -0.691 + 10 * np.log10(power + 1e-12)
    power = power[level > -70]
    gate = -0.691 + 10 * np.log10(power.mean()) - 10
    return -0.691 + 10 * np.log10(power[-0.691 + 10 * np.log10(power) > gate].mean())


def room(rng) -> np.ndarray:
    """A club room with wooden walls: short, warm, different in each ear."""
    n = seconds(1.8)
    t = np.arange(n) / RATE
    tail = rng.standard_normal((2, n)) * np.exp(-t / 0.24)
    f = np.fft.rfftfreq(n, 1 / RATE)
    tone = 1 / (1 + (f / 3200) ** 2) * (f / 180) ** 2 / (1 + (f / 180) ** 2)
    tail = np.fft.irfft(np.fft.rfft(tail) * tone, n)
    tail[:, : seconds(0.012)] = 0
    return tail / np.sqrt((tail ** 2).sum(axis=1, keepdims=True))


def render_part(job) -> tuple[float, np.ndarray]:
    """One instrument: its gain in dB, and its sound in the room, stereo."""
    program, level, pan, wet, notes, length = job
    x = play(program, notes, length)
    gain = level - loudness(x)
    x *= 10 ** (gain / 20)
    angle = (pan + 1) * np.pi / 4
    walls = room(np.random.default_rng(7))
    echo = np.array([convolve(x, side)[:length] for side in walls])
    return gain, np.sqrt(2) * np.array([np.cos(angle) * x, np.sin(angle) * x]) + wet * echo


def render(title, score, mix, beat_ms, swing, target, stems: Path | None):
    """The mix, the sample that the loop jumps back to (None for a jingle), and
    the MIDI file."""
    intro, intro_bars, body, body_bars = score()
    bar_ms = BEATS * beat_ms
    intro_ms, body_ms = intro_bars * bar_ms, body_bars * bar_ms
    length = seconds((intro_ms + body_ms + (OVERLAP * bar_ms if body_bars else RING)) / 1000)
    jobs, once, gains = [], {}, {}
    for seed, (name, (program, level, pan, wet)) in enumerate(mix.items()):
        rng = np.random.default_rng(seed)
        first = perform(intro.get(name, []), beat_ms, swing, rng)
        main = perform(body.get(name, []), beat_ms, swing, rng)
        notes = [(max(s, 0), *rest) for s, *rest in first]
        once[name] = notes + [(s + intro_ms, *rest) for s, *rest in main]
        for again in range(2):
            notes += [(s + intro_ms + again * body_ms, *rest) for s, *rest in main
                      if not again or s < (OVERLAP + 1) * bar_ms]
        jobs.append((program, level, pan, wet, notes, length))
    out = np.zeros((2, length))
    with ProcessPoolExecutor(max_workers=4) as pool:
        for name, (gains[name], part) in zip(mix, pool.map(render_part, jobs)):
            out += part
            if stems:
                write_stereo(stems / f"{name}.wav", part * 10 ** (target / 20) * 0.8)
    out *= 10 ** ((target - loudness(out)) / 20)
    jump = None
    if body_bars:
        jump = seconds((intro_ms + OVERLAP * bar_ms) / 1000)
    else:
        fade = seconds(0.5)
        out[:, -fade:] *= np.linspace(1, 0, fade)
    score_file = score_midi(title, mix, once, gains, beat_ms, intro_ms, intro_ms + body_ms)
    return out, jump, score_file


def write_stereo(path: Path, x: np.ndarray) -> None:
    with wave.open(str(path), "wb") as f:
        f.setnchannels(2)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(np.round(np.clip(x.T, -1, 1) * 32767).astype("<i2").tobytes())


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("track", nargs="*", help="only these tracks (default: all)")
    parser.add_argument("--out", type=Path, default=OUT, help="folder for the .ogg and .mid files")
    parser.add_argument("--stems", type=Path, help="folder to keep each instrument in, by track")
    args = parser.parse_args()
    if not SOUNDFONT.exists():
        parser.error(f"{SOUNDFONT} is missing: install fluid-soundfont-gm")
    if unknown := set(args.track) - set(TRACKS):
        parser.error(f"no such track: {', '.join(unknown)} (there are {', '.join(TRACKS)})")
    for folder in filter(None, (args.out, args.stems)):
        folder.mkdir(parents=True, exist_ok=True)
    for name in args.track or TRACKS:
        track = TRACKS[name]
        if args.stems:
            (args.stems / name).mkdir(exist_ok=True)
        x, jump, score_file = render(name, *track, args.stems and args.stems / name)
        (args.out / f"{name}.mid").write_bytes(score_file)
        ogg = args.out / f"{name}.ogg"
        with tempfile.TemporaryDirectory() as tmp:
            wav = Path(tmp) / "mix.wav"
            write_stereo(wav, x)
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(wav), "-map_metadata", "-1",
                            "-fflags", "+bitexact", "-flags:a", "+bitexact",
                            "-c:a", "libvorbis", "-q:a", "2", str(ogg)], check=True)
        print(f"{ogg.name:14} {x.shape[1] / RATE:.2f} s  peak {np.abs(x).max():.2f}  "
              f"{ogg.stat().st_size / 1e6:.2f} MB  "
              + (f"loop_offset={jump / RATE}" if jump else "plays once"))


if __name__ == "__main__":
    main()
