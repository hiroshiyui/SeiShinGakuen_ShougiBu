# Architecture

How the pieces fit and why. Audience: a contributor about to modify code.

## Scope

Covers runtime layering, data flow for a single move, and where to
extend. Does *not* cover the training pipeline (that lives in
[ShogiDojo](../../ShogiDojo/)) or Android export mechanics (see
[`android-build.md`](./android-build.md)).

## Invariants

The system must preserve these properties. Every phase of the roadmap
is in service of them.

1. **Rule correctness.** Every applied move must be legal under 本将棋
   rules: geometry, no self-check, 二歩, 打ち歩詰め, must-promote for
   dead pieces. Tested by
   [`native/shogi_core/src/tests.rs`](../native/shogi_core/src/tests.rs)
   and
   [`scripts/tests/rules_tests.gd`](../scripts/tests/rules_tests.gd).
2. **The two rule implementations agree.** The engine has its own board
   and move generator, separate from `rules.rs`. Every move it returns is
   checked against our own legal moves, and `engine.rs` has a test that
   compares both on random games.
3. **Main thread never blocks on the AI.** The search runs on a Godot
   `Thread`; GameController polls `is_alive()` per-frame.
4. **Single-APK ship, no server.** Network + fonts + native library are
   all packed into the APK, and nothing at runtime depends on the
   internet. The only network traffic is 通信対戦 between devices on
   the same LAN (see "通信対戦 (LAN play)" below).

## Layers

```
┌─────────────────────────────────────────────────────────────┐
│ UI  — GDScript                                              │
│      scenes/MainMenu.tscn, scenes/SettingsScreen.tscn,      │
│      scenes/CharacterPicker.tscn, scenes/Main.tscn,         │
│      scenes/MoveHistoryDialog.tscn (in-game 棋譜),          │
│      scenes/KifuLibrary.tscn + scenes/KifuReviewer.tscn     │
│      (棋譜検討 — saved-game library + replayer)             │
│      scripts/MainMenu.gd, scripts/SettingsScreen.gd,        │
│      scripts/CharacterPicker.gd,                            │
│      scripts/MoveHistoryDialog.gd,                          │
│      scripts/KifuLibrary.gd, scripts/KifuReviewer.gd,       │
│      scripts/game/GameController.gd                         │
│      scripts/game/{BoardView,HandView,Square}.gd            │
│      scripts/autoload/Settings.gd (session + save/resume,   │
│      safe_area_insets, NOTIFICATION_WM_GO_BACK_REQUEST →    │
│      ui_cancel synth)                                       │
│      scripts/autoload/SoundManager.gd                       │
│      scripts/autoload/SceneTransition.gd (fade-to-black     │
│      between top-level scenes; owns the only                │
│      change_scene_to_file call)                             │
│      scripts/CharacterProfile.gd + .tres data under         │
│      assets/characters/{teachers,students}/                 │
└────────────────────────┬────────────────────────────────────┘
                         │  FFI: #[godot_api] methods on
                         │  ShogiCore (RefCounted). Moves are
                         │  Dictionary {from, to, promote} or
                         │  {drop_kind, to}; packed move log is
                         │  a PackedInt32Array (one i32/move).
┌────────────────────────┴────────────────────────────────────┐
│ Native core — Rust (cdylib via gdext 0.5.5)                 │
│      native/shogi_core/src/                                 │
│        lib.rs       ShogiCore class, #[func] API surface    │
│        board.rs     mailbox [Option<Piece>; 81] + hands +   │
│                     reversible LogEntry stack               │
│        movegen.rs   step + ray tables, must-promote pruning │
│        rules.rs     check, legal filter, mate, sennichite,  │
│                     jishogi                                 │
│        sfen.rs      parse + serialize + position_key        │
│        kifu.rs      LogEntry → 棋譜 string + KIF emit /     │
│                     parse + per-move i32 pack/unpack        │
│        mate.rs      mate solver for 詰将棋                  │
│        engine.rs    the game's use of dojo_engine: one move │
│                     at a strength, or rated candidate moves │
│        cores.rs     fast-core detection for search threads  │
└────────────────────────┬────────────────────────────────────┘
                         │  dojo_engine::search(position, …)
┌────────────────────────┴────────────────────────────────────┐
│ Engine — dojo_engine (Rust, no dependencies)                │
│      native/dojo_engine/  copied from ShogiDojo by          │
│      tools/sync_dojo_engine.sh; never edited here           │
│      alpha-beta search, `yaneuraou` profile                 │
│      models/nnue_kp256.nnue (0.9 MB, K-P type NNUE)         │
└─────────────────────────────────────────────────────────────┘
```

