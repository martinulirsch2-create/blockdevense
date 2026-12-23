"""Tiere und Geist aus Meshy spieltauglich machen (nach tools/make_figure.py): Skelett mit den bisherigen Knochennamen, Gewichte,
verdrehte Köpfe gerade, Bewegungen aus dem alten Modell übertragen. Gangarten der Vierbeiner rechnet scripts/motion.gd.
blender -b --factory-startup --python tools/rig_animal.py -- FIGUR.blend NAME ALTMODELL.glb ZIEL.glb [PRUEFBILD.png]"""
import bpy, bmesh, sys, os, math, numpy as np
from mathutils import Vector, Matrix, Quaternion
a = sys.argv[sys.argv.index("--") + 1:]; quelle, name, altglb, ziel = a[:4]; bild = a[4] if len(a) > 4 else ""
def vier(hips, spine, neck, head, maul, fl, hl, tail=None, tail2=None, pf=None, ph=None, **k):   # fl/hl: (x, y, z oben), (z, y von, y bis) der Gelenke darunter
    b = [("hips", "", (0, *hips), (0, *spine)), ("spine", "hips", (0, *spine), (0, *neck)), ("neck", "spine", (0, *neck), (0, *head)), ("head", "neck", (0, *head), (0, *maul))]
    for s in "LR":
        for n, g, p, eltern in (("fl", fl, pf, "spine"), ("hl", hl, ph, "hips")):
            b += [(n + "_up." + s, eltern, g[0], n + "_low." + s), (n + "_low." + s, n + "_up." + s, g[1], n + "_paw." + s if p else "BODEN")]
            if p: b.append((n + "_paw." + s, n + "_low." + s, p, "BODEN"))
    if tail: b.append(("tail", "hips", (0, *tail[0]), (0, *tail[1])))
    if tail2: b.append(("tail2", "tail", (0, *tail2[0]), (0, *tail2[1])))
    return dict(b=b, **k)
