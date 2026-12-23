"""Symbole für Möbel und kleine Waren (assets/icons/<id>.png), aus einfachen Formen in Blender gebaut.
blender -b --factory-startup --python tools/make_furniture_icons.py -- <assets/icons> [id,id]"""
import bpy, math, random, sys
from mathutils import Vector
OUT = sys.argv[sys.argv.index('--') + 1]
ONLY = sys.argv[sys.argv.index('--') + 2].split(',') if len(sys.argv) > sys.argv.index('--') + 2 else None
W1, W2, W3 = (.34, .19, .085), (.24, .125, .055), (.42, .26, .12)
IRON, GOLD, SILV = (.09, .09, .1), (.75, .48, .12), (.7, .72, .76)
RED, CREAM, STRAW = (.42, .035, .03), (.78, .7, .55), (.75, .52, .16)


def mat(col, wood=True, metal=0.0, glow=0.0):
    m = bpy.data.materials.new('m'); m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = n['Principled BSDF']; b.inputs['Roughness'].default_value = .35 if metal else .75; b.inputs['Metallic'].default_value = metal
    b.inputs['Base Color'].default_value = (*col, 1)
    if glow:
        b.inputs['Emission Color'].default_value = (*col, 1); b.inputs['Emission Strength'].default_value = glow
    elif wood:   # Maserung und Kratzer
        t = n.new('ShaderNodeTexCoord'); mp = n.new('ShaderNodeMapping'); no = n.new('ShaderNodeTexNoise'); r = n.new('ShaderNodeValToRGB')
        mp.inputs['Scale'].default_value = (3, 22, 22); no.inputs['Scale'].default_value = 1.6; no.inputs['Detail'].default_value = 6
        r.color_ramp.elements[0].position = .32; r.color_ramp.elements[1].position = .68
        r.color_ramp.elements[0].color = (*[c * .45 for c in col], 1); r.color_ramp.elements[1].color = (*[min(1, c * 1.45) for c in col], 1)
        l.new(t.outputs['Object'], mp.inputs[0]); l.new(mp.outputs[0], no.inputs[0]); l.new(no.outputs[0], r.inputs[0]); l.new(r.outputs[0], b.inputs['Base Color'])
    return m


def fin(o, m, bev):
    o.data.materials.append(m)
    if bev:
        b = o.modifiers.new('b', 'BEVEL'); b.width = bev; b.segments = 3
    for p in o.data.polygons: p.use_smooth = True
    o.modifiers.new('n', 'WEIGHTED_NORMAL')
    return o


def box(size, at, m, bev=.02, rot=(0, 0, 0)):
    """Kasten; die Maserung läuft entlang der längsten Seite."""
    import mathutils
    ax = max(range(3), key=lambda i: size[i]); s = [size[ax], size[(ax + 1) % 3], size[(ax + 2) % 3]]
    bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object
    for v in o.data.vertices: v.co = Vector([v.co[i] * s[i] for i in range(3)])
    R = mathutils.Matrix.Identity(3)
    if ax: R = mathutils.Matrix([[1 if (ax + c) % 3 == r else 0 for c in range(3)] for r in range(3)])
    o.matrix_world = mathutils.Matrix.Translation(at) @ mathutils.Euler(rot).to_matrix().to_4x4() @ R.to_4x4()
    return fin(o, m, min(bev, min(size) * .4))


def cyl(r, h, at, m, r2=None, rot=(0, 0, 0), seg=32, bev=.012):
    bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r if r2 is None else r2, depth=h, vertices=seg, location=at, rotation=rot)
    return fin(bpy.context.object, m, bev)


def ball(r, at, m, sc=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=at, segments=32, ring_count=20); o = bpy.context.object; o.scale = sc
    return fin(o, m, 0)


def ring(R, r, at, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=at, rotation=rot, major_segments=48)
    return fin(bpy.context.object, m, 0)


def candle(at, h=.3, r=.055):
    cyl(r, h, (at[0], at[1], at[2] + h / 2), mat((.85, .72, .42), False))
    cyl(.008, .06, (at[0], at[1], at[2] + h + .02), mat((.03, .02, .02), False), bev=0)
    ball(.045, (at[0], at[1], at[2] + h + .1), mat((1, .55, .12), glow=5), (.7, .7, 1.7))


