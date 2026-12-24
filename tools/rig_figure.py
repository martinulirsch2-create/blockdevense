"""Figur aus Meshy spieltauglich machen, Teil 2: Skelett mit unseren Knochennamen, Gewichte, halb geschlossene Fäuste
und die Bewegungen des Orks (Mixamo-Skelett in orc_rage.glb) auf die eigenen Körpermaße übertragen.
blender -b --factory-startup --python tools/rig_figure.py -- FIGUR.blend NAME ZIEL.glb [PRUEFBILD.png]"""
import bpy, sys, math, numpy as np
from mathutils import Vector, Matrix, Quaternion
a = sys.argv[sys.argv.index("--") + 1:]; quelle, name, ziel = a[:3]; bild = a[3] if len(a) > 3 else ""
# Gelenke in Metern (links = +X, y wird aus der Körpermitte bestimmt)
# n: Knochennamen, faust: Grad je Fingerglied, kb: halbe Breite, bis zu der alles über dem Kopfgelenk zum Kopf gehört,
# starr: [(Knochen, Bedingung(x, y, z))] für Köcher, Bart, Umhang
FEIND = ("chest", "upperarm", "forearm", "hand", "thigh", "shin"); GANG = {"Walking": "walk", "Running": "run", "Dead": "dead"}   # Angriffe rechnet scripts/motion.gd je Figur (STYLES)
FIG = {
 "orc_archer": dict(n=FEIND, hips=.95, back=(1.04, 1.13, 1.23), neck=1.42, head=1.49, top=1.75, clav=(.035, 1.37), sh=(.20, 1.35), el=(.325, 1.14), wr=(.465, .94), tip=(.51, .765), th=(.11, .90), kn=(.20, .47), an=(.30, .10),
    faust=60, clips=GANG, starr=[("chest", lambda x, y, z: (y > .105) & (z > 1.0) & (x < .02))]),
 "orc_brawler": dict(n=FEIND, hips=1.05, back=(1.18, 1.33, 1.47), neck=1.62, head=1.68, top=1.9, clav=(.05, 1.58), sh=(.325, 1.55), el=(.42, 1.225), wr=(.53, .98), tip=(.555, .785), th=(.165, .98), kn=(.235, .60), an=(.31, .13),
    faust=50, clips={"Walking": "walk", "Running": "run", "RunFast": "sprint", "Attack": "attack", "Skill_01": "rage", "Dead": "dead"}, mehr=("assets/models/orc.glb", {"carry": "carry"}), kb=.2,
    starr=[(("clavicle.R", "upperarm.R"), lambda x, y, z: (x < -.235) & (z > 1.40))]),
 "troll": dict(n=FEIND, hips=1.13, back=(1.35, 1.58, 1.80), neck=2.0, head=2.08, top=2.5, clav=(.06, 2.05), sh=(.43, 2.05), el=(.73, 1.56), wr=(.935, 1.15), tip=(.98, .74), th=(.27, 1.05), kn=(.41, .56), an=(.53, .23),
    faust=40, clips=GANG, kb=.26, starr=[("chest", lambda x, y, z: (y > .10) & (z > 1.9))]),
 "golem": dict(n=FEIND, hips=1.65, back=(1.88, 2.14, 2.42), neck=2.74, head=2.82, top=3.16, clav=(.10, 2.74), sh=(.68, 2.72), el=(.90, 2.25), wr=(1.04, 1.70), tip=(1.05, 1.30), th=(.37, 1.52), kn=(.51, .95), an=(.66, .31),
    faust=0, clips=GANG, kb=.2, starr=[("chest", lambda x, y, z: (abs(x) > .2) & (abs(x) < .62) & (z > 2.85))]),
 "cultist": dict(n=FEIND, hips=1.0, back=(1.10, 1.21, 1.32), neck=1.54, head=1.61, top=1.88, clav=(.035, 1.49), sh=(.19, 1.47), el=(.34, 1.25), wr=(.45, 1.055), tip=(.495, .885), th=(.11, .95), kn=(.195, .50), an=(.30, .11),
    faust=70, clips=GANG, starr=[("head", lambda x, y, z: (y < -.095) & (z > 1.47) & (abs(x) < .10))]),
 "witch": dict(n=FEIND, hips=.98, back=(1.06, 1.16, 1.27), neck=1.45, head=1.52, top=1.85, clav=(.03, 1.42), sh=(.165, 1.41), el=(.345, 1.15), wr=(.46, .97), tip=(.52, .82), th=(.09, .93), kn=(.105, .47), an=(.115, .11),
    faust=70, clips=GANG, kb=.4),
 "skeleton": dict(n=FEIND, hips=.98, back=(1.06, 1.15, 1.26), neck=1.49, head=1.55, top=1.78, clav=(.03, 1.45), sh=(.195, 1.44), el=(.35, 1.13), wr=(.467, .93), tip=(.51, .76), th=(.13, .93), kn=(.205, .555), an=(.32, .12),
    faust=75, clips=GANG, starr=[("head", lambda x, y, z: (z > 1.525) & (abs(x) < .13))]),
 "skeleton_small": dict(n=FEIND, hips=1.05, back=(1.15, 1.25, 1.36), neck=1.49, head=1.56, top=1.78, clav=(.03, 1.50), sh=(.215, 1.48), el=(.315, 1.24), wr=(.455, .99), tip=(.50, .79), th=(.17, 1.0), kn=(.245, .565), an=(.315, .115),
    faust=60, clips=GANG),
 "dark_knight": dict(n=FEIND, hips=1.2, back=(1.32, 1.45, 1.58), neck=1.80, head=1.87, top=2.25, clav=(.045, 1.72), sh=(.275, 1.70), el=(.40, 1.41), wr=(.525, 1.175), tip=(.54, .945), th=(.15, 1.10), kn=(.285, .63), an=(.385, .14),
    faust=65, clips=GANG, kb=.2, starr=[("head", lambda x, y, z: (y > .13) & (z > 1.78) & (abs(x) < .22))]),
 "orc_chief": dict(n=FEIND, hips=1.18, back=(1.36, 1.58, 1.80), neck=2.05, head=2.15, top=2.5, clav=(.06, 2.05), sh=(.42, 2.03), el=(.60, 1.70), wr=(.80, 1.33), tip=(.83, 1.05), th=(.24, 1.08), kn=(.36, .74), an=(.49, .20),
    faust=45, clips=GANG, kb=.2),
 "player": dict(n=("spine03", "upperarm01", "lowerarm01", "wrist", "upperleg01", "lowerleg01"), hips=.98, back=(1.07, 1.17, 1.28), neck=1.49, head=1.57, top=1.8,
    clav=(.03, 1.44), sh=(.185, 1.43), el=(.31, 1.19), wr=(.435, .985), tip=(.50, .83), th=(.10, .93), kn=(.195, .52), an=(.27, .10), faust=75,
    clips={"Walking": "walk", "Running": "run", "Dead": "dead"}),
 "dwarf": dict(n=("chest", "upperarm", "forearm", "hand", "thigh", "shin"), hips=.66, back=(.75, .84, .93), neck=1.13, head=1.18, top=1.45,
    clav=(.04, 1.10), sh=(.25, 1.07), el=(.385, .875), wr=(.465, .67), tip=(.485, .53), th=(.13, .60), kn=(.215, .345), an=(.26, .11), faust=80,
    clips={"Walking": "walk", "Running": "run", "RunFast": "sprint", "Attack": "attack", "Skill_01": "rage", "Dead": "dead"}),
}
# Arbeiter: Höhe, Kinn (Kopfgelenk), dann Schulter, Ellbogen, Handgelenk, Fingerspitze, Knie, Knöchel (x, z in Metern); der Rumpf folgt aus der Höhe
for k_, H_, ki, *g_ in (
 ("lumber", 1.75, 1.50, (.19, 1.365), (.29, 1.15), (.40, .94), (.425, .76), (.195, .49), (.29, .10)),
 ("stone", 1.75, 1.50, (.20, 1.36), (.35, 1.155), (.47, .955), (.525, .79), (.205, .49), (.27, .105)),
 ("farmer", 1.68, 1.44, (.155, 1.335), (.265, 1.10), (.355, .90), (.385, .75), (.17, .47), (.24, .10)),
 ("idle", 1.72, 1.46, (.175, 1.37), (.29, 1.085), (.365, .885), (.405, .72), (.17, .49), (.225, .10)),
 ("beggar", 1.78, 1.50, (.205, 1.39), (.31, 1.17), (.43, .945), (.485, .78), (.185, .485), (.28, .105)),
 ("mason", 1.72, 1.46, (.19, 1.355), (.345, 1.125), (.425, .945), (.46, .775), (.195, .48), (.255, .10)),
 ("chef", 1.70, 1.45, (.205, 1.315), (.37, 1.085), (.47, .90), (.505, .74), (.20, .46), (.275, .11)),
 ("angler", 1.70, 1.44, (.183, 1.33), (.285, 1.07), (.38, .895), (.405, .73), (.175, .46), (.235, .10)),
 ("warrior", 1.78, 1.53, (.205, 1.40), (.34, 1.15), (.44, .93), (.465, .77), (.195, .51), (.285, .10)),
 ("hunter", 1.76, 1.52, (.185, 1.39), (.345, 1.165), (.435, .955), (.465, .79), (.175, .51), (.245, .10)),
 ("sawyer", 1.80, 1.56, (.187, 1.395), (.31, 1.18), (.405, .965), (.45, .80), (.195, .515), (.28, .10)),
 ("fletcher", 1.67, 1.43, (.15, 1.305), (.275, 1.075), (.35, .89), (.40, .75), (.18, .46), (.235, .09)),
 ("archer", 1.76, 1.51, (.19, 1.385), (.33, 1.145), (.40, .935), (.445, .77), (.20, .50), (.275, .10)),
 ("coal", 1.72, 1.49, (.19, 1.36), (.31, 1.14), (.38, .905), (.40, .73), (.18, .475), (.265, .10)),
 ("black_market", 1.78, 1.53, (.195, 1.40), (.315, 1.20), (.44, 1.02), (.50, .85), (.17, .50), (.255, .10)),
 ("trader", 1.74, 1.51, (.23, 1.36), (.375, 1.185), (.54, 1.015), (.59, .84), (.215, .46), (.305, .10)),
 ("knight", 1.86, 1.61, (.20, 1.485), (.36, 1.25), (.463, 1.04), (.50, .83), (.23, .53), (.32, .10)),
 ("healer", 1.68, 1.42, (.17, 1.37), (.28, 1.10), (.385, .92), (.445, .783), (.165, .39), (.24, .09)),
 ("tax", 1.80, 1.57, (.20, 1.42), (.29, 1.24), (.445, 1.03), (.50, .876), (.125, .52), (.16, .10)),
    ("king", 1.85, 1.57, (.20, 1.44), (.37, 1.20), (.487, .99), (.54, .815), (.213, .515), (.318, .10))):
    FIG[k_ if k_ in ("black_market", "trader", "king") else "worker_" + k_] = dict(n=FIG["player"]["n"], hips=.543 * H_, back=(.595 * H_, .65 * H_, .71 * H_), neck=ki - .07, head=ki, top=H_, clav=(.03, .80 * H_), th=(.057 * H_, .52 * H_),
        faust=75, clips=GANG, **dict(zip(("sh", "el", "wr", "tip", "kn", "an"), g_)), **({"kb": .3} if k_ == "angler" else {}))
