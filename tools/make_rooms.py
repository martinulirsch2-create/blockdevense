"""Möbel und Wohnstuben als Modelle (furniture.glb, rooms.glb). Die Möbel sind dieselben Formen wie auf den Symbolen
(make_furniture_icons.py). Holz bekommt UV längs der Maserung; die Bilder setzt das Spiel ein (house_room.gd), Materialname = wood/plain/metal/glow/stone/glass.
blender -b --factory-startup --python tools/make_rooms.py -- <assets/models> [bild_ordner]"""
import bpy, math, random, sys, os
from mathutils import Vector, Matrix
A = sys.argv[sys.argv.index('--') + 1:]
OUT = A[0]
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'make_furniture_icons.py'), encoding='utf8').read()
sys.argv = ['x', '--', OUT]
exec(src[:src.index('def shoot(')])
_mats = {}


def mat(col, wood=True, metal=0.0, glow=0.0, kind=None):
    k = kind or ('glow' if glow else 'metal' if metal else 'wood' if wood else 'plain')
    key = (k, *[round(c, 3) for c in col])
    if key not in _mats:
        m = bpy.data.materials.new('%s_%d' % (k, len(_mats))); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']
        b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = .4 if metal else .85; b.inputs['Metallic'].default_value = metal
        _mats[key] = m
    return _mats[key]


def ball(r, at, m, sc=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=at, segments=14, ring_count=9); o = bpy.context.object; o.scale = sc
    return fin(o, m, 0)


def cyl(r, h, at, m, r2=None, rot=(0, 0, 0), seg=14, bev=.0):
    bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r if r2 is None else r2, depth=h, vertices=min(seg, 18), location=at, rotation=rot)
    return fin(bpy.context.object, m, bev)


def ring(R, r, at, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=at, rotation=rot, major_segments=24, minor_segments=6)
    return fin(bpy.context.object, m, 0)


def fin(o, m, bev):
    o.data.materials.append(m)
    if bev > .004:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bev; b.segments = 1 if bev < .05 else 3
    for p in o.data.polygons: p.use_smooth = True
    o.modifiers.new('n', 'WEIGHTED_NORMAL')
    return o


def pack(name, f):
    """Alles, was f baut, zu einem Netz zusammenfassen; UV je Teil längs seiner längsten Seite."""
    old = set(bpy.data.objects); random.seed(1); f(); bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in old]; dg = bpy.context.evaluated_depsgraph_get(); rng = random.Random(name)
    for o in new:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg)); o.modifiers.clear(); o.data = me
        s = o.scale; co = [Vector((v.co.x * s.x, v.co.y * s.y, v.co.z * s.z)) for v in me.vertices]
        sz = [max(c[i] for c in co) - min(c[i] for c in co) for i in range(3)]; ax = sz.index(max(sz)); ot = [i for i in range(3) if i != ax]; off = (rng.random(), rng.random())
        for l in list(me.uv_layers): me.uv_layers.remove(l)
        uv = me.uv_layers.new(name='UVMap')
        for p in me.polygons:
            n = p.normal; a = [abs(n[i]) for i in range(3)]; d = a.index(max(a))
            for li in p.loop_indices:
                c = co[me.loops[li].vertex_index]
                uv.data[li].uv = ((c[ot[0]], c[ot[1]]) if d == ax else (c[ax] * .8, c[ot[1] if d == ot[0] else ot[0]] * 1.6)); uv.data[li].uv += Vector(off)
    bpy.ops.object.select_all(action='DESELECT')
    for o in new: o.select_set(True)
    bpy.context.view_layer.objects.active = new[0]; bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(new) > 1: bpy.ops.object.join()
    o = bpy.context.object; bpy.context.scene.cursor.location = (0, 0, 0); bpy.ops.object.origin_set(type='ORIGIN_CURSOR'); o.name = name; o.data.name = name
    print('TEIL', name, sum(len(p.vertices) - 2 for p in o.data.polygons), len(o.data.materials)); return o


