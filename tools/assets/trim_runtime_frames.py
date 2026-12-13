#!/usr/bin/env python3
"""Runtime frame trimming (G04 performance, KNOWN_ISSUES GV13).

The Corrupted Slime frames are 512x512 masters imported at 256 px, but only
~23 % of each canvas holds pixels. This tool writes a trimmed runtime copy of
every frame: the master is resized to the runtime size exactly as before
(premultiplied Lanczos, no pixel edits), then the fully transparent border is
cut off. `data/animation/frame_trim.json` records where the trimmed image sat
on the runtime canvas; `FrameLoader` rebuilds the full canvas with an
AtlasTexture margin, so pivots, frame sizes and depth sorting are unchanged.

The masters (and the pack originals in _source/) stay untouched; the web export
excludes the untrimmed masters (export_presets.cfg) so they are not downloaded.
Re-run after the frames change:  python3 tools/assets/trim_runtime_frames.py
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
REGISTRY = ROOT / "data/animation/frame_trim.json"
PAD = 2   # transparent pixels kept around the body (filtering / alpha border)

# character dir -> runtime canvas size (the size the importer used to cap at)
TARGETS = {
    "assets/monsters/corrupted_slime": 256,
    # Male Novice: 512 masters -> 384 runtime (on screen the character is at most
    # 512*0.36*2.2 = 405 px at max zoom, ~240 px at the default zoom). Needed once
    # the 7-direction draft pack added 224 frames (KNOWN_ISSUES D7).
    "assets/characters/novice_male": 384,
}


def frames_of(manifest: dict) -> list[str]:
    out: list[str] = []
    for anim in manifest["animations"].values():
        for d in anim.get("directions", {}).values():
            out.extend(d.get("frames", []))
    return sorted(set(out))


def sheets_of(manifest: dict) -> list[tuple[str, dict]]:
    """Sheet-only directions (e.g. Walk V14): (sheet path, direction data)."""
    out = []
    for anim in manifest["animations"].values():
        for d in anim.get("directions", {}).values():
            if not d.get("frames") and "sheet" in d:
                out.append((d["sheet"]["path"], d))
    return out


def res_to_fs(path: str, base: Path) -> Path:
    return ROOT / path[len("res://"):] if path.startswith("res://") else base / path


def runtime_image(src: Path, size: int) -> Image.Image:
    im = Image.open(src).convert("RGBA")
    if im.width != size:
        # premultiplied resize: no dark fringes from transparent RGB
        im = im.convert("RGBa").resize((size, round(im.height * size / im.width)), Image.LANCZOS).convert("RGBA")
    return im


def main() -> int:
    registry: dict = {"schema_version": 1, "generator": "tools/assets/trim_runtime_frames.py",
                      "notes": "original res path -> trimmed runtime file; offset = top-left of the trimmed image on the runtime canvas",
                      "frames": {}}
    total_before = total_after = 0
    for rel_dir, size in TARGETS.items():
        base = ROOT / rel_dir
        manifest = json.loads((base / "manifest.json").read_text())
        for rel in frames_of(manifest):
            src = base / rel
            master = Image.open(src).convert("RGBA")
            alpha = master.getchannel("A")
            lo, hi = alpha.getextrema()
            partial = any(alpha.histogram()[1:255])
            # same classes as Godot's Image.detect_alpha(): validation reports the master, not the resampled copy
            source_alpha = "blend" if partial else ("bit" if lo == 0 else "none")
            im = runtime_image(src, size)
            bbox = im.getchannel("A").getbbox()
            if bbox is None:
                bbox = (0, 0, 1, 1)
            x0, y0 = max(0, bbox[0] - PAD), max(0, bbox[1] - PAD)
            x1, y1 = min(im.width, bbox[2] + PAD), min(im.height, bbox[3] + PAD)
            cut = im.crop((x0, y0, x1, y1))
            dst = base / "_runtime" / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            cut.save(dst, optimize=True)
            total_before += im.width * im.height
            total_after += cut.width * cut.height
            registry["frames"][f"res://{rel_dir}/{rel}"] = {
                "file": f"res://{rel_dir}/_runtime/{rel}",
                "canvas": [im.width, im.height],
                "offset": [x0, y0],
                "size": [cut.width, cut.height],
                "source_size": [master.width, master.height],
                "source_alpha": source_alpha,
            }
        # Sheets: the WHOLE sheet is scaled uniformly (same factor as the frames,
        # e.g. 384/512) and never trimmed per frame - cells stay aligned, the
        # pack's pivot and frame order are unchanged. The pack original is untouched.
        frame_w = int(manifest.get("frame_width", 512))
        for sheet_path, d in sheets_of(manifest):
            src = res_to_fs(sheet_path, base)
            master = Image.open(src).convert("RGBA")
            cols, rows = int(d["sheet"]["columns"]), int(d["sheet"]["rows"])
            factor = size / frame_w
            cw, ch = round(master.width / cols * factor), round(master.height / rows * factor)
            out = master.convert("RGBa").resize((cw * cols, ch * rows), Image.LANCZOS).convert("RGBA")
            alpha = master.getchannel("A")
            source_alpha = "blend" if any(alpha.histogram()[1:255]) else ("bit" if alpha.getextrema()[0] == 0 else "none")
            dst = base / "_runtime" / "sheets" / src.name
            dst.parent.mkdir(parents=True, exist_ok=True)
            out.save(dst, optimize=True)
            res_path = sheet_path if sheet_path.startswith("res://") else f"res://{rel_dir}/{sheet_path}"
            total_before += master.width * master.height * factor * factor
            total_after += out.width * out.height
            registry["frames"][res_path] = {
                "file": f"res://{rel_dir}/_runtime/sheets/{src.name}",
                "canvas": [out.width, out.height], "offset": [0, 0], "size": [out.width, out.height],
                "source_size": [master.width, master.height], "source_alpha": source_alpha,
                "uniform_sheet_scale": round(factor, 6),
            }
        # remove runtime copies no longer listed (e.g. the previous walk set)
        listed = {e["file"] for e in registry["frames"].values()}
        for f in (base / "_runtime").rglob("*.png"):
            res = f"res://{f.relative_to(ROOT).as_posix()}"
            if res not in listed:
                f.unlink()
                imp = f.with_name(f.name + ".import")
                if imp.exists():
                    imp.unlink()
    registry["pixels_before"] = int(total_before)
    registry["pixels_after"] = int(total_after)
    REGISTRY.write_text(json.dumps(registry, indent=1) + "\n")
    print(f"{len(registry['frames'])} frames trimmed: {total_before} -> {total_after} px "
          f"({100.0 * total_after / max(1, total_before):.1f} %)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
