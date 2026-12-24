"""Pferd aus Meshy (Aufgabe 01a2a990-87c3-7662-b44b-7d3e9af67618), Schritt 1: ausrichten, Hals gerade, verkleinern, Farbe und Relief neu backen.
blender -b --factory-startup --python tools/make_horse.py -- ROH.glb ARBEITSORDNER   danach: python tools/rig_horse.py ARBEITSORDNER"""
import bpy, sys, os, numpy as np
roh, W = sys.argv[-2:]; H = 2.1; TRIS = 17000
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=roh, merge_vertices=True)
f = next(o for o in bpy.data.objects if o.type == "MESH"); me = f.data; me.transform(f.matrix_world); f.parent = None; f.matrix_world.identity()
p = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", p); p = p.reshape(-1, 3)
def dreh(q, w): c, s = np.cos(w), np.sin(w); return np.stack([q[:, 0] * c - q[:, 1] * s, q[:, 0] * s + q[:, 1] * c], 1)
p[:, :2] = dreh(p[:, :2], np.radians(16.0)); p *= H / np.ptp(p[:, 2]); p[:, 2] -= p[:, 2].min(); p[:, :2] -= (p[:, :2].min(0) + p[:, :2].max(0)) / 2
q = p[p[:, 2] < .04]; p[:, 0] -= (q[:, 0].min() + q[:, 0].max()) / 2   # Mitte zwischen den Hufen
# Kopf schaut zur Seite: Hals gleitend geradedrehen (vorn = -y)
v = -p[:, 1]; t = np.clip((v - .42) / .4, 0, 1); t = t * t * (3 - 2 * t) * np.clip((p[:, 2] - 1.0) / .2, 0, 1); k = p[:, 2] > 1.5
nase = p[v > v.max() - .05]; w = np.arctan2(nase[:, 0].mean(), v.max() - .42); print("KOPF", np.degrees(w))
r = np.stack([p[:, 0], p[:, 1] + .42], 1); c, s = np.cos(-w * t), np.sin(-w * t); p[:, 0] = r[:, 0] * c - r[:, 1] * s; p[:, 1] = r[:, 0] * s + r[:, 1] * c - .42
nase = p[-p[:, 1] > (-p[:, 1]).max() - .05]; print("KOPF danach", nase[:, 0].mean())
me.vertices.foreach_set("co", p.ravel()); me.update()
o = f.copy(); o.data = me.copy(); bpy.context.collection.objects.link(o); f.select_set(False); o.select_set(True); bpy.context.view_layer.objects.active = o
m = o.modifiers.new("S", "SMOOTH"); m.factor = .5; m.iterations = 20; bpy.ops.object.modifier_apply(modifier="S")
m = o.modifiers.new("R", "REMESH"); m.mode = "VOXEL"; m.voxel_size = .009; bpy.ops.object.modifier_apply(modifier="R")   # Strähnen zu einer Hülle, sie kommen aus der Normalkarte
m = o.modifiers.new("S", "SMOOTH"); m.factor = .5; m.iterations = 6; bpy.ops.object.modifier_apply(modifier="S")
m = o.modifiers.new("D", "DECIMATE"); m.ratio = TRIS / sum(len(x.vertices) - 2 for x in o.data.polygons); bpy.ops.object.modifier_apply(modifier="D"); bpy.ops.object.shade_smooth()
while o.data.uv_layers: o.data.uv_layers.remove(o.data.uv_layers[0])
o.data.uv_layers.new(name="UV"); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.003); bpy.ops.object.mode_set(mode="OBJECT")
M = bpy.data.materials.new("Pferd"); M.use_nodes = True; o.data.materials.clear(); o.data.materials.append(M); n = M.node_tree.nodes.new("ShaderNodeTexImage"); M.node_tree.nodes.active = n
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 4; sc.cycles.device = "CPU"; sc.render.threads_mode = "FIXED"; sc.render.threads = 6
# Rohfarbe leuchtet, damit nichts anderes mitgebacken wird
for mt in f.data.materials:
    t = mt.node_tree; b = next(x for x in t.nodes if x.type == "BSDF_PRINCIPLED"); e = t.nodes.new("ShaderNodeEmission"); t.links.new(b.inputs["Base Color"].links[0].from_socket, e.inputs[0]); mt["e"] = 1; out = next(x for x in t.nodes if x.type == "OUTPUT_MATERIAL")
