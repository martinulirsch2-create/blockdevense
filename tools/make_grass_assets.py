# Grasbüschel und Wiesenblumen fürs Spiel (Godot) aus echten 3D-Halmen.
# Ausführen (ohne die offene Szene anzufassen):
#   "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup -P tools/make_grass_assets.py
# Schreibt nach assets/models/:
#   grass_tuft_a.glb, grass_tuft_b.glb   Büschel aus 9 bzw. 13 gebogenen, spitz zulaufenden Halmen (je 4 Segmente)
#   flower_daisy.glb (weiß), flower_buttercup.glb (gelb), flower_poppy.glb (rot-orange)
# Kanäle (vom Grasshader shaders/grass.gdshader gelesen):
#   UV2.x  = Höhe entlang des Halms/Stiels: 0.0 an der Wurzel ... 1.0 an der Spitze (Wind, Wurzel-AO, Spitzen-SSS)
#   Farbe  = Vertex-Farbe (Gras weiß: die Tönung kommt je Büschel aus dem Spiel; Blumen: Stiel grün, Blüte farbig)
# Ursprung jedes Modells exakt an der Wurzel (0, 0, 0). Blender Z oben -> glTF/Godot Y oben (macht der Exporter).
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models")
SEG = 3   # Segmente je Halm (genug Stützpunkte zum Biegen, wenig Dreiecke bei dichtem Rasen)


def blade(bm, uv, uv2, col, root, out, height, lean, width, curl=0.0, rgb=(1, 1, 1)):
    """Ein Halm: Streifen aus SEG Segmenten, unten breit, oben spitz, nach außen gebogen (quadratisch)."""
    side = Vector((-out.y, out.x, 0.0))
    rows = []
    for i in range(SEG + 1):
        t = i / SEG
        bend = out * (lean * t * t) + side * (curl * t * t)   # Biegung wächst zur Spitze
        c = root + bend + Vector((0, 0, height * (t - 0.12 * lean / max(height, 0.01) * t * t)))
        w = width * (1.0 - t) ** 0.85 if i < SEG else 0.0
        if i < SEG:
            rows.append((bm.verts.new(c - side * w), bm.verts.new(c + side * w), t))
        else:
            rows.append((bm.verts.new(c), None, t))
    faces = []
    for i in range(SEG):
        a, b, ta = rows[i]
        c, d, tb = rows[i + 1]
        if d is None:   # Spitze: Dreieck
            f = bm.faces.new((a, b, c))
            ts = [ta, ta, tb]
            us = [0.0, 1.0, 0.5]
        else:
            f = bm.faces.new((a, b, d, c))
            ts = [ta, ta, tb, tb]
            us = [0.0, 1.0, 1.0, 0.0]
        for loop, t, u in zip(f.loops, ts, us):
            loop[uv].uv = (u, t)
            loop[uv2].uv = (t, 0.0)
            loop[col] = (*rgb, 1.0)
        faces.append(f)
    return faces


def disc(bm, uv, uv2, col, center, radius, n, rgb, h=1.0, lift=0.0):
    """Flache Scheibe (Blütenmitte), leicht gewölbt."""
    mid = bm.verts.new(center + Vector((0, 0, lift)))
    ring = [bm.verts.new(center + Vector((math.cos(a) * radius, math.sin(a) * radius, 0))) for a in [i * math.tau / n for i in range(n)]]
    for i in range(n):
        f = bm.faces.new((mid, ring[i], ring[(i + 1) % n]))
        for loop in f.loops:
            loop[uv].uv = (0.5, h)
            loop[uv2].uv = (h, 0.0)
            loop[col] = (*rgb, 1.0)


def petal(bm, uv, uv2, col, center, ang, length, width, tilt, rgb, h=1.0):
    """Ein Blütenblatt: Raute vom Zentrum nach außen, um tilt nach oben gekippt (Kelch)."""
    d = Vector((math.cos(ang), math.sin(ang), 0))
    s = Vector((-d.y, d.x, 0))
    up = Vector((0, 0, 1))
    tip = center + (d * math.cos(tilt) + up * math.sin(tilt)) * length
    mid = center + (d * math.cos(tilt) + up * math.sin(tilt)) * length * 0.5
    vs = [bm.verts.new(center), bm.verts.new(mid - s * width), bm.verts.new(tip), bm.verts.new(mid + s * width)]
    f = bm.faces.new(vs)
    for loop, k in zip(f.loops, [0.0, 0.5, 1.0, 0.5]):
        loop[uv].uv = (k, h)
        loop[uv2].uv = (h, 0.0)
        c = [min(1.0, v * (0.8 + 0.25 * k)) for v in rgb]   # innen etwas dunkler, außen hell
        loop[col] = (*c, 1.0)


