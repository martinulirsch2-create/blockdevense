# Bodentexturen fürs Gelände (nahtlos, 1024 px = 2,5 m): python tools/make_ground_tex.py <Zielordner>
# Je Bodenart zwei Bilder: NAME_c.png (Farbe, Alpha = Höhe) und NAME_n.png (RG = Normale, B = Rauheit, A = Schattierung).
# Läuft mit Blenders Python (numpy). Bodenarten und Reihenfolge: world.gd GROUND_LAYERS.
import sys, os, zlib, struct
import numpy as np
N = 1024
OUT = sys.argv[1]
ONLY = sys.argv[2:]


def png(path, a):
    a = np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)
    raw = np.concatenate([np.zeros((N, 1), np.uint8), a.reshape(N, -1)], 1).tobytes()
    def ch(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 6, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 6)) + ch(b"IEND", b""))


FX = np.fft.fftfreq(N)[:, None] * N
FY = np.fft.fftfreq(N)[None, :] * N
FR = np.hypot(FX, FY)


def noise(rng, lo, hi, p=1.0):
    """Nahtloses Rauschen, Wellen lo..hi je Bild, 0..1 (gleich verteilt)."""
    f = np.fft.fft2(rng.standard_normal((N, N)))
    r = np.maximum(FR, 1)
    f *= (r ** -p) * (1 / (1 + (lo / r) ** 8)) * (1 / (1 + (r / hi) ** 8))
    f[0, 0] = 0
    v = np.real(np.fft.ifft2(f))
    v = (v - v.mean()) / v.std()
    return 1 / (1 + np.exp(-1.7 * v))


def blur(a, s):
    return np.real(np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * s * FR / N) ** 2)))


def mixc(a, b, k):
    return np.asarray(a) * (1 - k[..., None]) + np.asarray(b) * k[..., None]


def stamp(H, C, cx, cy, ang, L, W, z, col, rng, shape="blade", bend=0.0, tilt=0.0):
    """Halm, Blatt oder Stein: malt Höhe und Farbe, wo er oben liegt."""
    r = int(max(L, W) + 3)
    y, x = np.mgrid[-r:r + 1, -r:r + 1].astype(np.float32)
    ca, sa = np.cos(ang), np.sin(ang)
    u = (x * ca + y * sa) / L
    v = (-x * sa + y * ca) / W
    if shape == "blade":
        v = v - bend * u * u * L / W
        prof = np.clip(1 - np.abs(u), 0, 1) ** 0.5
        m = (np.abs(v) < prof) & (np.abs(u) < 1)
        h = z + (1 - (v / np.maximum(prof, .05)) ** 2) * 0.05 + u * tilt
        sh = 0.78 + 0.34 * (u * .5 + .5) - 0.16 * (np.abs(v) < 0.22)
    elif shape == "leaf":
        v = v - bend * u * u
        prof = np.clip(1 - np.abs(u) ** 1.7, 0, 1) * (0.82 + 0.18 * np.cos(u * 26))
        m = (np.abs(v) < prof) & (np.abs(u) < 1)
        h = z + 0.05 * np.abs(v) + u * tilt + 0.03 * v
        vein = np.minimum(np.abs(v) * W, np.abs(np.mod(u * 5 + np.abs(v) * 1.6, 1) - .5) * L / 5 + 1.2)
        sh = 0.86 + 0.2 * np.clip(vein / 2.2, 0, 1) + 0.1 * v
    else:
        k = rng.uniform(-.16, .16, 4); a = np.arctan2(v, u); d = np.hypot(u, v)
        d = d * (1 + k[0] * np.cos(2 * a + k[1] * 20) + k[2] * np.cos(3 * a + k[3] * 20))
        m = d < 1
        h = z + np.sqrt(np.clip(1 - d ** 2.6, 0, 1)) * W * 0.012
        sh = 0.8 + 0.22 * np.sqrt(np.clip(1 - d ** 3, 0, 1))
    iy = (np.arange(-r, r + 1) + int(cy)) % N
    ix = (np.arange(-r, r + 1) + int(cx)) % N
    g = np.ix_(iy, ix)
    old = H[g]
    m &= h > old
    old[m] = h[m]
    H[g] = old
    c = C[g]
    c[m] = np.asarray(col) * sh[m][:, None]
    C[g] = c


