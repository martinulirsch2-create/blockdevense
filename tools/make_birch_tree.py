# Neue Birke: geschlossener Stamm, Äste und hängende Zweige aus Röhren, Laub als Zweigkarten mit einzelnen Blättern.
# blender -b --factory-startup --python tools/make_birch_tree.py -- <Zielordner> [--tex <Texturordner>]
# Schreibt baum_birke3.glb (Höhe 2,03 wie das alte Modell) und bark_birch2.png.
import bpy, sys, os, math
import numpy as np
from mathutils import Vector, Matrix
A = sys.argv[sys.argv.index("--") + 1:]
OUT = A[0]
TEX = A[2] if len(A) > 2 else OUT
rng = np.random.default_rng(11)


def image(name, a, path):
    h, w = a.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=True)
    im.pixels.foreach_set(np.clip(a[::-1], 0, 1).astype(np.float32).ravel())
    im.filepath_raw = path
    im.file_format = 'PNG'
    im.save()
    return im


# ------------------------------------------------------------ Laub: 2x2 Zweige mit Blättern
N = 1024
leaf = np.zeros((N, N, 4)); leaf[..., :3] = (.24, .34, .1)


def paint(cx, cy, ang, L, W, col, kind, box):
    """Blatt (Birke: Dreieck mit gesägtem Rand) oder Zweigstück; (cx,cy) = Ansatz, ang = Richtung."""
    r = int(L + 4)
    x0, x1 = max(int(cx) - r, box[0]), min(int(cx) + r, box[0] + 512)
    y0, y1 = max(int(cy) - r, box[1]), min(int(cy) + r, box[1] + 512)
    y, x = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    ca, sa = math.cos(ang), math.sin(ang)
    u = ((x - cx) * ca + (y - cy) * sa) / L
    v = (-(x - cx) * sa + (y - cy) * ca) / W
    if kind == "leaf":
        uu = np.clip(u, 0, 1)
        prof = np.where(uu < .3, np.sqrt(np.clip(1 - ((.3 - uu) / .3) ** 2, 0, 1)), (1 - (uu - .3) / .7) ** .85)
        prof = prof * (1 + .1 * (np.mod(uu * 11, 1) - .5))
        m = (np.abs(v) < prof) & (u > 0) & (u < 1)
        vein = np.abs(np.mod(uu * 7 - np.abs(v) * 1.5, 1) - .5)
        sh = .95 + .07 * np.clip(vein * 3, 0, 1) + .12 * v
        sh = np.where(np.abs(v) * W < .8, 1.14, sh) * (.9 + .16 * uu)
    else:
        m = (np.abs(v) < 1) & (u > 0) & (u < 1)
        sh = 1 - .3 * v
    t = leaf[y0:y1, x0:x1]
    t[m, :3] = np.asarray(col) * np.clip(sh, .5, 1.5)[m][:, None]
    t[m, 3] = 1


