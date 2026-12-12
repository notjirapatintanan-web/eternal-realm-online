#!/usr/bin/env python3
"""Greenwood Village G01 asset importer (repeatable).

Reads the owner's source sheets from
  assets/environments/greenwood_village/source/   (read-only, gdignored)
and writes processed runtime PNGs + metadata:
  assets/environments/greenwood_village/<category>/<asset_id>.png
  assets/environments/greenwood_village/tilesets/greenwood_ground_atlas.png
  assets/environments/greenwood_village/metadata/slice_report.json
  assets/environments/greenwood_village/previews/*.png   (QA contact sheets)

Rules (06_Final_Development_Prompt.md §5-§7):
* crop rectangles are explicit and were checked by eye against the sheet
  (not an equal grid); each crop keeps only the object's own connected
  silhouette so neighbours that poke into the rectangle are removed;
* cleanup removes the red/yellow matting halo ONLY on semi-transparent
  edge pixels (alpha < HALO_ALPHA); opaque red/yellow paint (roof tiles,
  banners, fire, flowers, lanterns) is never touched; no global chroma key;
* nothing is stretched: sprites keep their source pixels (scale is applied
  at render time from metadata); ground tiles are resampled uniformly
  (same factor on x and y) so the 2:1 diamond is preserved;
* the source files are never modified.

Usage:  python3 tools/asset_importer/greenwood_slice.py
Needs:  Python 3.10+, Pillow, numpy.
"""
from __future__ import annotations

import hashlib
import json
import sys
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ENV = ROOT / "assets/environments/greenwood_village"
SRC = ENV / "source"
SHEET_OBJ = SRC / "02_Environment_Assets.png"
SHEET_TILE = SRC / "03_Ground_Tileset.png"
EXPECTED_SHA = {
    "02_Environment_Assets.png": "2b8514b4e27628b9f19c98b93a10c7df0ff218be08a3f6e633ae2ab00f53de95",
    "03_Ground_Tileset.png": "df1d76a121623a0458dab017f9a5b47d9c9576ae60870512586deeddc0b5c01f",
}

ALPHA_FLOOR = 10      # alpha below this is matting noise -> 0
HALO_ALPHA = 160      # halo cleanup only touches pixels more transparent than this
OPAQUE_SNAP = 244     # sheet interiors are alpha 250-253; snap to 255 so props do not look see-through
ISO_DILATE = 3        # px: how far a silhouette may be "bridged" when isolating the object

RUNTIME_TILE_W = 128  # runtime diamond width (master 256x128 -> runtime 128x64)

