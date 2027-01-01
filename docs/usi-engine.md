# USI engine and match tools

`native/usi_engine` builds `seishin_usi`, a command-line program that lets
other Shogi software play against the game's AI over USI (Universal Shogi
Interface). It is a helper for debugging and evaluating the AI, not a
feature for players: it is not part of the app, the APK or the AppImage,
and it opens no network connection. Commands come in on stdin and answers
go out on stdout.

Use it to play the AI in a desktop GUI such as ShogiGUI, or to measure its
strength against other USI engines.

## Build

```bash
cargo build --release --manifest-path native/usi_engine/Cargo.toml
# -> native/usi_engine/target/release/seishin_usi

cargo test --release --manifest-path native/usi_engine/Cargo.toml
```

In the GUI, register that file as an engine.

## Options

| Option | Default | Meaning |
|---|---|---|
| `EvalFile` | the repository's `models/nnue_kp256.nnue` | The network. When the repository isn't at its build-time path, `nnue_kp256.nnue` in the current directory |
| `Nodes` | 0 | Positions per move; 0 = no limit, only the clock |
| `TemperaturePercent` | 0 | 0 = always the best move. 120 is Lv 1's usual temperature of 1.2 |
| `Threads` | 1 | Search threads, about 91 MB each. The reply to `usi` names the number that suits the device |

To play like a level, set its `nodes` and `temperature` from
`assets/characters/`. The moods and the opening book live in the app and
are not reproduced.

## Matching the levels to a strength

`nodes` has no natural value for a level, so it is found by playing. Measure
again after every change of the engine or of the way a move is chosen.

**Lv 7** is set against an opponent of known grade, ぴよ将棋 Lv36 (六段), on
the phone:

1. Play with her temperature, changing sides after every game.
2. After a win halve `Nodes`, after a loss double it; make the steps smaller
   as the games go on.
3. Take the value at which she wins half of the games. Twelve games still
   leave it uncertain by a factor of about 1.7 either way.

**Lv 1–6** are set from the top down by the gaps between neighbours:

1. Let each level play the one above it on the PC, with both levels' moods
   drawn for every move, from varied openings, each side moving first once.
2. Change `nodes` until the higher level wins about 83 %.
3. Confirm with at least 120 games a pair (about 7 minutes for all six pairs
   with 10 games at a time).

The current values and results are in
[ADR-0015](./adr/0015-dojo-engine-nnue.md).

## Behaviour

- **Time:** `btime` / `wtime`, `binc` / `winc`, `byoyomi`, `movetime`,
  `nodes` and `infinite` are supported. It uses the byoyomi and increment
  plus 1/40 of the main time, less 0.3 s. A bare `go` with no limit at all
  thinks for 10 s.
- **`go ponder`** thinks until `ponderhit` or `stop` and then answers; it
  does not carry on with the clock.
- **Illegal positions:** every move in `position … moves …` is checked. If
  one is illegal it says so in `info string` and answers `go` with
  `bestmove resign`, rather than play on from a different position.
- **`bestmove win`** is sent when the side to move can declare 入玉
  (27-point rule, as in the app).
- **`go mate`** answers `checkmate notimplemented`.
- One thread by default, unlike the app. With two threads, or a temperature
  above 0, equal positions can get different moves.

## Playing against the phone

`tools/usi_match.py` plays the PC's engine against the phone over the USB
cable, and prints every move with its time. Two targets:

**The engine on the phone** measures the bare AI at real phone speed:

```bash
(cd native/usi_engine && ANDROID_NDK_HOME=~/Android/Sdk/ndk/30.0.16248370 \
 cargo ndk --platform 24 -t arm64-v8a build --release)
adb shell mkdir -p /data/local/tmp/usi
adb push native/usi_engine/target/aarch64-linux-android/release/seishin_usi \
 models/nnue_kp256.nnue /data/local/tmp/usi/
tools/usi_match.py engine
```

**The running app** plays the character chosen in the app, with its moods,
opening book and thinking time. The debug link
(`scripts/debug/DebugLink.gd`) takes USI moves on port 47200, on the
phone itself only. It works in debug builds, and only after it is
switched on; restart the game screen afterwards:

```bash
adb shell run-as org.seishingakuen.shougibu touch files/debug_link   # on
adb shell run-as org.seishingakuen.shougibu rm files/debug_link      # off
tools/usi_match.py app    # with a game open on the phone
```

It starts a new game, so the one on the board is lost, and the result
counts in 戦績 like any other. The human must be 先手. On the PC, start the
app with `-- --debug-link` and add `--local`.

The app runs the game, so the link is not USI itself, only USI moves. The
messages are listed at the top of `DebugLink.gd`. A release build contains
the script but never starts it.

## Why a separate crate

It compiles `shogi_core`'s source files directly (`#[path]`), so it cannot
drift from what the app plays. Adding a second crate type to `shogi_core`
would have been shorter, but Cargo then skips LTO for the library the app
ships.
