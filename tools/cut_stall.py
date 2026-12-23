"""Marktstand: hinter dem Tresen einen Stehplatz für den Händler freischneiden (die Tischplatte ging bis zur Rückwand durch).
blender -b --factory-startup --python tools/cut_stall.py -- STAND.glb ZIEL.glb"""
import bpy, bmesh, sys
from mathutils import Vector
q, ziel = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=q)
o = next(o for o in bpy.data.objects if o.type == "MESH"); mw = o.matrix_world.copy()
lo, hi = Vector((-1.09, .02, .045)), Vector((1.09, .80, 1.27))   # Kasten in Blender-Achsen (hinten = +Y): Tresenkante bis Rückwand, Boden bis unters Regal
bm = bmesh.new(); bm.from_mesh(o.data); bm.transform(mw)
for k in range(3):
    for w in (lo[k], hi[k]):
        n = Vector((0, 0, 0)); n[k] = 1; c = Vector((0, 0, 0)); c[k] = w
        g = [f for f in bm.faces if all(max(v.co[j] for v in f.verts) > lo[j] - .01 and min(v.co[j] for v in f.verts) < hi[j] + .01 for j in range(3))]
        bmesh.ops.bisect_plane(bm, geom=g + list({e for f in g for e in f.edges}) + list({v for f in g for v in f.verts}), plane_co=c, plane_no=n, dist=1e-5)
weg = [f for f in bm.faces if all(lo[j] < f.calc_center_median()[j] < hi[j] for j in range(3))]; print("WEG", len(weg), "von", len(bm.faces))
bmesh.ops.delete(bm, geom=weg, context="FACES")
# offene Kante der Platte schließen: schmale Leiste, Farbe von der Platte
uv = bm.loops.layers.uv.active; nah = min((f for f in bm.faces if f.normal.z > .9), key=lambda f: (f.calc_center_median() - Vector((0, -.1, .88))).length); farbe = nah.loops[0][uv].uv.copy()
v = [bm.verts.new(p) for p in ((-1.09, .02, .80), (1.09, .02, .80), (1.09, .02, .882), (-1.09, .02, .882))]; f = bm.faces.new(v[::-1]); f.material_index = nah.material_index
for l in f.loops: l[uv].uv = farbe
bm.transform(mw.inverted()); bm.to_mesh(o.data); bm.free()
bpy.ops.object.select_all(action="SELECT"); bpy.ops.export_scene.gltf(filepath=ziel, export_format="GLB", export_image_format="AUTO", export_yup=True); print("FERTIG", [o.name for o in bpy.data.objects], [i.name for i in bpy.data.images])
