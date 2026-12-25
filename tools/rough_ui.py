# Overlay-Bilder rauer und plastischer: geschmiedetes Metall mit Narben und Rost, Kanten im Licht von oben links, Schlagschatten.
# blender -b --factory-startup -P tools/rough_ui.py   (Vorlagen: assets/ui/vorlage/*_glatt.png, werden beim ersten Lauf angelegt)
import bpy, os, shutil
import numpy as np
U = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + "/assets/ui/"


def load(p):
    i = bpy.data.images.load(p); i.colorspace_settings.name = "Non-Color"
    w, h = i.size; a = np.array(i.pixels[:], np.float32).reshape(h, w, 4)[::-1].copy()
    return a


def save(a, p):
    h, w = a.shape[:2]; i = bpy.data.images.new("o", w, h, alpha=True); i.colorspace_settings.name = "Non-Color"; i.alpha_mode = "STRAIGHT"
    i.pixels = np.clip(a[::-1], 0, 1).astype(np.float32).ravel(); i.filepath_raw = p; i.file_format = "PNG"; i.save()


def blur(a, r):
    k = np.exp(-np.arange(-3 * r, 3 * r + 1) ** 2 / (2.0 * r * r)); k /= k.sum(); n = len(k) // 2
    for ax in (0, 1):
        p = np.pad(a, [(n, n) if q == ax else (0, 0) for q in range(2)], "edge")
        a = np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), ax, p)
    return a


