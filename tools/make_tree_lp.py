# Vereinfachte Baummodelle (*_lp.glb) aus baum_birke.glb / baum_fichte.glb – für mehr FPS.
# Aufruf: blender -b --python tools/make_tree_lp.py -- <Projektordner>
# Birke: Rinde dezimiert, jede zweite Laubkarte weg (übrige etwas größer). Fichte: dezimiert.
import bpy, bmesh, sys, os, random
root = sys.argv[sys.argv.index("--") + 1]
M = os.path.join(root, "assets", "models")


def load(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(M, name))
    return [o for o in bpy.context.scene.objects if o.type == 'MESH']


def decimate(o, ratio, mat_filter=None):
    bpy.context.view_layer.objects.active = o
    for ob in bpy.context.scene.objects:
        ob.select_set(ob == o)
    if mat_filter is None:
        m = o.modifiers.new("dec", 'DECIMATE')
        m.ratio = ratio
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
        return
    # nur die Flächen eines Materials: in eigenes Objekt trennen, dezimieren, wieder zusammenfügen
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    idx = [i for i, ms in enumerate(o.material_slots) if ms.material and ms.material.name.startswith(mat_filter)][0]
    for p in o.data.polygons:
        p.select = p.material_index == idx
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.separate(type='SELECTED')
    bpy.ops.object.mode_set(mode='OBJECT')
    part = [ob for ob in bpy.context.selected_objects if ob != o][0]
    bpy.context.view_layer.objects.active = part
    m = part.modifiers.new("dec", 'DECIMATE')
    m.ratio = ratio
    bpy.ops.object.modifier_apply(modifier=m.name)
    for ob in bpy.context.scene.objects:
        ob.select_set(ob in (o, part))
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()


def thin_leaves(o, keep, grow, mat_prefix="Leaf", trunk_clear=0.0):
    me = o.data
    zs = [v.co.z for v in me.vertices]
    H = max(zs) - min(zs)
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2   # Stammachse
    idx = [i for i, ms in enumerate(o.material_slots) if ms.material and ms.material.name.startswith(mat_prefix)][0]
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen = set()
    rnd = random.Random(7)
    kill = []
    for f in bm.faces:
        if f.material_index != idx or f.index in seen:
            continue
        isl = []
        stack = [f]
        while stack:   # zusammenhängende Karte
            g = stack.pop()
            if g.index in seen:
                continue
            seen.add(g.index)
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen and h.material_index == idx:
                        stack.append(h)
        vs0 = {v for g in isl for v in g.verts}
        r_min = min(((v.co.x - cx) ** 2 + (v.co.y - cy) ** 2) ** 0.5 for v in vs0)
        if trunk_clear > 0.0 and r_min < trunk_clear * H:   # Laubkarten im/am Stamm: weg
            kill.extend(isl)
            continue
        if rnd.random() > keep:
            kill.extend(isl)
        else:
            vs = {v for g in isl for v in g.verts}
            c = sum((v.co for v in vs), vs.__iter__().__next__().co * 0) / len(vs)
            for v in vs:
                v.co = c + (v.co - c) * grow
    bmesh.ops.delete(bm, geom=list(set(kill)), context='FACES')
    bm.to_mesh(me)
    bm.free()


def export(name):
    for ob in bpy.context.scene.objects:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(M, name), export_format='GLB', use_selection=False)


def tris(objs):
    return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)


obs = load("baum_birke.glb")
b0 = tris(obs)
o = obs[0]
thin_leaves(o, 0.5, 1.3, trunk_clear=0.06)
decimate(o, 0.3, mat_filter="Material_0")
export("baum_birke_lp.glb")
print("BIRKE", b0, "->", tris([x for x in bpy.context.scene.objects if x.type == 'MESH']))

if os.environ.get("ONLY_BIRCH"):
    sys.exit(0)
obs = load("baum_fichte.glb")
f0 = tris(obs)
decimate(obs[0], 0.55)
export("baum_fichte_lp.glb")
print("FICHTE", f0, "->", tris([x for x in bpy.context.scene.objects if x.type == 'MESH']))
