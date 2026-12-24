# Neue Fichte: runder Stamm, Astquirle aus Röhren, Nadelzweige als gebogene Karten mit einzeln gemalten Nadeln.
# blender -b --factory-startup --python tools/make_spruce_tree.py -- <Zielordner>      Schreibt baum_fichte2.glb.
import bpy, sys, os, math
import numpy as np
from mathutils import Vector
OUT = sys.argv[sys.argv.index("--") + 1]
rng = np.random.default_rng(5)
N, Q = 2048, 1024
leaf = np.zeros((N, N, 4), np.float32)


def stroke(p, a, L, W, col, box):
    """Nadel oder Zweigstück: Strich mit Spitze, oben heller als unten."""
    e = p + np.array([math.cos(a), math.sin(a)]) * L
    x0, x1 = max(int(min(p[0], e[0]) - W - 1), box[0] + 2), min(int(max(p[0], e[0]) + W + 2), box[0] + Q - 2)
    y0, y1 = max(int(min(p[1], e[1]) - W - 1), box[1] + 2), min(int(max(p[1], e[1]) + W + 2), box[1] + Q - 2)
    if x1 <= x0 or y1 <= y0: return
    y, x = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    ca, sa = math.cos(a), math.sin(a)
    u = ((x - p[0]) * ca + (y - p[1]) * sa) / L; v = (-(x - p[0]) * sa + (y - p[1]) * ca) / W
    m = (u > 0) & (u < 1) & (np.abs(v) < np.minimum(1, (1.04 - u) * 3.5))
    t = leaf[y0:y1, x0:x1]
    t[m, :3] = np.asarray(col) * (1 - .25 * v + .3 * u)[m][:, None]; t[m, 3] = 1


def twig(p, a, L, box, needle, lvl):
    """Zweig mit Nadeln ringsum; lvl 0 trägt Seitenzweige."""
    n = max(4, int(L / 9)); s = L / n; side_at = 0
    for i in range(n):
        f = i / n
        stroke(p, a, s + 2, (4.5 if lvl == 0 else 2.6) * (1 - .6 * f), (.25, .16, .09), box)
        for sd in (-1, 1):
            for j in range(3):
                t = rng.random(); new = max(0., f - .72) * 1.6   # frische, hellere Triebspitzen
                g = np.array([.2 + .12 * t + .22 * new, .36 + .15 * t + .24 * new, .17 + .06 * t + .04 * new]) * rng.uniform(.72, 1.15)
                q = p + np.array([math.cos(a), math.sin(a)]) * s * rng.random()
                stroke(q, a + sd * rng.uniform(.35, 1.05), needle * rng.uniform(.75, 1.15) * (1 - .3 * f), 1.9, g, box)
        p = p + np.array([math.cos(a), math.sin(a)]) * s
        a += rng.uniform(-.035, .035) + (math.pi / 2 - a) * (.02 if lvl else .05)
        if lvl == 0 and i * s - side_at > 62 and f < .93:
            side_at = i * s
            for sd in (-1, 1):
                if rng.random() < .93:
                    todo.append((p.copy(), a + sd * rng.uniform(.72, .98), (Q * .43) * (1 - f) ** .8 * min(1, .55 + f * 2.2) * rng.uniform(.8, 1.08) + 30))


