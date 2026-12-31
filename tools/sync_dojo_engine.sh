#!/usr/bin/env bash
# Copy the engine library and its network from ShogiDojo into this repository.
#
# Usage: tools/sync_dojo_engine.sh [path to ShogiDojo]
#
# native/dojo_engine is a copy, never edited here: change it in ShogiDojo,
# commit there, and run this again. A copy and not a cargo git dependency,
# because ShogiDojo's history holds large models: cargo would download 485 MB
# on every clean build, F-Droid's included. The commit it came from is in
# native/dojo_engine/UPSTREAM.
#
# Afterwards run the tests, and calibrate the levels again if the search or
# the network changed (docs/usi-engine.md).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOJO="$(cd "${1:-$REPO_ROOT/../ShogiDojo}" && pwd)"
DEST="$REPO_ROOT/native/dojo_engine"

# What we copy must be findable by the commit that UPSTREAM names.
if [[ -n "$(git -C "$DOJO" status --porcelain -- dojo_engine nnue_kp256.nnue NOTICE.md)" ]]; then
    echo "$DOJO has uncommitted changes in the engine or the network; commit them first" >&2
    exit 1
fi

rm -rf "$DEST/src"
mkdir -p "$DEST"
cp -r "$DOJO/dojo_engine/src" "$DEST/src"
# The library only. Its command-line programs stay in ShogiDojo.
rm -rf "$DEST/src/bin"
# F-Droid's scanner wants a lock file next to every Cargo.toml.
cp "$DOJO"/dojo_engine/{Cargo.toml,Cargo.lock,LICENSE} "$DEST/"
cp "$DOJO/NOTICE.md" "$DEST/NOTICE.md"
# Not `.bin`: F-Droid's scanner rejects binary files with that ending.
install -m 644 "$DOJO/nnue_kp256.nnue" "$REPO_ROOT/models/nnue_kp256.nnue"
printf 'https://github.com/hiroshiyui/ShogiDojo\n%s\n' "$(git -C "$DOJO" rev-parse HEAD)" > "$DEST/UPSTREAM"

echo "synced from $(sed -n 2p "$DEST/UPSTREAM")"
