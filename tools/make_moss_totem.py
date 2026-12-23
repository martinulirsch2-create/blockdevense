"""Moospolster für das Steintotem: liest das verkleinerte Meshy-Modell (make_prop.py, 6 m hoch) und setzt echte Polster auf Kopf, Fußstufen und Knäufe.
Aufruf: blender -b --factory-startup --python tools/make_moss_totem.py -- moss_roh.glb assets/models/moss_totem.glb"""
import bpy, bmesh, sys, math, random, numpy as np
from mathutils import Vector, Matrix, noise
a, b = sys.argv[sys.argv.index("--") + 1:]; random.seed(4)
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a)
o = next(x for x in bpy.data.objects if x.type == "MESH"); me = o.data; me.transform(o.matrix_world); o.parent = None; o.matrix_world.identity(); o.name = me.name = "Totem"
F = [(p.center.copy(), p.normal.copy(), p.area) for p in me.polygons if p.normal.z > .55 or (p.center.z < 1.2 and p.normal.z > -.1)]
bm = bmesh.new(); ort = []
def polster(c, n, r):
    if any((c - q).length < (r + s) * .42 for q, s in ort): return
    ort.append((c, r)); t = bmesh.new(); bmesh.ops.create_icosphere(t, subdivisions=3, radius=1.0)
    M = Matrix.Translation(c - n * r * .1) @ n.to_track_quat("Z", "Y").to_matrix().to_4x4() @ Matrix.Diagonal((r * random.uniform(.85, 1.3), r * random.uniform(.85, 1.2), r * random.uniform(.38, .55), 1))
    k = random.uniform(0, 50)
    for v in t.verts:
        q = v.co.copy(); v.co = M @ (q * (1 + .26 * noise.noise(q * 1.9 + Vector((k, 0, 0))) + .12 * noise.noise(q * 6 + Vector((0, k, 0)))))
    m = bpy.data.meshes.new("t"); t.to_mesh(m); t.free(); bm.from_mesh(m); bpy.data.meshes.remove(m)
W = [f[2] * (4.0 if f[0].z > 5.7 and f[1].z > .7 else 2.6 if f[0].z < 1.0 and f[1].z > .55 else .22 if f[0].z < 1.0 else 1.6) for f in F]
for c, n, _ in random.choices(F, W, k=420):
    oben = c.z > 5.7; polster(c, n.lerp(Vector((0, 0, 1)), .3).normalized(), random.uniform(.10, .27) if oben or c.z < 1.0 else random.uniform(.05, .11))
m = bpy.data.meshes.new("Moos"); bm.to_mesh(m); bm.free(); mo = bpy.data.objects.new("Moos", m); bpy.context.collection.objects.link(mo)
for p in m.polygons: p.use_smooth = True
m.materials.append(bpy.data.materials.new("Moos"))
bpy.ops.object.select_all(action="DESELECT"); mo.select_set(True); bpy.context.view_layer.objects.active = mo
d = mo.modifiers.new("D", "DECIMATE"); d.ratio = min(1, 16000 / len(m.polygons)); bpy.ops.object.modifier_apply(modifier="D")
o.select_set(True); bpy.ops.export_scene.gltf(filepath=b, export_format="GLB", use_selection=True, export_image_format="AUTO", export_yup=True)
print("FERTIG", len(ort), "Polster", len(mo.data.polygons), len(me.polygons))