FIG["beggar"] = dict(FIG["worker_beggar"], clips=FIG["player"]["clips"])   # Spieler am Anfang
FIG = FIG[name]
bpy.ops.wm.open_mainfile(filepath=quelle)
sc = bpy.context.scene; ob = bpy.data.objects["Figur"]; H = FIG["top"]; me = ob.data
P = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", P); P = P.reshape(-1, 3)
def tiefe(x, z, r=.05):   # Körpermitte in y an dieser Stelle
    q = P[np.hypot(P[:, 0] - x, P[:, 2] - z) < r * H / 1.8]
    return float((q[:, 1].min() + q[:, 1].max()) / 2) if len(q) else 0.0
def V(x, z, dy=0.0): return Vector((x, tiefe(x, z) + dy, z))
N = FIG["n"]; ar = bpy.data.objects.new("Skelett", bpy.data.armatures.new("Skelett")); sc.collection.objects.link(ar)
bpy.context.view_layer.objects.active = ar; ob.select_set(False); ar.select_set(True); bpy.ops.object.mode_set(mode="EDIT")
eb = ar.data.edit_bones
def kn(n, h, t, par=None):
    b = eb.new(n); b.head = h; b.tail = t; b.parent = eb.get(par) if par else None; b.align_roll(Vector((0, -1, 0)) if abs((t - h).normalized().y) < .8 else Vector((0, 0, 1))); return b
