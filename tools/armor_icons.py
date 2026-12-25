# Symbole der Rüstungsteile: Eisen, Kupfer, Fell und Häuptlingshelm werden hier modelliert und mit echtem Metall/Haar gerendert.
# blender -b --factory-startup -P tools/armor_icons.py -- [Name,Name…] [Zielordner]
import bpy, sys, math, os
from mathutils import Vector
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))).replace("\\", "/")
N = 72


def link(o):
    bpy.context.scene.collection.objects.link(o)
    return o


def mesh(name, vs, fs, mat, solid=0.0, smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata(vs, [], fs); me.update()
    o = link(bpy.data.objects.new(name, me)); me.materials.append(mat)
    if smooth:
        for p in me.polygons: p.use_smooth = True
    if solid:
        m = o.modifiers.new("s", "SOLIDIFY"); m.thickness = solid; m.offset = -1
    return o


# Schlauch aus Querschnitten [z, x-Mitte, y-Mitte, rx, ry, Rundung]; keel: Grat vorn (-Y); weich dazwischen
def loft(name, secs, mat, solid=0.02, keel=0.0, axis="z", steps=8, close=False):
    P = []
    n = len(secs)
    for i in range(n - 1):
        a, b, c, d = secs[max(i - 1, 0)], secs[i], secs[i + 1], secs[min(i + 2, n - 1)]
        for s in range(steps + (i == n - 2)):
            t = s / steps
            P.append([0.5 * (2 * b[k] + (c[k] - a[k]) * t + (2 * a[k] - 5 * b[k] + 4 * c[k] - d[k]) * t * t + (3 * b[k] - a[k] - 3 * c[k] + d[k]) * t ** 3) for k in range(6)])
    vs, fs = [], []
    for z, cx, cy, rx, ry, e in P:
        for j in range(N):
            w = 2 * math.pi * j / N
            c, s = math.cos(w), math.sin(w)
            x = math.copysign(abs(c) ** (2 / e), c) * rx; y = math.copysign(abs(s) ** (2 / e), s) * ry
            if keel and s < 0:
                y -= keel * math.exp(-(x / 0.075) ** 2)
            vs.append((cx + x, cy + y, z) if axis == "z" else (cx + x, z, cy + y))
    for i in range(len(P) - 1):
        for j in range(N):
            q = (j + 1) % N
            f = (i * N + j, i * N + q, (i + 1) * N + q, (i + 1) * N + j)
            fs.append(f if axis == "z" else f[::-1])
    if close:
        fs.append(tuple(range(N - 1, -1, -1))); fs.append(tuple((len(P) - 1) * N + j for j in range(N)))
    return mesh(name, vs, fs, mat, solid)


def ball(at, r, mat, scale=(1, 1, 1), seg=32):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=seg // 2, radius=r, location=at)
    o = bpy.context.object; o.scale = scale
    bpy.ops.object.shade_smooth(); o.data.materials.append(mat)
    return o


def box(at, size, mat, rot=(0, 0, 0), bev=0.01):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at, rotation=rot)
    o = bpy.context.object; o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(mat); m = o.modifiers.new("b", "BEVEL"); m.width = bev; m.segments = 3
    return o


def cut(o, cutter):
    m = o.modifiers.new("c", "BOOLEAN"); m.object = cutter; m.operation = "DIFFERENCE"; m.solver = "EXACT"
    cutter.hide_render = True
    bpy.context.view_layer.objects.active = o
    for q in bpy.context.selected_objects: q.select_set(False)
    o.select_set(True)
    for q in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=q.name)
    bpy.data.objects.remove(cutter)


def edge(o, w=0.006):
    m = o.modifiers.new("b", "BEVEL"); m.width = w; m.segments = 2; m.limit_method = "ANGLE"; m.angle_limit = 0.7


