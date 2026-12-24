"""Große Höhle nacharbeiten: scharfe Keile, die von Decke und Wand in den Gang ragen, rundschleifen; Schmuck (C_ Decke, W_ Wand) rückt an den neuen Fels.
Boden, Wege und alle übrigen Punkte bleiben unverändert.
blender -b --factory-startup --python tools/smooth_bigcave.py -- <bigcave.glb> <ziel.glb>"""
import bpy, bmesh, math, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
A = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=A[0])
o = next(x for x in bpy.data.objects if x.type == 'MESH'); M = o.matrix_world.copy()
bm = bmesh.new(); bm.from_mesh(o.data); bm.normal_update()
old = BVHTree.FromBMesh(bm)
sharp = lambda e: e.is_manifold and e.calc_face_angle(0) > math.radians(62)
count = lambda: sum(e.is_manifold and e.calc_face_angle(0) > math.radians(100) for e in bm.edges)
vor = count(); up = {v: v.normal.z for v in bm.verts}
# Kern: Ecken an scharfen Kanten (nicht der Boden), zwei Ringe weicher Übergang
k = {}
for e in bm.edges:
    if sharp(e):
        for v in e.verts:
            if v.normal.z < .55: k[v] = 1.0
for w in (.75, .5, .25):
    for v in list(k):
        for e in v.link_edges:
            b = e.other_vert(v)
            if b not in k and up[b] < .55: k[b] = w
for _ in range(14):
    neu = {}
    for v, w in k.items():
        n = [e.other_vert(v).co for e in v.link_edges]
        neu[v] = v.co.lerp(sum(n, Vector()) / len(n), .6 * w)
    for v, c in neu.items(): v.co = c
bm.normal_update()
print('SMOOTH scharf', vor, '->', count(), 'bewegt', len(k), 'weiteste', round(max((old.find_nearest(v.co)[3] for v in k), default=0), 2))
bm.to_mesh(o.data); T = BVHTree.FromBMesh(bm); I = M.inverted(); n = 0
for x in bpy.data.objects:
    if x.name[:2] not in ('C_', 'W_'): continue
    p = I @ x.matrix_world.translation; h = T.find_nearest(p)
    if x.name[0] == 'C':   # Decke: senkrecht suchen, sonst hinge der Zapfen schief
        r = T.ray_cast(p - Vector((0, 0, 1.2)), Vector((0, 0, 1)))
        if r[0] and (r[0] - p).length < 2.5: h = r
    if h[0] and (h[0] - p).length > .03: x.location += M.to_3x3() @ (h[0] - p) if not x.parent else Vector(); n += 1
print('SMOOTH Schmuck gerückt', n)
bpy.ops.object.select_all(action='SELECT')
col = o.data.color_attributes[0].name; print('SMOOTH Farbe', col, len(o.data.color_attributes))
bpy.ops.export_scene.gltf(filepath=A[1], export_format='GLB', export_materials='NONE', export_vertex_color='NAME', export_vertex_color_name=col)