def soil(rng, dark, light, rough=1.0):
    """Krümelige Erde."""
    big = noise(rng, 2, 14, 1.2); mid = noise(rng, 14, 90, .8); fine = noise(rng, 90, 420, .3)
    crumbs = np.maximum(noise(rng, 30, 110, .2) - .55, 0) * 1.8
    h = .25 * big + .3 * mid + rough * (.22 * fine + .5 * crumbs)
    c = mixc(dark, light, np.clip(.15 + .45 * mid + .3 * big + .35 * (fine - .5) + .3 * crumbs, 0, 1))
    return h * .5, c


def pebbles(rng, H, C, n, smin, smax, cols, z=0.0, sink=.5):
    for _ in range(n):
        s = smin + (smax - smin) * rng.random() ** 2.5
        c = np.array(cols[rng.integers(len(cols))]) * rng.uniform(.8, 1.15)
        cx, cy = rng.integers(0, N, 2)
        stamp(H, C, cx, cy, rng.uniform(0, 6.3), s * rng.uniform(1, 1.45), s, H[cy, cx] - s * .012 * sink + z, c, rng, "stone")


def blades(rng, H, C, n, L, W, cols, z0=0., z1=.6, clump=None):
    for _ in range(n):
        cx, cy = rng.integers(0, N, 2)
        if clump is not None and rng.random() > clump[cy, cx]:
            continue
        c = np.array(cols[rng.integers(len(cols))]) * rng.uniform(.75, 1.2)
        t = rng.random()
        stamp(H, C, cx, cy, rng.uniform(0, 6.3), rng.uniform(*L), rng.uniform(*W), z0 + (z1 - z0) * t, c * (.55 + .5 * t), rng, "blade", rng.uniform(-.006, .006), .12)


def finish(name, H, C, rough, bump=1.0, ao=1.0):
    H = (H - np.percentile(H, .5)) / (np.percentile(H, 99.5) - np.percentile(H, .5))
    H = np.clip(H, 0, 1)
    hb = blur(H, .8) * bump * 9
    nx = (np.roll(hb, 1, 1) - np.roll(hb, -1, 1)) * .5
    ny = (np.roll(hb, 1, 0) - np.roll(hb, -1, 0)) * .5
    l = np.sqrt(nx * nx + ny * ny + 1)
    occ = np.clip(1 - ao * 1.5 * np.maximum(blur(H, 7) - H, 0) - ao * .8 * np.maximum(blur(H, 24) - H, 0), .25, 1)
    C = C * (.55 + .45 * occ)[..., None]
    C = np.clip(C, 0, 1)
    print(name, "Farbe", np.round(C.mean((0, 1)), 3))
    png(os.path.join(OUT, name + "_c.png"), np.dstack([C, H]))
    png(os.path.join(OUT, name + "_n.png"), np.dstack([nx / l * .5 + .5, ny / l * .5 + .5, np.clip(rough, 0, 1), occ]))


STONES = [(.46, .44, .41), (.55, .52, .47), (.38, .37, .36), (.5, .45, .38), (.6, .58, .55)]


