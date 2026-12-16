# Neue Baummodelle spieltauglich machen: weniger Dreiecke, Texturen höchstens TEX px, Ausgabe baum_<name>.glb.
# Aufruf: blender --background --factory-startup --python tools/make_game_trees.py -- Birke=birke=20000 Fichte=fichte=20000
import bpy, sys

MODEL_DIR = "C:/Users/marti/Documents/blockdevense/assets/models/"
TEX = 1024
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


for arg in ARGS:
    src, out, target = arg.split("=")
    target = int(target)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=MODEL_DIR + src + ".glb", merge_vertices=True)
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
        bpy.ops.object.modifier_apply(modifier="Dec")
    for img in bpy.data.images:
        w, h = img.size
        if max(w, h) > TEX:
            k = TEX / max(w, h)
            img.scale(max(1, int(w * k)), max(1, int(h * k)))
            img.pack()
    after = sum(tris(o) for o in meshes)
    for o in bpy.context.view_layer.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=MODEL_DIR + "baum_" + out + ".glb", export_format='GLB', use_selection=True,
                              export_apply=False, export_yup=True, export_image_format='AUTO', use_active_scene=True)
    print("TREE", src, total, "->", after)
print("TREE DONE")
