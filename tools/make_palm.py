"""Dattelpalme spieltauglich: Stamm, Datteln und trockene Wedel aus dem Meshy-Rohmodell (verkleinert, Normalkarte gebacken),
die grünen Wedel als gefiederte Streifen mit Durchsicht (beim Verkleinern würden die Fiedern zu Lappen).
blender -b --factory-startup --python tools/make_palm.py -- ROH.glb ZWISCHEN.blend ZIEL.glb   (ZWISCHEN wird einmal angelegt)"""
import bpy, bmesh, sys, os, math, tempfile, numpy as np
from mathutils import Vector, Matrix
roh, zw, ziel = sys.argv[sys.argv.index("--") + 1:]; H = 6.5; KRONE = .70 * H; tmp = tempfile.mkdtemp()
def ecken(me):
    p = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", p); return p.reshape(-1, 3)
def quelle(s):
    while s.is_linked:
        n = s.links[0].from_node
        if n.type == "TEX_IMAGE": return n
        s = next(i for i in n.inputs if i.is_linked)
def bsdf(m): return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
def bild(im, name, art="JPEG"):
    im.file_format = art; im.filepath_raw = os.path.join(tmp, name + (".jpg" if art == "JPEG" else ".png")); im.save(quality=88)
    x = bpy.data.images.load(im.filepath_raw); x.colorspace_settings.name = im.colorspace_settings.name; return x
if not os.path.exists(zw):
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=roh, merge_vertices=True)
    f = next(o for o in bpy.data.objects if o.type == "MESH"); me = f.data; me.transform(f.matrix_world); f.parent = None; f.matrix_world.identity()
    p = ecken(me); p *= H / np.ptp(p[:, 2]); p[:, 2] -= p[:, 2].min(); q = p[p[:, 2] < .05 * H]; p[:, :2] -= (q[:, :2].min(0) + q[:, :2].max(0)) / 2; me.vertices.foreach_set("co", p.ravel()); me.update()
    im = quelle(bsdf(me.materials[0]).inputs["Base Color"]).image; w, h = im.size; px = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(px); px = px.reshape(h, w, 4)
    n = len(me.polygons); st = np.empty(n, np.int32); me.polygons.foreach_get("loop_start", st); li = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", li)
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers[0].uv.foreach_get("vector", uv); uv = uv.reshape(-1, 2)[st]
    c = px[(uv[:, 1] % 1 * h).astype(int) % h, (uv[:, 0] % 1 * w).astype(int) % w, :3]; m = p[li[st]]
    gruen = c[:, 1] > c[:, 0] * .97; orange = c[:, 0] > c[:, 1] * 1.45
    # Mehrheit im 5-cm-Würfel entscheidet, sonst bleiben Splitter der Wedelrippen stehen
    _, k = np.unique(np.floor(m / .05).astype(np.int64) @ np.array([1, 4096, 4096 * 4096]), return_inverse=True); k = k.ravel(); z = np.bincount(k).astype(float)
    ga = (np.bincount(k, gruen) / z)[k]; oa = (np.bincount(k, orange) / z)[k]
    weg = np.where(m[:, 2] < .5 * H, False, np.where(oa > .5, m[:, 2] > .8 * H, (ga > .3) | (m[:, 2] > KRONE)))
    print("BEHALTEN", int((~weg).sum()), "von", n)
    me.polygons.foreach_set("select", weg); bpy.context.view_layer.objects.active = f; f.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_mode(type="FACE"); bpy.ops.object.mode_set(mode="OBJECT"); me.polygons.foreach_set("select", weg)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.delete(type="FACE"); bpy.ops.object.mode_set(mode="OBJECT"); f.name = "fein"
    bpy.ops.wm.save_as_mainfile(filepath=zw)