mid = tiefe(0, FIG["hips"]) * .5; z = [FIG["hips"], *FIG["back"], FIG["neck"], FIG["head"], FIG["top"]]
pts = [Vector((0, mid + (.01 if i in (4,) else 0), q)) for i, q in enumerate(z)]; pts[4].y = tiefe(0, FIG["neck"]) * .6 + .02; pts[5].y = tiefe(0, FIG["head"]) * .6 + .01; pts[6].y = pts[5].y
for i, n in enumerate(["hips", "back01", "back02", N[0], "neck", "head"]): kn(n, pts[i], pts[i + 1], ["", "hips", "back01", "back02", N[0], "neck"][i])
for sd, s in ((".L", 1), (".R", -1)):
    j = {k: V(s * FIG[k][0], FIG[k][1]) for k in ("clav", "sh", "el", "wr", "tip", "th", "kn", "an")}
    j["clav"].y = pts[3].y; j["el"].y += .012; j["kn"].y -= .012
    kn("clavicle" + sd, j["clav"], j["sh"], N[0]); kn(N[1] + sd, j["sh"], j["el"], "clavicle" + sd); kn(N[2] + sd, j["el"], j["wr"], N[1] + sd)
    kn(N[3] + sd, j["wr"], j["wr"].lerp(j["tip"], .5), N[2] + sd)
    kn("f1" + sd, j["wr"].lerp(j["tip"], .48), j["wr"].lerp(j["tip"], .72), N[3] + sd); kn("f2" + sd, j["wr"].lerp(j["tip"], .72), j["tip"], "f1" + sd)
    kn(N[4] + sd, j["th"], j["kn"], "hips"); kn(N[5] + sd, j["kn"], j["an"], N[4] + sd); fu = Vector((j["an"].x, P[(np.abs(P[:, 0] - j["an"].x) < .06) & (P[:, 2] < .1 * H)][:, 1].min(), .03)); kn("foot" + sd, j["an"], fu, N[5] + sd)