# ---------------------------------------------------------------- object crops
# (asset_id, category, [x, y, w, h] in 02_Environment_Assets.png, status, notes)
# Rectangles were drawn around each object's real edges (component analysis,
# then checked visually in previews/objects_contact_*.png).
OBJECTS = [
    # row 1 - buildings
    ("gv_bld_cottage_stone_a", "buildings", [12, 0, 248, 282], "Prototype", "stone-roof cottage, chimney smoke"),
    ("gv_bld_cottage_thatch_a", "buildings", [258, 0, 228, 282], "Prototype", "thatch cottage, chimney smoke"),
    ("gv_bld_cottage_ivy_a", "buildings", [486, 30, 244, 252], "Prototype", "red-tile cottage with ivy"),
    ("gv_bld_tavern", "buildings", [736, 0, 388, 292], "Prototype", "tavern / inn with terrace"),
    ("gv_bld_blacksmith", "buildings", [1121, 0, 327, 283], "Prototype", "blacksmith forge, chimney smoke"),
    # row 2
    ("gv_bld_potion_shop", "buildings", [7, 276, 314, 262], "Prototype", "potion shop with awning"),
    ("gv_mkt_stall_produce", "market", [319, 309, 229, 209], "Prototype", "market stall: fruit and vegetables"),
    ("gv_mkt_stall_bakery", "market", [541, 318, 177, 198], "Prototype", "market stall: bread"),
    ("gv_str_well", "structures", [718, 309, 184, 219], "Prototype", "roofed stone well"),
    ("gv_lgt_lantern_post_a", "lighting", [896, 315, 96, 207], "Prototype", "lantern post"),
    ("gv_lgt_lantern_post_b", "lighting", [991, 335, 100, 189], "Prototype", "lantern post (short arm)"),
    ("gv_dec_signpost", "decorations", [1099, 325, 97, 201], "Prototype", "wooden signpost"),
    ("gv_str_stone_archway", "structures", [1192, 303, 248, 224], "Prototype", "ivy stone archway with banner"),
    # row 3
    ("gv_str_stone_bridge", "structures", [7, 527, 343, 184], "Prototype", "stone bridge with banner"),
    ("gv_mkt_hay_cart", "market", [355, 535, 207, 159], "Prototype", "hay cart"),
    ("gv_fur_crate_large", "furniture", [589, 548, 128, 131], "Prototype", ""),
    ("gv_fur_crate_medium", "furniture", [714, 576, 92, 99], "Prototype", ""),
    ("gv_fur_crate_small", "furniture", [800, 597, 75, 78], "Prototype", ""),
    ("gv_fur_barrel_large", "furniture", [887, 553, 89, 122], "Prototype", ""),
    ("gv_fur_barrel_small", "furniture", [975, 576, 78, 100], "Prototype", ""),
    ("gv_fur_sacks", "furniture", [1054, 568, 140, 106], "Prototype", "grain sacks"),
    ("gv_fur_bench", "furniture", [1208, 564, 229, 118], "Prototype", "wooden bench"),
    # row 4 - modular parts (not placed by the G02 layout)
    ("gv_bld_part_roof_moss", "buildings", [7, 703, 205, 149], "Prototype", "modular roof piece"),
    ("gv_bld_part_roof_red", "buildings", [205, 707, 197, 144], "Prototype", "modular roof piece"),
    ("gv_bld_part_roof_thatch", "buildings", [394, 709, 176, 140], "Prototype", "modular roof piece"),
    ("gv_bld_part_door_arch", "buildings", [572, 691, 134, 164], "Prototype", "modular stone door"),
    ("gv_bld_part_window_lit", "buildings", [714, 724, 118, 104], "Prototype", "modular lit window"),
    ("gv_str_stone_wall", "structures", [841, 700, 130, 145], "Prototype", "stone wall segment"),
    ("gv_str_fence_long", "structures", [982, 715, 174, 120], "Prototype", "wooden fence, long"),
    ("gv_str_fence_short", "structures", [1167, 723, 109, 109], "Prototype", "wooden fence, short"),
    ("gv_str_fence_corner", "structures", [1279, 718, 165, 116], "Prototype", "wooden fence, corner"),
    # row 5 - vegetation, rocks, landmarks
    ("gv_veg_bush_berry", "vegetation", [3, 932, 112, 115], "Prototype", "berry bush"),
    ("gv_veg_bush_flower", "vegetation", [105, 956, 86, 90], "Prototype", "flowering bush"),
    ("gv_veg_tree_red", "vegetation", [180, 862, 205, 203], "Prototype", "red-leaf tree"),
    ("gv_veg_tree_autumn", "vegetation", [373, 868, 183, 193], "Prototype", "autumn (orange) tree"),
    ("gv_veg_tree_dead", "vegetation", [550, 889, 174, 179], "Prototype", "bare dead tree"),
    ("gv_veg_stump", "vegetation", [699, 955, 132, 101], "Prototype", "tree stump with mushrooms"),
    ("gv_rck_boulders", "rocks", [825, 921, 171, 146], "Prototype", "mossy boulders"),
    ("gv_str_ancient_shrine", "structures", [983, 857, 222, 222], "Prototype", "ancient hooded-figure shrine"),
    ("gv_str_stream_waterfall", "structures", [1171, 883, 277, 180], "Prototype", "small stream with waterfall"),
]