def rope(pts, r, mat):
    cu = bpy.data.curves.new("r", "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = r; cu.bevel_resolution = 3
    sp = cu.splines.new("BEZIER"); sp.bezier_points.add(len(pts) - 1)
    for b, p in zip(sp.bezier_points, pts):
        b.co = p; b.handle_left_type = b.handle_right_type = "AUTO"
    o = link(bpy.data.objects.new("r", cu)); cu.materials.append(mat)
    return o


def metal(col, dirt):
    m = bpy.data.materials.new("metal"); m.use_nodes = True; t = m.node_tree; b = t.nodes["Principled BSDF"]
    tc = t.nodes.new("ShaderNodeTexCoord")
    def noise(sc, det=8.0, ro=0.6):
        n = t.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = sc; n.inputs["Detail"].default_value = det; n.inputs["Roughness"].default_value = ro
        t.links.new(tc.outputs["Object"], n.inputs["Vector"]); return n.outputs[0]
    ramp = t.nodes.new("ShaderNodeValToRGB"); ramp.color_ramp.elements[0].position = 0.38; ramp.color_ramp.elements[1].position = 0.62
    ramp.color_ramp.elements[0].color = (*dirt, 1); ramp.color_ramp.elements[1].color = (*col, 1)
    t.links.new(noise(5.0), ramp.inputs[0]); t.links.new(ramp.outputs[0], b.inputs["Base Color"])
    b.inputs["Metallic"].default_value = 1.0
    rr = t.nodes.new("ShaderNodeMapRange"); rr.inputs["To Min"].default_value = 0.28; rr.inputs["To Max"].default_value = 0.62
    t.links.new(noise(9.0), rr.inputs["Value"]); t.links.new(rr.outputs[0], b.inputs["Roughness"])
    v = t.nodes.new("ShaderNodeTexVoronoi"); v.feature = "SMOOTH_F1"; v.inputs["Scale"].default_value = 11.0   # Hammerschläge
    t.links.new(tc.outputs["Object"], v.inputs["Vector"])
    b1 = t.nodes.new("ShaderNodeBump"); b1.inputs["Strength"].default_value = 0.35; b1.inputs["Distance"].default_value = 0.02
    b2 = t.nodes.new("ShaderNodeBump"); b2.inputs["Strength"].default_value = 0.25; b2.inputs["Distance"].default_value = 0.004
    t.links.new(v.outputs[0], b1.inputs["Height"]); t.links.new(noise(60.0), b2.inputs["Height"]); t.links.new(b1.outputs[0], b2.inputs["Normal"]); t.links.new(b2.outputs[0], b.inputs["Normal"])
    return m


def stuff(col, col2, rough=0.75, sc=14.0, bump=0.5):
    m = bpy.data.materials.new("stuff"); m.use_nodes = True; t = m.node_tree; b = t.nodes["Principled BSDF"]
    tc = t.nodes.new("ShaderNodeTexCoord"); n = t.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = sc; n.inputs["Detail"].default_value = 9
    r = t.nodes.new("ShaderNodeValToRGB"); r.color_ramp.elements[0].position = 0.35; r.color_ramp.elements[1].position = 0.65; r.color_ramp.elements[0].color = (*col, 1); r.color_ramp.elements[1].color = (*col2, 1)
    t.links.new(tc.outputs["Object"], n.inputs["Vector"]); t.links.new(n.outputs[0], r.inputs[0]); t.links.new(r.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    bp = t.nodes.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = bump; bp.inputs["Distance"].default_value = 0.01
    t.links.new(n.outputs[0], bp.inputs["Height"]); t.links.new(bp.outputs[0], b.inputs["Normal"])
    return m


def hair(o, n, length, mat, down=0.35):
    bpy.context.view_layer.objects.active = o
    for q in bpy.context.selected_objects: q.select_set(False)
    o.select_set(True)
    for q in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=q.name)   # sonst wachsen die Haare nach innen
    o.data.materials.append(mat)
    m = o.modifiers.new("p", "PARTICLE_SYSTEM"); s = o.particle_systems[-1].settings
    s.type = "HAIR"; s.count = n; s.hair_length = length; s.hair_step = 5
    s.material = len(o.data.materials); s.child_type = "INTERPOLATED"; s.rendered_child_count = 14; s.child_length = 1.0
    s.normal_factor = 0.012; s.object_align_factor = (0, 0, -0.016 * down); s.brownian_factor = 0.006
    s.clump_factor = 0.45; s.roughness_1 = 0.02; s.roughness_endpoint = 0.03; s.roughness_2 = 0.02
    s.root_radius = 0.35; s.tip_radius = 0.05; s.radius_scale = 0.006


def rivets(pts, mat, r=0.016):
    for p in pts: ball(p, r, mat, seg=12)


def torso(M, trim, strap, fur=None):
    o = loft("t", [[0.0, 0, 0, .335, .215, 2.2], [.12, 0, 0, .33, .21, 2.2], [.34, 0, -.01, .385, .235, 2.2], [.58, 0, -.015, .43, .25, 2.3], [.78, 0, 0, .43, .22, 2.4], [.93, 0, .01, .34, .16, 2.4], [1.0, 0, .015, .22, .12, 2.2]], M, 0.022, 0.0 if fur else 0.045)
    for s in (-1, 1): cut(o, ball((s * .47, 0, .74), .5, M, (.32, 1, .44)))
    cut(o, ball((0, -.03, 1.03), .5, M, (.36, .62, .30)))
    if fur:
        cut(o, box((0, -.3, .5), (.045, .5, 1.4), M))
        return o
    edge(o)
    for i in range(2):   # Bauchreifen
        f = loft("f", [[-.02 - i * .1, 0, 0, .345 + i * .035, .225 + i * .03, 2.2], [-.09 - i * .1, 0, 0, .365 + i * .04, .245 + i * .035, 2.2], [-.135 - i * .1, 0, 0, .385 + i * .04, .262 + i * .035, 2.2]], M, 0.02)
        edge(f)
    loft("w", [[-.02, 0, 0, .35, .23, 2.2], [.02, 0, 0, .352, .232, 2.2], [.06, 0, 0, .35, .23, 2.2]], strap, 0.02)
    box((0, -.255, .02), (.1, .03, .085), trim, bev=.012); box((0, -.27, .02), (.055, .02, .045), strap)
    for s in (-1, 1):
        rivets([(s * (.13 + .055 * i), -.262 - .0 * i + .012 * i * i, .30 + .0 * i) for i in range(3)], trim)
        box((s * .235, -.10, .965), (.075, .22, .03), strap, (-.55, s * .35, 0)); box((s * .235, -.185, .895), (.095, .02, .06), trim, (-.9, s * .3, 0))
    return o


def dome(M, r=(.36, .43, .44), nose=True):
    o = loft("d", [[0, 0, 0, r[0], r[1], 2], [.13, 0, 0, r[0] * .985, r[1] * .985, 2], [.26, 0, 0, r[0] * .86, r[1] * .86, 2], [.36, 0, 0, r[0] * .62, r[1] * .62, 2], [.42, 0, 0, r[0] * .33, r[1] * .33, 2], [.44, 0, 0, .004, .004, 2]], M, 0.02)
    return o


def helmet(M, trim, strap):
    dome(M)
    b = loft("b", [[-.05, 0, 0, .372, .442, 2], [0, 0, 0, .384, .454, 2], [.05, 0, 0, .374, .444, 2]], trim, 0.025); edge(b)
    rope([(0, -.44, .04), (0, -.40, .2), (0, -.25, .37), (0, 0, .452), (0, .25, .37), (0, .40, .2), (0, .44, .04)], .024, trim)
    n = box((0, -.455, -.13), (.075, .03, .28), trim, (.05, 0, 0), .014)
    w = loft("w", [[-.04, 0, 0, .36, .43, 2], [-.2, 0, .0, .365, .435, 2], [-.36, 0, .02, .35, .42, 2], [-.46, 0, .04, .36, .43, 2]], M, 0.02)
    cut(w, box((0, -.5, -.3), (.40, .9, .7), M, bev=.1)); edge(w)
    rivets([(math.sin(a) * .39, -math.cos(a) * .46, 0) for a in [i * math.pi / 8 for i in range(16)] if abs(math.sin(a)) > .1], strap if False else M, .017)
    for s in (-1, 1): rivets([(s * .33, -.215, z) for z in (-.14, -.26, -.38)], trim, .014)


def leg_x(s): return s * .2


def legs(M, trim, strap, cloth):
    loft("hip", [[.42, 0, 0, .33, .2, 2.4], [.55, 0, 0, .33, .2, 2.4], [.68, 0, 0, .30, .185, 2.4]], cloth, 0.02)
    loft("belt", [[.62, 0, 0, .325, .21, 2.4], [.66, 0, 0, .33, .215, 2.4], [.70, 0, 0, .325, .21, 2.4]], strap, 0.02)
    box((0, -.22, .66), (.11, .03, .1), trim, bev=.014)
    for s in (-1, 1):
        x = leg_x(s)
        loft("c", [[-.78, x, 0, .09, .10, 2], [-.4, x, 0, .115, .12, 2], [0, x, 0, .125, .135, 2], [.3, x * .92, 0, .165, .175, 2], [.5, x * .85, 0, .175, .185, 2]], cloth, 0.01)
        for i in range(3):   # Schurz
            z = .58 - i * .11
            p = loft("p", [[z, x * .98, 0, .165 + i * .012, .205 + i * .012, 2.3], [z - .08, x, 0, .176 + i * .012, .216 + i * .012, 2.3], [z - .135, x * 1.03, 0, .188 + i * .012, .228 + i * .012, 2.3]], M, 0.018); edge(p)
        t = loft("t", [[.24, x, 0, .17, .185, 2.2], [.1, x, 0, .158, .175, 2.2], [-.03, x, 0, .14, .155, 2.2]], M, 0.018); edge(t)
        ball((x, -.055, -.1), .15, M, (1, .95, .92)); ball((x, -.165, -.1), .05, trim, (1, .7, 1)); ball((x + s * .13, -.02, -.1), .09, M, (.35, 1, 1.05))
        g = loft("g", [[-.17, x, 0, .135, .145, 2.2], [-.35, x, .01, .142, .155, 2.2], [-.6, x, 0, .115, .125, 2.2], [-.76, x, 0, .11, .12, 2.2]], M, 0.018, .03); edge(g)
        for z in (-.3, -.62): loft("s", [[z - .02, x, 0, .148 if z > -.5 else .121, .16 if z > -.5 else .131, 2.2], [z + .02, x, 0, .148 if z > -.5 else .121, .16 if z > -.5 else .131, 2.2]], strap, 0.012)


def foot(x, mat, k=1.0, solid=0.02):   # Fersen- bis Zehenschlauch
    return loft("foot", [[.17 * k, x, .07, .003, .003, 2.2], [.155 * k, x, .07, .05, .05, 2.2], [.13, x, .085, .085 * k, .085 * k, 2.4], [.02, x, .10, .105 * k, .115 * k, 2.4], [-.14, x, .085, .11 * k, .095 * k, 2.4], [-.28, x, .068, .115 * k, .075 * k, 2.4], [-.40, x, .055, .09 * k, .055 * k, 2.4], [-.45 * k, x, .05, .045, .03, 2.2], [-.47 * k, x, .05, .003, .003, 2.2]], mat, solid, axis="y")


def boots(M, trim, strap, sole):
    for s in (-1, 1):
        x = s * .2
        foot(x, sole, .97)
        for i, (a, b) in enumerate([(-.44, -.33), (-.36, -.24), (-.27, -.14), (-.17, -.03)]):   # überlappende Schienen
            w = [.075, .118, .124, .122, .12]; h = [.075, .115, .15, .178, .2]
            p = loft("p", [[a, x, .05, w[i] + .004, h[i] + .012, 2.3], [b, x, .05, w[i + 1] + .012, h[i + 1] + .02, 2.3]], M, 0.014, axis="y")
            cut(p, box((x, -.2, -.12), (.5, 1, .26), M)); edge(p)
        h = loft("h", [[.17, x, .055, .07, .06, 2.3], [.12, x, .07, .112, .1, 2.3], [0, x, .08, .125, .125, 2.3]], M, 0.014, axis="y")
        cut(h, box((x, .1, -.12), (.5, 1, .26), M))
        g = loft("g", [[.17, x, .04, .118, .13, 2.2], [.34, x, .035, .12, .132, 2.2], [.58, x, .03, .15, .165, 2.2], [.74, x, .03, .165, .18, 2.2]], M, 0.018, .035); edge(g)
        c = loft("r", [[.72, x, .03, .172, .187, 2.2], [.755, x, .03, .176, .192, 2.2], [.79, x, .03, .172, .187, 2.2]], trim, 0.03); edge(c)
        for z, r in ((.27, .128), (.55, .158)):
            loft("s", [[z - .022, x, .03, r, r + .014, 2.2], [z + .022, x, .03, r + .003, r + .017, 2.2]], strap, 0.014); box((x + s * (r + .01), -.02, z), (.02, .06, .065), trim, bev=.008)
        box((x, -.15, .0), (.24, .62, .035), sole, bev=.015)


def furs(kind, fur, leather, dark, cord):
    if kind == "fur_vest":
        o = torso(leather, None, None, True); hair(o, 5200, .075, fur, 1.0)
        for z in (.2, .42, .62):
            rope([(-.09, -.27, z), (0, -.3, z - .012), (.09, -.27, z)], .012, cord); ball((-.09, -.285, z), .026, cord); ball((.09, -.285, z), .026, cord)
        loft("b", [[.05, 0, 0, .395, .275, 2.2], [.13, 0, 0, .395, .275, 2.2]], dark, 0.02); box((0, -.29, .09), (.11, .03, .11), cord, bev=.014)
    elif kind == "fur_helmet":
        o = dome(leather, (.36, .42)); hair(o, 2600, .05, fur, .5)
        b = loft("b", [[-.06, 0, 0, .385, .445, 2], [.03, 0, 0, .41, .47, 2], [.12, 0, 0, .385, .445, 2]], leather, 0.03); hair(b, 2600, .09, fur, .2)
        for s in (-1, 1):
            f = ball((s * .355, -.03, -.24), .22, leather, (.2, .8, 1.15)); hair(f, 1500, .06, fur, 1.0)
            rope([(s * .36, -.06, -.46), (s * .34, -.08, -.6), (s * .37, -.07, -.72)], .014, cord)
    elif kind == "fur_legs":
        loft("belt", [[.60, 0, 0, .325, .21, 2.4], [.68, 0, 0, .325, .21, 2.4]], dark, 0.02); box((0, -.22, .64), (.1, .03, .1), cord, bev=.014)
        h = loft("hip", [[.36, 0, 0, .34, .205, 2.4], [.55, 0, 0, .33, .2, 2.4], [.64, 0, 0, .31, .19, 2.4]], leather, 0.02); hair(h, 1500, .07, fur, 1)
        for s in (-1, 1):
            x = leg_x(s)
            loft("l", [[-.78, x, 0, .105, .115, 2], [-.5, x, 0, .125, .135, 2], [-.1, x, 0, .14, .15, 2], [.1, x, 0, .15, .16, 2]], leather, 0.02)
            t = loft("t", [[-.08, x, 0, .155, .17, 2], [.2, x, 0, .172, .185, 2], [.45, x * .9, 0, .18, .19, 2]], leather, 0.02); hair(t, 2300, .07, fur, 1)
            for i in range(4):
                z = -.18 - i * .15; r = .15 - i * .009
                rope([(x + r * math.cos(a), r * 1.07 * math.sin(a), z + .06 * math.sin(a + i * math.pi)) for a in [k * math.pi / 5 for k in range(11)]], .012, cord)
    else:
        for s in (-1, 1):
            x = s * .2
            foot(x, leather); box((x, -.15, .0), (.235, .62, .04), dark, bev=.015)
            loft("g", [[.1, x, .05, .118, .125, 2.2], [.3, x, .04, .12, .13, 2.2], [.6, x, .03, .145, .155, 2.2]], leather, 0.02)
            c = loft("c", [[.55, x, .03, .16, .17, 2.2], [.68, x, .03, .18, .19, 2.2], [.8, x, .03, .165, .175, 2.2]], leather, 0.03); hair(c, 2600, .08, fur, .6)
            for i in range(4):
                z = .16 + i * .1; r = .13 + i * .006
                rope([(x - r * .9, -.05, z), (x, -.05 - r * .85, z + .05), (x + r * .9, -.05, z + .1)], .011, cord); rope([(x + r * .9, -.05, z), (x, -.055 - r * .85, z + .05), (x - r * .9, -.05, z + .1)], .011, cord)


def horns(mat, trim):
    for s in (-1, 1):
        cu = bpy.data.curves.new("h", "CURVE"); cu.dimensions = "3D"; cu.bevel_depth = .115; cu.bevel_resolution = 8; cu.resolution_u = 24
        P = [(.30, .10, 1), (.50, .11, .95), (.70, .22, .78), (.80, .44, .52), (.76, .66, .24), (.70, .78, .03)]
        sp = cu.splines.new("NURBS"); sp.points.add(len(P) - 1)
        for p, q in zip(sp.points, P): p.co = (s * q[0], 0, q[1], 1); p.radius = q[2]
        sp.use_endpoint_u = True; sp.order_u = 4
        link(bpy.data.objects.new("h", cu)); cu.materials.append(mat)
        bpy.ops.mesh.primitive_torus_add(location=(s * .40, 0, .105), rotation=(0, math.pi / 2, 0), major_radius=.113, minor_radius=.02); bpy.context.object.data.materials.append(trim); bpy.ops.object.shade_smooth()


def shoot(turn, tilt, path):
    sc = bpy.context.scene
    obs = [o for o in sc.objects if o.type in ("MESH", "CURVE")]
    e = link(bpy.data.objects.new("e", None))
    for o in obs: o.parent = e
    e.rotation_euler = (0, 0, math.radians(turn))
    cam = link(bpy.data.objects.new("c", bpy.data.cameras.new("c"))); sc.camera = cam
    cam.data.type = "ORTHO"; cam.rotation_euler = (math.radians(tilt), 0, 0)
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted(); dg = bpy.context.evaluated_depsgraph_get(); pts = []
    for o in obs:
        ev = o.evaluated_get(dg); me = ev.to_mesh(); pts += [inv @ ev.matrix_world @ v.co for v in me.vertices]
    lo = [min(p[i] for p in pts) for i in range(3)]; hi = [max(p[i] for p in pts) for i in range(3)]
    cam.data.ortho_scale = max(hi[0] - lo[0], hi[1] - lo[1]) * 1.1
    cam.location = cam.matrix_world @ Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, hi[2] + 5))
    def area(at, size, en, col):
        l = link(bpy.data.objects.new("l", bpy.data.lights.new("l", "AREA"))); l.data.energy = en; l.data.size = size; l.data.color = col; l.location = at
        l.rotation_euler = (Vector((0, 0, .2)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    area((-2.2, -3, 3.2), 1.6, 190, (1, .95, .87)); area((3.2, -1.4, 1.2), 1.4, 60, (.72, .84, 1)); area((1.6, 3, 3), 1.6, 170, (1, .86, .68)); area((-3, -.5, -.6), 1.5, 25, (1, .8, .6))
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.16, .16, .17, 1)
    sc.render.engine = "CYCLES"; sc.cycles.samples = 64; sc.cycles.use_denoising = True
    sc.render.film_transparent = True; sc.view_settings.view_transform = "AgX"; sc.view_settings.look = "AgX - Medium High Contrast"; sc.view_settings.exposure = .35
    sc.render.resolution_x = sc.render.resolution_y = 160; sc.render.image_settings.color_mode = "RGBA"; sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


ALL = ["armor", "iron_helmet", "iron_legs", "iron_boots", "copper_armor", "copper_helmet", "copper_legs", "copper_boots", "fur_vest", "fur_helmet", "fur_legs", "fur_boots", "chief_helmet"]
a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = a[1] if len(a) > 1 else R + "/assets/icons"
for name in (a[0].split(",") if a and a[0] else ALL):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    strap = stuff((.045, .022, .012), (.12, .06, .03)); cloth = stuff((.035, .032, .03), (.075, .068, .06), .95, 40); dark = stuff((.03, .018, .012), (.07, .04, .025))
    if name.startswith("copper"): M, T = metal((.86, .40, .20), (.42, .17, .08)), metal((.55, .30, .14), (.25, .12, .06))
    elif name == "chief_helmet": M, T = metal((.24, .22, .22), (.10, .075, .06)), metal((.62, .40, .16), (.25, .14, .06))
    else: M, T = metal((.62, .64, .67), (.30, .29, .29)), metal((.36, .30, .23), (.16, .12, .08))
    kind = name.split("_")[-1]
    if name.startswith("fur"):
        leather = stuff((.10, .052, .024), (.24, .135, .065), .7, 9); cord = stuff((.28, .19, .10), (.45, .33, .2), .8, 30)
        furs(name, stuff((.09, .05, .025), (.36, .24, .14), .6, 6, 0), leather, dark, cord)
    elif kind == "armor": torso(M, T, strap)
    elif kind == "helmet":
        helmet(M, T, strap)
        if name == "chief_helmet": horns(stuff((.42, .31, .18), (.72, .60, .42), .45, 5, .2), T)
    elif kind == "legs": legs(M, T, strap, cloth)
    else: boots(M, T, strap, dark)
    shoot({"armor": -28, "vest": -24, "helmet": -34, "legs": -22, "boots": -38}[kind] if name != "chief_helmet" else -20, 78 if kind != "boots" else 66, f"{out}/{name}.png")
    print("BILD", name)