def boards(x0, x1, y0, y1, z, w, m, thick=.05):
    n = max(1, round((y1 - y0) / w)); w = (y1 - y0) / n
    for i in range(n):
        x = x0
        while x < x1 - .05:
            e = min(x1, x + random.uniform(1.5, 2.8)); e = x1 if x1 - e < .6 else e
            box((e - x - .008, w - .01, thick), ((x + e) / 2, y0 + w * (i + .5), z - thick / 2 + random.uniform(-.003, .003)), m[random.randrange(len(m))], .006); x = e


def hearth():
    """Kamin aus Feldsteinen: Öffnung nach -y, Rückseite bei y = 0."""
    st = [mat(c, kind='stone') for c in ((.3, .28, .26), (.24, .23, .22), (.36, .33, .3))]
    H = ROOM_H
    for side in (-1, 1):
        z = 0
        while z < 1.05:
            h = random.uniform(.17, .26); box((.36 + random.uniform(-.02, .03), .72 + random.uniform(-.03, .03), h - .01), (side * .62, -.36, z + h / 2), st[random.randrange(3)], .035); z += h
    box((1.75, .86, .16), (0, -.42, 1.17), mat(W2), .03)
    box((1.0, .1, 1.1), (0, -.06, .55), mat((.05, .045, .04), kind='stone'), .01)
    z = 1.25; k = 0
    while z < H:
        h = min(random.uniform(.2, .3), H - z); w = 1.25 - .35 * min(1, (z - 1.25) / 1.0); x = -w / 2; d = .62 - .2 * min(1, (z - 1.25))
        while x < w / 2 - .02:
            e = min(w / 2, x + random.uniform(.3, .5)); e = w / 2 if w / 2 - e < .15 else e
            box((e - x - .012, d, h - .012), ((x + e) / 2, -d / 2, z + h / 2), st[random.randrange(3)], .035); x = e
        z += h
    for x in range(5): box((.33, .42, .05), (-.7 + x * .35, -.9, .025), st[x % 3], .02)
    for i in range(3): cyl(.06, .7, (0, -.32 + i * .1 - .08, .1 + (i == 1) * .1), mat(W2), rot=(0, math.pi / 2, .25 * (i - 1)))
    for i in range(4):   # Kerzen und Krug auf dem Sims
        if i in (0, 3): candle((-.6 + i * .4, -.5, 1.25), .16, .035)
    cyl(.07, .16, (.1, -.5, 1.33), mat((.35, .14, .07), False), .05)


def door():
    for i in range(5): box((.19, .07, 1.95), (-.4 + i * .2, .02, .98), mat(W1), .012)
    for z in (.45, 1.5): box((.95, .03, .09), (0, .07, z), mat(IRON, metal=1), .008)
    ring(.07, .014, (.33, .09, 1.0), mat(IRON, metal=1), (math.pi / 2, 0, 0))
    for x in (-.58, .58): box((.16, .2, 2.12), (x, .02, 1.06), mat(W2), .02)
    box((1.36, .22, .18), (0, .02, 2.12), mat(W2), .02)


def window():
    box((.84, .02, .84), (0, .02, 0), mat((1, 1, 1), kind='glass'), 0)
    for x in (-.45, .45): box((.1, .16, 1.0), (x, .05, 0), mat(W2), .015)
    for z in (-.47, .47): box((1.0, .16 + .1 * (z < 0), .1), (0, .05, z), mat(W2), .015)
    box((.045, .05, .84), (0, .05, 0), mat(W2), .005); box((.84, .05, .045), (0, .05, 0), mat(W2), .005)