bpy.ops.wm.open_mainfile(filepath=zw); f = bpy.data.objects["fein"]; sc = bpy.context.scene
def teil(unten, tris):
    o = f.copy(); o.data = f.data.copy(); sc.collection.objects.link(o); bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    p = ecken(o.data); v = np.empty(len(o.data.polygons), np.int32); o.data.polygons.foreach_get("loop_start", v); li = np.empty(len(o.data.loops), np.int32); o.data.loops.foreach_get("vertex_index", li)
    s = (p[li[v]][:, 2] < .5 * H) != unten
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_mode(type="FACE"); bpy.ops.mesh.select_all(action="DESELECT"); bpy.ops.object.mode_set(mode="OBJECT"); o.data.polygons.foreach_set("select", s)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.delete(type="FACE"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.object.mode_set(mode="OBJECT")
    d = o.modifiers.new("D", "DECIMATE"); d.ratio = min(1, tris / max(1, len(o.data.polygons))); bpy.ops.object.modifier_apply(modifier="D"); o.data.validate()
    bm = bmesh.new(); bm.from_mesh(o.data); offen = set(bm.faces)   # lose Splitter der Wedel weg
    while offen:
        ins = [offen.pop()]; stapel = ins[:]
        while stapel:
            for e_ in stapel.pop().edges:
                for g in e_.link_faces:
                    if g in offen: offen.discard(g); ins.append(g); stapel.append(g)
        if len(ins) < 40: bmesh.ops.delete(bm, geom=ins, context="FACES")
    bm.to_mesh(o.data); bm.free(); print("TEIL", unten, len(o.data.polygons)); return o
a, b = teil(True, 900), teil(False, 3200)
a.select_set(True); bpy.context.view_layer.objects.active = a; bpy.ops.object.join(); o = a; bpy.ops.object.shade_smooth()
m = o.data.materials[0].copy(); o.data.materials.clear(); o.data.materials.append(m); t = m.node_tree; bs = bsdf(m)
nk = quelle(bs.inputs["Normal"]); nor = bpy.data.images.new("normal", 1024, 1024); nor.colorspace_settings.name = "Non-Color"; nk.image = nor; zs = [l.to_socket for l in nk.outputs["Color"].links]
for l in list(nk.outputs["Color"].links): t.links.remove(l)
for x in t.nodes: x.select = x == nk
t.nodes.active = nk; sc.render.engine = "CYCLES"; sc.cycles.samples = 4; sc.render.threads_mode = "FIXED"; sc.render.threads = max(2, (os.cpu_count() or 4) // 2)
f.select_set(True); o.select_set(True); bpy.context.view_layer.objects.active = o
bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=.06, max_ray_distance=.15, margin=8)
achse = ecken(f.data); achse = achse[(achse[:, 2] > .52 * H) & (achse[:, 2] < .58 * H)]; mitte = np.median(achse, 0); print("STAMMMITTE", mitte.round(2))
bpy.data.objects.remove(f); nk.image = bild(nor, "normal")
for z in zs: t.links.new(nk.outputs["Color"], z)
for l in list(bs.inputs["Roughness"].links) + list(bs.inputs["Metallic"].links): t.links.remove(l)
bs.inputs["Roughness"].default_value = .9; bs.inputs["Metallic"].default_value = 0
k = quelle(bs.inputs["Base Color"]); im = k.image.copy(); im.scale(1024, 1024); k.image = bild(im, "farbe")
# Wedelbild: Rippe unten nach oben, Fiedern schräg nach vorn; vierfach gerechnet und gemittelt
B, L, N, ss = 256, 1024, 46, 2
u, v = np.meshgrid((np.arange(B * ss) + .5) / (B * ss) * 2 - 1, (np.arange(L * ss) + .5) / (L * ss)); s = np.abs(u)
v0 = v - s * .13; i = np.floor(v0 * N + (u > 0) * .5); r = np.abs(np.modf(np.sin(i * 12.9898 + (u > 0) * 78.233) * 43758.5453)[0]); lage = np.abs(v0 * N + (u > 0) * .5 - i - .5) * 2
breit = np.clip(np.minimum((v0 - .06) / .14, 1), 0, 1) ** .6 * np.clip((1 - v0) / .55, 0, 1) ** .55 * (.86 + .14 * r)   # Länge der Fiedern
al = ((lage < .8 * (1 - np.clip(s / np.maximum(breit, 1e-3), 0, 1) ** 3)) & (s < breit)) | (s < .045 * (1.25 - v))
gr = np.array([.135, .235, .06]) * (.72 + .5 * r[..., None]) + np.array([.10, .09, .0]) * (np.clip(s, 0, 1) ** 2)[..., None]; gr = gr * (1 - .35 * lage[..., None] ** 2)
gr = np.where((s < .05 * (1.25 - v))[..., None], np.array([.38, .36, .16]), gr); gr = np.clip(gr, 0, 1) ** (1 / 1.45)
bi = np.dstack([gr, al.astype(float)]).reshape(L, ss, B, ss, 4).mean((1, 3)).astype(np.float32)
wi = bpy.data.images.new("wedel", B, L, alpha=True); wi.alpha_mode = "CHANNEL_PACKED"; wi.pixels.foreach_set(bi.ravel()); wi = bild(wi, "wedel", "PNG"); wi.alpha_mode = "CHANNEL_PACKED"
wm = bpy.data.materials.new("Wedel"); wm.use_nodes = True; wb = bsdf(wm); wb.inputs["Roughness"].default_value = .7; tn = wm.node_tree.nodes.new("ShaderNodeTexImage"); tn.image = wi
wm.node_tree.links.new(tn.outputs["Color"], wb.inputs["Base Color"]); wm.node_tree.links.new(tn.outputs["Alpha"], wb.inputs["Alpha"])
# Wedel im goldenen Winkel, oben steil, unten hängend, zur Spitze hin nach unten gebogen
rng = np.random.default_rng(4); VS, FS, UV, NO = [], [], [], []; zen = Vector((float(mitte[0]), float(mitte[1]), KRONE)); ANZ, SEG = 38, 9
for q in range(ANZ):
    t_ = q / (ANZ - 1); w = q * 2.39996 + rng.uniform(-.2, .2); hoch = math.radians(78 - 105 * t_ ** .85 + rng.uniform(-6, 6)); lang = 2.7 * rng.uniform(.88, 1.08) * (1 - .22 * (1 - t_) ** 2); bieg = math.radians(rng.uniform(62, 88)) * (1 - .35 * t_); dreh = rng.uniform(-.35, .35)
    p = zen + Vector((math.cos(w) * .02, math.sin(w) * .02, .16 * (1 - t_) - .08)); st_ = len(VS)
    for j in range(SEG + 1):
        k_ = j / SEG; e = hoch - bieg * k_ ** 1.5; vor = Vector((math.cos(w) * math.cos(e), math.sin(w) * math.cos(e), math.sin(e))); quer = Matrix.Rotation(dreh * (.4 + k_), 3, vor) @ Vector((-math.sin(w), math.cos(w), 0)); auf = quer.cross(vor) * -1
        if auf.z < 0 and e < 1.2: auf = -auf
        for sd in (-1, 0, 1):
            VS.append(p + quer * sd * .46 - auf * abs(sd) * .17); UV.append(((sd + 1) / 2, .004 + .992 * k_)); NO.append((auf * .55 + (VS[-1] - zen + Vector((0, 0, .5))).normalized() * .45 + quer * sd * .25).normalized())
        if j: FS += [(st_ + 3 * j - 3 + d, st_ + 3 * j - 2 + d, st_ + 3 * j + 1 + d, st_ + 3 * j + d) for d in (0, 1)]
        p = p + vor * lang / SEG
wme = bpy.data.meshes.new("Wedel"); wme.from_pydata(VS, [], FS); ul = wme.uv_layers.new(name=o.data.uv_layers[0].name).data
for l in wme.loops: ul[l.index].uv = UV[l.vertex_index]
wme.materials.append(wm); wme.polygons.foreach_set("use_smooth", [True] * len(FS)); wme.normals_split_custom_set_from_vertices(NO)
wo = bpy.data.objects.new("Wedel", wme); sc.collection.objects.link(wo); bpy.ops.object.select_all(action="DESELECT"); wo.select_set(True); o.select_set(True); bpy.context.view_layer.objects.active = o; bpy.ops.object.join(); o.name = o.data.name = "Palme"
bpy.ops.export_scene.gltf(filepath=os.path.abspath(ziel), export_format="GLB", use_selection=True, export_image_format="AUTO", export_yup=True)
print("FERTIG", len(o.data.polygons), [round(x, 2) for x in o.dimensions], os.path.getsize(ziel) // 1024, "KB")
