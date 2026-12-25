# Laubbaum aus einem kahlen Meshy-Modell: Stamm und Äste neu gebaut (nah und fern), Laub als Zweigkarten mit einzeln gemalten Blättern.
# blender -b --factory-startup --python tools/make_leaf_tree.py -- <roh.glb> <Zielordner> <eiche|buche> [--tex <Texturordner>]
# Schreibt baum_<art>.glb (Höhe 2,03, Flächen wie baum_birke3: Material_0/Leaf nah, Far_0/FarLeaf fern) und bark_beech.png.
import bpy, sys, os, math
import numpy as np
from mathutils import Vector
A = sys.argv[sys.argv.index("--") + 1:]
RAW, OUT, ART = A[:3]
OAK = ART == "eiche"
rng = np.random.default_rng(21 if OAK else 34)
#        schmaler, Karten, Größe, Krone ab, Blattlänge, Blattbreite, Blattfarbe
WIDE, NC, SIZE, LOW, LL, LW, GREEN = (.8, 1250, .27, .4, (44, 66), (.4, .52), (.27, .39, .11)) if OAK else (1.05, 1200, .235, .39, (38, 56), (.52, .64), (.27, .41, .13))


def image(name, a, path):
    h, w = a.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=True)
    im.pixels.foreach_set(np.clip(a[::-1], 0, 1).astype(np.float32).ravel())
    im.filepath_raw = path; im.file_format = 'PNG'; im.save()
    return im


# ------------------------------------------------------------ Laub: 2x2 Zweige
N, Q = 1024, 512
leaf = np.zeros((N, N, 4))


def paint(cx, cy, ang, L, W, col, kind, box):
    r = int(L + 4)
    x0, x1 = max(int(cx) - r, box[0]), min(int(cx) + r, box[0] + Q)
    y0, y1 = max(int(cy) - r, box[1]), min(int(cy) + r, box[1] + Q)
    if x1 <= x0 or y1 <= y0: return
    y, x = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    ca, sa = math.cos(ang), math.sin(ang)
    u = ((x - cx) * ca + (y - cy) * sa) / L; v = (-(x - cx) * sa + (y - cy) * ca) / W
    if kind == "leaf":
        uu = np.clip(u, 0, 1)
        if OAK:   # Eiche: verkehrt eiförmig mit runden Lappen
            prof = np.sin(np.pi * uu ** 1.35) ** .7 * (.76 + .26 * np.cos(uu * math.tau * 4.2 + .4))
        else:     # Buche: glattes Oval mit Spitze
            prof = np.sin(np.pi * uu ** .85) ** .75
        m = (np.abs(v) < prof) & (u > 0) & (u < 1)
        vein = np.abs(np.mod(uu * 7 - np.abs(v) * 1.4, 1) - .5)
        sh = .93 + .1 * np.clip(vein * 3, 0, 1) + .12 * v
        sh = np.where(np.abs(v) * W < .9, 1.2, sh) * (.88 + .18 * uu)
    else:
        m = (np.abs(v) < 1) & (u > 0) & (u < 1); sh = 1 - .3 * v
    t = leaf[y0:y1, x0:x1]
    t[m, :3] = np.asarray(col) * np.clip(sh, .5, 1.5)[m][:, None]; t[m, 3] = 1