Only two hard lines: GDScript ↔ Rust (via gdext FFI) and `engine.rs` ↔
`dojo_engine` (positions cross as USI text, moves come back as USI).
Everything inside each layer is free to refactor. Why this engine:
[ADR-0015](./adr/0015-dojo-engine-nnue.md).

### How the engine is used

- **Strength** is a number of positions to search (`nodes`) plus a
  `temperature`. At temperature 0 the best move is played. Above it, the
  engine (`search_loosely`) rates the 8 best moves with small searches of
  their own and one is drawn at random, better moves more often. The temperature is in pawns:
  at 1.0, a move one pawn worse is drawn about a third as often.
- **Win rates** come from the score: `sigmoid(centipawns / 600)`, the
  scale the network was trained with.
- **Hints and analysis** use `ShogiCore.suggest_moves`, which rates every
  move it returns by a search of its own, because the engine itself
  reports only its best move.
- **Threads:** at most 2, on the fast cores. Each needs about 91 MB, and
  the shared table 64 MB, so a game holds about 250 MB. The memory is
  released when a game ends or the app goes to the background.

## Data flow: one move

```
Square._gui_input(touch)                                  — UI tap
  └─> BoardView.square_tapped signal
      └─> GameController._on_board_tapped(file, rank)
          ├─> Rules.legal_moves_from(...) via FFI         — highlight
          │   └─> BoardView.show_move_hints([...])
          └─> (second tap) GameController._handle_board_target
              └─> ShogiCore.apply_move(dict)              — mutate state
                  ├─> Board::apply_board_move / apply_drop
                  └─> tag_last_move(was_check, position_key_after)
              └─> Settings.save_game(sfen)                — persist
              └─> GameController._maybe_start_ai_turn()   — schedule AI
                  └─> Thread.start(core.think)
                      └─> Engine::think (engine.rs)
                          ├─> dojo_engine::search         — best move
                          │   or search_loosely           — if temperature > 0
                          └─> checked against rules.rs
                      └─> returns best Move dict
                  └─> _process polls is_alive()
                      └─> Thread.wait_to_finish()
                      └─> GameController._commit_move(ai_move)
                          └─> (same path as human commit above)
```

Leaving the game, resigning or restarting must join the search thread
first. `_join_workers` therefore requests its `SearchStop`, a small object
shared with the search, which then ends within a few milliseconds. It is
separate from `ShogiCore` because any call to a core waits for its search.

## Opponent expressions

The opponent's avatar strip, between their 持ち駒 row and the board, is
not static; `GameController`
picks one of the six portraits in the character's `portrait_dir`:

| Moment | Expression |
|---|---|
| AI is searching (or pausing on a book move) | `thinking` |
| Player just gave check or took a 飛 / 角 (龍 / 馬) | `worried` for 0.9 s, then `thinking` |
| AI has moved | `happy` / `worried` / `neutral` from its mood |
| Game over | `victory` / `defeat`, `neutral` on a draw |
| 待った / 新規対局 | `neutral` |

The mood is a running blend (weight 0.6 on the newest move) of
`ShogiCore.last_think_win_rate()` — the search-backed win rate of the
move `think` just returned, from the AI's point of view. At or
above 62 % the face is happy, at or below 38 % worried. A move that
gives check lifts a neutral face to happy. Opening-book moves carry no
evaluation and leave the mood unchanged.

Swaps cross-fade over 0.25 s through an overlay copy of the portrait
node (instant when アニメーションを減らす is on). The 対局終了 dialog
repeats the victory / defeat portrait at 220 px, because the modal
blur hides the avatar strip behind it.