bpy.ops.object.mode_set(mode="OBJECT")
# Gewichte: Blenders Wärmeverfahren, danach glätten und auf 4 Knochen begrenzen
ob.select_set(True); bpy.context.view_layer.objects.active = ar; bpy.ops.object.parent_set(type="ARMATURE_AUTO")
B = [b.name for b in ar.data.bones]
def lesen():
    W = np.zeros((len(me.vertices), len(B))); ix = [B.index(g.name) for g in ob.vertex_groups]
    for v in me.vertices:
        for g in v.groups: W[v.index, ix[g.group]] = g.weight
    return W
def schreiben(W):
    ob.vertex_groups.clear(); k = np.argsort(-W, 1)[:, :4]; q = np.take_along_axis(W, k, 1); q /= np.maximum(q.sum(1, keepdims=True), 1e-9)
    gr = [ob.vertex_groups.new(name=n) for n in B]
    for i in range(len(W)):
        for b, w in zip(k[i], q[i]):
            if w > .004: gr[b].add([i], float(w), "REPLACE")
W = lesen(); s = W.sum(1); print("RIG ohne Gewicht", int((s < .01).sum()), "von", len(W))
hd = np.array([ar.data.bones[b].head_local for b in B]); tl = np.array([ar.data.bones[b].tail_local for b in B])
def abst(p):
    d = tl - hd; t = np.clip(((p[:, None] - hd) * d).sum(2) / (d * d).sum(1), 0, 1); return np.linalg.norm(p[:, None] - hd - t[..., None] * d, axis=2)