for q in range(4):
    bx, by = (q % 2) * 512, (q // 2) * 512
    for strand in range([3, 4, 3, 4][q]):   # hängende Zweiglein, von oben Mitte nach unten
        p = np.array([bx + 256 + rng.uniform(-24, 24), by + 14.])
        a = math.pi / 2 + (strand - 1.2) * .5 + rng.uniform(-.2, .2)
        n = 16
        pts = []
        for i in range(n):
            pts.append((p.copy(), a))
            s = 28 * rng.uniform(.85, 1.1)
            paint(p[0], p[1], a, s + 3, 1.9 - 1. * i / n, (.2, .13, .08), "twig", (bx, by))
            p += np.array([math.cos(a), math.sin(a)]) * s
            a += (math.pi / 2 - a) * .16 + rng.uniform(-.16, .16)
        for i, (c, d) in enumerate(pts):
            for side in (-1, 1):
                if rng.random() < (.6 if i == 0 else .16):
                    continue
                L = rng.uniform(27, 43) * (1 - .25 * i / n)
                t = rng.random()
                g = np.array([.33 + .15 * t, .46 + .13 * t, .14 + .07 * t]) * rng.uniform(.78, 1.12)
                e = d + side * rng.uniform(.3, 1.25)
                st = c + np.array([math.cos(e), math.sin(e)]) * 9
                paint(c[0], c[1], e, 11, 1.2, (.3, .32, .12), "twig", (bx, by))
                paint(st[0], st[1], e + rng.uniform(-.2, .2), L, L * rng.uniform(.3, .4), g, "leaf", (bx, by))
for ax in (0, 1):   # Rand frei, sonst schmiert der Nachbar hinein
    for e in (0, 511, 512, 1023):
        ix = [slice(None)] * 2; ix[ax] = e; leaf[tuple(ix) + (3,)] = 0
# Farbe unter durchsichtigen Stellen = Blattgrün aus der Nähe (kein heller Saum)
c = leaf[..., :3] * leaf[..., 3:]; w = leaf[..., 3:].copy()
F = np.exp(-2 * (np.pi * 9) ** 2 * (np.fft.fftfreq(N)[:, None] ** 2 + np.fft.fftfreq(N)[None, :] ** 2))
bl = lambda a: np.real(np.fft.ifft2(np.fft.fft2(a, axes=(0, 1)) * F[..., None], axes=(0, 1)))
cb, wb = bl(c), bl(w)
leaf[..., :3] = np.where(leaf[..., 3:] > 0, leaf[..., :3], np.where(wb > .01, cb / np.maximum(wb, .01), (.3, .43, .11)))
leaf_im = image("birke_laub", leaf, os.path.join(OUT, "_laub.png"))

# ------------------------------------------------------------ Rinde (nahtlos)
n2 = 1024
fy = np.fft.fftfreq(n2)[:, None] * n2; fx = np.fft.fftfreq(n2)[None, :] * n2


def noise(sx, sy, p=1.):   # sx/sy: typische Wellen je Bild quer/hoch
    r = np.hypot(fx / sx, fy / sy)
    f = np.fft.fft2(rng.standard_normal((n2, n2))) * np.exp(-r * r) * np.maximum(r, .05) ** p
    v = np.real(np.fft.ifft2(f)); return (v - v.mean()) / v.std()


s = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((x - a) / (b - a), 0, 1))
soft = noise(5, 5); band = noise(2, 26); fine = noise(140, 260)
col = np.ones((n2, n2, 3)) * (.82, .8, .75)
col += .035 * soft[..., None] + .022 * band[..., None] * np.array((1, .93, .8)) + .022 * fine[..., None]
peel = s(noise(4, 34), 1.7, 2.6)   # abgelöste, rötliche Schichten
col = col * (1 - .6 * peel[..., None]) + np.array((.7, .59, .49)) * .6 * peel[..., None]
lent = noise(11, 90)
halo = s(lent, 1.25, 2.3); dark = s(lent, 1.95, 2.35)   # Korkwarzen: dunkle Querstriche mit weichem Hof
col = col * (1 - .3 * halo[..., None]) + np.array((.5, .43, .36)) * .3 * halo[..., None]
col = col * (1 - .88 * dark[..., None]) + np.array((.1, .085, .075)) * .88 * dark[..., None]
scar = s(noise(5, 8) + .35 * noise(30, 40), 2.35, 2.75)   # aufgerissene, schwarze Stellen
col = col * (1 - .85 * scar[..., None]) + np.array((.12, .1, .09)) * (1 + .3 * fine[..., None]) * .85 * scar[..., None]
image("bark_birch2", np.dstack([col, np.ones((n2, n2))]), os.path.join(TEX, "bark_birch2.png"))
bark_small = image("birke_rinde", np.dstack([np.ones((32, 32, 3)) * (.8, .78, .73), np.ones((32, 32))]), os.path.join(OUT, "_rinde.png"))

# ------------------------------------------------------------ Baum (Meter, z oben)
V, NRM, UV, COL, FACE, MAT = [], [], [], [], [], []
matn = [0]   # Material der Röhren: 0 nah, 2 Fernfassung


