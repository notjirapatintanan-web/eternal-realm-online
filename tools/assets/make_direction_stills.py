#!/usr/bin/env python3
"""Cut the owner's 8-direction turnaround draft into PLACEHOLDER still frames.

Owner approval 2026-12-12: use the turnaround draft as a temporary still per
direction until the animated frames exist. The draft already has real
transparency; this script only crops each figure, scales it to the height of
the official SE idle (same ground pivot), and writes 512x512 PNGs. The draft
itself (assets/characters/novice_male/reference/) is never modified.

Figure order in the draft (checked by the asymmetric outfit: pauldron on the
LEFT shoulder, sword in the RIGHT hand): S, SW, W, NW, N, NE, E, SE.

Usage: python3 -I tools/assets/make_direction_stills.py [project_root]
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
CHAR = ROOT / "assets/characters/novice_male"
SRC = CHAR / "reference/novice_male_8dir_turnaround_draft.webp"
OUT = CHAR / "still"
ORDER = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
FRAME = 512
PIVOT = (256, 490)          # same ground pivot as the official idle SE
TARGET_HEIGHT = 474         # standing height of the official idle/walk SE (alpha > 128)
SKIP = {"SE"}               # SE has real animated frames


def runs(mask):
    out, start = [], None
    for i, v in enumerate(mask):
        if v and start is None:
            start = i
        if not v and start is not None:
            out.append((start, i))
            start = None
    if start is not None:
        out.append((start, len(mask)))
    return out


def main():
    im = Image.open(SRC).convert("RGBA")
    alpha = np.asarray(im)[..., 3]
    occ = alpha > 16
    boxes = []
    for y0, y1 in runs(occ.any(axis=1)):
        if y1 - y0 < 100:
            continue
        for x0, x1 in runs(occ[y0:y1].any(axis=0)):
            if x1 - x0 > 60:
                boxes.append((x0, y0, x1, y1))
    if len(boxes) != 8:
        raise SystemExit(f"expected 8 figures, found {len(boxes)}")
    OUT.mkdir(parents=True, exist_ok=True)
    report = {}
    for d, (x0, y0, x1, y1) in zip(ORDER, boxes):
        if d in SKIP:
            continue
        fig = im.crop((x0, y0, x1, y1))
        a = np.asarray(fig)[..., 3] > 128
        ys = np.where(a.any(axis=1))[0]
        top, bottom = int(ys[0]), int(ys[-1])
        feet = a[max(top, bottom - 24):bottom + 1]
        fx = np.where(feet.any(axis=0))[0]
        foot_cx = (fx[0] + fx[-1]) / 2.0
        s = TARGET_HEIGHT / float(bottom - top)
        fig = fig.resize((max(1, round(fig.width * s)), max(1, round(fig.height * s))), Image.LANCZOS)
        canvas = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
        px = round(PIVOT[0] - foot_cx * s)
        py = round(PIVOT[1] - bottom * s)
        canvas.alpha_composite(fig, (px, py)) if px >= 0 and py >= 0 else canvas.paste(fig, (px, py), fig)
        name = f"novice_male_still_{d.lower()}_001.png"
        canvas.save(OUT / name)
        report[d] = {"file": f"still/{name}", "scale": round(s, 4), "source_box": [x0, y0, x1, y1]}
        print(f"{d}: box {x0},{y0}-{x1},{y1} scale {s:.3f} -> {name}")
    (OUT / "stills_report.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