While the AI thinks, `ThinkingGlow` draws a gold border around the
portrait that swells and fades like a slow tide, and ripples that spread
from it (`assets/shaders/thinking_glow.gdshader`). It lies behind the
whole layout, so the ripples pass under the 持ち駒 row and the board. It follows the visibility of
the 思考中 label, so it covers the whole turn including the pause before
the move. With アニメーションを減らす on it is a still border.

加藤先生 gets the same effect while she looks for hints: her thinking face
covers the icon on her button, and the button reads 「先生が考え中…」. Here
the effect lies over the layout, because the button would hide it. In the
対局終了 dialog she has it while she prepares her comment, then a calm face
when the comment is ready.

Each `CharacterProfile.lines` holds short spoken lines per moment:
`start`, `check` (the character gives check), `lose_piece` (loses a
飛 / 角), `win` and `lose`. The first three show in a comic balloon above the portrait, over the 持ち駒 row, for
3.5 s; `win` and `lose` appear in the 対局終了 dialog instead. Resuming a
game skips `start`, 待った clears the current line, and draws or 投了
have no closing line.

## Player avatars

The player picks one of 16 student portraits (`Settings.AVATAR_IDS`,
`assets/characters/player_avatars/<id>.webp`) to stand for themselves.
`AvatarPicker` (`scenes/AvatarPicker.tscn`) opens once on the first
launch that has it (`Settings.avatar_prompted`; 「あとで」 skips) and
from 設定; the id is saved as `[player] avatar` in `prefs.cfg`, and
"" means none. Ids are a fixed list rather than a directory scan
because an exported PCK holds only the `.webp.import` remaps, and
because a peer-sent id is checked against it before it becomes a path.

In game, `PlayerStrip` sits between the board and the player's 持ち駒
row, mirroring the opponent strip on the other side: portrait at 96 px
with rounded corners (`RoundedPortrait`, which owns its shader
material) and a name under it, as the opponent strip has the
character's name under theirs. Against the AI it shows only when an avatar is
picked, labelled あなた; in 通信対戦 it always shows the player's name
and side. 人対人 on one device has no strip. In 通信対戦 each side's
`hello` carries its avatar id, so the peer's portrait fills the
opponent strip; a peer on an older version sends none and gets no
portrait slot.

The player speaks too, in a balloon under their strip (tail up):
`start` (first; the opponent answers 1.5 s later), `check` when they
give check, `lose_piece` when they lose a 飛 / 角, and a `win` / `lose`
line under the opponent's in the 対局終了 dialog. Lines come from one
of two `SpeechBank`s by the avatar's style
(`player_avatars/voice_male.tres`, `voice_female.tres`, written in the
gendered speech of Japanese role language) via `Settings.avatar_voice`.
They are shown on this device only and never sent to a 通信対戦 peer.

### Player expressions

Each avatar has the same six portraits as an opponent, `<id>.webp`
(neutral) and `<id>_<expr>.webp` beside it for `thinking`, `happy`,
`worried`, `victory` and `defeat` (`Settings.avatar_path`). A missing
one falls back to neutral (`_avatar_texture`). Swaps cross-fade like the
opponent's, through a `RoundedPortrait` overlay so the corners match.

