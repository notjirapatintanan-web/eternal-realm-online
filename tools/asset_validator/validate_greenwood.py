#!/usr/bin/env python3
"""Greenwood Village asset + map validator (G01/G02 QA).

Checks
  * ASSET_MANIFEST.json: unique ids, files exist, PNG dimensions match, RGBA,
    alpha present, crop bounds inside the source sheet, required fields,
    no "Ready" status on an asset with open issues;
  * runtime map (data/content/maps/map_greenwood_village.json): object textures
    exist, footprints inside the map, blocking footprints are blocked,
    reachability (8-neighbour, no corner cutting - same rule as the engine's
    AStarGrid2D DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES) from the player spawn to
    every NPC marker, monster-spawn marker, portal marker, gate, bridge cell
    and the legacy link portal;
  * 10x10 seam test images for grass / cobblestone / dirt / water and an
    effective top-down blueprint of the collision grid.

Writes assets/environments/greenwood_village/metadata/validation_report.json
and previews/tile_test_10x10_*.jpg, previews/blueprint_effective.png.
Exit code 1 if any error.

Usage: python3 tools/asset_validator/validate_greenwood.py
"""
from __future__ import annotations

import json
import sys
from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
ENV = ROOT / "assets/environments/greenwood_village"
MANIFEST = ENV / "metadata/ASSET_MANIFEST.json"
MAP = ROOT / "data/content/maps/map_greenwood_village.json"
SHEET_SIZE = (1448, 1086)
TILE_W, TILE_H = 128, 64


def res_to_path(p: str) -> Path:
    return ROOT / p.removeprefix("res://")


