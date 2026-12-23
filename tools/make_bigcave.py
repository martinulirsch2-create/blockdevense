"""Große Höhle (bigcave.glb): Eingangshalle, Spinnennest, Rampe um die Kristallhalle, Grotte, Pilzwald, Gruft, Mine mit Schatzkammer, See, Bosshalle, Glutkammer. Innen sichtbar.
Leere Punkte P_* (Wege), K_* (Kristalle), M_* (Pilze), E_* (Gegner), O_* (Erz), T_*/R_* (Stützen, Schienen) und die Deko
D_* (Boden), C_* (Decke), W_* (Wand), Z_* (Säulen) je Raum liest das Spiel (scripts/big_cave.gd).
blender -b --factory-startup --python tools/make_bigcave.py -- <assets/models> [bild]"""
import bpy, math, random, sys
from mathutils import Vector, noise
A = sys.argv[sys.argv.index('--') + 1:]
ZWEI = 'zwei' in A; F = -1 if ZWEI else 1   # zweite Höhle: gespiegelt, andere Felsen
bpy.ops.wm.read_factory_settings(use_empty=True)
parts = []


def blob(c, r, floor=None):
    """Hohlraum: Ellipsoid, unten eben abgeschnitten."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=1, location=(0, 0, 0)); o = bpy.context.object
    for v in o.data.vertices:
        v.co = Vector((c[0] + v.co.x * r[0], c[1] + v.co.y * r[1], c[2] + v.co.z * r[2]))
        if floor is not None and v.co.z < floor: v.co.z = floor
    parts.append(o)


def tunnel(pts, r=2.1):
    """Gang entlang der Punkte (auf dem Boden), Boden eben."""
    for a, b in zip(pts, pts[1:]):
        a, b = Vector(a), Vector(b); n = max(1, round((b - a).length / .8))
        for i in range(n + 1):
            p = a.lerp(b, i / n); k = r * (1 + .12 * noise.noise(p * .3)); blob((p.x, p.y, p.z + k * .55), (k, k, k * 1.05), p.z)


blob((0, 0, .8), (6.2, 6.8, 4.8), 0)                        # Eingangshalle
tunnel([(0, 5, 0), (-1.5, 9, 0), (0, 13.2, 0)], 2.0)
C = (0, 28); blob((C[0], C[1], -4), (14.5, 14.5, 12), -9)   # Kristallhalle
ramp = []
for i in range(25):
    t = i / 24; a = math.radians(-90 + 155 * t); R = 15.4 - 1.2 * max(0, t - .85) / .15; ramp.append((C[0] + R * math.cos(a), C[1] + R * math.sin(a), -9 * t))
tunnel(ramp, 2.75)
G = (-22, 37); tunnel([(-12, 32, -9), (-16, 34, -9), (-20, 36, -9)], 1.8); blob((G[0], G[1], -7.5), (6, 5.5, 4.6), -9)   # Grotte
L = (31, 40); tunnel([(12.5, 24, -9), (17, 26, -10.5), (22, 31, -13), (25, 35, -15)], 2.2)
blob((L[0], L[1], -12.5), (12.5, 12, 8.5), -15); blob((L[0] + 2.5, L[1] + 2, -15), (8.5, 8.5, 4.2))                      # See
B = (22, 1); tunnel([(30, 30, -15), (29, 24, -17.5), (25, 18, -20), (23, 12, -22)], 2.3); blob((B[0], B[1], -18.5), (13, 12, 10.5), -22)   # Bosshalle
N = (-33, -10); NT = [(-5.4, 0, 0), (-11, -2, -1.2), (-18, -5, -4), (-25, -8, -6)]
tunnel(NT, 1.9); blob((N[0], N[1], -5), (9, 8, 5.4), -6)                                                                  # Spinnennest
W = (-49, 32); WT = [(-27, 38, -9), (-33, 37, -10.5), (-39, 35, -12)]
tunnel(WT, 2.2); blob((W[0], W[1], -10.6), (13.5, 12.5, 9), -12); blob((W[0] - 5, W[1] + 7, -10.8), (8, 7, 6.5), -12)     # Pilzwald
U = (-36, 6); UT = [(-49, 21, -12), (-48, 14, -14.2), (-44, 9, -16.6)]; U2 = [(-26, 5, -17), (-17, 4, -18.5), (-6, 3, -20.5), (4, 2, -22), (11, 1.5, -22)]
tunnel(UT, 2.0); blob((U[0], U[1], -16), (10.5, 8.5, 6.2), -17); tunnel(U2, 2.0)                                          # Gruft, Schleichweg zur Bosshalle
Q = (-8, 66); QT = [(0, 41, -9), (0, 46, -9), (-3, 52, -8.5), (-6, 57, -8)]; Q2 = [(2, 67, -8), (10, 68, -9), (18, 68, -10.4), (24, 64, -12.2), (22, 57, -14), (21.5, 49, -15), (22, 42, -15)]; Q3 = [(-18, 67, -8), (-27, 69, -7.5), (-35, 66, -7)]; J = (-42, 64)
tunnel(QT, 2.1); blob((Q[0], Q[1], -7), (11.5, 9, 7), -8); tunnel(Q2, 1.9); tunnel(Q3, 1.8); blob((J[0], J[1], -6.4), (6.5, 6, 4.8), -7)   # Mine, Stollen zum See, Schatzkammer
V = (59, 14); VT = [(29, 24, -17.5), (36, 23, -18), (43, 21, -19.5), (49, 18, -21)]
tunnel(VT, 2.1); blob((V[0], V[1], -19), (12, 11, 8.5), -21); blob((V[0] + 3, V[1] - 1, -21), (6.5, 6, 2.2))               # Glutkammer mit Lavabecken
bpy.ops.object.select_all(action='DESELECT')
for o in parts: o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]; bpy.ops.object.join(); o = bpy.context.object; o.name = 'Cave'
m = o.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = .38; bpy.ops.object.modifier_apply(modifier='r')
m = o.modifiers.new('s', 'SMOOTH'); m.factor = .5; m.iterations = 2; bpy.ops.object.modifier_apply(modifier='s')
me = o.data
if ZWEI:
    for v in me.vertices: v.co.x *= -1
    me.flip_normals()
me.update(); nor = [v.normal.copy() for v in me.vertices]
for v, n in zip(me.vertices, nor):   # Felswände uneben, Boden fast glatt; Decke mit Zapfen
    p = v.co + Vector((0, 0, 90 if ZWEI else 0)); f = max(0, -n.z) ** .5; k = 1 - .93 * f
    d = noise.fractal(p * .22, 1, 2, 4) * .9 + noise.noise(p * .9) * .28
    if n.z > .5:
        q = noise.noise(Vector((p.x * .75, p.y * .75, 3))); d -= max(0, q - .18) * 6.5 * (n.z - .5)
    v.co = v.co + n * d * k * .8
m = o.modifiers.new('d', 'DECIMATE'); m.ratio = min(1, 98000 / sum(len(p.vertices) - 2 for p in me.polygons)); bpy.ops.object.modifier_apply(modifier='d')
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode='OBJECT'); me = o.data
for p in me.polygons: p.use_smooth = True
# Färbung je Raum: (Mitte, Reichweite, Farbe)
TINT = [((0, 0, 0), 9, (.86, 1.0, .74)), ((*N, -5), 11, (.92, .92, .88)), ((*W, -10), 17, (.72, .98, .84)), ((*U, -15), 13, (.84, .9, 1.0)), ((*Q, -6), 14, (1.0, .86, .68)), ((*J, -6), 8, (1.0, .9, .66)), ((*V, -18), 15, (1.0, .62, .46)), ((*L, -12), 14, (.8, .95, 1.0))]
def tint(p):
    c = [1, 1, 1]
    for q, r, t in TINT:
        k = max(0, min(1, 1.6 - 1.2 * (Vector((p.x * F, p.y, p.z)) - Vector(q)).length / r))
        for i in range(3): c[i] += (t[i] - c[i]) * k
    return c
col = me.color_attributes.new('Col', 'BYTE_COLOR', 'POINT')
for i, v in enumerate(me.vertices):
    g = .62 + .3 * noise.noise(v.co * .35); fl = max(0, v.normal.z) ** 3; wet = max(0, min(1, (-13 - v.co.z) / 4)) * .25
    tc = tint(v.co); col.data[i].color = (*[max(0, g * c * tc[q] * (1 - wet)) for q, c in enumerate((1 - .1 * fl, 1 - .2 * fl, 1 - .32 * fl))], 1)
print('HOEHLE', len(me.polygons), [round(x, 1) for x in o.dimensions])
from mathutils.bvhtree import BVHTree
T = BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get())


def point(name, x, y, z, m=True):
    x *= F if m else 1
    h = T.ray_cast(Vector((x, y, z + 1.5)), Vector((0, 0, -1))); e = bpy.data.objects.new(name, None); e.location = h[0] if h[0] else (x, y, z); bpy.context.collection.objects.link(e)
    if not h[0]: print('KEIN BODEN', name)


WAY = {'start': (0, -3, 0), 'hall': (0, 3, 0), 'gate': (-1.5, 9, 0), **{'r%d' % k: ramp[j] for k, j in enumerate((0, 5, 10, 15, 20, 24))}, 'mid': (0, 28, -9), 'grot0': (-14, 33, -9), 'grot': (-22, 37, -9),
       'lk0': (13, 24.3, -9), 'lk1': (21, 30, -12.7), 'lake': (24.5, 34.5, -15), 'shore': (29, 30.5, -15), 'b0': (29, 24, -17.5), 'b1': (25, 18, -20), 'boss': (22, 1, -22),
       **{'n%d' % i: q for i, q in enumerate(NT)}, 'nest': (*N, -6), **{'f%d' % i: q for i, q in enumerate(WT)}, 'wood': (*W, -12),
       **{'u%d' % i: q for i, q in enumerate(UT)}, 'crypt': (*U, -17), **{'t%d' % i: q for i, q in enumerate(U2)},
       **{'m%d' % i: q for i, q in enumerate(QT)}, 'mine': (*Q, -8), **{'d%d' % i: q for i, q in enumerate(Q2)}, **{'w%d' % i: q for i, q in enumerate(Q3)}, 'vault': (*J, -7),
       **{'v%d' % i: q for i, q in enumerate(VT[1:])}, 'lava': (V[0] - 7, V[1] + 1, -21)}
for n, p in WAY.items(): point('P_' + n, *p)
random.seed(9 if ZWEI else 4)
def scatter(pre, c, r, z, n, lo=.55, gap=3.0):
    got = []
    for _ in range(400):
        if len(got) >= n: break
        a = random.uniform(0, math.tau); q = random.uniform(lo, .9) * r; x, y = c[0] + q * math.cos(a), c[1] + q * math.sin(a)
        h = T.ray_cast(Vector((x, y, z + 1.5)), Vector((0, 0, -1))) if F > 0 else T.ray_cast(Vector((-x, y, z + 1.5)), Vector((0, 0, -1)))
        if h[0] and abs(h[0].z - z) < .35 and h[1].z > .8 and all((Vector((x, y)) - g).length > gap for g in got) and all(math.dist((x, y), w[:2]) > 1.8 for w in WAY.values()) and free(x, y, z, 1.2 if pre[0] in "ME" else 2.3):
            got.append(Vector((x, y))); point('%s_%d' % (pre, len(bpy.data.objects)), x, y, z)
# Wege, die frei bleiben
LANES = [list(zip(q, q[1:])) for q in (NT + [(*N, -6)], WT + [(*W, -12)], [(*W, -12)] + UT + [(*U, -17)] + U2, QT + [(*Q, -8)] + Q2, [(*Q, -8)] + Q3 + [(*J, -7)], VT + [WAY['lava']], [WAY['hall'], WAY['n0']], [WAY['mid'], WAY['m0']], [WAY['mid'], WAY['grot0'], WAY['grot'], WAY['f0']], [WAY['mid'], WAY['lk0'], WAY['lk1'], WAY['lake'], WAY['shore'], WAY['b0'], WAY['b1'], WAY['boss']], [WAY['hall'], WAY['gate'], WAY['r0'], WAY['r1'], WAY['r2'], WAY['r3'], WAY['r4'], WAY['r5'], WAY['mid']])]
def free(x, y, z, d):
    for l in LANES:
        for a, b in l:
            if min(a[2], b[2]) - 3 < z < max(a[2], b[2]) + 3:
                A2, D = Vector(a[:2]), Vector(b[:2]) - Vector(a[:2]); t = max(0, min(1, (Vector((x, y)) - A2).dot(D) / max(D.length_squared, .01)))
                if (A2 + D * t - Vector((x, y))).length < d: return False
    return True
scatter('K', C, 13, -9, 9); scatter('K', G, 5.2, -9, 4, .3, 2.2); scatter('K', L, 11.5, -15, 5); scatter('K', B, 11.5, -22, 8, .75)
scatter('M', (0, 0), 5.5, 0, 5, .5, 1.6); scatter('M', C, 13, -9, 9, .3, 2.5); scatter('M', L, 11.5, -15, 8, .6, 2)
scatter('E', C, 9, -9, 5, .1, 3)
nr = 0
def put(pre, loc, nrm=None, scale=(1, 1, 1), turn=None):
    global nr; nr += 1
    e = bpy.data.objects.new('%s_%d' % (pre, nr), None); e.location = loc; e.scale = scale; e.rotation_mode = 'QUATERNION'
    if nrm is not None: e.rotation_quaternion = nrm.to_track_quat('Z', 'Y')
    if turn is not None: e.rotation_quaternion = Vector((turn[0] * F, turn[1], 0)).to_track_quat('Y', 'Z')
    bpy.context.collection.objects.link(e)
def ray(x, y, z, d): return T.ray_cast(Vector((x * F, y, z)), Vector((d[0] * F, d[1], d[2])))
def deco(tag, c, r, z, nf, nc, nw, columns=0):
    got = []
    for k in range((nf + columns) * 14):
        if len(got) >= nf + columns: break
        a = random.uniform(0, math.tau); q = random.uniform(.12, 1) ** .5; x, y = c[0] + q * math.cos(a) * r[0], c[1] + q * math.sin(a) * r[1]; h = ray(x, y, z + 1.5, (0, 0, -1)); col = len(got) < columns
        if not h[0] or h[1].z < .8 or abs(h[0].z - z) > .8 or not free(x, y, z, 3.0 if col else 1.5) or any((Vector((x, y)) - g).length < (4.5 if col else 1.1) for g in got): continue
        if col:
            u = ray(x, y, z + 1.5, (0, 0, 1))
            if not u[0]: continue
            put('Z_' + tag, h[0] - Vector((0, 0, .2)), None, (1, 1, u[0].z - h[0].z + .5))
        else: put('D_' + tag, h[0], h[1], (random.uniform(.6, 1.25),) * 3)
        got.append(Vector((x, y)))
    n = 0
    for k in range(nc * 5):
        if n >= nc: break
        a = random.uniform(0, math.tau); q = random.uniform(0, .92) ** .5; x, y = c[0] + q * math.cos(a) * r[0], c[1] + q * math.sin(a) * r[1]; h = ray(x, y, z + 1.5, (0, 0, 1))
        if h[0] and h[1].z < -.45 and h[0].z - z > 2.4: put('C_' + tag, h[0], None, (min(2.4, (h[0].z - z) / 3.4) * random.uniform(.6, 1.1),) * 3); n += 1
    n = 0
    for k in range(nw * 5):
        if n >= nw: break
        a = random.uniform(0, math.tau); h = ray(c[0], c[1], z + random.uniform(.8, r[2] * .75), (math.cos(a), math.sin(a), random.uniform(-.05, .3)))
        if h[0] and abs(h[1].z) < .75 and h[3] > 3: put('W_' + tag, h[0], h[1], (random.uniform(.6, 1.3),) * 3); n += 1
def lane(tag, pts, r, frames=False):
    d = 0
    for a, b in zip(pts, pts[1:]):
        a, b = Vector(a), Vector(b); n = max(1, round((b - a).length / 1.0)); w = (b - a).normalized(); side = Vector((-w.y, w.x, 0))
        for i in range(n):
            p = a.lerp(b, i / n); d += 1; up = ray(p.x, p.y, p.z + 1.2, (0, 0, 1)); dn = ray(p.x, p.y, p.z + 1.2, (0, 0, -1))
            if frames and dn[0]:
                put('R_' + tag, dn[0], None, (1, 1, 1), (w.x, w.y))
                if d % 4 == 2: put('T_' + tag, dn[0], None, (1, 1, 1), (w.x, w.y))
            if up[0] and d % 2 == 0: put('C_' + tag, up[0], None, (random.uniform(.35, .7),) * 3)
            if d % 3 == 1:
                s = random.choice((-1, 1)); h = ray(p.x, p.y, p.z + random.uniform(.6, 1.9), (side.x * s, side.y * s, 0))
                if h[0] and h[3] < 5: put('W_' + tag, h[0], h[1], (random.uniform(.5, 1),) * 3)
                h = ray(p.x + side.x * s * r * .72, p.y + side.y * s * r * .72, p.z + 1, (0, 0, -1))
                if h[0] and h[1].z > .6: put('D_' + tag, h[0], h[1], (random.uniform(.4, .75),) * 3)
deco('hall', (0, 0), (6, 6.5, 4.8), 0, 9, 16, 14); deco('crys', C, (14, 14, 11), -9, 30, 44, 40, 4); deco('grot', G, (5.6, 5.2, 4.5), -9, 8, 16, 12)
deco('nest', N, (8.4, 7.4, 5), -6, 16, 26, 26); deco('wood', W, (13, 12, 8), -12, 46, 46, 34, 4); deco('crypt', U, (10, 8, 6), -17, 24, 26, 20)
deco('mine', Q, (11, 8.6, 6.5), -8, 24, 26, 20); deco('vault', J, (6, 5.6, 4.4), -7, 8, 12, 10); deco('lake', L, (12, 11.6, 8), -15, 26, 44, 26); deco('boss', B, (12.6, 11.6, 10), -22, 22, 44, 30, 3); deco('lava', V, (11.6, 10.6, 8), -21, 22, 36, 24, 2)
lane('nest', NT, 1.9); lane('wood', WT, 2.2); lane('crypt', [(*W[:1], 22, -12)] + UT, 2.0); lane('crypt', U2, 2.0); lane('mine', QT, 2.1, True); lane('mine', Q2[:5], 1.9, True); lane('mine', Q3, 1.8, True); lane('lava', VT, 2.1); lane('grot', [(-12, 32, -9), (-16, 34, -9)], 1.8); lane('lake', [(12.5, 24, -9), (17, 26, -10.5), (22, 31, -13)], 2.2); lane('boss', [(30, 30, -15), (29, 24, -17.5), (25, 18, -20)], 2.3); lane('hall', [(0, 5, 0), (-1.5, 9, 0), (0, 13.2, 0)], 2.0)
scatter('E_nest', N, 7.5, -6, 6, .2, 2.4); scatter('E_wood', W, 11, -12, 5, .2, 4); scatter('E_crypt', U, 8, -17, 7, .15, 2.4); scatter('E_mine', Q, 8.5, -8, 5, .2, 3); scatter('E_lava', V, 10, -21, 4, .55, 4); scatter('E_vault', J, 4.5, -7, 1, .1, 2)
scatter('K', W, 12, -12, 5, .6, 4); scatter('K', N, 7.5, -6, 2, .6, 4); scatter('K', J, 5.4, -7, 3, .5, 2); scatter('M', W, 12.5, -12, 34, .2, 1.7); scatter('M', G, 5.2, -9, 5, .3, 1.6)
scatter('O', Q, 10.5, -8, 9, .6, 2.2); scatter('O', J, 5.4, -7, 3, .6, 2); scatter('O', V, 11, -21, 5, .7, 3)
scatter('G_sarg', U, 7.8, -17, 5, .35, 3.6); scatter('G_nest', N, 7.8, -6, 5, .45, 3.0); scatter('G_lore', Q, 8, -8, 2, .4, 4)
point('X_nestchest', N[0] - 6, N[1] - 1, -6); point('X_vault', J[0] - 3.5, J[1], -7); point('X_crypt', U[0] - 7, U[1] - 1, -17); point('X_wood', W[0] - 8, W[1] + 8, -12)
e = bpy.data.objects.new('X_lava', None); e.location = (F * (V[0] + 3), V[1] - 1, -21.25); bpy.context.collection.objects.link(e)
point('X_chest', G[0] - 3, G[1] + 1.2, -9); point('X_boss', B[0], B[1] - 3, -22); point('X_hoard', B[0] - 1, B[1] - 9, -22); point('X_out', B[0] + 7, B[1] - 6, -22)
e = bpy.data.objects.new('X_water', None); e.location = (F * (L[0] + 2.5), L[1] + 2, -15.35); bpy.context.collection.objects.link(e)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath=A[0] + ('/bigcave2.glb' if ZWEI else '/bigcave.glb'), export_format='GLB', export_materials='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=True)
if len(A) > 1 and not ZWEI:   # Schnitt von oben
    sc = bpy.context.scene; w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.5, .5, .55, 1)
    s = bpy.data.objects.new('s', bpy.data.lights.new('s', 'SUN')); s.data.energy = 3; s.rotation_euler = (.6, .3, 0); sc.collection.objects.link(s); mt = bpy.data.materials.new('m'); mt.use_backface_culling = True; o.data.materials.clear(); o.data.materials.append(mt)
    c = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(c); sc.camera = c; c.data.type = 'ORTHO'; c.data.ortho_scale = 140; c.data.clip_end = 400
    sc.render.engine = 'BLENDER_EEVEE'; sc.render.resolution_x = sc.render.resolution_y = 800
    for k, (loc, rot) in enumerate((((2, 28, 120), (0, 0, 0)), ((2, -90, 60), (math.radians(62), 0, 0)))):
        c.location = loc; c.rotation_euler = rot; sc.render.filepath = A[1] + '_%d.png' % k; bpy.ops.render.render(write_still=True)
