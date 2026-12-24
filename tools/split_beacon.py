"""Signalturm: Feuerkorb vom Mauerwerk trennen (Turm wächst beim Ausbau, der Korb wandert mit).
blender -b --factory-startup --python tools/split_beacon.py -- TURM.glb ZIEL.glb"""
import bpy, sys, os
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a[0], merge_vertices=True)
o = next(x for x in bpy.data.objects if x.type == "MESH"); bpy.context.view_layer.objects.active = o; o.select_set(True)
H = o.dimensions.z; print("H", H)
me = o.data; me.materials[0].use_backface_culling = False
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="DESELECT"); bpy.ops.object.mode_set(mode="OBJECT")
KANTE = .893 * H   # unterhalb: Zinnen und Turmplatte
for p in me.polygons:
    p.select = p.center.z > KANTE
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.separate(type="SELECTED"); bpy.ops.object.mode_set(mode="OBJECT")
korb = next(x for x in bpy.context.selected_objects if x != o); o.name = "Turm"; korb.name = "Korb"
u = min(v.co.z for v in korb.data.vertices)
for v in korb.data.vertices: v.co.z -= u
for x in (o, korb):
    vs = x.data.vertices; print(x.name, len(x.data.polygons), "z", round(min(v.co.z for v in vs), 2), round(max(v.co.z for v in vs), 2), "r", round(max((v.co.x ** 2 + v.co.y ** 2) ** .5 for v in vs), 2))
print("KORB_FUSS", round(u, 3))
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.abspath(a[1]), export_format="GLB", use_selection=True, export_image_format="AUTO", export_yup=True)
