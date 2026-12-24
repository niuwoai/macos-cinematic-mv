#!/usr/bin/env python3
"""
QA & Preview Sheet Generator for macos-cinematic-mv.
Usage:
  python3 make_qa_sheets.py prep <photos_dir> <work_dir>
  python3 make_qa_sheets.py qa <video_mp4> <qa_out_dir> <duration_sec>
"""
import os
import sys
import subprocess
from PIL import Image, ImageOps, ImageDraw, ImageStat


def cmd_prep(photos_dir: str, work_dir: str):
    prev_dir = os.path.join(work_dir, "previews")
    masks_dir = os.path.join(work_dir, "masks")
    os.makedirs(prev_dir, exist_ok=True)

    files = sorted(
        f for f in os.listdir(photos_dir)
        if f.lower().endswith((".jpg", ".jpeg", ".png", ".webp", ".heic"))
    )
    print(f"Found {len(files)} photos in {photos_dir}")

    for f in files:
        base = os.path.splitext(f)[0]
        out = os.path.join(prev_dir, base + ".jpg")
        if not os.path.exists(out):
            im = ImageOps.exif_transpose(Image.open(os.path.join(photos_dir, f))).convert("RGB")
            im.thumbnail((1000, 1000), Image.Resampling.LANCZOS)
            im.save(out, quality=88)

    cols = 4
    rows = max(1, (len(files) + cols - 1) // cols)
    cw, ch = 360, 260
    sheet = Image.new("RGB", (cols * cw, rows * ch), (20, 20, 24))
    draw = ImageDraw.Draw(sheet)

    for idx, f in enumerate(files):
        r, c = divmod(idx, cols)
        x0, y0 = c * cw, r * ch
        base = os.path.splitext(f)[0]
        im = Image.open(os.path.join(prev_dir, base + ".jpg"))
        im.thumbnail((170, 215), Image.Resampling.LANCZOS)
        sheet.paste(im, (x0 + 6, y0 + 26))
        mp = os.path.join(masks_dir, base + "_mask.png")
        if os.path.exists(mp):
            mk = Image.open(mp).convert("RGB")
            mk.thumbnail((170, 215), Image.Resampling.LANCZOS)
            sheet.paste(mk, (x0 + 182, y0 + 26))
        draw.text((x0 + 8, y0 + 6), f"{idx+1:02d} {f}", fill=(255, 230, 150))

    sheet_path = os.path.join(work_dir, "all_photos_and_masks.jpg")
    sheet.save(sheet_path, quality=90)
    print(f"Saved photo+mask verification sheet: {sheet_path}")


def cmd_qa(video_mp4: str, qa_dir: str, duration: float):
    os.makedirs(qa_dir, exist_ok=True)
    step = max(1.0, duration / 40.0)
    overview = os.path.join(qa_dir, "qa_overview.jpg")
    subprocess.run(
        [
            "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
            "-i", video_mp4,
            "-vf", f"fps=1/{step:.3f},scale=270:480,tile=8x5:padding=4:margin=4:color=0x141418",
            "-frames:v", "1", overview,
        ],
        check=True,
    )

    sample_times = [0.0, 3.5, duration * 0.25, duration * 0.50, duration * 0.75, max(0.0, duration - 2.0), max(0.0, duration - 0.08)]
    for ts in sample_times:
        out_jpg = os.path.join(qa_dir, f"frame_{ts:.2f}.jpg")
        subprocess.run(
            [
                "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
                "-ss", f"{ts:.3f}", "-i", video_mp4, "-frames:v", "1", out_jpg,
            ],
            check=True,
        )

    for label, ts in [("first_frame", 0.0), ("last_frame", max(0.0, duration - 0.08))]:
        p = os.path.join(qa_dir, f"frame_{ts:.2f}.jpg")
        mean = ImageStat.Stat(Image.open(p).convert("L")).mean[0]
        ok = mean > 15.0
        print(f"{label} (t={ts:.2f}s): mean_luma={mean:.1f} non_black={ok}")
        if not ok:
            print(f"WARNING: {label} looks too dark/black!", file=sys.stderr)

    print(f"Saved 40-frame QA overview: {overview}")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    mode = sys.argv[1]
    if mode == "prep":
        cmd_prep(sys.argv[2], sys.argv[3])
    elif mode == "qa":
        cmd_qa(sys.argv[2], sys.argv[3], float(sys.argv[4]))
    else:
        print(f"Unknown mode: {mode}", file=sys.stderr)
        sys.exit(1)
