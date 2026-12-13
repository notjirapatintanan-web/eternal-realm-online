#!/usr/bin/env python3
"""Build review GIFs from the frames recorded in the real game by
tests/capture/capture_walk_v14.tscn (run with --fixed-fps 50).

    python3 -I tools/assets/make_walk_v14_gifs.py <capture_dir> <out_dir>

Normal-speed GIFs take every 2nd recorded frame (50 -> 25 fps, 40 ms each) so
they play in real time. Slow GIFs (N, SE, SW) keep every recorded frame at
40 ms = 0.5x speed. Each frame is placed so the player's ground point stays in
the same spot of the GIF and is labelled with the animation key and frame
(from the game, not guessed).
"""
from __future__ import annotations

import sys
from pathlib import Path

import shutil
import subprocess
import tempfile

from PIL import Image, ImageDraw, ImageFont


def load_log(cap: Path):
    rows = []
    zoom = 1.0
    for line in (cap / "log.txt").read_text().splitlines():
        if line.startswith("# zoom"):
            zoom = float(line.split()[2])
            continue
        if line.startswith("#"):
            continue
        n, seg, key, frame, facing, state, sv, scale, fps, pos = line.split("\t")
        px, py = (int(v) for v in pos.strip("()").split(","))
        rows.append(dict(n=int(n), seg=seg, key=key, frame=int(frame), facing=facing, state=state,
                         speed=float(sv), fps=float(fps), pos=(px, py), zoom=zoom))
    return rows


def build(cap: Path, rows, out: Path, step: int, label: str, crop=(240, 290)):
    if not rows:
        return None
    z = rows[0]["zoom"]
    w, h = int(crop[0] * z), int(crop[1] * z)
    anchor = (w // 2, h - int(40 * z))
    try:
        font = ImageFont.load_default(size=max(12, int(9 * z)))
    except TypeError:
        font = ImageFont.load_default()
    frames = []
    for r in rows[::step]:
        f = cap / f"f{r['n']:05d}.png"
        if not f.exists():
            continue
        canvas = Image.new("RGB", (w, h), (24, 24, 24))
        im = Image.open(f).convert("RGB")
        canvas.paste(im, (anchor[0] - r["pos"][0], anchor[1] - r["pos"][1]))
        d = ImageDraw.Draw(canvas)
        n_frames = 28 if r["key"].startswith("walk_") else None
        txt = f"{r['key']}  frame {r['frame'] + 1}" + (f"/{n_frames}" if n_frames else "") + f"  {label}"
        d.rectangle((0, h - int(22 * z / 1.3) - 6, w, h), fill=(0, 0, 0))
        d.text((6, h - int(22 * z / 1.3) - 3), txt, fill=(235, 220, 170), font=font)
        frames.append(canvas)
    # Frames play at 25 fps: MP4 (full detail) + GIF (lighter, ffmpeg palette).
    tmp = Path(tempfile.mkdtemp())
    try:
        for i, fr in enumerate(frames):
            fr.save(tmp / f"{i:05d}.png")
        mp4 = out.with_suffix(".mp4")
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-framerate", "25", "-i", str(tmp / "%05d.png"),
                        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2",
                        str(mp4)], check=True)
        gw = min(w, 300)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-framerate", "25", "-i", str(tmp / "%05d.png"),
                        "-vf", f"scale={gw}:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];"
                               "[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle",
                        "-loop", "0", str(out)], check=True)
    finally:
        shutil.rmtree(tmp)
    return out, len(frames)


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    cap, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    rows = load_log(cap)

    def seg(prefixes):
        return [r for r in rows if any(r["seg"].startswith(p) for p in prefixes)]

    jobs = [
        ("walk_v14_8_directions.gif", seg(["dir_"]), 2, "game speed (25 fps)"),
        ("walk_v14_slow_N.gif", seg(["slow_lead_N", "slow_N", "slow_stop_N"]), 1, "0.5x slow"),
        ("walk_v14_slow_SE.gif", seg(["slow_lead_SE", "slow_SE", "slow_stop_SE"]), 1, "0.5x slow"),
        ("walk_v14_slow_SW.gif", seg(["slow_lead_SW", "slow_SW", "slow_stop_SW"]), 1, "0.5x slow"),
        ("walk_v14_turning.gif", seg(["turn"]), 2, "game speed"),
        ("walk_v14_walk_stop_idle.gif", seg(["stopgo_"]), 2, "game speed"),
        ("walk_v14_walk_run_attack.gif", seg(["mix_", "atk_"]), 2, "game speed"),
    ]
    for name, rs, step, label in jobs:
        res = build(cap, rs, out / name, step, label)
        if res:
            p, n = res
            print(f"{p.name}: {n} frames, GIF {p.stat().st_size / 1e6:.1f} MB, MP4 {p.with_suffix('.mp4').stat().st_size / 1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
