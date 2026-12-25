"""Hand mit Fingergelenken und ganzem Arm (ein Stück, biegt sich weich an Handgelenk und Ellbogen): assets/models/items/hand_rig.glb (rechte Hand; links wird im Spiel gespiegelt).
Handraum: Handgelenk im Ursprung, +Y zu den Fingern, +Z Handrücken, Daumen bei -X. Meter. Bindehaltung: Finger gestreckt.
Form aus Abstandsfeldern (Knochen, Ballen, Sehnen, Falten, Nägel), feines Netz -> grobes Netz mit gebackener Normalkarte.
Aufruf: blender -b --factory-startup --python tools/make_hands.py -- assets/models/items/hand_rig.glb [ORDNER für Netzdaten]"""
import bpy, sys, os, math, tempfile, numpy as np, openvdb
from mathutils import Vector, Matrix
A = sys.argv[sys.argv.index("--") + 1:]; OUT = os.path.abspath(A[0]); DAT = A[1] if len(A) > 1 else None; TMP = tempfile.mkdtemp()
V = lambda *a: np.array(a, np.float32)
# Finger: Grundgelenk, Spreizwinkel (Grad, + = zu +X), Längen, Radien
FI = {"f1": ((-.0285, .088, .003), -5, (.044, .026, .0165), (.0106, .0094, .0083, .0072)), "f2": ((-.0065, .092, .006), -.5, (.048, .030, .018), (.0108, .0096, .0085, .0074)),
      "f3": ((.0150, .087, .004), 4, (.044, .028, .0175), (.0102, .0091, .0081, .0071)), "f4": ((.0345, .077, -.001), 10, (.035, .021, .0155), (.0092, .0081, .0072, .0064))}
TH = [V(-.021, .020, -.008), V(-.047, .053, -.017), V(-.063, .083, -.020), V(-.074, .1065, -.021)]; TR = (.0150, .0122, .0106, .0086)
J = {}
for k, (m, sp, L, R) in FI.items():
    s = math.radians(sp); d = V(math.sin(s), math.cos(s), 0); p = V(*m); J[k] = [p]
    for l in L: p = p + d * l; J[k].append(p)
J["th"] = TH
RR = {k: f[3] for k, f in FI.items()}; RR["th"] = TR