for q in range(4):
    bx, by = (q % 2) * Q, (q // 2) * Q
    todo = []
    for strand in range(5):   # Fächer vom Ansatz (oben Mitte) nach außen
        p = np.array([bx + Q / 2 + rng.uniform(-10, 10), by + 10.]); a = math.pi / 2 + (strand - 2) * .36 + rng.uniform(-.1, .1); n = 11
        for i in range(n):
            s = rng.uniform(29, 37) * (1 - .1 * abs(strand - 2))
            paint(p[0], p[1], a, s + 3, 2.6 - 1.6 * i / n, (.2, .15, .1), "twig", (bx, by))
            for side in (-1, 1, 0):
                if i > 0 and rng.random() < .86: todo.append((p.copy(), a + side * rng.uniform(.5, 1.25) + rng.uniform(-.2, .2)))
            p += np.array([math.cos(a), math.sin(a)]) * s; a += rng.uniform(-.13, .13)
    rng.shuffle(todo)
    for c, e in todo:
        t = rng.random(); L = rng.uniform(*LL)
        g = (np.array(GREEN) + np.array([.12, .11, .04]) * t) * rng.uniform(.72, 1.12)
        paint(c[0], c[1], e, L, L * rng.uniform(*LW) * (1. if OAK else .5), g, "leaf", (bx, by))
for ax in (0, 1):
    for e in (0, 511, 512, 1023):
        ix = [slice(None)] * 2; ix[ax] = e; leaf[tuple(ix) + (3,)] = 0
c = leaf[..., :3] * leaf[..., 3:]; w = leaf[..., 3:].copy()
F = np.exp(-2 * (np.pi * 9) ** 2 * (np.fft.fftfreq(N)[:, None] ** 2 + np.fft.fftfreq(N)[None, :] ** 2))
bl = lambda a: np.real(np.fft.ifft2(np.fft.fft2(a, axes=(0, 1)) * F[..., None], axes=(0, 1)))
cb, wb = bl(c), bl(w)
leaf[..., :3] = np.where(leaf[..., 3:] > 0, leaf[..., :3], np.where(wb > .01, cb / np.maximum(wb, .01), GREEN))
leaf_im = image(ART + "_laub", leaf, os.path.join(OUT, "_laub.png"))
bark_small = image(ART + "_rinde", np.dstack([np.ones((32, 32, 3)) * (.5, .4, .31), np.ones((32, 32))]), os.path.join(OUT, "_rinde.png"))

if not OAK and "--tex" in A:   # Buchenrinde: glatt, silbergrau, feine Querrisse und Flechten (nahtlos)
    fy = np.fft.fftfreq(N)[:, None] * N; fx = np.fft.fftfreq(N)[None, :] * N
    def noise(sx, sy):
        r = np.hypot(fx / sx, fy / sy); v = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * np.exp(-r * r) * np.maximum(r, .05))); return (v - v.mean()) / v.std()
    s = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1)
    col = np.ones((N, N, 3)) * (.47, .46, .43) + .035 * noise(5, 5)[..., None] + .018 * noise(3, 40)[..., None] + .014 * noise(150, 200)[..., None]
    li = s(noise(9, 9), 1.1, 2.)[..., None]; col = col * (1 - .4 * li) + np.array((.6, .63, .55)) * .4 * li
    cr = s(noise(8, 110), 1.8, 2.5)[..., None]; col = col * (1 - .4 * cr)
    image("bark_beech", np.dstack([col, np.ones((N, N))]), os.path.join(A[A.index("--tex") + 1], "bark_beech.png"))

# ------------------------------------------------------------ Holz
for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=RAW, merge_vertices=True)
f = next(o for o in bpy.data.objects if o.type == "MESH"); me = f.data; me.transform(f.matrix_world); f.parent = None; f.matrix_world.identity()
P = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", P); P = P.reshape(-1, 3)
P[:, 2] -= P[:, 2].min(); P *= 1.93 / P[:, 2].max()
foot = P[P[:, 2] < .1]; P[:, :2] -= (foot[:, :2].min(0) + foot[:, :2].max(0)) / 2; P[:, :2] *= WIDE
me.vertices.foreach_set("co", P.ravel()); me.update()
# Meshy liefert kahle Bäume fast flach (Relief): mehrere gedrehte, verschieden große Kopien um denselben Stamm geben eine runde Krone.
KOPIEN = [(0, 1., 1.), (64, .9, .93), (121, .97, .86)] if OAK else [(0, 1., 1.), (47, .92, .9), (92, .98, .95), (138, .88, .83)]


def turn(v, deg, wide, high):
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    return np.stack([(v[:, 0] * c - v[:, 1] * s) * wide, (v[:, 0] * s + v[:, 1] * c) * wide, v[:, 2] * high], 1)


# Stamm und Äste neu gebaut: das vereinfachte Meshy-Holz zerriss von Nahem in schwarze Splitter. Die Krone (Laubkarten) folgt weiter dem Modell.
V, NRM, UV, COL, FACE, MAT = [], [], [], [], [], []
P = np.concatenate([turn(P[::7], *K) for K in KOPIEN])
lo = P[P[:, 2] > LOW * 1.93]; C = Vector(((lo[:, 0].min() + lo[:, 0].max()) / 2, (lo[:, 1].min() + lo[:, 1].max()) / 2, 1.93 * (LOW + .97) / 2))
R = np.array([np.ptp(lo[:, 0]) / 2, np.ptp(lo[:, 1]) / 2, 1.93 * (1 - LOW) / 2])


