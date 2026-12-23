"""Auswertung zu tests/check_hands.gd: Eindringtiefe Hand/Unterarm in Gegenstände (mm), Knick und Drehung des Handgelenks (Grad), Abstand Hand–Griff.
blender -b --factory-startup --python tools/check_hands.py -- ORDNER"""
import sys, json, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
D = sys.argv[sys.argv.index("--") + 1]; J = json.load(open(D + "/haende.json")); B = open(D + "/haende.bin", "rb").read()
RI = [Vector(v).normalized() for v in ((.31, .87, .38), (-.71, .2, .67), (.1, -.5, .86))]
def innen(tree, p):   # Mehrheit aus drei Strahlen (gerade/ungerade)
    ja = 0
    for r in RI:
        n = 0; o = p.copy()
        while n < 60:
            h = tree.ray_cast(o, r)
            if h[0] is None: break
            n += 1; o = h[0] + r * 1e-5
        ja += n & 1
    return ja >= 2
alle = []
import os; T3 = os.environ.get("TEIL3")
for c in (J if T3 is None else J[int(T3)::3]):
    o = c["at"]; v = np.frombuffer(B, "<f4", c["v"] * 3, o).reshape(-1, 3); o += v.nbytes; lab = np.frombuffer(B, "<i4", c["v"], o); o += lab.nbytes; f = np.frombuffer(B, "<i4", c["f"], o).reshape(-1, 3); o += f.nbytes; t = np.frombuffer(B, "<f4", c["t"] * 3, o).reshape(-1, 3)
    tief = [0.] * 5; ort = [None] * 5; wo = [""] * 5; zahl = [0] * 5
    for name, a, b in c["teile"]:
        P = t[a * 3:b * 3]
        if not len(P): continue
        u, inv = np.unique(np.round(P, 5), axis=0, return_inverse=True); tri = inv.reshape(-1, 3); tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]
        eltern = list(range(len(u)))   # lose Teile einzeln, sonst zählt Überlappendes doppelt
        def w(i):
            while eltern[i] != i: eltern[i] = eltern[eltern[i]]; i = eltern[i]
            return i
        for x, y, z in tri: a1, b1, c1 = w(x), w(y), w(z); eltern[b1] = a1; eltern[w(c1)] = a1
        g = np.array([w(x) for x in tri[:, 0]])
        for k in np.unique(g):
            T = tri[g == k]; Q = u[T.ravel()]; lo, hi = Q.min(0), Q.max(0); nah = np.where(((v > lo) & (v < hi)).all(1))[0]
            if not len(nah): continue
            tree = BVHTree.FromPolygons([Vector(x) for x in u], [tuple(x) for x in T])
            for i in nah:
                p = Vector(v[i])
                if innen(tree, p):
                    d = tree.find_nearest(p)[3] * 1000; l = lab[i]; zahl[l] += 1
                    if d > tief[l]: tief[l] = d; wo[l] = name; ort[l] = v[i]
    m = lambda q: np.array(q).T; arm = []
    for s in range(2):
        A = c["arms"][s]; ha, lo = m(A["ha"][1:4]), m(A["lo"][1:4]); rh, rl = m(A["ha"][4:7]), m(A["lo"][4:7])
        R = (lo.T @ ha) @ (rl.T @ rh).T; ax = lo.T @ (np.array(A["ha"][0]) - np.array(A["lo"][0])); ax /= np.linalg.norm(ax)
        knick = np.degrees(np.arccos(np.clip(ax @ R @ ax, -1, 1)))
        w4 = np.sqrt(max(0, 1 + np.trace(R))) / 2; q = np.array([R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1]]) / max(4 * w4, 1e-6); tw = np.degrees(2 * np.arctan2(q @ ax, w4)); tw = (tw + 180) % 360 - 180
        arm.append((knick, tw * 2))   # der Unterarm hat die Hälfte schon übernommen
    alle.append((c["name"], tief, zahl, wo, arm))
    gl = lambda l: "" if ort[l] is None or tief[l] < 1.5 or not c["grips"][(l + 1) % 2] else " %s im Griff %s" % ("-RLrl"[l], np.round((ort[l] - np.array(c["grips"][(l + 1) % 2][:3])) @ np.array(c["grips"][(l + 1) % 2][3:]).reshape(3, 3).T * 1000).astype(int).tolist())
    if max(tief) > 1.5 or max(arm[0][0], arm[1][0]) > 62 or "ruhe" in c["name"]: print("%-26s Hand R %4.1f (%3d) L %4.1f (%3d) | Arm R %4.1f L %4.1f | Knick R %3.0f L %3.0f  Dreh R %4.0f L %4.0f %s" % (c["name"], tief[1], zahl[1], tief[2], zahl[2], tief[3], tief[4], arm[0][0], arm[1][0], arm[0][1], arm[1][1], (wo[1] or wo[2] or wo[3] or wo[4]) + "".join(gl(l) for l in (1, 2, 3, 4))))
print("FERTIG", len(alle))