def paare(l): return [((n + ".L", e + (".L" if e.endswith("1") or e in ("upperarm", "forearm", "thigh") else ""), h, t), (n + ".R", e + (".R" if e.endswith("1") or e in ("upperarm", "forearm", "thigh") else ""), h, t)) for n, e, h, t in l]
def flach(l): return [x for p in l for x in p]
TIER = {
 "wolf": vier((.42, .78), (.05, .80), (-.34, .80), (-.54, .86), (-.84, .74), ((.10, -.25, .62), (.36, -.42, -.05)), ((.10, .44, .64), (.36, .28, .70)), ((.62, .80), (.84, .25)), pf=(.12, -.55, -.10), ph=(.10, .40, .74), dreh=(("neck", -12), ("head", -24)), leer=("attack",), starr=[("tail", lambda x, y, z: (y > .73) | ((y > .60) & (z > .62)))]),
 "bear": vier((.48, .95), (.05, .95), (-.45, .98), (-.72, 1.0), (-1.03, .92), ((.24, -.30, .74), (.36, -.55, -.12)), ((.22, .55, .78), (.40, .38, .85)), leer=("attack",), dreh=(("neck", -12), ("head", -12))),
 "rat": vier((.15, .42), (-.18, .45), (-.58, .43), (-.76, .44), (-.94, .30), ((.09, -.48, .28), (.12, -.62, -.40)), ((.10, .08, .28), (.13, .05, .30)), ((.25, .28), (.55, .11)), ((.55, .11), (.94, .06)), leer=("attack",), starr=[("tail", lambda x, y, z: (y > .26) & (z < .32))], frei=("tail",)),
 "deer": vier((.55, .95), (.10, .97), (-.28, 1.02), (-.48, 1.27), (-.72, 1.15), ((.12, -.10, .78), (.42, -.25, .02)), ((.12, .55, .82), (.52, .55, .85)), ((.70, 1.08), (.81, 1.03)), pf=(.12, -.25, .02), ph=(.12, .52, .84), dreh=(("neck", -14), ("head", -26)), leer=("graze",), starr=[("head", lambda x, y, z: (z > 1.29) & (y < -.2))]),
 "sheep": vier((.41, .70), (.10, .70), (-.26, .74), (-.42, .84), (-.62, .70), ((.09, -.20, .44), (.21, -.36, -.08)), ((.09, .43, .44), (.28, .30, .55)), ((.59, .68), (.61, .26)), pf=(.07, -.36, -.08), ph=(.07, .28, .55), dreh=(("neck", -10), ("head", -26)), leer=("attack", "graze"), starr=[("tail", lambda x, y, z: (y > .56) & (z < .58))]),
 "chicken": dict(b=[("hips", "", (0, .03, .21), (0, -.05, .27)), ("neck", "hips", (0, -.06, .28), (0, -.085, .37)), ("head", "neck", (0, -.085, .37), (0, -.14, .385)), ("tail", "hips", (0, .07, .28), (0, .14, .25))]
    + flach(paare([("hl_up", "hips", (.036, .017, .14), "hl_low"), ("hl_low", "hl_up1", (.085, .0, .06), "BODEN")])), leer=("graze",), starr=[("tail", lambda x, y, z: (y > .08) & (z > .2))]),
 "hare": dict(b=[("hips", "", (0, .13, .24), (0, .02, .27)), ("spine", "hips", (0, .10, .26), (0, -.13, .27)), ("head", "spine", (0, -.165, .285), (0, -.26, .28)), ("ears", "head", (0, -.19, .36), (0, -.19, .49))]
    + flach(paare([("fl", "spine", (.045, -.078, .19), "BODEN"), ("thigh", "hips", (.085, .15, .20), "foot"), ("foot", "thigh", (.04, .10, .22), "ZEHEN")])), clips=("hop", "idle"), starr=[("ears", lambda x, y, z: z > .375)]),
 "spider": dict(b=[("body", "", (0, -.22, .42), (0, -.02, .42)), ("abdomen", "body", (0, -.02, .42), (0, .70, .5)), ("head", "body", (0, -.36, .42), (0, -.50, .40))]
    + flach(paare([("b1", "body", (.12, -.23, .42), (.24, -.44, .60)), ("b2", "b1", (.24, -.44, .60), (.35, -.82, .0)), ("a1", "body", (.16, -.13, .42), (.37, -.31, .62)), ("a2", "a1", (.37, -.31, .62), (.62, -.59, .0)),
        ("c1", "body", (.18, -.07, .42), (.45, -.07, .62)), ("c2", "c1", (.45, -.07, .62), (.83, -.10, .0)), ("d1", "body", (.19, .05, .42), (.265, .32, .74)), ("d2", "d1", (.265, .32, .74), (.33, .83, .0))])),
    clips=("attack", "idle", "walk"), bezug="idle", weg=lambda x, y, z: (abs(x) > .235) & ((abs(x) - .22) * .733 - (y - .02) * .68 > -.045) & ((abs(x) - .22) * .733 - (y - .02) * .68 < .095) & (y > .015),
    starr=[("abdomen", lambda x, y, z: (y > .02) & ((x / .245) ** 2 + ((y - .34) / .42) ** 2 + ((z - .59) / .235) ** 2 < 1.04))]),
 "wraith": dict(b=[("hips", "", (0, .02, 1.20), (0, .02, 1.50)), ("chest", "hips", (0, .02, 1.50), (0, .02, 1.80)), ("head", "chest", (0, .01, 1.83), (0, .0, 2.2)), ("tail1", "hips", (0, .02, .95), (0, .03, .5)), ("tail2", "tail1", (0, .03, .5), (0, .03, .1))]
    + flach(paare([("upperarm", "chest", (.21, .03, 1.75), (.36, .02, 1.48)), ("forearm", "upperarm", (.36, .02, 1.48), (.565, -.11, 1.33)), ("hand", "forearm", (.565, -.11, 1.33), (.60, -.14, 1.08))])), clips=("attack", "idle", "walk"), schwebt=True, starr=[("head", lambda x, y, z: (z > 1.88) & (abs(x) < .2))]),
}[name]
bpy.ops.wm.open_mainfile(filepath=quelle); sc = bpy.context.scene; ob = bpy.data.objects["Figur"]; me = ob.data
if "weg" in TIER:
    bm = bmesh.new(); bm.from_mesh(me); weg = [v for v in bm.verts if TIER["weg"](*v.co)]; print("WEG", len(weg)); bmesh.ops.delete(bm, geom=weg, context="VERTS"); bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=60); bm.to_mesh(me); bm.free()