def new_bm():
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    uv2 = bm.loops.layers.uv.new("height")
    col = bm.loops.layers.color.new("Col")
    return bm, uv, uv2, col


def to_object(bm, name):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    # Normalen schräg nach oben: Halme werden von oben beleuchtet wie der Boden (keine schwarzen Kanten im Gegenlicht)
    me.update()
    up = Vector((0, 0, 1))
    custom = []
    for poly in me.polygons:
        for li in poly.loop_indices:
            n = poly.normal.copy()
            if n.z < 0:
                n = -n
            custom.append((n * 0.35 + up * 0.65).normalized())
    try:
        me.normals_split_custom_set(custom)
    except Exception:
        pass
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def export(ob, file):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT, file)
    kw = dict(filepath=path, use_selection=True, export_format="GLB", export_texcoords=True, export_normals=True, export_apply=True)
    for extra in ({"export_vertex_color": "ACTIVE", "export_materials": "NONE"}, {"export_colors": True, "export_materials": "NONE"}, {}):
        try:
            bpy.ops.export_scene.gltf(**kw, **extra)
            break
        except TypeError:
            continue
    print("exported", path, len(ob.data.vertices), "verts")


def make_tuft(name, n, seed):
    """Dichtes Rasenstück: viele feine Halme, über eine Fläche von ~40 cm verteilt (deckt den Boden zu)."""
    rnd = random.Random(seed)
    bm, uv, uv2, col = new_bm()
    for i in range(n):
        a = rnd.uniform(0, math.tau)
        out = Vector((math.cos(a), math.sin(a), 0))
        root = Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), 0))
        lean = Vector((math.cos(a + rnd.uniform(-0.6, 0.6)), math.sin(a + rnd.uniform(-0.6, 0.6)), 0))
        v = rnd.uniform(0.82, 1.1)   # Helligkeit je Halm: gesprenkelter Rasen
        y = rnd.uniform(0.95, 1.08)  # mal gelblicher, mal blauer
        blade(bm, uv, uv2, col, root, lean, rnd.uniform(0.2, 0.42), rnd.uniform(0.04, 0.16), rnd.uniform(0.007, 0.012),
              curl=rnd.uniform(-0.04, 0.04), rgb=(min(1.0, v * y), min(1.0, v), min(1.0, v * (2.0 - y))))
    export(to_object(bm, name), name + ".glb")


def make_flower(name, petal_rgb, center_rgb, petals, plen, pwid, tilt, seed):
    rnd = random.Random(seed)
    bm, uv, uv2, col = new_bm()
    h = rnd.uniform(0.38, 0.44)
    green = (0.30, 0.52, 0.18)
    out = Vector((1, 0, 0))
    blade(bm, uv, uv2, col, Vector((0, 0, 0)), out, h, 0.05, 0.012, rgb=green)   # Stiel (dünner, kaum gebogen)
    blade(bm, uv, uv2, col, Vector((0, 0, 0)), Vector((-0.7, 0.7, 0)), h * 0.35, 0.08, 0.02, rgb=green)   # zwei Blätter am Fuß
    blade(bm, uv, uv2, col, Vector((0, 0, 0)), Vector((-0.6, -0.8, 0)), h * 0.3, 0.07, 0.02, rgb=green)
    top = Vector((0.05, 0, h * 0.995))
    for k in range(petals):
        petal(bm, uv, uv2, col, top, k * math.tau / petals + rnd.uniform(-0.1, 0.1), plen, pwid, tilt, petal_rgb)
    disc(bm, uv, uv2, col, top + Vector((0, 0, 0.004)), plen * 0.32, 8, center_rgb, lift=0.012)
    export(to_object(bm, name), name + ".glb")


for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
make_tuft("grass_tuft_a", 60, 11)
make_tuft("grass_tuft_b", 68, 23)
make_flower("flower_daisy", (0.97, 0.97, 0.95), (0.95, 0.75, 0.15), 12, 0.07, 0.016, 0.15, 5)
make_flower("flower_buttercup", (1.0, 0.86, 0.12), (0.85, 0.6, 0.1), 5, 0.05, 0.028, 0.55, 6)
make_flower("flower_poppy", (0.95, 0.32, 0.12), (0.12, 0.1, 0.08), 4, 0.065, 0.045, 0.45, 7)