def straw_bed():
    w = mat(W2)
    for x in (-1, 1): cyl(.09, 1.9, (x * .5, 0, .2), w, rot=(math.pi / 2, 0, 0))
    for y in (-.95, .95): cyl(.09, 1.2, (0, y, .3), w, rot=(0, math.pi / 2, 0))
    box((.98, 1.75, .28), (0, 0, .36), mat(STRAW), .12)
    random.seed(3); s = [mat(STRAW), mat((.85, .65, .28)), mat((.55, .36, .1))]
    for i in range(170): cyl(.012, .5, (random.uniform(-.48, .48), random.uniform(-.85, .85), .5 + random.uniform(-.02, .06)), s[i % 3], rot=(math.pi / 2 + random.uniform(-.15, .15), 0, random.uniform(-1.4, 1.4)), seg=6, bev=0)
    box((.8, .4, .18), (0, .62, .6), mat((.5, .42, .3), False), .09)


def bedding(z, col, wide=1.1):
    box((wide, 1.9, .24), (0, 0, z), mat(CREAM, False), .09)
    box((wide + .06, 1.25, .2), (0, -.34, z + .09), mat(col, False), .09)
    box((wide + .07, .2, .22), (0, .3, z + .1), mat(CREAM, False), .08)
    box((wide * .7, .42, .2), (0, .68, z + .2), mat((.88, .84, .74), False), .1)


def wood_bed():
    a, b = mat(W1), mat(W3)
    for y, h in ((-1.02, .72), (1.02, 1.15)):
        for x in (-.6, .6):
            box((.13, .13, h), (x, y, h / 2), a); ball(.09, (x, y, h + .05), a)
        for k in range(3): box((1.1, .06, h * .22), (0, y, h * (.34 + .25 * k)), b)
    for x in (-.6, .6): box((.07, 2, .2), (x, 0, .34), a)
    bedding(.48, (.12, .2, .36))


def canopy_bed():
    a, g = mat(W2), mat(GOLD, metal=1)
    for x in (-.68, .68):
        for y in (-1.02, 1.02):
            cyl(.07, 2.1, (x, y, 1.05), a)
            for z in (.55, 1.5): ring(.075, .025, (x, y, z), g)
            ball(.09, (x, y, 2.2), g)
        box((.09, 2.1, .1), (x, 0, 2.08), a); box((.07, 2, .22), (x, 0, .38), a)
    for y in (-1.02, 1.02): box((1.4, .09, .1), (0, y, 2.08), a)
    box((1.3, .08, .9), (0, 1.02, .8), a); box((1, .1, .5), (0, 1.0, .95), mat(RED, False), .03)
    r = mat(RED, False)
    box((1.42, 2.1, .04), (0, 0, 2.16), r)
    for i in range(9): cyl(.09, .28, (-.64 + i * .16, -1.06, 1.98), r)
    for i in range(12): cyl(.09, .28, (-.73, -1 + i * .18, 1.98), r)
    for i in range(3): cyl(.085, 1.75, (.66, .92 - i * .1, 1.12), r); cyl(.085, 1.75, (-.66, .92 - i * .1, 1.12), r)
    bedding(.52, (.4, .03, .035), 1.24)


def stump_table():
    cyl(.6, .13, (0, 0, .72), mat(W3)); ring(.6, .05, (0, 0, .72), mat(W2)); cyl(.26, .68, (0, 0, .34), mat(W2), .22)
    for a in (-2.3, -.75, 1.6): cyl(.2, .36, (.85 * math.cos(a), .85 * math.sin(a), .18), mat(W2)); cyl(.185, .03, (.85 * math.cos(a), .85 * math.sin(a), .37), mat(W3))
    cyl(.09, .16, (.15, .1, .86), mat(W1), .1)


def chair(x, y, turn, m, m2, back=.95):
    c, s = math.cos(turn), math.sin(turn)
    P = lambda u, v, z: (x + u * c - v * s, y + u * s + v * c, z)
    box((.42, .42, .06), P(0, 0, .45), m2, .02, (0, 0, turn))
    for u in (-.17, .17):
        box((.06, .06, .45), P(u, -.17, .22), m); box((.06, .06, back), P(u, .19, back / 2), m)
    for z in (.65, .84): box((.36, .04, .1), P(0, .19, z), m2, .02, (0, 0, turn))


