# Fertige Spielmodelle (assets/models/<name>.glb) auf weniger Dreiecke bringen, Knochen und Animationen bleiben.
# Aufruf: blender --background --factory-startup --python tools/decimate_models.py -- orc=7000 troll=9000 ...
# Die Zahl ist das Ziel an Dreiecken für das ganze Modell. Gedacht gegen Ruckeln, wenn viele Gegner nah sind.
import bpy, sys

MODEL_DIR = "C:/Users/marti/Documents/blockdevense/assets/models/"
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


for arg in ARGS:
    name, target = arg.split("=")
    target = int(target)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Nähte zusammenfügen, sonst reißt das Modell beim Verkleinern an den Texturnähten auf (helle Löcher im Fell)
    bpy.ops.import_scene.gltf(filepath=MODEL_DIR + name + ".glb", merge_vertices=True)
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    total = sum(tris(o) for o in meshes)
    ratio = min(1.0, target / max(1, total))
    for ob in meshes:
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.view_layer.objects:
            o.select_set(o == ob)
        m = ob.modifiers.new("Dec", 'DECIMATE')
        m.ratio = ratio
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_move_to_index(modifier="Dec", index=0)   # vor dem Skelett anwenden (Ruhehaltung)
        bpy.ops.object.modifier_apply(modifier="Dec")
    after = sum(tris(o) for o in meshes)
    for o in bpy.context.view_layer.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=MODEL_DIR + name + ".glb", export_format='GLB', use_selection=True,
                              export_animation_mode='ACTIONS', export_apply=False, export_yup=True,
                              export_image_format='AUTO', use_active_scene=True)
    print("DECIMATE", name, total, "->", after)
print("DECIMATE DONE")