def tube(pts, rad, sides, brown, cap=True):
    """Geschlossene Röhre entlang pts; Ringe teilen sich die Punkte, also keine Risse."""
    base = len(V)
    up = Vector((0.31, 0.17, 0.93)).normalized()
    t0 = (pts[1] - pts[0]).normalized()
    x = t0.cross(up)
    x = x.normalized() if x.length > .05 else t0.orthogonal().normalized()
    ln = 0.
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        x = (x - t * x.dot(t)).normalized(); y = t.cross(x)
        if i: ln += (p - pts[i - 1]).length
        for k in range(sides):
            a = math.tau * k / sides
            d = x * math.cos(a) + y * math.sin(a)
            r = rad[i] if not callable(rad[i]) else rad[i](a)
            V.append(p + d * r); NRM.append(d); UV.append((k / sides, ln)); COL.append((brown[i],) * 3 + (1,))
    for i in range(len(pts) - 1):
        for k in range(sides):
            a = base + i * sides + k; b = base + i * sides + (k + 1) % sides
            FACE.append((a, b, b + sides, a + sides)); MAT.append(matn[0])
    if cap:
        t = (pts[-1] - pts[-2]).normalized()
        V.append(pts[-1] + t * rad[-1] if not callable(rad[-1]) else pts[-1]); NRM.append(t); UV.append((.5, ln)); COL.append((brown[-1],) * 3 + (1,))
        for k in range(sides):
            FACE.append((base + (len(pts) - 1) * sides + k, base + (len(pts) - 1) * sides + (k + 1) % sides, len(V) - 1)); MAT.append(matn[0])


def curve(p, d, L, n, droop, wob):
    pts = [p.copy()]
    for i in range(n):
        d = (d + Vector((rng.uniform(-wob, wob), rng.uniform(-wob, wob), -droop * (i + 1) / n))).normalized()
        p = p + d * (L / n); pts.append(p.copy())
    return pts


H = 7.7
CROWN = Vector((0, 0, 5.1)); CR = Vector((2.1, 2.1, 3.7))
tp = []
for i in range(19):
    t = i / 18
    tp.append(Vector((.16 * math.sin(t * 3.3) + .05 * math.sin(t * 11), .12 * math.sin(t * 2.6 + 1) - .1, H * t ** 1.05 - .12)))
tr = lambda t: .165 * (1 - t) ** .85 + .012
rads = []
for i in range(19):
    t = i / 18
    fl = max(0, 1 - t * 9)
    rads.append((lambda a, r=tr(t), f=fl: r * (1 + f * (.45 + .28 * math.cos(a * 5 + .6)))))
tube(tp, rads, 14, [1.] * 14 + [.9, .75, .6, .5, .42])
far = [([tp[i] for i in (0, 1, 3, 7, 12, 18)], [rads[i](0.) for i in (0, 1, 3, 7, 12, 18)], 6, [1., 1., 1., 1., .9, .5])]   # wenige Kanten für weiter weg
cards = []


def at(pts, t):
    f = t * (len(pts) - 1); i = min(int(f), len(pts) - 2)
    return pts[i].lerp(pts[i + 1], f - i)


def hang(p, out, size):
    cards.append((p, out, size))


NB = 27
for b in range(NB):
    t = .27 + .68 * (b / (NB - 1)) ** .92
    p = at(tp, t)
    a = b * 2.39996 + rng.uniform(-.25, .25)
    el = math.radians(36 + 34 * t + rng.uniform(-8, 8))
    L = (2.5 * (1 - t) ** .6 + .35) * rng.uniform(.75, 1.15)
    d = Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)))
    pts = curve(p, d, L, 7, .34, .1)
    r0 = min(tr(t) * .62, .05) * (.7 + .3 * L / 2.9)
    tube(pts, [r0 * (1 - .82 * i / 7) for i in range(8)], 6, [.8, .72, .62, .54, .48, .44, .4, .38])
    far.append(([pts[0], pts[3], pts[7]], [r0 * 1.1, r0 * .8, r0 * .3], 3, [.75, .55, .4]))
    nt = 5 + int(L > 1.4) * 2
    for k in range(nt):
        s = .26 + .7 * (k + rng.uniform(.1, .9)) / nt
        q = at(pts, s)
        out = (at(pts, min(s + .1, 1)) - q).normalized() if s < .9 else (pts[-1] - pts[-2]).normalized()
        side = out.cross(Vector((0, 0, 1))).normalized() * (1 if k % 2 else -1)
        dd = (out * .75 + side * rng.uniform(.4, .9) + Vector((0, 0, rng.uniform(-.1, .3)))).normalized()
        TL = rng.uniform(.6, 1.15) * (.65 + .35 * L / 2.5)
        tw = curve(q, dd, TL, 4, .75, .12)
        rr = r0 * (1 - .82 * s) * .55
        tube(tw, [max(rr * (1 - .2 * i), .0035) for i in range(5)], 3, [.42, .38, .35, .33, .3])
        for m in range(8):
            u = .15 + .85 * (m + rng.random()) / 8
            hang(at(tw, min(u, 1)), dd, rng.uniform(.48, .72))
    for m in range(6):
        u = .5 + .5 * (m + rng.random()) / 6
        hang(at(pts, u), d, rng.uniform(.45, .65))
