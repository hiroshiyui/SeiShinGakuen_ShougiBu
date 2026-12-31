# AI network

`nnue_kp256.nnue` — the evaluation network of the in-game AI, the hints
and the kifu analysis. It is a data asset, not executable code: the engine
in `native/dojo_engine` reads it at runtime.

| | |
|---|---|
| Architecture | NNUE, K-P type, 256 units: it sees each king and each piece, not king-piece pairs |
| Output | A score for the side to move, in centipawns |
| Size | 0.9 MB |
| Training | Supervised, on positions scored by another engine; no self-play |
| Training code | [ShogiDojo](https://github.com/hiroshiyui/ShogiDojo) (`train_nnue.py`, GPL-3.0-or-later), by the same author |
| Training data | [nodchip/shogi_suisho5_depth9](https://huggingface.co/datasets/nodchip/shogi_suisho5_depth9) (MIT), scored by 水匠5 (たややん) |

## Why K-P

ShogiDojo also has a HalfKP network that is about 84 Elo stronger, but it
is 64 MB. K-P keeps the download small and is already far stronger than the
Bonanza network the app used up to 1.2.2. See
[ADR-0015](../docs/adr/0015-dojo-engine-nnue.md).

## Updating it

Never edit the network or `native/dojo_engine` here. Change them in
ShogiDojo, commit there, then run `./tools/sync_dojo_engine.sh`. It copies
both and writes the ShogiDojo commit to `native/dojo_engine/UPSTREAM`.
Afterwards check the strength of the levels
([`docs/usi-engine.md`](../docs/usi-engine.md)).

## License

**GPL-3.0-or-later**, like the rest of this repository (see
[`LICENSE`](../LICENSE)). It was trained by the project author with
ShogiDojo; no third-party weights are included. Full attributions, also
for the search that follows YaneuraOu and Stockfish, are in
[`native/dojo_engine/NOTICE.md`](../native/dojo_engine/NOTICE.md).

## Packaging notes

- Godot's `all_resources` export filter skips `.nnue`, so
  `export_presets.cfg` names the file in `include_filter`.
- The app reads it straight from `res://` through Godot's `FileAccess`;
  nothing is extracted.
- The name must not end in `.bin`: F-Droid's source scanner rejects such
  files as unknown binaries.