f.select_set(True); o.select_set(True); bpy.context.view_layer.objects.active = o
def back(art, name, gr, farbe):
    im = bpy.data.images.new(name, gr, gr); im.colorspace_settings.name = "sRGB" if farbe else "Non-Color"; n.image = im
    bpy.ops.object.bake(type=art, use_selected_to_active=True, cage_extrusion=.03, max_ray_distance=.07, margin=12); im.file_format = "JPEG"; im.filepath_raw = W + "/" + name + ".jpg"; im.save(quality=90)
back("NORMAL", "normal", 2048, False)
for mt in f.data.materials:
    t = mt.node_tree; e = next(x for x in t.nodes if x.type == "EMISSION"); t.links.new(e.outputs[0], next(x for x in t.nodes if x.type == "OUTPUT_MATERIAL").inputs[0])
back("EMIT", "farbe", 2048, True)
# Mähne und Schweif: durch Lücken zwischen den Strähnen gebackenes Fell wieder dunkel
im = next(x for x in bpy.data.images if x.name == "farbe"); R = im.size[0]; c = np.empty(R * R * 4, np.float32); im.pixels.foreach_get(c); c = c.reshape(R, R, 4); mal = np.zeros((R, R), bool); dn = 0
d = o.data; d.calc_loop_triangles()
V = np.array([x.co for x in d.vertices]); U = np.array([x.uv for x in d.uv_layers[0].data])
for t in d.loop_triangles:
    m = V[list(t.vertices)].mean(0); vorn = -m[1]
    if m[2] < .9 or not (vorn > .15 and vorn < .95 and m[2] > 1.12 or vorn < -.8): continue
    u = U[list(t.loops)] * R; a = np.floor(u.min(0)).astype(int) - 2; b = np.ceil(u.max(0)).astype(int) + 3; a = np.clip(a, 0, R); b = np.clip(b, 0, R); X, Y = np.meshgrid(np.arange(a[0], b[0]) + .5, np.arange(a[1], b[1]) + .5)
    D = (u[1, 1] - u[2, 1]) * (u[0, 0] - u[2, 0]) + (u[2, 0] - u[1, 0]) * (u[0, 1] - u[2, 1])
    if abs(D) < 1e-6: continue
    l0 = ((u[1, 1] - u[2, 1]) * (X - u[2, 0]) + (u[2, 0] - u[1, 0]) * (Y - u[2, 1])) / D; l1 = ((u[2, 1] - u[0, 1]) * (X - u[2, 0]) + (u[0, 0] - u[2, 0]) * (Y - u[2, 1])) / D; e = 2 / max(1, abs(D) ** .5); ok = (l0 > -e) & (l1 > -e) & (1 - l0 - l1 > -e); rein = (l0 >= 0) & (l1 >= 0) & (l0 + l1 <= 1)
    s_ = c[a[1]:b[1], a[0]:b[0]]; rot = s_[..., 0] > .3
    if rein.any() and rot[rein].mean() < .45: k = ok & rot; s_[k, :3] = np.median(s_[rein & ~rot][:, :3], 0) * np.random.uniform(.85, 1.15, (k.sum(), 1)); dn += k.sum()
im.pixels.foreach_set(c.ravel()); im.update(); im.save(quality=90); print("FERTIG Mähne", dn)
d = o.data; d.calc_loop_triangles(); lt = d.loop_triangles
co = np.empty(len(d.vertices) * 3, np.float32); d.vertices.foreach_get("co", co); fa = np.empty(len(lt) * 3, np.int32); lt.foreach_get("vertices", fa); lo = np.empty(len(lt) * 3, np.int32); lt.foreach_get("loops", lo)
uv = np.empty(len(d.loops) * 2, np.float32); d.uv_layers[0].data.foreach_get("uv", uv); no = np.empty(len(d.loops) * 3, np.float32); d.corner_normals.foreach_get("vector", no)
np.savez(W + "/horse.npz", v=co.reshape(-1, 3), f=fa.reshape(-1, 3), uv=uv.reshape(-1, 2)[lo], n=no.reshape(-1, 3)[lo]); print("FERTIG", len(lt))
im = next(x for x in bpy.data.images if x.name == "farbe"); c = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(c); np.save(W + "/farbe.npy", c.reshape(im.size[1], im.size[0], 4)[:, :, :3])
