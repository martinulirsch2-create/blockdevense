"""Große Höhle (bigcave.glb): Eingangshalle, Rampe um die Kristallhalle, Grotte, unterirdischer See, Bosshalle. Innen sichtbar.
Leere Punkte P_* (Wege, Kristalle K_*, Pilze M_*, Gegner E_*) liest das Spiel (scripts/big_cave.gd).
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
m = o.modifiers.new('d', 'DECIMATE'); m.ratio = min(1, 46000 / sum(len(p.vertices) - 2 for p in me.polygons)); bpy.ops.object.modifier_apply(modifier='d')
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode='OBJECT'); me = o.data
for p in me.polygons: p.use_smooth = True
col = me.color_attributes.new('Col', 'BYTE_COLOR', 'POINT')
for i, v in enumerate(me.vertices):
    g = .62 + .3 * noise.noise(v.co * .35); fl = max(0, v.normal.z) ** 3; wet = max(0, min(1, (-13 - v.co.z) / 4)) * .25
    col.data[i].color = (*[max(0, g * c * (1 - wet)) for c in (1 - .1 * fl, 1 - .2 * fl, 1 - .32 * fl)], 1)
print('HOEHLE', len(me.polygons), [round(x, 1) for x in o.dimensions])
from mathutils.bvhtree import BVHTree
T = BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get())


def point(name, x, y, z, m=True):
    x *= F if m else 1
    h = T.ray_cast(Vector((x, y, z + 1.5)), Vector((0, 0, -1))); e = bpy.data.objects.new(name, None); e.location = h[0] if h[0] else (x, y, z); bpy.context.collection.objects.link(e)
    if not h[0]: print('KEIN BODEN', name)


WAY = {'start': (0, -3, 0), 'hall': (0, 3, 0), 'gate': (-1.5, 9, 0), **{'r%d' % k: ramp[j] for k, j in enumerate((0, 5, 10, 15, 20, 24))}, 'mid': (0, 28, -9), 'grot0': (-14, 33, -9), 'grot': (-22, 37, -9),
       'lk0': (13, 24.3, -9), 'lk1': (21, 30, -12.7), 'lake': (24.5, 34.5, -15), 'shore': (29, 30.5, -15), 'b0': (29, 24, -17.5), 'b1': (25, 18, -20), 'boss': (22, 1, -22)}
for n, p in WAY.items(): point('P_' + n, *p)
random.seed(9 if ZWEI else 4)
def scatter(pre, c, r, z, n, lo=.55, gap=3.0):
    got = []
    for _ in range(400):
        if len(got) >= n: break
        a = random.uniform(0, math.tau); q = random.uniform(lo, .9) * r; x, y = c[0] + q * math.cos(a), c[1] + q * math.sin(a)
        h = T.ray_cast(Vector((x, y, z + 1.5)), Vector((0, 0, -1))) if F > 0 else T.ray_cast(Vector((-x, y, z + 1.5)), Vector((0, 0, -1)))
        if h[0] and abs(h[0].z - z) < .35 and h[1].z > .8 and all((Vector((x, y)) - g).length > gap for g in got) and all(math.dist((x, y), w[:2]) > 1.8 for w in WAY.values()):
            got.append(Vector((x, y))); point('%s_%d' % (pre, len(bpy.data.objects)), x, y, z)
scatter('K', C, 13, -9, 9); scatter('K', G, 5.2, -9, 4, .3, 2.2); scatter('K', L, 11.5, -15, 5); scatter('K', B, 11.5, -22, 8, .75)
scatter('M', (0, 0), 5.5, 0, 5, .5, 1.6); scatter('M', C, 13, -9, 9, .3, 2.5); scatter('M', L, 11.5, -15, 8, .6, 2)
scatter('E', C, 9, -9, 5, .1, 3)
point('X_chest', G[0] - 3, G[1] + 1.2, -9); point('X_boss', B[0], B[1] - 3, -22); point('X_hoard', B[0] - 1, B[1] - 9, -22); point('X_out', B[0] + 7, B[1] - 6, -22)
e = bpy.data.objects.new('X_water', None); e.location = (F * (L[0] + 2.5), L[1] + 2, -15.35); bpy.context.collection.objects.link(e)
bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath=A[0] + ('/bigcave2.glb' if ZWEI else '/bigcave.glb'), export_format='GLB', export_materials='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=True)
if len(A) > 1 and not ZWEI:   # Schnitt von oben
    sc = bpy.context.scene; w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.5, .5, .55, 1)
    s = bpy.data.objects.new('s', bpy.data.lights.new('s', 'SUN')); s.data.energy = 3; s.rotation_euler = (.6, .3, 0); sc.collection.objects.link(s); mt = bpy.data.materials.new('m'); mt.use_backface_culling = True; o.data.materials.clear(); o.data.materials.append(mt)
    c = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(c); sc.camera = c; c.data.type = 'ORTHO'; c.data.ortho_scale = 78; c.data.clip_end = 400
    sc.render.engine = 'BLENDER_EEVEE'; sc.render.resolution_x = sc.render.resolution_y = 800
    for k, (loc, rot) in enumerate((((8, 22, 120), (0, 0, 0)), ((8, -90, 60), (math.radians(62), 0, 0)))):
        c.location = loc; c.rotation_euler = rot; sc.render.filepath = A[1] + '_%d.png' % k; bpy.ops.render.render(write_still=True)
