"""Kopf der alten Totems (totem.glb) für das Tor der Endburg: nur die Form, das Material nimmt castle_model.gd aus totem.glb.
Aufruf: blender -b --factory-startup --python tools/make_citadel_skull.py -- assets/models/totem.glb assets/models/citadel_skull.glb"""
import bpy, bmesh, sys
from mathutils import Vector
a, b = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a)
o = next(x for x in bpy.data.objects if x.type == "MESH"); me = o.data; me.transform(o.matrix_world); o.parent = None; o.matrix_world.identity()
bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=Vector((0, 0, .80)), plane_no=Vector((0, 0, 1)), clear_inner=True)
bmesh.ops.translate(bm, vec=Vector((0, 0, -.80)), verts=bm.verts); bm.to_mesh(me); bm.free(); me.materials.clear(); o.name = me.name = "Schaedel"
bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.ops.export_scene.gltf(filepath=b, export_format="GLB", use_selection=True, export_yup=True); print("FERTIG", len(me.polygons))
