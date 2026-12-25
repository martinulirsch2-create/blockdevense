"""Handwaffen in echten Maßen: sword_wood/iron/silver.glb, hand_bow.glb, hand_crossbow.glb (assets/models/items).
Koordinaten wie im Spiel: Griffmitte im Ursprung, +Y hoch bzw. Klinge, vorn = +Z (Schneide, Schussrichtung). Bogen und Armbrust haben die
Form "draw" (0 = entspannt, 1 = gespannt): die Wurfarme biegen sich nach hinten, die Sehne behält ihre Länge.
Holz, Leder, Stahl usw. sind Knoten-Materialien, die auf eine Textur je Waffe gebacken werden.
Aufruf: blender -b --factory-startup --python tools/make_weapons.py -- assets/models/items [name]"""
import bpy, bmesh, sys, os, math, tempfile, numpy as np
from math import sin, cos, pi, sqrt
a = sys.argv[sys.argv.index("--") + 1:]; OUT = os.path.abspath(a[0]); NUR = a[1:]; TMP = tempfile.mkdtemp()
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(min(1, max(0, (x - a) / (b - a))))
V = np.array

class Teil:   # sammelt Netze: Punkte entspannt/gespannt, Faserkoordinaten in Metern (längs, quer), Material je Fläche
    def __init__(s): s.p, s.q, s.uv, s.f, s.m = [], [], [], [], []
    def rohr(s, mat, ringe, ringe2=None, zu=True):
        """ringe: Liste von Punktringen (n x 3) hintereinander; Enden geschlossen."""
        R = np.array(ringe, float); R2 = np.array(ringe2, float) if ringe2 is not None else R; k, n = R.shape[:2]; o = len(s.p)
        c = R.mean(1); u = np.r_[0, np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))]; big = R[k // 2]; w = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.vstack([big, big[:1]]), axis=0), axis=1))]
        for i in range(k):
            for j in range(n): s.p.append(R[i, j]); s.q.append(R2[i, j])
        L = lambda i, j: o + i * n + j % n
        for i in range(k - 1):
            for j in range(n): s.f.append((L(i, j), L(i, j + 1), L(i + 1, j + 1), L(i + 1, j))); s.uv.append(((u[i], w[j]), (u[i], w[j + 1]), (u[i + 1], w[j + 1]), (u[i + 1], w[j]))); s.m.append(mat)
        for i in ((0, k - 1) if zu else ()):
            s.f.append(tuple(L(i, j) for j in range(n))); s.uv.append(tuple((u[i] + (R[i, j] - c[i]) @ V([.3, .5, .8]) * .3, w[j] * .3) for j in range(n))); s.m.append(mat)

def oval(c, ax, ay, rx, ry, n=16, e=1.0):   # Ring um c; e < 1 = kantiger
    t = np.linspace(0, 2 * pi, n, endpoint=False) + pi / n; f = lambda v: np.sign(v) * np.abs(v) ** e; return V(c, float) + np.outer(f(np.cos(t)) * rx, ax) + np.outer(f(np.sin(t)) * ry, ay)
def dreh(T, mat, c, ax, prof, n=24):   # Drehkörper um ax: prof [(längs, Radius)]
    ax = V(ax, float); u = V([0, 0, 1.]) if abs(ax[2]) < .9 else V([1., 0, 0]); v = np.cross(ax, u); T.rohr(mat, [oval(V(c) + ax * l, u, v, r, r, n) for l, r in prof])
def zug(T, mat, pts, r, n=8, pts2=None):   # dünner Strang durch Punkte
    def ringe(P):
        P = V(P, float); R = []; up = V([.31, .2, .93])
        for i in range(len(P)): t = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]; t /= np.linalg.norm(t); x = np.cross(t, up); x /= np.linalg.norm(x); q = r[i] if hasattr(r, "__len__") else r; R.append(oval(P[i], x, np.cross(t, x), q, q, n))
        return R
    T.rohr(mat, ringe(pts), ringe(pts2) if pts2 is not None else None)