los = np.where(s < .01)[0]
if len(los): W[los] = 0; W[los, abst(P[los]).argmin(1)] = 1
W /= W.sum(1, keepdims=True); L = P[:, 0] > 0; I = {b: i for i, b in enumerate(B)}
# Bart, Haar und Helm über dem Kopfgelenk gehören zum Kopf; Finger nur unterhalb des Handgelenks
kopf = P[:, 2] > FIG["head"] + .03; arm = np.abs(P[:, 0]) > FIG.get("kb", FIG["sh"][0] * .8)
m = kopf & ~arm; W[m] = 0; W[m, I["head"]] = 1
for b, f in FIG.get("starr", ()): m = f(*P.T); W[m] = 0; b = (b,) if isinstance(b, str) else b; W[np.ix_(m, [I[q] for q in b])] = 1 / len(b)   # mehrere Knochen: Platte bewegt sich zwischen ihnen, ohne sich zu dehnen
e = np.empty(len(me.edges) * 2, np.int64); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
_, wo = np.unique(np.round(P / 1e-5).astype(np.int64), axis=0, return_inverse=True); wo = wo.ravel(); nw = wo.max() + 1
def glatt(W, n, maske=None):   # Ecken an derselben Stelle (UV-Nähte) bleiben zusammen
    z = np.zeros((nw, len(B))); c = np.zeros(nw); np.add.at(z, wo, W); np.add.at(c, wo, 1); z /= c[:, None]; E = np.unique(np.sort(wo[e], 1), axis=0); E = E[E[:, 0] != E[:, 1]]
    for _ in range(n):
        q = z.copy(); c = np.ones(nw); np.add.at(q, E[:, 0], z[E[:, 1]]); np.add.at(q, E[:, 1], z[E[:, 0]]); np.add.at(c, E[:, 0], 1); np.add.at(c, E[:, 1], 1); z = q / c[:, None]
    return z[wo]
W = glatt(W, 3); schreiben(W)
# Fäuste: Finger einrollen und die Haltung als Grundform übernehmen, dann die Fingerknochen wieder entfernen
bpy.context.view_layer.objects.active = ar
for sd, s in ((".L", 1), (".R", -1)):
    for n, f in (("f1", 1.0), ("f2", 1.1)):
        b = ar.data.bones[n + sd]; pb = ar.pose.bones[n + sd]; pb.rotation_mode = "QUATERNION"
        ax = b.matrix_local.to_3x3().inverted() @ Vector((0, 1, 0)); pb.rotation_quaternion = Quaternion(ax, math.radians(s * FIG["faust"] * f))
dg = bpy.context.evaluated_depsgraph_get(); dg.update(); ev = ob.evaluated_get(dg); Q = np.empty(len(me.vertices) * 3, np.float32); ev.data.vertices.foreach_get("co", Q); hand = W[:, [I[n + sd] for n in ("f1", "f2") for sd in (".L", ".R")]].sum(1) > .001
P2 = P.copy(); P2[hand] = Q.reshape(-1, 3)[hand]; me.vertices.foreach_set("co", P2.ravel()); me.update(); P = P2
for sd in (".L", ".R"):
    for n in ("f1", "f2"): W[:, I[N[3] + sd]] += W[:, I[n + sd]]; W[:, I[n + sd]] = 0
ob.select_set(False); ar.select_set(True); bpy.ops.object.mode_set(mode="EDIT")
for sd in (".L", ".R"):
    for n in ("f1", "f2"): eb = ar.data.edit_bones; eb.remove(eb[n + sd])
