---
name: compose-theme-music
description: Compose, arrange, render and wire up original theme music (BGM) for a screen of 清正学園将棋部, as a score in tools/gen_music.py played through TiMidity++. Use when the user asks for theme music, background music, BGM, a tune, melody or jingle for a scene (title, game, 詰将棋, lobby, credits, …), or wants an existing track changed - faster, calmer, another instrument, louder, a different ending.
argument-hint: the scene and the mood, e.g. "TsumeShogi: quiet, curious" or "title: softer flute"
---

# Compose theme music

Each track is a score written in [`tools/gen_music.py`](../../../tools/gen_music.py),
and saved in **both formats**, always together:

- `assets/music/<track>.ogg` (Ogg Vorbis): what the game plays, through
  `SoundManager`.
- `assets/music/<track>.mid` (MIDI): the score, for a music editor or another
  synthesizer. One named track for each instrument, real bars and tempo, the
  mix levels, and `loopStart` / `loopEnd` markers. It is not in the APK.

The script writes both, so they cannot drift apart. Edits made to the `.mid` in
a music editor are lost on the next run: bring them back into the script.

Nothing is borrowed: the tunes are ours, and the instruments are the FluidR3 GM
soundfont (MIT), as for the sound effects.

**You cannot hear the result.** The checker finds technical faults; only the
user can say whether the music is good. Never claim that it sounds warm,
cosy or finished. Say what you wrote, have the user listen, and change it.

## 1. Settle the idea

Take the scene and mood from the request, and look at the scene's background
and purpose. Ask only if the mood is really open. Then decide:

- **A hook with words.** The title theme sings its own name: "Wel-come to the
  Sho-gi Club" gives the rhythm of its first two bars. A short phrase, English
  or Japanese, keeps a tune singable.
- **Family likeness.** Share something with the title theme (the hook, the
  five-note scale, the koto, the パチッ of a piece at the end of a phrase) and
  change something (tempo, key, lead instrument, how full it is).
- **An idea from the topic.** "Looking Back" is the title tune played backwards;
  "Searching for an Answer" finds its home note only once. Say what it is.
- **How much attention it may take.** Title: a real tune. A game or 詰将棋,
  where people think: slower, sparser, quieter, no catchy lead, long loop.
- **What it must not sound like.** Where pieces are moved, leave out the パチッ,
  shamisen and claves: they mean a move or 王手 there. The koto also plays for
  成り and 詰み, so keep it low and soft, without the rise D5-A5. Avoid sharp
  attacks such as an acoustic piano.

Write new music. If the user names an existing song as a model, take its mood,
tempo and instruments, and not its melody.

## 2. Write the score

Add a function like `title_theme()`, a mix like `TITLE_MIX`, and a line in
`TRACKS`. The module docstring explains the notation and the looping.

- **Form.** A short intro, heard once, then a body that loops. 60-100 s of
  body keeps it from wearing out. End the body on a chord that wants the
  first one (C7 before F), not on a full stop.
- **A jingle** plays once: two or three bars in the intro and a body of 0 bars,
  as in `game_over_jingle()`. End it on the home chord. It starts at full volume
  after the last track has faded out. If a sound effect is still ringing then,
  leave the first beat empty.
- **Melody.** Mostly F G A C D or its transposition (ヨナ抜き音階). Repeat the
  hook, then vary it. Leave held notes and rests, and let another instrument
  answer there. Save the highest note for one place.
- **A classical Japanese piece** has no chords: a drone of octaves and fifths
  (`DRONES`), and the scale 平調子 (D Eb G A Bb) or 律 (D E G A B). See
  `game_theme()` and `tsume_theme()`. A half step over the drone (Eb on D) is
  part of the style when it passes; the checker shows it as `look`.
- **Harmony.** `CHORDS` has the voicings. Keep chords under the tune, and
  nothing but bass below about C3.
- **Arrangement.** Add or change one thing per section. Play the lead where
  the instrument is at ease: flute C5-C6, clarinet D4-A5, koto D4-D6, shakuhachi D4-D5.
- **Beats.** Choose the beat length in whole multiples of 25 ms, so that a bar
  is a whole number of ticks for TiMidity and the loop stays exact.
- **Loudness.** -22 LUFS for the title and credits, -25 for settings, -27 for 棋譜検討, -30 for the game and 詰将棋. The button
  click is quiet and has to stay audible.

## 3. Render and check

Work in the scratchpad until the checks pass:

```bash
./tools/gen_music.py <track> --out "$DIR" --stems "$DIR/stems"   # about 10 s
.claude/skills/compose-theme-music/scripts/check_track.py <track> \
  --dir "$DIR" --stems "$DIR/stems"                        # about 6 s
```

This writes `<track>.ogg` and `<track>.mid` to `$DIR`. The checker also plays the
`.mid` and compares it with the `.ogg`.

A `FAULT` must be fixed. Judge each `look` line:

- A long semitone clash is usually a mistake in the score: change the chord or
  the lower part. A passing one may stay.
- "Tune over backing" near or under 0 dB, above all on the phone speaker:
  turn the backing down in the mix.
- Slow strings are always half loud late and vary in tuning. A lead that
  starts late (over about 80 ms) needs another instrument or register. If it
  must be that one, start it early and let another double it softly, as the
  violin in `credits_theme()`.
- FluidR3's acoustic piano jumps in loudness between neighbouring notes: use
  `even_touch()`.

Without a track name `gen_music.py` renders all of them. Do that once at the end,
and check with `git status` that the other
tracks' `.ogg` and `.mid` files did not change.

## 4. Let the user listen

Give the absolute paths of the `.ogg` and the `.mid`, and the command
`! ffplay -nodisp -autoexit <path>`, and describe the form with times ("0:10 the
tune, 0:52 the clarinet"), so that they can say "the part at 0:52". Ask for
words like too busy, too sad, too slow. Translate them into one or two changes
at a time, so that the user can tell what each one did.

## 5. Put it in the game

1. Run `./tools/gen_music.py`, then import once:
   `~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 --headless --import --path .`
2. In `assets/music/<track>.ogg.import` set `loop=true` and `loop_offset=` to
   the number that the script printed. Godot's default is no loop, which is
   right for a jingle.
3. Add the scene to `SCENE_MUSIC` in `scripts/autoload/SoundManager.gd`.
   Scenes with the same track share it without a restart. `SoundManager`
   fades every track in and out, so do not write fades into the score. For an
   event inside a scene, call `SoundManager.play_music("<track>")` there; in
   `GameController` use `_play_music()`, which keeps LAN games silent. The
   user wants no music in 通信対戦, lobby included.
4. Run `check_track.py <track>` again (it also reads the `.import` file) and
   `scripts/tests/music_tests.gd`.
5. Build, install and launch with `./tools/build_all.sh`, as after any change.
6. Add the track to `CHANGELOG.md` under `[Unreleased]`, in Japanese.

Commit the script, the `.ogg`, its `.import` and the `.mid` together, when the user asks.

## Task: $ARGUMENTS