| Moment | Player (vs. AI) | Player and peer (通信対戦) |
|---|---|---|
| Opponent's face changes | the mirror of it: `happy` ↔ `worried`, `victory` ↔ `defeat`, anything else `neutral` | — |
| 加藤先生 is searching for hints | `thinking`, then back to the mirror | — |
| A move gives check or takes a 飛 / 角 (龍 / 馬) | (follows the AI's mood) | mover `happy`, the other `worried`, for 1.8 s |
| Otherwise, after a move | (follows the AI's mood) | player `neutral`; peer `thinking` on its turn |
| Game over | mirror of `victory` / `defeat` | `victory` / `defeat` by result, `neutral` on a draw |
| 待った / 新規対局 (再戦 in 通信対戦, which has no 待った) | `neutral` | player `neutral`, peer `thinking` on its turn |

通信対戦 has no evaluation to read a mood from, hence the event-driven
reactions (`_lan_react`). Each device draws both faces itself from the
peer's avatar id in `hello`; no expression is sent over the wire.

### Generating the portraits

`tools/gen_avatars.py` drives FLUX.3 Image Klein through a local
ComfyUI. The neutral portraits are prompted per avatar (`AVATARS`), with
two shipped opponent portraits as style references, and recorded in
`ACCEPTED`. `--variants` renders the five expressions from each
accepted neutral, worded per temperament (`TEMPERAMENT`,
`VARIANT_WORDING`) and guarded by `KEEP_ACCESSORY`, `VARIANT_NOTES`,
`LINE_QUALITY` and a skin-drift check. Many shipped expressions are
`--edit`s instead, either of a variant or of the neutral portrait: a
targeted change to the mouth, eyes or brows works far more reliably
than re-rolling a long prompt. `ACCEPTED_VARIANTS` lists the file chosen
for each expression, and `--install-variants` encodes them to WebP
(existing files are kept unless `--force`).

boy-03's dark-tinted glasses are an assistive device for his
amblyopia: his lenses stay opaque and his eyes are never drawn or
emphasised, so all his expressions are edits of his neutral portrait
that change only his brows, mouth and cheeks.

Godot imports a new `.webp` losslessly by default. Every avatar's
`.import` must be switched to `compress/mode=1`, `lossy_quality=0.85`,
which `characters_tests.gd` checks along with all six files existing.

## 詰将棋

`scenes/TsumeShogi.tscn` (`scripts/TsumeShogi.gd`) is a self-contained
screen: its own `ShogiCore`, the shared `BoardView` / `HandView`, and
the same two-tap input flow as the main game, without AI, clocks or
kifu.

- **Problems** are `{sfen, plies}` entries in `assets/tsume.json`,
  always with the attacker as 先手. No solution is stored.
- **Judging** is done by the Rust mate solver (`mate.rs`). After each
  player move the screen calls `tsume_defense(plies_left)`: `mate`
  solves the problem, `continue` returns the defender's longest reply
  to play, `escaped` / `not_check` mark the move wrong and the problem
  resets. Because the solver decides, alternative mating lines within
  the stated length are accepted. ヒント asks `tsume_first_move`.
- **Generation** is offline: `tools/gen_tsume.gd` plays policy-sampled
  games and keeps positions where `tsume_solve` finds a forced mate in
  1 / 3 / 5 with a unique first move. A small node budget keeps it fast
  and biases the set toward mates a phone re-verifies instantly.
  `sfen_flipped()` turns a 後手-attacks position around.
- **Progress** (`Settings.tsume_solved`, `tsume_plies`) lives in
  `prefs.cfg`, keyed by the position part of the SFEN.

The file must be listed in `export_presets.cfg`'s `include_filter`,
like the opening book — Godot does not export stray JSON by default.

## Review mode and the kifu library

Two flows render historical positions on the board without disturbing
the live game: the in-game 棋譜 dialog and the standalone 棋譜検討
viewer. Both use the same trick — a *separate* `ShogiCore` instance
plays the role of the renderer's data source.

```
GameController                       KifuReviewer
  ├─ _core            (live)           └─ _core    (private — never live)
  └─ _review_core     (scratch,           apply_packed(prefix) on every
     populated by                         prev/next/first/last tap
     apply_packed(prefix)
     on row-tap)

_active_core() → _review_core if reviewing else _core
                  ^ used by every render; mutations always target _core
```

The packed prefix comes from `kifu::pack_log` — one i32 per move
(drop bit + from sq + to sq + promote flag). `apply_packed` resets to
the starting position and replays each move with sennichite + check
tags, so the scratch core is self-consistent at any ply (legal-move
queries, repetition detection, current-side-to-move all work).

**KIF files** are written by `kifu::to_kif(board, sente, gote,
started_at, terminator, result)`. GameController calls it from two
places: the mid-game 棋譜 dialog's 保存 button (empty terminator →
`中断`, no result) and `_end_game` / the resignation path, which
auto-save every finished game with the proper closing line (詰み /
千日手 / 持将棋 / 入玉勝ち / 投了) plus a `結果：` header holding the
condensed outcome ("詰み 先手の勝ち"). KifuLibrary parses only that
header plus the move count to build its rows, so it never needs a
`ShogiCore`; files lacking the header get a winner derived from the
closing line and ply parity.

KifuReviewer additionally **analyses the game** on demand: for each
ply it rates the best move and, when another move was played, the
position after that move (`KifuAnalyzer`, 150,000 positions each, at most
2 s) → compares the two win rates → classifies as 好手 / neutral /
疑問手 / 悪手 by the difference.
The recommended move (`top[0]`) is rendered to a kifu string while
the scratch core is still at the pre-move position so `piece_at(from)`
returns the right kanji.

KIF on disk uses `kifu::to_kif` (header + per-move lines + 中断) for
export and `kifu::parse_kif` (tolerates Kifu-for-Windows time
annotations + 不成 + 同　 + 中断/投了/詰み terminators) for round-trip
loading. Saved games persist under `OS.SYSTEM_DIR_DOCUMENTS,
shared_storage=false` — see [ADR-0009](./adr/0009-kif-library-app-private-storage.md).

Background on why review mode keeps a separate core instead of
rewinding `_core` in place: [ADR-0008](./adr/0008-review-mode-scratch-core.md).

## 通信対戦 (LAN play)

Two copies of the game on one local network play each other over a
direct TCP connection; there is no server. See
[ADR-0012](./adr/0012-lan-play.md).

- [`scripts/net/LanDiscovery.gd`](../scripts/net/LanDiscovery.gd) —
  two discovery paths feeding one list: a JSON beacon broadcast on UDP
  47123 about once a second (hosts expire after 4 s of silence), and
  mDNS / DNS-SD `_seishinshogi._tcp` through the Rust `LanMdns` class
  ([`lan_mdns.rs`](../native/shogi_core/src/lan_mdns.rs), `mdns-sd`
  crate; hosts stay until withdrawn). On Android it holds a
  `WifiManager.MulticastLock` via Godot's Java bridge while running.
- [`scripts/autoload/NetSession.gd`](../scripts/autoload/NetSession.gd)
  — an autoload, so the connection outlives the lobby → game scene
  switch. The host listens on TCP 47124, or the next free port of ten. One JSON object per line (`hello`, `start`, `move`, `sync`,
  `resign`, `declare`, `abort`, `rematch`, `ping`, `error`). Before `hello` nothing else is accepted (5 s deadline); `hello` carries the device name and, optionally, the player's avatar id, kept only if it is in `Settings.AVATAR_IDS`; `start` carries a resume token that a reconnecting guest must present. After a game the connection stays open for 再戦; when both ask, the host starts the next game with the sides swapped. Keeps the
  game's USI move list, which is the source of truth for resyncing
  after a reconnect (60 s window; the longer list wins).
- [`scripts/NetworkLobby.gd`](../scripts/NetworkLobby.gd) — host /
  browse / connect states; switches to `Main.tscn` on `game_started`.
- `GameController` — `_lan` is set when `NetSession.in_game` is true
  at `_ready`. It blocks input on the peer's turn, sends each local
  move after `apply_move` succeeds, and runs every received move
  through `ShogiCore.usi_to_move` + `is_legal_move` before
  `_commit_move`. LAN games never write the 続きから save.

Test with `scripts/tests/net_tests.gd` (two sessions over loopback) and
`tools/lan_peer_bot.gd` (a headless random-move opponent for a phone).

## Extension points

**Where new features are expected to land:**

- **New UI scene** — add `.tscn` under `scenes/`, its script under
  `scripts/`. Wire from MainMenu or add to the VBoxContainer in
  `scenes/Main.tscn`. For fullscreen scenes attach
  [`scripts/SafeAreaLayout.gd`](../scripts/SafeAreaLayout.gd) to a
  full-rect `Control` child — it auto-applies `Settings.apply_safe_area_to(self)`
  on `_ready` and on viewport resize, so per-scene boilerplate stays
  in `Settings`.
- **New dialog** — use a built-in `AcceptDialog` / `ConfirmationDialog`
  and call [`ModalBlur.attach()`](../scripts/ModalBlur.gd) on it. That
  adds the blurred backdrop, draws the framed title panel, and applies
  [`DialogStyle`](../scripts/DialogStyle.gd) (content-sized box; button
  size comes from the theme). For an irreversible "yes", also call
  `DialogStyle.prefer_cancel()`. A screen with an `OptionButton` wires
  [`BackGuard`](../scripts/BackGuard.gd) into its back handler.
- **New screen with a board** — size it with
  [`BoardFit.side()`](../scripts/game/BoardFit.gd) on `_ready` and
  `viewport.size_changed`. It measures the Layout's rows, so adding or
  showing a row needs no constant to update.
- **New Rule** — extend
  [`native/shogi_core/src/rules.rs`](../native/shogi_core/src/rules.rs).
  Add a test in `tests.rs`. The engine has its own copy of the rules, so
  the cross-check in `engine.rs` must still pass.
- **New ShogiCore API** — add `#[func]` to
  [`lib.rs`](../native/shogi_core/src/lib.rs). Moves cross the boundary
  as an untyped `VarDictionary` (godot-rust 0.5's name for Godot's
  `Dictionary`) keyed by string; integer `Kind` passes through (our
  `Kind` enum discriminants match GDScript's `Piece.Kind`).
- **Switching to another top-level scene** — call
  `SceneTransition.go_to("res://scenes/X.tscn")`, never
  `get_tree().change_scene_to_file` directly. The autoload fades to
  black, swaps the scene, waits two frames for the new screen to lay
  out, and fades back in; it swallows input during the fade and
  ignores re-entrant calls. `Settings.reduce_motion` turns it into an
  instant cut. Disable the triggering button first so a double-tap
  before the overlay appears can't start two switches.
- **Persistent session state** — add to
  [`scripts/autoload/Settings.gd`](../scripts/autoload/Settings.gd) and
  serialise alongside `save_game` / `load_saved_game`.
- **New AI opponent character** — author a `.tres` under
  `assets/characters/{teachers,students}/<id>.tres` instantiating
  [`CharacterProfile`](../scripts/CharacterProfile.gd). The profile's
  own `nodes` / `temperature` drive the search (`Settings.ai_dials()`);
  `level: 1..8` is for ordering and the fallback ladder in
  `Settings.LEVEL_PARAMS`. An optional `moods` array of
  `{weight, nodes, temperature}` is rolled per AI move so a weak
  character can occasionally play a sharp move — see ADR-0011.
  `book_temperature` lets a character who always plays the best move (Lv 8)
  still vary her opening-book moves.
  A mid-range phone (Nokia G50) searches about 590,000 positions a
  second, so Lv 1–7 answer almost at once and only Lv 8 is limited by
  time. How `nodes` is matched to each level's strength is in
  [`usi-engine.md`](./usi-engine.md). The search also stops
  at `CharacterProfile.time_limit_ms()`, level + 2 seconds (9 s for a
  mood that searches deeper than the baseline), scaled by the player's
  AI の考慮時間 setting (`Settings.THINK_TIMES`). `AiBenchmark.gd`
  measures the device and recommends one of those settings.
  Drop portraits in the character's `portrait_dir` keyed by expression
  name: `neutral.webp` is required; `thinking` / `happy` / `worried` /
  `victory` / `defeat` fall back to neutral when missing, though
  `characters_tests.gd` expects all six. `GameController` swaps them
  on the opponent strip as the game unfolds (see "Opponent
  expressions" below). The variants are generated from the neutral
  portrait with `tools/gen_portrait_variants.py` (FLUX.2 through a
  local ComfyUI); import them as lossy WebP like the existing ones.
  The picker scans the directory at startup via
  `Settings.list_characters()` — no scene edits needed.
- **Improving the search or the network** — in ShogiDojo, not here. Then
  run `tools/sync_dojo_engine.sh` and check the levels again (a stronger
  engine makes every level stronger).
- **New UI font** — subset pipeline in
  [`tools/build_font_subsets.py`](../tools/build_font_subsets.py); add
  the `-full.otf` / `-full.ttf` original under `assets/fonts/`, keep the
  subset under the canonical filename, and add a `subset(...)` call to
  the script. The script re-scans strings automatically. Current roles:
  Fude Goshirae = piece kanji, Noto Serif JP = body text / buttons,
  M PLUS 2 = secondary labels, Mochiy Pop One = title / screen
  headings / opponent name.
- **New or changed sound effect** — edit the script, not the `.wav`.
  [`tools/gen_sounds.py`](../tools/gen_sounds.py) synthesises `click`,
  `move` and `capture` from formulas.
  [`tools/gen_midi_sounds.py`](../tools/gen_midi_sounds.py) plays
  `promote`, `check` and `checkmate` from short MIDI scores through
  TiMidity++ with the FluidR3 GM soundfont (MIT, see
  `assets/sounds/LICENSE-FluidR3.txt`). Both give the same files on
  every run, so commit the `.wav` and its `.import` together with the
  script. `SoundManager.play("<name>")` loads
  `assets/sounds/<name>.ogg` or `.wav`, and looks for `.ogg` first.
- **New or changed theme music** — the scores are in
  [`tools/gen_music.py`](../tools/gen_music.py), which renders
  `assets/music/<track>.ogg` with the same soundfont, and saves the score
  as `<track>.mid` (not in the APK). The `.import` file
  needs `loop=true` and the `loop_offset` that the script prints.
  `SoundManager.SCENE_MUSIC` says which scene plays which track; code can
  also ask for one with `play_music()`, as `GameController._end_game` does
  for the `game_over` jingle, which keeps `loop=false`. 通信対戦 has no
  music, in the lobby or in the game, because the players sit together.
  `Settings.music_enabled` (音楽) turns music off apart from the sound
  effects, and `Settings.music_volume` sets the volume of the `Music` bus,
  which `SoundManager` creates; fades move the player's own volume. The `/compose-theme-music` skill has the whole procedure.
- **New visual asset (ComfyUI output, illustrations, icons)** — drop
  under the folder that matches its role: `assets/backgrounds/` for
  gutter / full-screen decoration, `assets/ui/` for button/icon art,
  `assets/branding/` for title/splash/logo, `assets/textures/` for
  board or piece surfaces, `assets/characters/{teachers,students}/`
  for 将棋部 character portraits. Each character is a `.tres`
  ([`CharacterProfile`](../scripts/CharacterProfile.gd)) named
  kebab-case after its `id`
  (`assets/characters/teachers/katou-sensei.tres`,
  `assets/characters/students/nakamura-alice.tres`) plus a sibling
  directory of the same name holding portraits keyed by expression
  (`katou-sensei/neutral.webp`, optionally `thinking.webp`,
  `happy.webp`, etc. — missing files fall back to neutral). Prefer `.webp` for AI-generated imagery
  (smaller APK at equivalent quality) — reserve `.png` for pixel-art
  UI with hard edges. Keep source resolution reasonable (≤1024 px long
  edge for UI, ≤2048 px for full-screen backgrounds) since APK size
  grows fast: the current 43 MB is dominated by assets, not code.
  Commit both the image and its Godot-generated `.import` sidecar.
  A full-screen background that should rotate goes into a
  [`BackgroundSet`](../scripts/BackgroundSet.gd) `.tres` (paths plus
  optional weights) instead of the scene: scenes attach
  [`RandomBackground.gd`](../scripts/RandomBackground.gd) to their
  `BackgroundImage` and point it at the shared set, so adding an image
  means editing one list, and only the picked image is loaded.
  Each scene sets `shuffle_backgrounds` on that node: when on, the last
  two picks from the set are skipped (remembered until the app closes). If
  an asset is reference / work-in-progress and shouldn't ship, place
  it under a leading-underscore prefix (`assets/_wip/…`) and add the
  pattern to `export_presets.cfg`'s `exclude_filter`, same pattern
  already used for `*-full.otf`.

**Where you should not be adding code:**

- `scripts/game/Piece.gd` — slimmed to a UI-label namespace. Piece
  state lives in Rust.
- `scripts/tests/*` — test harness, not game code. Add rule tests in
  `native/shogi_core/src/tests.rs` instead.
- Anything that assumes the AI runs synchronously on the main thread.