for q in range(4):
    bx = (q % 2 * Q, q // 2 * Q); todo = []
    c0 = np.array([bx[0] + Q / 2, bx[1] + 6.])
    twig(c0, math.pi / 2 + rng.uniform(-.05, .05), Q * .93, bx, 30, 0)
    for t in todo: twig(*t, bx, 25, 1)
    twig(c0, math.pi / 2, Q * .9, bx, 26, 2)

print("DECKUNG", leaf[..., 3].mean())
w = leaf[..., 3:].copy(); c = leaf[..., :3] * w   # Farbe unter durchsichtigen Stellen: Nadelgrün der Umgebung
F = np.exp(-2 * (np.pi * 9) ** 2 * (np.fft.fftfreq(N)[:, None] ** 2 + np.fft.fftfreq(N)[None, :] ** 2))
bl = lambda a: np.real(np.fft.ifft2(np.fft.fft2(a, axes=(0, 1)) * F[..., None], axes=(0, 1)))
cb, wb = bl(c), bl(w)
leaf[..., :3] = np.where(w > 0, leaf[..., :3], np.where(wb > .01, cb / np.maximum(wb, .01), (.17, .29, .14)))


def image(name, a, path):
    im = bpy.data.images.new(name, a.shape[1], a.shape[0], alpha=True)
    im.pixels.foreach_set(np.clip(a[::-1], 0, 1).astype(np.float32).ravel())
    im.filepath_raw = path; im.file_format = 'PNG'; im.save(); return im


leaf_im = image("fichte_nadeln", leaf, os.path.join(OUT, "_nadeln.png"))
bark_im = image("fichte_rinde", np.dstack([np.ones((32, 32, 3)) * (.3, .22, .16), np.ones((32, 32))]), os.path.join(OUT, "_rinde2.png"))

V, NRM, UV, COL, FACE, MAT = [], [], [], [], [], []


def tube(pts, rad, sides, brown, mat):
    base = len(V); t0 = (pts[1] - pts[0]).normalized(); x = t0.orthogonal().normalized(); ln = 0.
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        x = (x - t * x.dot(t)).normalized(); y = t.cross(x)
        if i: ln += (p - pts[i - 1]).length
        for k in range(sides):
            a = math.tau * k / sides; d = x * math.cos(a) + y * math.sin(a)
            r = rad[i](math.atan2(d.y, d.x)) if callable(rad[i]) else rad[i]
            V.append(p + d * r); NRM.append(d); UV.append((k / sides, ln)); COL.append((brown[i],) * 3 + (1,))
    for i in range(len(pts) - 1):
        for k in range(sides):
            a = base + i * sides + k; b = base + i * sides + (k + 1) % sides
            FACE.append((a, b, b + sides, a + sides)); MAT.append(mat)


H = 9.5
crown = lambda t: 2.35 * (1 - t) ** .82 + .12   # Kegelumriss
tr = lambda t: .19 * (1 - t) ** .9 + .012
tp = [Vector((.05 * math.sin(i * .7), .05 * math.sin(i * .5 + 1), H * i / 16 - (.12 if i == 0 else 0))) for i in range(17)]
fl = [max(0, 1 - i / 16 * 11) for i in range(17)]
tube(tp, [(lambda a, r=tr(i / 16), f=fl[i]: r * (1 + f * (.5 + .3 * math.cos(a * 5 + .6)))) for i in range(17)], 16, [1.] * 13 + [.9, .8, .7, .6], 0)
tube([tp[i] for i in (0, 1, 4, 9, 16)], [tr(i / 16) * (1.5 if i == 0 else 1) for i in (0, 1, 4, 9, 16)], 6, [1., 1., 1., .9, .6], 2)
cards = []   # Ansatz, Richtung, seitliche Richtung, Länge, Breite, wie weit außen (0..1)
UP = Vector((0, 0, 1))
t, w = .19, 0
while t < .985:
    nb = 8 if t < .5 else (7 if t < .75 else 5)
    for b in range(nb):
        a = b * math.tau / nb + w * 2.4 + rng.uniform(-.22, .22)
        tt = min(t + rng.uniform(-.012, .012), .985)
        L = crown(tt) * rng.uniform(.82, 1.08)
        el = math.radians(-14 + 62 * tt ** 1.3 + rng.uniform(-6, 6))
        d = Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)))
        n = 6; pts = [Vector((0, 0, H * tt))]
        for i in range(n):   # erst hängen, die Spitze hebt sich wieder
            d = (d + UP * (-.13 if i < 3 else .1) * (1.2 - tt)).normalized(); pts.append(pts[-1] + d * L / n)
        r0 = min(tr(tt) * .45, .027)
        sf = tr(tt); d0 = (pts[1] - pts[0]).normalized(); neck = [(.8, 2.6), (1.05, 2.1), (1.3, 1.5)] if tt < .6 else []   # Astansatz läuft breit in den Stamm
        tube([pts[0]] + [pts[0] + d0 * sf * f for f, _ in neck] + pts[1:], [r0 * 2.6 if neck else r0] + [r0 * g for _, g in neck] + [r0 * (1 - .85 * i / n) for i in range(1, n + 1)], 6 if tt < .4 else 5, [.95] * (len(neck) + 1) + [.65, .55, .5, .45, .4, .4], 0)
        P = lambda s: pts[min(int(s * n), n - 1)].lerp(pts[min(int(s * n), n - 1) + 1], s * n - min(int(s * n), n - 1))
        D = lambda s: (pts[min(int(s * n), n - 1) + 1] - pts[min(int(s * n), n - 1)]).normalized()
        m = max(3, int(L / .24)); s0 = .2 if tt < .6 else .06
        for k in range(m):   # Seitenzweige links und rechts, dazwischen Zweige auf dem Ast
            s = s0 + (1 - s0) * (k + rng.uniform(.2, .8)) / m
            o = D(s); side = o.cross(UP).normalized()
            for sd in (-1, 1):
                dd = (o * .8 + side * sd * rng.uniform(.65, .95) - UP * rng.uniform(.12, .5)).normalized()
                sl = (.36 + .42 * (1 - s)) * min(1, .45 + L * .4) * rng.uniform(.85, 1.15)
                cards.append((P(s), dd, dd.cross(UP).normalized() + UP * rng.uniform(-.35, .35), sl, sl * .72, s))
            if k % 2 == 0:
                cards.append((P(s * .9), (o + UP * .08).normalized(), (side + UP * rng.uniform(-.5, .5)).normalized(), .5 * min(1, .5 + L * .35), .4 * min(1, .5 + L * .35), s))
        cards.append((P(.8), D(.9), (D(.9).cross(UP) + UP * rng.uniform(-.3, .3)).normalized(), .42 * min(1, .6 + L * .3), .34, 1.))
    t += (.047 if t < .6 else .04) * rng.uniform(.9, 1.1); w += 1