def tube(pts, rad, sides, mat, lobes=0.):
    """Glatter, sich verjüngender Ast durch die Punkte; lobes = Wurzelanläufe am Fuß."""
    b = len(V); n = len(pts); x = Vector((1, 0, 0))
    for i, (p, r) in enumerate(zip(pts, rad)):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        x = (x - t * x.dot(t)).normalized(); y = t.cross(x)
        for k in range(sides):
            a = k * math.tau / sides; o = x * math.cos(a) + y * math.sin(a)
            rr = r * (1 + lobes * max(0, 1 - i / 3.) ** 1.5 * (.5 + .5 * math.cos(a * 5)))
            V.append(tuple(p + o * rr)); NRM.append(tuple(o)); UV.append((.5, .5))
            g = float(np.clip(1.12 - math.hypot(p.x, p.y) * .5 - max(p.z - .8, 0) * .25, .7, 1.)); COL.append((g, g, g, 1))
    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides; q = b + i * sides
            FACE.append((q + k, q + k2, q + sides + k2, q + sides + k)); MAT.append(mat)


def bend(a, b, up, n, wob):
    """Geschwungener Weg von a nach b, erst nach außen, dann nach oben."""
    m = (a + b) / 2 + Vector((0, 0, -up)) ; out = []
    for i in range(n + 1):
        t = i / n; p = a * (1 - t) ** 2 + m * 2 * t * (1 - t) + b * t * t
        if 0 < i < n: p = p + Vector(rng.uniform(-wob, wob, 3))
        out.append(p)
    return out


def ell(az, z, k): return Vector((C.x + math.cos(az) * R[0] * k * math.sqrt(max(0, 1 - z * z)), C.y + math.sin(az) * R[1] * k * math.sqrt(max(0, 1 - z * z)), C.z + z * R[2] * k))


r0 = .115 if OAK else .085
top = 1.93 * (.8 if OAK else .9)
nt_ = 13; trunk = [Vector((math.sin(i * .8) * .018 * min(i, 5) / 5 + C.x * (i / nt_) ** 2, math.cos(i * .63) * .018 * min(i, 5) / 5 + C.y * (i / nt_) ** 2, -.03 + top * i / nt_)) for i in range(nt_ + 1)]
trad = [r0 * ((1.35, 1.12, 1.02)[i] if i < 3 else (1 - .93 * ((i - 2) / (nt_ - 2)) ** (.8 if OAK else 1.))) for i in range(nt_ + 1)]
wood = [(trunk, trad, 0)]
NB = 10 if OAK else 15
for i in range(NB):
    h = (LOW - .1) + (.38 if OAK else .5) * i / NB; ti = h * nt_ * 1.93 / top; i0 = min(int(ti), nt_ - 1); a = trunk[i0].lerp(trunk[i0 + 1], ti - i0)
    ra = trad[i0] * (.62 if OAK else .45); az = i * 2.4 + rng.uniform(-.25, .25); z = -.45 + 1.15 * i / NB
    path = bend(a, ell(az, z, .68), (.05 if OAK else -.02), 7, .022 if OAK else .01)
    wood.append((path, [ra * (1 - .78 * t / 7) for t in range(8)], 1))
    for j in range(6):   # Zweige bis in den Laubrand
        s0 = 2 + j * .85; k0 = min(int(s0), 6); q = path[k0].lerp(path[k0 + 1], s0 - k0); rq = ra * (1 - .78 * s0 / 7) * .55
        t2 = ell(az + rng.uniform(-.75, .75), float(np.clip(z + rng.uniform(-.35, .5), -.75, .95)), rng.uniform(.8, .93))
        wood.append((bend(q, t2, .02, 4, .014), [rq * (1 - .8 * t / 4) for t in range(5)], 2))
for pts, rad, lv in wood:
    tube(pts, rad, (14, 8, 5)[lv], 0, .45 if lv == 0 else 0.)
    if lv < 2: tube(pts[::2] if lv else pts, rad[::2] if lv else rad, (7, 4)[lv], 2)
print("INFO Holz", MAT.count(0) * 2, "fern", MAT.count(2) * 2)