def feld(P, fein=True):   # P: (...,3) -> Abstand
    def kegel(a, b, r1, r2, fl=1.):   # fl > 1 = in z flacher
        q = P - a; ba = b - a; h = np.clip((q @ ba) / (ba @ ba), 0, 1); w = q - h[..., None] * ba
        if fl != 1.: w = w * V(1, 1, fl)
        return np.sqrt((w * w).sum(-1)) - (r1 + (r2 - r1) * h)
    def sm(a, b, k): h = np.maximum(k - np.abs(a - b), 0) / k; return np.minimum(a, b) - h * h * k * .25
    ARM = ((-.60, -.52, -.44, -.37, -.31, -.27, -.24, -.20, -.16, -.12, -.08, -.045, -.015, .02), (.0540, .0545, .0520, .0480, .0425, .0395, .0405, .0425, .0405, .0350, .0288, .0248, .0238, .0230), (1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.02, 1.03, 1.06, 1.12, 1.22, 1.32, 1.34, 1.30))   # Ober- und Unterarm: Stelle, halbe Breite, Breite zu Dicke
    fein_ = np.linspace(-.60, .02, 425); kern = np.hanning(41); kern /= kern.sum(); glatt = lambda w: np.convolve(np.pad(np.interp(fein_, ARM[0], w), 20, mode="edge"), kern, "valid")
    y = np.clip(P[..., 1], -.550, -.004); br, fl = np.interp(y, fein_, glatt(ARM[1])), np.interp(y, fein_, glatt(ARM[2])); w = P[..., 1] - y
    pal = np.sqrt(P[..., 0] ** 2 + (P[..., 2] * fl) ** 2 + w * w).astype(np.float32) - br.astype(np.float32)
    if fein: pal = pal - .0012 * np.exp(-((P[..., 0] - .019) / .006) ** 2 - ((P[..., 1] + .020) / .009) ** 2) * (P[..., 2] > 0)   # Ellenköpfchen
    for k, (x0, r0, r1) in {"f1": (-.013, .0125, .0120), "f2": (-.004, .0135, .0125), "f3": (.006, .0130, .0120), "f4": (.014, .0125, .0112)}.items():
        pal = sm(pal, kegel(V(x0, .004, 0), J[k][0] + V(0, -.005, -.002), r0, r1), .012)
    pal = sm(pal, kegel(V(-.014, .016, -.009), V(-.031, .048, -.014), .0135, .0135), .014)   # Daumenballen
    pal = sm(pal, kegel(V(.021, .018, -.008), V(.030, .052, -.009), .0125, .0105), .012)   # Kleinfingerballen
    pal = sm(pal, kegel(V(-.024, .080, -.008), V(.028, .072, -.009), .0085, .0075), .008)   # Polster unter den Fingern
    if fein:
        for k in ("f1", "f2", "f3", "f4"):   # Sehnen und Knöchel
            pal = sm(pal, kegel(V(J[k][0][0] * .35, .012, .0128), J[k][0] + V(0, -.012, .0105), .0016, .0022), .0045); pal = sm(pal, kegel(J[k][0] + V(0, -.003, .0045), J[k][0] + V(0, .001, .0045), .0092, .0092), .006)
        for pts in (((-.030, .083), (-.018, .070), (-.006, .050), (-.004, .028), (-.007, .012)), ((-.032, .079), (-.010, .069), (.012, .056), (.030, .046)), ((-.012, .088), (.003, .077), (.020, .072), (.040, .070))):   # Handlinien
            dl = np.full(P.shape[:-1], 1., np.float32)
            for a, b in zip(pts[:-1], pts[1:]): a, b = V(*a), V(*b); q = P[..., :2] - a; h = np.clip((q @ (b - a)) / ((b - a) @ (b - a)), 0, 1); dl = np.minimum(dl, np.linalg.norm(q - h[..., None] * (b - a), axis=-1))
            pal = pal + .0011 * np.exp(-(dl / .0011) ** 2) * (P[..., 2] < 0)
    D = pal
    for k in ("f1", "f2", "f3", "f4", "th"):
        p, r = J[k], RR[k]; f = kegel(p[0], p[1], r[0], r[1]); f = sm(f, kegel(p[1], p[2], r[1], r[2]), .003); f = sm(f, kegel(p[2], p[3], r[2], r[3]), .003)
        ax = (p[3] - p[0]) / np.linalg.norm(p[3] - p[0]); up = V(0, 0, 1) if k != "th" else V(-.42, -.10, .90); up = up - ax * (up @ ax); up /= np.linalg.norm(up); sd = np.cross(ax, up)
        pad = V(0, 0, 0) - up; f = sm(f, kegel(p[2] + pad * .0012 + ax * .005, p[3] + pad * .0016 - ax * .003, r[2] * .93, r[3] * .97), .003)   # Fingerkuppe
        for i in (0, 1): m = (p[i] + p[i + 1]) / 2 + pad * r[i] * .22; f = sm(f, kegel(m - ax * .006, m + ax * .006, r[i] * .86, r[i + 1] * .88), .005)   # Fleischpolster der Glieder
        if fein:
            h = (P - p[0]) @ up; s = (P - p[0]) @ ax; x = (P - p[0]) @ sd
            for i in (1, 2):
                g = np.linalg.norm(p[i] - p[0]); innen = np.clip(-h / .003, 0, 1); f = f + innen * .0010 * (np.exp(-((s - g) / .0009) ** 2) + (.6 * np.exp(-((s - g - .0026) / .0008) ** 2) if i == 1 else 0))
                aus = np.clip(h / .004, 0, 1); f = f + aus * sum(.00045 * np.exp(-((s - g - o + .05 * np.abs(x)) / .0007) ** 2) for o in ((-.004, -.0018, .0004, .0027) if i == 1 else (-.0015, .0008)))
            g = np.linalg.norm(p[2] - p[0]); l = np.linalg.norm(p[3] - p[2]); w = r[3] * .74; c = g + l * .74; n = np.maximum(np.abs(x) / w, np.abs(s - c) / (l * .52)); n = (((np.abs(x) / w) ** 3 + (np.abs(s - c) / (l * .47)) ** 3)) ** (1 / 3)
            f = f + (h > .002) * (-.00055 * np.clip((1 - n) / .12, 0, 1) + .0007 * np.exp(-((n - 1.06) / .07) ** 2))   # Nagel mit Nagelfalz
        D = np.minimum(D, sm(f, pal, .009 if k != "th" else .012))
    return D