def dining_table():
    a, b = mat(W1), mat(W3)
    for i in range(4): box((1.7, .23, .08), (0, -.36 + i * .24, .8), b)
    for x in (-.7, .7):
        for y in (-.36, .36): box((.12, .12, .78), (x, y, .39), a)
        box((.08, .7, .1), (x, 0, .68), a)
    chair(-.4, -.75, math.pi, a, b); chair(.45, -.75, math.pi, a, b); chair(-.4, .8, 0, a, b); chair(.45, .8, 0, a, b)
    candle((0, 0, .84), .22)


def feast_table():
    a, g, sv = mat(W2), mat(GOLD, metal=1), mat(SILV, metal=1)
    box((2.2, .95, .1), (0, 0, .85), mat(W1), .03); box((2.24, .42, .03), (0, 0, .91), mat(RED, False), .01); box((2.2, .05, .06), (0, -.48, .8), g)
    for x in (-.85, .85):
        cyl(.14, .5, (x, 0, .45), a, .09); box((.2, .85, .14), (x, 0, .1), a, .04); ring(.12, .035, (x, 0, .55), g)
    box((1.7, .1, .1), (0, 0, .3), a)
    for x in (-.75, 0, .75): cyl(.16, .02, (x, -.3, .915), sv); cyl(.045, .02, (x + .24, -.24, .92), sv); cyl(.012, .14, (x + .24, -.24, .98), sv); cyl(.03, .1, (x + .24, -.24, 1.08), sv, .055)
    for x in (-.3, .3): cyl(.06, .03, (x, .05, .93), g); candle((x, .05, .94), .28, .035)
    ball(.17, (0, .06, 1.0), mat((.42, .17, .05)), (1.3, 1, .75))
    for x in (-.65, .05, .7): chair(x, .8, 0, a, mat(RED, False), 1.2)


def stick_shelf():
    a, b = mat(W2), mat(W3)
    for x in (-.55, .55):
        for y in (-.16, .16): cyl(.045, 1.5, (x, y, .75), a, seg=10)
    for z in (.2, .72, 1.24): box((1.25, .42, .06), (0, 0, z), b)
    cyl(.13, .22, (-.3, 0, .86), mat((.4, .17, .08), False), .09); cyl(.11, .14, (.2, 0, 1.34), mat((.3, .26, .2), False), .14)
    for i in range(3): cyl(.055, .42, (.05 + i * .12, 0, .8), mat(W1), rot=(math.pi / 2, 0, 0))
    ball(.17, (-.25, 0, .36), mat((.6, .5, .34), False), (1.1, .9, .8)); box((.36, .3, .22), (.28, 0, .35), a)


def clothes_chest():
    a, i, g = mat(W1), mat(IRON, metal=1), mat(GOLD, metal=1)
    box((1.4, .75, .6), (0, 0, .38), a, .03)
    o = cyl(.375, 1.4, (0, 0, .68), mat(W3), rot=(0, math.pi / 2, 0), bev=0)
    for p in o.data.polygons: p.use_smooth = len(p.vertices) < 5
    for x in (-.55, 0, .55): box((.1, .78, .62), (x, 0, .38), i, .01); ring(.375, .035, (x, 0, .68), i, (0, math.pi / 2, 0))
    for x in (-.69, .69): ball(.36, (x, 0, .68), mat(W3), (.06, 1, 1))
    box((1.44, .79, .06), (0, 0, .68), i, .01); box((.2, .06, .22), (0, -.4, .6), g, .02); box((.05, .08, .08), (0, -.42, .58), i, .01)


def wardrobe():
    a, b, g = mat(W2), mat(W1), mat((.75, .3, .12), metal=1)
    box((1.3, .55, 1.95), (0, 0, 1.05), a, .02); box((1.44, .66, .12), (0, 0, 2.06), a, .04); box((1.4, .62, .14), (0, 0, .1), a, .04); box((1.1, .5, .1), (0, 0, 2.17), b, .05)
    for s in (-1, 1):
        box((.6, .06, 1.7), (s * .315, -.29, 1.1), b, .02)
        for z in (.65, 1.5): box((.42, .05, .64), (s * .315, -.32, z), mat(W3), .04)
        for z in (.45, 1.75): box((.14, .03, .06), (s * .55, -.34, z), g, .01)
        ball(.045, (s * .07, -.37, 1.1), g)


