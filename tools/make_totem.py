"""Totem in der Dorfmitte: Meshy-Rohmodell verkleinern (Meshy-Auftrag 01a29f2e-5682-7221-80d4-6fd39f9629b3, text-to-3d).
blender -b --factory-startup --python tools/make_totem.py -- ROH.glb assets/models/totem.glb"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bake_down as bd
RAW, OUT = sys.argv[sys.argv.index("--") + 1:]
fine = bd.load(RAW)
import bmesh   # Füße weg (das Totem steckt in einem Holzstoß, scripts/pyre.gd), Unterkante auf 0
CUT = -.37
bm = bmesh.new(); bm.from_mesh(fine.data)
bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, CUT), plane_no=(0, 0, 1), clear_inner=True)
bm.to_mesh(fine.data); bm.free()
import mathutils; fine.data.transform(mathutils.Matrix.Translation((0, 0, -CUT)))
ob = fine.copy(); ob.data = fine.data.copy(); bpy.context.collection.objects.link(ob)
bd.decimate(ob, 26000)
bd.bake(fine, ob, 2048, max(ob.dimensions) * .01, "totem_normal")
n = bd.source(bd.bsdf(ob.data.materials[0]).inputs["Base Color"]); im = n.image
im.scale(2048, 2048); n.image = bd.jpg(im, "totem_color", 88)
b = bd.bsdf(ob.data.materials[0])
for k, v in (("Metallic", 0.0), ("Roughness", .85), ("Emission Strength", 0.0)):
    for l in list(b.inputs[k].links): ob.data.materials[0].node_tree.links.remove(l)
    b.inputs[k].default_value = v
for l in list(b.inputs["Emission Color"].links): ob.data.materials[0].node_tree.links.remove(l)
print("MASS", [round(x, 3) for x in ob.dimensions], [round(min(v.co[k] for v in ob.data.vertices), 3) for k in range(3)])
bd.export(ob, OUT)
