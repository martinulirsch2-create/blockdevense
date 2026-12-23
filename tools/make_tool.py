"""Werkzeug aus Meshy spieltauglich: ausrichten (Stiel = +Z, Griff unten, Kopf oben), verkleinern, Normalkarte backen.
blender -b --factory-startup --python tools/make_tool.py -- ROH.glb ZIEL.glb LAENGE DREIECKE [DREH_GRAD_UM_STIEL] [kopf_unten]"""
import bpy, sys, os, math, numpy as np
from mathutils import Matrix, Vector
a = sys.argv[sys.argv.index("--") + 1:]; roh, ziel, L, tris = a[0], a[1], float(a[2]), int(a[3]); dreh = float(a[4]) if len(a) > 4 else 0; um = "kopf_unten" in a
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=roh); ms = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.context.view_layer.objects.active = ms[0]; [o.select_set(o in ms) for o in bpy.data.objects]
if len(ms) > 1: bpy.ops.object.join()
f = bpy.context.object; bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM"); bpy.ops.object.transform_apply(); me = f.data
p = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", p); p = p.reshape(-1, 3).astype(float); q = p - p.mean(0); u, s, vt = np.linalg.svd(q[::max(1, len(q) // 20000)], full_matrices=False)
z = vt[0]; y = vt[2]; h = q @ z; mitte = (h.min() + h.max()) / 2   # Kopf = breitere Hälfte
br = lambda m: np.ptp(q[m] @ vt[1])
if br(h > mitte + .25 * np.ptp(h)) < br(h < mitte - .25 * np.ptp(h)): z = -z
if um: z = -z
x = np.cross(y, z); q = np.stack([q @ x, q @ y, q @ z], 1); w = math.radians(dreh); c, si = math.cos(w), math.sin(w); q = np.stack([c * q[:, 0] - si * q[:, 1], si * q[:, 0] + c * q[:, 1], q[:, 2]], 1)
if np.linalg.det(np.stack([x, y, z])) < 0: raise SystemExit("gespiegelt")
q *= L / np.ptp(q[:, 2]); q[:, 2] -= q[:, 2].min(); st = (q[:, 2] > .3 * L) & (q[:, 2] < .4 * L); q[:, :2] -= (q[st][:, :2].min(0) + q[st][:, :2].max(0)) / 2   # Stielmitte
print("STIEL dick", np.ptp(q[st][:, :2], axis=0).round(3), "Maße", q.min(0).round(3), q.max(0).round(3))
me.vertices.foreach_set("co", q.astype(np.float32).ravel()); me.update()
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.remove_doubles(threshold=1e-6); bpy.ops.object.mode_set(mode="OBJECT")
o = f.copy(); o.data = f.data.copy(); bpy.context.collection.objects.link(o); f.select_set(False); o.select_set(True); bpy.context.view_layer.objects.active = o
d = o.modifiers.new("D", "DECIMATE"); d.ratio = tris / len(o.data.polygons); bpy.ops.object.modifier_apply(modifier="D"); bpy.ops.object.shade_smooth()
def quelle(s):
    while s.is_linked:
        n = s.links[0].from_node
        if n.type == "TEX_IMAGE": return n
        s = next(i for i in n.inputs if i.is_linked)
m = o.data.materials[0].copy(); o.data.materials[0] = m; t = m.node_tree; b = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED"); tmp = os.path.join(os.path.dirname(roh), "tex_" + os.path.basename(ziel)[:-4]); os.makedirs(tmp, exist_ok=True)
def sichern(im, n, g):
    if im.source != "GENERATED": im = im.copy()
    if im.size[0] > g: im.scale(g, g)
    im.file_format = "JPEG"; im.filepath_raw = os.path.join(tmp, n + ".jpg"); im.save(quality=88); r = bpy.data.images.load(im.filepath_raw); r.colorspace_settings.name = im.colorspace_settings.name; return r
bn = quelle(b.inputs["Normal"]); nor = bpy.data.images.new("normal", 1024, 1024); nor.colorspace_settings.name = "Non-Color"; bn.image = nor; zs = [l.to_socket for l in bn.outputs["Color"].links]
for l in list(bn.outputs["Color"].links): t.links.remove(l)
for n in t.nodes: n.select = n == bn
t.nodes.active = bn; sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 2; sc.cycles.device = "CPU"; sc.render.threads_mode = "FIXED"; sc.render.threads = max(2, (os.cpu_count() or 4) // 2)
f.select_set(True); bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=.012, max_ray_distance=.03, margin=6); bpy.data.objects.remove(f); bn.image = sichern(nor, "normal", 1024)
for s in zs: t.links.new(bn.outputs["Color"], s)
for k, g in (("Base Color", 1024), ("Roughness", 512)):
    n = quelle(b.inputs[k])
    if n: n.image = sichern(n.image, k.split()[0].lower(), g)
bpy.ops.outliner.orphans_purge(do_recursive=True); o.name = o.data.name = "Tool"; bpy.ops.export_scene.gltf(filepath=ziel, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88, export_animations=False, export_yup=True); print("FERTIG", len(o.data.polygons), os.path.getsize(ziel) // 1024, "KB")
