# ADR-0014: A kept search tree, and fast-core threads

## Status

Superseded by [ADR-0015](./0015-dojo-engine-nnue.md), except for the
fast-core threads and the AI の深読み switch. Amended ADR-0001's "revisit when arm64 throughput is inadequate".

## Context

Lv 8 (加藤よしこ) is limited only by time. On a Nokia G50 (Snapdragon 480)
she got about 277 playouts in 20 s and lost a won game to the same network
at 400 playouts: she took a knight where 800 playouts find the winning
rook drop.

Measured on that phone, per network evaluation:

| Setup | Time |
|---|---|
| `tract`, 1 thread | 67 ms |
| `tract`, 2 searches at once | 39 ms |
| ONNX Runtime 1.32 CPU, 1 / 2 / 4 threads | 73 / 49 / 53 ms |
| ONNX Runtime + XNNPACK, 1 / 2 threads | 55 / 29 ms |
| ONNX Runtime + NNAPI | 73 ms, same as the CPU |

The phone has 2 fast and 6 slow cores. A slow core takes about 4 times as
long, although the kernel rates it at 52 % of a fast one.

## Decision

Keep `tract`.

**Every character carries its search tree over** to its next move. About
29 % of the visits survive the move and the reply (Lv 8, 79 moves). A
level's playouts come on top of what it kept.

**Every character searches with one thread per fast core, at most 4.**
`cores.rs` counts the cores rated at 60 % of the best or more. The search
picks that many positions, evaluates them together, then backs them up. A
virtual loss makes the picks differ. The tree stays on one thread, so
there are no locks. The threads are kept on the fast cores: left alone,
Android ran them on slow ones about a third of the time. 性能を測る times
one thread against that number and the game uses the faster. Without a
measurement the detected number is used.

**With several threads, Lv 1–7 read 1.4 times their playouts.** That is
about what two threads gain, so the wait stays the same. The factor is the
same for every level, to keep their order. A device with one fast core
keeps the plain playouts. Lv 8 simply uses its time.

**設定 → AI の深読み turns both off** to save battery: one thread, plain
playouts, and no digging in (ADR-0011). It is on by default. For a usual Lv 4 move on the G50, off means
80 playouts on one core in 5.6 s, on means 112 on two cores in 4.8 s, so
off uses about 40 % less core time. The power drawn was not measured. The
benchmark stores the time for one thread too, so its Lv 8 figure and its
recommendation follow the switch.

## Consequences

- In the app on the G50, Lv 8 does 460 playouts in 20 s, plus what carried
  over. Drawing the screen costs some: the engine alone does about 530.
- The kept tree alone shows no gain at the weak levels: with Lv 2's
  playouts and temperature it won 15 and lost 21, which is within chance.
- With threads and the 1.4 times, Lv 1–7 beat their one-thread selves 48–32
  on a PC (2 threads 21–12, 4 threads 27–20); Lv 1–3 only 19–17.
- The levels keep their order: against the level below, the higher one won
  34 and lost 7. Lv 7 against Lv 6 is the closest pair (4–3).
- One game each on the G50 against 128 playouts at temperature 0: Lv 1–6
  lost, Lv 7 and Lv 8 won. Lv 7, the slowest of Lv 1–7, thought 7 s a move.
- With playouts scaled to equal time (110 with both changes against 64),
  Lv 8's new search won 27, lost 11 and drew 2 on a PC.
- At 460 playouts it still takes that knight (10 of 10 tries). At 530 and
  at 690, about what 長考 gives, it finds the rook drop (10 of 10 each).
- Both fast cores are busy while an opponent thinks, which uses more
  battery. Hence the switch.
- XNNPACK would be faster again, but adds about 14 MB to the download and
  a large C++ build to F-Droid. It is the next step if this isn't enough.
- Tensor cores: NNAPI left the whole network on the CPU.

## See also

- `native/shogi_core/src/mcts.rs`, `cores.rs`
- `scripts/AiBenchmark.gd`
- [ADR-0001](./0001-onnx-runtime-tract.md), [ADR-0011](./0011-per-move-mood-roll.md)
