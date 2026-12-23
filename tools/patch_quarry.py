"""Nach make_quarry.py: Der Saum hebt dort tiefe Punkte auf 0,022 an; am Südrand entstanden so zerrissene Leisten mit
gestreckten Wänden und Löchern. Dieses Stück fliegt raus, dafür kommt eine flache Rampe aus Schotter hinein.
Aufruf: blender -b --factory-startup --python tools/patch_quarry.py -- alt.glb neu.glb"""
import bpy, bmesh, sys, os, math, numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake_down as bd
from mathutils import Vector
from mathutils.bvhtree import BVHTree
SRC, OUT = sys.argv[sys.argv.index("--") + 1:]
ob = bd.load(SRC); me = ob.data
bm = bmesh.new(); bm.from_mesh(me)
inn = lambda c: -.44 < c.x < .4 and -1.0 < c.y < -.66
flat = lambda v: abs(v.co.z - .022) < .0004
bad = [f for f in bm.faces if inn(f.calc_center_median()) and (any(flat(v) for v in f.verts) or f.material_index == 1 and f.calc_center_median().y > -.95)]
bmesh.ops.delete(bm, geom=bad, context='FACES')
# lose Splitter, die jetzt in der Luft hängen
seen = set()
for f in list(bm.faces):
    if f in seen: continue
    st, grp = [f], []; seen.add(f)
    while st:
        g = st.pop(); grp.append(g)
        for e in g.edges:
            for h in e.link_faces:
                if h not in seen: seen.add(h); st.append(h)
    if len(grp) < 400 and all(inn(g.calc_center_median()) for g in grp): bmesh.ops.delete(bm, geom=grp, context='FACES')
bm.to_mesh(me); bm.free(); me.update(); bpy.context.view_layer.update()
t = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [p.vertices[:] for p in me.polygons])
rng = np.random.default_rng(3)
xs = np.linspace(-.5, .46, 97); ys = np.linspace(-.99, -.6, 40)
def floor(x):   # Boden dort, wo die Rampe endet (ohne Steine: das untere Drittel)
    h = [t.ray_cast(Vector((x + a, -.63 + b, .5)), Vector((0, 0, -1)))[0] for a in (-.05, -.02, 0, .02, .05) for b in (-.02, 0, .02)]
    h = sorted(q.z for q in h if q is not None); return h[len(h) // 3] if h else -.02
fl = np.array([min(floor(x), .0) for x in xs]); fl = np.convolve(np.pad(fl, 9, mode='edge'), np.ones(19) / 19, 'valid')
vs = []
for i, x in enumerate(xs):
    for y in ys:
        k = min(max((y + .815) / .165, 0), 1); k = k * k * (3 - 2 * k)
        heap = sum(h * math.exp(-((x - cx) ** 2 + (y - cy) ** 2) / r ** 2) for cx, cy, r, h in [(.44, -.80, .06, .075), (-.41, -.89, .05, .055)])   # Erdhaufen vor den Löchern an den Felsenden
        vs.append((x, y, heap + .013 * (1 - k) + (fl[i] + .002) * k - .012 * max(0, (y + .64) / .04) + rng.uniform(-.0012, .0012)))
n = len(ys)
um = bpy.data.meshes.new("ramp")
um.from_pydata(vs, [], [(i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1) for i in range(len(xs) - 1) for j in range(n - 1)])
um.materials.append(me.materials[1])
for p in um.polygons: p.use_smooth = True
bd.box_uv(um, .16, me.uv_layers.active.name)
uo = bpy.data.objects.new("ramp", um); bpy.context.scene.collection.objects.link(uo)
bpy.ops.object.select_all(action='DESELECT'); uo.select_set(True); ob.select_set(True); bpy.context.view_layer.objects.active = ob
bpy.ops.object.join(); bd.export(ob, OUT); print("INFO weg", len(bad), "Boden", fl.min(), fl.max())