# ---------------------------------------------------------------- ground tiles
# (tile_id, terrain_type, transition_type, walkable, movement_cost, [x, y, w, h], status)
# Rects cover the tile including its side "skirt". Rows follow 03_Ground_Tileset.png.
TILES = [
    # row 1 - grass (8 variants)
    ("gv_tile_grass_01", "grass", "full", True, 1.0, [16, 22, 176, 115], "Prototype"),
    ("gv_tile_grass_02", "grass", "full", True, 1.0, [189, 22, 174, 114], "Prototype"),
    ("gv_tile_grass_03", "grass", "full", True, 1.0, [364, 23, 173, 113], "Prototype"),
    ("gv_tile_grass_04", "grass", "full", True, 1.0, [544, 23, 178, 114], "Prototype"),
    ("gv_tile_grass_05", "grass", "full", True, 1.0, [723, 23, 180, 114], "Prototype"),
    ("gv_tile_grass_flowers_01", "grass", "decor", True, 1.0, [907, 21, 177, 116], "Prototype"),
    ("gv_tile_grass_flowers_02", "grass", "decor", True, 1.0, [1088, 21, 178, 116], "Prototype"),
    ("gv_tile_grass_stones_01", "grass", "decor", True, 1.0, [1265, 22, 174, 115], "Prototype"),
    # row 2 - dirt paths / stepping stones
    ("gv_tile_dirt_01", "dirt", "full", True, 1.0, [16, 158, 157, 108], "Prototype"),
    ("gv_tile_dirt_path_ne", "dirt", "path_straight", True, 1.0, [172, 156, 156, 109], "Prototype"),
    ("gv_tile_dirt_path_nw", "dirt", "path_straight", True, 1.0, [325, 154, 151, 110], "Prototype"),
    ("gv_tile_dirt_path_curve", "dirt", "path_curve", True, 1.0, [474, 155, 144, 107], "Prototype"),
    ("gv_tile_dirt_path_t", "dirt", "path_t", True, 1.0, [612, 159, 161, 110], "Prototype"),
    ("gv_tile_dirt_path_cross", "dirt", "path_cross", True, 1.0, [768, 152, 163, 116], "Prototype"),
    ("gv_tile_grass_stepstones_01", "grass", "decor", True, 1.0, [932, 159, 129, 97], "Prototype"),
    ("gv_tile_grass_stepstones_02", "grass", "decor", True, 1.0, [1061, 156, 126, 106], "Prototype"),
    ("gv_tile_grass_stepstones_03", "grass", "decor", True, 1.0, [1183, 158, 124, 97], "Prototype"),
    ("gv_tile_grass_stepstones_04", "grass", "decor", True, 1.0, [1307, 159, 131, 97], "Prototype"),
    # row 3 - cobblestone
    ("gv_tile_cobble_01", "cobblestone", "full", True, 1.0, [13, 285, 181, 121], "Prototype"),
    ("gv_tile_cobble_02", "cobblestone", "full", True, 1.0, [193, 286, 174, 117], "Prototype"),
    ("gv_tile_cobble_curve_01", "cobblestone", "path_curve", True, 1.0, [371, 286, 152, 127], "Prototype"),
    ("gv_tile_cobble_03", "cobblestone", "full", True, 1.0, [525, 286, 170, 112], "Prototype"),
    ("gv_tile_cobble_curve_02", "cobblestone", "path_curve", True, 1.0, [691, 288, 159, 123], "Prototype"),
    ("gv_tile_cobble_curve_03", "cobblestone", "path_curve", True, 1.0, [855, 288, 138, 120], "Prototype"),
    ("gv_tile_cobble_curve_04", "cobblestone", "path_curve", True, 1.0, [992, 287, 140, 121], "Prototype"),
    ("gv_tile_cobble_cross", "cobblestone", "path_cross", True, 1.0, [1130, 289, 176, 119], "Prototype"),
    ("gv_tile_cobble_t", "cobblestone", "path_t", True, 1.0, [1298, 287, 144, 116], "Prototype"),
    # row 4 - plaza / cobble-grass edges (drawn larger on the sheet)
    ("gv_tile_plaza_01", "plaza", "full", True, 1.0, [8, 407, 218, 137], "Prototype"),
    ("gv_tile_plaza_circle", "plaza", "feature", True, 1.0, [226, 408, 210, 135], "Prototype"),
    ("gv_tile_plaza_02", "plaza", "full", True, 1.0, [435, 405, 234, 141], "Prototype"),
    ("gv_tile_cobble_edge_grass_01", "cobblestone", "edge_grass", True, 1.0, [669, 419, 187, 121], "Prototype"),
    ("gv_tile_cobble_edge_grass_02", "cobblestone", "edge_grass", True, 1.0, [867, 425, 169, 107], "Prototype"),
    ("gv_tile_cobble_edge_grass_03", "cobblestone", "edge_grass", True, 1.0, [1050, 424, 159, 104], "Prototype"),
    ("gv_tile_cobble_edge_grass_04", "cobblestone", "edge_grass", True, 1.0, [1213, 427, 230, 97], "Prototype"),
    # row 5 - transitions
    ("gv_tile_cobble_to_grass_01", "cobblestone", "transition_grass", True, 1.0, [11, 551, 144, 99], "Prototype"),
    ("gv_tile_dirt_to_grass_01", "dirt", "transition_grass", True, 1.0, [155, 552, 137, 95], "Prototype"),
    ("gv_tile_dirt_to_grass_02", "dirt", "transition_grass", True, 1.0, [291, 552, 145, 98], "Prototype"),
    ("gv_tile_dirt_to_grass_03", "dirt", "transition_grass", True, 1.0, [434, 550, 135, 98], "Prototype"),
    ("gv_tile_dirt_to_grass_04", "dirt", "transition_grass", True, 1.0, [570, 552, 156, 101], "Prototype"),
    ("gv_tile_dirt_to_grass_05", "dirt", "transition_grass", True, 1.0, [730, 554, 177, 103], "Prototype"),
    ("gv_tile_grass_rocky_01", "grass", "decor", True, 1.2, [914, 550, 182, 108], "Prototype"),
    ("gv_tile_grass_rocky_02", "grass", "decor", True, 1.2, [1099, 550, 167, 109], "Prototype"),
    ("gv_tile_grass_rocky_03", "grass", "decor", True, 1.2, [1268, 547, 173, 113], "Prototype"),
    # row 6 - cliffs (raised blocks; not usable as flat ground)
    ("gv_tile_cliff_01", "rock_cliff", "block", False, 0.0, [11, 661, 178, 141], "Prototype"),
    ("gv_tile_cliff_02", "rock_cliff", "block", False, 0.0, [196, 659, 165, 138], "Prototype"),
    ("gv_tile_cliff_03", "rock_cliff", "block", False, 0.0, [368, 661, 159, 135], "Prototype"),
    ("gv_tile_cliff_04", "rock_cliff", "block", False, 0.0, [533, 662, 171, 123], "Prototype"),
    ("gv_tile_cliff_05", "rock_cliff", "block", False, 0.0, [708, 662, 152, 125], "Prototype"),
    ("gv_tile_cliff_06", "rock_cliff", "block", False, 0.0, [864, 659, 142, 127], "Prototype"),
    ("gv_tile_cliff_07", "rock_cliff", "block", False, 0.0, [1010, 676, 140, 112], "Prototype"),
    ("gv_tile_cliff_08", "rock_cliff", "block", False, 0.0, [1155, 673, 144, 117], "Prototype"),
    ("gv_tile_cliff_09", "rock_cliff", "block", False, 0.0, [1301, 666, 140, 126], "Prototype"),
    # row 7 - riverbank / water / waterfall
    ("gv_tile_riverbank_01", "riverbank", "edge_water", False, 0.0, [5, 812, 164, 125], "Prototype"),
    ("gv_tile_riverbank_02", "riverbank", "edge_water", False, 0.0, [170, 811, 151, 122], "Prototype"),
    ("gv_tile_riverbank_03", "riverbank", "edge_water", False, 0.0, [321, 805, 123, 130], "Prototype"),
    ("gv_tile_water_rocks_01", "water", "edge_water", False, 0.0, [445, 813, 137, 126], "Prototype"),
    ("gv_tile_water_rocks_02", "water", "edge_water", False, 0.0, [581, 811, 142, 130], "Prototype"),
    ("gv_tile_riverbank_04", "riverbank", "edge_water", False, 0.0, [712, 813, 135, 127], "Prototype"),
    ("gv_tile_riverbank_05", "riverbank", "edge_water", False, 0.0, [847, 810, 143, 131], "Prototype"),
    ("gv_tile_riverbank_06", "riverbank", "edge_water", False, 0.0, [991, 806, 147, 131], "Prototype"),
    ("gv_tile_waterfall_01", "waterfall", "feature", False, 0.0, [1138, 811, 147, 126], "Prototype"),
    ("gv_tile_waterfall_02", "waterfall", "feature", False, 0.0, [1285, 808, 160, 127], "Prototype"),
    # row 8 - small ground decor (sprites, not tiles)
    ("gv_gdec_rock_mound", "decor", "decor", True, 1.0, [20, 976, 120, 73], "Prototype"),
    ("gv_gdec_pebbles_01", "decor", "decor", True, 1.0, [154, 998, 52, 38], "Prototype"),
    ("gv_gdec_pebbles_02", "decor", "decor", True, 1.0, [240, 985, 70, 50], "Prototype"),
    ("gv_gdec_pebbles_03", "decor", "decor", True, 1.0, [322, 981, 145, 57], "Prototype"),
    ("gv_gdec_grass_tuft_01", "decor", "decor", True, 1.0, [505, 1003, 50, 36], "Prototype"),
    ("gv_gdec_grass_tuft_02", "decor", "decor", True, 1.0, [588, 992, 42, 48], "Prototype"),
    ("gv_gdec_grass_tuft_03", "decor", "decor", True, 1.0, [675, 986, 62, 57], "Prototype"),
    ("gv_gdec_fern_01", "decor", "decor", True, 1.0, [776, 986, 75, 65], "Prototype"),
    ("gv_gdec_fern_02", "decor", "decor", True, 1.0, [876, 986, 78, 65], "Prototype"),
    ("gv_gdec_flowers_white_01", "decor", "decor", True, 1.0, [985, 972, 84, 76], "Prototype"),
    ("gv_gdec_flowers_white_02", "decor", "decor", True, 1.0, [1069, 973, 70, 74], "Prototype"),
    ("gv_gdec_flowers_red", "decor", "decor", True, 1.0, [1146, 976, 84, 72], "Prototype"),
    ("gv_gdec_flowers_pink", "decor", "decor", True, 1.0, [1238, 978, 82, 70], "Prototype"),
    ("gv_gdec_shrub", "decor", "decor", True, 1.0, [1343, 976, 80, 69], "Prototype"),
]


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def is_halo(rgb: np.ndarray) -> np.ndarray:
    """Saturated red or yellow matting colour (vectorised over [..., 3])."""
    r = rgb[..., 0].astype(int)
    g = rgb[..., 1].astype(int)
    b = rgb[..., 2].astype(int)
    red = (r > 120) & (r - g > 60) & (r - b > 60)
    yellow = (r > 150) & (g > 120) & (b < 90) & (r - b > 90) & (g - b > 70)
    return red | yellow