# ---------- Materialien
def mat(name, dunkel, hell, rau, metall=0., art="holz"):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; N = t.nodes; N.clear(); L = t.links.new;
    uv = N.new("ShaderNodeUVMap"); uv.uv_map = "faser"; mp = N.new("ShaderNodeMapping"); L(uv.outputs[0], mp.inputs[0])
    def rausch(sk, det=6, rough=.6, dist=0.): x = N.new("ShaderNodeMapping"); L(uv.outputs[0], x.inputs[0]); x.inputs["Scale"].default_value = (*sk, 1); n = N.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 1; n.inputs["Detail"].default_value = det; n.inputs["Roughness"].default_value = rough; n.inputs["Distortion"].default_value = dist; L(x.outputs[0], n.inputs[0]); return n.outputs[0]
    def rechne(op, p, q): n = N.new("ShaderNodeMath"); n.operation = op; [L(v, n.inputs[i]) if not isinstance(v, (int, float)) else setattr(n.inputs[i], "default_value", v) for i, v in enumerate((p, q))]; return n.outputs[0]
    def rampe(v, *st):
        n = N.new("ShaderNodeValToRGB"); e = n.color_ramp.elements
        while len(e) < len(st): e.new(.5)
        for x, (pos, c) in zip(e, st): x.position = pos; x.color = (*c, 1) if len(c) == 3 else c
        L(v, n.inputs[0]); return n.outputs[0]
    g = lambda x: (x, x, x)
    if art == "holz": h = rechne("ADD", rechne("MULTIPLY", rausch((9, 260), 8, .65, .4), .65), rechne("MULTIPLY", rausch((14, 40), 4), .35)); hub = .0005
    elif art == "leder":   # schräg gewickelter Riemen, Kanten vertieft
        x = N.new("ShaderNodeSeparateXYZ"); L(uv.outputs[0], x.inputs[0]); w = rechne("FRACT", rechne("ADD", rechne("MULTIPLY", x.outputs[0], 1 / .013), rechne("MULTIPLY", x.outputs[1], 1 / .095)), 0)
        kante = rampe(w, (0, g(0)), (.1, g(.85)), (.5, g(1)), (.9, g(.85)), (1, g(0))); h = rechne("ADD", rechne("MULTIPLY", kante, .7), rechne("MULTIPLY", rausch((420, 420), 5), .3)); hub = .0016
    elif art == "schnur":
        x = N.new("ShaderNodeSeparateXYZ"); L(uv.outputs[0], x.inputs[0]); w = rechne("FRACT", rechne("ADD", rechne("MULTIPLY", x.outputs[0], 1 / .0045), rechne("MULTIPLY", x.outputs[1], 1 / .014)), 0); h = rechne("ADD", rechne("MULTIPLY", rampe(w, (0, g(0)), (.5, g(1)), (1, g(0))), .75), rechne("MULTIPLY", rausch((900, 900), 3), .25)); hub = .0008
    elif art == "gewebe":   # grobes Leinen: Kette und Schuss, ungleich dicke Fäden, ein paar Falten längs
        x = N.new("ShaderNodeSeparateXYZ"); L(uv.outputs[0], x.inputs[0]); wob = rechne("MULTIPLY", rausch((130, 130), 3), .7); fd = lambda i, d: rechne("ABSOLUTE", rechne("SINE", rechne("ADD", rechne("MULTIPLY", x.outputs[i], pi / d), wob), 0), 0)
        ueber = rechne("MULTIPLY", rechne("SINE", rechne("MULTIPLY", x.outputs[0], pi / .0011), 0), rechne("SINE", rechne("MULTIPLY", x.outputs[1], pi / .0011), 0)); fa = rechne("ADD", rechne("MULTIPLY", rechne("MAXIMUM", fd(0, .0011), fd(1, .0011)), .45), rechne("MULTIPLY", ueber, .14))
        h = rechne("ADD", fa, rechne("ADD", rechne("MULTIPLY", rausch((24, 190), 4), .32), rechne("MULTIPLY", rausch((55, 60), 5, .7), .18))); hub = .0009
    else: h = rechne("ADD", rechne("MULTIPLY", rausch((25, 700), 6, .7), .5), rechne("MULTIPLY", rausch((60, 70), 7, .7), .5)); hub = .00012 if art == "stahl" else .0005   # Schleifspuren und Flecken
    ao = N.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = .02; ao.samples = 8; dunk = rampe(ao.outputs["AO"], (.25, g(.28)), (.95, g(1)))
    geo = N.new("ShaderNodeNewGeometry"); rand = rampe(geo.outputs["Pointiness"], (.5, g(0)), (.56, g(1)))   # abgegriffene Kanten heller
    f = rampe(h, (.3, dunkel), (.7, hell)); mx = N.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.inputs[0].default_value = 1; L(f, mx.inputs[6]); L(dunk, mx.inputs[7])
    m2 = N.new("ShaderNodeMix"); m2.data_type = "RGBA"; L(rechne("MULTIPLY", rand, .35), m2.inputs[0]); L(mx.outputs[2], m2.inputs[6]); m2.inputs[7].default_value = (*[min(1, c * 1.5) for c in hell], 1)
    rr = rechne("ADD", rechne("MULTIPLY", rechne("SUBTRACT", .5, h), .5), rau); cm = N.new("ShaderNodeCombineColor"); L(rechne("MAXIMUM", rechne("MINIMUM", rr, 1.), .08), cm.inputs[1]); cm.inputs[2].default_value = metall
    bp = N.new("ShaderNodeBump"); bp.inputs["Distance"].default_value = hub; bp.inputs["Strength"].default_value = 1; L(h, bp.inputs["Height"]); em = N.new("ShaderNodeEmission"); bs = N.new("ShaderNodeBsdfDiffuse"); L(bp.outputs[0], bs.inputs["Normal"]); o = N.new("ShaderNodeOutputMaterial"); im = N.new("ShaderNodeTexImage"); im.name = "ZIEL"
    m["e"] = 1; stell = {"farbe": lambda: (L(m2.outputs[2], em.inputs[0]), L(em.outputs[0], o.inputs[0])), "rm": lambda: (L(cm.outputs[0], em.inputs[0]), L(em.outputs[0], o.inputs[0])), "normal": lambda: L(bs.outputs[0], o.inputs[0])}; STELL[name] = (m, stell); return m
