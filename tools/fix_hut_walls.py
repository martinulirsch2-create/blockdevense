"""Hütte: verschmierte, aufgemalte Schrägbalken neben Fenstern und Tür entfernen. Die Wandflächen dort bekommen die sauberen Bretter der Rückwand.
blender -b --factory-startup --python tools/fix_hut_walls.py -- <hut.glb> <ziel.glb> [hell]"""
import bpy, bmesh, sys, numpy as np
from mathutils import Vector
A = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=A[0], merge_vertices=False)
o = next(o for o in bpy.data.objects if o.type == 'MESH'); bpy.context.view_layer.objects.active = o
bm = bmesh.new(); bm.from_mesh(o.data); uv = bm.loops.layers.uv.active
TOP, SHIFT = 1.24, 1.035       # darüber wiederholen sich die Bretter von weiter unten
# Vorbild: Bretterfläche der Rückwand (y = +0,78). Größte zusammenhängende UV-Lage als Ebene bestimmen
P, U = [], []
for f in bm.faces:
    c = f.calc_center_median()
    if f.normal.y > .9 and .76 < c.y < .785 and abs(c.x) < .6 and .16 < c.z < TOP:
        for l in f.loops: P.append((l.vert.co.x, l.vert.co.z, 1)); U.append(l[uv].uv[:])
P, U = np.array(P), np.array(U); best = None; rng = np.random.default_rng(1)
for _ in range(400):   # RANSAC: Inseln mit anderer Lage stören nicht
    k = rng.choice(len(P), 3, replace=False)
    if abs(np.linalg.det(P[k])) < .02: continue
    m = np.linalg.solve(P[k], U[k]); ok = np.abs(P @ m - U).max(1) < .004
    if best is None or ok.sum() > best.sum(): best = ok
m = np.linalg.lstsq(P[best], U[best], rcond=None)[0]
print('FIX Vorbild', best.sum(), 'von', len(P), 'x', P[best][:, 0].min().round(2), P[best][:, 0].max().round(2), 'z', P[best][:, 1].min().round(2), P[best][:, 1].max().round(2), m.round(3).tolist())
def cut(sel, co, no):
    g = list({x for f in sel for x in (f, *f.edges, *f.verts)}); bmesh.ops.bisect_plane(bm, geom=g, plane_co=co, plane_no=no, dist=1e-5)
def wall(ax, s, lo, hi, test):
    return [f for f in bm.faces if f.normal[ax] * s > .9 and lo < f.calc_center_median()[ax] * s < hi and test(f.calc_center_median())]
n = 0
for ax, s, lo, hi, w0, w1, z0, z1 in ((0, 1, .733, .761, 0, .67, .14, 1.9), (0, -1, .733, .761, 0, .67, .14, 1.9), (1, -1, .765, .786, .365, .65, .14, 1.375), (1, -1, .765, .786, 0, .65, 1.375, 1.9)):
    q = 1 - ax; near = lambda c: abs(c[q]) < w1 + .1 and c.z < z1 + .1
    for z in (z0, TOP, z1): cut(wall(ax, s, lo, hi, near), Vector((0, 0, z)), Vector((0, 0, 1)))
    if w0:
        e = Vector((0, 0, 0)); e[q] = 1
        for x in (-w1, -w0, w0, w1): cut(wall(ax, s, lo, hi, near), e * x, e)
    for f in wall(ax, s, lo, hi, lambda c: w0 < abs(c[q]) < w1 and z0 < c.z < z1):
        up = f.calc_center_median().z > TOP
        for l in f.loops:
            h = l.vert.co[q] * s * (.9 if ax == 0 else -.9); z = l.vert.co.z - (SHIFT if up else 0)
            l[uv].uv = Vector((np.array([h, max(z, .15), 1]) @ m).tolist())
        n += 1
print('FIX Flächen', n); bm.to_mesh(o.data)
if 'hell' in A:   # dunkles Holz aufhellen und wärmer (nur einmal anwenden)
    b = next(n for n in o.data.materials[0].node_tree.nodes if n.type == 'BSDF_PRINCIPLED'); im = b.inputs['Base Color'].links[0].from_node.image
    c = np.empty(len(im.pixels), np.float32); im.pixels.foreach_get(c); c = c.reshape(-1, 4); l = c[:, :3].mean(1, keepdims=True); k = np.clip((.55 - l) / .35, 0, 1)
    c[:, :3] = np.clip(c[:, :3] * (1 + k * np.array([.62, .5, .36], np.float32)), 0, 1); im.pixels.foreach_set(c.ravel()); im.update(); im.pack(); print('FIX heller', im.name, l.mean())
bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath=A[1], export_format='GLB', export_image_format='AUTO')
