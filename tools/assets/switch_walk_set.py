#!/usr/bin/env python3
"""Switch the Male Novice walk set - touches ONLY `animations.walk` in
assets/characters/novice_male/manifest.json (idle / run / attack / hit / death
and everything else stay byte-for-byte the same data).

Walk sets live in assets/characters/novice_male/walk_sets/<name>.json (the
complete `walk` block). The first switch saves the walk that was installed as
`pre_v14.json`, so the previous set (SE prototype + Walk V2 draft) can always
come back. No frame file is deleted by this tool.

    python3 tools/assets/switch_walk_set.py v14       # install Walk V14 (owner approved 2026-12-13)
    python3 tools/assets/switch_walk_set.py pre_v14   # roll back to the previous walk
    python3 tools/assets/switch_walk_set.py --list

After switching run:  python3 -I tools/assets/trim_runtime_frames.py
and re-import in Godot (godot --headless --path . --import).
"""
from __future__ import annotations

import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "assets/characters/novice_male/manifest.json"
SETS = ROOT / "assets/characters/novice_male/walk_sets"
V14_DIR = ROOT / "NoviceWalkV14"
V14_STATES_TARGET = 28


def v14_block() -> dict:
    """Walk V14 as the game's manifest expects it, built from NoviceWalkV14/manifest.json."""
    pm = json.loads((V14_DIR / "manifest.json").read_text())
    dirs = {}
    for d in pm["directions"]:
        e = pm["animations"]["walk"][d]
        sheet = V14_DIR / e["sheet"]
        sha = hashlib.sha256(sheet.read_bytes()).hexdigest()
        if sha != e["sheet_sha256"]:
            raise SystemExit(f"walk_{d}: sheet sha256 differs from NoviceWalkV14/manifest.json")
        dirs[d] = {
            "status": "approved",
            "pack_clip": e["name"],
            "sheet": {"path": f"res://NoviceWalkV14/{e['sheet']}", "columns": pm["columns"], "rows": pm["rows"],
                      "count": e["frame_count"]},
            "frame_size": pm["frame_size"],
            "pivot": pm["pivot"],
            "sheet_sha256": sha,
        }
    return {
        "fps": float(1000.0 / pm["frame_ms"]),
        "loop": True,
        "source": "NoviceWalkV14 v%s (Eternal_Realm_Walk_V14.zip), owner approved 2026-12-13. Sheets used as delivered "
                  "(7x4 cells of 384x512, row-major, 28 frames, 40 ms); pivot (192,472) from the pack." % pm["pack_version"],
        "events": [
            {"frame": 0, "type": "footstep", "data": {"foot": "front", "note": "approximate, half-cycle"}},
            {"frame": 14, "type": "footstep", "data": {"foot": "back", "note": "approximate, half-cycle"}},
        ],
        "directions": dirs,
    }


def main() -> int:
    SETS.mkdir(parents=True, exist_ok=True)
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    manifest = json.loads(MANIFEST.read_text())
    if sys.argv[1] == "--list":
        cur = manifest["animations"]["walk"]
        for f in sorted(SETS.glob("*.json")):
            print(("* " if json.loads(f.read_text()) == cur else "  ") + f.stem)
        return 0
    name = sys.argv[1]
    if name == "v14":
        block = v14_block()
        (SETS / "v14.json").write_text(json.dumps(block, indent=2, ensure_ascii=False) + "\n")
    else:
        path = SETS / f"{name}.json"
        if not path.exists():
            raise SystemExit(f"no walk set {path}")
        block = json.loads(path.read_text())
    backup = SETS / "pre_v14.json"
    if not backup.exists():
        backup.write_text(json.dumps(manifest["animations"]["walk"], indent=2, ensure_ascii=False) + "\n")
        print(f"saved the installed walk as {backup.relative_to(ROOT)}")
    manifest["animations"]["walk"] = block
    MANIFEST.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    # Preview-Studio target frame count follows the installed set.
    states_path = ROOT / "data/animation/animation_states.json"
    text = states_path.read_text()
    target = V14_STATES_TARGET if name == "v14" else 8
    # Edit only the number inside the one-line "walk" state (keeps the file's hand layout).
    new_text = re.sub(r'("walk":\s*\{[^}]*?"target_frames":\s*)\d+', lambda m: m.group(1) + str(target), text, count=1)
    if new_text != text:
        states_path.write_text(new_text)
    if json.loads(new_text)["states"]["walk"]["target_frames"] != target:
        raise SystemExit("could not set walk target_frames in animation_states.json")
    n = sum(int(d["sheet"]["count"]) if "sheet" in d and not d.get("frames") else len(d.get("frames", []))
            for d in block["directions"].values())
    print(f"walk set '{name}' installed: {len(block['directions'])} directions, {n} frames, {block['fps']:.2f} fps")
    return 0


if __name__ == "__main__":
    sys.exit(main())