def noise(h, w, cell, rng):
    g = rng.random((h // cell + 3, w // cell + 3)); y = np.arange(h) / cell; x = np.arange(w) / cell
    yi, xi = y.astype(int), x.astype(int); fy = (y - yi)[:, None]; fx = (x - xi)[None]; fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
    return (g[yi][:, xi] * (1 - fx) + g[yi][:, xi + 1] * fx) * (1 - fy) + (g[yi + 1][:, xi] * (1 - fx) + g[yi + 1][:, xi + 1] * fx) * fy


def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def shift(a, dy, dx): return np.roll(np.roll(a, dy, 0), dx, 1)


for name in ["ov_slot", "ov_slot_sel", "ov_left_mit", "ov_left_ohne", "ov_minimap", "ov_compass"]:
    src = U + "vorlage/" + name + "_glatt.png"
    if not os.path.exists(src): shutil.copy(U + name + ".png", src)
    im = load(src); rgb, al = im[..., :3], im[..., 3]; h, w = al.shape; rng = np.random.default_rng(len(name) * 7 + 3)
    lum = rgb @ np.array([.3, .59, .11]); sat = rgb.max(2) - rgb.min(2)
    glass = step(.42, .6, blur(lum, 3)) * step(.25, .12, sat) if "left" in name else np.zeros_like(lum)   # Glas bleibt glatt
    m = (1 - glass) * (al > .02)
    n = .45 * noise(h, w, 9, rng) + .3 * noise(h, w, 4, rng) + .25 * rng.random((h, w))
    pit = step(.62, .78, .6 * noise(h, w, 3, rng) + .4 * rng.random((h, w)))
    scr = np.zeros((h, w))
    for _ in range(int(h * w / 900)):   # Kratzer
        y, x, a, l = rng.random() * h, rng.random() * w, rng.normal(-.6, .5), rng.integers(5, 22)
        for t in range(l):
            yy, xx = int(y + np.sin(a) * t) % h, int(x + np.cos(a) * t) % w; scr[yy, xx] = max(scr[yy, xx], .5 + .5 * rng.random())
    hgt = blur(lum, 1) * 1.4 - pit * .10 + n * .16 - scr * .10 + blur(al, 2) * .55
    light = np.clip((shift(hgt, -1, -1) - shift(hgt, 1, 1)) * -1.0, -.5, .5) * -1.0
    k = 1 + m * (light * 1.9 + (n - .5) * .55 - pit * .16 + scr * .20)
    out = rgb * k[..., None]
    out += (m * np.clip(light, 0, 1) * .22)[..., None] * np.array([1, .95, .85])
    rust = step(.55, .75, noise(h, w, 13, rng)) * step(.45, .15, lum) * m
    if "sel" not in name: out = out * (1 - .35 * rust[..., None]) + rust[..., None] * .35 * (lum[..., None] * 1.5 + .05) * np.array([1.0, .55, .32])
    if "slot" in name:   # Fach liegt vertieft: Schatten von oben und links, unten ein Lichtsaum
        b = max(6, int(w * .10)); yy, xx = np.mgrid[0:h, 0:w]; ins = (yy >= b) & (yy < h - b) & (xx >= b) & (xx < w - b)
        d = np.minimum(yy - b, (xx - b) * 1.3); up = np.minimum(h - b - 1 - yy, (w - b - 1 - xx) * 1.3)
        out *= np.where(ins, 1 - .75 * np.exp(-np.clip(d, 0, None) / (w * .07)), 1)[..., None]
        out += (np.where(ins, .07 * np.exp(-np.clip(up, 0, None) / (w * .03)), 0))[..., None]
    sh = np.clip(blur(shift(al, 3, 2), 3) * .8, 0, 1)   # Schlagschatten
    a2 = al + (1 - al) * sh
    res = np.zeros_like(im); res[..., :3] = np.where(a2[..., None] > 0, out * (al / np.maximum(a2, 1e-4))[..., None], 0); res[..., 3] = a2
    save(res, U + name + ".png"); print("UI", name, w, h)


# Medaillons der Statusleiste: gewölbtes, dunkles Email in geschmiedetem Ring, grünlich = hilft, blutrot = schadet; dazu ein Herz aus Glas
def relief(hgt, col, al, gloss, amb=.32, k=3.0):
    gy, gx = np.gradient(hgt); n = np.stack([-gx * k, -gy * k, np.ones_like(hgt)], -1); n /= np.linalg.norm(n, axis=2, keepdims=True)
    l = np.array([-.5, -.62, .6]); l /= np.linalg.norm(l); d = np.clip(n @ l, 0, 1); hv = l + np.array([0, 0, 1.0]); hv /= np.linalg.norm(hv)
    sp = np.clip(n @ hv, 0, 1) ** 26 * gloss; rim = np.clip(n @ np.array([.55, .7, .2]), 0, 1) ** 3 * .25
    out = np.zeros(hgt.shape + (4,)); out[..., :3] = col * (amb + 1.0 * d + rim)[..., None] + sp[..., None] * np.array([1, .96, .88]); out[..., 3] = al
    return out


S = 128; yy, xx = np.mgrid[0:S, 0:S].astype(float); c = (S - 1) / 2; r = np.hypot(xx - c, yy - c)
for name, enamel, metal in (("fx_gut", (.10, .20, .09), (.40, .42, .27)), ("fx_schlecht", (.26, .055, .04), (.46, .27, .19))):
    rng = np.random.default_rng(5); n = .5 * noise(S, S, 7, rng) + .3 * noise(S, S, 3, rng) + .2 * rng.random((S, S))
    ring = step(43, 46, r) * step(60, 57, r)
    hgt = np.sqrt(np.clip(1 - ((r - 51.5) / 9.5) ** 2, 0, 1)) * 6 * ring + (1 - ring) * np.clip(-(r / 46) ** 2 * 5, -5, 0) + n * 1.5
    for k in range(8):
        a = k * np.pi / 4 + np.pi / 8; q = np.hypot(xx - c - np.cos(a) * 51.5, yy - c - np.sin(a) * 51.5); hgt += np.sqrt(np.clip(1 - (q / 4.0) ** 2, 0, 1)) * 3.5
    col = ring[..., None] * np.array(metal) * (.6 + .7 * n)[..., None] + (1 - ring[..., None]) * np.array(enamel) * (.75 + .6 * n)[..., None]
    o = relief(hgt, col, step(60, 58, r), .55); o[..., :3] *= (1 - .6 * step(34, 45, r) * step(47, 44, r))[..., None]
    sh = np.clip(blur(shift(o[..., 3], 3, 2), 3) * .8, 0, 1); a2 = o[..., 3] + (1 - o[..., 3]) * sh
    o[..., :3] *= (o[..., 3] / np.maximum(a2, 1e-4))[..., None]; o[..., 3] = a2; save(o, U + "../icons/" + name + ".png")
X = (xx - c) / 50; Y = -(yy - c) / 50 + .12; f = (X * X + Y * Y - .62) ** 3 / .24 - X * X * Y ** 3 * 4.2
ins = blur(step(.012, -.012, f), 1); ht = np.zeros_like(X); m = ins > .5
e = ins.copy(); d = np.zeros_like(X)
for i in range(40):   # Abstand vom Rand durch Abtragen
    d += e > .5; e = blur((e > .5).astype(float), 1) * (e > .5); e = (e > .72).astype(float)
ht = blur(np.sqrt(np.clip(d / max(d.max(), 1), 0, 1)) * 24, 3)
n = noise(S, S, 11, np.random.default_rng(2))
save(relief(ht, np.array([.60, .035, .04]) * (.75 + .5 * n)[..., None], ins, .85, .28, 1.5), U + "../icons/fx_herz.png")
