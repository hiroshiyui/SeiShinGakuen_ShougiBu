---
name: release-engineering
description: Release engineering tasks including version bumping, building signed release APKs, creating git tags, and preparing GitHub Release artefacts. Use when the user asks to prepare a release, bump the version, tag a release, or build for distribution.
argument-hint: task description
---

# Release Engineering

You are performing release engineering tasks for **清正学園将棋部** (SeiShinGakuen_ShougiBu) — an Android Shogi game built with Godot 4.7.2 (Mobile renderer) and a Rust GDExtension. The same signed APK is distributed through **GitHub Releases** (primary) and **itch.io** (secondary, uploaded by hand) — see [`docs/distribution.md`](../../docs/distribution.md). The app is also on **F-Droid**, which builds each release tag from source, signs it with its own key and updates automatically: a release needs no F-Droid step from us beyond the fastlane changelog, but every tag must stay buildable from source. **Google Play is explicitly out of scope** — see ROADMAP Open Questions for the rationale (Play developer-account dependencies, mandatory privacy-policy URLs, upload-key custody, the policy-compliance ratchet for a small, server-less game). Don't suggest Play Store steps unless the user reopens that decision.

## Current state of the project

The release infrastructure is real and tested — confirm anything that looks ambiguous against the actual files rather than this skill. The previous release (`git describe --tags --abbrev=0`, and its `chore(release):` commit via `git show <tag> --stat`) is the best template for what a release touches.