bpy.ops.object.mode_set(mode="OBJECT")
alt = B; B = [b.name for b in ar.data.bones]; W = W[:, [alt.index(b) for b in B]]; schreiben(W); I = {b: i for i, b in enumerate(B)}
# Bewegungen übertragen
clips = []
for datei, liste in [("assets/models/orc_rage.glb", FIG["clips"])] + ([FIG["mehr"]] if "mehr" in FIG else []):
    vor = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=datei); neu = [o for o in bpy.data.objects if o not in vor]; ork = next(o for o in neu if o.type == "ARMATURE")
    X = {"hips": "Hips", "back01": "Spine", "back02": "Spine1", N[0]: "Spine2", "neck": "Neck", "head": "Head"}
    for sd, S_ in ((".L", "Left"), (".R", "Right")): X.update({"clavicle" + sd: S_ + "Shoulder", N[1] + sd: S_ + "Arm", N[2] + sd: S_ + "ForeArm", N[3] + sd: S_ + "Hand", N[4] + sd: S_ + "UpLeg", N[5] + sd: S_ + "Leg", "foot" + sd: S_ + "Foot"})
    X = {k: "mixamorig:" + v for k, v in X.items()} if "rage" in datei else {k: k for k in X}; mo = ork.matrix_world.copy(); so = mo.to_scale().x
    rot = lambda M: M.to_quaternion()
    rO = {k: rot(mo @ ork.data.bones[v].matrix_local) for k, v in X.items()}; rZ = {k: rot(ar.data.bones[k].matrix_local) for k in X}
    kO = lambda n: mo @ ork.data.bones[X[n]].head_local; kZ = lambda n: ar.data.bones[n].head_local
    A = {}
    for k in X: A[k] = Quaternion()
    for sd in (".L", ".R"):   # Arme und Beine: Ruherichtung des Orks angleichen (Gelenk zu Gelenk)
        for k, f in ((N[1], N[2]), (N[2], N[3]), (N[4], N[5]), (N[5], "foot")): A[k + sd] = (kZ(f + sd) - kZ(k + sd)).rotation_difference(kO(f + sd) - kO(k + sd))
        A[N[3] + sd] = A[N[2] + sd]
    kb = (kO("hips").z - kO("foot.L").z) ; kb = (kZ("hips").z - kZ("foot.L").z) / kb
    ord_ = [b.name for b in ar.data.bones]
    for pb in ar.pose.bones: pb.rotation_mode = "QUATERNION"
    ar.animation_data_create(); ork.animation_data_create(); quellen = {x.name: x for x in bpy.data.actions if x not in [c[0] for c in clips]}; fps = sc.render.fps
    def setz(ad, ac): ad.action = ac; ad.action_slot = ac.slots[0] if ac.slots else None
    def netz():
        d = bpy.context.evaluated_depsgraph_get(); q = np.empty(len(me.vertices) * 3, np.float32); ob.evaluated_get(d).data.vertices.foreach_get("co", q); return q.reshape(-1, 3)
    sc.render.fps = 24
    for von, nach in liste.items():
        ac = quellen[von]; setz(ork.animation_data, ac); T = ac.frame_range[1] / fps; n = max(2, round(T * 24)); posen = []; last = {}
        for f in range(n + 1):
            t = f / n * T * fps; sc.frame_set(int(t), subframe=t % 1); po = {}
            G = {k: rot(mo @ ork.pose.bones[v].matrix) @ rO[k].inverted() @ A[k] @ rZ[k] for k, v in X.items()}
            for k in ord_:
                p = ar.data.bones[k].parent; r = rZ[p.name].inverted() @ rZ[k] if p else rZ[k]; q = (r.inverted() @ (G[p.name].inverted() @ G[k] if p else G[k])).normalized()
                if k in last and last[k].dot(q) < 0: q.negate()
                last[k] = q; po[k] = q
            d = (mo @ ork.pose.bones[X["hips"]].head - kO("hips")) * kb; posen.append((po, d))
        # Füße auf den Boden: beim Rennen eine Höhe für alle Bilder, sonst jedes Bild
        ar.animation_data.action = None; hoch = []
        for po, d in posen:
            for k, q in po.items(): ar.pose.bones[k].rotation_quaternion = q
            ar.pose.bones["hips"].location = rZ["hips"].inverted() @ d; bpy.context.view_layer.update(); hoch.append(float(np.sort(netz()[:, 2])[20]))
        hoch = np.array(hoch)
        if nach in ("run", "sprint"): hoch[:] = hoch.min()
        neuac = bpy.data.actions.new(nach + "_"); ar.animation_data.action = neuac
        for f, (po, d) in enumerate(posen):
            for k, q in po.items(): ar.pose.bones[k].rotation_quaternion = q; ar.pose.bones[k].keyframe_insert("rotation_quaternion", frame=f)
            if nach in ("walk", "run", "sprint"): d = Vector((d.x, d.y * .3, d.z))
            ar.pose.bones["hips"].location = rZ["hips"].inverted() @ (d - Vector((0, 0, hoch[f]))); ar.pose.bones["hips"].keyframe_insert("location", frame=f)
        clips.append((neuac, nach, n)); print("CLIP", nach, round(T, 2), "s Bodenkorrektur", hoch.min().round(3), hoch.max().round(3))
    for o in neu: bpy.data.objects.remove(o)
    for x in list(quellen.values()): bpy.data.actions.remove(x)
