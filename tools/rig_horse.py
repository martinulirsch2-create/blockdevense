"""Schritt 2 nach make_horse.py: Skelett, Gewichte, Sattel und Zaumzeug für horse.glb.
python tools/rig_horse.py ARBEITSORDNER ALTES_PFERD.glb ZIEL.glb tools/rig .86,-.075,0   (altes Pferd nur für den Sattel: git show b2627ab:assets/models/horse.glb)
 Alle Knochen ohne eigene Drehung (scripts/horse_gait.gd dreht um X)."""
import sys, os, json, numpy as np
W = sys.argv[1]; ALT = sys.argv[2]; ZIEL = sys.argv[3]; sys.path.insert(0, sys.argv[4]); from riglib import Glb
d = np.load(W + "/horse.npz"); Y = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float).T   # Blender -> glTF (x, z, -y)
v = d["v"].astype(float) @ Y; f = d["f"]; L = v[:, 1] < .06
def beinx(vorn, s): q = v[L & ((v[:, 2] > 0) == vorn) & (v[:, 0] * s > 0)]; return q[:, 0].mean()
# Gelenke (Höhe, Tiefe): dieselben Zahlen stehen in scripts/horse_gait.gd
LEG = {"f": ((.965, .357), (.533, .400), (.19, .395), (.008, .485)), "b": ((1.095, -.65), (.587, -.790), (.18, -.795), (.008, -.69))}
B = [("body", -1, (0, 1.2, -.1)), ("neck", 0, (0, 1.32, .383)), ("neck2", 1, (0, 1.60, .60)), ("head", 2, (0, 1.80, .80)), ("tail", 0, (0, 1.44, -.842)), ("tail2", 4, (0, 1.07, -1.0)), ("tail3", 5, (0, .72, -1.02))]
for k, J in LEG.items():
    for s, n in ((1, "l"), (-1, "r")):
        x = beinx(k == "f", s); i = len(B); B += [(k + n + "_up", 0, (x, *J[0])), (k + n + "_low", i, (x, *J[1])), (k + n + "_hoof", i + 1, (x, *J[2]))]
nm = [b[0] for b in B]; HP = np.array([b[2] for b in B], float); print({n: h.round(3).tolist() for n, h in zip(nm, HP)})
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
farbe = np.load(W + "/farbe.npy"); uv = d["uv"]; R = farbe.shape[0]; px = np.clip((uv * R).astype(int), 0, R - 1); hell = np.zeros(len(v)); cnt = np.zeros(len(v)); np.add.at(hell, f.ravel(), farbe[px[..., 1], px[..., 0]].max(-1).ravel()); np.add.at(cnt, f.ravel(), 1); hell /= np.maximum(cnt, 1)
w = np.zeros((len(v), len(B))); y, z = v[:, 1], v[:, 2]
tail = ((y > .68) & (hell < .42) & (z < -.80)) | ((y <= .68) & (y > .17) & (z < -.915) & ((np.abs(v[:, 0]) < .085) | (z < -.955)))
def kette(p, J, r):   # Anteile entlang einer Gelenkkette
    J = np.array(J); T = []
    for i in range(1, len(J) - 1):
        a = (J[i] - J[i - 1]) / np.linalg.norm(J[i] - J[i - 1]); b = (J[i + 1] - J[i]) / np.linalg.norm(J[i + 1] - J[i]); n = (a + b) / np.linalg.norm(a + b); T.append(sm(-r[i - 1], r[i - 1], (p - J[i]) @ n))
    return [1 - T[0], T[0] * (1 - T[1]), T[0] * T[1]]