def cleanup(px: np.ndarray) -> tuple[np.ndarray, dict]:
    """Halo + noise cleanup on an RGBA array (copy returned)."""
    out = px.copy()
    a = out[..., 3]
    halo = (a < HALO_ALPHA) & (a > 0) & is_halo(out[..., :3])
    noise = (a > 0) & (a < ALPHA_FLOOR)
    stats = {"halo_px_removed": int(halo.sum()), "noise_px_removed": int((noise & ~halo).sum())}
    a[halo | noise] = 0
    snap = a >= OPAQUE_SNAP
    stats["alpha_snapped_px"] = int((snap & (a < 255)).sum())
    a[snap] = 255
    out[..., 3] = a
    out[a == 0, :3] = 0
    return out, stats


def _dilate(m: np.ndarray, r: int) -> np.ndarray:
    out = m.copy()
    for _ in range(r):
        n = out.copy()
        n[1:, :] |= out[:-1, :]
        n[:-1, :] |= out[1:, :]
        n[:, 1:] |= out[:, :-1]
        n[:, :-1] |= out[:, 1:]
        out = n
    return out


def isolate(px: np.ndarray) -> tuple[np.ndarray, int]:
    """Keep only the largest connected silhouette (alpha>=40 seeds, bridged by
    ISO_DILATE px) plus its soft edge; drops neighbour fragments in the rect."""
    a = px[..., 3]
    solid = a >= 40
    h, w = solid.shape
    grown = _dilate(solid, ISO_DILATE)
    lab = np.zeros((h, w), np.int32)
    best, best_n, cur = 0, 0, 0
    for y0 in range(h):
        for x0 in range(w):
            if not grown[y0, x0] or lab[y0, x0]:
                continue
            cur += 1
            q = deque([(y0, x0)])
            lab[y0, x0] = cur
            n = 0
            while q:
                y, x = q.popleft()
                n += int(solid[y, x])
                for yy, xx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                    if 0 <= yy < h and 0 <= xx < w and grown[yy, xx] and not lab[yy, xx]:
                        lab[yy, xx] = cur
                        q.append((yy, xx))
            if n > best_n:
                best, best_n = cur, n
    keep = _dilate(lab == best, 2)
    out = px.copy()
    dropped = int(((a > 0) & ~keep).sum())
    out[~keep] = 0
    return out, dropped


