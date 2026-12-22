"""Waffen der neuen Gegner: Griff im Ursprung, Stiel nach oben (Blender +Z = Godot +Y), Schneide/Vorderseite nach -Y (Godot +Z).
blender -b --factory-startup --python tools/make_arms.py -- [PRUEFBILD.png]   -> assets/models/items/arm_*.glb"""
import bpy, sys, math, random, numpy as np
from mathutils import Vector, noise, Matrix
A = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
Z = "assets/models/items/"
def neu(): bpy.ops.wm.read_factory_settings(use_empty=True); random.seed(4)
def mat(n, metall, rau, glut=None):
    m = bpy.data.materials.new(n); m.use_nodes = True; t = m.node_tree; b = t.nodes["Principled BSDF"]; b.inputs["Metallic"].default_value = metall; b.inputs["Roughness"].default_value = rau
    v = t.nodes.new("ShaderNodeVertexColor"); v.layer_name = "Col"; t.links.new(v.outputs["Color"], b.inputs["Base Color"])
    if glut: b.inputs["Emission Color"].default_value = (*glut, 1); b.inputs["Emission Strength"].default_value = 2.5
    return m
def farbe(o, c, fein=9.0, tief=.55, laengs=1.0):   # Maserung/Rost: Farbe je Ecke
    a = o.data.color_attributes.new("Col", "FLOAT_COLOR", "POINT"); s = random.random() * 50
    for i, v in enumerate(o.data.vertices):
        p = Vector((v.co.x * fein * 3, v.co.y * fein * 3, v.co.z * fein * laengs + s)); f = 1 - tief * (.5 + .5 * noise.fractal(p, 1, 2, 4))
        a.data[i].color = (*[x * f for x in c], 1)
def fertig(o, m, c, **k):
    bpy.context.view_layer.objects.active = o; [x.select_set(x is o) for x in bpy.data.objects]; bpy.ops.object.transform_apply(); o.data.materials.append(m); farbe(o, c, **k); bpy.ops.object.shade_auto_smooth(angle=.7) if k.get("fein", 0) != -1 else None; return o
def rohr(pts, seg=14):   # Stiel: [(x, y, z, Radius)], leicht knorrig
    n = len(pts); V = []; F = []
    for x, y, z, r in pts:
        for i in range(seg):
            w = math.tau * i / seg; V.append((x + r * math.cos(w), y + r * math.sin(w), z))
    for j in range(n - 1):
        for i in range(seg): a = j * seg + i; b = j * seg + (i + 1) % seg; F.append((a, b, b + seg, a + seg))
    F += [tuple(range(seg))[::-1], tuple(range((n - 1) * seg, n * seg))]; me = bpy.data.meshes.new("r"); me.from_pydata(V, [], F); o = bpy.data.objects.new("r", me); bpy.context.collection.objects.link(o); return o
def beul(o, k, f):
    for v in o.data.vertices: v.co += v.normal * k * noise.fractal(v.co * f, 1, 2, 4)
def kante(o, w):
    m = o.modifiers.new("b", "BEVEL"); m.width = w; m.segments = 2; bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="b")
def dorn(at, zu, r, l, m, c):
    bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=r, depth=l); o = bpy.context.object; d = Vector(zu).normalized(); o.rotation_euler = d.to_track_quat("Z", "Y").to_euler(); o.location = Vector(at) + d * l * .45; return fertig(o, m, c)
def kugel(at, r, m, c, sk=(1, 1, 1), beule=0.0, fein=9.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=18, radius=r, location=at); o = bpy.context.object; o.scale = sk
    if beule: beul(o, beule, 6 / r * .1)
    return fertig(o, m, c, fein=fein)
def ring(at, R, r, m, c, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=40, minor_segments=8, location=at, rotation=rot); return fertig(bpy.context.object, m, c)
def schild():
    H = mat("Holz", 0, .85); E = mat("Eisen", .75, .5); R = .36; n = 7; b = 2 * R / n
    for i in range(n):   # Bretter, gerundet zugeschnitten
        x0 = -R + i * b + .002; x1 = x0 + b - .004; V = []; F = []; q = 14; tie = random.uniform(-.002, .002)
        for k in range(q + 1):
            t = k / q
            for s in range(7):
                x = x0 + (x1 - x0) * s / 6; h = math.sqrt(max(0, R * R - x * x)); V.append((x, -.011 + tie + (.004 if s in (0, 6) else 0), -h + 2 * h * t))
        for k in range(q): F += [(k * 7 + s, k * 7 + s + 1, k * 7 + s + 8, k * 7 + s + 7) for s in range(6)]
        me = bpy.data.meshes.new("p"); me.from_pydata(V, [], F); o = bpy.data.objects.new("p", me); bpy.context.collection.objects.link(o); g = random.uniform(.75, 1.15); fertig(o, H, (.24 * g, .145 * g, .075 * g), laengs=.5)
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=R, depth=.012, rotation=(math.pi / 2, 0, 0)); fertig(bpy.context.object, H, (.1, .06, .035))   # Rückseite, schließt die Fugen
    ring((0, 0, 0), R, .017, E, (.30, .24, .20), (math.pi / 2, 0, 0)); kugel((0, -.012, 0), .085, E, (.36, .33, .31), (1, .8, 1)); ring((0, -.016, 0), .095, .012, E, (.28, .22, .18), (math.pi / 2, 0, 0))
    for k in range(12): w = math.tau * k / 12; kugel((.31 * math.cos(w), -.014, .31 * math.sin(w)), .013, E, (.42, .38, .35), (1, .6, 1))
    for x in o_all(): x.location.y -= .07