bein = np.zeros(len(v))
for k, J in LEG.items():
    for s, n in ((1, "l"), (-1, "r")):
        x = beinx(k == "f", s); o = np.where((v[:, 0] * s > 0) & ~tail & ((z > -.1) == (k == "f")))[0]; q = v[o][:, 1:]; top = J[0][0]
        wl = 1 - sm(top - .20, top + (.0 if k == "f" else .10), q[:, 0]); P = np.array(J); near = np.interp(q[:, 0], P[::-1, 0], P[::-1, 1]); wl *= 1 - sm(.20, .32, np.abs(q[:, 1] - near)); bein[o] = wl
        for t, a in zip(("_up", "_low", "_hoof"), kette(q, J, (.06, .045))): w[o, nm.index(k + n + t)] = wl * a
ax = HP[3] - HP[1]; ax /= np.linalg.norm(ax); s1 = (v - HP[1]) @ ax; hals = sm(-.10, .14, s1) * (z > .1); h2 = sm(-.09, .09, (v - HP[2]) @ ax); ka = np.array([0, .25, .97]); h3 = sm(-.06, .06, (v - HP[3]) @ ka)
w *= 1 - hals[:, None]; w[:, 1] = hals * (1 - h2); w[:, 2] = hals * h2 * (1 - h3); w[:, 3] = hals * h2 * h3
w[tail] = 0; ty = y[tail]; t1 = sm(1.0, 1.14, ty); t3 = 1 - sm(.63, .80, ty); fest = sm(-.88, -.80, z[tail]) * (ty > 1.2); w[tail, 4] = t1 * (1 - fest); w[tail, 5] = (1 - t1) * (1 - t3); w[tail, 6] = t3
w[:, 0] = 0; w[:, 0] = np.maximum(0, 1 - w.sum(1))
# Gewichte entlang der Haut weich ziehen, Schweif und Beine getrennt halten
E = np.unique(np.sort(np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0); E = E[~((tail[E[:, 0]] != tail[E[:, 1]]) & (y[E[:, 0]] < 1.1))]
for _ in range(5):
    a = w.copy(); c = np.ones(len(v)); np.add.at(a, E[:, 0], w[E[:, 1]]); np.add.at(a, E[:, 1], w[E[:, 0]]); np.add.at(c, E[:, 0], 1); np.add.at(c, E[:, 1], 1); w = a / c[:, None]
# --- Sattel vom alten Modell, Zaumzeug als Riemen über dem Kopf
alt = Glb(ALT); teile = []
def flaeche(z0, x):   # Rücken: höchster Punkt nahe (x, z0)
    q = v[(np.abs(v[:, 0] - x) < .05) & (np.abs(z - z0) < .06) & ~tail]; return q[:, 1].max()
for me in alt.j["meshes"]:
    if me["name"] in ("Sattel", "Decke", "Blatt"):
        p = me["primitives"][0]; q = alt.acc(p["attributes"]["POSITION"]).astype(float); teile.append([me["name"], q, alt.acc(p["attributes"]["NORMAL"]).astype(float), alt.acc(p["indices"]).reshape(-1, 3).astype(int), alt.j["materials"][p["material"]]])
allq = np.vstack([t[1] for t in teile]); mitte = (allq[:, 0].min() + allq[:, 0].max()) / 2; decke = next(t for t in teile if t[0] == "Decke")[1]; i = decke[np.abs(decke[:, 0] - mitte) < .06]; unten = i[:, 1].min(); print("Decke Mitte", mitte.round(3), "unten", unten.round(3), "Rücken", flaeche(-.05, 0).round(3), "Breite", np.ptp(decke[:, 0]).round(3), "Leib", np.ptp(v[(np.abs(z + .05) < .1) & (np.abs(y - 1.2) < .1), 0]).round(3), "Tiefe", decke[:, 2].min().round(2), decke[:, 2].max().round(2))
np.savez(W + "/teile.npz", mitte=mitte, unten=unten)
VERS = np.array([float(x) for x in (sys.argv[5] if len(sys.argv) > 5 else "1,0,0").split(",")])   # Breite, hoch, vor
for t in teile: t[1][:, 0] = (t[1][:, 0] - mitte) * VERS[0]; t[1][:, 1] += VERS[1]; t[1][:, 2] += VERS[2]
# Sattelzeug an den Leib legen: nach außen auf den Umfang des Rumpfs schieben
rumpf = v[(w[:, 0] > .5) & (np.abs(z) < .7)]; achse = 1.15; wi = np.arctan2(rumpf[:, 0], rumpf[:, 1] - achse); ra = np.hypot(rumpf[:, 0], rumpf[:, 1] - achse)
def umfang(p):
    a = np.arctan2(p[0], p[1] - achse); g_ = np.exp(-((wi - a) / .16) ** 2 - ((rumpf[:, 2] - p[2]) / .07) ** 2); return (g_ * ra).sum() / g_.sum()
for t in teile:
    q = t[1]
    for i in range(len(q)):
        r = np.hypot(q[i, 0], q[i, 1] - achse); R_ = umfang(q[i]); r2 = {"Decke": R_ + .022, "Blatt": max(R_ + .036, min(r, R_ + .05)), "Sattel": max(r, R_ + .034)}[t[0]]; q[i, :2] = [q[i, 0] * r2 / r, achse + (q[i, 1] - achse) * r2 / r]
    no = np.zeros_like(q); F = t[3]; fn = np.cross(q[F[:, 1]] - q[F[:, 0]], q[F[:, 2]] - q[F[:, 0]]); _, inv_ = np.unique(np.round(q, 4), axis=0, return_inverse=True); inv_ = inv_.ravel(); np.add.at(no, inv_[F].ravel(), np.repeat(fn, 3, 0)); no = no[inv_]; no /= np.linalg.norm(no, axis=1, keepdims=True) + 1e-9
    if (no * t[2]).sum() < 0: no = -no
    t[2] = no
def riemen(p0, n, breit, dick, quer=None):   # Schnitt der Haut mit einer Ebene als Band
    n = np.array(n, float); n /= np.linalg.norm(n); p0 = np.array(p0, float); s = (v - p0) @ n; K = []
    kopf = (w[:, 3] > .3)
    for t in f:
        if not kopf[t].all(): continue
        c = [(v[a] + (v[b] - v[a]) * (s[a] / (s[a] - s[b]))) for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])) if (s[a] > 0) != (s[b] > 0)]
        if len(c) == 2: K.append(c)
    q = np.array(K).reshape(-1, 3); m = (q.min(0) + q.max(0)) / 2; e1 = np.array([1., 0, 0]); e2 = np.cross(n, e1); a = np.arctan2((q - m) @ e2, (q - m) @ e1); r = np.hypot((q - m) @ e2, (q - m) @ e1)
    N = 28; aa = np.linspace(-np.pi, np.pi, N, endpoint=False); rr = np.array([r[np.abs((a - x + np.pi) % (2 * np.pi) - np.pi) < .22].max() if (np.abs((a - x + np.pi) % (2 * np.pi) - np.pi) < .22).any() else np.median(r) for x in aa]); rr = (np.roll(rr, 1) + 2 * rr + np.roll(rr, -1)) / 4 + dick
    ring = m + rr[:, None] * (np.cos(aa)[:, None] * e1 + np.sin(aa)[:, None] * e2); return band(ring, np.repeat(n[None], N, 0), breit, True, m)
