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

**Keep the characters as strong as they were.** The dial `playouts` became
`nodes`. For Lv 1–7 it is set by games against each character's old self
(method in `docs/usi-engine.md`); temperatures and mood weights did not
change. The values are provisional until those games are finished. Lv 8
keeps being limited only by time.

**The weaker levels choose among rated moves.** The engine's
`search_loosely` rates the 8 best with small searches and draws one by
temperature. (At first `engine.rs` did this itself, but worse moves could
tie with the best one.) It returns only the chosen move, so for the win rates
of the hints and the analysis, `engine.rs` rates the moves one by one.

**At most 2 search threads**, down from 4: each needs about 91 MB.

## Consequences

- With the provisional values, Lv 4–7 are weaker than before. The measured
  values and results will be added here. Until then, do not release.
- On the G50 the app searches about 317,000 positions a second with one
  thread and 589,000 with two. With the provisional values Lv 1–7 need a
  fraction of a second instead of several seconds. GameController still adds its short thinking pause.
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