def shell(w, d, h, style):
    """Raum w x d x h, Mitte im Ursprung, Tür in der Wand bei -y. Innen sichtbar."""
    w1, d1 = w / 2, d / 2; fl = [mat(c) for c in ((.3, .17, .08), (.26, .145, .065), (.34, .2, .095))]
    boards(-w1, w1, -d1, d1, 0, .24 if style < 2 else .19, fl)
    boards(-w1 - .1, w1 + .1, -d1 - .1, d1 + .1, h + .06, .3, [mat((.2, .115, .055)), mat((.17, .095, .045))])
    n = round(w / 1.3)
    for i in range(n + 1): box((.17, d + .2, .2), (-w1 + i * w / n, 0, h - .09), mat(W2), .02)
    walls = [((-w1, 0), d, 0), ((w1, 0), d, math.pi), ((0, d1), w, -math.pi / 2), ((0, -d1), w, math.pi / 2)]
    pl = mat((.62, .55, .43), False) if style == 1 else mat((.68, .62, .5), False)
    for (x, y), L, a in walls:   # a: Wand steht entlang der y-Achse, um z gedreht; +x zeigt in den Raum
        R = Matrix.Rotation(a, 4, 'Z'); P = lambda u, v, z: tuple((R @ Vector((u, v, 0)))[:2] + (z,)) if 0 else (x + (R @ Vector((u, v, 0))).x, y + (R @ Vector((u, v, 0))).y, z)
        if style == 0:   # Hütte: liegende Rundbalken
            z = .1; i = 0
            while z < h + .28:
                r = .125; cyl(r, L + .3, P(-.05, 0, z), mat(((.33, .2, .1), (.28, .165, .08), (.36, .23, .115))[i % 3]), rot=(math.pi / 2, 0, a), seg=12); z += .225; i += 1
        else:
            box((.1, L + .1, h), P(-.06, 0, h / 2), pl, 0, (0, 0, a)); n = max(2, round(L / 1.6))
            for i in range(n + 1): box((.14, .16, h), P(0, -L / 2 + i * L / n, h / 2), mat(W2), .018, (0, 0, a))
            box((.12, L, .16), P(0, 0, h - .2), mat(W2), .018, (0, 0, a)); box((.12, L, .14), P(0, 0, .07), mat(W2), .018, (0, 0, a))
            if style == 1:
                box((.11, L, .12), P(0, 0, 1.0), mat(W2), .018, (0, 0, a))
            else:   # Stadthaus: Täfelung bis Brusthöhe
                k = round(L / .3)
                for i in range(k): box((.07, L / k - .012, .95), P(0, -L / 2 + L / k * (i + .5), .6), mat(W1), .012, (0, 0, a))
                box((.15, L, .07), P(.01, 0, 1.1), mat(W2), .015, (0, 0, a))


SIZES = {'hut': (5.0, 4.4, 2.5), 'house': (6.4, 5.4, 2.8), 'big_house': (8.2, 6.6, 3.3)}
def export(name):
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.export_scene.gltf(filepath=OUT + '/' + name, export_format='GLB', export_apply=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
for f in (straw_bed, wood_bed, canopy_bed, stump_table, dining_table, feast_table, stick_shelf, clothes_chest, wardrobe, hide_rug, wool_carpet, chandelier): pack(f.__name__, f)
pack('door', door); pack('window', window)
export('furniture.glb')
bpy.ops.wm.read_factory_settings(use_empty=True); _mats.clear()
for i, (n, (w, d, h)) in enumerate(SIZES.items()):
    ROOM_H = h; pack('room_' + n, lambda: shell(w, d, h, i)); pack('hearth_' + n, hearth)
export('rooms.glb')


def grain(name, fu, fv, lo):
    """Kachelbares Rauschen (Helligkeit lo..1): fu/fv = Streckung längs und quer."""
    import numpy as np
    n = 512; r = np.random.default_rng(5); k = np.fft.fftfreq(n) * n; ku, kv = np.meshgrid(k, k)
    a = np.zeros((n, n))
    for s, w in ((1, 1.0), (3, .7), (8, .45)):
        f = np.fft.fft2(r.standard_normal((n, n))) * np.exp(-((ku / (fu * s)) ** 2 + (kv / (fv * s)) ** 2)); t = np.fft.ifft2(f).real; a += w * t / t.std()
    a = (a - np.percentile(a, 1)) / (np.percentile(a, 99) - np.percentile(a, 1)); a = lo + (1 - lo) * a.clip(0, 1)
    im = bpy.data.images.new(name, n, n); px = np.ones((n, n, 4), 'f'); px[..., :3] = a[..., None]; im.pixels.foreach_set(px.ravel())
    im.filepath_raw = os.path.join(OUT, '..', 'textures', name + '.jpg'); im.file_format = 'JPEG'; im.save()


grain('wood_grain', 2, 20, .6)
grain('stone_grain', 14, 14, .55)
grain('plaster_grain', 9, 9, .86)
