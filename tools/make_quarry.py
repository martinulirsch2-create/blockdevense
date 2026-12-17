# Steinmine.glb (Steinbruch, 362 000 Dreiecke) spieltauglich: ~40 000 Dreiecke, Texturen 1024 px -> assets/models/quarry.glb
# Aufruf: blender -b --factory-startup -P tools/make_quarry.py
import bpy
MD = "C:/Users/marti/Documents/blockdevense/assets/models/"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=MD + "Steinmine.glb", merge_vertices=True)
for ob in [o for o in bpy.context.scene.objects if o.type == 'MESH']:
    bpy.context.view_layer.objects.active = ob
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    m = ob.modifiers.new("Dec", 'DECIMATE')
    m.ratio = min(1.0, 40000 / tris)
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="Dec")
    print("TRIS", tris, "->", sum(len(p.vertices) - 2 for p in ob.data.polygons))
for img in bpy.data.images:
    w, h = img.size
    if max(w, h) > 1024:
        img.scale(1024, 1024)
        img.pack()
for o in bpy.context.view_layer.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=MD + "quarry.glb", export_format='GLB', use_selection=True, export_yup=True, export_image_format='AUTO')
print("DONE")
