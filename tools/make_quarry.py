# Steinmine.glb (Steinbruch, 362 000 Dreiecke) spieltauglich: ~150 000 Dreiecke, Texturen 2048 px -> assets/models/quarry.glb
# Die grau-grünen Büsche am Rand fliegen raus (grünliche Flächen laut Farbtextur).
# Aufruf: blender -b --factory-startup -P tools/make_quarry.py
import bpy, bmesh, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform
MD = "C:/Users/marti/Documents/blockdevense/assets/models/"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=MD + "Steinmine.glb", merge_vertices=True)
for ob in [o for o in bpy.context.scene.objects if o.type == 'MESH']:
    img = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == 'TEX_IMAGE' and n.outputs[0].links and n.outputs[0].links[0].to_socket.name == 'Base Color')
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uv = bm.loops.layers.uv.active
    olive = set()
    dark = set()   # dunkle Flächen: Schattenseiten der Büsche
    for f in bm.faces:
        u = sum(l[uv].uv.x for l in f.loops) / len(f.loops)
        v = sum(l[uv].uv.y for l in f.loops) / len(f.loops)
        c = px[min(h - 1, max(0, int(v % 1.0 * h))), min(w - 1, max(0, int(u % 1.0 * w)))]
        if c[1] - c[0] > -0.02 and c[1] - c[2] > 0.05:   # oliv = Busch
            olive.add(f)
        if c[:3].mean() < 0.4 or (c[1] - c[0] > -0.035 and c[:3].mean() < 0.46):
            dark.add(f)
    # nur größere zusammenhängende Inseln: vereinzelte oliv getönte Flächen im Stein bleiben
    kill, seen = [], set()
    for f0 in olive:
        if f0 in seen:
            continue
        comp, stack = [], [f0]
        seen.add(f0)
        while stack:
            f = stack.pop()
            comp.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in olive and g not in seen:
                        seen.add(g)
                        stack.append(g)
        if len(comp) >= 25:
            kill += comp
    ks = set(kill)
    for ring in range(10):   # Busch-Ränder: dunkle Nachbarflächen mitnehmen
        grow = set()
        for f in ks:
            for e in f.edges:
                for g in e.link_faces:
                    if g not in ks and (g in dark or g.normal.z < 0.0):   # auch Unterseiten
                        grow.add(g)
        ks |= grow
    kill = list(ks)
    print("BUSH FACES", len(kill), "of", len(bm.faces))
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    # lose Buschfetzen: kleine, dunkle Einzelteile weg
    def mean_col(f):
        u = sum(l[uv].uv.x for l in f.loops) / len(f.loops)
        v = sum(l[uv].uv.y for l in f.loops) / len(f.loops)
        return px[int(v % 1.0 * h) % h, int(u % 1.0 * w) % w][:3]
    seen, scraps = set(), []
    for f0 in bm.faces:
        if f0 in seen:
            continue
        comp, stack = [], [f0]
        seen.add(f0)
        while stack:
            f = stack.pop()
            comp.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        stack.append(g)
        if len(comp) < 5000 and (len(comp) < 30 or np.mean([mean_col(f) for f in comp]) < 0.36):
            scraps += comp
    print("SCRAPS", len(scraps))
    bmesh.ops.delete(bm, geom=scraps, context='FACES')
    bm.to_mesh(ob.data)
    bm.free()
    bpy.context.view_layer.objects.active = ob
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    m = ob.modifiers.new("Dec", 'DECIMATE')
    m.ratio = min(1.0, 150000 / tris)
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="Dec")
    print("TRIS", tris, "->", sum(len(p.vertices) - 2 for p in ob.data.polygons))
# Unterlage: geschlossene Felsfläche knapp unter dem Modell. Das Modell hat Löcher (neben den Treppen, am Rand);
# dort wird die Höhe aus der Umgebung gemittelt, so sieht man Schutt statt Gelände.
ob = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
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
# Bodentextur fürs Füllen: freies Stück Boden aus dem Modell abgetastet, gespiegelt kachelbar
K, TS, TC = 256, 0.16, (0.02, 0.67)
src = next(n.image for n in me.materials[0].node_tree.nodes if n.type == 'TEX_IMAGE' and n.outputs[0].links and n.outputs[0].links[0].to_socket.name == 'Base Color')
sw, sh = src.size
spx = np.array(src.pixels[:], dtype=np.float32).reshape(sh, sw, 4)
uvl = me.uv_layers.active.data
tile = np.ones((K, K, 4), np.float32)
for a in range(K):
    for b in range(K):
        hit, n, idx, _ = bvh.ray_cast(Vector((TC[0] + (b / K - 0.5) * TS, TC[1] + (a / K - 0.5) * TS, 1)), Vector((0, 0, -1)))
        t = me.loop_triangles[idx]
        q = barycentric_transform(hit, *[co[v] for v in t.vertices], *[Vector((*uvl[l].uv, 0)) for l in t.loops])
        tile[a, b, :3] = spx[int(q.y % 1 * sh) % sh, int(q.x % 1 * sw) % sw, :3]
tile[:, :, :3] = (tile[:, :, :3] * 0.5 + tile[:, :, :3].mean(2, keepdims=True) * 0.5) * 0.86   # grauer, wie der Fels daneben
tile = np.concatenate([tile, tile[:, ::-1]], 1)
tile = np.concatenate([tile, tile[::-1]], 0)
timg = bpy.data.images.new("quarry_fill", 2 * K, 2 * K)
timg.pixels = tile.ravel()
timg.pack()
mat = bpy.data.materials.new("QuarryFill")
mat.use_nodes = True
bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
bsdf.inputs["Roughness"].default_value = 1.0
tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
tn.image = timg
mat.node_tree.links.new(tn.outputs[0], bsdf.inputs["Base Color"])
vs = [(-R + i * st, -R + j * st, F[i, j]) for i in range(N) for j in range(N)]
fs = [(i * N + j, (i + 1) * N + j, (i + 1) * N + j + 1, i * N + j + 1) for i in range(N - 1) for j in range(N - 1)]
um = bpy.data.meshes.new("fill")
um.from_pydata(vs, [], fs)
um.materials.append(mat)
ul = um.uv_layers.new(name=me.uv_layers.active.name).data
for p in um.polygons:
    p.use_smooth = True
    ax = max(range(3), key=lambda k: abs(p.normal[k]))
    for l in p.loop_indices:
        v = um.vertices[um.loops[l].vertex_index].co
        c = [v[k] for k in range(3) if k != ax]
        ul[l].uv = (c[0] / (2 * TS), c[1] / (2 * TS))
uo = bpy.data.objects.new("fill", um)
bpy.context.scene.collection.objects.link(uo)
bpy.ops.object.select_all(action='DESELECT')
uo.select_set(True)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
for img in bpy.data.images:
    w, h = img.size
    if max(w, h) > 2048:
        img.scale(2048, 2048)
        img.pack()
for o in bpy.context.view_layer.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=MD + "quarry.glb", export_format='GLB', use_selection=True, export_yup=True, export_image_format='AUTO')
print("DONE")
