"""Scharfe, kachelbare Rinden: bark_ridge.png (Eiche: tiefe, verflochtene Furchen) und bark_scale.png (Fichte: kleine Schuppen).
blender -b --factory-startup --python tools/make_bark_plates.py -- <Zielordner>"""
import bpy, sys, os
import numpy as np
OUT = sys.argv[sys.argv.index('--') + 1]; N = 1024; rng = np.random.default_rng(8)
Y, X = np.mgrid[0:N, 0:N].astype(np.float32) / N      # Y nach oben am Stamm


def noise(fx, fy, octs=4):   # weiches, kachelbares Rauschen, Mittel 0, Streuung 1
    a = np.zeros((N, N)); amp = 1.
    for o in range(octs):
        gx, gy = fx * 2 ** o, fy * 2 ** o; g = rng.random((gy, gx)); x, y = X * gx, Y * gy
        x0, y0 = x.astype(int), y.astype(int); tx, ty = x - x0, y - y0; tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        q = lambda i, j: g[(y0 + j) % gy, (x0 + i) % gx]
        a += amp * ((q(0, 0) * (1 - tx) + q(1, 0) * tx) * (1 - ty) + (q(0, 1) * (1 - tx) + q(1, 1) * tx) * ty); amp *= .55
    return (a - a.mean()) / a.std()


def cells(nx, ny, wx, wy):   # Zellen: Abstand zur Kante, Nummer, Lage in der Zelle
    px, py = rng.random((ny, nx)), rng.random((ny, nx)); sh = np.arange(ny) % 2 * .5
    x, y = (X + wx) * nx, (Y + wy) * ny; ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    f1 = np.full((N, N), 9.); f2 = f1.copy(); idn = np.zeros((N, N), int); dy = np.zeros((N, N))
    for j in (-2, -1, 0, 1, 2):
        for i in (-2, -1, 0, 1, 2):
            cx, cy = (ix + i) % nx, (iy + j) % ny
            vx, vy = ix + i + sh[cy] + .2 + .6 * px[cy, cx] - x, iy + j + .2 + .6 * py[cy, cx] - y; d = np.hypot(vx, vy); m = d < f1
            f2 = np.where(m, f1, np.minimum(f2, d)); idn = np.where(m, cy * nx + cx, idn); dy = np.where(m, vy, dy); f1 = np.where(m, d, f1)
    return f2 - f1, idn, dy


S = lambda a, b, t: (lambda u: u * u * (3 - 2 * u))(np.clip((t - a) / (b - a), 0, 1))


def save(name, h, col):
    gx = np.roll(h, 1, 1) - np.roll(h, -1, 1); gy = np.roll(h, 1, 0) - np.roll(h, -1, 0)
    col = col * (1 + np.clip(gx * 1.2 + gy * -1.6, -.35, .3))[..., None]     # leichtes Licht von oben in der Farbe
    im = bpy.data.images.new(name, N, N); a = np.ones((N, N, 4), np.float32); a[..., :3] = np.clip(col, 0, 1)
    im.pixels.foreach_set(a.ravel()); im.filepath_raw = os.path.join(OUT, name + '.png'); im.file_format = 'PNG'; im.save(); print('RINDE', name, col.mean((0, 1)).round(3))


mix = lambda a, b, t: np.asarray(a) * (1 - t[..., None]) + np.asarray(b) * t[..., None]
fib = noise(90, 7, 3); soft = noise(3, 3); grain = noise(160, 160, 2)
def warp(a, dx, dy):   # kachelbar verschieben
    return a[(np.arange(N)[:, None] + (dy * N).astype(int)) % N, (np.arange(N)[None, :] + (dx * N).astype(int)) % N]


# Eiche: Furchen = Nulllinien von senkrecht gestrecktem Rauschen (verzweigen und verflechten sich), zwei Größen
wx, wy = noise(6, 5, 3) * .012, noise(4, 4) * .03
r1 = np.abs(warp(noise(24, 4, 2), wx, wy)); r2 = np.abs(warp(noise(34, 7, 3), wx, wy)); cr = np.abs(warp(noise(9, 26, 3), wx * 2, wy * .4))
big = S(.02, .6, r1); h = big * (.62 + .38 * S(.0, .6, r2)) * (.8 + .2 * S(.0, .22, cr)) + .05 * fib + .04 * grain
c = mix((.115, .085, .062), (.47, .4, .32), np.clip(h, 0, 1.05)) * (1 + .1 * soft + .05 * fib)[..., None]
c = mix(c, (.37, .39, .3), S(.9, 1.9, noise(6, 5)) * S(.5, .95, h) * .5)   # Flechten auf den Rippen
save('bark_ridge', h, c)
# Fichte: kleine, senkrecht gestreckte Schuppen in zwei Lagen mit ausgefransten Kanten
j = noise(26, 26, 4) * .007; j2 = noise(26, 26, 4) * .007
e, i, dy = cells(22, 13, j, j2); e2, i2, dy2 = cells(11, 6, j * 1.5, j2 * 1.5)
k = 22 * 13; v = rng.random(k)[i] - .5; w = rng.random(k)[i]; v2 = rng.random(66)[i2] - .5
h = (.35 + .65 * S(.0, .3 , e + .05 * grain)) * (.55 + .45 * S(.0, .22, e2)) * (.8 + .22 * np.clip(.5 + dy * .6, 0, 1) + .3 * v + .15 * v2) + .05 * fib + .05 * grain
c = mix((.13, .092, .07), (.49, .385, .315), np.clip(h * 1.1, 0, 1.05)) * (1 + .1 * v + .08 * soft)[..., None]
c = mix(c, c.mean(2, keepdims=True) * np.array((1.06, 1., .93)), S(-.2, 1.2, noise(7, 7)) * .75)
save('bark_scale', h, c)
