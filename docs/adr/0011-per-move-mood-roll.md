# ADR-0011: Per-move "mood" roll for AI character strength

## Status

Accepted. Amends ADR-0006.

## Context

ADR-0006 moved strength selection onto `CharacterProfile` `.tres`
files, each carrying `playouts` + `temperature`. In practice
`GameController` never read them: it kept looking up
`Settings.LEVEL_PARAMS[ai_level]`, so the ladder in `Settings.gd`
was the real source of strength and the profile dials were dead data.

That ladder bottomed out at 8 playouts / temperature 2.0 for Lv 1 and
16 / 1.5 for Lv 2. With Dirichlet noise already mixed into the root
priors, sampling an 8-visit distribution at temperature 2.0 is close
to picking a random legal move. Playtesting read this as "broken",
not "beginner": the weak characters never produced a plausible move,
let alone an occasional good one, so games against them were dull
rather than easy.

Two fixes were considered independently of each other:

1. **Raise the floor.** More playouts and a lower temperature cap so
   every tier at least picks among moves the search actually looked
   at.
2. **Vary strength within a game.** A fixed (playouts, temperature)
   pair makes a character uniformly sloppy. Humans at any level
   produce the occasional strong move; an opponent that sometimes
   punishes a blunder is more fun to play than one that never does.

## Decision

Both, wired through the profile so the `.tres` files finally mean
something:

- `Settings.ai_dials()` returns the selected character's dials and is
  what `GameController` passes to `think_sampled` and
  `opening_book_pick`. `LEVEL_PARAMS` remains only as the fallback
  for the no-character-selected case (first launch, legacy saves).
- `CharacterProfile` gains `moods: Array[Dictionary]`, each entry
  `{weight, playouts, temperature}`. `roll_dials()` does a weighted
  pick every AI move; an empty list means the baseline dials.
  Missing keys in a mood fall back to the baseline value.
- The floor is 32 playouts / temperature 1.2 (Lv 1), and every tier
  and mood is capped at 256 playouts. The profiles' original numbers
  (up to 2048) were sized for the v1 net; Bonanza v2 is ~8× more
  expensive per playout and 256 is already a few seconds per move on
  arm64. `characters_tests.gd` enforces the cap.
- The teacher-hint search uses `Settings.ai_base_dials()`, i.e. the
  baseline without the mood roll. Advice should be steady; only the
  opponent is moody.

Shipped weights (weight / playouts / temperature):

| Lv | Baseline | Moods |
|---|---|---|
| 1 | 32 / 1.2 | 65% 32/1.2, 25% 64/0.5, 10% 160/0.0 |
| 2 | 48 / 1.0 | 60% 48/1.0, 30% 96/0.4, 10% 192/0.0 |
| 3 | 64 / 0.8 | 60% 64/0.8, 30% 128/0.3, 10% 256/0.0 |
| 4 | 96 / 0.6 | 65% 96/0.6, 25% 160/0.2, 10% 256/0.0 |
| 5 | 128 / 0.4 | 70% 128/0.4, 30% 256/0.0 |
| 6 | 160 / 0.2 | 75% 160/0.2, 25% 256/0.0 |
| 7 | 192 / 0.1 | none |
| 8 | 256 / 0.0 | none |

## Consequences

Amended 2026-11-11: a code review found `sample_move` was still giving
unvisited root moves a sampling weight of 1, so at the lowest tiers
roughly half of all moves were ones the search never examined. They now
weigh 0, as this decision intended. The dials above were tuned against
the old behaviour, so the weak tiers play stronger until re-tuned.

Amended 2026-12-28: the model is now Bonanza v3, which costs ~3.2× as
much per playout as v2 (~65 ms against ~20 ms on a Nokia G50). In the
shipped engine v3 beat v2 28–10 at 256 playouts each, but lost 11–31
(2 draws) at 80 against 256, i.e. at equal thinking time. The dials and
the cap in the table above are superseded:

