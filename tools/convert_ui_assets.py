#!/usr/bin/env python3
"""Offline cutout converter for Crook's Bar UI & branding assets.

Converts dark-background JPEG artwork into clean, anti-aliased, tight-cropped
RGBA PNG files with decontaminated edges (zero black halos) so Godot 4 can load
them directly without runtime pixel-BFS cutout loops.
"""

from __future__ import annotations

import argparse
from collections import deque
import math
from pathlib import Path

from PIL import Image, ImageFilter


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    if edge1 <= edge0:
        return 1.0 if x >= edge1 else 0.0
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def estimate_corner_bg(im: Image.Image) -> tuple[float, float, float]:
    w, h = im.size
    px = im.load()
    samples: list[tuple[int, int, int]] = []
    for ox, oy in ((4, 4), (w - 5, 4), (4, h - 5), (w - 5, h - 5), (w // 2, 4), (w // 2, h - 5)):
        r, g, b, _ = px[ox, oy]
        samples.append((r, g, b))
    rs = sorted(s[0] for s in samples)
    gs = sorted(s[1] for s in samples)
    bs = sorted(s[2] for s in samples)
    m = len(samples) // 2
    return (rs[m] / 255.0, gs[m] / 255.0, bs[m] / 255.0)


def cutout_dark_bg(
    src_path: Path,
    dst_path: Path,
    *,
    dist_low: float = 0.06,
    dist_high: float = 0.18,
    prop_thresh: float = 0.09,
    max_width: int = 560,
    pad: int = 2,
    erode_halo: bool = True,
    trim_side_glow: bool = False,
    soft_spark_keep: bool = False,
) -> tuple[int, int]:
    im = Image.open(src_path).convert("RGBA")
    w, h = im.size
    px = im.load()
    bg_r, bg_g, bg_b = estimate_corner_bg(im)

    def bg_delta(x: int, y: int) -> float:
        r, g, b, _ = px[x, y]
        dr = (r / 255.0) - bg_r
        dg = (g / 255.0) - bg_g
        db = (b / 255.0) - bg_b
        return math.sqrt(dr * dr + dg * dg + db * db)

    # 1. Border-seeded flood fill for exterior background using distance from corner bg color
    bg_dist = [[-1] * w for _ in range(h)]
    q: deque[tuple[int, int]] = deque()

    for x in range(w):
        for y in (0, h - 1):
            if bg_delta(x, y) <= dist_high and bg_dist[y][x] == -1:
                bg_dist[y][x] = 0
                q.append((x, y))
    for y in range(1, h - 1):
        for x in (0, w - 1):
            if bg_delta(x, y) <= dist_high and bg_dist[y][x] == -1:
                bg_dist[y][x] = 0
                q.append((x, y))

    while q:
        x, y = q.popleft()
        if bg_delta(x, y) > prop_thresh:
            continue
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < w and 0 <= ny < h and bg_dist[ny][nx] == -1:
                if bg_delta(nx, ny) <= dist_high:
                    bg_dist[ny][nx] = 0
                    q.append((nx, ny))

    # Expand 2-pixel fringe for smooth anti-aliasing
    fringe_q: deque[tuple[int, int, int]] = deque()
    for y in range(h):
        for x in range(w):
            if bg_dist[y][x] == 0:
                for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                    if 0 <= nx < w and 0 <= ny < h and bg_dist[ny][nx] == -1:
                        bg_dist[ny][nx] = 1
                        fringe_q.append((nx, ny, 1))
    while fringe_q:
        x, y, d = fringe_q.popleft()
        if d >= 2:
            continue
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < w and 0 <= ny < h and bg_dist[ny][nx] == -1:
                bg_dist[ny][nx] = d + 1
                fringe_q.append((nx, ny, d + 1))

    alpha_img = Image.new("L", (w, h), 255)
    apx = alpha_img.load()

    for y in range(h):
        for x in range(w):
            d = bg_dist[y][x]
            if d == 0:
                delta = bg_delta(x, y)
                if delta <= dist_low:
                    apx[x, y] = 0
                else:
                    a = smoothstep(dist_low, dist_high, delta)
                    apx[x, y] = int(round(a * 255))
            elif d == 1:
                delta = bg_delta(x, y)
                if delta < dist_high:
                    a = smoothstep(dist_low * 0.85, dist_high * 0.95, delta)
                    apx[x, y] = int(round(a * 255))

    # Optional: soften outer warm glow around rectangular frame rails
    if trim_side_glow:
        row_lefts: list[int] = []
        row_rights: list[int] = []
        for y in range(int(h * 0.25), int(h * 0.75)):
            if int(h * 0.37) <= y <= int(h * 0.63):
                continue
            xs = [x for x in range(w) if apx[x, y] > 180]
            if xs:
                row_lefts.append(xs[0])
                row_rights.append(xs[-1])
        if row_lefts and row_rights:
            row_lefts.sort()
            row_rights.sort()
            rail_l = row_lefts[len(row_lefts) // 2] - 2
            rail_r = row_rights[len(row_rights) // 2] + 2
            for y in range(h):
                for x in range(0, max(0, rail_l)):
                    apx[x, y] = 0
                for x in range(min(w, rail_r + 1), w):
                    apx[x, y] = 0

    if soft_spark_keep:
        # Soften stray warm ambient haze around the left/right outside of the hanging sign
        # without touching the top spark or chains
        for y in range(int(h * 0.36), int(h * 0.85)):
            for x in range(w):
                if bg_dist[y][x] != -1 and apx[x, y] > 0:
                    r, g, b, _ = px[x, y]
                    lum = max(r, g, b) / 255.0
                    if lum < 0.28:
                        apx[x, y] = int(round(smoothstep(0.14, 0.28, lum) * apx[x, y]))

    if erode_halo:
        blurred = alpha_img.filter(ImageFilter.GaussianBlur(radius=0.55))
        bpx = blurred.load()
        for y in range(h):
            for x in range(w):
                if bg_dist[y][x] != -1 or apx[x, y] < 255:
                    v = bpx[x, y]
                    if v < 16:
                        v = 0
                    elif v > 242:
                        v = 255
                    apx[x, y] = v

    # Decontaminate edge RGB against measured background color
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            a = apx[x, y]
            if a == 0:
                opx[x, y] = (0, 0, 0, 0)
            else:
                r, g, b, _ = px[x, y]
                if a < 255:
                    af = max(0.32, a / 255.0)
                    rf = max(0.0, min(1.0, ((r / 255.0) - bg_r * (1.0 - af)) / af))
                    gf = max(0.0, min(1.0, ((g / 255.0) - bg_g * (1.0 - af)) / af))
                    bf = max(0.0, min(1.0, ((b / 255.0) - bg_b * (1.0 - af)) / af))
                    r = int(round(rf * 255))
                    g = int(round(gf * 255))
                    b = int(round(bf * 255))
                opx[x, y] = (r, g, b, a)

    bbox = out.getbbox()
    if bbox is not None:
        left, top, right, bottom = bbox
        cropped = out.crop((left, top, right, bottom))
        cw, ch = cropped.size
        padded = Image.new("RGBA", (cw + pad * 2, ch + pad * 2), (0, 0, 0, 0))
        padded.paste(cropped, (pad, pad))
        out = padded

    if max_width > 0 and out.width > max_width:
        ratio = max_width / float(out.width)
        nh = max(1, int(round(out.height * ratio)))
        out = out.resize((max_width, nh), Image.Resampling.LANCZOS)

    dst_path.parent.mkdir(parents=True, exist_ok=True)
    out.save(dst_path, format="PNG", optimize=True)
    return out.size


def main() -> None:
    parser = argparse.ArgumentParser(description="Convert Crook's Bar raw UI JPEGs to clean transparent PNGs.")
    parser.add_argument("--root", type=Path, default=Path("godot/assets"), help="Path to godot/assets directory")
    args = parser.parse_args()

    jobs = [
        # 9-slice panel: 560x302 -> brass corners ~56px, crisp 1:1 on 760-960px overlays
        (
            args.root / "ui/panel-ledger-raw.jpg",
            args.root / "ui/panel-ledger.png",
            dict(dist_low=0.07, dist_high=0.22, prop_thresh=0.12, max_width=560, pad=2, erode_halo=True, trim_side_glow=True),
        ),
        # 9-slice button: 280x108 -> concave corners ~34px H / ~20px V, fits 46-56px tall buttons cleanly!
        (
            args.root / "ui/button-brass-raw.jpg",
            args.root / "ui/button-brass.png",
            dict(dist_low=0.06, dist_high=0.20, prop_thresh=0.10, max_width=280, pad=2, erode_halo=True),
        ),
        # Hanging sign logo for Title Screen (keep dark chest/hat solid, adaptive bg key)
        (
            args.root / "branding/logo-bilingual-sign.jpg",
            args.root / "branding/logo-bilingual-sign.png",
            dict(dist_low=0.045, dist_high=0.16, prop_thresh=0.085, max_width=768, pad=4, erode_halo=True, soft_spark_keep=True),
        ),
        # Crest seal badge for HUD chips, Guide & Game Over
        (
            args.root / "branding/logo-crest-badge.jpg",
            args.root / "branding/logo-crest-badge.png",
            dict(dist_low=0.035, dist_high=0.13, prop_thresh=0.065, max_width=384, pad=4, erode_halo=True),
        ),
    ]

    for src, dst, kw in jobs:
        if not src.exists():
            print(f"[SKIP] Missing {src}")
            continue
        w, h = cutout_dark_bg(src, dst, **kw)
        print(f"[OK] {src.name} -> {dst.name} ({w}x{h})")


if __name__ == "__main__":
    main()
