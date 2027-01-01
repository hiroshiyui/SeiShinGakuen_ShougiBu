# ADR-0015: ShogiDojo's engine with an NNUE network replaces Bonanza + MCTS

## Status

Accepted. Supersedes ADR-0001 and ADR-0014 (except its fast-core threads
and the AI の深読み switch). ADR-0004 is no longer needed for the AI. Amends
the dials of ADR-0006 and ADR-0011.

## Context

Up to 1.2.2 the AI was the Bonanza v3 policy + value network (20 MB), run by
`tract` inside an MCTS. One evaluation took about 65 ms on a Nokia G50, so
the strongest opponent looked at only some 460 positions in 20 s.

ShogiDojo now has its own Rust engine, `dojo_engine`: an alpha-beta search
that follows YaneuraOu (its `yaneuraou` profile) with an NNUE network that
is cheap enough to evaluate hundreds of thousands of positions a second.

| Network | Size | Strength |
|---|---|---|
| K-P, 256 units | 0.9 MB | chosen |
| HalfKP | 64 MB | about 84 Elo stronger |

## Decision

**Use `dojo_engine` with the K-P network** for the opponents, the hints, the
game analysis and 加藤先生's comment. `tract`, the MCTS, the position
encoder and the Bonanza model are removed.

**Copy the engine into `native/dojo_engine/`** with
`tools/sync_dojo_engine.sh`. A git dependency would make every build,
F-Droid's included, download all of ShogiDojo (485 MB).

**Keep the gaps between the characters, not their exact old strength.** The
dial `playouts` became `nodes`; temperatures and mood weights did not change.

- Lv 8 keeps being limited only by time. She plays at full strength.
- Lv 7 is a high-grade amateur, about 六段: even with ぴよ将棋 Lv36.
- Each of Lv 2–7 should win about 83 % against the level below.

`nodes` was set by games (method in `docs/usi-engine.md`).

**The weaker levels choose among rated moves.** The engine's
`search_loosely` rates the 8 best with small searches and draws one by
temperature. (At first `engine.rs` did this itself, but worse moves could
tie with the best one.) It returns only the chosen move, so for the win rates
of the hints and the analysis, `engine.rs` rates the moves one by one.

**At most 2 search threads**, down from 4: each needs about 91 MB.

## Consequences

- Measured on 2027-01-01:

  | Level | `nodes`, usual mood | Wins against the level below (120 games) |
  |---|---|---|
  | 1 | 650 | – |
  | 2 | 1,900 | 80 % |
  | 3 | 8,000 | 87 % |
  | 4 | 21,000 | 82 % |
  | 5 | 32,000 | 85 % |
  | 6 | 68,000 | 84 % |
  | 7 | 170,000 | 82 % |

  Each result is uncertain by about 7 points.
- Lv 7 won 6 of 12 games against ぴよ将棋 Lv36 (R2330) on the G50, at 122,000
  to 262,000 positions a move. That puts the even point at about 170,000, but
  with so few games it could be anywhere from 100,000 to 280,000.
- The games had no opening book and no extra thinking in bad positions, so
  in the app Lv 1–7 are slightly stronger than measured.
- On the G50 the app searches about 317,000 positions a second with one
  thread and 589,000 with two. Lv 1–7 need about half a second at
  most, or 1.6 s when they think longer in a bad position. GameController
  adds a short thinking pause.
- Lv 8 is now far stronger than before, and than most human players.
- Hints no longer depend on the opponent's level; they always come from a
  search of up to 1,000,000 positions.
- The APK shrank from 88 MB to about 55 MB (a debug build), the native
  library from 21 MB to 4 MB.
- A search holds about 250 MB of memory. The app releases it at the end of a
  game and when it goes to the background.
- The engine has its own move generator. Every move it returns is checked
  against `rules.rs`, and a test compares the two on random games.
- `tools/fixtures/fixtures.bin` is unused but must stay, because the F-Droid
  recipe names it (`tools/fixtures/README.md`).

## See also

- `native/shogi_core/src/engine.rs`, `cores.rs`
- `native/dojo_engine/NOTICE.md` — credits for YaneuraOu, Stockfish and the
  training data
- `scripts/CharacterProfile.gd`, `scripts/KifuAnalyzer.gd`
- [ADR-0011](./0011-per-move-mood-roll.md), [ADR-0014](./0014-kept-tree-and-fast-core-threads.md)
