"""Wüstengrab von außen (tomb_game.glb) aus dem Meshy-Rohmodell: Türnische hinten geöffnet, rote Flecken steinfarben,
auf Spielgröße gebracht (12,4 m breit, Tür auf +Z, Boden y = 0) und verkleinert. Innen: make_tomb_inside.py
Aufruf: blender -b --factory-startup --python tools/make_tomb.py -- ROH.glb assets/models/tomb_game.glb"""
import bpy, bmesh, sys, os, tempfile
import numpy as np
SRC, OUT = sys.argv[sys.argv.index("--") + 1:]
SX, SZ, TRIS = 6.5, 5.2, 16000   # flacher als das Rohmodell: die Tür wäre sonst 4,3 m hoch
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(SRC), merge_vertices=True)
ob = next(o for o in bpy.data.objects if o.type == "MESH")
ob.data.transform(ob.matrix_world); ob.parent = None; ob.matrix_world.identity()
bm = bmesh.new(); bm.from_mesh(ob.data)
# Rückwand und Tiefe der Nische weg: dahinter liegt die Kammer (Vorderwand innen bei 1,4 m)
weg = [f for f in bm.faces if (lambda c: abs(c.x + .0065) < .135 and -.215 < c.y < .3 and c.z < .205)(f.calc_center_median())]
bmesh.ops.delete(bm, geom=weg, context="FACES")
for v in bm.verts: v.co = ((v.co.x + .0065) * SX, v.co.y * SX, (v.co.z + .4822) * SZ + .04)
bm.to_mesh(ob.data); bm.free()
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
fein = ob.copy(); fein.data = ob.data.copy(); bpy.context.collection.objects.link(fein); fein.select_set(False)
m = ob.modifiers.new("Dec", "DECIMATE"); m.ratio = TRIS / sum(len(p.vertices) - 2 for p in ob.data.polygons); m.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier="Dec")
bpy.ops.object.shade_auto_smooth(angle=.7)
ob.name = ob.data.name = "Grab"
mat = ob.data.materials[0]; nt = mat.node_tree; bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
def quelle(s):   # Bildknoten hinter einem Eingang
    n = s.links[0].from_node
    while n.type != "TEX_IMAGE": n = next(i for i in n.inputs if i.type in ("RGBA", "VECTOR") and i.links).links[0].from_node
    return n
for k, val in (("Metallic", 0.0), ("Roughness", .95)):   # matter Stein, keine eigene Karte nötig
    for l in list(bsdf.inputs[k].links): nt.links.remove(l)
    bsdf.inputs[k].default_value = val
tmp = tempfile.mkdtemp()
def sichern(im, name, q):
    im.file_format = "JPEG"; im.filepath_raw = os.path.join(tmp, name + ".jpg"); im.save(quality=q)
    n = bpy.data.images.load(im.filepath_raw); n.colorspace_settings.name = im.colorspace_settings.name; return n
# Farbe
n = quelle(bsdf.inputs["Base Color"]); im = n.image; w, h = im.size
p = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(p); p = p.reshape(-1, 4)
r, g, b = p[:, 0], p[:, 1], p[:, 2]
k = np.clip((r - 1.7 * g) / .06, 0, 1)[:, None] * (r > .12)[:, None]   # Blutrot in den Mauerlücken
L = p[:, :3].mean(1, keepdims=True); p[:, :3] = p[:, :3] * (1 - k) + k * L * np.array([1.15, .88, .6], np.float32)
k = np.clip((.42 - (r - b) / np.maximum(r, .01)) / .06, 0, 1)[:, None] * np.clip((L - .58) / .08, 0, 1)   # Sand am Fuß so dunkel wie der Wüstenboden
p[:, :3] *= 1 - k * (1 - np.array([.86, .82, .8], np.float32)); print("sand", float((k > .5).mean()))
farbe = bpy.data.images.new("farbe", w, h); farbe.colorspace_settings.name = im.colorspace_settings.name; farbe.pixels.foreach_set(p.ravel()); farbe = sichern(farbe, "farbe", 86)
# Feine Formen des Rohmodells (samt seiner Normalkarte) auf das kleine Netz backen: glatt weitergegebene Normalen sahen aus wie Kissen
fein.data.materials[0] = mat; klein = mat.copy(); ob.data.materials[0] = klein
kt = klein.node_tree; bn = quelle(next(x for x in kt.nodes if x.type == "BSDF_PRINCIPLED").inputs["Normal"])
nor = bpy.data.images.new("normal", 2048, 2048); nor.colorspace_settings.name = "Non-Color"; bn.image = nor
for l in list(bn.outputs["Color"].links): ziel = l.to_socket; kt.links.remove(l)
for x in kt.nodes: x.select = x == bn
kt.nodes.active = bn
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 4; sc.cycles.device = "CPU"
sc.render.threads_mode = "FIXED"; sc.render.threads = max(2, (os.cpu_count() or 4) // 2)   # der Rechner soll nebenbei spielen können
fein.select_set(True); ob.select_set(True); bpy.context.view_layer.objects.active = ob
bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=.06, max_ray_distance=.16, margin=8)
bpy.data.objects.remove(fein); ob.select_set(True)
bn.image = sichern(nor, "normal", 90); kt.links.new(bn.outputs["Color"], ziel)
quelle(next(x for x in kt.nodes if x.type == "BSDF_PRINCIPLED").inputs["Base Color"]).image = farbe
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", use_selection=True, export_apply=True, export_image_format="AUTO", export_yup=True)
print("GRAB", len(ob.data.polygons), "Dreiecke", os.path.getsize(OUT) // 1024, "KB", [tuple(round(x, 2) for x in c) for c in (ob.bound_box[0], ob.bound_box[6])])