for m in range(26):
    hang(at(tp, rng.uniform(.8, 1)), Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), .4)).normalized(), rng.uniform(.4, .6))
matn[0] = 2
for f in far:
    tube(*f)
near_n = len(cards)
cards += [(p, o, s * 1.95) for p, o, s in cards[::4]]   # Fernlaub: ein Viertel der Karten, dafür größer
for ci, (p, out, size) in enumerate(cards):   # Karte hängt am Zweig: Ansatz oben, Spitze nach unten außen
    down = (Vector((0, 0, -1)) + out * rng.uniform(.1, .8) + Vector(rng.uniform(-.28, .28, 3))).normalized()
    side = down.cross(Vector((math.cos(o := rng.uniform(0, math.tau)), math.sin(o), .1))).normalized()
    b = len(V); q = int(rng.integers(4)); fl = rng.random() < .5
    e = Vector(((p.x - CROWN.x) / CR.x, (p.y - CROWN.y) / CR.y, (p.z - CROWN.z) / CR.z))
    depth = min(e.length, 1.)
    light = (.72 + .32 * depth ** 1.5) * (.92 + .12 * max(e.z, -1)) * rng.uniform(.86, 1.1)
    warm = rng.uniform(.92, 1.14)
    n0 = side.cross(down).normalized()
    for ux, vy in ((0, 0), (1, 0), (1, 1), (0, 1)):
        v = p + side * (ux - .5) * size + down * vy * size - down * .03
        V.append(v)
        o = Vector(((v.x - CROWN.x) / CR.x, (v.y - CROWN.y) / CR.y, (v.z - CROWN.z) / CR.z + .25)).normalized()
        n = n0 if n0.dot(o) > 0 else -n0
        NRM.append((o * .78 + n * .3).normalized())
        uu = (1 - ux if fl else ux)
        UV.append(((q % 2 + uu) / 2, 1 - (q // 2 + vy) / 2))
        COL.append((light * warm, light, light * .95, 1))
    FACE.append((b, b + 1, b + 2, b + 3)); MAT.append(1 if ci < near_n else 3)

zmin = min(v.z for v in V); zmax = max(v.z for v in V)
k = 2.03 / (zmax - zmin)
me = bpy.data.meshes.new("Birke")
me.from_pydata([v * k for v in V], [], FACE)
for name, im, alpha in (("Material_0", bark_small, False), ("Leaf", leaf_im, True), ("Far_0", bark_small, False), ("FarLeaf", leaf_im, True)):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; bs = nt.nodes["Principled BSDF"]; bs.inputs["Roughness"].default_value = .9
    ti = nt.nodes.new("ShaderNodeTexImage"); ti.image = im
    nt.links.new(ti.outputs["Color"], bs.inputs["Base Color"])
    if alpha:
        nt.links.new(ti.outputs["Alpha"], bs.inputs["Alpha"])
    me.materials.append(m)
me.polygons.foreach_set("material_index", MAT)
me.polygons.foreach_set("use_smooth", [True] * len(FACE))
uvl = me.uv_layers.new(name="UVMap"); li = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", li)
uvl.data.foreach_set("uv", np.array(UV)[li].astype(np.float32).ravel())
ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT'); ca.data.foreach_set("color", np.array(COL, np.float32).ravel())
me.color_attributes.active_color = ca
me.normals_split_custom_set_from_vertices([tuple(n) for n in NRM])
ob = bpy.data.objects.new("Birke", me)
for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o)
bpy.context.scene.collection.objects.link(ob)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "baum_birke3.glb"), export_format='GLB', export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_yup=True)
for f in ("_laub.png", "_rinde.png"): os.remove(os.path.join(OUT, f)) if "--keep" not in A else None
print("INFO Birke: Dreiecke Holz", sum(2 if len(f) == 4 else 1 for f, m in zip(FACE, MAT) if m == 0), "fern", sum(2 if len(f) == 4 else 1 for f, m in zip(FACE, MAT) if m == 2), "Laubkarten", near_n, "fern", len(cards) - near_n, "Hoehe", round(zmax - zmin, 2), "k", round(k, 4))