def trim(px: np.ndarray, pad: int = 2) -> tuple[np.ndarray, list[int]]:
    ys, xs = np.nonzero(px[..., 3] > 0)
    y0, y1 = max(0, ys.min() - pad), min(px.shape[0], ys.max() + 1 + pad)
    x0, x1 = max(0, xs.min() - pad), min(px.shape[1], xs.max() + 1 + pad)
    return px[y0:y1, x0:x1], [int(x0), int(y0)]


def edge_halo_left(px: np.ndarray) -> int:
    a = px[..., 3]
    return int(((a > 0) & (a < 200) & is_halo(px[..., :3])).sum())


def ground_pivot(px: np.ndarray) -> list[int]:
    """Lowest solid point's x (median of the bottom solid row) and that row's y:
    the front contact point of the object with the ground."""
    solid = px[..., 3] >= 128
    rows = np.nonzero(solid.any(axis=1))[0]
    yb = int(rows.max())
    xs = np.nonzero(solid[yb])[0]
    return [int(np.median(xs)), yb]


def tile_diamond(px: np.ndarray) -> dict:
    """Measure a ground tile's top face: width = widest solid row; the first row
    that reaches 97 % of that width is the face's left/right corner row (for
    raised blocks the vertical sides below keep the same width)."""
    solid = px[..., 3] >= 128
    widths = solid.sum(axis=1)
    rows = np.nonzero(widths)[0]
    top = int(rows.min())
    wmax = int(widths.max())
    corner = int(rows[np.argmax(widths[rows] >= 0.97 * wmax)])
    xs = np.nonzero(solid[corner])[0]
    return {"top": top, "corner_y": corner, "left": int(xs.min()), "right": int(xs.max()) + 1,
            "bottom": int(rows.max()) + 1}


