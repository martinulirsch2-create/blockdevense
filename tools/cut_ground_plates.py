# Bodenplatte unter Köhlerei/Gießerei entfernen -> <name>_lod.glb (verkleinert).
# Aufruf: blender --background --factory-startup --python tools/cut_ground_plates.py -- Köhlerei=14000 Gieserei=16000
# Weg kommen: flache Flächen unten (Plattenober- und -unterseite) und alles ganz unten (Plattenrand);
# danach kleine lose Reste (Späne, Splitter am Boden). Was auf der Platte steht, bleibt ganz.
import bpy, bmesh, sys

MODEL_DIR = "C:/Users/marti/Documents/blockdevense/assets/models/"
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
FLAT_H = 0.09    # flache Flächen bis zu diesem Anteil der Höhe gehören zur Platte
RIM_H = 0.025    # darunter alles (Rand der Platte)
EDGE_H = 0.12    # im äußeren Streifen (Plattenkante wölbt sich auf) bis hier alles weg
EDGE_AT = 0.78
MIN_PART = 60    # kleinere lose Teile weg
LOW_PART = 0.05  # lose Teile, die nirgends höher reichen (Plattenrand, Kohlestaub), auch weg

for arg in ARGS:
    name, target = arg.split("=")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=MODEL_DIR + name + ".glb", merge_vertices=True)
    ob = [o for o in bpy.context.scene.objects if o.type == 'MESH'][0]
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    zs = [v.co.z for v in bm.verts]
    lo, hi = min(zs), max(zs)
    h = hi - lo
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    hx, hy = (max(xs) - min(xs)) / 2, (max(ys) - min(ys)) / 2

    def outer(f):   # Lage im Randstreifen der Platte (0 = Mitte, 1 = Kante)
        c = f.calc_center_median()
        return max(abs(c.x - cx) / hx, abs(c.y - cy) / hy)

    kill = [f for f in bm.faces if max(v.co.z for v in f.verts) < lo + RIM_H * h
            or (max(v.co.z for v in f.verts) < lo + FLAT_H * h and abs(f.normal.z) > 0.6)
            or (max(v.co.z for v in f.verts) < lo + EDGE_H * h and outer(f) > EDGE_AT)]
    n0 = len(bm.faces)
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    # lose Teile zählen und kleine löschen
    bm.faces.ensure_lookup_table()
    seen = set()
    small = []
    for f in bm.faces:
        if f.index in seen:
            continue
        part = [f]
        seen.add(f.index)
        i = 0
        while i < len(part):
            for e in part[i].edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        part.append(g)
            i += 1
        if len(part) < MIN_PART or max(v.co.z for g in part for v in g.verts) < lo + LOW_PART * h:
            small += part
    bmesh.ops.delete(bm, geom=small, context='FACES')
    print("CUT", name, n0, "->", len(bm.faces), "lo", round(lo, 4), "hi", round(hi, 4))
    bm.to_mesh(ob.data)
    bm.free()
    m = ob.modifiers.new("Dec", 'DECIMATE')
    m.ratio = min(1.0, int(target) / max(1, len(ob.data.polygons)))
    m.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="Dec")
    for o in bpy.context.view_layer.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=MODEL_DIR + name + "_lod.glb", export_format='GLB', use_selection=True,
                              export_yup=True, export_image_format='AUTO', use_active_scene=True)
print("CUT DONE")