def main() -> int:
    errors: list[str] = []
    warnings: list[str] = []
    man = json.loads(MANIFEST.read_text())
    m = json.loads(MAP.read_text())

    # ------------------------------------------------------------ manifest
    seen: set[str] = set()
    obj_required = ["asset_id", "asset_name", "category", "file_path", "width", "height", "pivot", "footprint",
                    "collision", "default_scale", "render_layer", "occlusion_enabled", "walkable", "interactive",
                    "animation", "asset_status", "version"]
    for rec in man["objects"] + man["decor"]:
        aid = rec["asset_id"]
        if aid in seen:
            errors.append(f"duplicate asset id {aid}")
        seen.add(aid)
        if rec in man["objects"]:
            for k in obj_required:
                if k not in rec:
                    errors.append(f"{aid}: missing field {k}")
        p = ROOT / rec["file_path"]
        if not p.exists():
            errors.append(f"{aid}: file missing {rec['file_path']}")
            continue
        im = Image.open(p)
        if rec.get("category") == "derived" and rec.get("render_layer") == "water":
            # tileable texture: opposite edges must continue each other (wrap seam ~ interior variation)
            import numpy as np
            arr = np.asarray(im.convert("RGB")).astype(float)
            wrap = (np.abs(arr[:, 0] - arr[:, -1]).mean() + np.abs(arr[0] - arr[-1]).mean()) / 2
            inner = (np.abs(arr[:, 1:] - arr[:, :-1]).mean() + np.abs(arr[1:] - arr[:-1]).mean()) / 2
            if wrap > inner * 1.6:
                errors.append(f"{aid}: not tileable (wrap seam {wrap:.1f} vs interior {inner:.1f})")
            continue
        if im.mode != "RGBA":
            errors.append(f"{aid}: not RGBA ({im.mode})")
        if im.size != (rec["width"], rec["height"]):
            errors.append(f"{aid}: size {im.size} != manifest {rec['width']}x{rec['height']}")
        a = im.getchannel("A")
        lo, hi = a.getextrema()
        if rec.get("render_layer") == "effects":
            # particle strip (soft-edged leaves cut from the trees): transparent cells, visible body
            if lo != 0 or hi < 160:
                errors.append(f"{aid}: effect strip alpha range {lo}-{hi}")
            continue
        if lo != 0 or hi != 255:
            errors.append(f"{aid}: alpha range {lo}-{hi} (needs transparent background and opaque body)")
        if "rect" not in rec["source"]:
            continue
        x, y, w, h = rec["source"]["rect"]
        if x < 0 or y < 0 or x + w > SHEET_SIZE[0] or y + h > SHEET_SIZE[1]:
            errors.append(f"{aid}: crop rect outside the source sheet")
        piv = rec["pivot"]
        if not (0 <= piv["x"] <= rec["width"] and 0 <= piv["y"] <= rec["height"]):
            errors.append(f"{aid}: pivot outside the image")
    for t in man["tiles"]:
        tid = t["tile_id"]
        if tid in seen:
            errors.append(f"duplicate tile id {tid}")
        seen.add(tid)
        if t["asset_status"] == "Ready" and any("clipped" in i for i in t["issues"]):
            errors.append(f"{tid}: marked Ready but clipped")
    atlas = Image.open(ENV / "tilesets/greenwood_ground_atlas.png")

    # ------------------------------------------------------------ map
    W, H = m["size"]
    coll = m["collision_rows"]
    blocked = [[c == "#" for c in row] for row in coll]
    for o in m["objects"]:
        if not res_to_path(o["texture"]).exists():
            errors.append(f"object {o['id']}: texture missing {o['texture']}")
        x, y, w, h = o["footprint"]
        if x < 0 or y < 0 or x + w > W or y + h > H:
            errors.append(f"object {o['id']}: footprint outside the map")
        if o["blocks"]:
            for yy in range(y, y + h):
                for xx in range(x, x + w):
                    blocked[yy][xx] = True
    for n in m["npcs"]:
        cx, cy = int(n["pos"][0]), int(n["pos"][1])
        blocked[cy][cx] = True   # NPCs occupy their cell (MapDef does the same)

    def walk(c):
        return 0 <= c[0] < W and 0 <= c[1] < H and not blocked[c[1]][c[0]]

    sx, sy = (int(v) for v in m["spawns"]["default"])
    if not walk((sx, sy)):
        errors.append("player spawn is blocked")
    dist = {(sx, sy): 0}
    q = deque([(sx, sy)])
    while q:
        x, y = q.popleft()
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                n = (x + dx, y + dy)
                if not walk(n) or n in dist:
                    continue
                if dx and dy and not (walk((x + dx, y)) and walk((x, y + dy))):
                    continue   # no corner cutting
                dist[n] = dist[(x, y)] + 1
                q.append(n)
    walkable = sum(1 for yy in range(H) for xx in range(W) if walk((xx, yy)))

    def reach_adjacent(tile) -> bool:
        x, y = tile
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if (x + dx, y + dy) in dist:
                    return True
        return False

    targets = []
    for n in m["npc_markers"]:
        targets.append(("npc " + n["id"], tuple(n["tile"])))
    for s in m["monster_spawn_markers"]:
        targets.append(("monster spawn " + s["monster"], tuple(s["tile"])))
    for p in m["portal_markers"]:
        targets.append(("portal marker " + p["id"], tuple(p["tile"])))
    for name, rect in (("north gate", (22, 0)), ("south gate", (22, 47)), ("bridge north", (23, 35)), ("bridge south", (24, 39))):
        targets.append((name, rect))
    lp = m["portals"][0]["rect"]
    targets.append(("legacy link portal", (lp[0] + 1, lp[1])))
    tg = m.get("training_ground")
    if tg:
        targets.append(("training ground centre", (tg[0] + tg[2] // 2, tg[1] + tg[3] // 2)))
    reach = []
    for name, t in targets:
        ok = reach_adjacent(t)
        reach.append({"target": name, "tile": list(t), "reachable": ok})
        if not ok:
            errors.append(f"unreachable: {name} at {t}")
    for n in m["npcs"]:
        targets.append(("npc " + n["npc"], (int(n["pos"][0]), int(n["pos"][1]))))
        r = reach_adjacent((int(n["pos"][0]), int(n["pos"][1])))
        reach.append({"target": "npc " + n["npc"], "tile": [int(n["pos"][0]), int(n["pos"][1])], "reachable": r})
        if not r:
            errors.append(f"unreachable: npc {n['npc']}")
    safe = [z["rect"] for z in m["zones"] if z["safe"]]
    for sp in m["monster_spawns"]:
        ax, ay, aw, ah = sp["area"]
        tx, ty, tw, th = sp["territory"]
        if ax < tx or ay < ty or ax + aw > tx + tw or ay + ah > ty + th:
            errors.append(f"{sp['id']}: spawn area outside its territory")
        for sx0, sy0, sw, sh in safe:
            if tx < sx0 + sw and sx0 < tx + tw and ty < sy0 + sh and sy0 < ty + th:
                errors.append(f"{sp['id']}: territory overlaps a safe zone")
        free = sum(1 for yy in range(int(ay), int(ay + ah)) for xx in range(int(ax), int(ax + aw)) if walk((xx, yy)) and (xx, yy) in dist)
        if free < sp["count"]:
            errors.append(f"{sp['id']}: only {free} reachable walkable cells for {sp['count']} monsters")
    # river cells other than the bridge deck must be blocked
    for y in range(35, 40):
        for x in range(W):
            if m["terrain_rows"][y][x] == "w" and not blocked[y][x]:
                errors.append(f"water cell {x},{y} is walkable")
    unreached = walkable - len(dist)
    if unreached:
        warnings.append(f"{unreached} walkable cells not reachable from spawn (8-neighbour, no corner cutting)")

    # ------------------------------------------------------------ 10x10 seam tests
    tiles = {t["tile_id"]: t for t in man["tiles"]}

    def tile_img(tid):
        t = tiles[tid]
        x, y = t["atlas_position"]
        cw, ch = t["atlas_cell"]
        return atlas.crop((x, y, x + cw, y + ch)), t["atlas_anchor"]

    def ten_by_ten(ids: list[str], name: str):
        canvas = Image.new("RGBA", (10 * TILE_W + 200, 10 * TILE_H + 260), (24, 22, 20, 255))
        ox, oy = canvas.width // 2, 90
        for s in range(19):
            for x in range(10):
                y = s - x
                if not 0 <= y < 10:
                    continue
                tid = ids[(x * 7 + y * 3) % len(ids)]
                im, (ax, ay) = tile_img(tid)
                cx = ox + (x - y) * TILE_W // 2
                cy = oy + (x + y + 1) * TILE_H // 2
                canvas.alpha_composite(im, (cx - ax, cy - ay))
        canvas.convert("RGB").save(ENV / "previews" / f"tile_test_10x10_{name}.jpg", quality=88)

    ten_by_ten(["gv_tile_grass_01", "gv_tile_grass_02", "gv_tile_grass_03", "gv_tile_grass_04", "gv_tile_grass_05"], "grass")
    ten_by_ten(["gv_tile_cobble_01", "gv_tile_cobble_02", "gv_tile_cobble_03"], "cobblestone")
    ten_by_ten(["gv_tile_dirt_01"], "dirt")
    ten_by_ten(["gv_tile_riverbank_05", "gv_tile_water_rocks_01"], "water")

    # ------------------------------------------------------------ effective blueprint
    cell = 16
    bp = Image.new("RGB", (W * cell, H * cell), (0, 0, 0))
    d = ImageDraw.Draw(bp)
    colors = {"g": (120, 131, 98), "c": (200, 180, 150), "d": (172, 146, 110), "w": (84, 126, 140), "b": (220, 200, 160)}
    for y in range(H):
        for x in range(W):
            col = colors.get(m["terrain_rows"][y][x], (255, 0, 255))
            if blocked[y][x]:
                col = tuple(int(c * 0.45) for c in col)
            d.rectangle([x * cell, y * cell, x * cell + cell - 1, y * cell + cell - 1], fill=col)
    for name, t in targets:
        d.ellipse([t[0] * cell + 3, t[1] * cell + 3, t[0] * cell + cell - 4, t[1] * cell + cell - 4], fill=(240, 200, 60))
    d.ellipse([sx * cell + 2, sy * cell + 2, sx * cell + cell - 3, sy * cell + cell - 3], fill=(40, 120, 230))
    bp.save(ENV / "previews" / "blueprint_effective.png")

    report = {"errors": errors, "warnings": warnings, "walkable_cells": walkable, "reachable_cells": len(dist),
              "targets": reach, "assets_checked": len(man["objects"]) + len(man["decor"]), "tiles_checked": len(man["tiles"])}
    (ENV / "metadata/validation_report.json").write_text(json.dumps(report, indent=1) + "\n")
    print(f"assets {report['assets_checked']}, tiles {report['tiles_checked']}, walkable {walkable}, reachable {len(dist)}, "
          f"targets {sum(r['reachable'] for r in reach)}/{len(reach)}")
    for w in warnings:
        print("WARN", w)
    for e in errors:
        print("ERROR", e)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
