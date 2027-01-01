# Android-specific gotchas

Things that cost real time during Phase 6. Written as *symptom → cause →
fix* so a future reader can grep for the symptom.

## Orientation ignored — app stays landscape

**Symptom:** `project.godot` says `window/handheld/orientation="portrait"`
but the APK launches in landscape. `aapt2 dump xmltree` shows
`android:screenOrientation=0` (= `LANDSCAPE`).

**Cause:** Godot 4.6's Android export reads the orientation setting as an
`int` (via `GLOBAL_GET`). A string value silently fails the cast and
returns the default, which is `0` = landscape.

**Fix:** use the integer form:
```
[display]
window/handheld/orientation=1
```
Mapping: `0` = landscape, `1` = portrait, `2` = reverse_landscape,
`3` = reverse_portrait, `4` = sensor, `5` = sensor_landscape,
`6` = sensor_portrait. *Do not* use `"portrait"` even though the editor
UI accepts it.

## Non-resource files (`.nnue`, `.json`, binary blobs) missing from APK

**Symptom:** file is in the repo at `res://models/foo.nnue`, works in the
editor, but doesn't exist at runtime on-device. `unzip -l app.apk`
doesn't list it.

**Cause:** the default export filter `all_resources` only exports files
Godot recognises as resources. Unknown extensions are silently dropped.

**Fix:** export preset → *Resources → Filters to export non-resource
files/folders* → add the exact file path. In `export_presets.cfg`:
```
export_filter="all_resources"
include_filter="models/nnue_kp256.nnue, assets/opening_book.json, assets/tsume.json"
```
Prefer exact paths over globs like `*.json`: the glob matched
`native/shogi_core/target/.rustc_info.json` and `.import` sidecars under
`build/` and shipped them in the APK. `build/*` and
`native/shogi_core/target/*` are also in `exclude_filter` as a backstop.

## Third-party native code can't read `res://`

**Symptom:** inference / asset library returns "file not found" pointing
at something that exists inside the APK.