def ecken(): q = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", q); return q.reshape(-1, 3)
P = ecken(); H = P[:, 2].max()
def stelle(p, s):   # Gelenk: (|x|, y, z) fest oder (z, y von, y bis): Mitte des Beins in dieser Höhe
    if p[1] < p[2] and p[0] >= 0 and TIER.get("b") and len(p) == 3 and p in schnitt:
        for r in (.012, .025, .05):
            q = P[(np.abs(P[:, 2] - p[0]) < r * H) & (P[:, 1] > p[1]) & (P[:, 1] < p[2]) & (P[:, 0] * s > .01 * H)]
            if len(q) > 5: return Vector(((q[:, 0].min() + q[:, 0].max()) / 2, (q[:, 1].min() + q[:, 1].max()) / 2, p[0]))
        raise SystemExit("kein Bein bei %s" % (p,))
    return Vector((p[0] * s, p[1], p[2]))
schnitt = {h for n, e, h, t in TIER["b"] if n[:-2] in ("fl_low", "hl_low", "fl_paw", "hl_paw", "foot")}
kopf = {n: stelle(h, -1 if n.endswith(".R") else 1) for n, e, h, t in TIER["b"]}
ar = bpy.data.objects.new("Skelett", bpy.data.armatures.new("Skelett")); sc.collection.objects.link(ar); [o.select_set(False) for o in bpy.data.objects]; bpy.context.view_layer.objects.active = ar; ar.select_set(True); bpy.ops.object.mode_set(mode="EDIT"); eb = ar.data.edit_bones
for n, e, h, t in TIER["b"]:
    sd = n[-2:] if n.endswith((".L", ".R")) else ""; s = -1 if sd == ".R" else 1; k = kopf[n]
    if t == "BODEN":
        q = P[(P[:, 2] < .03 * H) & (np.linalg.norm(P[:, :2] - np.array(k)[:2], axis=1) < .16 * H) & (P[:, 0] * s > 0)]; t = Vector((*q[:, :2].mean(0), .01 * H)) if len(q) else Vector((k.x, k.y, 0))
    elif t == "ZEHEN": t = k + Vector((0, -.09, -.025))
    elif isinstance(t, str): t = kopf[t if t in kopf else t + sd]
    else: t = Vector((t[0] * s, t[1], t[2]))
    b = eb.new(n); b.head = k; b.tail = t
    e = e if not sd or e in eb else (e if e + sd in eb else e[:-3 + 0])
    if e: b.parent = eb.get(e) or eb.get(e.replace("1.", ".")) or eb[e + sd]
    b.align_roll(Vector((0, -1, 0)) if abs((b.tail - b.head).normalized().y) < .8 else Vector((0, 0, 1)))
bpy.ops.object.mode_set(mode="OBJECT"); print("KNOCHEN", " ".join("%s<%s(%.2f,%.2f,%.2f)" % (b.name, b.parent.name if b.parent else "", *b.head_local) for b in ar.data.bones))
ob.select_set(True); bpy.context.view_layer.objects.active = ar; bpy.ops.object.parent_set(type="ARMATURE_AUTO"); B = [b.name for b in ar.data.bones]; I = {b: i for i, b in enumerate(B)}
W = np.zeros((len(me.vertices), len(B))); ix = [I[g.name] for g in ob.vertex_groups]
for v in me.vertices:
    for g in v.groups: W[v.index, ix[g.group]] = g.weight
def schreiben(W):
    ob.vertex_groups.clear(); k = np.argsort(-W, 1)[:, :4]; q = np.take_along_axis(W, k, 1); q /= np.maximum(q.sum(1, keepdims=True), 1e-9); gr = [ob.vertex_groups.new(name=n) for n in B]
    for i in range(len(W)):
        for b, w in zip(k[i], q[i]):
            if w > .004: gr[b].add([i], float(w), "REPLACE")
hd = np.array([ar.data.bones[b].head_local for b in B]); tl = np.array([ar.data.bones[b].tail_local for b in B])
def abst(p): d = tl - hd; t = np.clip(((p[:, None] - hd) * d).sum(2) / (d * d).sum(1), 0, 1); return np.linalg.norm(p[:, None] - hd - t[..., None] * d, axis=2)
los = np.where(W.sum(1) < .01)[0]; print("RIG ohne Gewicht", len(los), "von", len(W))
if len(los): W[los] = 0; W[los, abst(P[los]).argmin(1)] = 1
W /= W.sum(1, keepdims=True)
for b, f in TIER.get("starr", ()):
    if b == "tail" and "tail2" in I: m = f(*P.T); u = np.clip((P[:, 1] - .50) / .1, 0, 1)[m]; W[m] = 0; W[m, I["tail"]] = 1 - u; W[m, I["tail2"]] = u; continue
    m = f(*P.T); W[m] = 0; W[m, I[b]] = 1
