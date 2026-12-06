"""Style check: place building sprites on a grass diamond grid -> art/preview.png (shown at 2x).

    blender -b -P tools/blender/make_preview.py -- <art dir> hut:1,house:1,granary:2,...
"""
import os
import sys

import bpy
import numpy as np


def load(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    buf = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return buf.reshape(h, w, 4)[::-1]


def main():
    art, specs = sys.argv[sys.argv.index("--") + 1:][:2]
    specs = [(s.split(":")[0], int(s.split(":")[1])) for s in specs.split(",")]
    places, i = [], 1
    for sid, n in specs:  # one row of buildings along the i axis, a free tile between each
        places.append((sid, n, i, 1))
        i += n + 1
    ti, tj, top = i, 4, 96
    w, h = (ti + tj) * 32, (ti + tj) * 16 + top
    canvas = np.zeros((h, w, 4), np.float32)
    grass = [np.array([140, 176, 84, 255]) / 255, np.array([99, 127, 64, 255]) / 255]
    y, x = np.mgrid[0:h, 0:w] + 0.5
    for a in range(ti):
        for b in range(tj):
            sx, sy = tj * 32 + (a - b) * 32, top + (a + b) * 16
            canvas[np.abs(x - sx) + 2 * np.abs(y - sy - 16) <= 33] = grass[(a + b) % 2]
    for sid, n, a, b in sorted(places, key=lambda p: p[2] + p[3] + 2 * p[1]):
        spr = load(os.path.join(art, "buildings", sid + ".png"))
        bx, by = tj * 32 + (a - b) * 32, top + (a + b + 2 * n) * 16  # footprint bottom vertex
        sh, sw = spr.shape[:2]
        region = canvas[by - sh:by, bx - sw // 2:bx + sw // 2]
        alpha = spr[..., 3:] > 0.5
        region[:] = np.where(alpha, spr, region)
    canvas = canvas.repeat(2, 0).repeat(2, 1)
    img = bpy.data.images.new("preview", canvas.shape[1], canvas.shape[0], alpha=True)
    img.pixels.foreach_set(canvas[::-1].ravel())
    img.filepath_raw = os.path.join(art, "preview.png")
    img.file_format = "PNG"
    img.save()
    print("make_preview: wrote", img.filepath_raw)


main()
