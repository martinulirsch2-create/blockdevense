"""Bild für Büsche, Farn und Kräuter (assets/textures/undergrowth.png), 2 x 2 Felder zu 512 px, Fuß jeweils unten:
oben links und rechts belaubte Zweige, unten links Farnwedel, unten rechts breites Blatt (Wegerich).
Aufruf (Python aus Blender): python -I tools/make_undergrowth.py ZIEL.png"""
import sys, math, zlib, struct, numpy as np
Q = 512; N = 2 * Q; A = np.zeros((N, N, 4), np.float32); rng = np.random.default_rng(11)


def leaf(p, a, L, W, col, box, rib=.25, tip=1.):
    """Blatt: spitzes Oval mit Mittelrippe, eine Hälfte heller (Faltung)."""
    e = p + np.array([math.cos(a), math.sin(a)]) * L
    x0, x1 = max(int(min(p[0], e[0]) - W - 1), box[0] + 2), min(int(max(p[0], e[0]) + W + 2), box[0] + Q - 2)
    y0, y1 = max(int(min(p[1], e[1]) - W - 1), box[1] + 1), min(int(max(p[1], e[1]) + W + 2), box[1] + Q - 2)
    if x1 <= x0 or y1 <= y0: return
    y, x = np.mgrid[y0:y1, x0:x1].astype(np.float32); ca, sa = math.cos(a), math.sin(a)
    u = ((x - p[0]) * ca + (y - p[1]) * sa) / L; v = (-(x - p[0]) * sa + (y - p[1]) * ca) / W
    half = np.sin(np.clip(u, 0, 1) ** (.72 * tip) * math.pi)
    m = (u > 0) & (u < 1) & (np.abs(v) < half)
    s = 1 + .16 * np.sign(v) + rib * (np.abs(v) < .07) + .07 * np.sin((u * 9 - np.abs(v) * 2.2) * 6.28) - .22 * np.abs(v) + .15 * u
    t = A[y0:y1, x0:x1]; t[m, :3] = (np.asarray(col) * s[..., None])[m]; t[m, 3] = 1


def stem(p, a, L, w0, w1, col, box, bend=0.):
    pts = []
    n = int(L / 3)
    for i in range(n):
        f = i / n; w = w0 + (w1 - w0) * f
        y, x = np.mgrid[max(int(p[1] - w - 1), 0):int(p[1] + w + 2), max(int(p[0] - w - 1), 0):int(p[0] + w + 2)]
        ok = ((x - p[0]) ** 2 + (y - p[1]) ** 2 < w * w) & (x < box[0] + Q - 2) & (x > box[0] + 2) & (y < box[1] + Q - 2)
        A[y[ok], x[ok]] = (*np.asarray(col) * (1 + .3 * f), 1)
        pts.append((p.copy(), a)); p = p + np.array([math.cos(a), math.sin(a)]) * 3; a += bend * 3 / L
    return pts


UP = math.pi / 2
for q in (0, 1):   # Zweige; Bildzeile 0 ist hier unten, beim Speichern umgedreht
    box = (q * Q, Q); base = np.array([q * Q + Q / 2, Q + 2.])
    twigs = []
    main = stem(base, UP + rng.uniform(-.06, .06), Q * .8, 5, 2, (.2, .14, .08), box, rng.uniform(-.2, .2))
    twigs.append(main)
    for k, i in enumerate(range(14, len(main) - 6, 11)):
        p, a = main[i]; f = i / len(main)
        twigs.append(stem(p, a + (1 if k % 2 else -1) * rng.uniform(.6, .95), Q * .42 * (1.05 - f), 2.6, 1.4, (.22, .17, .08), box, (-1 if k % 2 else 1) * .35))
    L = []
    for tw in twigs:
        for i in range(4, len(tw), 5):
            for sd in (-1, 1): L.append((*tw[i], sd, i / len(tw)))
        L.append((*tw[-1], 0, 1.))
    rng.shuffle(L)
    for p, a, sd, f in L:
        g = rng.random(); c = np.array([.2 + .16 * g, .33 + .17 * g, .1 + .05 * g]) * rng.uniform(.7, 1.12)
        leaf(np.array(p), float(a) + sd * rng.uniform(.5, 1.1), rng.uniform(30, 46), rng.uniform(9, 13), c, box)
box = (0, 0)   # Farnwedel: Fiederblättchen, nach oben kürzer
rh = stem(np.array([Q / 2, 2.]), UP, Q * .95, 4.5, 1.2, (.3, .3, .12), box)
for i in range(16, len(rh), 5):
    f = i / len(rh); W = Q * .3 * (1 - f) ** .75 * min(1, .35 + f * 3.2)
    W = max(W, 8); p = rh[i][0]
    for sd in (-1, 1):
        a = UP - sd * (1.18 - .35 * f); g = rng.uniform(.88, 1.1)
        n = max(2, int(W / 13))
        for k in range(n):
            t = k / n; q = p + np.array([math.cos(a), math.sin(a)]) * W * t
            for s2 in (-1, 1): leaf(q, a + s2 * .95, 21 * (1 - .75 * t) * min(1, W / 90) + 5, 6.2, np.array([.2 + .1 * t, .37 + .13 * t, .1]) * g, box, .1)
        leaf(p, a, W * 1.03, 5, np.array([.26, .42, .12]) * g, box, .1)
box = (Q, 0)   # breites Blatt
leaf(np.array([Q * 1.5, 40.]), UP, Q * .9, Q * .24, (.24, .38, .13), box, .35, .9)
stem(np.array([Q * 1.5, 2.]), UP, 60, 7, 6, (.32, .38, .18), box)
for v in np.linspace(-.6, .6, 7):   # Längsadern
    y = np.arange(60, int(Q * .9)); u = (y - 40) / (Q * .9)
    x = (Q * 1.5 + v * Q * .24 * np.sin(np.clip(u, 0, 1) ** .65 * math.pi)).astype(int); A[y, x, :3] *= 1.22
w = A[..., 3:].copy(); c = A[..., :3] * w   # Farbe unter durchsichtigen Stellen: Umgebung
fr = np.fft.fftfreq(N); F = np.exp(-2 * (np.pi * 8) ** 2 * (fr[:, None] ** 2 + fr[None] ** 2))[..., None]
bl = lambda a: np.real(np.fft.ifft2(np.fft.fft2(a, axes=(0, 1)) * F, axes=(0, 1)))
cb, wb = bl(c), bl(w); A[..., :3] = np.where(w > 0, A[..., :3], np.where(wb > .01, cb / np.maximum(wb, .01), (.22, .35, .12)))
b = (np.clip(A[::-1], 0, 1) * 255).astype(np.uint8); raw = b"".join(b"\0" + r.tobytes() for r in b)
ch = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 6, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 9)) + ch(b"IEND", b""))