for k in range(5):   # Wipfel
    a = k * 1.26; cards.append((Vector((0, 0, H * (.93 + .005 * k))), Vector((.12 * math.cos(a), .12 * math.sin(a), 1)).normalized(), Vector((-math.sin(a), math.cos(a), 0)), .62, .3, 1.))
near_n = len(cards)
cards += [(p, d, s, l * 1.75, b * 1.75, o) for p, d, s, l, b, o in cards[::4]]   # Fernlaub
for ci, (p, d, side, l, b, o) in enumerate(cards):
    far = ci >= near_n; q = int(rng.integers(4)); flip = rng.random() < .5; base = len(V)
    side = (side - d * side.dot(d)).normalized(); nn = side.cross(d).normalized(); nn = nn if nn.z >= 0 else -nn
    light = (.5 + .55 * o) * rng.uniform(.85, 1.12); warm = rng.uniform(.9, 1.12)
    segs = 1 if far else 2
    for i in range(segs + 1):
        f = i / segs; c = p + d * l * f - UP * (.22 * l * f * f)
        for ux in (0, 1):
            v = c + side * (ux - .5) * b - nn * abs(ux - .5) * b * .3
            V.append(v)
            out = Vector((v.x, v.y, .45 * math.hypot(v.x, v.y) + .12)).normalized()
            NRM.append((out * .6 + nn * .55 + side * (ux - .5) * .5).normalized())
            UV.append(((q % 2 + (1 - ux if flip else ux)) / 2, 1 - (q // 2 + f) / 2)); COL.append((light * warm, light, light * .97, 1))
    for i in range(segs):
        a = base + i * 2; FACE.append((a, a + 1, a + 3, a + 2)); MAT.append(3 if far else 1)
zmin = min(v.z for v in V); zmax = max(v.z for v in V); k = 2.03 / (zmax - zmin)
me = bpy.data.meshes.new("Fichte"); me.from_pydata([v * k for v in V], [], FACE)
for name, im in (("Material_0", bark_im), ("Leaf", leaf_im), ("Far_0", bark_im), ("FarLeaf", leaf_im)):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; bs = nt.nodes["Principled BSDF"]
    ti = nt.nodes.new("ShaderNodeTexImage"); ti.image = im; nt.links.new(ti.outputs["Color"], bs.inputs["Base Color"])
    if im == leaf_im: nt.links.new(ti.outputs["Alpha"], bs.inputs["Alpha"])
    me.materials.append(m)
me.polygons.foreach_set("material_index", MAT); me.polygons.foreach_set("use_smooth", [True] * len(FACE))
uvl = me.uv_layers.new(name="UVMap"); li = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", li)
uvl.data.foreach_set("uv", np.array(UV)[li].astype(np.float32).ravel())
ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT'); ca.data.foreach_set("color", np.array(COL, np.float32).ravel()); me.color_attributes.active_color = ca
me.normals_split_custom_set_from_vertices([tuple(n) for n in NRM])
ob = bpy.data.objects.new("Fichte", me)
for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o)
bpy.context.scene.collection.objects.link(ob)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "baum_fichte2.glb"), export_format='GLB', export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_yup=True)
if "--keep" not in sys.argv:
    for f in ("_nadeln.png", "_rinde2.png"): os.remove(os.path.join(OUT, f))
print("INFO Fichte: Dreiecke je Material", [sum(2 for m in MAT if m == i) for i in range(4)], "Karten", near_n)
