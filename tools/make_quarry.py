# Steinmine.glb (Steinbruch, 362 000 Dreiecke) spieltauglich: ~150 000 Dreiecke, Texturen 2048 px -> assets/models/quarry.glb
# Die grau-grünen Büsche am Rand fliegen raus (grünliche Flächen laut Farbtextur).
# Aufruf: blender -b --factory-startup -P tools/make_quarry.py
import bpy, bmesh, numpy as np
MD = "C:/Users/marti/Documents/blockdevense/assets/models/"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=MD + "Steinmine.glb", merge_vertices=True)
for ob in [o for o in bpy.context.scene.objects if o.type == 'MESH']:
    img = next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == 'TEX_IMAGE' and n.outputs[0].links and n.outputs[0].links[0].to_socket.name == 'Base Color')
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uv = bm.loops.layers.uv.active
    olive = set()
    dark = set()   # dunkle Flächen: Schattenseiten der Büsche
    dirt_uv = None
    for f in bm.faces:
        u = sum(l[uv].uv.x for l in f.loops) / len(f.loops)
        v = sum(l[uv].uv.y for l in f.loops) / len(f.loops)
        c = px[min(h - 1, max(0, int(v % 1.0 * h))), min(w - 1, max(0, int(u % 1.0 * w)))]
        if c[1] - c[0] > -0.02 and c[1] - c[2] > 0.05:   # oliv = Busch
            olive.add(f)
        if c[:3].mean() < 0.4:
            dark.add(f)
        elif dirt_uv is None and 0.4 < c[:3].mean() < 0.5 and f.calc_center_median().z < 0.0:
            dirt_uv = (u, v)   # Farbe des Grubenbodens für die Flicken
    # nur größere zusammenhängende Inseln: vereinzelte oliv getönte Flächen im Stein bleiben
    kill, seen = [], set()
    for f0 in olive:
        if f0 in seen:
            continue
        comp, stack = [], [f0]
        seen.add(f0)
        while stack:
            f = stack.pop()
            comp.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in olive and g not in seen:
                        seen.add(g)
                        stack.append(g)
        if len(comp) >= 25:
            kill += comp
    ks = set(kill)
    for ring in range(3):   # Busch-Ränder: dunkle Nachbarflächen mitnehmen
        grow = set()
        for f in ks:
            for e in f.edges:
                for g in e.link_faces:
                    if g not in ks and g in dark:
                        grow.add(g)
        ks |= grow
    kill = list(ks)
    print("BUSH FACES", len(kill), "of", len(bm.faces))
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    filled = bmesh.ops.holes_fill(bm, edges=bm.edges[:], sides=400)["faces"]   # Löcher unter den Büschen zu
    for f in filled:
        for l in f.loops:
            l[uv].uv = dirt_uv
    print("FILLED", len(filled))
    bm.to_mesh(ob.data)
    bm.free()
    bpy.context.view_layer.objects.active = ob
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    m = ob.modifiers.new("Dec", 'DECIMATE')
    m.ratio = min(1.0, 150000 / tris)
    m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="Dec")
    print("TRIS", tris, "->", sum(len(p.vertices) - 2 for p in ob.data.polygons))
for img in bpy.data.images:
    w, h = img.size
    if max(w, h) > 2048:
        img.scale(2048, 2048)
        img.pack()
for o in bpy.context.view_layer.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=MD + "quarry.glb", export_format='GLB', use_selection=True, export_yup=True, export_image_format='AUTO')
print("DONE")
