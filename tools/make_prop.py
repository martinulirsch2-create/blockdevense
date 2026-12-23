"""Gegenstand aus Meshy spieltauglich: Höhe setzen, unten Mitte in den Ursprung, verkleinern, Normalkarte backen.
blender -b --factory-startup --python tools/make_prop.py -- ROH.glb ZIEL.glb HOEHE DREIECKE BILDGROESSE [stamm] [holz] [hoch=z:k,...] [weit=z:k,...]
stamm: Mitte aus dem untersten Stück (Baum) statt aus dem ganzen Umriss.
hoch: bis zur Höhe z (Anteil) wird k-fach gestreckt (Türen höher); weit: Breite k bei Höhe z, dazwischen gleitend.
holz: grelles Ziegelrot dämpfen, fast schwarzes Holz wärmer und heller."""
import bpy, sys, os, tempfile, numpy as np
a = sys.argv[sys.argv.index("--") + 1:]; roh, ziel, H, tris, gr = a[0], a[1], float(a[2]), int(a[3]), int(a[4])
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=roh, merge_vertices=True)
f = next(o for o in bpy.data.objects if o.type == "MESH"); me = f.data; me.transform(f.matrix_world); f.parent = None; f.matrix_world.identity()
p = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", p); p = p.reshape(-1, 3); p *= H / np.ptp(p[:, 2]); p[:, 2] -= p[:, 2].min()
q = p[p[:, 2] < .05 * H] if "stamm" in a else p; p[:, :2] -= (q[:, :2].min(0) + q[:, :2].max(0)) / 2; 
opt = dict(x.split("=") for x in a if "=" in x); paare = lambda s: np.array([[float(v) for v in e.split(":")] for e in s.split(",")])
rel = p[:, 2] / H
if "weit" in opt: w_ = paare(opt["weit"]); p[:, :2] *= np.interp(rel, w_[:, 0], w_[:, 1])[:, None]
if "hoch" in opt: h_ = paare(opt["hoch"]); z_ = np.r_[0, h_[:, 0]]; p[:, 2] = np.interp(rel, z_, np.r_[0, np.cumsum(np.diff(z_) * h_[:, 1])]) * H
H = float(p[:, 2].max()); me.vertices.foreach_set("co", p.ravel()); me.update()
o = f.copy(); o.data = me.copy(); bpy.context.collection.objects.link(o); f.select_set(False); o.select_set(True); bpy.context.view_layer.objects.active = o
d = o.modifiers.new("D", "DECIMATE"); d.ratio = tris / len(o.data.polygons); bpy.ops.object.modifier_apply(modifier="D"); bpy.ops.object.shade_smooth()
def quelle(s):
    while s.is_linked:
        n = s.links[0].from_node
        if n.type == "TEX_IMAGE": return n
        s = next(i for i in n.inputs if i.is_linked)
m = o.data.materials[0].copy(); o.data.materials[0] = m; t = m.node_tree; b = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED"); tmp = tempfile.mkdtemp()
def sichern(im, n):
    if im.source != "GENERATED": im = im.copy()
    if im.size[0] > gr: im.scale(gr, gr)
    if n == "farbe" and "holz" in a:
        c = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(c); c = c.reshape(-1, 4); g = c[:, :3]; rot = np.clip((g[:, 0] / (g[:, 2] + .01) - 1.7) / .8, 0, 1)[:, None] * (g[:, :1] > .3)
        warm = np.clip((g[:, 0] - g[:, 2]) / .03, 0, 1)[:, None] * (1 - rot); l = g @ np.array([.3, .59, .11], np.float32); warm *= np.clip((.42 - l) / .12, 0, 1)[:, None]
        c[:, :3] = np.clip(g * (1 - rot * .6) + l[:, None] * np.array([1.24, .92, .74], np.float32) * rot * .6, 0, 1) * (1 + warm * (np.array([1.5, 1.24, .98], np.float32) - 1)); c[:, :3] = np.clip(c[:, :3], 0, 1); im.pixels.foreach_set(c.ravel()); im.update()
    im.file_format = "JPEG"; im.filepath_raw = os.path.join(tmp, n + ".jpg"); im.save(quality=88); x = bpy.data.images.load(im.filepath_raw); x.colorspace_settings.name = im.colorspace_settings.name; return x
bn = quelle(b.inputs["Normal"]); nor = bpy.data.images.new("normal", gr, gr); nor.colorspace_settings.name = "Non-Color"; bn.image = nor
ziele = [l.to_socket for l in bn.outputs["Color"].links]
for l in list(bn.outputs["Color"].links): t.links.remove(l)
for n in t.nodes: n.select = n == bn
t.nodes.active = bn; sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 4; sc.cycles.device = "CPU"; sc.render.threads_mode = "FIXED"; sc.render.threads = max(2, (os.cpu_count() or 4) // 2)
f.select_set(True); o.select_set(True); bpy.context.view_layer.objects.active = o
bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=.012 * H, max_ray_distance=.03 * H, margin=8)
bpy.data.objects.remove(f); bn.image = sichern(nor, "normal")
for z in ziele: t.links.new(bn.outputs["Color"], z)
for s, n in (("Base Color", "farbe"), ("Roughness", "rm")):
    k = quelle(b.inputs[s])
    if k: k.image = sichern(k.image, n)
bpy.ops.object.select_all(action="DESELECT"); o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(ziel), export_format="GLB", use_selection=True, export_image_format="AUTO", export_yup=True)
print("FERTIG", len(o.data.polygons), [round(x, 2) for x in o.dimensions], os.path.getsize(ziel) // 1024, "KB")