def netz(h, fein, adapt=0.):
    lo, hi = V(-.098, -.610, -.060), V(.062, .206, .060); n = np.ceil((hi - lo) / h).astype(int); G = np.empty(n, np.float32); X = lo[0] + np.arange(n[0]) * h; Y = lo[1] + np.arange(n[1]) * h; Z = lo[2] + np.arange(n[2]) * h
    for i in range(0, n[0], 24): g = np.stack(np.meshgrid(X[i:i + 24], Y, Z, indexing="ij"), -1).astype(np.float32); G[i:i + 24] = feld(g, fein)
    G[:, 0, :] = np.maximum(G[:, 0, :], h)
    g = openvdb.FloatGrid(background=h * 3); g.copyFromArray(np.clip(G / h, -3, 3).astype(np.float32) * h); g.gridClass = openvdb.GridClass.LEVEL_SET; p, t, q = g.convertToPolygons(0., adapt); p = p * h + lo
    return p, [tuple(x[::-1]) for x in q.tolist()] + [tuple(x[::-1]) for x in t.tolist()]

bpy.ops.wm.read_factory_settings(use_empty=True); S = bpy.context.scene
def objekt(n, p, f):
    me = bpy.data.meshes.new(n); me.from_pydata(p.tolist(), [], f); me.validate(); o = bpy.data.objects.new(n, me); S.collection.objects.link(o); [setattr(x, "use_smooth", True) for x in me.polygons]; return o
hoch = objekt("hoch", *netz(.0009, True)); tief = objekt("Hand", *netz(.0018, True))
bpy.context.view_layer.objects.active = tief; tief.select_set(True)
m = tief.modifiers.new("d", "DECIMATE"); m.ratio = 7600 / max(1, sum(len(x.vertices) - 2 for x in tief.data.polygons)); bpy.ops.object.modifier_apply(modifier="d")
bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.uv.smart_project(angle_limit=1.25, island_margin=.012); bpy.ops.object.mode_set(mode="OBJECT")
bpy.context.view_layer.objects.active = hoch; bpy.ops.object.select_all(action="DESELECT"); hoch.select_set(True); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode="OBJECT")
print("Netz fein", len(hoch.data.polygons), "grob", len(tief.data.polygons))

# ---------- Backen: Lage (für die Farbe) und Normalen
S.render.engine = "CYCLES"; S.cycles.samples = 1; S.cycles.device = "CPU"; T = 2048
def mat(o): m = bpy.data.materials.new("Haut"); m.use_nodes = True; o.data.materials.clear(); o.data.materials.append(m); return m
mh = mat(hoch); N = mh.node_tree.nodes; N.clear(); L = mh.node_tree.links; g = N.new("ShaderNodeNewGeometry"); mm = N.new("ShaderNodeVectorMath"); mm.operation = "MULTIPLY_ADD"; mm.inputs[1].default_value = (4, 4, 4); mm.inputs[2].default_value = (.5, 2.6, .5); e = N.new("ShaderNodeEmission"); o_ = N.new("ShaderNodeOutputMaterial"); L.new(g.outputs["Position"], mm.inputs[0]); L.new(mm.outputs[0], e.inputs[0]); L.new(e.outputs[0], o_.inputs[0])
mt = mat(tief); N = mt.node_tree.nodes; tn = N.new("ShaderNodeTexImage"); N.active = tn
def backe(art, name):
    im = bpy.data.images.new(name, T, T, float_buffer=True); im.colorspace_settings.name = "Non-Color"; tn.image = im; bpy.ops.object.select_all(action="DESELECT"); hoch.select_set(True); tief.select_set(True); bpy.context.view_layer.objects.active = tief
    bpy.ops.object.bake(type=art, use_selected_to_active=True, cage_extrusion=.002, max_ray_distance=.005, margin=12); a = np.empty(T * T * 4, np.float32); im.pixels.foreach_get(a); return a.reshape(T, T, 4)
