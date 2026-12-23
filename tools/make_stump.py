"""Baumstumpf aus dem alten Modell elder.glb herauslösen (Sitz des fremden Königs).
blender -b --factory-startup --python tools/make_stump.py -- elder.glb ZIEL.glb"""
import bpy, bmesh, sys
q, ziel = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=q)
o = next(o for o in bpy.data.objects if o.type == "MESH"); mw = o.matrix_world.copy(); o.modifiers.clear(); o.parent = None; o.vertex_groups.clear(); o.data.transform(mw); o.matrix_world.identity()
for x in list(bpy.data.objects):
    if x != o: bpy.data.objects.remove(x)
bm = bmesh.new(); bm.from_mesh(o.data)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if any(v.co.z > .42 or abs(v.co.x) > .45 or v.co.y > .6 or v.co.y < -.1 for v in f.verts)], context="FACES"); 
# Schnittfläche: Deckel aus hellem Holz
import math
from mathutils import Vector
m = bpy.data.materials.new("Schnitt"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (.23, .145, .075, 1); b.inputs["Roughness"].default_value = .95; o.data.materials.append(m)
rand = [v.co for v in bm.verts if v.co.z > .36]; c = sum(rand, Vector()) / len(rand); r = [max([(p - c).xy.length for p in rand if abs(((math.atan2(p.y - c.y, p.x - c.x) - w * math.tau / 20 + math.pi) % math.tau) - math.pi) < .25] or [.2]) for w in range(20)]
ring = [bm.verts.new((c.x + math.cos(w * math.tau / 20) * r[w] * .97, c.y + math.sin(w * math.tau / 20) * r[w] * .97, .4)) for w in range(20)]; f = bm.faces.new(ring); f.material_index = len(o.data.materials) - 1
# Mitte unter den König: Ursprung in die Stumpfmitte, Sitz etwas nach vorn
bmesh.ops.translate(bm, verts=bm.verts, vec=(-c.x, -c.y - .05, 0))
bm.to_mesh(o.data); bm.free()
import numpy as np
p = np.array([v.co[:] for v in o.data.vertices]); print("STUMPF", len(o.data.polygons), p.min(0).round(2), p.max(0).round(2))
for i in bpy.data.images:
    if i.size[0] > 512: i.scale(512, 512)
bpy.ops.object.select_all(action="SELECT"); bpy.ops.export_scene.gltf(filepath=ziel, export_format="GLB", export_image_format="JPEG", export_animations=False, export_yup=True)
