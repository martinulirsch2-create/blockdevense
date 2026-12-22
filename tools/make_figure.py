"""Figur aus Meshy spieltauglich machen, Teil 1: verkleinern, Feinheiten in die Normalkarte backen.
blender -b --factory-startup --python tools/make_figure.py -- ROH.glb ZIEL.blend HOEHE DREIECKE
Danach tools/rig_figure.py (Skelett, Gewichte, Bewegungen)."""
import bpy, sys, os, tempfile, numpy as np
roh, ziel, hoehe, tris = sys.argv[sys.argv.index("--") + 1:]; hoehe = float(hoehe); tris = int(tris)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=roh)
ms = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.context.view_layer.objects.active = ms[0]
for o in bpy.data.objects: o.select_set(o in ms)
if len(ms) > 1: bpy.ops.object.join()
fein = bpy.context.object
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM"); bpy.ops.object.transform_apply()
me = fein.data; n = len(me.vertices); p = np.empty(n * 3, np.float32); me.vertices.foreach_get("co", p); p = p.reshape(-1, 3)
k = hoehe / np.ptp(p[:, 2]); p = (p - [(p[:, 0].min() + p[:, 0].max()) / 2, (p[:, 1].min() + p[:, 1].max()) / 2, p[:, 2].min()]) * k
me.vertices.foreach_set("co", p.astype(np.float32).ravel()); me.update()
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=1e-6); bpy.ops.object.mode_set(mode="OBJECT")
ob = fein.copy(); ob.data = fein.data.copy(); bpy.context.collection.objects.link(ob)
for o in (fein, ob): o.select_set(o is ob)
bpy.context.view_layer.objects.active = ob
# Gesicht und Hände behalten mehr Dreiecke als der Rest
m = ob.data; p = np.empty(len(m.vertices) * 3, np.float32); m.vertices.foreach_get("co", p); p = p.reshape(-1, 3)
g = ob.vertex_groups.new(name="grob"); kopf = p[:, 2] > .86 * hoehe; hand = np.abs(p[:, 0]) > .8 * np.abs(p[:, 0]).max()
g.add(np.where(~kopf & ~hand)[0].tolist(), 1.0, "REPLACE"); g.add(np.where(kopf)[0].tolist(), .25, "REPLACE"); g.add(np.where(hand & ~kopf)[0].tolist(), .45, "REPLACE")
d = ob.modifiers.new("Dec", "DECIMATE"); d.ratio = tris / len(m.polygons); d.vertex_group = "grob"; d.vertex_group_factor = 1.0
bpy.ops.object.modifier_apply(modifier="Dec"); ob.vertex_groups.clear()
bpy.ops.object.shade_smooth()
def quelle(s):
    while s.is_linked:
        nd = s.links[0].from_node
        if nd.type == "TEX_IMAGE": return nd
        s = next(i for i in nd.inputs if i.is_linked)
mat = ob.data.materials[0]; klein = mat.copy(); klein.name = "Figur"; ob.data.materials[0] = klein; kt = klein.node_tree
b = next(x for x in kt.nodes if x.type == "BSDF_PRINCIPLED")
tmp = ziel[:-6] + "_tex"; os.makedirs(tmp, exist_ok=True)
def sichern(im, name, gr, q):
    if im.source != "GENERATED": im = im.copy()   # eine frisch gebackene Karte wäre in der Kopie leer
    if im.size[0] > gr: im.scale(gr, gr)
    im.file_format = "JPEG"; im.filepath_raw = os.path.join(tmp, name + ".jpg"); im.save(quality=q)
    x = bpy.data.images.load(im.filepath_raw); x.colorspace_settings.name = im.colorspace_settings.name; return x
bn = quelle(b.inputs["Normal"]); nor = bpy.data.images.new("normal", 2048, 2048); nor.colorspace_settings.name = "Non-Color"
bn.image = nor; ziele = [l.to_socket for l in bn.outputs["Color"].links]
for l in list(bn.outputs["Color"].links): kt.links.remove(l)
for x in kt.nodes: x.select = x == bn
kt.nodes.active = bn
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 4; sc.cycles.device = "CPU"
sc.render.threads_mode = "FIXED"; sc.render.threads = max(2, (os.cpu_count() or 4) // 2)
fein.select_set(True); ob.select_set(True); bpy.context.view_layer.objects.active = ob
bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=.012 * hoehe, max_ray_distance=.03 * hoehe, margin=8)
bpy.data.objects.remove(fein)
bn.image = sichern(nor, "normal", 2048, 90)
for z in ziele: kt.links.new(bn.outputs["Color"], z)
c = quelle(b.inputs["Base Color"]); c.image = sichern(c.image, "farbe", 2048, 90)
r = quelle(b.inputs["Roughness"])
if r: r.image = sichern(r.image, "rm", 1024, 85)
bpy.ops.outliner.orphans_purge(do_recursive=True)
ob.name = ob.data.name = "Figur"
bpy.ops.wm.save_as_mainfile(filepath=ziel)
print("FIGUR", len(ob.data.polygons), "Dreiecke", [round(x, 2) for x in ob.dimensions])
