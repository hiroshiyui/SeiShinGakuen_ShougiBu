# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

**清正学園将棋部** — a mobile Shogi (本将棋) game for Android. Godot 4.7.2
Mobile renderer, Rust GDExtension for rules + AI: ShogiDojo's alpha-beta
engine with a K-P type NNUE network. Vs. an on-device AI, or human vs.
human on the same LAN (通信対戦, no server); never contacts the internet.

Read [`ROADMAP.md`](./ROADMAP.md) before planning new work — phase
ordering and "shipped differently" notes under each completed phase are
the canonical log of what the code actually does.

## Current architecture (live)

Two-layer with a narrow FFI:

- **GDScript** (`scripts/`, `scenes/`) — UI, input, scene graph, turn
  orchestration, search Thread management.
- **Rust GDExtension** (`native/shogi_core/`, cdylib loaded via
  `addons/shogi_core.gdextension`) — owns: board / hands /
  move log, move generation, rule enforcement (check, 二歩, 打ち歩詰め,
  千日手 incl. perpetual-check variant, 入玉 detection), SFEN parse +
  serialize, 詰将棋 mate solver, and `engine.rs`, the game's use of
  `native/dojo_engine/` (alpha-beta search, up to 2 threads on the fast
  cores, see ADR-0015).

The same Rust crate is compiled for desktop dev
(`x86_64-unknown-linux-gnu`, host-linked), Android
(`aarch64-linux-android`), and the shipped Linux x86_64 AppImage
(built in a glibc-2.31 container — see `docs/linux-build.md`).

Full walkthrough: [`docs/architecture.md`](./docs/architecture.md).
Decisions with rationale: [`docs/adr/`](./docs/adr/).

## External dependencies

- **Godot engine:** `~/.local/bin/Godot_v4.7.2-stable_linux.x86_64`.
- **AI engine and network:** `native/dojo_engine/` and
  `models/nnue_kp256.nnue` (0.9 MB) are copies from **ShogiDojo**
  (`/home/yhh/MyProjects/ShogiDojo/`), same author. **Never edit them
  here**: change them in ShogiDojo, commit there, then run
  `./tools/sync_dojo_engine.sh` and check the strength of the levels
  (`docs/usi-engine.md`). `shogi_core` uses the engine's `yaneuraou`
  profile. The network is read through Godot's `FileAccess`, so it works
  from inside the APK.
- **Android NDK 30.0** at `~/Android/Sdk/ndk/30.0.16248370`, used
  through `cargo-ndk` for Android builds.

## Commands

Godot is not on PATH — always invoke by full path.

```bash
# Open editor
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 --editor --path .

# Headless smoke run
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 --headless --quit-after 60 --path .

# GDScript tests (rules via FFI)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/rules_tests.gd

# GDScript tests (character roster + profile validity)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/characters_tests.gd --path .

# GDScript tests (save/resume + prefs + atomic model copy)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/persistence_tests.gd --path .

# GDScript tests (opening book content sanity — every USI legal etc.)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/opening_book_tests.gd --path .

# GDScript tests (詰将棋 set — every problem re-solved by the mate solver)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/tsume_tests.gd --path .

# GDScript tests (通信対戦 — loopback host/guest, reconnect, discovery)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/net_tests.gd --path .

# GDScript tests (swipe-to-scroll and taps on every scrolling screen)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/scroll_tests.gd --path .

# GDScript tests (random background rotation — no recent repeats)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/background_tests.gd --path .

# GDScript tests (game screen — last-move marker, status line)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/game_screen_tests.gd --path .

# GDScript tests (theme music — which screen plays what, 音楽 switch, loop)
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://scripts/tests/music_tests.gd --path .

# Headless random-move LAN opponent for testing against a phone
# (`-- host`, `-- join`, or `-- join addr=<phone ip>`; add `drop` to
# test the reconnect, `rematch` to ask for 再戦 after each game,
# `mdns-only` to host without the broadcast beacon, `name=<text>` to
# show a name other than "Bot", `avatar=<id>` to show a portrait,
# e.g. `avatar=girl-03`). firewalld blocks
# mDNS (UDP 5353), UDP 47123 and TCP 47124-47133.
~/.local/bin/Godot_v4.7.2-stable_linux.x86_64 \
  --headless -s res://tools/lan_peer_bot.gd --path . -- host
```

Rust:

```bash
# Desktop dev build + deploy
cargo build --release --manifest-path native/shogi_core/Cargo.toml
# Copy then rename: overwriting in place crashes an open editor
cp native/shogi_core/target/release/libshogi_core.so \
   native/bin/linux/x86_64/libshogi_core.so.tmp
mv -f native/bin/linux/x86_64/libshogi_core.so.tmp \
      native/bin/linux/x86_64/libshogi_core.so

# Unit + perft tests
cargo test --manifest-path native/shogi_core/Cargo.toml

# Android cross-compile — see docs/android-build.md
(cd native/shogi_core && \
 ANDROID_NDK_HOME=~/Android/Sdk/ndk/30.0.16248370 \
 cargo ndk --platform 24 -t arm64-v8a \
 --output-dir ../../native/bin/android build --release)
```

USI engine for desktop GUIs and engine matches (dev tool, not shipped;
reuses `shogi_core/src` via `#[path]`) — see
[`docs/usi-engine.md`](./docs/usi-engine.md):

```bash
cargo build --release --manifest-path native/usi_engine/Cargo.toml
```

Font subsets (re-run after touching UI strings):

```bash
./tools/build_font_subsets.py
```

