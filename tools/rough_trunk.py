"""Knorrige Stämme für Birke und Fichte: Wurzelanläufe, Beulen, Furchen, leichter Schwung. Schreibt direkt in die GLB
(Blätter und Zweige bleiben unberührt). Aufruf mit Blenders Python: python tools/rough_trunk.py QUELLE.glb ZIEL.glb birke|fichte
Die Quelle ist die glatte Fassung aus git (vor diesem Werkzeug)."""
import json, struct, sys, numpy as np
src, dst, art = sys.argv[1:4]
b = open(src, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n]); o = 20 + n; bin_ = bytearray(b[o + 8:o + 8 + struct.unpack("<I", b[o:o + 4])[0]])
if j["asset"].get("extras", {}).get("knorrig"): raise SystemExit("schon bearbeitet, bitte die glatte Fassung nehmen")
CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
def lesen(i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; c = NC[a["type"]]
    assert not v.get("byteStride") or v["byteStride"] == np.dtype(CT[a["componentType"]]).itemsize * c
    return np.frombuffer(bytes(bin_), CT[a["componentType"]], a["count"] * c, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, c)
def schreiben(i, d):
    while len(bin_) % 4: bin_.append(0)
    a = j["accessors"][i]; v = {"buffer": 0, "byteOffset": len(bin_), "byteLength": d.nbytes, "target": j["bufferViews"][a["bufferView"]].get("target", 34962)}
    bin_.extend(d.tobytes()); j["bufferViews"].append(v); a["bufferView"] = len(j["bufferViews"]) - 1; a["byteOffset"] = 0; a["count"] = len(d)
    if "min" in a: a["min"] = d.min(0).tolist(); a["max"] = d.max(0).tolist()
pr = next(p for m in j["meshes"] for p in m["primitives"] if j["materials"][p["material"]]["name"] == "Material_0"); at = pr["attributes"]
P = lesen(at["POSITION"]); N = lesen(at["NORMAL"]); U = lesen(at["TEXCOORD_0"]); I = lesen(pr["indices"]).reshape(-1, 3).astype(np.int64); C = lesen(at["COLOR_0"]) if "COLOR_0" in at else None
if art == "birke":   # Hülle um den alten Stamm; oben taucht sie in ihn ein
    ys = [-.06, .1, .2, .45, .65, .85, 1.0]; rs = [.052, .042, .040, .037, .031, .025, .014]; ax = [.015, .011, .009, .028, .026, .03, .028]; az = [-.002, -.002, -.003, -.003, -.002, .002, .010]; fuss = .10; uv = U[np.argmin(P[:, 1])]; seed = 4
else:   # alten glatten Kegel ersetzen
    alt = np.linalg.norm(U - [.01015, .72275], axis=1) < .002; I = I[~alt[I].any(1)]
    ys = [-.99, -.87, -.67, -.37, .03, .43, .83]; rs = [.070, .056, .046, .037, .026, .014, .002]; ax = [.021] * 7; az = [-.010] * 7; fuss = .10; uv = np.array([.01015, .72275]); seed = 9
g = np.random.default_rng(seed); SEG = 28; y0 = ys[0]; hoch = np.concatenate([np.linspace(0, .16, 12)[:-1], np.linspace(.16, ys[-1] - y0, 30)]) + y0
th = np.arange(SEG) * 2 * np.pi / SEG; T, Y = np.meshgrid(th, hoch); r = np.interp(Y, ys, rs); hh = Y - y0; k = np.ones_like(r); tief = np.zeros_like(r)
for i in range(6):   # Wurzelanläufe, unregelmäßig verteilt
    w = i * np.pi / 3 + g.uniform(-.3, .3); k += g.uniform(.5, 1.15) * np.exp(-hh / (fuss * g.uniform(.7, 1.3))) * np.exp(-((T - w + np.pi) % (2 * np.pi) - np.pi) ** 2 / .07)
for f, am in ((2, .13), (3, .15), (5, .10), (7, .07)):   # unrunder Querschnitt, der sich nach oben dreht
    s = np.sin(f * T + hh * g.uniform(4, 9) * g.choice([-1, 1]) + g.uniform(0, 6) + 1.2 * np.sin(hh * g.uniform(8, 14))); k += am * s; tief += np.minimum(s, 0) * am
oben = ys[-1] - y0
for i in range(9):   # Beulen und Astnarben
    w = g.uniform(0, 2 * np.pi); h = g.uniform(.08, .6) * oben; k += g.uniform(.25, .6) * np.exp(-((T - w + np.pi) % (2 * np.pi) - np.pi) ** 2 / g.uniform(.12, .3) - (hh - h) ** 2 / g.uniform(.0006, .002))
r = r * k; schwung = .5 * np.interp(hoch, ys, rs) * np.sin(np.clip((hoch - y0) / oben, 0, 1) * np.pi)
cx = np.interp(hoch, ys, ax) + schwung * np.sin(hoch * 9); cz = np.interp(hoch, ys, az) + schwung * np.cos(hoch * 7)
V = np.stack([cx[:, None] + r * np.cos(T), Y, cz[:, None] + r * np.sin(T)], 2)
du = np.roll(V, -1, 1) - np.roll(V, 1, 1); dv = np.gradient(V, axis=0); nn = np.cross(dv, du); nn /= np.linalg.norm(nn, axis=2, keepdims=True) + 1e-12
if (nn[..., 0] * np.cos(T) + nn[..., 2] * np.sin(T)).mean() < 0: nn = -nn
q = np.arange(len(hoch) * SEG).reshape(len(hoch), SEG); a, bb, c, d = q[:-1], np.roll(q, -1, 1)[:-1], q[1:], np.roll(q, -1, 1)[1:]
F = np.concatenate([np.stack([a, c, bb], 2).reshape(-1, 3), np.stack([bb, c, d], 2).reshape(-1, 3)])
vv = V.reshape(-1, 3); fn = np.cross(vv[F[:, 1]] - vv[F[:, 0]], vv[F[:, 2]] - vv[F[:, 0]])
if (fn * nn.reshape(-1, 3)[F[:, 0]]).sum() < 0: F = F[:, ::-1]
m = len(vv); base = len(P)
schreiben(at["POSITION"], np.concatenate([P, vv.astype(np.float32)])); schreiben(at["NORMAL"], np.concatenate([N, nn.reshape(-1, 3).astype(np.float32)])); schreiben(at["TEXCOORD_0"], np.concatenate([U, np.tile(uv, (m, 1)).astype(np.float32)]))
if C is not None:   # dunkler in den Furchen und am Fuß (alte Birken sind unten borkig)
    hell = np.clip(1 + tief * 4 - .75 * np.exp(-hh / .10), .15, 1).reshape(-1, 1); mx = 65535 if C.dtype == np.uint16 else 255
    schreiben(at["COLOR_0"], np.concatenate([C, np.concatenate([np.repeat(hell, 3, 1), np.ones((m, 1))], 1).__mul__(mx).astype(C.dtype)]))
j["accessors"][pr["indices"]]["componentType"] = 5125; schreiben(pr["indices"], np.concatenate([I, F + base]).astype(np.uint32).reshape(-1, 1)); j["accessors"][pr["indices"]].pop("min", 0); j["accessors"][pr["indices"]].pop("max", 0)
j["asset"].setdefault("extras", {})["knorrig"] = True
while len(bin_) % 4: bin_.append(0)
j["buffers"][0]["byteLength"] = len(bin_); js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
open(dst, "wb").write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(bin_)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(bin_), 0x004E4942) + bytes(bin_))
print("OK", art, "Dreiecke Stamm", len(F), "gesamt", len(I) + len(F))
