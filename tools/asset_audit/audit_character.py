#!/usr/bin/env python3
"""Eternal Realm Online - character animation asset audit.

Reads a v1 character manifest (assets/characters/<id>/manifest.json) and
measures every frame so problems are found with numbers, not by eye:

  * canvas size / mode / alpha depth (binary alpha => jagged edges)
  * ground contact line (lowest row with real coverage, sword tips ignored)
  * foot centre x (pivot candidate) and head centre x (drift / jump check)
  * silhouette height and opaque area (scale consistency between animations)
  * light fringe on the alpha edge (left-over background halo)

Usage:
  python3 -I tools/asset_audit/audit_character.py assets/characters/novice_male/manifest.json \
      [--json out.json] [--md out.md]

Requires Pillow and numpy. The tool never modifies art.
"""
from __future__ import annotations

import argparse
import json
import statistics
import sys
from pathlib import Path

import numpy as np
from PIL import Image

DIRECTIONS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
# Target frame counts from the master spec (section 08). Kept here only for the
# report; the game reads data/animation/animation_states.json.
TARGET_FRAMES = {"idle": 6, "walk": 8, "run": 8, "attack_normal": 10, "hit": 4, "death": 10}

ALPHA_SOLID = 128          # pixel counts as "body" above this alpha
CONTACT_MIN_PIXELS = 10    # a row needs this many solid pixels to count as ground contact
FOOT_BAND = 14             # rows above the contact line used for foot centre
HEAD_BAND = 70             # rows below the top used for head centre


def measure(path: Path) -> dict:
    im = Image.open(path)
    info = {"file": str(path), "size": list(im.size), "mode": im.mode}
    rgba = np.array(im.convert("RGBA"))
    a = rgba[..., 3]
    levels = np.unique(a)
    info["alpha_levels"] = int(len(levels))
    info["binary_alpha"] = bool(len(levels) <= 2)
    info["corner_alpha_max"] = int(max(a[0, 0], a[0, -1], a[-1, 0], a[-1, -1]))
    solid = a >= ALPHA_SOLID
    rows = np.where(solid.any(axis=1))[0]
    cols = np.where(solid.any(axis=0))[0]
    if len(rows) == 0:
        info["empty"] = True
        return info
    top, bottom = int(rows[0]), int(rows[-1])
    info["bbox"] = [int(cols[0]), top, int(cols[-1]), bottom]
    counts = solid.sum(axis=1)
    contact_rows = np.where(counts >= CONTACT_MIN_PIXELS)[0]
    contact = int(contact_rows[-1])
    info["contact_y"] = contact
    band = solid[max(0, contact - FOOT_BAND): contact + 1]
    ys, xs = np.nonzero(band)
    info["foot_center_x"] = round(float(xs.mean()), 1)
    info["foot_span"] = [int(xs.min()), int(xs.max())]
    head = solid[top: top + HEAD_BAND]
    ys, xs = np.nonzero(head)
    info["head_center_x"] = round(float(xs.mean()), 1)
    info["height_px"] = contact - top
    info["opaque_area"] = int(solid.sum())
    # Edge fringe: pixels with 0 < alpha < 255 that are much brighter than the body.
    rgb = rgba[..., :3].astype(np.float32)
    lum = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    edge = (a > 0) & (a < 200)
    body = a >= 250
    body_lum = float(lum[body].mean()) if body.any() else 0.0
    edge_lum = float(lum[edge].mean()) if edge.any() else body_lum
    info["body_luminance"] = round(body_lum, 1)
    info["edge_luminance"] = round(edge_lum, 1)
    info["light_fringe"] = bool(edge.any() and edge_lum - body_lum > 45)
    return info


def spread(values):
    return round(max(values) - min(values), 1) if values else 0