e = np.empty(len(me.edges) * 2, np.int64); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2); _, wo = np.unique(np.round(P / 1e-5).astype(np.int64), axis=0, return_inverse=True); wo = wo.ravel(); nw = wo.max() + 1
z = np.zeros((nw, len(B))); c = np.zeros(nw); np.add.at(z, wo, W); np.add.at(c, wo, 1); z /= c[:, None]; E = np.unique(np.sort(wo[e], 1), axis=0); E = E[E[:, 0] != E[:, 1]]
for _ in range(4):
    q = z.copy(); c = np.ones(nw); np.add.at(q, E[:, 0], z[E[:, 1]]); np.add.at(q, E[:, 1], z[E[:, 0]]); np.add.at(c, E[:, 0], 1); np.add.at(c, E[:, 1], 1); z = q / c[:, None]
W = z[wo]; schreiben(W)
def netz(): d = bpy.context.evaluated_depsgraph_get(); q = np.empty(len(me.vertices) * 3, np.float32); ob.evaluated_get(d).data.vertices.foreach_get("co", q); return q.reshape(-1, 3)
for pb in ar.pose.bones: pb.rotation_mode = "QUATERNION"
if "dreh" in TIER:   # Kopf und Hals geradestellen und als Grundform übernehmen
    for b, g in TIER["dreh"]: r = ar.data.bones[b].matrix_local.to_3x3(); ar.pose.bones[b].rotation_quaternion = Quaternion(r.inverted() @ Vector((0, 0, 1)), math.radians(g))
    bpy.context.view_layer.update(); q = netz().copy(); me.vertices.foreach_set("co", q.ravel()); me.update(); bpy.context.view_layer.objects.active = ar; bpy.ops.object.mode_set(mode="POSE"); bpy.ops.pose.select_all(action="SELECT"); bpy.ops.pose.armature_apply(selected=False); bpy.ops.object.mode_set(mode="OBJECT"); P = ecken()
ar.animation_data_create(); fps0 = sc.render.fps; vor = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=altglb); neu = [o for o in bpy.data.objects if o not in vor]; alt = next(o for o in neu if o.type == "ARMATURE"); fps = sc.render.fps; quellen = {x.name: x for x in bpy.data.actions}; alt.animation_data_create()
rot = lambda M: M.to_quaternion(); mo = alt.matrix_world.copy(); X = [b for b in B if b in alt.data.bones]; rA = {k: rot(mo @ alt.data.bones[k].matrix_local) for k in X}; rZ = {k: rot(ar.data.bones[k].matrix_local) for k in B}; w0 = B[0]
kb = ar.data.bones[w0].head_local.z / (mo @ alt.data.bones[w0].head_local).z; clips = []; sc.render.fps = 24
def setz(ad, ac): ad.action = ac; ad.action_slot = ac.slots[0] if ac and ac.slots else None
if "bezug" in TIER:   # alte Grundstellung passt nicht: Ausschläge gegen das erste Bild dieser Bewegung messen
    setz(alt.animation_data, quellen[TIER["bezug"]]); sc.frame_set(0); rA = {k: rot(mo @ alt.pose.bones[k].matrix) for k in X}
for n in TIER.get("clips", ()):
    ac = quellen[n]; setz(alt.animation_data, ac); T = ac.frame_range[1] / fps; N = max(2, round(T * 24)); posen = []; last = {}; hoch = []
    for f in range(N + 1):
        t = f / N * T * fps; sc.frame_set(int(t), subframe=t % 1); G = {k: rot(mo @ alt.pose.bones[k].matrix) @ rA[k].inverted() @ rZ[k] for k in X}; po = {}
        for k in B:
            p = ar.data.bones[k].parent; r = rZ[p.name].inverted() @ rZ[k] if p else rZ[k]
            if k not in G: G[k] = G[p.name] @ r
            q = (r.inverted() @ (G[p.name].inverted() @ G[k] if p else G[k])).normalized()
            if k in last and last[k].dot(q) < 0: q.negate()
            last[k] = q; po[k] = q
        posen.append((po, (mo @ alt.pose.bones[w0].head - mo @ alt.data.bones[w0].head_local) * kb))
    ar.animation_data.action = None
    for po, d in posen:
        for k, q in po.items(): ar.pose.bones[k].rotation_quaternion = q
        ar.pose.bones[w0].location = rZ[w0].inverted() @ d; bpy.context.view_layer.update(); hoch.append(float(np.sort(netz()[:, 2])[8]))
    hoch = np.array(hoch); hoch[:] = 0 if TIER.get("schwebt") else (hoch if n == "death" else hoch.min()); na = bpy.data.actions.new(n + "_"); ar.animation_data.action = na
    for f, (po, d) in enumerate(posen):
        for k, q in po.items(): ar.pose.bones[k].rotation_quaternion = q; ar.pose.bones[k].keyframe_insert("rotation_quaternion", frame=f)
        ar.pose.bones[w0].location = rZ[w0].inverted() @ (d - Vector((0, 0, hoch[f]))); ar.pose.bones[w0].keyframe_insert("location", frame=f)
    clips.append((na, n, N)); print("CLIP", n, round(T, 2), "Boden", hoch.min().round(3), hoch.max().round(3))
