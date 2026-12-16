# Große Modelldateien (Rohmodelle und Werkzeuge) verkleinern: Texturen höchstens 1024 px (JPEG, außer mit
# Transparenz), Netze ohne Skelett auf höchstens MAX_TRIS Dreiecke. Animationen und Knochen bleiben.
# Aufruf: blender --background --factory-startup --python tools/shrink_sources.py -- <datei.glb> ...
# Vorher Originale sichern (liegen in Documents/blockdevense_originale).
import bpy, sys, os
import numpy as np

MAX_TRIS = 60000
TEX = 1024
files = sys.argv[sys.argv.index("--") + 1:]


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


for f in files:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    before = os.path.getsize(f)
    bpy.ops.import_scene.gltf(filepath=f)
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    rigged = any(o.type == 'ARMATURE' for o in bpy.context.scene.objects) or any(o.find_armature() for o in meshes)
    total = sum(tris(o) for o in meshes)
    if not rigged and total > MAX_TRIS:
        ratio = MAX_TRIS / total
        for ob in meshes:
            if ob.data.shape_keys:
                continue
            m = ob.modifiers.new("Dec", 'DECIMATE')
            m.ratio = ratio
            m.use_collapse_triangulate = True
            for o in bpy.context.view_layer.objects:
                o.select_set(o == ob)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.modifier_apply(modifier="Dec")
    for im in bpy.data.images:
        if im.size[0] == 0:
            continue
        if max(im.size) > TEX:
            k = TEX / max(im.size)
            im.scale(max(1, int(im.size[0] * k)), max(1, int(im.size[1] * k)))
        px = np.empty(im.size[0] * im.size[1] * 4, np.float32)
        im.pixels.foreach_get(px)
        im.file_format = 'PNG' if px[3::4].min() < 0.98 else 'JPEG'
    for o in bpy.context.view_layer.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f, export_format='GLB', export_image_format='AUTO', export_jpeg_quality=85,
                              export_animations=True, export_apply=False, export_yup=True)
    print("SHRINK %s %.1f -> %.1f MB, tris %d -> %d%s" % (os.path.basename(f), before / 1048576, os.path.getsize(f) / 1048576,
          total, sum(tris(o) for o in meshes), " (Skelett)" if rigged else ""))
print("SHRINK DONE")
