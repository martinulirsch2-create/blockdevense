# Blüten.png (acht Blüten auf grauem Grund) -> assets/textures/blossoms.png: 8 Felder nebeneinander, Hintergrund durchsichtig.
# Aufruf: blender -b --factory-startup -P tools/make_blossoms.py
import bpy
import numpy as np

SRC = "C:/Users/marti/Documents/blockdevense/assets/models/Blüten.png"
DST = "C:/Users/marti/Documents/blockdevense/assets/textures/blossoms.png"
CX = [103, 271, 439, 605, 767, 926, 1090, 1251]   # Blütenmitten (Bildpixel, von links)
CY = 378                                           # von oben
R = 84
CELL = 128

img = bpy.data.images.load(SRC)
w, h = img.size
a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]   # Zeile 0 = oben
out = np.zeros((CELL, CELL * 8, 4), dtype=np.float32)
ys, xs = np.mgrid[0:CELL, 0:CELL]
for i, cx in enumerate(CX):
    sx = (cx - R + (xs + 0.5) / CELL * 2 * R).astype(int).clip(0, w - 1)
    sy = (CY - R + (ys + 0.5) / CELL * 2 * R).astype(int).clip(0, h - 1)
    p = a[sy, sx, :3]
    mx = p.max(axis=2)
    mn = p.min(axis=2)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    alpha = np.maximum(np.clip((sat - 0.3) / 0.12, 0, 1), np.clip((mx - 0.8) / 0.08, 0, 1))
    d = np.hypot(xs + 0.5 - CELL / 2, ys + 0.5 - CELL / 2) / (CELL / 2)
    alpha *= np.clip((1.0 - d) / 0.06, 0, 1)
    out[:, i * CELL:(i + 1) * CELL, :3] = p
    out[:, i * CELL:(i + 1) * CELL, 3] = alpha
res = bpy.data.images.new("blossoms", CELL * 8, CELL, alpha=True)
res.pixels[:] = out[::-1].ravel()
res.filepath_raw = DST
res.file_format = 'PNG'
res.save()
print("DONE", DST)
