"""Griffhaltungen zu hand_rig.glb: für Stiele mit Radius r schließt jeder Finger, bis er anliegt. Gibt die Tabelle für scripts/hand_pose.gd aus.
python -I tools/solve_grips.py ORDNER (hand_netz.npz aus make_hands.py)"""
import sys, numpy as np
D = sys.argv[1]; Z = np.load(D + "/hand_netz.npz"); P = Z["P"].astype(float); W = Z["W"]; N = [str(x) for x in Z["N"]]; K = ["f1", "f2", "f3", "f4", "th"]; J = {k: Z["J_" + k].astype(float) for k in K}; R = {k: Z["R_" + k] for k in K}
n_ = lambda v: v / np.linalg.norm(v)
def frame(y, up): y = n_(y); z = n_(up - y * (up @ y)); return np.stack([np.cross(y, z), y, z], 1)
REST = {k: [frame(J[k][i + 1] - J[k][i], np.array([0, 0, 1.]) if k != "th" else np.array([-.42, -.10, .90])) for i in range(3)] for k in K}
def rot(a, w): w = np.radians(w); c, s = np.cos(w), np.sin(w); return {"x": np.array([[1, 0, 0], [0, c, -s], [0, s, c]]), "y": np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]), "z": np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])}[a]
def kette(k, w):   # w: Finger [Grund, Mitte, Ende]; Daumen [beugen, spreizen, drehen, Mitte, Ende] -> je Knochen (Drehung, Ursprung)
    L = [rot("x", -w[0]), rot("x", -w[1]), rot("x", -w[2])] if k != "th" else [rot("z", w[1]) @ rot("x", -w[0]) @ rot("y", w[2]), rot("x", -w[3]), rot("x", -w[4])]
    B = []; o = J[k][0]; M = np.eye(3)
    for i in range(3): f = M @ REST[k][i] @ L[i]; B.append((f @ REST[k][i].T, o)); M = f @ REST[k][i].T; o = o + M @ (J[k][i + 1] - J[k][i])
    return B, o
def punkte(k, w, idx):   # Netzpunkte dieses Fingers
    B, _ = kette(k, w); q = P[idx] * W[idx, 0:1]
    for i, c in enumerate("abc"): M, o = B[i]; q = q + ((P[idx] - J[k][i]) @ M.T + o) * W[idx, N.index(k + c)][:, None]
    return q
IDX = {k: np.where(sum(W[:, N.index(k + c)] for c in "abc") > .02)[0] for k in K}; PALM = np.where(W[:, 0] > .5)[0]
def knochen(k, w): B, e = kette(k, w); return [B[0][1], B[1][1], B[2][1], e]
def segabst(a, b, c, d):   # Strecke-Strecke, grob abgetastet
    t = np.linspace(0, 1, 7)[:, None]; p = a + (b - a) * t; q = c + (d - c) * t; return np.linalg.norm(p[:, None] - q[None], axis=-1).min()
