"""Schwarze Stachelbüsche aus dem Steinbruch-Netz glätten: ihre Flächen (dunkelgrün) werden zu einer Haut über dem Boden
gespannt (Rand bleibt fest, keine Löcher). Gibt die Mitten aus, dort pflanzt world.gd neue Büsche (QUARRY_SHRUBS).
Aufruf: blender -b --factory-startup --python tools/quarry_bushes.py -- alt.glb neu.glb   (nach patch_quarry.py)"""
import bpy, sys, os, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake_down as bd
SRC, OUT = sys.argv[sys.argv.index("--") + 1:]
ob = bd.load(SRC); me = ob.data
img = next(n.image for n in me.materials[0].node_tree.nodes if n.type == 'TEX_IMAGE' and any(l.to_socket.name == 'Base Color' for l in n.outputs[0].links))
w, h = img.size; px = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(px); px = px.reshape(h, w, 4)
nv, nf, nl = len(me.vertices), len(me.polygons), len(me.loops)
co = np.empty(nv * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
uv = np.empty(nl * 2); me.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2) % 1
lv = np.empty(nl, int); me.loops.foreach_get("vertex_index", lv)
tri = lv.reshape(-1, 3); mi = np.empty(nf, int); me.polygons.foreach_get("material_index", mi)
c = px[(uv[:, 1] * h).astype(int) % h, (uv[:, 0] * w).astype(int) % w, :3].reshape(-1, 3, 3).mean(1)
green = (mi == 0) & (c[:, 1] > c[:, 0] * 1.0) & (c[:, 2] < c[:, 1] * .8) & (co[tri].mean(1)[:, 2] > .02)
# gleiche Orte zusammenlegen (UV-Nähte trennen Punkte)
key = np.unique(np.round(co, 5), axis=0, return_inverse=True)[1].reshape(-1); n = key.max() + 1
P = np.zeros((n, 3)); P[key] = co; T = key[tri]
E = np.vstack([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]); E = np.vstack([E, E[:, ::-1]])
v = np.zeros(n, bool); v[T[green]] = True
def spread(a, k, need):
    for _ in range(k):
        cnt = np.bincount(E[:, 0], a[E[:, 1]], n) / np.maximum(np.bincount(E[:, 0], minlength=n), 1); a = a | (cnt >= need) if need < .9 else a & (cnt > .55)
    return a
v = spread(v, 1, .99)          # einzelne grüne Flecken im Fels fallen weg
v = spread(v, 5, .3)           # Zwischenräume und Spitzen gehören dazu
# Gruppen
lab = np.where(v, np.arange(n), n)
ev = E[v[E[:, 0]] & v[E[:, 1]]]
while True:
    new = lab.copy(); np.minimum.at(new, ev[:, 0], lab[ev[:, 1]])
    if (new == lab).all(): break
    lab = new
cent = []
for l in np.unique(lab[v]):
    m = lab == l
    if m.sum() < 60: v[m] = False; continue
    q = P[m]; cent.append([*(q[:, :2].min(0) + q[:, :2].max(0)) / 2, q[:, 2].min(), max(np.ptp(q[:, 0]), np.ptp(q[:, 1])), m.sum()])
print("INFO Punkte", v.sum(), "Gruppen", len(cent))
use = E[v[E[:, 0]]]; deg = np.maximum(np.bincount(use[:, 0], minlength=n), 1)[:, None]
Q = P.copy()
for _ in range(1500):
    s = np.stack([np.bincount(use[:, 0], Q[use[:, 1], k], n) for k in range(3)], 1) / deg
    Q[v] = s[v]
me.vertices.foreach_set("co", Q[key].reshape(-1)); me.update()
me.attributes.remove(me.attributes["custom_normal"]) if "custom_normal" in me.attributes else None
for p in me.polygons: p.use_smooth = True
for x, y, z, r, k in sorted(cent, key=lambda a: -a[4]): print("INFO [%.3f, %.3f, %.3f, %.3f]," % (x, z, -y, r), k)
bd.export(ob, OUT)