def checker(size: tuple[int, int], c1, c2, cell=16) -> Image.Image:
    w, h = size
    im = Image.new("RGBA", size, c1)
    px = im.load()
    for y in range(h):
        for x in range(w):
            if ((x // cell) + (y // cell)) % 2:
                px[x, y] = c2
    return im


def contact_sheet(items: list[tuple[str, Image.Image]], bg, cols: int, cell: tuple[int, int]) -> Image.Image:
    rows = (len(items) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cell[0], rows * cell[1]), bg)
    for i, (_, im) in enumerate(items):
        t = im.copy()
        t.thumbnail((cell[0] - 8, cell[1] - 8))
        x = (i % cols) * cell[0] + (cell[0] - t.width) // 2
        y = (i // cols) * cell[1] + (cell[1] - t.height) // 2
        sheet.alpha_composite(t, (x, y))
    return sheet


# ---------------------------------------------------------------- derived assets
# The tileset has no seamless open-water tile (MISSING_ASSETS W1). To show a
# continuous river we synthesise a tileable water surface ONLY from the water
# pixels of the owner's riverbank tiles (image quilting with minimum-error
# seams, then a wrap-around feather so it tiles). No new colours/shapes are
# painted; status stays Prototype and the owner can replace the file 1:1.
WATER_REGION = (440, 800, 1140, 945)   # row 7 of 03_Ground_Tileset.png (riverbank/water tiles)
WATER_BLOCK, WATER_OVERLAP, WATER_SIZE, WATER_SEED = 20, 6, 256, 4801


def _min_cut_cols(err: np.ndarray) -> np.ndarray:
    """Vertical minimum-error boundary through an HxO overlap; True = take new block."""
    h, w = err.shape
    e = err.copy()
    for i in range(1, h):
        for j in range(w):
            e[i, j] += e[i - 1, max(j - 1, 0):min(j + 2, w)].min()
    m = np.zeros((h, w), bool)
    j = int(e[-1].argmin())
    for i in range(h - 1, -1, -1):
        m[i, j:] = True
        if i > 0:
            lo = max(j - 1, 0)
            j = lo + int(e[i - 1, lo:min(j + 2, w)].argmin())
    return m


def water_surface(tile_sheet: np.ndarray, out_dir: Path) -> dict:
    x0, y0, x1, y1 = WATER_REGION
    px = tile_sheet.astype(int)
    r, g, b, a = px[..., 0], px[..., 1], px[..., 2], px[..., 3]
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    water = np.zeros(a.shape, bool)
    sub = (a > 240) & (g >= r - 3) & (b >= g - 12) & (mx - mn < 34)   # low-saturation blue-grey = water
    water[y0:y1, x0:x1] = sub[y0:y1, x0:x1]
    bsz, ov = WATER_BLOCK, WATER_OVERLAP
    step = bsz - ov
    src = tile_sheet[..., :3].astype(float)
    pool = np.stack([src[y:y + bsz, x:x + bsz] for y in range(y0, y1 - bsz, 3) for x in range(x0, x1 - bsz, 3)
                     if water[y:y + bsz, x:x + bsz].mean() > 0.93])
    rng = np.random.default_rng(WATER_SEED)
    n = WATER_SIZE // step + 2
    out = np.zeros((step * n + ov, step * n + ov, 3))
    for by in range(n):
        for bx in range(n):
            y, x = by * step, bx * step
            if bx == 0 and by == 0:
                out[y:y + bsz, x:x + bsz] = pool[rng.integers(len(pool))]
                continue
            cost = np.zeros(len(pool))
            if bx > 0:
                cost += ((pool[:, :, :ov] - out[y:y + bsz, x:x + ov]) ** 2).sum((1, 2, 3))
            if by > 0:
                cost += ((pool[:, :ov, :] - out[y:y + ov, x:x + bsz]) ** 2).sum((1, 2, 3))
            blk = pool[rng.choice(np.where(cost <= cost.min() * 1.15 + 1e-6)[0])]
            mask = np.ones((bsz, bsz), bool)
            if bx > 0:
                mask[:, :ov] &= _min_cut_cols(((blk[:, :ov] - out[y:y + bsz, x:x + ov]) ** 2).sum(2))
            if by > 0:
                mask[:ov, :] &= _min_cut_cols(((blk[:ov, :] - out[y:y + ov, x:x + bsz]) ** 2).sum(2).T).T
            reg = out[y:y + bsz, x:x + bsz]
            reg[mask] = blk[mask]
    t = out[:WATER_SIZE, :WATER_SIZE]
    t2 = np.roll(t, (WATER_SIZE // 2, WATER_SIZE // 2), (0, 1))
    yy, xx = np.mgrid[0:WATER_SIZE, 0:WATER_SIZE]
    d = np.minimum(np.minimum(xx, WATER_SIZE - 1 - xx), np.minimum(yy, WATER_SIZE - 1 - yy)).astype(float)
    w = np.clip(d / 28.0, 0, 1)[..., None]
    final = (t * w + t2 * (1 - w)).clip(0, 255).astype(np.uint8)
    path = out_dir / "greenwood_water_surface.png"
    Image.fromarray(final, "RGB").save(path, optimize=True)
    return {"asset_id": "gv_tex_water_surface", "file_path": str(path.relative_to(ROOT)), "width": WATER_SIZE,
            "height": WATER_SIZE, "tileable": True, "status": "Prototype",
            "method": f"image quilting of {len(pool)} {bsz}px water blocks from 03_Ground_Tileset.png rect {list(WATER_REGION)}, seed {WATER_SEED}",
            "replace_with": "owner-painted seamless water texture (MISSING_ASSETS W1)"}


# Front parapet of the stone bridge (arch face, front railing, front pillars) cut
# from the same sprite with a polygon mask, so it can be drawn OVER a character
# walking on the deck (06 §09 "split foreground"). Polygon in the stored
# (unmirrored) sprite's pixel coordinates.
BRIDGE_FRONT_POLY_FLIPPED = [(84, 50), (128, 50), (150, 44), (185, 32), (262, 20), (306, 20), (318, 40),
                             (332, 58), (332, 175), (84, 175)]


def bridge_front_layer(report: dict) -> dict:
    from PIL import ImageDraw
    rec = next(o for o in report["objects"] if o["asset_id"] == "gv_str_stone_bridge")
    im = Image.open(ROOT / rec["file_path"]).convert("RGBA")
    poly = [(im.width - 1 - x, y) for x, y in BRIDGE_FRONT_POLY_FLIPPED]
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.paste(im, (0, 0), mask)
    a = np.minimum(np.asarray(im)[..., 3], np.asarray(mask))
    arr = np.asarray(out).copy()
    arr[..., 3] = a
    path = ENV / "structures" / "gv_str_stone_bridge_front.png"
    Image.fromarray(arr, "RGBA").save(path, optimize=True)
    return {"asset_id": "gv_str_stone_bridge_front", "file_path": str(path.relative_to(ROOT)), "width": im.width,
            "height": im.height, "ground_pivot": rec["ground_pivot"], "status": "Prototype",
            "method": "polygon mask of gv_str_stone_bridge (same canvas/pivot) - front parapet drawn over the deck",
            "replace_with": "bridge delivered as separate deck + front railing layers (MISSING_ASSETS #10)"}


# Falling-leaf particle strips: the single fallen leaves painted at the foot of
# each tree sprite (owner pixels) are cut out as connected alpha islands and
# packed into a strip of equal cells (particle animation frames, chosen at random).
LEAF_CELL = 16
LEAF_MAX = 8


def fallen_leaves(report: dict, asset_id: str) -> dict:
    from scipy import ndimage
    rec = next(o for o in report["objects"] if o["asset_id"] == asset_id)
    im = np.asarray(Image.open(ROOT / rec["file_path"]).convert("RGBA"))
    h = im.shape[0]
    y0 = int(h * 0.78)
    a = im[y0:, :, 3] > 110
    lab, n = ndimage.label(a)
    cands = []
    for i, sl in enumerate(ndimage.find_objects(lab), start=1):
        hh, ww = sl[0].stop - sl[0].start, sl[1].stop - sl[1].start
        area = int((lab[sl] == i).sum())
        rgb = im[y0:, :, :3][sl][lab[sl] == i].astype(int)
        warm = float((rgb[:, 0] - rgb[:, 2]).mean())   # leaves are red/orange, not grey roots
        if 3 <= ww <= LEAF_CELL - 2 and 2 <= hh <= LEAF_CELL - 2 and 6 <= area <= 90 and warm > 40:
            cands.append((area, sl, i))
    cands.sort(key=lambda c: -c[0])
    picks = cands[:LEAF_MAX]
    strip = np.zeros((LEAF_CELL, LEAF_CELL * max(1, len(picks)), 4), np.uint8)
    for k, (_, sl, i) in enumerate(picks):
        cut = im[y0:, :][sl].copy()
        cut[..., 3] = np.where(lab[sl] == i, cut[..., 3], 0)
        hh, ww = cut.shape[:2]
        oy, ox = (LEAF_CELL - hh) // 2, k * LEAF_CELL + (LEAF_CELL - ww) // 2
        strip[oy:oy + hh, ox:ox + ww] = cut
    fx = ENV / "effects"
    fx.mkdir(parents=True, exist_ok=True)
    out_id = asset_id.replace("gv_veg_", "gv_fx_leaves_")
    path = fx / f"{out_id}.png"
    Image.fromarray(strip, "RGBA").save(path, optimize=True)
    return {"asset_id": out_id, "file_path": str(path.relative_to(ROOT)), "width": int(strip.shape[1]),
            "height": LEAF_CELL, "frames": len(picks), "status": "Prototype",
            "method": f"{len(picks)} fallen leaves cut from the foot of {asset_id} (alpha islands, rows >= 78%)",
            "replace_with": "painted falling-leaf VFX sheet (MISSING_ASSETS FX)"}


def main() -> int:
    errors: list[str] = []
    for name, want in EXPECTED_SHA.items():
        got = sha256(SRC / name)
        if got != want:
            errors.append(f"{name}: sha256 {got} != expected {want} (source changed?)")
    if errors:
        print("\n".join(errors))
        return 1
    obj_sheet = np.array(Image.open(SHEET_OBJ).convert("RGBA"))
    tile_sheet = np.array(Image.open(SHEET_TILE).convert("RGBA"))
    report: dict = {"generator": "tools/asset_importer/greenwood_slice.py", "objects": [], "tiles": [], "decor": []}
    previews = ENV / "previews"
    previews.mkdir(parents=True, exist_ok=True)

    obj_imgs: list[tuple[str, Image.Image]] = []
    for aid, cat, (x, y, w, h), status, notes in OBJECTS:
        crop = obj_sheet[y:y + h, x:x + w]
        halo_before = edge_halo_left(crop)
        clean, st = cleanup(crop)
        iso_px, dropped = isolate(clean)
        final, off = trim(iso_px)
        halo_after = edge_halo_left(final)
        out = ENV / cat / f"{aid}.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        im = Image.fromarray(final, "RGBA")
        im.save(out, optimize=True)
        obj_imgs.append((aid, im))
        report["objects"].append({
            "asset_id": aid, "category": cat, "file_path": str(out.relative_to(ROOT)),
            "source_rect": [x, y, w, h], "trim_offset": off, "width": im.width, "height": im.height,
            "ground_pivot": ground_pivot(final), "status": status, "notes": notes,
            "halo_edge_px_before": halo_before, "halo_edge_px_after": halo_after,
            "neighbour_px_dropped": dropped, **st})

    tile_imgs: list[tuple[str, Image.Image]] = []
    atlas_cells: list[tuple[str, Image.Image, dict]] = []
    for tid, terrain, trans, walk, cost, (x, y, w, h), status in TILES:
        crop = tile_sheet[y:y + h, x:x + w]
        halo_before = edge_halo_left(crop)
        clean, st = cleanup(crop)
        iso_px, dropped = isolate(clean)
        final, off = trim(iso_px, pad=0)
        im = Image.fromarray(final, "RGBA")
        rec = {"tile_id": tid, "terrain_type": terrain, "transition_type": trans, "walkable": walk,
               "movement_cost": cost, "source_rect": [x, y, w, h], "status": status,
               "halo_edge_px_before": halo_before, "halo_edge_px_after": edge_halo_left(final),
               "neighbour_px_dropped": dropped, **st}
        if terrain == "decor":
            out = ENV / "decorations" / f"{tid}.png"
            out.parent.mkdir(parents=True, exist_ok=True)
            im.save(out, optimize=True)
            rec.update({"file_path": str(out.relative_to(ROOT)), "width": im.width, "height": im.height,
                        "ground_pivot": ground_pivot(final)})
            report["decor"].append(rec)
            tile_imgs.append((tid, im))
            continue
        d = tile_diamond(final)
        dw = d["right"] - d["left"]
        scale = RUNTIME_TILE_W / dw
        nw, nh = max(1, round(im.width * scale)), max(1, round(im.height * scale))
        small = im.resize((nw, nh), Image.LANCZOS)
        face_h = (d["corner_y"] - d["top"]) * 2
        ratio = dw / max(1, face_h)
        rec.update({"master_diamond_w": dw, "master_face_h_est": face_h, "diamond_ratio": round(ratio, 3),
                    "runtime_scale": round(scale, 4), "runtime_size": [nw, nh],
                    # anchor = centre of the top face (between its left/right corners)
                    "runtime_anchor": [round((d["left"] + dw / 2) * scale), round(d["corner_y"] * scale)]})
        if abs(ratio - 2.0) > 0.15:
            rec.setdefault("issues", []).append(
                f"top face is {ratio:.2f}:1, not 2:1 - uniform scale keeps the art, so the tile overlaps its neighbours vertically")
        sp = np.asarray(small).astype(float)
        solid = sp[..., 3] > 200
        rec["face_luma"] = round(float((sp[..., :3][solid] @ [0.299, 0.587, 0.114]).mean()), 2) if solid.any() else 0.0
        atlas_cells.append((tid, small, rec))
        tile_imgs.append((tid, im))
        report["tiles"].append(rec)

    # ---- ground atlas: fixed cells; each tile's top-face centre sits at ATLAS_ANCHOR in its cell
    cell_w, cell_h = 160, 160
    anchor = (80, 56)
    cols = 8
    rows = (len(atlas_cells) + cols - 1) // cols
    atlas = Image.new("RGBA", (cols * cell_w, rows * cell_h), (0, 0, 0, 0))
    for i, (tid, small, rec) in enumerate(atlas_cells):
        cx, cy = (i % cols) * cell_w, (i // cols) * cell_h
        ax, ay = rec["runtime_anchor"]
        ox, oy = anchor[0] - ax, anchor[1] - ay
        cell = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
        cell.alpha_composite(small, (0, 0), (max(0, -ox), max(0, -oy))) if (ox < 0 or oy < 0) else cell.alpha_composite(small, (ox, oy))
        if ox < 0 or oy < 0 or ox + small.width > cell_w or oy + small.height > cell_h:
            rec["status"] = "Needs Alignment"
            rec.setdefault("issues", []).append("runtime tile larger than its atlas cell; clipped")
        atlas.alpha_composite(cell, (cx, cy))
        rec["atlas_position"] = [cx, cy]
        rec["atlas_cell"] = [cell_w, cell_h]
        rec["atlas_anchor"] = list(anchor)
    tiles_dir = ENV / "tilesets"
    tiles_dir.mkdir(parents=True, exist_ok=True)
    atlas.save(tiles_dir / "greenwood_ground_atlas.png", optimize=True)

    # ---- derived assets (built only from the owner's own pixels; see DERIVED docs)
    report["derived"] = [water_surface(tile_sheet, tiles_dir), bridge_front_layer(report),
                         fallen_leaves(report, "gv_veg_tree_red"), fallen_leaves(report, "gv_veg_tree_autumn")]

    # ---- QA previews (on dark, light and checker backgrounds)
    for tag, bg in (("dark", (30, 28, 26, 255)), ("light", (236, 228, 210, 255)), ("green", (60, 140, 60, 255))):
        contact_sheet(obj_imgs, bg, 8, (190, 190)).convert("RGB").save(previews / f"objects_contact_{tag}.jpg", quality=86)
        contact_sheet(tile_imgs, bg, 10, (160, 120)).convert("RGB").save(previews / f"tiles_contact_{tag}.jpg", quality=86)

    meta = ENV / "metadata"
    meta.mkdir(parents=True, exist_ok=True)
    report["source_sha256"] = EXPECTED_SHA
    (meta / "slice_report.json").write_text(json.dumps(report, indent=1, ensure_ascii=False) + "\n")
    print(f"objects {len(report['objects'])}  tiles {len(report['tiles'])}  decor {len(report['decor'])}")
    print("halo edge px after cleanup (objects):", sum(o["halo_edge_px_after"] for o in report["objects"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
