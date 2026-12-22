"""Steinbruch (quarry.glb) aus dem Meshy-Rohmodell (Auftrag 01a29ea9-d017-7622-9c78-6e5c6fd674be, nach Steinmine.glb als Vorlage):
Das Rohmodell ist in sich schief, deshalb großflächig auf die Höhen von Steinmine.glb gebogen (Maße in world.gd bleiben gültig).
Löcher mit einer Unterlage gefüllt, 2,9 Mio. -> 150 000 Dreiecke, feine Formen in der Normalkarte.
Aufruf: blender -b --factory-startup --python tools/make_quarry.py -- ROH.glb Steinmine.glb assets/models/quarry.glb"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy as np, bake_down as bd
from mathutils import Vector
from mathutils.bvhtree import BVHTree
SRC, OLD, OUT = sys.argv[sys.argv.index("--") + 1:]
G = 64   # Höhenraster zum Zurechtbiegen
def heights(o):
    t = BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get())
    h = np.full((G, G), np.nan)
    for i in range(G):
        for j in range(G):
            hit = t.ray_cast(Vector((-1 + (i + .5) * 2 / G, -1 + (j + .5) * 2 / G, 1)), Vector((0, 0, -1)))[0]
            if hit is not None: h[i, j] = hit.z
    return h
def solid(v):   # Löcher mitten im Modell (neben der Treppe) zählen als bedeckt: von außen fluten
    n = len(v); a = np.zeros((n + 2, n + 2), bool); a[0] = True; f = np.pad(~v, 1, constant_values=True)
    for _ in range(4 * n): a[1:] |= a[:-1] & f[1:]; a[:-1] |= a[1:] & f[:-1]; a[:, 1:] |= a[:, :-1] & f[:, 1:]; a[:, :-1] |= a[:, 1:] & f[:, :-1]
    return ~a[1:-1, 1:-1]
def box(o):
    c = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get("co", c); c = c.reshape(-1, 3); return c, c.min(0), c.max(0)
o = bd.load(OLD); old = heights(o); _, olo, ohi = box(o)
ob = bd.load(SRC); c, lo, hi = box(ob)
c[:, :2] = (c[:, :2] - lo[:2]) / (hi[:2] - lo[:2]) * (ohi[:2] - olo[:2]) + olo[:2]   # gleicher Umriss
ob.data.vertices.foreach_set("co", c.ravel()); ob.data.update(); bpy.context.view_layer.update()
D = old - heights(ob); W = (~np.isnan(D)).astype(float); D = np.nan_to_num(D)
k = np.exp(-.5 * (np.arange(-15, 16) / 3.6) ** 2)   # Weichzeichner ~0,11: nur die große Form, keine Steine
def blur(a): return np.apply_along_axis(lambda v: np.convolve(v, k, "same"), 1, np.apply_along_axis(lambda v: np.convolve(v, k, "same"), 0, a))
D = blur(D) / np.maximum(blur(W), 1e-6)
u = np.clip((c[:, :2] + 1) * G / 2 - .5, 0, G - 1.001); i = u.astype(int); f = u - i
c[:, 2] += (D[i[:, 0], i[:, 1]] * (1 - f[:, 0]) + D[i[:, 0] + 1, i[:, 1]] * f[:, 0]) * (1 - f[:, 1]) + (D[i[:, 0], i[:, 1] + 1] * (1 - f[:, 0]) + D[i[:, 0] + 1, i[:, 1] + 1] * f[:, 0]) * f[:, 1]
# Saum: der Modellrand darf nicht unter das Gelände (0,016) sinken
cov = solid(~np.isnan(old)); inn = cov.copy()
for _ in range(4): inn[1:-1, 1:-1] &= inn[2:, 1:-1] & inn[:-2, 1:-1] & inn[1:-1, 2:] & inn[1:-1, :-2]; inn[[0, -1]] = False; inn[:, [0, -1]] = False
rand = ~inn[i[:, 0], i[:, 1]]; c[rand, 2] = np.maximum(c[rand, 2], .022)
ob.data.vertices.foreach_set("co", c.ravel()); ob.data.update(); bpy.context.view_layer.update()
E = old - heights(ob); print("BIEGEN bis", round(float(np.abs(D).max()), 3), "Rest im Mittel", round(float(np.nanmean(np.abs(E))), 3))
fine = ob.copy(); fine.data = ob.data.copy(); bpy.context.collection.objects.link(fine); fine.hide_set(True)
bd.decimate(ob, 150000)
fine.hide_set(False)
def grade(p): return p ** 1.55 * 1.02   # fast weißer Kalkstein -> grauer Stein, Kontrast bleibt
bd.bake(fine, ob, 4096, .005, "quarry_normal")
bd.colour(ob, grade, "quarry_color")
# Unterlage: geschlossene Felsfläche knapp unter dem Modell. Das Modell hat Löcher (neben den Treppen, am Rand);
# dort wird die Höhe aus der Umgebung gemittelt, so sieht man Schutt statt Gelände.
bpy.context.view_layer.update()
mw = ob.matrix_world
me = ob.data
me.calc_loop_triangles()
co = [mw @ v.co for v in me.vertices]
tri = [t.vertices[:] for t in me.loop_triangles]
bvh = BVHTree.FromPolygons(co, tri)
N, R = 136, 1.0
st = 2 * R / (N - 1)
Z = np.full((N, N), np.nan)
for i in range(N):
    for j in range(N):
        hit, n, _, _ = bvh.ray_cast(Vector((-R + i * st, -R + j * st, 1)), Vector((0, 0, -1)))
        if hit is not None and n.z > 0:
            Z[i, j] = hit.z
hole = np.isnan(Z)
outer = np.zeros((N, N), bool)   # außerhalb des Umrisses: knapp unter Geländehöhe
stack = [(i, j) for i in range(N) for j in range(N) if hole[i, j] and (i in (0, N - 1) or j in (0, N - 1))]
for c in stack:
    outer[c] = True
while stack:
    i, j = stack.pop()
    for a, b in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
        if 0 <= a < N and 0 <= b < N and hole[a, b] and not outer[a, b]:
            outer[a, b] = True
            stack.append((a, b))
inner = hole & ~outer
F = np.where(outer, 0.026, Z)
F[inner] = np.nanmean(Z)
for _ in range(600):
    P = np.pad(F, 1, mode='edge')
    F[inner] = ((P[2:, 1:-1] + P[:-2, 1:-1] + P[1:-1, 2:] + P[1:-1, :-2]) / 4)[inner]
P = np.pad(F, 1, mode='edge')
low = np.min([P[1 + a:N + 1 + a, 1 + b:N + 1 + b] for a in (-1, 0, 1) for b in (-1, 0, 1)], axis=0)
rng = np.random.default_rng(7)
F = np.where(inner, F - 0.002 + rng.uniform(-0.006, 0.006, (N, N)), np.where(outer, F, low - 0.004))
# Böschung: vom Modellrand sanft bis unter die Geländehöhe
F[outer] = 0.008
for _ in range(8):
    P = np.pad(np.minimum(F, 0.05), 1, mode='edge')
    near = np.max([P[2:, 1:-1], P[:-2, 1:-1], P[1:-1, 2:], P[1:-1, :-2]], axis=0)
    F[outer] = np.maximum(F, near - 0.008)[outer]
print("HOLE CELLS", int(inner.sum()))
mat = bd.tile_material(ob, .02, .67, .16, "quarry_fill")   # freies Stück Boden
vs = [(-R + i * st, -R + j * st, F[i, j]) for i in range(N) for j in range(N)]
fs = [(i * N + j, (i + 1) * N + j, (i + 1) * N + j + 1, i * N + j + 1) for i in range(N - 1) for j in range(N - 1)]
um = bpy.data.meshes.new("fill")
um.from_pydata(vs, [], fs)
um.materials.append(mat)
for p in um.polygons: p.use_smooth = True
bd.box_uv(um, .16, me.uv_layers.active.name)
uo = bpy.data.objects.new("fill", um)
bpy.context.scene.collection.objects.link(uo)
bpy.ops.object.select_all(action='DESELECT')
uo.select_set(True)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
bd.export(ob, OUT)
# QUARRY_MASK für world.gd: o = Rand (Gelände bleibt eben), + = zweiter Ring, # = tief abgesenkt, Ziffer = Felder außerhalb
t = BVHTree.FromObject(ob, bpy.context.evaluated_depsgraph_get()); fill = len(ob.data.materials) - 1
V = np.zeros((40, 40), bool)
for r in range(40):
    for q in range(40):
        h = [t.ray_cast(Vector(((q - 20 + a) / 16, -(r - 20 + b) / 16, 1)), Vector((0, 0, -1))) for a in (.1, .5, .9) for b in (.1, .5, .9)]
        V[r, q] = sum(x[0] is not None and (ob.data.polygons[x[2]].material_index != fill or x[0].z < -.02) for x in h) >= 7
V = solid(V)
ins, aus = np.argwhere(V), np.argwhere(~V)
for r in range(40):
    z = ""
    for q in range(40):
        d = np.sqrt((((aus if V[r, q] else ins) - (r, q)) ** 2).sum(1).min())
        z += ("o" if d < 2 else "+" if d < 3 else "#") if V[r, q] else (str(round(d)) if d < 6.5 else ".")
    print('MASKE\t"' + z + '",')