def hide_rug():
    random.seed(4); v = [(0, 0, .03)]; n = 72
    for i in range(n):
        t = i / n * math.tau; r = .85 + .32 * abs(math.cos(2 * t)) ** 3 + .1 * math.cos(3 * t) + random.uniform(-.03, .03)
        v.append((r * math.cos(t) * 1.1, r * math.sin(t) * .85, .03))
    me = bpy.data.meshes.new('r'); me.from_pydata(v, [], [(0, i + 1, (i + 1) % n + 1) for i in range(n)]); o = bpy.data.objects.new('r', me); bpy.context.collection.objects.link(o)
    so = o.modifiers.new('s', 'SOLIDIFY'); so.thickness = .08; m = mat((.3, .15, .06)); me.materials.append(m)
    sc = [mat((.36, .19, .08), False), mat((.22, .1, .04), False), mat((.5, .32, .17), False)]
    for i in range(420):
        t = random.uniform(0, math.tau); q = math.sqrt(random.random()) * .92; r = (.85 + .32 * abs(math.cos(2 * t)) ** 3 + .1 * math.cos(3 * t)) * q
        cyl(.022, .2, (r * math.cos(t) * 1.1, r * math.sin(t) * .85, .07), sc[2 if q < .35 else i % 2], .004, (math.pi / 2 - .35, 0, t + math.pi / 2 + random.uniform(-.4, .4)), 5, 0)


def wool_carpet():
    box((1.35, 2, .06), (0, 0, .03), mat((.36, .035, .035), False), .02)
    for k, c in ((.88, GOLD), (.8, (.09, .13, .3)), (.62, CREAM), (.55, (.36, .035, .035))): box((1.35 * k, 2 * (k + (1 - k) * .32), .012), (0, 0, .062 + (1 - k) * .03), mat(c, False), .004)
    for s in (0, .62, -.62): box((.3, .3, .014), (0, s, .085), mat(GOLD, False), .004, (0, 0, math.pi / 4)); box((.16, .16, .014), (0, s, .093), mat((.09, .13, .3), False), .004, (0, 0, math.pi / 4))
    for i in range(26):
        for y in (-1.06, 1.06): cyl(.014, .13, (-.65 + i * .052, y, .03), mat(CREAM, False), rot=(math.pi / 2, 0, 0), seg=6, bev=0)


def chandelier():
    i = mat(IRON, metal=1)
    ring(.75, .05, (0, 0, .5), i); ring(.3, .035, (0, 0, .55), i)
    for k in range(6):
        t = k * math.tau / 6; x, y = math.cos(t), math.sin(t)
        box((.75, .04, .05), (x * .38, y * .38, .52), i, .01, (0, 0, t)); cyl(.05, .07, (x * .75, y * .75, .57), i, .11); candle((x * .75, y * .75, .6), .24, .05)
        cyl(.014, .95, (x * .37, y * .37, .92), i, rot=(0, math.atan2(-.74, .84), t), seg=8, bev=0)
    ball(.08, (0, 0, 1.35), i)
    for k in range(3): ring(.06, .016, (0, 0, 1.45 + k * .1), i, (math.pi / 2, 0, k * math.pi / 2))


def flour():
    m = mat((.62, .5, .33), False)
    ball(.5, (0, 0, .46), m, (1, .85, 1)); cyl(.47, .3, (0, 0, .2), m, .5, bev=.12); cyl(.2, .22, (0, 0, .96), m, .36, bev=.03); ring(.21, .035, (0, 0, .88), mat(W2)); ball(.31, (0, 0, 1.03), mat((.93, .9, .84), False), (1, 1, .55))
    ball(.3, (.62, -.3, .02), mat((.93, .9, .84), False), (1.2, 1, .5))


