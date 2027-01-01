#!/usr/bin/env python3
"""Check that no picture is packed larger than it needs to be.

  check_texture_imports.py          report problems, exit 1 if there are any
  check_texture_imports.py --clean  first delete outdated files from Godot's
                                    import cache; `godot --import` then
                                    makes them again

Two things have made the APK several MB larger without anyone noticing:

- a picture that is already lossy WebP, imported as lossless. Godot does that
  by default. Set compress/mode=1 in its .import file.
- a lossless copy that stayed in .godot/imported after the setting changed.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SMALL = 10_000  # bytes; below this, lossless costs next to nothing


def webp_kind(data):
    """b'VP8L' is lossless, b'VP8 ' and b'VP8X' (with transparency) are not."""
    start = data.find(b"RIFF", 0, 256)
    return data[start + 12:start + 16] if start >= 0 and data[start + 8:start + 12] == b"WEBP" else None


def textures():
    """(source file, compress/mode, file in the import cache)"""
    for folder in (ROOT / "assets", ROOT):
        for path in sorted(folder.rglob("*.import") if folder != ROOT else folder.glob("*.import")):
            text = path.read_text(encoding="utf-8")
            mode = re.search(r"^compress/mode=(\d)", text, re.M)
            cached = re.search(r'^path="res://(.+\.ctex)"', text, re.M)
            if mode and cached:
                yield path.with_suffix(""), int(mode[1]), ROOT / cached[1]


def is_outdated(mode, cached):
    return mode == 1 and cached.exists() and webp_kind(cached.read_bytes()) == b"VP8L"


def main():
    if "--clean" in sys.argv[1:]:
        for source, mode, cached in textures():
            if is_outdated(mode, cached):
                print(f"outdated import, will be made again: {source.relative_to(ROOT)}")
                cached.unlink()
                cached.with_suffix(".md5").unlink(missing_ok=True)
        return 0
    problems = []
    for source, mode, cached in textures():
        name = source.relative_to(ROOT)
        big = source.stat().st_size > SMALL
        if mode == 0 and big and source.suffix == ".webp" and webp_kind(source.read_bytes()) != b"VP8L":
            problems.append(f"{name}: a lossy picture imported as lossless; set compress/mode=1")
        if not cached.exists():
            problems.append(f"{name}: not imported; run Godot with --import")
        elif is_outdated(mode, cached):
            problems.append(f"{name}: the import cache has an old lossless copy; run with --clean")
    print("\n".join(problems) or "Picture imports are fine.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