pos = (backe("EMIT", "lage")[..., :3] - V(.5, 2.6, .5)) / 4; nor = backe("NORMAL", "normal")[..., :3]
rng = np.random.default_rng(3)
def rausch(P, f, okt=4):   # Werterauschen im Raum
    s = np.zeros(P.shape[:-1]); a = 1.
    for o in range(okt):
        q = P * f; i = np.floor(q).astype(int); t = q - i; t = t * t * (3 - 2 * t); tab = rng.random((32, 32, 32)); r = 0
        for c in range(8): b = np.array([c & 1, c >> 1 & 1, c >> 2 & 1]); k = (i + b) & 31; r = r + tab[k[..., 0], k[..., 1], k[..., 2]] * np.prod(np.where(b, t, 1 - t), -1)
        s += (r - .5) * a; a *= .5; f *= 2.1
    return s
hand = lambda *c: np.array(c)
C = np.ones((T, T, 3)) * hand(.73, .53, .43); fl = rausch(pos, 70); C *= 1 + .24 * fl[..., None] * hand(.7, 1.1, 1.2) + .15 * rausch(pos, 420, 3)[..., None]   # Haut ist fleckig: mal mehr, mal weniger durchblutet
rot = np.zeros((T, T)); innen = np.clip(-pos[..., 2] / .012, 0, 1)
NG = np.zeros((T, T))
for k in J:
    p, r = J[k], RR[k]
    for q, w, st in ((p[0] + V(0, 0, .012), .010, .5), (p[1] + V(0, 0, .009), .008, .65), (p[2] + V(0, 0, .007), .006, .35), (p[3], .010, .55)): rot = np.maximum(rot, st * np.exp(-(((pos - q) / w) ** 2).sum(-1)))
    ax = (p[3] - p[0]) / np.linalg.norm(p[3] - p[0]); up = V(0, 0, 1) if k != "th" else V(-.42, -.10, .90); up = up - ax * (up @ ax); up /= np.linalg.norm(up); h = (pos - p[0]) @ up; s = (pos - p[0]) @ ax; x = (pos - p[0]) @ np.cross(ax, up)
    g = np.linalg.norm(p[2] - p[0]); l = np.linalg.norm(p[3] - p[2]); n = ((np.abs(x) / (r[3] * .74)) ** 3 + (np.abs(s - g - l * .74) / (l * .47)) ** 3) ** (1 / 3); nah = (h > .002) & (h < .014)
    NG = np.maximum(NG, nah * np.clip((1.02 - n) / .06, 0, 1)); C *= 1 - (nah * .35 * np.exp(-((n - 1.08) / .06) ** 2))[..., None]
    for i in (1, 2): g_ = np.linalg.norm(p[i] - p[0]); C *= 1 - ((np.abs(x) < .012) & (np.abs(h) < .014))[..., None] * .22 * np.exp(-((s - g_) / .0011) ** 2)[..., None]