def grass(rng):
    H, C = soil(rng, (.13, .12, .06), (.26, .23, .11)); H *= .25
    cl = .55 + .45 * noise(rng, 3, 16, .8)
    g = [(.24, .43, .13), (.29, .5, .16), (.2, .37, .12), (.36, .52, .19), (.32, .47, .2)]
    blades(rng, H, C, 16000, (16, 34), (1.6, 2.8), g, .05, .45, cl)
    blades(rng, H, C, 13000, (20, 44), (1.8, 3.2), g, .3, .8, cl)
    blades(rng, H, C, 500, (16, 34), (1.4, 2.4), [(.58, .55, .3), (.5, .47, .26)], .5, .8)
    for _ in range(170):   # Klee
        cx, cy = rng.integers(0, N, 2); a = rng.uniform(0, 6.3); s = rng.uniform(5, 8)
        for k in range(3):
            b = a + k * 2.1
            stamp(H, C, cx + np.cos(b) * s, cy + np.sin(b) * s, b, s, s * .85, .8, np.array((.25, .47, .17)) * rng.uniform(.85, 1.1), rng, "stone")
    finish("grass", H, C, .82 + .12 * noise(rng, 20, 200, .5), .8)


def dead(rng):
    H, C = soil(rng, (.2, .16, .09), (.36, .3, .18)); H *= .3
    cl = noise(rng, 3, 20, .8)
    g = [(.5, .45, .24), (.58, .52, .3), (.43, .39, .2), (.4, .41, .2)]
    blades(rng, H, C, 13000, (16, 40), (1.5, 2.6), g, .05, .6, cl)
    finish("dead", H, C, .9 + 0 * H, .8)


def dirt(rng):
    H, C = soil(rng, (.18, .135, .095), (.42, .325, .23))
    pebbles(rng, H, C, 900, 2.5, 7, [(.42, .31, .21), (.34, .24, .16), (.5, .38, .26)], 0, .4)
    pebbles(rng, H, C, 150, 5, 17, STONES, 0, .9)
    blades(rng, H, C, 130, (18, 60), (1, 1.8), [(.38, .29, .18), (.48, .38, .24)], .35, .5)   # Würzelchen
    finish("dirt", H, C, .9 + .06 * noise(rng, 20, 200, .4), .75)


def path(rng):
    H, C = soil(rng, (.34, .275, .205), (.54, .455, .36), .45); H *= .7
    pebbles(rng, H, C, 700, 2, 6, STONES + [(.5, .4, .29)], 0, 1.1)
    pebbles(rng, H, C, 120, 6, 20, STONES, 0, 1.45)
    finish("path", H, C, .86 + .1 * noise(rng, 10, 100, .6), .55, .8)


def gravel(rng):
    H, C = soil(rng, (.2, .17, .13), (.36, .31, .25)); H *= .5
    pebbles(rng, H, C, 5000, 4, 11, STONES, 0, .8)
    pebbles(rng, H, C, 1500, 9, 30, STONES, .05, .7)
    C *= (.88 + .24 * noise(rng, 60, 400, .3))[..., None]
    finish("gravel", H, C, .72 + .15 * noise(rng, 20, 200, .5), 1.)


def moss(rng):
    big = noise(rng, 5, 24, .8); mid = noise(rng, 24, 90, .5); f = noise(rng, 130, 420, 0)
    H = .55 * big + .25 * mid + .28 * f
    C = mixc((.1, .17, .05), (.36, .45, .13), np.clip(.1 + .4 * f + .35 * mid + .3 * big, 0, 1))
    blades(rng, H, C, 1200, (8, 20), (1.2, 2), [(.3, .47, .15), (.4, .5, .2)], .6, 1.0)
    pebbles(rng, H, C, 25, 6, 16, STONES, 0, .9)
    finish("moss", H, C, .93 + 0 * H, .8)