def o_all(): return [o for o in bpy.data.objects if o.type == "MESH"]
def klinge(l, b, d, z0, m, c, zack=0.0):
    V = []; F = []; q = 40
    for k in range(q + 1):
        t = k / q; w = b * (1 - .25 * t) * (1 if t < .86 else max(.02, (1 - t) / .14)); w1 = w * (1 + zack * noise.noise(Vector((t * 14, 1, 0)))); w2 = w * (1 + zack * noise.noise(Vector((t * 14, 7, 3)))); z = z0 + l * t; h = d * (1 - .5 * t) * (1 if t < .9 else max(.05, (1 - t) / .1))
        V += [(0, -w1, z), (h, 0, z), (0, w2, z), (-h, 0, z)]
    for k in range(q):
        for i in range(4): a = k * 4 + i; e = k * 4 + (i + 1) % 4; F.append((a, e, e + 4, a + 4))
    F += [(3, 2, 1, 0), tuple(range(q * 4, q * 4 + 4))]; me = bpy.data.meshes.new("k"); me.from_pydata(V, [], F); o = bpy.data.objects.new("k", me); bpy.context.collection.objects.link(o); return fertig(o, m, c, fein=6)
def schwert_dunkel():
    S = mat("Stahl", .55, .5); L = mat("Leder", 0, .8); G = mat("Glut", 0, .5, (1, .06, .02)); klinge(1.15, .055, .014, .16, S, (.075, .075, .09), .12)
    for k in range(9):   # glühende Runen in der Hohlkehle
        z = .28 + k * .085
        for sx in (1, -1):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(sx * .0125 * (1 - .4 * k / 9), 0, z)); o = bpy.context.object; o.scale = (.003, .008 + .008 * (k % 3), .045); o.rotation_euler = (.5 * (-1) ** k, 0, 0); fertig(o, G, (1, .1, .04))
    o = rohr([(0, 0, z, .017 + .002 * math.cos(z * 220)) for z in np.linspace(-.17, .13, 40)]); fertig(o, L, (.07, .035, .03)); kugel((0, 0, -.19), .034, S, (.1, .1, .12)); kugel((0, 0, -.19), .02, G, (1, .1, .04), (1.9, 1, 1))
    for s in (1, -1): o = rohr([(0, 0, z, .02 - .1 * z * z) for z in np.linspace(0, .2, 10)]); o.rotation_euler = (s * 1.25, 0, 0); o.location = (0, 0, .14); fertig(o, S, (.11, .11, .13)); dorn((0, -s * .19, .2), (0, -s * .5, 1), .016, .09, S, (.12, .12, .14))
def keule_feuer():
    H = mat("Holz", 0, .85); E = mat("Eisen", .8, .45); G = mat("Glut", 0, .6, (1, .32, .04)); o = rohr([(.006 * math.sin(z * 9), 0, z, .03 + .003 * math.sin(z * 31)) for z in np.linspace(-.55, .85, 60)]); fertig(o, H, (.15, .085, .05))
    for z in (-.53, -.2, .2, .62, .8): ring((0, 0, z), .034, .011, E, (.24, .2, .18))
    kugel((0, 0, 1.0), .17, G, (1, .42, .08), beule=.02)
    for k in range(8):   # Eisenkäfig mit Dornen um die Glut
        w = math.tau * k / 8; o = rohr([(.2 * math.sin(math.pi * t) + .015, 0, .78 + .44 * t, .018) for t in np.linspace(0, 1, 16)], 8); o.rotation_euler = (0, 0, w); fertig(o, E, (.17, .14, .13))
        for z in (.93, 1.08): dorn((.2 * math.cos(w), .2 * math.sin(w), z), (math.cos(w), math.sin(w), .15), .026, .13, E, (.3, .27, .25))
    ring((0, 0, 1.0), .215, .018, E, (.2, .16, .15)); dorn((0, 0, 1.2), (0, 0, 1), .05, .24, E, (.3, .27, .25)); dorn((0, 0, -.55), (0, 0, -1), .035, .13, E, (.3, .27, .25))