# ------------------------------------------------------------ Laubkarten an den Zweigen
e = (lo - np.array(C)) / R; depth = np.linalg.norm(e, axis=1)
cand = lo[(depth > .5)]; pick = []
grid = {}
D = .046 if OAK else .042
for i in rng.permutation(len(cand)):   # gleichmäßig verteilt, nie zwei dicht beieinander
    p = cand[i]; g = tuple((p // D).astype(int))
    if any(np.sum((p - q) ** 2) < D * D for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1) for q in grid.get((g[0] + x, g[1] + y, g[2] + z), ())): continue
    grid.setdefault(g, []).append(p); pick.append(p)
    if len(pick) >= NC: break
# Lücken der Krone füllen: wo in einer Richtung kein Laub hängt, sah man durch den Baum in den Himmel.
E = (np.array(pick) - np.array(C)) / R; have = E[np.linalg.norm(E, axis=1) > .5]; have /= np.linalg.norm(have, axis=1)[:, None]; full = len(pick)
for i in range(900):
    z = 1 - 1.62 * (i + .5) / 900; a = i * 2.39996; u = np.array([math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z])
    if (have @ u > math.cos(.17)).sum() >= 3: continue
    have = np.vstack([have, u]); pick.append(np.array(C) + u * R * rng.uniform(.6, .84))
rng.shuffle(pick)   # die ferne Fassung nimmt jede vierte
print("INFO Lücken gefüllt", len(pick) - full)
cards = [(p, SIZE * rng.uniform(.8, 1.2)) for p in pick]; near_n = len(cards)
cards += [(p, s * 1.75) for p, s in cards[::4]]
for ci, (p, size) in enumerate(cards):
    p = Vector(p.tolist()); q3 = Vector(((p.x - C.x) / R[0], (p.y - C.y) / R[1], (p.z - C.z) / R[2])); out = q3.normalized()
    d = (out + Vector(rng.uniform(-.75, .75, 3)) + Vector((0, 0, -.1))).normalized()
    side = d.cross(Vector(rng.uniform(-1, 1, 3))).normalized(); n0 = side.cross(d).normalized()
    b = len(V); q = int(rng.integers(4)); fl = rng.random() < .5
    light = (.62 + .4 * min(q3.length, 1.) ** 1.5) * (.92 + .13 * max(q3.z, -1)) * rng.uniform(.86, 1.1); warm = rng.uniform(.92, 1.14)
    for ux, vy in ((0, 0), (1, 0), (1, 1), (0, 1)):
        v = p + side * (ux - .5) * size + d * (vy - .25) * size
        V.append(tuple(v)); o = Vector(((v.x - C.x) / R[0], (v.y - C.y) / R[1], (v.z - C.z) / R[2] + .25)).normalized()
        n = n0 if n0.dot(o) > 0 else -n0
        NRM.append(tuple((o * .78 + n * .3).normalized())); uu = 1 - ux if fl else ux
        UV.append(((q % 2 + uu) / 2, 1 - (q // 2 + vy) / 2)); COL.append((light * warm, light, light * .95, 1))
    FACE.append((b, b + 1, b + 2, b + 3)); MAT.append(1 if ci < near_n else 3)

m2 = bpy.data.meshes.new(ART); m2.from_pydata(V, [], FACE)
for x in list(bpy.data.materials): bpy.data.materials.remove(x)
for name, im, alpha in (("Material_0", bark_small, False), ("Leaf", leaf_im, True), ("Far_0", bark_small, False), ("FarLeaf", leaf_im, True)):
    m = bpy.data.materials.new(name); m.name = name; m.use_nodes = True; nt = m.node_tree; bs = nt.nodes["Principled BSDF"]; bs.inputs["Roughness"].default_value = .9
    ti = nt.nodes.new("ShaderNodeTexImage"); ti.image = im; nt.links.new(ti.outputs["Color"], bs.inputs["Base Color"])
    if alpha: nt.links.new(ti.outputs["Alpha"], bs.inputs["Alpha"])
    m2.materials.append(m); assert m.name == name, m.name
m2.polygons.foreach_set("material_index", MAT); m2.polygons.foreach_set("use_smooth", [True] * len(FACE))
uvl = m2.uv_layers.new(name="UVMap"); li = np.empty(len(m2.loops), int); m2.loops.foreach_get("vertex_index", li)
uvl.data.foreach_set("uv", np.array(UV)[li].astype(np.float32).ravel())
ca = m2.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT'); ca.data.foreach_set("color", np.array(COL, np.float32).ravel()); m2.color_attributes.active_color = ca
m2.normals_split_custom_set_from_vertices([tuple(n) for n in NRM])
ob = bpy.data.objects.new(ART, m2)
for o in list(bpy.context.scene.objects): bpy.data.objects.remove(o)
bpy.context.scene.collection.objects.link(ob)
ziel = os.path.join(OUT, "baum_%s.glb" % ART)
bpy.ops.export_scene.gltf(filepath=ziel, export_format='GLB', export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_yup=True)
for x in ("_laub.png", "_rinde.png"): os.remove(os.path.join(OUT, x))
print("INFO", ART, "Karten", near_n, len(cards) - near_n, "Breite", R * 2, os.path.getsize(ziel) // 1024, "KB")