def leaf(rng):
    H, C = soil(rng, (.12, .085, .055), (.27, .19, .12)); H *= .3
    cols = [(.42, .25, .12), (.5, .31, .14), (.36, .21, .11), (.56, .39, .18), (.31, .2, .12), (.47, .22, .1), (.45, .39, .19)]
    for i in range(2100):
        t = i / 2100; cx, cy = rng.integers(0, N, 2); L = rng.uniform(13, 30)
        c = np.array(cols[rng.integers(len(cols))]) * rng.uniform(.7, 1.12)
        stamp(H, C, cx, cy, rng.uniform(0, 6.3), L, L * rng.uniform(.45, .68), .1 + .7 * t + rng.uniform(0, .1), c * (.65 + .4 * t), rng, "leaf", rng.uniform(-.25, .25), rng.uniform(.02, .1))
    blades(rng, H, C, 90, (30, 90), (1.6, 3.2), [(.26, .19, .13), (.35, .27, .2)], .85, 1.0)   # Zweige
    C *= (.85 + .3 * noise(rng, 40, 300, .4))[..., None]
    finish("leaf", H, C, .8 + .12 * noise(rng, 20, 200, .5), .8)


def cells(rng, k):
    """Nahtloses Voronoi: Abstand zur Fuge, Zufallswert je Zelle."""
    p = (np.stack(np.meshgrid(np.arange(k), np.arange(k), indexing="ij"), -1).reshape(-1, 2) + rng.uniform(.1, .9, (k * k, 2))) / k * N
    w1 = (noise(rng, 2, 14, 1.6) - .5) * 70; w2 = (noise(rng, 2, 14, 1.6) - .5) * 70
    y, x = np.mgrid[0:N, 0:N].astype(np.float32); y = y + w1; x = x + w2
    d1 = np.full((N, N), 1e9); d2 = d1.copy(); idx = np.zeros((N, N), int)
    for i, (py, px) in enumerate(p):
        dy = np.abs(y - py) % N; dy = np.minimum(dy, N - dy); dx = np.abs(x - px) % N; dx = np.minimum(dx, N - dx)
        d = np.hypot(dy, dx); m = d < d1
        d2 = np.where(m, d1, np.minimum(d2, d)); d1 = np.where(m, d, d1); idx[m] = i
    return d2 - d1, rng.random(k * k)[idx]


def rock(rng):
    e, v = cells(rng, 5); e2, v2 = cells(rng, 11)
    big = noise(rng, 2, 12, 1.2); mid = noise(rng, 12, 80, 1); f = noise(rng, 80, 420, .4)
    H = .5 * v + .2 * v2 + .4 * big + .3 * mid + .1 * f - .55 * np.exp(-e / 5) - .16 * np.exp(-e2 / 3)
    C = mixc((.27, .255, .24), (.56, .53, .49), np.clip(.1 + .3 * v + .3 * mid + .3 * f + .1 * big, 0, 1))
    C = mixc(C, (.36, .37, .22), np.clip(noise(rng, 5, 60, .9) - .72, 0, 1) * 2)   # Flechten
    C *= (1 - .55 * np.exp(-e / 4) - .25 * np.exp(-e2 / 2.5))[..., None]
    finish("rock", H, C, .8 + .12 * f, 1.3)


def barren(rng):
    e, v = cells(rng, 9)
    H, C = soil(rng, (.3, .23, .16), (.49, .4, .29), .5)
    k = np.exp(-e / 5)
    H = H * .6 + .25 * v * .3 - .5 * k; C = C * (1 - .6 * k)[..., None]
    pebbles(rng, H, C, 200, 3, 9, STONES, 0, .9)
    finish("barren", H, C, .92 + 0 * H, .8)


def tar(rng):
    big = noise(rng, 3, 20, 1.3); f = noise(rng, 20, 200, .7)
    H = big * .8 + .2 * f * (big > .5)
    C = mixc((.035, .03, .03), (.17, .145, .125), np.clip(big * 1.5 - .6 + .3 * f, 0, 1))
    pebbles(rng, H, C, 150, 4, 12, [(.16, .14, .13), (.22, .2, .18)], 0, 1)
    finish("tar", H, C, np.clip(.2 + big * .8, 0, .9), .6)


for i, fn in enumerate([grass, dirt, gravel, moss, leaf, path, rock, dead, barren, tar]):
    if not ONLY or fn.__name__ in ONLY:
        fn(np.random.default_rng(100 + i))