C = C * (1 - innen[..., None] * .10 * hand(-.6, .5, .6)); C = C * (1 - rot[..., None] * hand(.02, .30, .32))
oben = np.clip((pos[..., 2] - .002) / .006, 0, 1)
ader = np.abs(rausch(pos * V(1.5, .42, .2), 55, 2)) / .030; ader = np.clip(1 - ader, 0, 1) * oben * np.clip((.080 - pos[..., 1]) / .02, 0, 1); C = C * (1 - ader[..., None] * .20 * hand(1., .45, .25))   # Adern auf Handrücken und Unterarm, bläulich
haar = np.clip(1 - np.abs(rausch(pos * V(1., .10, 1.) + V(.35, .02, 0) * pos[..., 1:2], 620, 1)) / .035, 0, 1) * (rausch(pos, 260, 2) > .02) * np.clip((-.035 - pos[..., 1]) / .05, 0, 1) * np.clip((pos[..., 2] + .004) / .012, 0, 1); C = C * (1 - .34 * haar[..., None])   # feine Härchen am Unterarm
rille = np.clip(1 - np.abs(rausch(pos * V(1, 1.6, 1), 240, 2)) / .05, 0, 1) * (1 - innen * .4); C = C * (1 - .10 * rille[..., None] * hand(.7, 1., 1.1))   # Hautfelder
C = C * (1 - NG[..., None]) + NG[..., None] * hand(.80, .60, .52) * (1 + .05 * rausch(pos * V(8, .6, 1), 200, 2))[..., None]
C *= 1 - (.10 + .12 * np.clip((pos[..., 1] + .02) / .04, 0, 1))[..., None] * np.clip(rausch(pos, 45, 3) * 3 - .25, 0, 1)[..., None] * hand(.8, 1., 1.15)   # etwas Schmutz: sie arbeiten draußen
RM = np.zeros((T, T, 3)); RM[..., 1] = np.clip(.62 + .22 * rausch(pos, 300, 3) - .27 * NG - .05 * innen, .2, 1)
ex = np.maximum(0, 1 - np.abs(rausch(pos, 1300, 2)) * 3); C *= (1 - .06 * ex)[..., None]
def bild(a, name, ext="JPEG", q=90):
    im = bpy.data.images.new(name, T, T); p = np.ones((T, T, 4), np.float32); p[..., :3] = np.clip(a, 0, 1); im.pixels.foreach_set(p.ravel()); im.filepath_raw = TMP + "/" + name + ".jpg"; im.file_format = ext; im.save(quality=q); im = bpy.data.images.load(TMP + "/" + name + ".jpg"); return im
ic, inn, ir = bild(C, "hand_farbe"), bild(nor, "hand_normal", q=94), bild(RM, "hand_rm")
N.clear(); L = mt.node_tree.links; b = N.new("ShaderNodeBsdfPrincipled"); o_ = N.new("ShaderNodeOutputMaterial"); L.new(b.outputs[0], o_.inputs[0])
t = N.new("ShaderNodeTexImage"); t.image = ic; L.new(t.outputs[0], b.inputs["Base Color"]); t = N.new("ShaderNodeTexImage"); t.image = inn; inn.colorspace_settings.name = "Non-Color"; nm = N.new("ShaderNodeNormalMap"); L.new(t.outputs[0], nm.inputs[1]); L.new(nm.outputs[0], b.inputs["Normal"])
t = N.new("ShaderNodeTexImage"); t.image = ir; ir.colorspace_settings.name = "Non-Color"; sp = N.new("ShaderNodeSeparateColor"); L.new(t.outputs[0], sp.inputs[0]); L.new(sp.outputs[1], b.inputs["Roughness"]); L.new(sp.outputs[2], b.inputs["Metallic"])

# ---------- Gewichte: erst zum Finger, dann entlang des Fingers
P = np.array([v.co[:] for v in tief.data.vertices], np.float32); ks = ["f1", "f2", "f3", "f4", "th"]; ab = []
for k in ks:
    p, r = J[k], RR[k]; d = np.full(len(P), 9.)
    for i in range(3): q = P - p[i]; ba = p[i + 1] - p[i]; h = np.clip(q @ ba / (ba @ ba), 0, 1); d = np.minimum(d, np.linalg.norm(q - h[:, None] * ba, axis=1) - (r[i] + (r[i + 1] - r[i]) * h))
    ab.append(d)
fi = np.argmin(ab, 0); ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1)); G = {"wrist": np.ones(len(P))}
for n, k in enumerate(ks):
    p = J[k]; ax = (p[1] - p[0]) / np.linalg.norm(p[1] - p[0]); s = (P - p[0]) @ ax; L1 = np.linalg.norm(p[1] - p[0]); ax2 = (p[2] - p[1]) / np.linalg.norm(p[2] - p[1]); s2 = (P - p[1]) @ ax2; ax3 = (p[3] - p[2]) / np.linalg.norm(p[3] - p[2]); s3 = (P - p[2]) @ ax3; an = (fi == n)
    if k == "th": w0 = an * ss(-.004, .022, s) * ss(.016, .004, ab[n]) ; w1, w2 = ss(-.007, .007, s2), ss(-.006, .006, s3)
    else: w0 = an * ss(-.009, .009, s); w1, w2 = ss(-.007, .007, s2), ss(-.006, .006, s3)
    G[k + "a"] = w0 * (1 - w1); G[k + "b"] = w0 * w1 * (1 - w2); G[k + "c"] = w0 * w1 * w2; G["wrist"] -= w0