def audit(manifest_path: Path) -> dict:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    base = manifest_path.parent
    fw, fh = manifest.get("frame_width"), manifest.get("frame_height")
    report = {
        "character_id": manifest.get("character_id"),
        "manifest": str(manifest_path),
        "frame_size": [fw, fh],
        "animations": {},
        "missing": [],
        "issues": [],
    }
    for anim_name in sorted(set(list(TARGET_FRAMES) + list(manifest.get("animations", {})))):
        anim = manifest.get("animations", {}).get(anim_name)
        for d in DIRECTIONS:
            dir_data = (anim or {}).get("directions", {}).get(d)
            if not dir_data:
                report["missing"].append(f"{anim_name}/{d}")
                continue
            frames = []
            for rel in dir_data.get("frames", []):
                p = base / rel
                if not p.exists():
                    report["issues"].append({"severity": "error", "where": f"{anim_name}/{d}", "msg": f"missing file {rel}"})
                    continue
                frames.append(measure(p))
            key = f"{anim_name}/{d}"
            entry = {"frame_count": len(frames), "target": TARGET_FRAMES.get(anim_name), "frames": frames}
            if frames:
                contacts = [f["contact_y"] for f in frames]
                foot_x = [f["foot_center_x"] for f in frames]
                head_x = [f["head_center_x"] for f in frames]
                heights = [f["height_px"] for f in frames]
                entry.update({
                    "contact_y_median": statistics.median(contacts),
                    "contact_y_spread": spread(contacts),
                    "foot_x_mean": round(statistics.mean(foot_x), 1),
                    "head_x_mean": round(statistics.mean(head_x), 1),
                    "head_x_spread": spread(head_x),
                    "height_median": statistics.median(heights),
                    "height_spread": spread(heights),
                    "binary_alpha_frames": sum(1 for f in frames if f["binary_alpha"]),
                    "light_fringe_frames": sum(1 for f in frames if f["light_fringe"]),
                    "suggested_pivot": [round(statistics.mean(foot_x)), int(statistics.median(contacts))],
                })
                for i, f in enumerate(frames):
                    if f["size"] != [fw, fh]:
                        report["issues"].append({"severity": "error", "where": f"{key}#{i+1}", "msg": f"canvas {f['size']} != manifest {fw}x{fh}"})
                    if f["corner_alpha_max"] > 0:
                        report["issues"].append({"severity": "error", "where": f"{key}#{i+1}", "msg": "background not transparent (corner alpha > 0)"})
                    if entry["contact_y_median"] - f["contact_y"] > 12:
                        report["issues"].append({"severity": "warning", "where": f"{key}#{i+1}",
                                                 "msg": f"lowest solid row y={f['contact_y']} is {entry['contact_y_median'] - f['contact_y']}px above the animation's ground line ({entry['contact_y_median']}): character floats or both feet are lifted"})
                if entry["binary_alpha_frames"]:
                    report["issues"].append({"severity": "warning", "where": key,
                                             "msg": f"{entry['binary_alpha_frames']}/{len(frames)} frames have 1-bit alpha (from indexed GIF) - jagged edges when scaled; request PNG with full 8-bit alpha"})
                if entry["light_fringe_frames"]:
                    report["issues"].append({"severity": "warning", "where": key, "msg": f"{entry['light_fringe_frames']} frames show a light edge fringe (background halo)"})
                if entry["target"] and len(frames) != entry["target"]:
                    report["issues"].append({"severity": "info", "where": key, "msg": f"{len(frames)} frames, spec target {entry['target']}"})
                pivot = dir_data.get("pivot", manifest.get("default_pivot"))
                entry["manifest_pivot"] = pivot
            report["animations"][key] = entry
    # Cross-animation consistency (same direction).
    for d in DIRECTIONS:
        present = {k.split("/")[0]: v for k, v in report["animations"].items() if k.endswith("/" + d) and v.get("frames")}
        if "idle" in present and "walk" in present:
            i, w = present["idle"], present["walk"]
            ratio = w["height_median"] / i["height_median"]
            report.setdefault("cross", {})[d] = {
                "walk_vs_idle_height_ratio": round(ratio, 3),
                "head_x_delta_walk_minus_idle": round(w["head_x_mean"] - i["head_x_mean"], 1),
                "foot_x_delta_walk_minus_idle": round(w["foot_x_mean"] - i["foot_x_mean"], 1),
                "ground_delta_walk_minus_idle": w["contact_y_median"] - i["contact_y_median"],
            }
            if abs(ratio - 1) > 0.04:
                report["issues"].append({"severity": "warning", "where": f"idle/{d} vs walk/{d}",
                                         "msg": f"silhouette height differs by {abs(ratio-1)*100:.1f}% - visible size pop on transition"})
    return report


def to_markdown(r: dict) -> str:
    out = [f"# Asset audit — `{r['character_id']}`", "", f"Manifest: `{r['manifest']}`  ", f"Frame canvas: {r['frame_size'][0]}×{r['frame_size'][1]}", ""]
    out += ["## Animations present", "", "| Anim/Dir | Frames | Target | Ground y (median, spread) | Foot x mean | Head x spread | Height (median, spread) | 1-bit alpha | Suggested pivot | Manifest pivot |", "|---|---:|---:|---|---:|---:|---|---:|---|---|"]
    for k, e in r["animations"].items():
        if not e.get("frames"):
            continue
        out.append(f"| {k} | {e['frame_count']} | {e['target'] or '-'} | {e['contact_y_median']} (±{e['contact_y_spread']}) | {e['foot_x_mean']} | {e['head_x_spread']} | {e['height_median']} (±{e['height_spread']}) | {e['binary_alpha_frames']} | {e['suggested_pivot']} | {e['manifest_pivot']} |")
    out += ["", "## Per-frame measurements", ""]
    for k, e in r["animations"].items():
        if not e.get("frames"):
            continue
        out += [f"### {k}", "", "| # | bbox | ground y | foot x | head x | height | alpha levels |", "|---:|---|---:|---:|---:|---:|---:|"]
        for i, f in enumerate(e["frames"]):
            out.append(f"| {i+1} | {f['bbox']} | {f['contact_y']} | {f['foot_center_x']} | {f['head_center_x']} | {f['height_px']} | {f['alpha_levels']} |")
        out.append("")
    if r.get("cross"):
        out += ["## Cross-animation consistency", ""]
        for d, c in r["cross"].items():
            out.append(f"- **{d}**: walk/idle height ratio {c['walk_vs_idle_height_ratio']}, head-x delta {c['head_x_delta_walk_minus_idle']}px, foot-x delta {c['foot_x_delta_walk_minus_idle']}px, ground delta {c['ground_delta_walk_minus_idle']}px")
        out.append("")
    out += ["## Automated issues", ""]
    for i in r["issues"]:
        out.append(f"- **{i['severity']}** `{i['where']}` — {i['msg']}")
    if not r["issues"]:
        out.append("- none")
    out += ["", f"## Missing animation/direction combinations ({len(r['missing'])})", "", ", ".join(f"`{m}`" for m in r["missing"]), ""]
    return "\n".join(out)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("manifest", type=Path)
    ap.add_argument("--json", type=Path)
    ap.add_argument("--md", type=Path)
    args = ap.parse_args(argv)
    r = audit(args.manifest)
    if args.json:
        args.json.parent.mkdir(parents=True, exist_ok=True)
        args.json.write_text(json.dumps(r, indent=2), encoding="utf-8")
    md = to_markdown(r)
    if args.md:
        args.md.parent.mkdir(parents=True, exist_ok=True)
        args.md.write_text(md, encoding="utf-8")
    else:
        print(md)
    errors = [i for i in r["issues"] if i["severity"] == "error"]
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
