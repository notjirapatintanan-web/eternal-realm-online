#!/usr/bin/env python3
"""Greenwood Village world builder (G02).

Inputs (all data, no art is generated here):
  maps/greenwood_village/greenwood_village_001.layout.json  owner's 05_Map_Layout.json (verbatim copy)
  maps/greenwood_village/layout_overrides.json              documented deviations from the layout
  maps/greenwood_village/object_art.json                    layout object -> processed sprite
  maps/greenwood_village/ground_rules.json                  terrain letter -> ground tiles
  assets/environments/greenwood_village/metadata/slice_report.json (from tools/asset_importer)

Output:
  data/content/maps/map_greenwood_village.json   runtime map read by ContentDB / MapDef / GameScene
  assets/environments/greenwood_village/metadata/ASSET_MANIFEST.json

Static map data only (terrain, collision, objects, markers). Runtime state
(players, monsters, loot) never goes in this file - it stays server-side.

Usage: python3 tools/world_builder/build_greenwood.py
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAPS = ROOT / "maps/greenwood_village"
ENV = ROOT / "assets/environments/greenwood_village"
OUT_MAP = ROOT / "data/content/maps/map_greenwood_village.json"
OUT_MANIFEST = ENV / "metadata/ASSET_MANIFEST.json"
TILE_W, TILE_H = 128, 64
MAP_REVISION = 3      # bump when cell coordinates change meaning (old saved positions are then dropped)


def load(p: Path) -> dict:
    return json.loads(p.read_text())


def res(path: str) -> str:
    return "res://" + path


def stable_pick(variants: list, key: str, seed: int) -> str:
    h = int(hashlib.sha256(f"{seed}:{key}".encode()).hexdigest()[:8], 16)
    total = sum(int(w) for _, w in variants)
    r = h % total
    for tid, w in variants:
        r -= int(w)
        if r < 0:
            return tid
    return variants[-1][0]


def h01(key: str, seed: int) -> float:
    return int(hashlib.sha256(f"{seed}:{key}".encode()).hexdigest()[:8], 16) / 0xFFFFFFFF


def value_noise(x: float, y: float, scale: float, seed: int) -> float:
    """Smooth 0..1 value noise (bilinear, smoothstep) - deterministic on every build."""
    gx, gy = x / scale, y / scale
    x0, y0 = int(gx // 1), int(gy // 1)
    fx, fy = gx - x0, gy - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    v = lambda i, j: h01(f"n{i},{j}", seed)
    a = v(x0, y0) * (1 - fx) + v(x0 + 1, y0) * fx
    b = v(x0, y0 + 1) * (1 - fx) + v(x0 + 1, y0 + 1) * fx
    return a * (1 - fy) + b * fy


def main() -> int:
    layout = load(MAPS / "greenwood_village_001.layout.json")
    overrides = load(MAPS / "layout_overrides.json")
    art = load(MAPS / "object_art.json")
    fx = load(MAPS / "effects.json")
    rules = load(MAPS / "ground_rules.json")
    report = load(ENV / "metadata/slice_report.json")
    errors: list[str] = []

    W, H = int(layout["grid"]["width"]), int(layout["grid"]["height"])
    terrain = [list(r) for r in layout["terrain_rows"]]
    collision = [list(r) for r in layout["collision_rows"]]
    for ov in overrides.get("cells", []):
        x0, y0, w, h = ov["rect"]
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                if "terrain" in ov:
                    terrain[y][x] = ov["terrain"]
                if "collision" in ov:
                    collision[y][x] = ov["collision"]

    # object overrides (resized/moved footprints): vacate old cells, block new ones
    obj_over = overrides.get("objects", {})
    for o in layout["objects"]:
        ov = obj_over.get(o["id"])
        if ov is None:
            continue
        fp = o["footprint"]
        if o["blocks_movement"]:
            for y in range(fp["y"], fp["y"] + fp["height"]):
                for x in range(fp["x"], fp["x"] + fp["width"]):
                    collision[y][x] = "."
        nx, ny, nw, nh = ov["footprint"]
        o["footprint"] = {"x": nx, "y": ny, "width": nw, "height": nh}
    for o in layout["objects"]:
        if o["id"] in obj_over and o["blocks_movement"]:
            fp = o["footprint"]
            for y in range(fp["y"], fp["y"] + fp["height"]):
                for x in range(fp["x"], fp["x"] + fp["width"]):
                    if terrain[y][x] in "wb":
                        errors.append(f"{o['id']}: override footprint cell {x},{y} is water")
                    collision[y][x] = "#"

    sprites = {o["asset_id"]: o for o in report["objects"]}
    for d in report.get("decor", []):
        sprites.setdefault(d["tile_id"], {**d, "asset_id": d["tile_id"], "notes": "ground decor"})
    for d in report.get("derived", []):
        if "ground_pivot" in d:
            sprites[d["asset_id"]] = {**d, "notes": d["method"]}
    tiles = {t["tile_id"]: t for t in report["tiles"]}

    # ---------------------------------------------------------------- ground
    seed = int(rules["seed"])
    trules = rules["terrain"]
    defs: list[dict] = []
    def_index: dict[tuple, int] = {}
    group_luma: dict[str, float] = {}

    def def_for(tid: str, flip: bool, tint: float) -> int:
        key = (tid, flip, round(tint, 3))
        if key not in def_index:
            t = tiles[tid]
            cx, cy = t["atlas_position"]
            cw, ch = t["atlas_cell"]
            def_index[key] = len(defs)
            defs.append({"id": tid, "region": [cx, cy, cw, ch], "anchor": t["atlas_anchor"], "status": t["status"],
                         "flip": flip, "tint": round(tint, 3)})
        return def_index[key]

    def pick(rule: dict, letter: str, x: int, y: int) -> int:
        variants = rule.get("rows", {}).get(str(y), rule["variants"])
        if "rows" in rule and str(y) in rule["rows"] or rule.get("mode") != "patch":
            tid = stable_pick(variants, f"{x},{y}", seed)
            return def_for(tid, False, 1.0) if tid in tiles else -2
        base = sorted((v[0] for v in variants), key=lambda t: tiles[t].get("face_luma", 0.0))
        if any(t not in tiles for t in base):
            return -2
        if letter not in group_luma:
            group_luma[letter] = sum(tiles[t].get("face_luma", 0.0) for t in base) / len(base)
        n = value_noise(x, y, float(rule.get("patch", 4.0)), seed) + (h01(f"j{x},{y}", seed) - 0.5) * float(rule.get("jitter", 0.0))
        tid = base[min(len(base) - 1, max(0, int(n * len(base))))]
        accents = rule.get("accents", [])
        if accents and h01(f"a{x},{y}", seed) < float(rule.get("accent_chance", 0.0)):
            tid = stable_pick(accents, f"acc{x},{y}", seed)
        k = float(rule.get("luma_match", 0.0))
        luma = max(1.0, tiles[tid].get("face_luma", group_luma[letter]))
        tint = 1.0 + k * (group_luma[letter] / luma - 1.0)
        tn = float(rule.get("tint_noise", 0.0))
        if tn > 0:
            tint *= 1.0 + tn * (value_noise(x + 101, y + 57, 2.5, seed + 1) * 2 - 1)
        tint = round(min(1.15, max(0.85, tint)) / 0.02) * 0.02
        flip = bool(rule.get("flip", False)) and h01(f"f{x},{y}", seed) < 0.5
        return def_for(tid, flip, tint)

    cells: list[list[int]] = []
    water_cells: list[list[float]] = []
    for y in range(H):
        row = []
        for x in range(W):
            letter = terrain[y][x]
            rule = trules.get(letter)
            if rule is None:
                errors.append(f"no ground rule for terrain '{letter}' at {x},{y}")
                row.append(-1)
                continue
            if "same_as" in rule:
                rule = trules[rule["same_as"]]
            if rule.get("surface") == "water":
                # depth 0 at the banks .. 1 mid-river (column scan; the river runs along x)
                up = next((k for k in range(1, H) if y - k < 0 or terrain[y - k][x] not in "wb"), H)
                dn = next((k for k in range(1, H) if y + k >= H or terrain[y + k][x] not in "wb"), H)
                water_cells.append([x, y, round(min(1.0, (min(up, dn) - 0.5) / 2.0), 3)])
                if str(y) not in rule.get("rows", {}):
                    row.append(-1)
                    continue
            i = pick(rule, letter, x, y)
            if i == -2:
                errors.append(f"ground tile for '{letter}' at {x},{y} not in slice report")
                i = -1
            row.append(i)
        cells.append(row)
    used_tiles = sorted({d["id"] for d in defs})
    tile_defs = defs
    water = next((d for d in report.get("derived", []) if d["asset_id"] == "gv_tex_water_surface"), None)

    # ---------------------------------------------------------------- objects
    objects = []

    def sprite_rec(oid: str, asset: str, cfg: dict, footprint: list, blocks: bool, at: list | None, kind: str) -> dict:
        s = sprites.get(asset)
        if s is None:
            errors.append(f"{oid}: asset {asset} not in slice report")
            return {}
        mode = cfg.get("mode", "scale")
        if mode == "fit":
            fw, fh = footprint[2], footprint[3]
            scale = float(cfg.get("fit_k", art["default"]["fit_k"])) * (fw + fh) * TILE_W / 2 / s["width"]
        else:
            scale = float(cfg.get("scale", 1.0))
        sort = cfg.get("sort", "point" if at is not None else art["default"]["sort"])
        rec = {
            "id": oid, "kind": kind, "asset": asset, "texture": res(s["file_path"]),
            "size": [s["width"], s["height"]], "pivot": cfg.get("pivot", s["ground_pivot"]), "scale": round(scale, 4),
            "flip_h": bool(cfg.get("flip_h", False)), "footprint": footprint, "blocks": blocks,
            "sort": sort, "occlude": bool(cfg.get("occlude", art["default"]["occlude"])),
            "offset": cfg.get("offset", [0, 0]), "status": s["status"],
        }
        if at is not None:
            rec["at"] = at
        return rec

    hint_counter: dict[str, int] = {}
    for o in layout["objects"] + [{**e, "asset_hint": ""} for e in art.get("extra_objects", [])]:
        oid = o["id"]
        fp = o["footprint"]
        footprint = [fp["x"], fp["y"], fp["width"], fp["height"]]
        cfg = art["by_object"].get(oid)
        if cfg is None:
            hint = art["by_hint"].get(o["asset_hint"])
            if hint is None:
                errors.append(f"object {oid}: no art mapping for hint '{o['asset_hint']}'")
                continue
            i = hint_counter.get(o["asset_hint"], 0)
            hint_counter[o["asset_hint"]] = i + 1
            cfg = dict(hint)
            cfg["asset"] = hint["assets"][i % len(hint["assets"])]
        at = cfg.get("at")
        if at is None and cfg.get("sort", art["default"]["sort"]) == "point":
            at = [footprint[0] + footprint[2] / 2, footprint[1] + footprint[3] / 2]
        rec = sprite_rec(oid, cfg["asset"], cfg, footprint, bool(o["blocks_movement"]), at, o["category"])
        if rec:
            if "sort_footprint" in cfg:
                rec["footprint"] = cfg["sort_footprint"]   # depth relation line (bridge front parapet)
            objects.append(rec)
    for d in art.get("decor", []):
        rec = sprite_rec(d["id"], d["asset"], {"mode": "scale", "scale": d.get("scale", 1.0), "sort": "point",
                                                  "occlude": d.get("occlude", False), "offset": d.get("offset", [0, 0])},
                         [int(d["at"][0]), int(d["at"][1]), 1, 1], False, d["at"], "decor")
        if rec:
            rec["parent"] = d.get("parent", "")
            objects.append(rec)

    bd = art.get("bank_decor")
    if bd:
        x = float(bd["x_from"])
        i = 0
        bseed = int(bd["seed"])
        while x < float(bd["x_to"]):
            if not any(a <= x <= b for a, b in bd.get("skip_x", [])):
                asset, sc, _w = bd["assets"][int(h01(f"bd{i}", bseed) * len(bd["assets"])) % len(bd["assets"])]
                yy = float(bd["row_y"]) + h01(f"by{i}", bseed) * 0.25
                at = [round(x, 2), round(yy, 2)]
                rec = sprite_rec(f"bank_decor_{i:02d}", asset, {"mode": "scale", "scale": sc * (0.9 + 0.2 * h01(f"bs{i}", bseed)),
                                 "sort": "point", "occlude": False, "offset": [0, 0]}, [int(x), int(yy), 1, 1], False, at, "decor")
                if rec:
                    rec["parent"] = "river_bank"
                    objects.append(rec)
            lo, hi = bd["step"]
            x += lo + (hi - lo) * h01(f"bx{i}", bseed)
            i += 1

    # blocking footprints must agree with the collision grid
    for rec in objects:
        if not rec["blocks"]:
            continue
        x0, y0, w, h = rec["footprint"]
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                if collision[y][x] != "#":
                    errors.append(f"{rec['id']}: footprint cell {x},{y} is walkable in collision grid")

    # ---------------------------------------------------------------- markers / gameplay metadata
    marker_tiles = {n["id"]: n["tile"] for n in layout["npcs"]}
    npcs = []
    for n in overrides["npcs"]:
        if n.get("pos"):
            pos = n["pos"]
        elif n["marker"] in marker_tiles:
            tx, ty = marker_tiles[n["marker"]]
            pos = [tx + 0.5, ty + 0.5]
        else:
            errors.append(f"npc {n['npc']}: unknown marker {n['marker']}")
            continue
        cx, cy = int(pos[0]), int(pos[1])
        if collision[cy][cx] == "#":
            errors.append(f"npc {n['npc']} stands on a blocked cell {cx},{cy}")
        npcs.append({"npc": n["npc"], "pos": pos, "facing": n["facing"], "marker": n.get("marker")})
    used_markers = {n.get("marker") for n in npcs}
    npc_markers = [{"id": n["id"], "tile": n["tile"], "status": "npc placed (G03)" if n["id"] in used_markers else "placement_only"} for n in layout["npcs"]]
    ms = overrides["monster_spawns"]
    terr = next(z["rect"] for z in layout["zones"] if z["id"] == ms["territory_zone"])
    monster_spawns = []
    spawn_markers = []
    for i, m in enumerate(layout["monster_spawns"]):
        tx, ty = m["tile"]
        hh = float(ms["area_half"])
        area = [tx + 0.5 - hh, ty + 0.5 - hh, hh * 2, hh * 2]
        monster_spawns.append({"id": f"spawn_training_{i + 1:02d}", "monster": ms["monster"], "count": int(ms["count_per_marker"]),
                               "area": area, "territory": terr, "respawn": float(m.get("respawn_seconds", 12))})
        spawn_markers.append({"monster": m["monster_id"], "tile": m["tile"], "respawn_seconds": m.get("respawn_seconds", 0),
                              "status": "spawned (G03)"})
    plabels = overrides.get("portal_labels", {})
    portal_markers = [{"id": p["id"], "tile": p["tile"], "target_map": p["target_map"], "enabled": bool(p["enabled"]),
                       "required_level": p.get("required_level", 1), "reason": p.get("reason", ""),
                       **plabels.get(p["id"], {})} for p in layout["portals"]]
    sx, sy = layout["player_spawn"]
    zones = [{"id": z["id"], "rect": z["rect"], "safe": bool(z.get("safe", False)), "pvp": bool(z.get("pvp", False))} for z in layout["zones"]]

    out = {
        "schema_version": 1,
        "id": "map_greenwood_village",
        "revision": MAP_REVISION,
        "layout_id": layout["map_id"],
        "generated_by": "tools/world_builder/build_greenwood.py - do not edit by hand; edit maps/greenwood_village/*.json and rebuild",
        "name": {"en": "Greenwood Village", "th": "หมู่บ้านกรีนวูด"},
        "notes": "Greenwood Village G02 playable map built from the owner's 05_Map_Layout.json (48x48, [y][x], half-open footprints). Art = processed sprites from the owner's sheets (G01). Collision = layout collision_rows + layout_overrides.json.",
        "size": [W, H],
        "level_range": layout.get("recommended_level", [1, 10]),
        "safe_zone": False,
        "zones": zones,
        "pvp": bool(layout.get("pvp_enabled", False)),
        "ground": {"style": "tiles", "tint": "#55603f"},
        "ground_layer": {"atlas": res("assets/environments/greenwood_village/tilesets/greenwood_ground_atlas.png"),
                         "tiles": tile_defs, "cells": cells},
        "water_layer": {"texture": res(water["file_path"]), "texture_size": [water["width"], water["height"]],
                        "flow": [0.035, 0.012], "cells": water_cells, "status": water["status"]} if water else None,
        "terrain_rows": ["".join(r) for r in terrain],
        "collision_rows": ["".join(r) for r in collision],
        "music": None, "lighting": "day", "weather": "clear",
        "spawns": {"default": [sx + 0.5, sy + 0.5], "from_outskirts": list(overrides["legacy_link"]["arrival"])},
        "props": [],
        "objects": objects,
        "blocked": [],
        "portals": [overrides["legacy_link"]["portal"]],
        "portal_markers": portal_markers,
        "npcs": npcs,
        "npc_markers": npc_markers,
        "monster_spawns": monster_spawns,
        "monster_spawn_markers": spawn_markers,
        "training_ground": next((z["rect"] for z in layout["zones"] if z["id"] == "training_ground"), None),
    }
    # ---- G04 effects: per-asset emitters (sprite pixel space) + wind + ambient
    derived = {d["asset_id"]: d for d in report.get("derived", [])}
    sizes = {k: (int(v["width"]), int(v["height"])) for k, v in sprites.items()}
    n_fx = 0
    for rec in objects:
        a = rec["asset"]
        if a in fx["assets"]:
            em = []
            for e in fx["assets"][a]:
                if e["type"] not in fx["types"]:
                    errors.append(f"effects: unknown type {e['type']} on {a}")
                    continue
                w, h = sizes[a]
                pts = [e["px"]] if "px" in e else [e["rect"][:2], [e["rect"][0] + e["rect"][2], e["rect"][1] + e["rect"][3]]]
                if any(not (0 <= p[0] <= w and 0 <= p[1] <= h) for p in pts):
                    errors.append(f"effects: {e['type']} on {a} outside the sprite {w}x{h}")
                    continue
                e = dict(e)
                if "texture" in e:
                    d = derived.get(e["texture"])
                    if d is None:
                        errors.append(f"effects: texture {e['texture']} not derived")
                        continue
                    e["texture"] = res(d["file_path"])
                    e["frames"] = int(d.get("frames", 1))
                em.append(e)
            if em:
                rec["effects"] = em
                n_fx += len(em)
        amp = fx["wind"]["assets"].get(a)
        if amp:
            rec["wind"] = amp
    out["effect_types"] = fx["types"]
    out["ambient"] = {**fx["ambient"], "wind": {"speed": fx["wind"]["speed"], "min_quality": fx["wind"]["min_quality"]}}
    print(f"effects: {n_fx} emitters on {sum(1 for r in objects if 'effects' in r)} objects, wind on {sum(1 for r in objects if 'wind' in r)}")

    if errors:
        print("\n".join(errors))
        return 1
    # G05: once the owner edits the map in World Builder Studio, the runtime file
    # is the source of truth. Regenerating from the layout would discard those
    # edits, so it needs --force (the studio keeps every published version in
    # maps/_world_builder/<map>/history/ for rollback).
    if OUT_MAP.exists() and "--force" not in sys.argv:
        try:
            live = json.loads(OUT_MAP.read_text())
        except json.JSONDecodeError:
            live = {}
        if live.get("edited_by_world_builder"):
            print(f"REFUSED: {OUT_MAP.name} was edited in World Builder Studio; not overwriting. Re-run with --force to regenerate from the layout (edits are lost; history keeps old versions).")
            return 3
    OUT_MAP.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n")

    # ---------------------------------------------------------------- manifest
    used_assets = {o["asset"] for o in objects}
    placed = {}
    for o in objects:
        placed.setdefault(o["asset"], o)
    manifest = {"schema_version": 1, "pack": "Greenwood Village Complete Pack V1.0", "version": "1.0-g01",
                "generated_by": "tools/world_builder/build_greenwood.py", "objects": [], "tiles": [], "decor": []}
    for s in report["objects"]:
        p = placed.get(s["asset_id"])
        manifest["objects"].append({
            "asset_id": s["asset_id"], "asset_name": s["notes"] or s["asset_id"], "category": s["category"],
            "file_path": s["file_path"], "width": s["width"], "height": s["height"],
            "pivot": {"x": s["ground_pivot"][0], "y": s["ground_pivot"][1], "unit": "px"},
            "footprint": {"width": p["footprint"][2], "height": p["footprint"][3]} if p else None,
            "collision": {"type": "footprint_cells" if (p and p["blocks"]) else "none"},
            "default_scale": p["scale"] if p else 1.0, "render_layer": "ground_overlay" if (p and p["sort"] == "ground") else "objects",
            "occlusion_enabled": bool(p["occlude"]) if p else False, "walkable": bool(p and not p["blocks"]),
            "interactive": False, "animation": None, "asset_status": s["status"],
            "used_in_greenwood_g02": s["asset_id"] in used_assets, "version": 1,
            "source": {"sheet": "02_Environment_Assets.png", "rect": s["source_rect"]}})
    for d in report.get("derived", []):
        manifest["objects"].append({"asset_id": d["asset_id"], "asset_name": d["method"], "category": "derived",
                                    "file_path": d["file_path"], "width": d["width"], "height": d["height"],
                                    "pivot": ({"x": d["ground_pivot"][0], "y": d["ground_pivot"][1], "unit": "px"} if "ground_pivot" in d else None),
                                    "footprint": None, "collision": {"type": "none"}, "default_scale": 1.0,
                                    "render_layer": "water" if d["asset_id"] == "gv_tex_water_surface" else ("effects" if d["asset_id"].startswith("gv_fx_") else "objects"),
                                    "occlusion_enabled": False, "walkable": False, "interactive": False, "animation": None,
                                    "asset_status": d["status"], "used_in_greenwood_g02": True, "version": 1,
                                    "source": {"derived_from": "owner art", "method": d["method"], "replace_with": d["replace_with"]}})
    for t in report["tiles"]:
        manifest["tiles"].append({
            "tile_id": t["tile_id"], "terrain_type": t["terrain_type"], "tile_width": TILE_W, "tile_height": TILE_H,
            "runtime_size": t["runtime_size"], "transition_type": t["transition_type"], "walkable": t["walkable"],
            "movement_cost": t["movement_cost"], "atlas_position": t["atlas_position"], "atlas_cell": t["atlas_cell"],
            "atlas_anchor": t["atlas_anchor"], "diamond_ratio": t["diamond_ratio"], "asset_status": t["status"],
            "issues": t.get("issues", []), "used_in_greenwood_g02": t["tile_id"] in used_tiles,
            "source": {"sheet": "03_Ground_Tileset.png", "rect": t["source_rect"]}})
    for d in report["decor"]:
        manifest["decor"].append({"asset_id": d["tile_id"], "category": "decorations", "file_path": d["file_path"],
                                  "width": d["width"], "height": d["height"],
                                  "pivot": {"x": d["ground_pivot"][0], "y": d["ground_pivot"][1], "unit": "px"},
                                  "walkable": True, "asset_status": d["status"],
                                  "source": {"sheet": "03_Ground_Tileset.png", "rect": d["source_rect"]}})
    OUT_MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n")
    print(f"map: {len(objects)} objects, {len(used_tiles)} ground tiles ({len(tile_defs)} defs), {len(water_cells)} water cells, {len(npcs)} npcs, {sum(m['count'] for m in monster_spawns)} monsters, {W}x{H}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