for pb in ar.pose.bones: pb.rotation_quaternion = Quaternion(); pb.location = (0, 0, 0)
for n in TIER.get("leer", ()) + (("idle", "walk") if "idle" not in TIER.get("clips", ()) else ()):   # Platzhalter: motion.gd rechnet diese Bewegungen, wenn es sie gibt
    na = bpy.data.actions.new(n + "_"); ar.animation_data.action = na; pb = ar.pose.bones[w0]; pb.keyframe_insert("rotation_quaternion", frame=0); pb.keyframe_insert("rotation_quaternion", frame=24); clips.append((na, n, 24))
for o in neu: bpy.data.objects.remove(o)
for x in list(quellen.values()): bpy.data.actions.remove(x)
for ac, n, N in clips: ac.name = n
if bild:
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = "ORTHO"; G = max(np.ptp(P[:, i]) for i in range(3)); cam.data.ortho_scale = G * 1.25
    su = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); su.data.energy = 3; su.rotation_euler = (.8, .2, .5); sc.collection.objects.link(su); w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .6, .7, 1)
    sc.render.engine = "BLENDER_EEVEE"; sc.eevee.taa_render_samples = 8; sc.render.resolution_x = sc.render.resolution_y = 400; sc.view_settings.view_transform = "Standard"; teile = []
    def foto(win, kipp=0.0):
        r = Matrix.Rotation(win, 3, "Z") @ Matrix.Rotation(-kipp, 3, "X") @ Vector((0, -6, 0)); cam.location = r + Vector((0, 0, H * .5)); cam.rotation_euler = (math.pi / 2 - kipp, 0, win); sc.render.filepath = bild[:-4] + "_t.png"; bpy.ops.render.render(write_still=True)
        i = bpy.data.images.load(sc.render.filepath); x = np.array(i.pixels[:], np.float32).reshape(400, 400, 4); bpy.data.images.remove(i); teile.append(x)
    ar.animation_data.action = None; foto(0); foto(math.pi / 2); foto(.7, .3)
    for b, g in (("fl_up.L", 30), ("hl_up.R", 30), ("fl_low.L", -40), ("hl_low.R", -40), ("neck", 30), ("head", 15), ("tail", 25)):   # Probestellung der Vierbeiner
        if b in B and not TIER.get("clips", ())[1:]: ar.pose.bones[b].rotation_quaternion = Quaternion(ar.data.bones[b].matrix_local.to_3x3().inverted() @ Vector((1, 0, 0)), math.radians(g))
    foto(math.pi / 2); foto(.7, .3); foto(.7 + math.pi, .3)
    for ac, n, N in clips:
        if n in TIER.get("clips", ()):
            setz(ar.animation_data, ac)
            for t in (.25, .5, .9): sc.frame_set(round(t * N)); foto(.9, .2)
    sp = 6; zz = math.ceil(len(teile) / sp); aus = np.ones((zz * 400, sp * 400, 4), np.float32)
    for i, x in enumerate(teile): r, c = zz - 1 - i // sp, i % sp; aus[r * 400:r * 400 + 400, c * 400:c * 400 + 400] = x
    im = bpy.data.images.new("a", sp * 400, zz * 400); im.pixels.foreach_set(aus.ravel()); im.file_format = "PNG"; im.filepath_raw = bild; im.save(); bpy.data.objects.remove(cam); bpy.data.objects.remove(su)
ar.animation_data.action = None
for pb in ar.pose.bones: pb.rotation_quaternion = Quaternion(); pb.location = (0, 0, 0)
sc.frame_set(0)
for o in bpy.data.objects: o.select_set(o in (ar, ob))
bpy.ops.export_scene.gltf(filepath=ziel, export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=88, export_animation_mode="ACTIONS", export_force_sampling=True, export_yup=True); print("FERTIG", name, os.path.getsize(ziel) // 1024, "KB")
