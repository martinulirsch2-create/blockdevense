"""Holzeimer (items/bucket.glb) aus dem Meshy-Rohmodell: Henkel oben im Ursprung, 0,44 m hoch, 7000 Dreiecke, feine Formen in der Normalkarte.
Aufruf: blender -b --factory-startup --python tools/make_bucket.py -- ROH.glb assets/models/items/bucket.glb"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy as np, bake_down as bd
SRC, OUT = sys.argv[sys.argv.index("--") + 1:]
ob = bd.load(SRC); v = np.array([q.co for q in ob.data.vertices]); lo, hi = v.min(0), v.max(0)
v = (v - [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, hi[2]]) * .44 / (hi[2] - lo[2]); v[:, 2] += .012
ob.data.vertices.foreach_set("co", v.astype(np.float32).ravel()); ob.data.update()
for z in np.arange(-.42, .02, .04):
    s = v[(v[:, 2] > z) & (v[:, 2] < z + .04)]; print("MASS %.2f" % z, s.min(0).round(3), s.max(0).round(3))
fine = ob.copy(); fine.data = ob.data.copy(); bpy.context.collection.objects.link(fine)
bd.decimate(ob, 7000); bpy.ops.object.shade_smooth(); ob.name = ob.data.name = "Eimer"
bd.bake(fine, ob, 1024, .004, "n"); bd.colour(ob, lambda p: p * .8, "f")
n = bd.source(bd.bsdf(ob.data.materials[0]).inputs["Base Color"]); n.image.scale(1024, 1024); n.image = bd.jpg(n.image, "farbe", 88)
bd.export(ob, OUT)