def loese(r, phi, vor=None):   # vor: Daumen des Nachbargriffs, sonst springt er zwischen zwei Haltungen
    s, c = np.sin(np.radians(phi)), np.cos(np.radians(phi)); d = np.array([-c, s, 0]); zz = np.array([s, c, 0]); y0 = .079 - .28 * max(0, r - .008)
    ab = lambda q, o: np.linalg.norm((q - o) - np.outer((q - o) @ d, d), axis=1); z = -.004 - r
    fl = PALM[(P[PALM, 1] > .0)]
    while ab(P[fl], np.array([0, y0, z])).min() < r + .0002: z -= .0004
    o = np.array([0, y0, z]); w = {}
    for k in K[:4]:
        a = [0., 0., 0.]; ix = IDX[k]; dom = np.argmax(W[ix][:, [N.index(k + x) for x in "abc"]], 1)
        def frei(a):
            q = punkte(k, a, ix); h = knochen(k, a)
            if ab(q, o).min() < r + .0002: return False
            for p, rr in ((h[2], R[k][2]), (h[3], R[k][3])):   # Finger nicht in die Handfläche
                if p[1] < .088 and p[2] > -.0165 - rr: return False
            return True
        # vom gestreckten Finger aus gemeinsam schließen, dann Glied für Glied nachziehen
        M = (88, 105, 65); v = np.array([.75, 1., .55]); lief = [1, 1, 1]
        while any(lief):
            for i in (0, 1, 2):
                if not lief[i]: continue
                b = list(a); b[i] += 1.0 * v[i]
                if b[i] <= M[i] and frei(b): a = b
                else: lief[i] = 0
            if not any(lief):
                for i in (2, 1, 0):
                    b = list(a); b[i] += 1.
                    if b[i] <= M[i] and frei(b): lief[i] = 1
        w[k] = a
    # Daumen: Zufallssuche, Kuppe an den Stiel gegenüber den Fingern, nicht durch Finger oder Stiel
    rng = np.random.default_rng(1); best = (9e9, None); hk = {k: knochen(k, w[k]) for k in K[:4]}
    def kosten(a):
        h = knochen("th", a); e = 0.
        for i in range(3):
            t = np.linspace(0, 1, 6)[:, None]; q = h[i] + (h[i + 1] - h[i]) * t; rr = R["th"][i] + (R["th"][i + 1] - R["th"][i]) * t[:, 0] + .0008; e += 4e3 * np.maximum(0, r + rr - ab(q, o)).sum()
            for k in K[:4]:
                for j in range(3): e += 4e3 * max(0, R["th"][i + 1] + R[k][j] * .97 - segabst(h[i], h[i + 1], hk[k][j], hk[k][j + 1])) if i > 0 else 0
        e += 250 * max(0, ab(h[3][None], o)[0] - r - R["th"][3]); e += 90 * max(0, ab(h[2][None], o)[0] - r - R["th"][2])
        zi = o + d * (.030 if r < .03 else .028) + np.array([0, .3 * r, -(r + .010)]); e += 60 * np.linalg.norm(h[3] - zi)
        if vor is not None: e += .03 * np.abs(np.asarray(a) - vor).sum()
        if vor is not None: e += 3 * max(0, (r - ab(punkte("th", a, IDX["th"]), o).min()) * 1000 - .2)   # echtes Netz
        return e + .004 * (abs(a[0]) * .5 + abs(a[1]) * .5 + abs(a[2]) * .7 + abs(a[3] - 20) * .4 + abs(a[4] - 25) * .4)
    lo, hi = np.array([-20, -45, -50, 0, 0.]), np.array([55, 45, 70, 60, 75.])
    if vor is not None: best = (kosten(vor), np.array(vor))
    for t in range(1500 if vor is None else 0):
        a = lo + (hi - lo) * rng.random(5); e = kosten(a)
        if e < best[0]: best = (e, a)
    st = 12. if vor is None else 5.
    for t in range(1500 if vor is None else 700):
        a = np.clip(best[1] + rng.normal(0, st, 5), lo, hi); e = kosten(a); st = max(.7, st * .998)
        if e < best[0]: best = (e, a)
    a = best[1]
    for _ in range(40):   # echtes Netz: Rest herausdrehen
        q = punkte("th", a, IDX["th"]); m = ab(q, o).min()
        if m >= r - .0003: break
        a = a + np.array([-1, 0, 0, -.5, -.5]); a = np.clip(a, lo, hi)
    w["th"] = list(a); tief = {k: round((r - ab(punkte(k, w[k], IDX[k]), o).min()) * 1000, 1) for k in K}
    return o, phi, w, tief, best[0]
def tiefe(r, phi, o, w):
    s, c = np.sin(np.radians(phi)), np.cos(np.radians(phi)); d = np.array([-c, s, 0]); e = []
    for k in K: q = punkte(k, w[k], IDX[k]) - o; q = q - np.outer(q @ d, d); e.append((r - np.linalg.norm(q, axis=1).min()) * 1000)
    return e
if __name__ == "__main__":
    RR = (4, 8, 12, 16, 20, 25, 28, 31, 34, 38); FF = (8, 14, 22, 31); NR = len(RR); E = {}
    E[3, 1] = loese(.016, 14)
    for i in (4, 5, 6, 7, 8, 9, 2, 1, 0): E[i, 1] = loese(RR[i] / 1000, 14, E[i - 1 if i > 3 else i + 1, 1][2]["th"])
    for j in (0, 2, 3):
        for i in range(NR):   # von beiden Nachbarn aus, der bessere zählt
            E[i, j] = min([loese(RR[i] / 1000, FF[j], E[n][2]["th"]) for n in ((i, 1 if j < 3 else 2), (i - 1, j)) if n in E], key=lambda x: x[4] + 5 * max(0, x[3]["th"]))
    for j in range(4):
        for i in range(NR): print("#", FF[j], RR[i], E[i, j][3], "K %.2f" % E[i, j][4])
        open(D + "/griffe_%d.txt" % FF[j], "w").write("\n".join("\t[%.3f, %.4f, %.4f, [%s]]," % (RR[i] / 1000, E[i, j][0][1], E[i, j][0][2], ", ".join("[" + ", ".join("%.2f" % np.radians(x) for x in E[i, j][2][k]) + "]" for k in K)) for i in range(NR)))
    for j in (0, 1, 2):   # Probe zwischen den Stützstellen
        for i in range(NR - 1):
            N4 = [E[i, j], E[i + 1, j], E[i, j + 1], E[i + 1, j + 1]]; o = sum(x[0] for x in N4) / 4; w = {k: np.mean([x[2][k] for x in N4], 0) for k in K}
            print("dazwischen", FF[j], RR[i], np.round(tiefe((RR[i] + RR[i + 1]) / 2000, (FF[j] + FF[j + 1]) / 2, o, w), 1))