def band(P, quer, breit, zu, m=None):
    N = len(P); q = np.stack([P - quer * breit / 2, P + quer * breit / 2], 1).reshape(-1, 3); F = []
    for i in range(N if zu else N - 1): a, b = 2 * i, 2 * ((i + 1) % N); F += [(a, a + 1, b), (b, a + 1, b + 1)]
    F = np.array(F); no = np.zeros_like(q); fn = np.cross(q[F[:, 1]] - q[F[:, 0]], q[F[:, 2]] - q[F[:, 0]]); np.add.at(no, F.ravel(), np.repeat(fn, 3, 0)); no /= np.linalg.norm(no, axis=1, keepdims=True) + 1e-9
    if m is not None and ((q - m) * no).sum() < 0: no = -no; F = F[:, ::-1]
    return q, no, F
def haut(p, r=.05): p = np.array(p, float); k = np.argmin(np.linalg.norm(v - p, axis=1)); return v[k]
kopfv = v[w[:, 3] > .5]; nase = kopfv[kopfv[:, 2].argmax()]; print("Nase", nase.round(3), "Kopf", kopfv.min(0).round(3), kopfv.max(0).round(3))
np.savez(W + "/rig.npz", v=v, w=w)
g = Glb(ALT); g.j = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "buffers": [{"byteLength": 0}], "materials": [], "images": [], "textures": [], "samplers": [{"magFilter": 9729, "minFilter": 9987}], "skins": []}; g.bin = bytearray(); j = g.j
def bild(n):
    b = open(W + "/" + n + ".jpg", "rb").read()
    while len(g.bin) % 4: g.bin.append(0)
    j["bufferViews"].append({"buffer": 0, "byteOffset": len(g.bin), "byteLength": len(b)}); g.bin += b; j["images"].append({"bufferView": len(j["bufferViews"]) - 1, "mimeType": "image/jpeg", "name": n}); j["textures"].append({"sampler": 0, "source": len(j["images"]) - 1}); return len(j["textures"]) - 1