**Cause:** `res://` is a Godot-virtual filesystem. In exported builds it
lives inside the PCK (or the APK's `assets/`), which third-party native
code (an ONNX runtime, libpng, a custom C++ loader, …) can't mmap or open.

**Fix:** if the library accepts bytes, read the file through Godot's
`FileAccess` and pass those, as `ShogiCore.load_model` does for the AI
network. If it insists on a path, copy the asset to `user://` on first
launch (write to a temporary name, then rename) and hand it
`ProjectSettings.globalize_path("user://foo.bin")`. The app did that up to
1.2.2, see [ADR-0004](./adr/0004-model-and-fonts-via-user-copy.md).

## `FileAccess.file_exists("res://foo.png")` is false on Android

**Symptom:** a `load()` call guarded by
`FileAccess.file_exists(path)` works in the editor and on desktop
exports but the guard fails on Android, so the asset is treated as
missing and the fallback path is taken. `unzip -l app.apk` confirms the
asset *is* shipped (as `.ctex` / `.ctexarray` / imported audio).

**Cause:** for any imported resource type (PNG/JPG/WEBP → `.ctex`,
compressed audio, etc.), Godot strips the raw source from the APK and
ships only the imported artefact under `assets/.godot/imported/`.
`FileAccess.file_exists()` is a filesystem probe that walks the real
PCK/APK layout, so it returns `false` for the original `res://…png`
path even though `load()` would succeed (the `.import` sidecar
redirects to the `.ctex`).

**Fix:** use `ResourceLoader.exists(path)` — it consults the `.import`
sidecar and works on both desktop and Android. Or just call `load()`
and null-check the result.
```gdscript
# BAD — breaks on Android for imported resources
if FileAccess.file_exists(path):
    _tex = load(path)

# GOOD
if ResourceLoader.exists(path):
    _tex = load(path)
```
Non-resource files that are explicitly whitelisted via
`include_filter` (e.g. `.nnue`) *do* sit on the virtual filesystem, so
`FileAccess.file_exists()` is fine for those.

## Every tap fires twice / immediate deselect after select

**Symptom:** tapping a piece selects it and *instantly* deselects it, so
it looks like taps don't work at all. `print` in the `_gui_input`
handler shows the same `(file, rank)` pair twice per tap.

**Cause:** Godot's default `input_devices/pointing/emulate_mouse_from_touch
= true`. A real touch fires **both** an `InputEventScreenTouch` **and**
an emulated `InputEventMouseButton`; a handler that matches both emits
the event twice. The second emission lands with the piece already
selected and triggers the "tap on selected piece = cancel" path.

**Fix:** dispatch on platform instead of accepting both event types.
```gdscript
if OS.has_feature("mobile"):
    if event is InputEventScreenTouch and event.pressed: …
else:
    if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: …
```

## A list scrolls only by its scrollbar, not by swiping

**Symptom:** dragging a finger over the rows of a `ScrollContainer` does
nothing; only the thin scrollbar moves the list.

**Cause:** the rows are `Button`s (or a `RichTextLabel`), whose default
`mouse_filter` is `STOP`. They keep the touch, so the `ScrollContainer`
never sees the drag.

**Fix:** set `mouse_filter = Control.MOUSE_FILTER_PASS` on everything
inside the `ScrollContainer` that covers its area. The button still gets
its tap, and the container cancels the press once a swipe starts. That
also needs `gui/common/default_scroll_deadzone` (16 in `project.godot`):
with Godot's default of 0, a tap that moves by one pixel counts as a
swipe and the button is never pressed. `scripts/tests/scroll_tests.gd`
checks both on every scrolling screen; add new ones there.

## Layout drifts / board shifts between moves

**Symptom:** board is centred at launch but nudges left/right each time a
move is made, sometimes a few pixels, sometimes dozens.

**Cause:** a descendant `Label` with `size_flags_horizontal = 3` and
content-derived min-width (e.g. a status label showing the SFEN, whose
text length changes every ply). The label reports a wider minimum, the
`VBoxContainer` row grows, the parent `Control` grows, `CenterContainer`
re-centres against the new parent width → board visibly moves.

**Fix (pick one, or combine):**
- Put the label in an `HBoxContainer` with `clip_text = true` +
  `text_overrun_behavior = TRIM_ELLIPSIS`.
- Keep label content **fixed-width** (show only things whose text
  length is stable).
- Bound the label with an explicit `custom_minimum_size` / max via a
  wrapping container.

Diagnose with a one-liner on the board node:
```gdscript
item_rect_changed.connect(func():
    print("[board] %s@%s parent=%s" % [size, position, get_parent().size]))
```

## APK is much bigger than you expected

**Current contributors** (~52 MB release APK):
- `libgodot_android.so` — ~70 MB raw, compressed by APK zip; the
  single biggest contributor.
- `libshogi_core.so` (Rust, stripped) — 4 MB raw.
- AI-generated artwork (backgrounds, character portraits, app icon) —
  combined a few MB once Godot imports them to compressed textures.
- AI network — 0.9 MB (K-P type NNUE; the Bonanza model it replaced was
  20 MB).
- Vendored Japanese fonts (subset) — Fude Goshirae 175 KB +
  Noto Serif JP Medium/Bold ~290 KB each + M PLUS 2 ~94 KB +
  Mochiy Pop One (title / headings) ~113 KB.

**Cheap wins (already taken):**
- Font subsetting via `tools/build_font_subsets.py` — Fude Goshirae
  39 MB → 175 KB, Noto Medium 24 MB → 79 KB, Noto Bold 25 MB → 79 KB.
  Run after touching UI strings; see [ADR-0005](./adr/0005-font-subset-pipeline.md).
- Ship arm64-v8a only. Adding armeabi-v7a ≈ +14 MB Rust `.so` per
  architecture.
- `strip = "symbols"` in `Cargo.toml`'s release profile — don't remove it.
- Originals (`-full.otf`) excluded via `export_presets.cfg`'s
  `exclude_filter`.

**What's left:**
- `libgodot_android.so` is mostly engine; only a custom Godot build
  shrinks it.
- AI-generated WebP backgrounds compress well already; further gains
  would mean lower resolution or fewer characters.

## Layout is off on devices with a different aspect ratio than the base

**Symptom:** fine on one phone, clipped / dead-spaced on another. Desktop
dev looks fine.

**Cause:** hardcoded sizes like `custom_minimum_size = Vector2(720, 720)`
baked against the project's base viewport. Devices don't share the base
viewport's aspect ratio, so with `stretch/aspect = "expand"` the
effective viewport height (or width on landscape) differs per device.

**Fix:** compute sizes at runtime from `get_viewport_rect().size`, hook
`get_viewport().size_changed` to re-fit on rotate / resize /
split-screen / foldable unfold. For the shogi-ban use
`BoardFit.side()` (`scripts/game/BoardFit.gd`), shared by 対局, 詰将棋
and 棋譜検討. It subtracts the safe-area insets and every visible
row's `get_combined_minimum_size()` from the viewport height. The
earlier hard-coded row heights against the bare viewport height made
the first 先生 panel open on a Pixel 8a leave the board unzoomed and push
the status bar off-screen. Read `get_combined_minimum_size()`, not
`size.y`: a row that has never been laid out reports `size.y == 0`.

## cargo-ndk: `Failed to load Cargo.toml in current directory`

**Symptom:** `cargo ndk … --manifest-path native/shogi_core/Cargo.toml`
errors out.

**Cause:** `cargo-ndk` (unlike plain `cargo`) does not accept
`--manifest-path`; it insists on running in the crate directory.

**Fix:**
```bash
(cd native/shogi_core && cargo ndk --platform 24 -t arm64-v8a \
   --output-dir ../../native/bin/android build --release)
```

## AI never moves — "考え中" forever after upgrading godot-rust

**Symptom:** the first AI move never arrives; the game sits on 考え中.
`adb logcat godot:V '*:S'` shows:
```
ERROR: [panic …/godot-ffi-0.5.5/src/binding/single_threaded.rs:140]
  attempted to access binding from different thread than main thread;
  this is UB - use the "experimental-threads" feature.
SCRIPT ERROR: Bug: Invalid call error code 1337.
   at: GameController._run_ai_think
WARNING: AI returned no move
```
Desktop and the headless test suites are unaffected because they call
`ShogiCore` from the main thread only.

**Cause:** `GameController` runs `think` / `suggest_moves`
on a Godot `Thread`. godot-rust 0.4 only warned about cross-thread
binding access in debug builds; 0.5 (upgraded in c3f845a, shipped in
1.0.6) makes it a hard panic unless the crate opts in. The panic is
caught at the FFI boundary, the call returns null, and the GDScript
side treats that as "no legal move". Both 1.0.6 and 1.0.7 shipped
with this bug; 1.0.8 fixed it.

**Fix:** enable the feature in `native/shogi_core/Cargo.toml`:
```toml
godot = { version = "0.5", features = ["experimental-threads"] }
```
Keep it when bumping godot-rust. Any smoke test of a new godot-rust
version must include an actual AI move on the device — the test gate
can't catch this.

## Debug log filter for Godot

`adb logcat` floods with system noise. Godot prints to the `godot` tag:
```bash
adb logcat -c                         # clear buffer first
# run the app, reproduce the issue, then:
adb logcat -d godot:V '*:S'           # only godot lines
# or live:
adb logcat godot:V '*:S'
```
Include `:V` (verbose) — `print` lands at `I` (info) but errors at `E`.
`*:S` silences all other tags.

## Layout shifts sideways — board and UI ribbons right-shifted

**Symptom:** with a full-screen background image visible, the entire
game layout (board, hands, status bar) is shifted to the right rather
than centred.

**Cause:** `DisplayServer.get_display_safe_area()` on some Android
devices returns a non-zero `safe.position.x` even in portrait mode
(gesture-navigation edges, foldable hinge reports, driver quirks).
Adding this to the left inset but not the right produces an asymmetric
layout. Portrait-mode phones have no hardware left/right cutouts that
need avoiding, so the horizontal safe-area term is spurious.

**Fix:** apply safe-area insets **only vertically** (top / bottom).
Keep a small fixed `EXTRA_H` on both sides for aesthetic breathing
room. See `Settings.safe_area_insets` in `scripts/autoload/Settings.gd`.

## Bottom edge sits under the gesture / navigation bar

**Symptom:** the status row, dialog buttons or the version badge hug
the very bottom of the screen and collide with the gesture pill /
3-button navigation bar, while the top correctly clears the camera
cutout.

**Cause:** `screen/immersive_mode=true` hides the navigation bar, and
`DisplayServer.get_display_safe_area()` then only reports the display
cutout (top). The bottom inset collapses to the fixed `EXTRA_BOTTOM`
pad — Android never tells Godot how tall the hidden bar is.

**Fix:** `Settings.safe_area_insets` takes
`max(reported bottom, 48 dp × screen DPI / 160)` on Android before
adding the pad, so the bottom always reserves a navigation-bar-sized
band (3-button height; the gesture zone is smaller). Every fullscreen
screen goes through that helper, so don't hand-roll inset math in a
new scene.

## Button text colour override does nothing after a tap

**Symptom:** a `font_color` override (e.g. the green 「解析中…」 text)
shows in the theme's default colour instead, but only once the button
has been tapped.

**Cause:** Android emulates a mouse from touch, so after a tap the
button sits in its hover / focus state and draws with
`font_hover_color` / `font_focus_color`, not `font_color`.

**Fix:** override every text state (`font_color`, `font_hover_color`,
`font_pressed_color`, `font_focus_color`, `font_hover_pressed_color`),
and the matching styleboxes if the background must change too. See
`KifuReviewer._set_analyze_text_alpha` and
`MoveHistoryDialog._mark_current`.

## Back closes a dropdown list *and* runs the screen's back action

**Symptom:** with an `OptionButton` list open, the back gesture closes
the list and also opens the 終了 dialog (or leaves the screen).

**Cause:** the popup handles `ui_cancel` itself, but Android still
sends `NOTIFICATION_WM_GO_BACK_REQUEST` to the screen in the same
press.

**Fix:** `BackGuard.watch(option_button)` in `_ready`, and
`if BackGuard.swallows_back([...]): return` at the top of the screen's
back handler. It treats the press as the list's when the list is open or
closed within the last two frames. Used by `MainMenu` and `SettingsScreen`.

## Dialog title floats above the box; dialog buttons ignore their size

**Symptom:** an `AcceptDialog` / `ConfirmationDialog` title is drawn
above the dialog box, straight on the blurred backdrop, and
`get_ok_button().custom_minimum_size` has no effect.

**Cause:** the embedded window border (`Window/styles/embedded_border`)
doesn't render, but the title bar above the content still does. The
dialog also re-applies the theme's `AcceptDialog/constants/buttons_min_width`
/ `buttons_min_height` to its buttons on every theme change,
overwriting per-button sizes.

**Fix:** call `ModalBlur.attach(dialog)` for every modal. It draws a framed panel
(`ModalBlur/styles/dialog_frame` in `ui.tres`) behind the whole dialog,
title bar included, and runs `DialogStyle.apply()` (content-sized box,
reset on each open). Set button size in the theme, not per button.
Destructive questions (quit, resign, delete, discard) also call
`DialogStyle.prefer_cancel()` so 「いいえ」 is focused.

## Black screen on the Android emulator — `Couldn't present to Vulkan queue`

**Symptom:** on the x86_64 `Pixel_8a` emulator (API 36), the game
starts, Godot reports a Vulkan device, and then every frame fails with
`ERROR: Couldn't present to Vulkan queue (VkResult error 5)`. The
screen stays black with both `-gpu host` and
`-gpu swiftshader_indirect`.

**Cause:** Godot's Android frame pacing (Swappy) can't present to the
emulator's virtual display.

**Fix:** `window/frame_pacing/android/enable_frame_pacing=false` in
`project.godot`. Godot has no emulator-only feature tag, so it applies
to phones too. For a turn-based game the cost is negligible; tested on
an Adreno 619 phone with no visible change.

Two related emulator traps:

- **SIGBUS in `GodotLib_setup` right after installing:** adb's
  incremental install on the 16 KB-page image. Install with
  `adb install --no-incremental -r <apk>`.
- **Emulator segfaults at launch with `-gpu auto`:** start it with
  `-gpu host` (NVIDIA under Wayland).

The arm64-only APK runs on the x86_64 image through Android's ARM
translation, so no ARM64 system image is needed (and none runs on an
x86_64 host). The emulator sits behind its own NAT (`10.0.2.x`), so it
can't take part in LAN broadcast tests with a physical phone.

## 通信対戦: the phone can't see a game hosted on the PC (or vice versa)

**Symptom:** testing 通信対戦 between a phone and the desktop build (or
`tools/lan_peer_bot.gd`), the phone never lists the PC's game, or
lists it but 接続が切れました when tapped; a game hosted on the phone
never shows up on the PC.

**Cause:** the desktop firewall (firewalld on this machine) drops
incoming UDP 47123 (beacons) and TCP 47124–47133 (game port).
Outgoing traffic is allowed, so the PC can still join a phone directly
by IP.

**Fix:** open the ports for the session, e.g.
`sudo firewall-cmd --add-service=mdns --add-port=47123/udp --add-port=47124-47133/tcp`
(add `--permanent` to keep it), or let the bot join the phone directly
with `-- join addr=<phone ip>`.

On Android, a Nokia G50 (Android 13) receives the broadcast beacons
without a `WifiManager.MulticastLock`, but mDNS needs one;
`LanDiscovery` takes it through Godot's Java bridge (look for
`acquireMulticastLock … lockTag=seishin-shogi` in logcat), backed by
the `CHANGE_WIFI_MULTICAST_STATE` permission.
