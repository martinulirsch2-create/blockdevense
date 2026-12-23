"""Innenraum der Pyramide (pyramid_inside.glb): behauene Steine, Säulen, Gesims, Sarkophage, Urnen, Öllampen.
Maße wie in world.gd _pyramid_model: Halle 13 x 13 x 6, Gang 3 x 2, zwei Kammern 5 x 5 x 3, Tür auf +Z, Boden y = 0.
Nur Formen und Vertexfarben; die Felstextur legt world.gd darüber. Aufruf: python tools/make_pyramid_inside.py"""
import json, struct, os
import numpy as np
R = np.random.default_rng(7)
M = {"Stone": [], "Gold": []}          # je Material: (Punkte, Normalen, Farben, Dreiecke)
SAND = np.array([.93, .74, .50]); BLUE = np.array([.20, .36, .48]); RED = np.array([.62, .22, .13]); OCHRE = np.array([.90, .62, .22]); GOLD = np.array([.80, .42, .07])
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

def grid(P, col, mat="Stone", shade=None):   # Punktgitter (ny, nx, 3) als weich schattierte Fläche
    ny, nx = P.shape[:2]; du = np.gradient(P, axis=1); dv = np.gradient(P, axis=0); n = np.cross(du, dv); n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)
    i = np.arange(ny * nx).reshape(ny, nx); a, b, c, d = i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]
    F = np.concatenate([np.stack([a, c, b], -1).reshape(-1, 3), np.stack([a, d, c], -1).reshape(-1, 3)])
    C = np.broadcast_to(np.asarray(col, float), P.shape).copy()
    if shade is not None: C *= shade[..., None]
    L = lambda q: np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]   # Textur in Metern, je Stein ein anderer Ausschnitt
    u, v = np.meshgrid(L(P[ny // 2]) + R.uniform(0, 9), L(P[:, nx // 2]) + R.uniform(0, 9)); u, v = (u, v) if R.random() < .5 else (v, u)
    M[mat].append((P.reshape(-1, 3), n.reshape(-1, 3), np.clip(C.reshape(-1, 3), 0, 1), F, np.stack([u, v], -1).reshape(-1, 2)))

def stone(o, ax, ay, w, h, col=SAND, prot=None, edge=.07, worn=1.0, mat="Stone"):
    """Ein Stein als gewölbte Fläche: o = Ecke, ax/ay = Richtungen (ax x ay zeigt in den Raum), w x h Meter."""
    nz = np.cross(ax, ay); nx, ny = max(5, int(w / .22) + 3), max(5, int(h / .22) + 3)
    e = min(edge, w * .3, h * .3); t = lambda L, n: np.r_[0, e * .35, np.linspace(e, L - e, n - 4), L - e * .35, L]
    x, y = np.meshgrid(t(w, nx), t(h, ny)); g = .008
    d = np.minimum(np.minimum(x, w - x) * 1.0, np.minimum(y, h - y)); z = (R.uniform(-.012, .035) if prot is None else prot) - .085 * (1 - sm(0, e, d)) ** 1.5
    n = R.normal(0, 1, x.shape); n = (n + np.roll(n, 1, 0) + np.roll(n, 1, 1)) / 3; z = z + n * .009 * worn * (d > 0)
    if worn and R.random() < .16:   # abgeschlagene Ecke
        cx, cy = R.choice([0, w]), R.choice([0, h]); r = R.uniform(.12, .3); z -= .07 * (1 - sm(0, r, np.hypot(x - cx, y - cy)))
    x = np.clip(x, g, w - g); y = np.clip(y, g, h - g)
    P = np.asarray(o, float) + x[..., None] * np.asarray(ax, float) + y[..., None] * np.asarray(ay, float) + z[..., None] * nz
    c = np.asarray(col) * R.uniform(.84, 1.04) * (1 + R.uniform(-.03, .03, 3) if worn else 1); grid(P, c, mat, .45 + .55 * sm(-.01, e * .8, d))

def wall(o, ax, w, h, holes=(), course=(.62, .78), dark=1.0):
    """Mauerwerk in Lagen. holes = [(x0, x1, y1)]: Öffnungen vom Boden bis y1."""
    ax = np.array(ax, float); ay = np.array([0, 1., 0]); o = np.array(o, float); n = max(1, round(h / np.mean(course))); hs = R.uniform(*course, n); hs *= h / hs.sum()
    ys = np.r_[0, np.cumsum(hs)]
    for x0, x1, yt in holes: ys[np.abs(ys - yt).argmin()] = yt   # eine Fuge genau auf der Sturzkante
    for y0, y1 in zip(ys[:-1], ys[1:]):
        spans = [(0, w)]
        for x0, x1, yt in holes:
            if y0 < yt - .01: spans = [s for a, b in spans for s in ((a, min(b, x0)), (max(a, x1), b)) if s[1] - s[0] > .05]
        for a, b in spans:
            k = max(1, round((b - a) / R.uniform(1.0, 1.45))); ws = R.uniform(.7, 1.3, k); ws *= (b - a) / ws.sum(); x = a
            for q in ws: stone(o + ax * x + ay * y0, ax, ay, q, y1 - y0, SAND * dark); x += q
    for a, b, y0 in [(0, w, 0)] if not holes else [(0, holes[0][0], 0), (holes[-1][1], w, 0), (holes[0][0], holes[0][1], holes[0][2])]:   # dunkler Mörtel hinter den Fugen
        
        a, b = a - .12 * (a == 0), b + .12 * (b == w); flat(o + ax * a + ay * y0, ax, ay, b - a, h - y0 + .12, SAND * .3, -.05)   # Ecken und Decke überlappen: kein Lichtspalt

def flat(o, ax, ay, w, h, col, z=0.):
    ax, ay = np.array(ax, float), np.array(ay, float); P = np.array([[o + ax * x + ay * y for x in (0, w)] for y in (0, h)]) + np.cross(ax, ay) * z; grid(P, col)

def box(c, s, col=SAND, worn=.5, skip="", mat="Stone", edge=.05):
    """Behauener Quader, c = Mitte. skip: Seiten, die niemand sieht (x X y Y z Z)."""
    c, s = np.array(c, float), np.array(s, float) / 2; E = np.eye(3)
    for k, name in enumerate("xyz"):
        for sg in (-1, 1):
            if (name.upper() if sg > 0 else name) in skip: continue
            a, b = E[(k + 1) % 3], E[(k + 2) % 3]
            if sg < 0: a, b = b, a
            o = c + E[k] * sg * s[k] - a * (s @ a) - b * (s @ b); stone(o, a, b, 2 * (s @ a), 2 * (s @ b), col, .0, edge, worn, mat)

def lathe(c, prof, col, n=20, mat="Stone", flute=0., bands=()):
    """Drehkörper: prof = [(Radius, Höhe)], bands = [(y0, y1, Farbe)] bemalte Streifen."""
    a = np.linspace(0, 2 * np.pi, n + 1); r = np.array([p[0] for p in prof])[:, None]; y = np.array([p[1] for p in prof])[:, None]; r = r * (1 - flute * (np.arange(n + 1) % 2))
    P = np.stack([c[0] + r * np.sin(a), np.broadcast_to(c[1] + y, r.shape if r.shape[1] > 1 else (len(prof), n + 1)), c[2] + r * np.cos(a)], -1); C = np.broadcast_to(np.array(col, float), P.shape).copy()
    for y0, y1, q in bands: C[(y[:, 0] >= y0) & (y[:, 0] <= y1)] = q
    grid(P, C, mat)

def extrude(o, ax, w, prof, col, step=.32, paint=None):
    """Gesims: Profil [(vor, hoch)] entlang ax; paint = Farben im Wechsel je Feld."""
    ax = np.array(ax, float); out = np.cross(ax, [0, 1., 0]); k = max(1, round(w / step)); p = np.array(prof)
    for i in range(k if paint else 1):
        x = [w * i / k + .01, w * (i + 1) / k - .01] if paint else np.linspace(0, w, max(2, int(w)))
        P = np.array([[np.array(o) + ax * q + out * a + np.array([0, b, 0]) for q in x] for a, b in p]); grid(P, paint[i % len(paint)] * R.uniform(.8, 1.0) if paint else col)

def cornice(o, ax, w, y, paint=True):
    o = np.array(o, float) + [0, y, 0]
    if paint: extrude(o, ax, w, [(.03, 0), (.05, .02), (.05, .36), (.03, .38)], SAND, .3, [BLUE, SAND, RED, SAND, OCHRE, SAND]); flat(o, ax, [0, 1, 0], w, .38, SAND * .55, .02)
    extrude(o + [0, .38, 0], ax, w, [(.0, 0), (.09, .03), (.09, .09), (.05, .12), (.07, .2), (.14, .3), (.24, .36), (.24, .46), (.0, .46)], SAND * .97)

def paving(x0, x1, z0, z1, y=.08, size=1.3, down=False, dark=1.0):
    nx, nz = max(1, round((x1 - x0) / size)), max(1, round((z1 - z0) / size)); xs = np.linspace(x0, x1, nx + 1); 
    for i in range(nx):
        zs = np.linspace(z0, z1, nz + 1); zs[1:-1] += R.uniform(-.18, .18, nz - 1) if nz > 1 else 0
        for a, b in zip(zs[:-1], zs[1:]):
            if down: stone([xs[i], y, a], [1, 0, 0], [0, 0, 1], xs[i + 1] - xs[i], b - a, SAND * dark, .0, .06)
            else: stone([xs[i], y, b], [1, 0, 0], [0, 0, -1], xs[i + 1] - xs[i], b - a, SAND * dark, R.uniform(-.012, .008), .05)
    (flat([x0 - .12, y, z0 - .12], [1, 0, 0], [0, 0, 1], x1 - x0 + .24, z1 - z0 + .24, SAND * .3, -.045) if down else flat([x0, y, z1], [1, 0, 0], [0, 0, -1], x1 - x0, z1 - z0, SAND * .35, -.026))

def drift(cx, cz, rx, rz, h):   # Sandverwehung
    h += .08
    a = np.linspace(-1, 1, 15); x, z = np.meshgrid(a, a[::-1]); r = np.hypot(x, z); y = h * (1 - sm(0, 1, r)) - .02 + .012 * np.sin(x * 9 + z * 5) * (r < .9); grid(np.stack([cx + x * rx, y, cz + z * rz], -1), [1, .86, .62])

def frame(o, ax, x0, x1, h):   # Türrahmen mit Sturz und Hohlkehle, o/ax wie bei wall
    ax = np.array(ax, float); out = np.cross(ax, [0, 1., 0]); o = np.array(o, float); s = lambda w, hh, d: np.abs(ax) * w + np.array([0, hh, 0]) + np.abs(out) * d
    for x in (x0 - .22, x1 + .22): box(o + ax * x + [0, h / 2, 0] + out * .06, s(.44, h, .22), SAND * 1.04)
    box(o + ax * (x0 + x1) / 2 + [0, h + .2, 0] + out * .08, s(x1 - x0 + 1.0, .4, .28), SAND * 1.05)
    cornice(o + ax * (x0 - .5) + out * .1, ax, x1 - x0 + 1.0, h + .02, False)
    for k, c in enumerate([RED, BLUE, OCHRE, BLUE, RED]): box(o + ax * ((x0 + x1) / 2 + (k - 2) * .42) + [0, h + .2, 0] + out * .225, s(.3, .16, .03), c, 0, edge=.02)

def lamp(p, out):   # Öllampe auf einem Wandarm
    p, out = np.array(p, float), np.array(out, float); s = np.where(np.abs(out) > .5, .34, .07); box(p - out * .16 - [0, .08, 0], [s[0], .06, s[2]], GOLD * .55, 0, mat="Gold", edge=.015)
    lathe(p - [0, .07, 0], [(.0, 0), (.06, .0), (.12, .03), (.16, .09), (.17, .13), (.15, .13), (.12, .07), (.0, .05)], GOLD * .75, 14, "Gold")

def urn(x, z, k, col): lathe([x, .02, z], [(a * k, b * k) for a, b in [(.0, 0), (.13, 0), (.15, .03), (.24, .2), (.27, .36), (.23, .52), (.13, .62), (.11, .68), (.16, .74), (.15, .76), (.09, .7), (.0, .66)]], col, 16, bands=[(.3 * k, .4 * k, RED)])

def sarcophagus(cx, sgn):
    z = np.linspace(-1.12, 1.12, 24); half = np.interp(z, [-1.12, -.95, -.55, .7, 1.0, 1.12], [.24, .34, .46, .36, .3, .26])
    def shell(y0, y1, grow, col, dome=0., mat="Stone"):
        a = np.linspace(0, 1, 13); o = []
        for t in a: ang = np.pi * t; o.append((np.cos(ang), np.sin(ang)))
        P = np.array([[[cx + (half[i] + grow) * c * (1 if dome else 1), y0 + (y1 - y0) * min(1, s * 1.7) + dome * s ** 2 , z[i] * (1 + grow * .4)] for i in range(len(z))] for c, s in o]); grid(P[::-1], col, mat)
        for e in (0, -1):   # Kopf- und Fußende: gewölbter Deckel, ringsum zu
            r = np.concatenate([P[:, e], P[:1, e]]); m = np.array([cx, (y0 + r[:, 1].max()) / 2, r[0, 2]]); s = np.array([0, 0, -1. if e == 0 else 1.])
            grid(np.array([m + (r - m) * k + s * d for k, d in ((1, 0), (.93, .03), (.6, .055), (.001, .065))]), col, mat); q = M[mat][-1]; n = (q[0] - m) * [1, 1, 0] * 1.2 + s * .35; M[mat][-1] = (q[0], n / np.linalg.norm(n, axis=1, keepdims=True), *q[2:])
    box([cx, .14, 0], [1.25, .26, 2.6], SAND * .9)
    shell(.27, .74, .02, SAND * 1.02); shell(.75, .98, .05, GOLD, .12, "Gold")
    for i, q in enumerate(np.linspace(-.35, .95, 7)):   # farbige Bänder auf dem Deckel
        w = np.interp(q, z, half) + .06; a = np.linspace(0, np.pi, 13); P = np.array([[[cx + w * np.cos(t), .755 + .23 * min(1, np.sin(t) * 1.7) + .12 * np.sin(t) ** 2 + .008, q * 1.02 + d] for d in (-.045, .045)] for t in a]); grid(P[::-1], [BLUE, RED][i % 2])
    lathe([cx, 1.02, -.78], [(.0, .17), (.08, .16), (.15, .09), (.18, .0)][::-1], GOLD, 14, "Gold")   # Gesicht der Maske

H, O = 6.5, 7.5
# Halle: vier Wände (rechts herum, die Flächen zeigen nach innen)
wall([-H, 0, -H], [1, 0, 0], 13, 6)
wall([H, 0, H], [-1, 0, 0], 13, 6, [(5, 8, 4)])
wall([H, 0, -H], [0, 0, 1], 13, 6, [(5, 8, 3)]); wall([-H, 0, H], [0, 0, -1], 13, 6, [(5, 8, 3)])
for o, ax in (([-H, 0, -H], [1, 0, 0]), ([H, 0, H], [-1, 0, 0]), ([H, 0, -H], [0, 0, 1]), ([-H, 0, H], [0, 0, -1])): cornice(o, ax, 13, 5.1)
paving(-H, H, -H, H); paving(-H, H, -H, H, 6.0, 1.6, True, .8)
for q in (-4, 4):   # Deckenbalken über den Säulen
    box([q, 5.82, 0], [.7, .4, 13], SAND * .95, skip="Y"); box([0, 5.84, q], [13, .34, .6], SAND * .92, skip="Y")
frame([H, 0, H], [-1, 0, 0], 5, 8, 4); frame([H, 0, -H], [0, 0, 1], 5, 8, 3); frame([-H, 0, H], [0, 0, -1], 5, 8, 3)
for x in (-4, 4):
    for z in (-4, 4):   # Säulen: Sockel, bemalter Schaft, Kelchkapitell
        box([x, .16, z], [1.04, .32, 1.04], SAND * .95); y = np.linspace(.32, 4.7, 23)
        lathe([x, 0, z], [(.5, .32), (.5, .42), (.42, .5)] + [(.42 - .035 * (k / 22) + .006 * np.sin(k * 2.1), .5 + (v - .32) * .955) for k, v in enumerate(y)], SAND * .98, 24, flute=.035, bands=[(1.05, 1.3, BLUE), (3.55, 3.8, RED), (3.95, 4.15, OCHRE), (4.35, 4.5, BLUE)])
        lathe([x, 0, z], [(.40, 4.66), (.45, 4.7), (.45, 4.78), (.39, 4.82), (.42, 4.95), (.5, 5.12), (.62, 5.26), (.63, 5.32), (.5, 5.33)], SAND * 1.03, 24, bands=[(4.7, 4.78, RED), (5.12, 5.2, BLUE)])
        box([x, 5.47, z], [1.02, .3, 1.02], SAND)
# Sonne mit Flügeln an der Rückwand
b = -H + .04
lathe_p = [(.0, .12), (.2, .11), (.36, .07), (.46, .0)]; a = np.linspace(0, 2 * np.pi, 29); P = np.array([[[r * np.cos(t), 4.25 + r * np.sin(t), b + d + .04] for t in a] for r, d in lathe_p]); grid(P[::-1], GOLD, "Gold")
for sg in (-1, 1):
    for row in range(3):
        for k in range(9 - row * 2):
            L = (.62 - .035 * k) * (1 - row * .14); x = sg * (.62 + k * .3); y = 4.5 - row * .27 - k * .035
            box([x, y - L / 2 + .2, b + .06 + row * -.012], [.27, L, .06], [BLUE, OCHRE, RED][row] * R.uniform(.85, 1.05), .3, "z", edge=.05)
# Durchgänge
for y, z0, z1, h in ((0, H, O, 4),):
    wall([1.5, 0, z0], [0, 0, 1], z1 - z0, h); wall([-1.5, 0, z1], [0, 0, -1], z1 - z0, h); paving(-1.5, 1.5, z0, z1); paving(-1.5, 1.5, z0, z1, h, 1.5, True, .8)
for sg in (-1, 1):
    x0, x1 = sorted((sg * H, sg * O)); wall([x0, 0, -1.5], [1, 0, 0], 1, 3); wall([x1, 0, 1.5], [-1, 0, 0], 1, 3); paving(x0, x1, -1.5, 1.5); paving(x0, x1, -1.5, 1.5, 3, 1.5, True, .8)
    # Grabkammer
    x0, x1 = sorted((sg * O, sg * 12.5)); wall([x0, 0, -2.5], [1, 0, 0], 5, 3); wall([x1, 0, 2.5], [-1, 0, 0], 5, 3)
    if sg > 0: wall([x1, 0, -2.5], [0, 0, 1], 5, 3); wall([x0, 0, 2.5], [0, 0, -1], 5, 3, [(1, 4, 3)]); far = ([x1, 0, -2.5], [0, 0, 1])
    else: wall([x0, 0, 2.5], [0, 0, -1], 5, 3); wall([x1, 0, -2.5], [0, 0, 1], 5, 3, [(1, 4, 3)]); far = ([x0, 0, 2.5], [0, 0, -1])
    for o, ax in (far, ([x0, 0, -2.5], [1, 0, 0]), ([x1, 0, 2.5], [-1, 0, 0])): cornice(o, ax, 5, 2.16)
    paving(x0, x1, -2.5, 2.5); paving(x0, x1, -2.5, 2.5, 3, 1.6, True, .8); sarcophagus(sg * 11.2, sg)
    for x, z, k, c in ((8.1, 2.05, .95, [.72, .42, .26]), (8.65, 2.12, .7, SAND * .9), (8.15, -2.1, .8, [.66, .38, .24]), (12.1, 2.1, 1.05, SAND * .85), (12.0, -2.1, .75, [.72, .42, .26])): urn(sg * x, z, k, c)
    drift(sg * 7.9, -1.9, .7, .8, .16); lamp([sg * 12.2, 2.0, 0], [-sg, 0, 0])
# Gang
G = 4.0   # Gang so hoch wie die Hallentür
wall([1.5, 0, O], [0, 0, 1], 12.1, G); wall([-1.5, 0, 19.6], [0, 0, -1], 12.1, G); paving(-1.5, 1.5, O, 20.5, size=1.45); paving(-1.5, 1.5, O, 19.6, G, 1.3, True, .85)
for o, ax in (([1.5, 0, O], [0, 0, 1]), ([-1.5, 0, 19.6], [0, 0, -1])): extrude(np.array(o) + [0, G - .75, 0], ax, 12.1, [(.03, 0), (.05, .02), (.05, .36), (.03, .38)], SAND, .3, [BLUE, SAND, RED, SAND, OCHRE, SAND])
for z in (10.5, 14.5, 18.5):   # Wandpfeiler gliedern den Gang
    for sg in (-1, 1): box([sg * 1.46, (G - .1) / 2, z], [.2, G - .1, .5], SAND * 1.03, skip="X" if sg > 0 else "x")
    box([0, G - .08, z], [3.0, .2, .5], SAND, skip="Y")
# Portal außen
for sg in (-1, 1): box([sg * 1.95, 1.3, 19.75], [1.2, 2.6, .6], SAND)   # Laibung unter dem Torbogen der Pyramide
box([0, 4.95, 19.45], [3.4, 1.8, .3], SAND * 1.04)   # Bogenfeld über der Gangdecke
for k, c in enumerate([BLUE, OCHRE, RED, OCHRE, GOLD, OCHRE, RED, OCHRE, BLUE]): box([(k - 4) * .22, 4.35, 19.62], [.17, .3, .04], c, 0, edge=.03)
for sg, z in ((1, 17), (-1, 12.5)): lamp([sg * 1.2, 2.2, z], [-sg, 0, 0])
for x in (-4, 4):
    for z in (-4, 4): lamp([x - np.sign(x) * .72, 2.5, z], [-np.sign(x), 0, 0])
for x, z, a_, c_, h in ((-5.9, -5.8, 1.2, 1.3, .34), (5.8, 5.9, 1.4, 1.0, .3), (5.9, -5.6, .9, 1.2, .22), (-5.8, 5.7, .9, .9, .2), (1.1, 19.6, .8, 1.2, .2), (-1.2, 9, .5, 1.1, .12)): drift(x, z, a_, c_, h)
for x, z, k, c in ((-5.9, 4.6, 1.2, [.72, .42, .26]), (-6.0, 5.4, .85, SAND * .9), (5.9, -4.7, 1.1, SAND * .88), (6.0, -3.95, .8, [.66, .38, .24]), (-2.2, -6.0, 1.0, [.7, .4, .25]), (2.2, -6.0, 1.0, [.7, .4, .25])): urn(x, z, k, c)

# schreiben
B = bytearray(); V = []; A = []; J = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [], "materials": []}
def add(a, t, ct, mm=False):
    while len(B) % 4: B.append(0)
    V.append({"buffer": 0, "byteOffset": len(B), "byteLength": a.nbytes}); B.extend(a.tobytes()); d = {"bufferView": len(V) - 1, "componentType": ct, "count": len(a), "type": t}
    if mm: d.update(min=a.min(0).tolist(), max=a.max(0).tolist())
    A.append(d); return len(A) - 1
tris = 0
for i, (k, L) in enumerate(M.items()):
    n = np.cumsum([0] + [len(x[0]) for x in L]); P, N, C, U = [np.concatenate([x[j] for x in L]).astype(np.float32) for j in (0, 1, 2, 4)]; F = np.concatenate([x[3] + o for x, o in zip(L, n)]).astype(np.uint32)
    # Vorderseite prüfen: Dreiecke laufen so herum, wie die Normale zeigt
    f = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); s = (f * N[F].sum(1)).sum(1); F[s < 0] = F[s < 0][:, [0, 2, 1]]; tris += len(F)
    J["materials"].append({"name": k}); J["meshes"].append({"name": k, "primitives": [{"attributes": {"POSITION": add(P, "VEC3", 5126, True), "NORMAL": add(N, "VEC3", 5126), "COLOR_0": add(C, "VEC3", 5126), "TEXCOORD_0": add(U, "VEC2", 5126)}, "indices": add(F.reshape(-1, 1), "SCALAR", 5125), "material": i}]})
    J["nodes"].append({"name": k, "mesh": i}); J["scenes"][0]["nodes"].append(i)
J.update(bufferViews=V, accessors=A, buffers=[{"byteLength": len(B)}]); t = json.dumps(J).encode(); t += b" " * (-len(t) % 4)
while len(B) % 4: B.append(0)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models", "pyramid_inside.glb")
open(out, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(B)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(B), b"BIN\0") + bytes(B)); print("Dreiecke", tris, "MB", round(len(B) / 1e6, 2))