def honey():
    p = mat((.45, .18, .07), False)
    ball(.5, (0, 0, .48), p, (1, 1, .92)); cyl(.36, .2, (0, 0, .92), p, .4, bev=.03); ring(.4, .05, (0, 0, 1.02), p); h = mat((.95, .5, .03), False)
    h.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .08
    cyl(.35, .05, (0, 0, 1.01), h); ball(.1, (.2, -.38, .95), h, (.9, .7, 1.6)); ball(.075, (-.02, -.45, .9), h, (.8, .6, 2)); cyl(.03, .9, (.12, .05, 1.4), mat(W3), rot=(0, .35, 0))
    for k in range(4): ring(.09, .028, (-.02 + k * .015, .05, 1.06 + k * .055), mat(W3), (0, .35, 0))


def wax():
    m = mat((.85, .55, .12), False)
    box((.95, .6, .34), (0, 0, .17), m, .06); box((.8, .5, .3), (.08, .03, .5), m, .06, (0, 0, .5)); cyl(.26, .3, (-.62, -.42, .15), m, .22, bev=.05)


def candles():
    for x, y, h in ((0, 0, .95), (-.26, -.12, .7), (.25, -.14, .55)): candle((x, y, .06), h, .12)
    cyl(.52, .07, (0, -.05, .03), mat((.35, .2, .1)), .58)


def shoot(name, f):
    if ONLY and name not in ONLY: return
    for c in (bpy.data.objects, bpy.data.meshes, bpy.data.materials):
        for x in list(c): c.remove(x)
    f(); bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get(); P = [o.matrix_world @ Vector(c) for o in bpy.data.objects if o.type == 'MESH' for c in o.evaluated_get(dg).bound_box]
    sc = bpy.context.scene; cd = bpy.data.cameras.new('c'); cd.type = 'ORTHO'; cam = bpy.data.objects.new('c', cd); sc.collection.objects.link(cam); sc.camera = cam
    flat = name in ('hide_rug', 'wool_carpet'); a = math.radians(-58); d = Vector((math.cos(a), math.sin(a), 1.35 if flat else .62)).normalized()
    cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler(); bpy.context.view_layer.update(); R = cam.matrix_world.to_3x3().transposed()
    Q = [R @ p for p in P]; lo = [min(q[i] for q in Q) for i in range(3)]; hi = [max(q[i] for q in Q) for i in range(3)]
    mid = R.transposed() @ Vector([(lo[i] + hi[i]) / 2 for i in range(3)]); cam.location = mid + d * 20; cd.ortho_scale = max(hi[0] - lo[0], hi[1] - lo[1]) * 1.07
    for rot, e, c in (((.75, .1, -.5), 3.5, (1, .93, .82)), ((1.1, 0, 1.2), 1.4, (.7, .82, 1))):
        l = bpy.data.lights.new('l', 'SUN'); l.energy = e; l.color = c; l.angle = .3; lo_ = bpy.data.objects.new('l', l); lo_.rotation_euler = rot; sc.collection.objects.link(lo_)
    if not sc.world: sc.world = bpy.data.worlds.new('w')
    sc.world.use_nodes = True; sc.world.node_tree.nodes['Background'].inputs[0].default_value = (.55, .55, .6, 1); sc.world.node_tree.nodes['Background'].inputs[1].default_value = .7
    sc.render.engine = 'CYCLES'; sc.cycles.samples = 48; sc.cycles.use_denoising = True; sc.render.film_transparent = True; sc.view_settings.view_transform = 'Standard'
    sc.render.resolution_x = sc.render.resolution_y = 128; sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'; sc.render.filepath = OUT + '/' + name + '.png'
    bpy.ops.render.render(write_still=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
for f in (straw_bed, wood_bed, canopy_bed, stump_table, dining_table, feast_table, stick_shelf, clothes_chest, wardrobe, hide_rug, wool_carpet, chandelier, flour, honey, wax): shoot(f.__name__, f)
shoot('candle', candles)
for src, dst, k in (('cooked_meat', 'smoked_meat', (.62, .42, .36)), ('fish', 'smoked_fish', (.78, .5, .26))):   # Geräuchertes: dunkler gefärbt
    if ONLY and dst not in ONLY: continue
    im = bpy.data.images.load(OUT + '/' + src + '.png'); p = list(im.pixels)
    for i in range(0, len(p), 4):
        for j in range(3): p[i + j] *= k[j]
    im.pixels = p; im.filepath_raw = OUT + '/' + dst + '.png'; im.file_format = 'PNG'; im.save()