| Lv | Baseline | Moods | Time limit |
|---|---|---|---|
| 1 | 32 / 1.2 | 65% 32/1.2, 25% 64/0.5, 10% 128/0.0 | 3 s |
| 2 | 48 / 1.0 | 60% 48/1.0, 30% 96/0.4, 10% 128/0.0 | 4 s |
| 3 | 64 / 0.8 | 60% 64/0.8, 30% 128/0.3, 10% 128/0.0 | 5 s |
| 4 | 80 / 0.6 | 65% 80/0.6, 25% 128/0.2, 10% 128/0.0 | 6 s |
| 5 | 96 / 0.4 | 70% 96/0.4, 30% 128/0.0 | 7 s |
| 6 | 112 / 0.2 | 75% 112/0.2, 25% 128/0.0 | 8 s |
| 7 | 128 / 0.1 | none | 9 s |
| 8 | 256 / 0.0 | none | 10 s |

The search stops at the playouts or the time limit, whichever comes
first; a mood that searches deeper than the baseline gets 9 s. Devices
differ too much in speed for playouts alone to bound the wait. The limit
rises with the level, rather than being one value for all, so that the
order of the levels survives on phones too slow to finish the playouts.
`think_sampled` and `suggest_moves_mcts` take the limit in milliseconds
(0 = none). On the G50, Lv 8 stops at about 150 playouts.

Later the same day the player got a say in it: 設定 → AI の考慮時間
scales every time limit by 0.5 (はやい), 1 (標準, the default),
2 (じっくり) or 3 (長考). One factor for all levels keeps their order.
Lv 1–7 keep their playouts, so a fast device doesn't make the weak
characters strong (ADR-0014 later added a fixed 1.4 times on devices with
several fast cores). Lv 8's target went from 256 to 4096, which in
practice means "as deep as the time allows"; v3's strength above 256
playouts has not been measured.

性能を測る (`scripts/AiBenchmark.gd`) times ~10 s of searches and
recommends the shortest setting in which Lv 8 reaches 256 playouts, or
長考 if none does. It only informs that choice: play itself is bounded
by the clock, so a hot or busy phone still answers in time. The result
is dropped when the app version changes, since the model may have too.

**Makes easy:**

- Tuning feel per character is a `.tres` edit, no code change. The
  weights above are a first guess and are expected to move after
  on-device play.
- Lv 7 and Lv 8 are unchanged in character: no moods, greedy or near
  greedy, so the top of the ladder stays deterministic-feeling.
- The whole mechanism lives in GDScript; the Rust `think_sampled`
  signature is untouched.

**Makes harder / accepts:**

- Move time now varies within a game for the weak tiers: a 10%
  "sharp" mood at 160 to 256 playouts takes noticeably longer than the
  baseline. The existing thinking indicator covers it, but the
  variance is visible.
- Strength is no longer a single number per character, so comparing
  tiers or reasoning about "how strong is Lv 3" needs the table, not
  one dial. `strength_label` on the profile is the player-facing
  summary.
- The mood roll is uniform over the game. Phase-aware adjustment
  (sharper in the endgame, rubber-banding on the root value) was
  discussed and deferred; it would slot into `roll_dials()` or
  `Settings.ai_dials()` without touching the profile schema.

Amended 2026-12-28: a character in trouble may dig in. When the blended
win rate that drives its face is 0.38 or less (the worried face), it
throws a six-sided die before each move; above 3 it gets twice the
playouts and twice the time limit for that move, on top of its mood. Book
moves don't roll, and neither does anyone while AI の深読み (ADR-0014) is
off. Lv 8 can then take 20 s at 標準 and 60 s at 長考, so the settings
screen gives the times as usual ones, not as maximums.

Amended 2026-12-30: no more die. At the same win rate a character now digs
in for its next five moves, with three times the playouts and the time
limit. The five run on even if things look up. After them the win rate is
looked at again, so a character that stays in trouble keeps digging in.
待った and a new game end it. Lv 8 can take 30 s a move at 標準 and 90 s at
長考.

## See also

- [`scripts/CharacterProfile.gd`](../../scripts/CharacterProfile.gd)
  `moods`, `roll_dials()`, `base_dials()`.
- [`scripts/autoload/Settings.gd`](../../scripts/autoload/Settings.gd)
  `ai_dials()`, `ai_base_dials()`, `LEVEL_PARAMS` (fallback).
- [`scripts/game/GameController.gd`](../../scripts/game/GameController.gd)
  `_maybe_start_ai_turn` and the teacher-hint path.
- [`scripts/tests/characters_tests.gd`](../../scripts/tests/characters_tests.gd)
  mood validation + the 256-playout cap.
- [ADR-0006](./0006-character-driven-difficulty.md).