STELL = {}

def fertig(name, T, gr=1024):
    me = bpy.data.meshes.new(name); B = lambda p: (p[0], -p[2], p[1]); me.from_pydata([B(p) for p in T.p], [], T.f); namen = sorted(set(T.m)); [me.materials.append(STELL[n][0]) for n in namen]
    ul = me.uv_layers.new(name="faser")
    for pl, uv, m in zip(me.polygons, T.uv, T.m):
        pl.material_index = namen.index(m); pl.use_smooth = True
        for l, q in zip(pl.loop_indices, uv): ul.data[l].uv = q
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); me.set_sharp_from_angle(angle=math.radians(38))
    atlas = me.uv_layers.new(name="atlas"); me.uv_layers.active = atlas; bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.004, scale_to_bounds=False); bpy.ops.object.mode_set(mode="OBJECT")
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 12; sc.render.threads_mode = "FIXED"; sc.render.threads = max(2, (os.cpu_count() or 4) // 2); B = {}
    for art in ("farbe", "rm", "normal"):
        im = bpy.data.images.new("%s_%s" % (name, art), gr, gr); im.colorspace_settings.name = "sRGB" if art == "farbe" else "Non-Color"
        for n in namen: m, st = STELL[n]; st[art](); z = m.node_tree.nodes["ZIEL"]; z.image = im; [setattr(x, "select", x == z) for x in m.node_tree.nodes]; m.node_tree.nodes.active = z
        bpy.ops.object.bake(type="NORMAL" if art == "normal" else "EMIT", margin=6); im.file_format = "JPEG"; im.filepath_raw = os.path.join(TMP, im.name + ".jpg"); im.save(quality=92); x = bpy.data.images.load(im.filepath_raw); x.colorspace_settings.name = im.colorspace_settings.name; B[art] = x
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; bs = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED"); tx = {k: t.nodes.new("ShaderNodeTexImage") for k in B}
    for k in B: tx[k].image = B[k]
    t.links.new(tx["farbe"].outputs[0], bs.inputs["Base Color"]); sp = t.nodes.new("ShaderNodeSeparateColor"); t.links.new(tx["rm"].outputs[0], sp.inputs[0]); t.links.new(sp.outputs[1], bs.inputs["Roughness"]); t.links.new(sp.outputs[2], bs.inputs["Metallic"]); nm = t.nodes.new("ShaderNodeNormalMap"); t.links.new(tx["normal"].outputs[0], nm.inputs["Color"]); t.links.new(nm.outputs[0], bs.inputs["Normal"])
    me.materials.clear(); me.materials.append(m); me.uv_layers.remove(me.uv_layers["faser"]); [setattr(p, "material_index", 0) for p in me.polygons]
    if any((V(p) != V(q)).any() for p, q in zip(T.p, T.q)):
        o.shape_key_add(name="Basis"); k = o.shape_key_add(name="draw", from_mix=False)
        for i, q in enumerate(T.q): k.data[i].co = (q[0], -q[2], q[1])
    p = os.path.join(OUT, name + ".glb"); bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", use_selection=True, export_image_format="AUTO", export_yup=True, export_morph=True, export_morph_normal=True, export_tangents=False)
    print("FERTIG", name, sum(len(f) - 2 for f in T.f), "Dreiecke", os.path.getsize(p) // 1024, "KB"); bpy.data.objects.remove(o)

# ---------- Schwert: Klinge +Y, Schneiden ±Z, flache Seiten ±X
def schwert(name, holz, stahl, griff, beschlag):
    T = Teil(); d = .0085 if holz else .0048; y0, y1 = .072, .80; R = []
    for y in [y0, y0 + .02, *np.linspace(y0 + .06, y1 - .09, 14), *(y1 - .09 * (1 - np.sin(np.linspace(.12, 1, 8) * pi / 2)))]:
        k = (y - y0) / (y1 - y0); w = .0265 - .0065 * k; spitz = min(1, max(0, (y1 - y) / .09)) ** .62; w = max(w * spitz, .0006); t = max(d * (1 - .3 * k) * (.35 + .65 * spitz), .0006); rinne = (0 if holz else .55) * (1 - ss(.52, .66, k))
        z = [1, .72, .40, .22, 0, -.22, -.40, -.72]; x = [.06, .62, 1, 1 - rinne, 1 - rinne, 1 - rinne, 1, .62]; vor = [(x[i] * t, y, z[i] * w) for i in range(8)]; R.append(vor + [(-.06 * t, y, -w)] + [(-x[i] * t, y, z[i] * w) for i in range(7, 0, -1)])
    R = [r[:8] + [(.06 * r[1][0], r[0][1], r[8][2])] + r[8:] + [(-r[0][0], r[0][1], r[0][2])] for r in R]
    T.rohr(stahl, R)
    P = [];   # Parierstange, leicht zur Klinge gebogen, Enden verdickt
    for z in np.linspace(-.098, .098, 21): k = abs(z) / .098; v = 1 + .55 * ss(.8, .95, k) - .1 * ss(0, .6, k); P.append(oval((0, .066 + .013 * k * k, z), (1, 0, 0), (0, 1, 0), .0078 * v, .0068 * v, 16, .75))
    P = [oval((0, .079, -.1), (1, 0, 0), (0, 1, 0), .006, .005, 16)] + P + [oval((0, .079, .1), (1, 0, 0), (0, 1, 0), .006, .005, 16)]; T.rohr(beschlag, P)
    T.rohr(beschlag, [oval((0, y, 0), (1, 0, 0), (0, 0, 1), x, z, 20) for y, x, z in ((.055, .0135, .0175), (.056, .0155, .02), (.066, .0155, .021))])
    T.rohr(griff, [oval((0, y, 0), (1, 0, 0), (0, 0, 1), .0118 + .0018 * cos(y * 38), .0148 + .0024 * cos(y * 38), 20) for y in np.linspace(-.062, .058, 18)])
    dreh(T, beschlag, (0, -.066, 0), (0, 1, 0), [(-.004, .013), (-.002, .0165), (.004, .0165), (.006, .013)])
    if holz: dreh(T, beschlag, (0, -.084, 0), (0, 1, 0), [(-.019, .003), (-.017, .011), (-.009, .018), (0, .0205), (.009, .018), (.016, .012)])
    else: dreh(T, beschlag, (0, -.09, 0), (1, 0, 0), [(-.0125, .004), (-.0125, .011), (-.0095, .0135), (-.0085, .0215), (-.005, .025), (.005, .025), (.0085, .0215), (.0095, .0135), (.0125, .011), (.0125, .004)], 32)   # Scheibenknauf
    fertig(name, T)

# ---------- Bogenlinie: Winkel der Wurfarme längs der Bogenlänge, hinten = Richtung Schütze
def arm(theta, L, n=40):   # -> Punkte (hoch, nach hinten) und Winkel
    s = np.linspace(0, L, n); th = V([theta(x) for x in s]); m = (th[1:] + th[:-1]) / 2; ds = np.diff(s); return s, np.r_[0, np.cumsum(np.cos(m) * ds)], np.r_[0, np.cumsum(np.sin(m) * ds)], th
def sehne(tipo, tipu, lang, h):   # Nockpunkt auf Höhe h, sodass die Sehne ihre Länge behält
    lo, hi = max(tipo[1], tipu[1]), 2.
    for _ in range(60):
        z = (lo + hi) / 2; l = math.dist(tipo, (h, z)) + math.dist(tipu, (h, z)); lo, hi = (z, hi) if l < lang else (lo, z)
    return z

def bogen():
    T = Teil(); L = .60; th = lambda g: lambda s: g * ss(.06, .40, s) - .62 * ss(.42, .60, s); e, sp = arm(th(.40), L), arm(th(.84), L); H = .055   # H: Höhe des Nockpunkts über der Griffmitte
    ring = lambda A, i, sg, wx, wd, n=16, e_=.8: (lambda c, nrm: oval(c, (1, 0, 0), nrm, wx, wd, n, e_))((0, sg * A[1][i], -A[2][i]), (0, -sg * sin(A[3][i]), -cos(A[3][i])))
    bx = lambda s: .0135 + .0045 * ss(.05, .13, s) - .0125 * ss(.2, .6, s); bd = lambda s: .0165 - .0085 * ss(.05, .16, s) - .0022 * ss(.3, .6, s)
    for sg in (1, -1):
        I = [i for i in range(40) if e[0][i] < .575]; T.rohr("eibe", [ring(e, i, sg, bx(e[0][i]), bd(e[0][i])) for i in I], [ring(sp, i, sg, bx(sp[0][i]), bd(sp[0][i])) for i in I])
        I = [i for i in range(40) if e[0][i] >= .553]; f = lambda s: 1.25 - .45 * ss(.575, .6, s); T.rohr("horn", [ring(e, i, sg, bx(e[0][i]) * f(e[0][i]), bd(e[0][i]) * f(e[0][i])) for i in I], [ring(sp, i, sg, bx(sp[0][i]) * f(sp[0][i]), bd(sp[0][i]) * f(sp[0][i])) for i in I])
        for lo, hi in ((.085, .12), (.36, .385)): I = [i for i in range(40) if lo <= e[0][i] <= hi + .012]; T.rohr("zwirn", [ring(e, i, sg, bx(e[0][i]) + .0014, bd(e[0][i]) + .0014) for i in I], [ring(sp, i, sg, bx(sp[0][i]) + .0014, bd(sp[0][i]) + .0014) for i in I])
    T.rohr("leder", [oval((0, y, 0), (1, 0, 0), (0, 0, 1), .0158 + .0012 * cos(y * 45), .0195 + .0014 * cos(y * 45), 20, .8) for y in np.linspace(-.062, .062, 16)])
    T.rohr("horn", [oval((.0175, .0655, z), (1, 0, 0), (0, 1, 0), .006, .0022, 10) for z in (-.012, -.008, .008, .012)])   # Pfeilauflage (links aus Sicht des Schützen)
    spitze = lambda A: (A[1][-3], A[2][-3] + .006)
    def seil(A, zug):
        o = spitze(A); u = (-o[0], o[1]); z = sehne(o, u, 2 * spitze(e)[0], H) if zug else o[1]; k = np.linspace(0, 1, 15); P = [(0, o[0] + (H - o[0]) * t, -(o[1] + (z - o[1]) * t)) for t in k] + [(0, H + (u[0] - H) * t, -(z + (u[1] - z) * t)) for t in k[1:]]; return P, z
    (a_, za), (b_, zb) = seil(e, False), seil(sp, True); r = [.0032 if abs(p[1] - H) < .06 or abs(p[1]) > .48 else .0021 for p in a_]; zug_(T, a_, b_, r); print("BOGEN Sehne entspannt %.3f gespannt %.3f hinter dem Griff, Nockhöhe %.3f, Höhe %.2f" % (za, zb, H, 2 * e[1][-1])); fertig("hand_bow", T)
def angel(name, fein):
    """Angel ohne Rolle, wie im Mittelalter: Griffmitte im Ursprung, Rute nach +Y, die Schnur läuft an der Rute entlang zur Spitze (0, 1.3)."""
    T = Teil(); w = .35 if fein else 1.
    k = lambda y: ss(.12, .5, y) * (1 - ss(1.12, 1.3, y))   # krumm nur zwischen Griff und Spitze
    m = lambda y: V([w * k(y) * (.012 * sin(y * 7.1) + .006 * sin(y * 15.3 + 1)), y, w * k(y) * (.010 * sin(y * 5.7 + 2) + .005 * sin(y * 17.1))])
    knoten = [] if fein else [.24, .405, .53, .70, .83, .97, 1.09]
    r = lambda y: .0142 - .0112 * ss(-.05, 1.35, y) ** .85 + sum(.0022 * math.exp(-((y - q) / .010) ** 2) for q in knoten)
    ys = sorted(set([round(v, 4) for v in np.linspace(-.19, 1.3, 90)] + [q + d for q in knoten for d in (-.012, -.005, 0, .005, .012)]))
    X, Z = V([1., 0, 0]), V([0, 0, 1.]); T.rohr("eiche" if fein else "hasel", [oval(m(y), X, Z, r(y), r(y), 12) for y in ys])
    for i, q in enumerate(knoten[1:]):   # abgeschnittene Zweigansätze
        a = i * 2.4; d = V([cos(a), .75, sin(a)]); d /= np.linalg.norm(d); u = np.cross(d, V([.1, .2, .97])); u /= np.linalg.norm(u); c = m(q)
        T.rohr("hasel", [oval(c + d * (r(q) * .3 + s), u, np.cross(d, u), f * r(q), f * r(q), 8) for s, f in ((0, .62), (.006, .5), (.011, .44))])
    T.rohr("leder" if fein else "leder_alt", [oval((0, y, 0), X, Z, .0166 + .0006 * cos(y * 60), .0166 + .0006 * cos(y * 60), 20) for y in np.linspace(-.1, .1, 18)])
    band = "messing" if fein else "zwirn"; d = .0012 if fein else .0021
    for lo, hi in ((-.112, -.098), (.098, .112), (.30, .318), (.62, .64), (.92, .938), (1.18, 1.196)):   # Wicklungen halten die Schnur
        T.rohr(band, [oval(m(y), X, Z, r(y) + e + (.0022 if abs(y) < .12 else 0), r(y) + e + (.0022 if abs(y) < .12 else 0), 14) for y, e in ((lo, d * .4), (lo + .002, d), (hi - .002, d), (hi, d * .4))])
    T.rohr("horn" if fein else "hasel", [oval((0, y, 0), X, Z, q, q, 16) for y, q in ((-.205, .008), (-.202, .0165), (-.192, .0178), (-.184, .0165), (-.18, .012))])
    zug(T, "sehne", [m(y) + (r(y) + .0012) * V([cos(y * 9), 0, sin(y * 9)]) for y in np.linspace(.105, 1.292, 70)], .0011, 5)   # Schnur in weiten Windungen
    t = np.linspace(0, 2 * pi, 13); zug(T, band if fein else "sehne", [m(1.3) + V([0, .006 + .006 * sin(x), .006 * cos(x)]) for x in t], .0012, 5)   # Schlaufe an der Spitze
    fertig(name, T)
def zug_(T, p, q, r): zug(T, "sehne", p, r, 8, q)

def armbrust():
    T = Teil(); O = lambda z, y, w, h, e=.55: oval((0, y, z), (1, 0, 0), (0, 1, 0), w, h, 20, e)
    T.rohr("nuss", [O(*r) for r in ((-.30, -.030, .017, .040), (-.297, -.030, .020, .044), (-.24, -.024, .021, .042), (-.17, -.012, .020, .031), (-.10, -.003, .0175, .0225), (-.05, 0, .0165, .0205), (0, 0, .0165, .0205), (.03, .001, .0175, .022), (.055, .004, .0225, .029), (.09, .006, .0235, .029), (.20, .008, .0225, .026), (.30, .009, .0215, .024), (.375, .009, .021, .024), (.38, .009, .017, .02))])
    top = .034
    for sg in (-1, 1): T.rohr("horn", [oval((sg * .0095, top - .0005, z), (1, 0, 0), (0, 1, 0), .006, .0022, 10, .6) for z in (.105, .11, .37, .375)])   # Bolzenrinne: zwei Beinleisten
    for sg in (-1, 1): T.rohr("eisen", [oval((sg * .0238, .006, z), (1, 0, 0), (0, 1, 0), .0016, h, 12, .6) for z, h in ((.045, .012), (.05, .017), (.115, .017), (.12, .012))])   # Seitenbleche
    for z in (.062, .105):
        for sg in (-1, 1): dreh(T, "eisen", (sg * .0246, .006, z), (sg, 0, 0), [(0, .0045), (.0014, .004), (.0024, .002)], 10)
    dreh(T, "horn", (-.0115, .030, .078), (1, 0, 0), [(0, .010), (.0005, .0112), (.0225, .0112), (.023, .010)], 20)   # Nuss
    zug(T, "eisen", [(0, -.012, -.002), (0, -.028, .004), (0, -.041, .002), (0, -.050, -.006)], [.0036, .0036, .0032, .0026])   # Abzug vor der Hand
    ga = np.array([0, .92, .392]); gz = np.array([0, -.392, .92]); gm = np.array([0, -.086, -.074])   # Handgriff unterm Schaft, schräg wie eine Faust
    T.rohr("nuss", [oval(gm + ga * s, (1, 0, 0), gz, w, h, 20, .85) for s, w, h in ((-.060, .012, .014), (-.057, .0175, .0195), (-.050, .0185, .021), (-.043, .0165, .0185), (-.02, .0165, .0185), (.01, .016, .018), (.035, .0155, .0175), (.056, .0155, .019), (.072, .015, .022), (.082, .013, .023))])
    T.rohr("leder", [oval(gm + ga * s, (1, 0, 0), gz, w, h, 20, .85) for s, w, h in ((-.040, .0168, .0188), (-.039, .0178, .0195), (0, .0174, .0192), (.036, .0166, .0186), (.037, .0156, .0176))])
    th = lambda g: lambda s: .12 + g * ss(.02, .22, s) - .25 * ss(.24, .30, s); L = .31; e, sp = arm(th(.42), L, 28), arm(th(.74), L, 28); Z0 = .352; YB = .024
    ring = lambda A, i, sg: oval((sg * A[1][i], YB, Z0 - A[2][i]), (0, 1, 0), (sg * sin(A[3][i]), 0, cos(A[3][i])), .0135 - .0065 * A[0][i] / L, .0048 - .0014 * A[0][i] / L, 14, .7)
    I = range(27, 0, -1); T.rohr("stahl", [ring(e, i, -1) for i in I] + [ring(e, i, 1) for i in range(28)], [ring(sp, i, -1) for i in I] + [ring(sp, i, 1) for i in range(28)])
    for sg in (-1, 1): zug(T, "zwirn", [(sg * x, y, z) for x, y, z in ((.024, .036, .372), (.026, .024, .384), (.024, .006, .36), (.026, -.012, .335), (.023, .006, .318), (.026, .03, .33), (.024, .037, .35))], .0036)   # Verschnürung am Kreuz
    T.rohr("zwirn", [O(z, .009, .0245, .028, .6) for z in (.318, .32, .336, .338)]); T.rohr("zwirn", [O(z, .009, .0245, .028, .6) for z in (.366, .368, .378, .38)])
    t = np.linspace(-.12, pi + .12, 15); zug(T, "eisen", [(.036 * cos(x) * (1 if 1 else 0), .009, .385 + .062 * max(0, sin(x)) ** .8) for x in t], .0042)   # Steigbügel
    spitze = lambda A: (A[1][-2], A[2][-2] + .004)
    def seil(A, zug):
        o = spitze(A); z = sehne(o, (-o[0], o[1]), 2 * spitze(e)[0], 0.) if zug else o[1]; k = np.linspace(0, 1, 11); y = lambda t: YB + (top + .003 - YB) * ss(0, .8, t)
        return [(o[0] * (1 - q), y(q), Z0 - (o[1] + (z - o[1]) * q)) for q in k] + [(-o[0] * q, y(1 - q), Z0 - (z + (o[1] - z) * q)) for q in k[1:]], Z0 - z
    (a_, za), (b_, zb) = seil(e, False), seil(sp, True); zug_(T, a_, b_, .0024); print("ARMBRUST Sehne entspannt z %.3f, gespannt z %.3f" % (za, zb)); fertig("hand_crossbow", T)

def schiene(n, m):   # lederne Armschiene der Ich-Ansicht, liegt auf dem Unterarm (make_hands.py)
    T = Teil(); arm_ = lambda y: (np.interp(y, (-.20, -.16, -.12, -.08, -.045, -.015), (.0425, .0405, .0350, .0290, .0252, .0240)), np.interp(y, (-.20, -.16, -.12, -.08, -.045, -.015), (1.03, 1.06, 1.12, 1.22, 1.30, 1.32)))   # wie ARM in make_hands.py
    ring_ = lambda y, d: oval((0, y, 0), (1, 0, 0), (0, 0, 1), arm_(y)[0] + d, arm_(y)[0] / arm_(y)[1] + d, 32)
    T.rohr(m, [ring_(-.034, .0008), ring_(-.0335, .0030)] + [ring_(y, .0032) for y in np.linspace(-.036, -.160, 16)] + [ring_(-.1625, .0030), ring_(-.162, .0008)], zu=False)
    for y in (-.046, -.075, -.105, -.135, -.153): T.rohr("eisen" if y in (-.046, -.153) else m, [ring_(y - .004, .0030), ring_(y - .0036, .0048), ring_(y + .0036, .0048), ring_(y + .004, .0030)], zu=False)
    fertig(n, T)
def aermel(n, m):   # Leinenärmel am Oberarm der Ich-Ansicht: Ellbogen im Ursprung, Schulter bei -Y (make_hands.py)
    T = Teil(); r = lambda y: float(np.interp(y, (-.34, -.27, -.19, -.12, -.06, -.02), (.060, .0605, .0580, .0540, .0500, .0490)))
    falte = lambda y: .0016 * sin(y * 210) + .0011 * sin(y * 95 + 1.3)
    ring_ = lambda y, d: oval((.0012 * sin(y * 130), y, .0010 * cos(y * 115)), (1, 0, 0), (0, 0, 1), r(y) + d, r(y) * .98 + d, 36)
    T.rohr(m, [ring_(-.030, -.0045), ring_(-.0205, -.0035), ring_(-.0185, .0), ring_(-.0205, .0026)] + [ring_(y, .0020 + falte(y) * min(1, abs(y + .03) * 40)) for y in np.linspace(-.032, -.34, 34)], zu=False)
    fertig(n, T)
def wickel(n, m):   # Leinenbinde ums Handgelenk der Ich-Ansicht: Achse Y, drei Lagen schräg übereinander
    T = Teil(); BR = .0205; ST = .0118; N_ = 118; UM = 3.15; R = []
    for i in range(N_):
        t = i / (N_ - 1) * UM; w = 2 * pi * t; mitte = -.0205 + ST * t + .0016 * sin(w + .6); br = BR * (1 + .07 * sin(w * 2.3 + 1)) * (min(1, .55 + 6 * min(t, UM - t))); aus, inn = [], []
        for j in range(11):
            u = j / 10 - .5; y = mitte + u * br; r_ = .0262 - .095 * y + .0009 + .0020 * ss(.30, -.45, u) + .00055 * sin(u * 19 + w * 1.7) * sin(w * 3.1 + 2) + .0004 * sin(u * 31 + 2.1 * w) - .0010 * (2 * abs(u)) ** 6 + .0003 * t
            P = lambda q, yy=y: (cos(w) * q, yy, sin(w) * q); aus.append(P(r_)); inn.append(P(r_ - .0011))
        R.append(aus + inn[::-1])
    T.rohr(m, R); fertig(n, T)

bpy.ops.wm.read_factory_settings(use_empty=True)
mat("eibe", (.085, .032, .011), (.34, .155, .055), .52); mat("nuss", (.040, .017, .008), (.17, .078, .032), .50); mat("eiche", (.16, .085, .036), (.42, .26, .125), .68)
mat("hasel", (.050, .032, .020), (.235, .155, .090), .82); mat("leinen", (.17, .14, .10), (.44, .38, .29), .9, 0, "leder"); mat("binde", (.085, .06, .037), (.36, .285, .19), .93, 0, "gewebe"); mat("leder", (.030, .013, .007), (.13, .058, .028), .66, 0, "leder"); mat("hemd", (.115, .09, .06), (.40, .335, .245), .92, 0, "gewebe"); mat("leder_dunkel", (.013, .007, .0045), (.062, .033, .019), .6, 0, "leder"); mat("leder_alt", (.10, .065, .04), (.30, .21, .13), .85, 0, "leder"); mat("leder_blau", (.012, .018, .035), (.045, .07, .13), .6, 0, "leder")
mat("zwirn", (.09, .055, .03), (.36, .26, .16), .85, 0, "schnur"); mat("sehne", (.30, .24, .16), (.62, .54, .40), .8, 0, "schnur"); mat("horn", (.055, .038, .026), (.42, .33, .22), .38, 0, "horn")
mat("stahl", (.30, .30, .31), (.56, .565, .58), .36, .5, "stahl"); mat("eisen", (.075, .07, .066), (.21, .20, .19), .5, .45, "eisen"); mat("messing", (.42, .25, .07), (.72, .48, .17), .36, .6, "eisen"); mat("silber", (.58, .59, .61), (.88, .89, .91), .26, .55, "stahl")
for n, f in (("sword_wood", lambda: schwert("sword_wood", True, "eiche", "leder_alt", "eiche")), ("sword_iron", lambda: schwert("sword_iron", False, "stahl", "leder", "eisen")), ("sword_silver", lambda: schwert("sword_silver", False, "silber", "leder_blau", "messing")), ("hand_bow", bogen), ("hand_crossbow", armbrust), ("rod_hazel", lambda: angel("rod_hazel", False)), ("rod_fine", lambda: angel("rod_fine", True)), ("wrist_rag", lambda: wickel("wrist_rag", "binde")), ("arm_sleeve", lambda: aermel("arm_sleeve", "hemd")), ("wrist_wrap", lambda: schiene("wrist_wrap", "leder_dunkel"))):
    if not NUR or n in NUR: f()