for ac, nach, n in clips: ac.name = nach
# Dehnung messen: Kanten, die in einer Bewegung mehr als doppelt so lang werden
def kl(q): return np.linalg.norm(q[e[:, 0]] - q[e[:, 1]], axis=1)
L0 = kl(P); schlimm = np.zeros(len(e))
if bild:
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = "ORTHO"; cam.data.ortho_scale = H * 1.35
    su = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); su.data.energy = 3; su.rotation_euler = (.8, .2, .5); sc.collection.objects.link(su)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .6, .7, 1)
    sc.render.engine = "BLENDER_EEVEE"; sc.eevee.taa_render_samples = 8; sc.render.resolution_x = sc.render.resolution_y = 400; sc.view_settings.view_transform = "Standard"; teile = []
def foto(win):
    r = Matrix.Rotation(win, 3, "Z") @ Vector((0, -6, 0)); m = P[:, 2].max() * .5; cam.location = r + Vector((0, 0, m)); cam.rotation_euler = (math.pi / 2, 0, win); sc.render.filepath = bild[:-4] + "_t.png"; bpy.ops.render.render(write_still=True)
    i = bpy.data.images.load(sc.render.filepath); x = np.array(i.pixels[:], np.float32).reshape(400, 400, 4); bpy.data.images.remove(i); teile.append(x)
if bild: ar.animation_data.action = None; [setattr(pb, "rotation_quaternion", Quaternion()) for pb in ar.pose.bones]; ar.pose.bones["hips"].location = (0, 0, 0); foto(0); foto(.7); foto(math.pi)
for ac, nach, n in clips:
    setz(ar.animation_data, ac)
    for i, t in enumerate((.12, .3, .5, .7, .9)):
        sc.frame_set(round(t * n)); schlimm = np.maximum(schlimm, (kl(netz()) - L0) / H * (kl(netz()) > 2 * L0))
        if bild and i in (1, 2, 3): foto(.7)
print("RIG", name, "Dehnung >2% Höhe:", int((schlimm > .02).sum()), " >4%:", int((schlimm > .04).sum()), "von", len(e))
if bild:
    sp = 6; z_ = math.ceil(len(teile) / sp); aus = np.ones((z_ * 400, sp * 400, 4), np.float32)
    for i, x in enumerate(teile): r, c = z_ - 1 - i // sp, i % sp; aus[r * 400:r * 400 + 400, c * 400:c * 400 + 400] = x
    im = bpy.data.images.new("a", sp * 400, z_ * 400); im.pixels.foreach_set(aus.ravel()); im.file_format = "PNG"; im.filepath_raw = bild; im.save(); bpy.data.objects.remove(cam); bpy.data.objects.remove(su)
ar.animation_data.action = None
for pb in ar.pose.bones: pb.rotation_quaternion = Quaternion(); pb.location = (0, 0, 0)
sc.frame_set(0)
for o in bpy.data.objects: o.select_set(o in (ar, ob))
bpy.ops.export_scene.gltf(filepath=ziel, export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=88, export_animation_mode="ACTIONS", export_force_sampling=True, export_yup=True)
import os; print("FERTIG", os.path.getsize(ziel) // 1024, "KB")
