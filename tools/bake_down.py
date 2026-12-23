"""Großes Meshy-Rohmodell verkleinern: load() lädt es, shrink() verkleinert und backt die feinen Formen in eine Normalkarte.
Benutzt von make_castle.py und make_quarry.py."""
import bpy, os, tempfile
import numpy as np
TMP = tempfile.mkdtemp()

def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(path), merge_vertices=True)
    ob = next(o for o in bpy.data.objects if o.type == "MESH")
    ob.data.transform(ob.matrix_world); ob.parent = None; ob.matrix_world.identity()
    return ob

def source(s):   # Bildknoten hinter einem Eingang
    n = s.links[0].from_node
    while n.type != "TEX_IMAGE": n = next(i for i in n.inputs if i.type in ("RGBA", "VECTOR") and i.links).links[0].from_node
    return n

def bsdf(mat): return next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")

def jpg(im, name, q):
    im.file_format = "JPEG"; im.filepath_raw = os.path.join(TMP, name + ".jpg"); im.save(quality=q)
    n = bpy.data.images.load(im.filepath_raw); n.colorspace_settings.name = im.colorspace_settings.name; return n

def decimate(ob, tris):
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    m = ob.modifiers.new("Dec", "DECIMATE"); m.use_collapse_triangulate = True
    m.ratio = min(1.0, tris / sum(len(p.vertices) - 2 for p in ob.data.polygons))
    bpy.ops.object.modifier_apply(modifier="Dec")

def colour(ob, grade, name):
    """grade(rgb N×3 in sRGB) -> rgb; matter Stein ohne eigene Rauheitskarte."""
    mat = ob.data.materials[0]; b = bsdf(mat)
    for k, val in (("Metallic", 0.0), ("Roughness", .95)):
        for l in list(b.inputs[k].links): mat.node_tree.links.remove(l)
        b.inputs[k].default_value = val
    n = source(b.inputs["Base Color"]); im = n.image; w, h = im.size
    p = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(p); p = p.reshape(-1, 4)
    p[:, :3] = np.clip(grade(p[:, :3]), 0, 1)
    new = bpy.data.images.new(name, w, h); new.colorspace_settings.name = im.colorspace_settings.name
    new.pixels.foreach_set(p.ravel()); n.image = jpg(new, name, 86)

def bake(fine, ob, size, dist, name):
    """Feine Formen von fine samt Normalkarte auf ob backen; fine wird gelöscht."""
    mat = fine.data.materials[0]; low = mat.copy(); ob.data.materials[0] = low; kt = low.node_tree
    bn = source(bsdf(low).inputs["Normal"])
    nor = bpy.data.images.new(name, size, size); nor.colorspace_settings.name = "Non-Color"; bn.image = nor
    for l in list(bn.outputs["Color"].links): target = l.to_socket; kt.links.remove(l)
    for x in kt.nodes: x.select = x == bn
    kt.nodes.active = bn
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 2; sc.cycles.device = "CPU"
    sc.render.threads_mode = "FIXED"; sc.render.threads = max(2, (os.cpu_count() or 4) // 3)   # der Rechner soll nebenbei spielen können
    bpy.ops.object.select_all(action="DESELECT"); fine.select_set(True); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=dist, max_ray_distance=dist * 2.5, margin=8)
    bpy.data.objects.remove(fine)
    bn.image = jpg(nor, name, 90); kt.links.new(bn.outputs["Color"], target)

def tile_material(ob, x, y, size, name, k=256, top=1.0):
    """Material aus einem freien Stück Oberfläche (von oben abgetastet, gespiegelt kachelbar): zum Füllen und Anbauen."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from mathutils.geometry import barycentric_transform
    me = ob.data; me.calc_loop_triangles(); uvl = me.uv_layers.active.data; co = [v.co for v in me.vertices]
    bvh = BVHTree.FromPolygons(co, [t.vertices[:] for t in me.loop_triangles])
    src = source(bsdf(me.materials[0]).inputs["Base Color"]).image; w, h = src.size
    px = np.empty(w * h * 4, np.float32); src.pixels.foreach_get(px); px = px.reshape(h, w, 4)
    tile = np.ones((k, k, 4), np.float32)
    for a in range(k):
        for c in range(k):
            hit, _, idx, _ = bvh.ray_cast(Vector((x + (c / k - .5) * size, y + (a / k - .5) * size, top)), Vector((0, 0, -1)))
            t = me.loop_triangles[idx]
            q = barycentric_transform(hit, *[co[v] for v in t.vertices], *[Vector((*uvl[l].uv, 0)) for l in t.loops])
            tile[a, c, :3] = px[int(q.y % 1 * h) % h, int(q.x % 1 * w) % w, :3]
    tile = np.concatenate([tile, tile[:, ::-1]], 1); tile = np.concatenate([tile, tile[::-1]], 0)
    im = bpy.data.images.new(name, 2 * k, 2 * k); im.pixels.foreach_set(tile.ravel()); im.pack()
    mat = bpy.data.materials.new(name); mat.use_nodes = True; bsdf(mat).inputs["Roughness"].default_value = 1.0
    n = mat.node_tree.nodes.new("ShaderNodeTexImage"); n.image = im
    mat.node_tree.links.new(n.outputs[0], bsdf(mat).inputs["Base Color"])
    return mat

def box_uv(me, size, layer):
    """Würfel-Projektion für tile_material: eine Kachel = size."""
    ul = me.uv_layers.new(name=layer).data
    for p in me.polygons:
        ax = max(range(3), key=lambda k: abs(p.normal[k]))
        for l in p.loop_indices:
            v = me.vertices[me.loops[l].vertex_index].co; c = [v[k] for k in range(3) if k != ax]
            ul[l].uv = (c[0] / (2 * size), c[1] / (2 * size))

def export(ob, path):
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(path), export_format="GLB", use_selection=True, export_apply=True, export_image_format="AUTO", export_yup=True)
    print("FERTIG", len(ob.data.polygons), "Dreiecke", os.path.getsize(path) // 1024, "KB")