def keule_troll():
    H = mat("Holz", 0, .9); E = mat("Eisen", .7, .6); o = rohr([(.02 * math.sin(z * 4), .015 * math.cos(z * 5), z, (.042 + .1 * max(0, min(1, (z + .05) / 1.0)) ** 1.6) * math.sqrt(max(.004, 1 - max(0, (z - 1.03) / .12) ** 2))) for z in np.linspace(-.25, 1.15, 80)], 26); o.data.update(); beul(o, .035, 5); fertig(o, H, (.2, .13, .08), laengs=.4)
    for k in range(9): w = k * 2.4; z = .72 + .045 * k; r = .12; kugel((r * math.cos(w), r * math.sin(w), z - .03), .05, H, (.17, .11, .07), beule=.01) if k % 3 == 0 else dorn((r * math.cos(w), r * math.sin(w), z), (math.cos(w), math.sin(w), .3), .016, .12, E, (.3, .22, .17))
    ring((0, 0, .62), .115, .014, E, (.25, .17, .12), (.1, 0, 0))
def stab():
    H = mat("Holz", 0, .85); K = mat("Knochen", 0, .7); G = mat("Glut", 0, .5, (.95, .1, .04)); o = rohr([(.018 * math.sin(z * 5), .012 * math.sin(z * 7), z, .019 + .005 * noise.noise(Vector((0, 0, z * 9)))) for z in np.linspace(-1.05, .68, 90)]); fertig(o, H, (.17, .105, .06), laengs=.5)
    c = (.55, .47, .33); kugel((0, 0, .8), .085, K, c, (.85, 1.05, 1)); kugel((0, -.05, .73), .05, K, c, (.95, .9, .8))   # Schädel mit glühenden Augen
    for s in (1, -1):
        kugel((s * .032, -.077, .795), .02, G, (1, .15, .05)); o = rohr([(s * (.07 + .09 * math.sin(t * 2.2)), .02, .84 + .2 * t, .02 * (1 - .9 * t)) for t in np.linspace(0, 1, 16)], 10); fertig(o, K, (.2, .16, .12))
        for k in range(3): kugel((s * (.012 + .0) + (k - 1) * .012, -.09, .705), .007, K, c, (1, .8, 1.6))
    for z in (.55, .59, .63): ring((0, 0, z), .024, .006, H, (.32, .2, .1))
def stab_hexe():
    H = mat("Holz", 0, .9); G = mat("Glut", 0, .3, (.15, 1, .12)); F = mat("Feder", 0, .8); c = (.13, .1, .07); fertig(rohr([(.03 * math.sin(z * 4 + 1), .02 * math.sin(z * 6), z, .021 + .007 * noise.noise(Vector((3, 0, z * 7)))) for z in np.linspace(-1.05, .6, 90)]), H, c, laengs=.5)
    for k in range(5):   # Wurzelfinger umklammern den Kristall
        w = math.tau * k / 5; fertig(rohr([((.02 + .085 * math.sin(math.pi * t ** .8)) * math.cos(w + t * 1.6), (.02 + .085 * math.sin(math.pi * t ** .8)) * math.sin(w + t * 1.6), .57 + .38 * t, .017 * (1 - .8 * t)) for t in np.linspace(0, 1, 18)], 8), H, c)
    for r, l, o_, n in ((.05, .13, .8, 1), (.05, .09, .69, -1)): bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=r, depth=l, location=(0, 0, .745 + n * l / 2), rotation=(0 if n > 0 else math.pi, 0, 0)); fertig(bpy.context.object, G, (.2, .9, .2))
    for k in range(4):   # Federn und Lederband
        ring((.03 * math.sin(.5 * 4 + 1), .02 * math.sin(3), .5 - .025 * k), .026, .007, F, (.3, .13, .08))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=8, radius=1, location=(.05 * (-1) ** k, -.01 * k, .36 - .03 * k)); o = bpy.context.object; o.scale = (.014, .004, .09); o.rotation_euler = (.1 * k, .25 * (-1) ** (k + 1), k); fertig(o, F, (.05, .05, .07))
bilder = []
for n, f in dict(schild=schild, schwert_dunkel=schwert_dunkel, keule_feuer=keule_feuer, keule_troll=keule_troll, stab=stab, stab_hexe=stab_hexe).items():
    neu(); f(); obs = o_all(); [o.select_set(True) for o in obs]; bpy.context.view_layer.objects.active = obs[0]; bpy.ops.object.transform_apply(); bpy.ops.object.join(); o = bpy.context.object; o.name = o.data.name = n
    print("ARM", n, len(o.data.polygons), [round(x, 2) for x in o.dimensions]); bpy.ops.export_scene.gltf(filepath=Z + "arm_" + n + ".glb", export_format="GLB", use_selection=True, export_apply=True, export_animations=False, export_yup=True)
