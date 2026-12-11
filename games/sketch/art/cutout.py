"""Cut Gemini's turnaround sheets (figures on flat white, 4x2 grid) into aligned, transparent frames.

Usage: python3 art/cutout.py <sheet.png> <out_prefix> [cell_px] [name,name,... in grid order]
Order of the grid: S, SE, E, NE / N, NW, W, SW. Writes <out_prefix>_<dir>.png and <out_prefix>_atlas.png
(8 rows of one frame each, in the game's facing order 0..7 = S, SE, E, NE, N, NW, W, SW).
"""
import sys

import cv2
import numpy as np

DIRS = ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]


def cut(cell):
    """Background = near-white region connected to the cell border; everything else is the figure."""
    h, w = cell.shape[:2]
    light = (cell.min(axis=2) > 228).astype(np.uint8)
    mask = np.zeros((h + 2, w + 2), np.uint8)
    bg = np.zeros((h, w), np.uint8)
    for x, y in [(x, 0) for x in range(0, w, 8)] + [(x, h - 1) for x in range(0, w, 8)] + [(0, y) for y in range(0, h, 8)] + [(w - 1, y) for y in range(0, h, 8)]:
        if light[y, x] and not bg[y, x]:
            m = mask.copy()
            cv2.floodFill(light.copy(), m, (x, y), 2, 0, 0, cv2.FLOODFILL_MASK_ONLY | (255 << 8))
            bg |= m[1:-1, 1:-1]
    alpha = np.where(bg > 0, 0, 255).astype(np.uint8)
    # keep the biggest blob (+ anything touching it), drop specks
    n, labels, stats, _ = cv2.connectedComponentsWithStats(alpha, 8)
    if n > 1:
        keep = np.zeros_like(alpha)
        big = 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
        for i in range(1, n):
            if i == big or stats[i, cv2.CC_STAT_AREA] > stats[big, cv2.CC_STAT_AREA] * 0.03:
                keep[labels == i] = 255
        alpha = keep
    alpha = cv2.erode(alpha, np.ones((2, 2), np.uint8))
    alpha = cv2.GaussianBlur(alpha, (3, 3), 0)
    return alpha


def main():
    sheet = cv2.imread(sys.argv[1])
    prefix = sys.argv[2]
    size = int(sys.argv[3]) if len(sys.argv) > 3 else 320
    names = sys.argv[4].split(",") if len(sys.argv) > 4 else DIRS
    h, w = sheet.shape[:2]
    frames = []
    figs = []
    for i, name in enumerate(names):
        r, c = divmod(i, 4)
        cell = sheet[r * h // 2:(r + 1) * h // 2, c * w // 4:(c + 1) * w // 4]
        alpha = cut(cell)
        ys, xs = np.where(alpha > 40)
        figs.append((cell, alpha, xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
    tallest = max(f[5] - f[3] for f in figs)
    widest = max(f[4] - f[2] for f in figs)  # wide figures (the crab) must fit the cell too
    scale = (size * 0.9) / max(tallest, widest)
    for name, (cell, alpha, x0, y0, x1, y1) in zip(names, figs):
        rgba = np.dstack([cell, alpha])[y0:y1, x0:x1]
        rgba = cv2.resize(rgba, (max(1, int((x1 - x0) * scale)), max(1, int((y1 - y0) * scale))), interpolation=cv2.INTER_AREA)
        body = rgba[..., 3] > 128
        cols = np.where(body.sum(axis=0) > body.shape[0] * 0.35)[0]
        cx = int(np.median(cols)) if len(cols) else rgba.shape[1] // 2
        out = np.zeros((size, size, 4), np.uint8)
        ox, oy = size // 2 - cx, size - 8 - rgba.shape[0]
        sx0, sy0 = max(0, -ox), max(0, -oy)
        dx0, dy0 = max(0, ox), max(0, oy)
        cw = min(rgba.shape[1] - sx0, size - dx0)
        ch = min(rgba.shape[0] - sy0, size - dy0)
        out[dy0:dy0 + ch, dx0:dx0 + cw] = rgba[sy0:sy0 + ch, sx0:sx0 + cw]
        cv2.imwrite(f"{prefix}_{name}.png", out)
        frames.append(out)
    cv2.imwrite(f"{prefix}_atlas.png", np.vstack(frames))


if __name__ == "__main__":
    main()