G["fore"] = G["wrist"] * ss(.006, -.044, P[:, 1]); G["wrist"] = G["wrist"] - G["fore"]; G["upper"] = G["fore"] * ss(-.215, -.285, P[:, 1]); G["fore"] = G["fore"] - G["upper"]
ar = bpy.data.armatures.new("Knochen"); ao = bpy.data.objects.new("Handskelett", ar); S.collection.objects.link(ao); bpy.context.view_layer.objects.active = ao; bpy.ops.object.mode_set(mode="EDIT")
w = ar.edit_bones.new("wrist"); w.head = (0, 0, 0); w.tail = (0, .06, 0); w.align_roll((0, 0, 1))
fo = ar.edit_bones.new("fore"); fo.head = (0, 0, 0); fo.tail = (0, .05, 0); fo.align_roll((0, 0, 1)); fo.parent = w   # dreht sich ums Handgelenk zum Ellbogen hin
ob = ar.edit_bones.new("upper"); ob.head = (0, -.25, 0); ob.tail = (0, -.20, 0); ob.align_roll((0, 0, 1)); ob.parent = fo   # Ellbogen, zeigt zur Schulter
for k in ks:
    vor = w
    for i, c in enumerate("abc"): eb = ar.edit_bones.new(k + c); eb.head = J[k][i].tolist(); eb.tail = J[k][i + 1].tolist(); eb.parent = vor; eb.align_roll((0, 0, 1) if k != "th" else (-.42, -.10, .90)); vor = eb
bpy.ops.object.mode_set(mode="OBJECT")
for n, g in G.items():
    vg = tief.vertex_groups.new(name=n)
    for i in np.where(g > .002)[0]: vg.add([int(i)], float(g[i]), "REPLACE")
tief.parent = ao; tief.modifiers.new("a", "ARMATURE").object = ao
if DAT: np.savez(DAT + "/hand_netz.npz", P=P, F=np.array([[q.vertices[0], q.vertices[i], q.vertices[i + 1]] for q in tief.data.polygons for i in range(1, len(q.vertices) - 1)]), W=np.stack([G[n] for n in G], 1), N=list(G), **{"J_" + k: np.array(J[k]) for k in J}, **{"R_" + k: np.array(RR[k]) for k in RR})
bpy.data.objects.remove(hoch); bpy.ops.object.select_all(action="SELECT"); bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_image_format="JPEG", export_image_quality=90, export_animations=False)
print("FERTIG", os.path.getsize(OUT) // 1024, "KB", len(P), "Punkte")
if DAT:   # Vorschau
    S.render.engine = "BLENDER_EEVEE"; S.render.resolution_x = S.render.resolution_y = 620; S.world = bpy.data.worlds.new("w"); S.world.use_nodes = True; S.world.node_tree.nodes["Background"].inputs[0].default_value = (.6, .65, .7, 1); S.world.node_tree.nodes["Background"].inputs[1].default_value = .6
    l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN")); l.data.energy = 3; S.collection.objects.link(l)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); cam.data.type = "ORTHO"; cam.data.ortho_scale = .86; S.collection.objects.link(cam); S.camera = cam; c0 = Vector((-.015, -.2, 0))
    for i, d in enumerate(((0, 0, 1), (0, 0, -1), (-1, 0, .25))):
        z = Vector(d).normalized(); x = Vector((0, 1, 0)).cross(z).normalized(); R = Matrix((x, z.cross(x), z)).transposed().to_4x4(); R.translation = c0 + z; cam.matrix_world = R; Rl = Matrix((x, z.cross(x), z)).transposed() @ Matrix.Rotation(.7, 3, "Y") @ Matrix.Rotation(-.6, 3, "X"); l.matrix_world = Rl.to_4x4(); S.render.filepath = DAT + "/hv_%d.png" % i; bpy.ops.render.render(write_still=True)
