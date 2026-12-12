#!/usr/bin/env python3
"""Import an owner direction pack for the Male Novice (non-SE directions).

Used for (2026-12-12, in this order):
  1. Eternal_Realm_Novice_7_Direction_Animation_Draft_V1   (idle/walk/run/attack/hit)
       python3 tools/assets/import_novice_direction_pack.py <pack dir> --zip <zip>
  2. Eternal_Realm_Male_Novice_Walk_7_Directions_V2          (walk only, replaces the V1 draft walk)
       python3 tools/assets/import_novice_direction_pack.py <pack dir> --zip <zip> \
           --pack-name Eternal_Realm_Male_Novice_Walk_7_Directions_V2 --anims walk --pivot-from-pack 6

V1 notes - adds the 7 missing directions (N NE E S SW W NW) of idle / walk / run /
attack_normal / hit to assets/characters/novice_male/manifest.json as
status "draft". The SE animations are not touched. Death is NOT imported:
the pack only ships an unsliced source sheet for it (pack START_CLAUDE_TH
step 5), so death keeps the SE fallback and stays on the missing list.

What this script does, and nothing more:
  * copies the pack's 512x512 frames unchanged (byte copy) to the project
    naming scheme  <folder>/novice_male_<anim>_<dir>_NNN.png
  * measures every frame (alpha) and writes per-direction manifest data:
      pivot.y           = ground line (lowest solid row over the direction's frames)
      pivot.x           = median torso centre (rows 25-55 % of the figure) -
                          keeps the body over the ground point while the sword
                          and legs swing
      scale_correction  = the drafts are drawn ~12-16 % smaller than the SE set;
                          tallest frame of the direction -> tallest SE frame of
                          the same animation (x the SE scale_correction), then
                          clamped to +-6 % of the animation's median so a pose
                          difference (leaning run, crouched attack) is not
                          mistaken for a size difference
  * archives the pack's README / START_CLAUDE_TH / manifest / source sheets /
    previews under _source/<pack>/ (read-only originals) with the zip's sha256

Frame counts are the real delivered counts (walk 7, run 6, attack 9) - no frame
is duplicated to reach the 8/8/10 targets. No pixel is rotated, mirrored,
recoloured or redrawn.

--pivot-from-pack N: use the pack's suggested pivot when the measured ground
line / torso axis are within N px of it (otherwise the measured pivot).
Afterwards run tools/assets/trim_runtime_frames.py (runtime copies) and
godot --headless --path . --import.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import statistics
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CHAR = ROOT / "assets/characters/novice_male"
PACK_NAME = "Eternal_Realm_Novice_7_Direction_Animation_Draft_V1"
DIRS = ["N", "NE", "E", "S", "SW", "W", "NW"]
# pack animation -> (manifest animation key, frame folder, file-name token)
ANIMS = {
    "idle": ("idle", "idle", "idle"),
    "walk": ("walk", "walk", "walk"),
    "run": ("run", "run", "run"),
    "attack": ("attack_normal", "attack", "attack"),
    "hit": ("hit", "hit", "hit"),
}
ALPHA_SOLID = 40
SCALE_CLAMP = 0.06


def solid(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGBA"))[:, :, 3] > ALPHA_SOLID


def frame_metrics(path: Path) -> dict:
    a = solid(path)
    rows = np.where(a.any(axis=1))[0]
    top, bot = int(rows[0]), int(rows[-1])
    h = bot - top + 1
    band = a[top + int(h * 0.25): top + int(h * 0.55)]
    xs = np.where(band)[1]
    return {"top": top, "bottom": bot, "height": h, "torso_x": float(xs.mean()) if xs.size else 256.0}


def se_reference(manifest: dict, anim_key: str) -> float:
    """Tallest SE frame of this animation in on-screen source pixels."""
    d = manifest["animations"][anim_key]["directions"]["SE"]
    heights = [frame_metrics(CHAR / rel)["height"] for rel in d["frames"]]
    return max(heights) * float(d.get("scale_correction", 1.0))


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    ap = argparse.ArgumentParser(description="Import a Male Novice direction pack")
    ap.add_argument("pack")
    ap.add_argument("--zip", default=None)
    ap.add_argument("--pack-name", default=PACK_NAME)
    ap.add_argument("--anims", default=",".join(ANIMS))
    ap.add_argument("--pivot-from-pack", type=int, default=0)
    args = ap.parse_args()
    pack = Path(args.pack).resolve()
    zip_path = Path(args.zip).resolve() if args.zip else None
    pack_name = args.pack_name
    wanted = [a.strip() for a in args.anims.split(",") if a.strip()]
    pm = json.loads((pack / "manifest.json").read_text())
    mpath = CHAR / "manifest.json"
    manifest = json.loads(mpath.read_text())
    report: dict = {"pack": pack_name, "animations": {}, "not_imported": {}}

    for pack_anim, (key, folder, token) in ANIMS.items():
        if pack_anim not in wanted:
            continue
        anim_def = manifest["animations"][key]
        ref_h = se_reference(manifest, key)
        per_dir: dict = {}
        for d in DIRS:
            entry = pm["animations"][pack_anim][d]
            srcs = [pack / rel for rel in entry["frames"]]
            if len(srcs) != int(entry["frame_count"]):
                raise SystemExit(f"{pack_anim} {d}: manifest frame_count {entry['frame_count']} != {len(srcs)} files")
            mets = [frame_metrics(s) for s in srcs]
            per_dir[d] = {"srcs": srcs, "mets": mets, "entry": entry,
                          "raw_scale": ref_h / max(m["height"] for m in mets)}
        median_scale = statistics.median(v["raw_scale"] for v in per_dir.values())
        report["animations"][key] = {"se_reference_height": round(ref_h, 1),
                                     "median_scale": round(median_scale, 3), "directions": {}}
        for d, v in per_dir.items():
            rels = []
            for stale in (CHAR / folder).glob(f"novice_male_{token}_{d.lower()}_*.png"):
                stale.unlink()                     # a previous (draft) set of this direction is replaced
            for i, src in enumerate(v["srcs"]):
                rel = f"{folder}/novice_male_{token}_{d.lower()}_{i + 1:03d}.png"
                dst = CHAR / rel
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(src, dst)          # byte copy, pixels untouched
                rels.append(rel)
            mets = v["mets"]
            ground = max(m["bottom"] for m in mets) + 1
            axis = statistics.median(m["torso_x"] for m in mets)
            pivot = [int(round(axis)), int(ground)]
            pack_pivot = v["entry"].get("pivot", pm.get("pivot_suggested"))
            pivot_src = "measured"
            if args.pivot_from_pack > 0 and pack_pivot and abs(pack_pivot[0] - axis) <= args.pivot_from_pack \
                    and abs(pack_pivot[1] - ground) <= args.pivot_from_pack:
                pivot, pivot_src = [int(pack_pivot[0]), int(pack_pivot[1])], f"pack {pack_pivot} (measured {axis:.0f},{ground} within {args.pivot_from_pack} px)"
            sc = min(max(v["raw_scale"], median_scale * (1 - SCALE_CLAMP)), median_scale * (1 + SCALE_CLAMP))
            entry = v["entry"]
            if abs(float(entry["fps"]) - float(anim_def["fps"])) > 0.01 or bool(entry["loop"]) != bool(anim_def["loop"]):
                raise SystemExit(f"{key} {d}: pack fps/loop {entry['fps']}/{entry['loop']} differ from the SE animation")
            anim_def["directions"][d] = {
                "status": "draft",
                "pivot": pivot,
                "scale_correction": round(sc, 3),
                "frames": rels,
                "source": f"_source/{pack_name}/ frames/{pack_anim}/{d}",
                "pivot_note": (f"draft pack ({entry.get('status', '?')}); pivot {pivot_src}; x = median torso centre, y = ground line "
                               f"(feet {min(m['bottom'] for m in mets)}-{max(m['bottom'] for m in mets)}); "
                               f"scale: tallest frame {max(m['height'] for m in mets)} px -> SE reference "
                               f"{ref_h:.0f} px (raw {v['raw_scale']:.3f}, clamped to median {median_scale:.3f} +-6 %)"),
            }
            report["animations"][key]["directions"][d] = {
                "frames": len(rels), "target": int(entry.get("target_frame_count", len(rels))),
                "pivot": pivot, "pivot_source": pivot_src, "scale_correction": round(sc, 3),
                "height_px": [min(m["height"] for m in mets), max(m["height"] for m in mets)],
            }
        # keep the direction keys in Direction8 order (SE first as before, then the rest)
        order = ["SE"] + DIRS + [k for k in anim_def["directions"] if k not in DIRS and k != "SE"]
        anim_def["directions"] = {k: anim_def["directions"][k] for k in order if k in anim_def["directions"]}

    if pack_name == PACK_NAME:
        report["not_imported"]["death"] = ("pack ships only source/male_novice_death_fall_sprite_sheet.png "
                                           "(unsliced, overlapping rows, one direction missing) - kept as reference, "
                                           "SE death is used for every direction")
    manifest["draft_packs"] = sorted(set(manifest.get("draft_packs", []) + [pack_name]))
    mpath.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")

    # archive the pack documents and source sheets (read-only originals)
    arch = CHAR / "_source" / pack_name
    arch.mkdir(parents=True, exist_ok=True)
    for name in ("README.md", "START_CLAUDE_TH.md", "manifest.json"):
        if (pack / name).exists():
            shutil.copyfile(pack / name, arch / name)
    for sub in ("source", "previews", "docs"):
        if (pack / sub).is_dir():
            shutil.copytree(pack / sub, arch / sub, dirs_exist_ok=True)
    note = [f"Owner pack (draft, review required) imported 2026-12-12 by tools/assets/import_novice_direction_pack.py (anims: {', '.join(wanted)}).",
            "Not stored here (size / duplicates): the zip itself, sheets/ (same pixels",
            "as frames/), frames/ (copied byte-for-byte into ../../<anim>/novice_male_<anim>_<dir>_NNN.png),",
            "reference/ (copies of the SE packs already in _source/ and the turnaround)."]
    if zip_path is not None and zip_path.exists():
        note.append(f"zip: {zip_path.name}  size {zip_path.stat().st_size} bytes  sha256 {sha256(zip_path)}")
    (arch / "SOURCE.txt").write_text("\n".join(note) + "\n")
    (arch / "import_report.json").write_text(json.dumps(report, indent=1) + "\n")
    print(json.dumps(report, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
