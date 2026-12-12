#!/usr/bin/env python3
"""Builds assets/monsters/corrupted_slime/manifest.json (project schema v1)
from the owner's pack manifest kept in _source/pack/manifest.json.
Frame files were copied unchanged and renamed to the project convention:
<anim>/corrupted_slime_<anim>_<dir>_<NNN>.png  (dir lower-case, NNN 1-based).
Run: python3 -I tools/assets/convert_slime_pack.py"""
import json, os, sys
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
D = os.path.join(ROOT, "assets", "monsters", "corrupted_slime")
src = json.load(open(os.path.join(D, "_source", "pack", "manifest.json")))
pivot = list(src["pivot"])
out = {
    "schema_version": 1,
    "character_id": "corrupted_slime",
    "display_name": src.get("name", "Corrupted Slime"),
    "kind": "monster",
    "status": "prototype",
    "source": {
        "packs": [{
            "pack": "Eternal_Realm_Corrupted_Slime_Asset_Pack_v01.zip (owner upload, not stored in git: 82.7 MB; sha256 e489590770adb393a8e386defbe3964909dd2412a563932ab8aa5b215c206edd)",
            "original_manifest": "_source/pack/manifest.json",
            "animations": list(src["animations"].keys()),
            "received": "2026-12-12",
        }],
        "art_method": src.get("art_method", ""),
        "note": "Converted by tools/assets/convert_slime_pack.py. Pixels untouched; frames renamed only. Pivot from the pack manifest. Frames are imported at 256 px (process/size_limit) to save web download and GPU memory; the renderer keeps pivots in 512 px manifest units.",
    },
    "frame_width": src["frame_size"][0],
    "frame_height": src["frame_size"][1],
    "default_pivot": pivot,
    "render": {"default_scale": 0.30, "shadow": {"radius_x": 120, "radius_y": 36, "opacity": 0.42, "offset_y": -2}},
    "hitbox": {"x": -150, "y": -255, "w": 300, "h": 262},
    "collision": {"radius_x": 128, "radius_y": 52},
    "animations": {},
}
for anim, a in src["animations"].items():
    ev = []
    for e in a.get("events", []):
        ev.append({"frame": int(e["frame_index"]), "type": "attack_impact" if e.get("name") == "impact_visual" else e.get("name"),
                   "data": {"note": e.get("note", "")}})
    o = {"fps": round(1000.0 / a["frame_duration_ms"], 6), "loop": bool(a["loop"]), "directions": {}}
    if not a["loop"]:
        o["hold_last_frame"] = bool(a.get("hold_last_frame", False))
    if ev:
        o["events"] = ev
    for d in src["direction_order"]:
        n = len(a["directions"][d]["frames"])
        frames = ["%s/corrupted_slime_%s_%s_%03d.png" % (anim, anim, d.lower(), i + 1) for i in range(n)]
        for f in frames:
            if not os.path.exists(os.path.join(D, f)):
                sys.exit("missing " + f)
        o["directions"][d] = {"status": "prototype", "pivot": pivot, "frames": frames}
    out["animations"][anim] = o
json.dump(out, open(os.path.join(D, "manifest.json"), "w"), indent=2)
open(os.path.join(D, "manifest.json"), "a").write("\n")
print("ok", {k: len(v["directions"]) for k, v in out["animations"].items()})
