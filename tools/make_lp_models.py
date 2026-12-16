# Vereinfachte Fassungen (*_lp.glb) schwerer Modelle (Kakteen, Brücke) – für FPS.
# Aufruf: blender -b --python tools/make_lp_models.py -- <Projektordner>
import bpy, sys, os
root = sys.argv[sys.argv.index("--") + 1]
M = os.path.join(root, "assets", "models")
TARGET = {"Kaktus1.glb": 14000, "Kaktus2.glb": 14000}   # Kakteen: unter ~10000 reißt die Hülle auf (Löcher)
for name, tris in TARGET.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(M, name))
    obs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    n0 = sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)
    for o in obs:
        m = o.modifiers.new("dec", 'DECIMATE')
        m.ratio = min(1.0, tris / n0)
        m.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=m.name)
    n1 = sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)
    bpy.ops.export_scene.gltf(filepath=os.path.join(M, name.replace(".glb", "_lp.glb")), export_format='GLB')
    print("LP", name, n0, "->", n1)