def netz(name, p, n, F, W_, mat, uv=None):
    k = np.argsort(-W_, 1)[:, :4]; q = np.take_along_axis(W_, k, 1); q /= q.sum(1, keepdims=True); k[q <= 0] = 0
    A = dict(POSITION=g.add(p.astype(np.float32), "VEC3"), NORMAL=g.add(n.astype(np.float32), "VEC3"), JOINTS_0=g.add(k.astype(np.uint8), "VEC4"), WEIGHTS_0=g.add(q.astype(np.float32), "VEC4")); j["accessors"][A["POSITION"]].update(min=p.min(0).tolist(), max=p.max(0).tolist())
    if uv is not None: A["TEXCOORD_0"] = g.add(uv.astype(np.float32), "VEC2")
    j["materials"].append(mat); j["meshes"].append({"name": name, "primitives": [{"attributes": A, "indices": g.add(F.astype(np.uint32).reshape(-1, 1), "SCALAR"), "material": len(j["materials"]) - 1}]}); j["nodes"].append({"name": name, "mesh": len(j["meshes"]) - 1, "skin": 0}); return len(j["nodes"]) - 1
for i, b in enumerate(B): j["nodes"].append({"name": b[0], "translation": (HP[i] - (HP[b[1]] if b[1] >= 0 else 0)).tolist()})
for i, b in enumerate(B):
    if b[1] >= 0: j["nodes"][b[1]].setdefault("children", []).append(i)
