"""Grabkammer des Wüstengrabs (tomb_inside.glb), gleiche Bausteine wie make_pyramid_inside.py.
Maße wie in world.gd _tomb_model: x -3,6..3,6, z -1,8..1,4, 4 m hoch, Tür 1,46 x 3,4 auf +Z. Aufruf: python tools/make_tomb_inside.py"""
import os
HERE = os.path.dirname(os.path.abspath(__file__))
kopf, rest = open(os.path.join(HERE, "make_pyramid_inside.py"), encoding="utf-8").read().split("\nH, O = ", 1)
exec(kopf)   # nur die Bausteine, nicht die Pyramide
X, Z0, Z1, H = 3.6, -1.8, 1.4, 4.0
wall([-X, 0, Z0], [1, 0, 0], 2 * X, H); wall([X, 0, Z1], [-1, 0, 0], 2 * X, H, [(X - .73, X + .73, 3.4)])
wall([X, 0, Z0], [0, 0, 1], Z1 - Z0, H); wall([-X, 0, Z1], [0, 0, -1], Z1 - Z0, H)
for o, ax, w in (([-X, 0, Z0], [1, 0, 0], 2 * X), ([X, 0, Z0], [0, 0, 1], Z1 - Z0), ([-X, 0, Z1], [0, 0, -1], Z1 - Z0)): cornice(o, ax, w, 3.1)
paving(-X, X, Z0, Z1); paving(-X, X, Z0, Z1, H, 1.5, True, .8); paving(-.73, .73, Z1, 2.2, size=1.4)
for q in (-1.9, 1.9): box([q, H - .14, -.2], [.5, .3, Z1 - Z0], SAND * .93, skip="Y")
frame([X, 0, Z1], [-1, 0, 0], X - .73, X + .73, 3.38)
b = Z0 + .04; a = np.linspace(0, 2 * np.pi, 25)   # geflügelte Sonne an der Rückwand
P = np.array([[[r * np.cos(t), 2.45 + r * np.sin(t), b + d + .03] for t in a] for r, d in ((.0, .1), (.15, .09), (.26, .05), (.33, .0))]); grid(P[::-1], GOLD, "Gold")
for sg in (-1, 1):
    for row in range(3):
        for k in range(8 - row * 2):
            L = (.44 - .025 * k) * (1 - row * .14); box([sg * (.44 + k * .21), 2.62 - row * .19 - k * .025 - L / 2 + .14, b + .05 - row * .01], [.19, L, .05], [BLUE, OCHRE, RED][row] * R.uniform(.85, 1.05), .3, "z", edge=.04)
n = {k: len(v) for k, v in M.items()}; sarcophagus(2.55, 1)
for k in M: M[k][n[k]:] = [(p + [0, 0, -.2], *q) for p, *q in M[k][n[k]:]]   # Mitte der Kammer
for x, z, k, c in ((-3.2, -1.4, 1.15, [.72, .42, .26]), (-2.65, -1.5, .8, SAND * .9), (-3.25, -.75, .7, [.66, .38, .24]), (-3.25, 1.0, .95, SAND * .86), (1.5, -1.5, .75, [.7, .4, .25])): urn(x, z, k, c)
drift(-2.7, .9, .8, .5, .14); drift(.35, 1.5, .6, .8, .1); drift(3.1, 1.15, .5, .3, .12)
lamp([-3.3, 2.0, -.2], [1, 0, 0]); lamp([3.3, 2.2, -.2], [-1, 0, 0])
exec("# schreiben" + rest.split("# schreiben", 1)[1].replace("pyramid_inside", "tomb_inside"))