Sound effects (never add borrowed samples: change the script and re-run
it). click / move / capture are synthesised; promote / check / checkmate
are MIDI scores played by TiMidity++ with the MIT-licensed FluidR3 GM
soundfont (needs numpy, `timidity`, `fluid-soundfont-gm`):

```bash
./tools/gen_sounds.py && ./tools/gen_midi_sounds.py
```

Theme music (scores in the script, same soundfont, plus ffmpeg; writes
`assets/music/<track>.ogg` for the game and `<track>.mid` as the score; the
`/compose-theme-music` skill covers writing, checking and wiring a track):

```bash
./tools/gen_music.py
```

APK export: [`docs/android-build.md`](./docs/android-build.md).

Linux x86_64 AppImage (needs podman):

```bash
./tools/build_all.sh --linux --skip-apk --skip-android --skip-desktop
```

Details and gotchas: [`docs/linux-build.md`](./docs/linux-build.md).

## Conventions

- LF line endings, UTF-8, enforced via `.gitattributes` + `.editorconfig`.
- `.godot/`, `/build/`, `/android/`, `native/**/target`, `native/bin/`,
  and keystores are gitignored — see `.gitignore`.
- Piece orientation: 先手 bottom / upright, 後手 top / rotated 180°
  (per-Square rotation in `Square.gd`).
- Piece kanji render in `Fude Goshirae` via a per-node theme override in
  `Square.gd`; everything else inherits `assets/themes/ui.tres` which
  uses Noto Serif JP.
- Fonts live in-repo twice: `<name>-full.otf` (source, excluded from
  APK by `export_presets.cfg`'s `exclude_filter`) and `<name>.otf`
  (subset, shipped).
- Asset folders under `assets/` are organised by purpose, not by
  filetype: `textures/` (piece + board wood grain), `backgrounds/`
  (gutter / full-screen decoration), `ui/` (icons, buttons),
  `branding/` (title / splash / logo), `characters/{teachers,students}/`
  (将棋部 character portraits), `sounds/`, `music/`, `fonts/`, `themes/`.
  Prefer `.webp` for photographic / AI-generated imagery (smaller APK
  than PNG at equivalent quality); use `.png` only when lossless edges
  matter (pixel-art icons). Commit the source image *and* its Godot
  `.import` sidecar. Set `compress/mode=1` and `compress/lossy_quality=0.85`
  for a lossy `.webp`: Godot's default is lossless and up to ten times
  larger. `tools/check_texture_imports.py` checks this in every build.

## When working here

- **Android-only gotchas** are collected in
  [`docs/android-gotchas.md`](./docs/android-gotchas.md) —
  orientation-as-int, touch-event double-fire,
  `include_filter` for the AI network, reading `res://` from native code, etc. Grep there before
  debugging a platform-specific issue.
- **`tools/fixtures/fixtures.bin` is unused but must stay**, because the
  F-Droid recipe lists it under `scandelete` and F-Droid's build fails when
  a listed file is missing. See `tools/fixtures/README.md`.
- **The ROADMAP's "Open Questions"** section logs settled
  decisions (no telemetry; UI string centralisation deferred) and
  flags any still open. Distribution is settled: F-Droid (built from source by
  F-Droid, updated automatically from release tags) plus the signed
  APK on GitHub Releases and itch.io; no Play Store. Don't invent
  answers — surface the question.
- **New UI strings must round-trip through the font subset script.**
  `tools/build_font_subsets.py` walks `scripts/`, `scenes/`, and
  `assets/` (filtered to text suffixes — `.gd`, `.tscn`, `.tres`, etc.)
  for Japanese characters. If you add text via code composition
  (`"... %s" % x`) make sure the injected characters are in its
  safety-list.
- **Fullscreen scenes use `SafeAreaLayout`.** New top-level scenes
  should attach `scripts/SafeAreaLayout.gd` to a full-rect `Control`
  child rather than calling `Settings.apply_safe_area_to(...)` from
  `_ready` by hand — the script does the inset + viewport-resize
  wiring once. `MainMenu`, `SettingsScreen`, `Credits`, `KifuLibrary`,
  and `KifuReviewer` all use it. `GameController` and `CharacterPicker`
  intentionally still roll their own because their inset math is
  intertwined with board-sizing / custom display calculations.
- **Dialogs, dropdown lists and board sizing have shared helpers.** Every
  `AcceptDialog` / `ConfirmationDialog` goes through
  `ModalBlur.attach()` (backdrop blur, framed title, touch-sized
  buttons via `DialogStyle`). Destructive questions add
  `DialogStyle.prefer_cancel()`. Screens with an `OptionButton` use
  `BackGuard` so back only closes an open list. Board screens size the
  board with `BoardFit.side()`. Why: `docs/android-gotchas.md`.
- **Never call the global `seed()`.** It resets the RNG that
  background picks, the AI's per-move mood roll and think delays all
  draw from. For a repeatable pattern (e.g. per-piece wood grain), use
  a local `RandomNumberGenerator` with its own `seed`.
- **Scene switches go through `SceneTransition.go_to(path)`**, the
  autoload in `scripts/autoload/SceneTransition.gd`, not
  `get_tree().change_scene_to_file`. It provides the fade and honours
  the reduce-motion setting.
- **App version is read from `application/config/version` in
  `project.godot`.** Single source of truth for the on-screen "v1.0.0"
  badge and any other runtime references; bump alongside
  `version/name` + `version/code` in `export_presets.cfg` at release
  time. The release-engineering skill keeps both in sync.