I = np.tile(np.eye(4, dtype=np.float32), (len(B), 1, 1)); I[:, :3, 3] = -HP; j["skins"] = [{"joints": list(range(len(B))), "inverseBindMatrices": g.add(I.transpose(0, 2, 1).reshape(-1, 16), "MAT4"), "name": "HorseRig"}]
# Haut: Ecken mit eigener UV/Normale zusammenfassen
key = np.concatenate([f.reshape(-1, 1).astype(float), np.round(d["uv"].reshape(-1, 2), 6), np.round(d["n"].reshape(-1, 3), 3)], 1); _, ix, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); vi = f.ravel()[ix]; u = d["uv"].reshape(-1, 2)[ix].copy(); u[:, 1] = 1 - u[:, 1]
M = [netz("Horses", v[vi], (d["n"].reshape(-1, 3)[ix]) @ Y, inv.ravel().reshape(-1, 3), w[vi], {"name": "Fell", "pbrMetallicRoughness": {"baseColorTexture": {"index": bild("farbe")}, "metallicFactor": 0, "roughnessFactor": .78}, "normalTexture": {"index": bild("normal")}}, u)]
fest = lambda q, b: np.eye(len(B))[[nm.index(b)] * len(q)]
for n, q, no, F, mat in teile: M.append(netz(n, q, no, F, fest(q, "body"), mat))
LEDER = {"name": "Zaum", "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [.075, .035, .018, 1], "metallicFactor": 0, "roughnessFactor": .55}}
# Kopf hängt schräg: Achse vom Genick zur Nase
gen = HP[3]; nas = nase - [0, .06, .03]; q = nas - gen; q[0] = 0; q /= np.linalg.norm(q); ln = np.linalg.norm(nas - gen)
Z = [riemen(gen + q * ln * .66, q, .028, .006), riemen(gen + q * ln * .10 + [0, 0, .04], q * .55 + np.array([0, .0, .83]), .026, .008)]
ringe = []
for s in (1, -1):
    a = Z[0][0]; b = Z[1][0]; pa = a[np.argmax(a[:, 0] * s)]; seit = b[(b[:, 0] * s) > .6 * (b[:, 0] * s).max()]; pb = seit[np.argmin(np.linalg.norm(seit - pa, axis=1))]
    t = np.linspace(0, 1, 7)[:, None]; P = pa + (pb - pa) * t; P = np.array([(lambda h: [np.sign(s) * max(abs(x[0]), abs(h[0]) + .008), x[1], x[2]])(v[np.argmin(np.linalg.norm((v - x) * [0.3, 1, 1], axis=1) + 9 * (v[:, 0] * s < 0))]) for x in P]); qu = np.cross((pb - pa) / np.linalg.norm(pb - pa), [s, 0, 0]); Z.append(band(P, np.repeat(qu[None], 7, 0), .024, False)); ringe.append(pa)
o = 0; ZP, ZN, ZF = [], [], []
for a, b, c in Z: ZP.append(a); ZN.append(b); ZF.append(c + o); o += len(a)
ZP = np.vstack(ZP); M.append(netz("Zaum", ZP, np.vstack(ZN), np.vstack(ZF), fest(ZP, "head"), LEDER))
# Zügel: vom Ring am Hals vorbei zum Sattelknauf
S = next(t for t in teile if t[0] == "Sattel")[1]; knauf = np.array([0, S[:, 1].max() + .02, S[:, 2].max() - .02]); ZP, ZN, ZF, ZW = [], [], [], []; o = 0
for s, r in zip((1, -1), ringe):
    N = 15; t = np.linspace(0, 1, N); mit = np.array([s * .40, (r[1] + knauf[1]) / 2 - .16, (r[2] + knauf[2]) / 2]); P = ((1 - t) ** 2)[:, None] * r + (2 * t * (1 - t))[:, None] * mit + (t ** 2)[:, None] * (knauf + [s * .05, 0, 0]); a, b, c = band(P, np.repeat(np.array([[0, 1., 0]]), N, 0), .02, False); g_ = np.zeros((2 * N, len(B))); tt = np.repeat(t, 2)
    for k, (m0, br) in {"head": (0, .33), "neck2": (.33, .33), "neck": (.66, .33), "body": (1, .34)}.items(): g_[:, nm.index(k)] = np.clip(1 - np.abs(tt - m0) / br, 0, 1)
    g_[:, 0] += np.maximum(0, 1 - g_.sum(1)); ZP.append(a); ZN.append(b); ZF.append(c + o); ZW.append(g_); o += len(a)
M.append(netz("Zuegel", np.vstack(ZP), np.vstack(ZN), np.vstack(ZF), np.vstack(ZW), LEDER))
j["nodes"].append({"name": "HorseRig", "children": [0] + M}); j["scenes"][0]["nodes"] = [len(j["nodes"]) - 1]; g.save(ZIEL); print("Gespeichert", os.path.getsize(ZIEL) // 1024, "KB", len(vi), "Ecken")