- **Build pipeline.** [`tools/build_all.sh`](../../tools/build_all.sh) drives everything (Rust desktop + Android cross-compile, font subsets, Godot export). Flags: `--release` for a signed APK, `--skip-{desktop,android,fonts,apk}`, `--test` for `cargo test`, `--linux` for the Linux AppImages. (`--aab` produces a Play-Store-only artefact we don't ship — leave it alone.)
- **Linux AppImage** (since 1.1.1, [ADR-0013](../../docs/adr/0013-linux-appimage-secondary-target.md)). `--linux` builds the portable x86_64 `.so` in a glibc-2.31 podman container, exports the `Linux x86_64` preset, smoke-runs it headless, and packs `build/seishingakuen-v<X.Y.Z>-x86_64.AppImage` + `.sha256`. arm64 is not shipped (the sub-scripts keep `--arch arm64`). It carries no embedded signature; its `.sha256` and detached GPG signature (`.asc`) vouch for it. Tooling pinned in `tools/appimage/appimage.lock`. Details: [`docs/linux-build.md`](../../docs/linux-build.md). The same AppImage goes to GitHub Releases and, since 1.2.0, itch.io.
- **Versioning.** Three fields, kept in sync by the release commit:
  - `version/code` and `version/name` in [`export_presets.cfg`](../../export_presets.cfg) (`[preset.0.options]`) — what Android sees; `version/name` also suffixes the output filename.
  - `config/version` in [`project.godot`](../../project.godot) — the runtime source for the on-screen `v<X.Y.Z>` badge on the main menu.
- **Signing — release.** Keystore outside the repo at `~/.local/share/godot/keystores/seishingakuen-release.keystore`, alias `seishingakuen`. Password in `.android-release-pass` at the repo root (gitignored). The script exports `GODOT_ANDROID_KEYSTORE_RELEASE_{PATH,USER,PASSWORD}` for one export only — **no signing secrets in `export_presets.cfg`** (its `keystore/*` fields stay empty), **no patches to Godot's global `editor_settings-4.7.tres`**. Expected cert: `CN=Hiroshi Y., …, C=TW`, SHA-256 `a00c27ca1d929a25f129d4c6bb6b6c36212e9f2c049628325caca4e3ec5fed8d`.
- **Signing — debug.** Godot's own debug keystore (`CN=Godot, OU=Godot Engine, O=Stichting Godot, C=NL`), configured globally. Because it's a **different cert** from release, a device that has a debug build can't `adb install -r` a release build (and vice versa) — see the smoke-install step.
- **Signing — GPG.** The user signs the APK and the AppImage with their own key, giving one detached `.asc` per file. Separate from the APK's keystore signature, and never done by Claude — see "GPG Signing".
- **Tags.** Annotated, no `v` prefix (e.g. `1.0.7`); each tag points at its `chore(release):` commit.
- **Release docs** (all updated in the release commit — see "Release Docs" below): `CHANGELOG.md`, `docs/release-notes/<X.Y.Z>.md`, and the fastlane changelog in **both** locales: `fastlane/metadata/android/{ja,en-US}/changelogs/<versionCode>.txt`.
- **Tests.** Rust unit + perft in `native/shogi_core/src/`; GDScript headless suites in `scripts/tests/`. All ten must pass — see "Test Gate".

`package/unique_name="org.seishingakuen.shougibu"` — Android package id. Effectively immutable: changing it makes Android treat any new install as an unrelated app, breaks updates for sideloaders, and orphans every saved game in `user://`. Don't change it.

## Version Scheme

- **`version/name`**: SemVer `MAJOR.MINOR.PATCH`. In practice small user-visible features and fixes ship as **patch** releases (1.0.6 = new icon, 1.0.7 = dialog blur + splash fix); ask the user, recommending patch unless the change is substantial.
- **`version/code`**: +1 per release, never reused or decremented. Android refuses an install whose `versionCode` ≤ the installed one, so an un-bumped APK won't update existing sideloaders. It also names the fastlane changelog file.

## Release Process

Confirm at each step that's user-visible.

1. **Confirm intent.** Ask which version (patch / minor / major). Show what's landed since the last tag (`git log --oneline <prev-tag>..HEAD`) so the user can judge.
2. **Working tree clean** on `main`, in sync with `origin/main`.
3. **Run the Test Gate — hard gate.** Stop and report verbatim if anything fails.
4. **Bump version** — all three fields:
   ```bash
   sed -i 's/^version\/code=<N>$/version\/code=<N+1>/; s/^version\/name="<old>"$/version\/name="<X.Y.Z>"/' export_presets.cfg
   sed -i 's/^config\/version="<old>"$/config\/version="<X.Y.Z>"/' project.godot
   ```
   Then `git grep -n '<old>'` to catch stragglers (ignore third-party versions in `Cargo.lock`).
5. **Write the release docs** — see "Release Docs".
6. **Build:** `./tools/build_all.sh --release --linux` (full pipeline; don't skip fonts) → `build/seishingakuen-release-v<X.Y.Z>.apk` + `.apk.idsig`, plus `build/seishingakuen-v<X.Y.Z>-x86_64.AppImage` and its `.sha256`. Needs `.android-release-pass` and podman. First `--linux` run builds the 1.7 GB builder image (~10 min); later runs take a few minutes.
7. **Font-subset noise.** The build regenerates the subset `.otf` files and they often come out byte-different with identical glyphs. If `git status` shows them modified, compare cmaps against `HEAD` (fontTools `getBestCmap()`); if no codepoints were added or removed, `git checkout -- assets/fonts`. If glyphs *did* change, that's a real UI-string change that should have been committed earlier — surface it rather than folding it into the release commit.
8. **Verify the artefact:**
   ```bash
   A=build/seishingakuen-release-v<X.Y.Z>.apk
   ~/Android/Sdk/build-tools/36.0.0/apksigner verify --print-certs $A | grep -E 'Signer #1 certificate (DN|SHA-256)'
   unzip -l $A | grep -E 'libshogi_core|nnue'
   ~/Android/Sdk/build-tools/36.0.0/aapt2 dump badging $A | head -1   # versionCode / versionName
   ```
   Cert must be `CN=Hiroshi Y.` with the SHA-256 above — `CN=Godot` means signing fell back to debug: **stop**. Both `lib/arm64-v8a/libshogi_core.so` and `assets/models/nnue_kp256.nnue` must be present.

   **Linux artefacts:**
   ```bash
   L=build/seishingakuen-v<X.Y.Z>-x86_64.AppImage
   (cd build && sha256sum -c "$(basename $L).sha256")
   off=$($L --appimage-offset)
   T=$(mktemp -d); unsquashfs -q -o "$off" -d "$T" "$L" usr/bin/libshogi_core.so
   file -b "$T/usr/bin/libshogi_core.so" | cut -d, -f2          # x86-64
   objdump -T "$T/usr/bin/libshogi_core.so" | grep -o 'GLIBC_[0-9.]*' | sort -Vu | tail -1   # ≤ GLIBC_2.31
   build/seishingakuen-v<X.Y.Z>-x86_64.AppImage --headless --quit-after 60 && echo ok
   ```
   Also launch it windowed once (menu badge shows `v<X.Y.Z>`, start a game, AI replies). Export templates ignore `-s`, so this can't be scripted — if you can't click (no input tool), ask the user to do it before tagging.
   **Sizes.** Compare both files with the previous release:
   ```bash
   gh release view <prev> --json assets --jq '.assets[] | select(.name|test("apk$|AppImage$")) | "\(.size/1e6) MB  \(.name)"'
   stat -c '%s bytes  %n' $A $L | numfmt --to=si --round=nearest --format='%.1f'
   ./tools/check_texture_imports.py
   ```
   Show the user old and new sizes. If either file grew by more than 1 MB,
   find out why **before tagging**, and say what caused it. List the largest
   files in both APKs (`gh release download <prev> -p '*.apk' -D <temp dir>`
   gets the old one):
   ```bash
   python3 -c 'import sys, zipfile
   files = sorted(zipfile.ZipFile(sys.argv[1]).infolist(), key=lambda f: -f.compress_size)
   for f in files[:25]: print(f"{f.compress_size / 1e6:7.2f} MB {f.filename}")' <apk>
   ```
   Growth from new content is fine; waste is not. See "Package Size".
9. **Smoke-install** if `adb devices` shows a device:
   - `adb install -r $A`. If it fails with a signature mismatch (the device has a debug build), uninstall and reinstall without asking (per user preference) — but **tell the user plainly that this wiped the on-device saved game and settings**. Check the actual `adb install` output; don't infer success from a fallback branch.
   - Wake the screen first if needed (`adb shell input keyevent KEYCODE_WAKEUP; adb shell wm dismiss-keyguard`) — a black screencap usually means the display is dozing, not a crash.
   - Confirm the menu badge shows `v<X.Y.Z>`, start a game vs AI, play a move (e.g. 7六歩), and confirm the AI replies — proves the native lib and model work in the signed bundle.
10. **Release commit + tag** (see "Git Conventions"). Commit exactly: `export_presets.cfg`, `project.godot`, `CHANGELOG.md`, `docs/release-notes/<X.Y.Z>.md`, `fastlane/metadata/android/ja/changelogs/<code>.txt`, `fastlane/metadata/android/en-US/changelogs/<code>.txt`.
11. **Ask the user for the GPG signatures — hard gate.** Give them the commands from "GPG Signing", then stop and wait. Go on only when they say it's done *and* both signatures verify.
12. **Push** only after explicit confirmation: `git push origin main && git push origin <X.Y.Z>`.
13. **Publish the GitHub Release** (see below) — confirm first.
14. **itch.io** — once the GitHub Release is live, use the `publish-to-itch-dot-io` skill: it verifies the APK and AppImage, then the user uploads them by hand in the web UI.

### Git Conventions

- Release commit: `chore(release): version <X.Y.Z>`, no body needed.
- **Commits and tags are not GPG-signed** (only the release files are, see "GPG Signing"), and no `--signoff`. Add a `Co-Authored-By:` trailer when Claude collaborated — mirror the identity string from the most recent Claude-co-authored commit (`git log -5 --format=%B | grep Co-Authored-By`), adjusting for the current model.
- See the `commit-and-push` skill for general commit workflow.

### Tag Convention

- `git tag -a <X.Y.Z> -m "<X.Y.Z>"` on the release commit. No `v` prefix.
- Push `main` first, then the tag.

## Release Docs

Gather material with `git log --oneline <prev-tag>..HEAD`. User-facing prose is **Japanese**; commit lists stay in their original English.

1. **`CHANGELOG.md`** (Keep a Changelog). Insert a section right under `## [Unreleased]`:
   ```markdown
   ## [<X.Y.Z>] — <YYYY-MM-DD>

   ### Added | Changed | Fixed
   - <Japanese bullet, wrapped ~70 cols>

   [Full release notes](./docs/release-notes/<X.Y.Z>.md) ·
   [GitHub Release](https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/releases/tag/<X.Y.Z>)
   ```
   And in the link footer: point `[Unreleased]` at `compare/<X.Y.Z>...HEAD` and add `[<X.Y.Z>]: …/compare/<prev>...<X.Y.Z>`.
2. **`docs/release-notes/<X.Y.Z>.md`** — this file is also the GitHub Release body. Structure (copy the previous one):
   ```markdown
   # <X.Y.Z> — <Japanese subtitle>

   <one-line Japanese summary>

   ## ハイライト

   - **<Japanese headline>** <1–3 sentences>

   ## Changes

   ### Features / Fixes / Tooling & docs
   - <conventional-commit subject> (<short hash>)

   **Full Changelog**: https://github.com/hiroshiyui/SeiShinGakuen_ShougiBu/compare/<prev>...<X.Y.Z>
   ```
   Commit hashes are of the commits being released (they exist before the release commit).
3. **`fastlane/metadata/android/ja/changelogs/<versionCode>.txt`** — short Japanese bullets prefixed `・`, one line each. This is what the F-Droid listing shows for the version, so write it for every release; F-Droid reads it, and the screenshots and descriptions beside it, from the tagged source.
4. **`fastlane/metadata/android/en-US/changelogs/<versionCode>.txt`** — **always**, alongside the Japanese one: the same points in English, bullets prefixed `•`. Without it, F-Droid clients in English show no "What's new" for the version (versions 20–24 went out without one and had to be backfilled). Use the English store text's terms (kifu, tsume shogi, sente / gote, Kato-sensei; 通信対戦 as "LAN play"). F-Droid caps each changelog at 500 characters — check both files' length. Before committing, confirm `ls fastlane/metadata/android/*/changelogs/<versionCode>.txt` lists two files.

## Test Gate

Before any version bump, all ten must pass — Rust first, because a rules or engine failure invalidates everything downstream:

```bash
G=~/.local/bin/Godot_v4.7.2-stable_linux.x86_64

# 1. Rust: unit + perft
cargo test --manifest-path native/shogi_core/Cargo.toml --release

# 2–10. GDScript suites
$G --headless -s res://scripts/tests/rules_tests.gd --path .         # FFI rules: check, pin, 二歩, 打ち歩詰め, undo, …
$G --headless -s res://scripts/tests/characters_tests.gd --path .    # roster + .tres validity
$G --headless -s res://scripts/tests/persistence_tests.gd --path .   # save/resume, prefs, atomic model copy
$G --headless -s res://scripts/tests/opening_book_tests.gd --path .  # every book USI legal, etc.
$G --headless -s res://scripts/tests/tsume_tests.gd --path .         # every 詰将棋 problem re-solved (~1 min)
$G --headless -s res://scripts/tests/net_tests.gd --path .           # 通信対戦: host / guest on loopback, reconnect, discovery
$G --headless -s res://scripts/tests/scroll_tests.gd --path .        # swipe and tap on every scrolling screen
$G --headless -s res://scripts/tests/background_tests.gd --path .    # random backgrounds: no recent repeats
$G --headless -s res://scripts/tests/music_tests.gd --path .         # theme music: screens, 音楽 switch, loop
$G --headless -s res://scripts/tests/game_screen_tests.gd --path .   # last-move marker in review, result in the status line
```

Each GDScript suite prints `All … tests passed` (`net_tests: OK` for 通信対戦) and exits 0, or `push_error`s the failing cases and exits 1. The `ObjectDB instances were leaked` / `resources still in use at exit` warnings at shutdown are pre-existing noise, not failures.

If anything fails: **stop** (no bump, no build, no tag), report the failing case verbatim, fix on a separate commit, and re-run the gate from the top.

`core_smoke.gd` / `ai_smoke.gd` aren't part of the gate.

## Package Size

In 1.3.1 the APK is about 43 MB and the AppImage about 38 MB. In the APK,
Godot takes 24 MB, pictures about 8 MB and `libshogi_core.so` 4 MB.

What has made it larger without anyone noticing:

- **Lossy pictures imported as lossless**, Godot's default for a new picture.
  Up to ten times larger. Set `compress/mode=1` and
  `compress/lossy_quality=0.85` in the `.import` file.
- **An outdated import cache** (`.godot/imported`). 1.3.0 shipped 5 MB too
  large because of it, while F-Droid's clean build did not.
- **Files needed only for the export**, such as the launcher icons. Add them to
  `exclude_filter` in every preset.

`tools/check_texture_imports.py` finds the first two, and `build_all.sh` runs it
before every export. If it stops the build, fix the cause; don't skip it.

Don't try to save space by leaving Godot modules out of the Android template:
godot-rust needs all engine classes, and without them the board stays empty.

If the size changed noticeably, mention it in the release notes.

## GPG Signing

Signing needs the user's passphrase, so **never run `gpg --detach-sign` yourself**, even if the agent might have the passphrase cached. Ask the user to run these in a terminal, with the real version filled in:

```bash
cd ~/MyProjects/SeiShinGakuen_ShougiBu
gpg --detach-sign --armor build/seishingakuen-release-v<X.Y.Z>.apk
gpg --detach-sign --armor build/seishingakuen-v<X.Y.Z>-x86_64.AppImage
```

End the message with that request and wait for the answer. Don't push, publish or offer to skip the signatures meanwhile.

Once the user says it's done, verify both files. This needs no passphrase:

```bash
for f in build/seishingakuen-release-v<X.Y.Z>.apk build/seishingakuen-v<X.Y.Z>-x86_64.AppImage; do
  echo "== $f"
  LC_ALL=C gpg --status-fd 1 --verify "$f.asc" "$f" 2>/dev/null | grep -E 'GOODSIG|VALIDSIG|BADSIG|ERRSIG|EXPKEYSIG|NO_PUBKEY'
done
```

Each file must show `GOODSIG`, and a `VALIDSIG` line **ending** in the primary key fingerprint `37A45B21B45EA42EBE6CE74C9F353471AF05D276`. Anything else, or a missing `.asc`: **stop** and tell the user what gpg said.

- **A rebuild makes the signature worthless.** If either file is built again after signing, ask for a new signature.
- **The key expires on 2027-05-25** unless the user extends it. If gpg reports an expired key, ask the user to extend it; don't work around it.

## GitHub Release

Upload the APK with its `.idsig`, the AppImage with its `.sha256`, and the `.asc` of both, with the release-notes file as the body:

```bash
gh release create <X.Y.Z> --title "<X.Y.Z>" \
  --notes-file docs/release-notes/<X.Y.Z>.md \
  build/seishingakuen-release-v<X.Y.Z>.apk \
  build/seishingakuen-release-v<X.Y.Z>.apk.idsig \
  build/seishingakuen-release-v<X.Y.Z>.apk.asc \
  build/seishingakuen-v<X.Y.Z>-x86_64.AppImage \
  build/seishingakuen-v<X.Y.Z>-x86_64.AppImage.sha256 \
  build/seishingakuen-v<X.Y.Z>-x86_64.AppImage.asc
gh release view <X.Y.Z> --json isDraft,isPrerelease,assets   # confirm public + six assets
```

Release notes should carry a short Linux section: how to run (`chmod +x`, double-click or `./…AppImage`) and the glibc 2.31 floor. Up to 1.3.2 that section said 「署名はありません」; don't copy that line. Say instead that both files come with a GPG signature (`.asc`), and give the key fingerprint and `gpg --verify <file>.asc <file>`.

## Signature & Keystore Reference

```bash
# Keystore fingerprint (compare with the APK's Signer #1 SHA-256)
keytool -list -keystore ~/.local/share/godot/keystores/seishingakuen-release.keystore \
  -storepass "$(cat .android-release-pass)" -alias seishingakuen
```

The keystore is irreplaceable: every release of this package id must carry the same cert, or existing sideloaders (from GitHub *or* itch.io) can't update without uninstalling and losing their saved game. Backups are the user's responsibility.

## Important Reminders

- **Confirm before any push, tag push, GitHub Release, or anything public.**
- **No release without the user's GPG signatures** on the APK and the AppImage, both verified.
- **Never ship a debug-signed APK.** `CN=Godot` in `apksigner` output = stop.
- **`version/code` only goes up**, and all three version fields move together.
- **Same binary everywhere.** itch.io gets the exact APK and AppImage attached to the GitHub Release (the itch skill checks the SHA-256).
- **Never package a host-built `.so` into an AppImage.** The glibc gate in both Linux scripts exists for this; if it trips, rebuild with `tools/build_linux_native.sh` and re-export.
- **Report device side effects honestly** — an uninstall during smoke-testing wipes the user's on-device save; say so.
