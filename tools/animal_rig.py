# Hase und Reh (Tripo-Modelle, schon verkleinert, gedreht, vorne = -Y) riggen und animieren.
# In Blender ausführen, nachdem tools/creature_kit.py geladen ist (gleicher Namensraum).
# Objekte "Hare" und "Deer" müssen in der Szene liegen.
import bpy, math
import numpy as np
from mathutils import Vector

LEG_SETS = {}   # Name -> Liste der Knochen, die zu einem Bein gehören


def seg_dist(p, a, b):
    """Abstand vieler Punkte p (N,3) zur Strecke a-b."""
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1)


def rig_mesh(obj_name, name, bones, region, power=2.0):
    """Rig bauen, Mesh zu name_body machen und Gewichte setzen.
    region(co) -> {bone: Maske (bool-Array)}: wo ein Knochen überhaupt wirken darf."""
    clear(name)
    rig = make_rig(name, 0, bones)
    ob = bpy.data.objects[obj_name]
    ob.name = name + "_body"
    ob.data.name = name + "_mesh"
    ob.parent = rig
    set_weights(ob, rig, bones, region)
    return rig, ob


def set_weights(ob, rig, bones, region, power=2.0, post=None):
    ob.vertex_groups.clear()
    for m in list(ob.modifiers):
        ob.modifiers.remove(m)
    n = len(ob.data.vertices)
    co = np.empty(n * 3)
    ob.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    names = [b[0] for b in bones]
    masks = region(co)
    W = np.zeros((n, len(names)))
    for i, (bn, h, t, p) in enumerate(bones):
        d = seg_dist(co, np.array(h), np.array(t))
        w = 1.0 / (d * d + 1e-5) ** power   # kleiner = weichere Übergänge
        m = masks.get(bn)
        if m is not None:
            w = np.where(m, w, 0.0)
        W[:, i] = w
    # nur die 3 stärksten Knochen je Punkt, dann normieren
    order = np.argsort(-W, axis=1)
    keep = np.zeros_like(W, dtype=bool)
    rows = np.arange(n)[:, None]
    keep[rows, order[:, :3]] = True
    W = np.where(keep, W, 0.0)
    s = W.sum(1, keepdims=True)
    s[s == 0] = 1
    W /= s
    if post:   # weiche Übergänge nachträglich (z. B. Schulter -> Rumpf)
        W = post(co, W, names)
        s = W.sum(1, keepdims=True)
        s[s == 0] = 1
        W /= s
    for i, bn in enumerate(names):
        vg = ob.vertex_groups.new(name=bn)
        idx = np.nonzero(W[:, i] > 0.01)[0]
        for v in idx:
            vg.add([int(v)], float(W[v, i]), 'REPLACE')
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = rig


def leg_side(co, xl, xr):
    """True, wenn der Punkt näher an der linken (+X) Bein-Linie liegt."""
    return np.abs(co[:, 0] - xl) < np.abs(co[:, 0] - xr)


# ------------------------------------------------------------------ Reh
DEER_BONES = [
    ("hips", (0, 0.35, 0.9), (0, 0.35, 1.05), None),
    ("spine", (0, 0.35, 0.9), (0, -0.35, 0.95), "hips"),
    ("neck", (0, -0.45, 0.98), (0, -0.72, 1.32), "spine"),
    ("head", (0, -0.72, 1.32), (0, -0.9, 1.42), "neck"),
    ("tail", (0, 0.6, 0.92), (0, 0.66, 0.75), "hips"),
    ("fl_up.L", (0.11, -0.34, 0.72), (0.11, -0.33, 0.4), "spine"),
    ("fl_low.L", (0.11, -0.33, 0.4), (0.17, -0.4, 0.02), "fl_up.L"),
    ("fl_up.R", (-0.11, -0.36, 0.72), (-0.105, -0.36, 0.4), "spine"),
    ("fl_low.R", (-0.105, -0.36, 0.4), (-0.13, -0.46, 0.02), "fl_up.R"),
    ("hl_up.L", (0.06, 0.42, 0.8), (0.05, 0.58, 0.36), "hips"),
    ("hl_low.L", (0.05, 0.58, 0.36), (0.086, 0.566, 0.02), "hl_up.L"),
    ("hl_up.R", (-0.08, 0.42, 0.8), (-0.09, 0.5, 0.36), "hips"),
    ("hl_low.R", (-0.09, 0.5, 0.36), (-0.14, 0.4, 0.02), "hl_up.R"),
]


def deer_region(co):
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    legzone = z < 0.78
    front = y < 0.05
    leftf = leg_side(co, 0.12, -0.11)
    lefth = leg_side(co, 0.05, -0.09)
    headzone = ((y < -0.62) & (z > 1.2)) | (z > 1.27)   # Kopf samt Geweih: starr
    body = (z > 0.5) & ~headzone
    m = {}
    for bn in ["hips", "spine", "tail"]:
        m[bn] = (body | ((z > 0.42) & front & (np.abs(x) < 0.05))) & (y > -0.65)
    m["neck"] = body & (y < -0.2) & (z > 0.8)
    m["head"] = headzone | ((y < -0.6) & (z > 1.15))
    # Brustmitte zwischen den Vorderbeinen bleibt am Rumpf (sonst reißt sie beim Laufen)
    chest_mid = (z > 0.55) & (np.abs(x) < 0.05)
    m["fl_up.L"] = legzone & front & leftf & ~chest_mid
    m["fl_low.L"] = (z < 0.5) & front & leftf
    m["fl_up.R"] = legzone & front & ~leftf & ~chest_mid
    m["fl_low.R"] = (z < 0.5) & front & ~leftf
    m["hl_up.L"] = legzone & ~front & lefth
    m["hl_low.L"] = (z < 0.5) & ~front & lefth
    m["hl_up.R"] = legzone & ~front & ~lefth
    m["hl_low.R"] = (z < 0.5) & ~front & ~lefth
    # Geweih und Kopf starr am Kopf
    m["neck"] = m["neck"] & ~headzone
    return m


def deer_blend(co, W, names):
    """Oberes Bein geht gleitend in den Rumpf über: ab z 0.45 nimmt der Rumpf zu."""
    z = co[:, 2]
    t = np.clip((z - 0.45) / 0.4, 0.0, 1.0)
    t = t * t * (3 - 2 * t)
    for legs, trunk in [(["fl_up.L", "fl_up.R"], "spine"), (["hl_up.L", "hl_up.R"], "hips")]:
        ti = names.index(trunk)
        for ln in legs:
            li = names.index(ln)
            moved = W[:, li] * t
            W[:, li] -= moved
            W[:, ti] += moved
    return W


# ------------------------------------------------------------------ Hase
def hare_blend(co, W, names):
    """Hinterläufe gehen zwischen z 0.05 und 0.16 gleitend in die Hüfte über."""
    z = co[:, 2]
    t = np.clip((z - 0.05) / 0.11, 0.0, 1.0)
    t = t * t * (3 - 2 * t)
    hi = names.index("hips")
    for ln in ["thigh.L", "thigh.R"]:
        li = names.index(ln)
        moved = W[:, li] * t
        W[:, li] -= moved
        W[:, hi] += moved
    return W


HARE_BONES = [
    ("hips", (0, 0.1, 0.14), (0, 0.1, 0.24), None),
    ("spine", (0, 0.1, 0.16), (0, -0.1, 0.2), "hips"),
    ("head", (0, -0.12, 0.24), (0, -0.22, 0.32), "spine"),
    ("ears", (0, -0.13, 0.37), (0, -0.12, 0.5), "head"),
    ("fl.L", (0.03, -0.1, 0.14), (0.03, -0.13, 0.0), "spine"),
    ("fl.R", (-0.03, -0.1, 0.14), (-0.03, -0.13, 0.0), "spine"),
    ("thigh.L", (0.06, 0.12, 0.17), (0.06, 0.2, 0.05), "hips"),
    ("foot.L", (0.06, 0.2, 0.04), (0.05, 0.0, 0.01), "thigh.L"),
    ("thigh.R", (-0.06, 0.12, 0.17), (-0.06, 0.2, 0.05), "hips"),
    ("foot.R", (-0.06, 0.2, 0.04), (-0.05, 0.0, 0.01), "thigh.R"),
]


def hare_region(co):
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    left = x > 0
    headzone = (y < -0.08) & (z > 0.25)
    frontleg = (y < -0.06) & (z < 0.15) & ~headzone
    hind = (y > -0.05) & (z < 0.2)
    m = {}
    m["hips"] = ~headzone & ~frontleg
    m["spine"] = ~frontleg | (z > 0.1)
    m["head"] = headzone | ((y < -0.15) & (z > 0.2))
    m["ears"] = headzone & (z > 0.37)
    m["fl.L"] = frontleg & left
    m["fl.R"] = frontleg & ~left
    low = hind & (z < 0.17)   # Läufe und Pfoten; nach oben geht es gleitend in die Hüfte über (hare_blend)
    m["thigh.L"] = low & left
    m["foot.L"] = low & left & (z < 0.07)
    m["thigh.R"] = low & ~left
    m["foot.R"] = low & ~left & (z < 0.07)
    return m


def build_rigs():
    deer = rig_mesh("Deer", "deer", DEER_BONES, deer_region)
    hare = rig_mesh("Hare", "hare", HARE_BONES, hare_region)
    deer[0].location = (0, 3, 0)
    deer[1].location = (0, 0, 0)
    hare[1].location = (0, 0, 0)
    return deer, hare


# ------------------------------------------------------------------ Animationen
def act(rig, name, keys, length):
    """Wie action(), aber jeder Knochen bekommt Schlüssel (sonst bleibt in Godot
    die Haltung der vorigen Animation an Knochen hängen, die hier nicht vorkommen)."""
    first = min(keys)
    for b in rig.data.bones:
        keys[first].setdefault(b.name, [])
    return action(rig, name, keys, length)


def deer_anims(rig):
    for t in list(rig.animation_data.nla_tracks) if rig.animation_data else []:
        rig.animation_data.nla_tracks.remove(t)
    # Stehen: atmen, Kopf und Schwanz bewegen sich leicht
    act(rig, "idle", {
        1: {"spine": [], "neck": [], "tail": []},
        24: {"spine": {"rot": [], "loc": (0, 0, 0.008)}, "neck": [(X, -4)], "head": [(Z, 6)], "tail": [(X, 15)]},
        48: {"spine": [], "neck": [], "head": [], "tail": []},
    }, 48)
    # Grasen: Kopf runter zum Boden und kauen
    act(rig, "graze", {
        1: {"neck": [], "head": []},
        12: {"neck": [(X, 62)], "head": [(X, 25)]},
        24: {"neck": [(X, 64)], "head": [(X, 32)]},
        36: {"neck": [(X, 62)], "head": [(X, 25)]},
        48: {"neck": [], "head": []},
    }, 48)

    def gait(name, length, amp, knee, bob, pairs):
        """pairs: Phase je Bein (0..1). Schwung vorwärts = negative X-Drehung."""
        keys = {}
        steps = 8
        for i in range(steps + 1):
            f = 1 + round(i * length / steps)
            ph = i / steps
            k = {}
            for leg, off in pairs.items():
                a = math.sin((ph + off) * math.tau)
                lift = max(0.0, math.cos((ph + off) * math.tau))   # Bein vorne in der Luft: Knie beugen
                up, low = leg
                k[up] = [(X, -amp * a)]
                k[low] = [(X, (knee if "fl" in low else -knee) * lift)]
            k["spine"] = {"rot": [(X, bob[1] * math.sin(ph * math.tau * 2))], "loc": (0, 0, bob[0] * abs(math.sin(ph * math.tau)))}
            k["neck"] = [(X, 4 * math.sin(ph * math.tau * 2))]
            keys[f] = k
        act(rig, name, keys, length)

    legs = {"FL": ("fl_up.L", "fl_low.L"), "FR": ("fl_up.R", "fl_low.R"), "HL": ("hl_up.L", "hl_low.L"), "HR": ("hl_up.R", "hl_low.R")}
    gait("walk", 32, 20, 35, (0.02, 2), {legs["FL"]: 0.0, legs["HR"]: 0.05, legs["FR"]: 0.5, legs["HL"]: 0.55})
    gait("run", 16, 30, 50, (0.06, 6), {legs["FL"]: 0.0, legs["FR"]: 0.1, legs["HL"]: 0.5, legs["HR"]: 0.6})
    # Tod: Vorderbeine knicken ein, dann kippt es auf die Seite
    act(rig, "death", {
        1: {"hips": {"rot": [], "loc": (0, 0, 0)}, "fl_up.L": [], "fl_low.L": [], "fl_up.R": [], "fl_low.R": [], "neck": [], "head": []},
        8: {"hips": {"rot": [(X, 10)], "loc": (0, 0, -0.15)}, "fl_up.L": [(X, -25)], "fl_low.L": [(X, 70)], "fl_up.R": [(X, -25)], "fl_low.R": [(X, 70)], "neck": [(X, 20)], "head": []},
        20: {"hips": {"rot": [(Y, 84)], "loc": (0.12, 0, -0.66)}, "fl_up.L": [(X, -15)], "fl_low.L": [(X, 20)], "fl_up.R": [(X, -10)], "fl_low.R": [(X, 15)], "neck": [(X, -10), (Y, -15)], "head": [(X, 10)]},
        30: {"hips": {"rot": [(Y, 88)], "loc": (0.12, 0, -0.7)}, "fl_up.L": [(X, -12)], "fl_low.L": [(X, 10)], "fl_up.R": [(X, -8)], "fl_low.R": [(X, 8)], "neck": [(X, -15), (Y, -20)], "head": [(X, 15)]},
    }, 30)


def hare_anims(rig):
    for t in list(rig.animation_data.nla_tracks) if rig.animation_data else []:
        rig.animation_data.nla_tracks.remove(t)
    act(rig, "idle", {
        1: {"head": [], "ears": [], "spine": []},
        10: {"head": [(X, -8)], "ears": [(Y, 6)]},
        14: {"head": [(X, -4)], "ears": [(Y, -4)]},
        18: {"head": [(X, -8)], "ears": [(Y, 6)]},
        30: {"head": [], "ears": [], "spine": {"rot": [], "loc": (0, 0, 0.004)}},
        48: {"head": [], "ears": [], "spine": []},
    }, 48)
    # Hoppeln: abstoßen, strecken, landen (für Gehen und Rennen, nur schneller abgespielt)
    act(rig, "hop", {
        1: {"hips": {"rot": [], "loc": (0, 0, 0)}, "spine": [], "thigh.L": [], "thigh.R": [], "foot.L": [], "foot.R": [], "fl.L": [], "fl.R": [], "ears": [], "head": []},
        4: {"hips": {"rot": [(X, -8)], "loc": (0, 0, 0.05)}, "spine": [(X, -6)], "thigh.L": [(X, 25)], "thigh.R": [(X, 25)], "foot.L": [(X, 20)], "foot.R": [(X, 20)],
            "fl.L": [(X, -45)], "fl.R": [(X, -45)], "ears": [(X, 15)], "head": [(X, 10)]},
        7: {"hips": {"rot": [(X, -2)], "loc": (0, 0, 0.09)}, "spine": [(X, -4)], "thigh.L": [(X, 30)], "thigh.R": [(X, 30)], "foot.L": [(X, 25)], "foot.R": [(X, 25)],
            "fl.L": [(X, -30)], "fl.R": [(X, -30)], "ears": [(X, 25)], "head": [(X, 6)]},
        10: {"hips": {"rot": [(X, 6)], "loc": (0, 0, 0.03)}, "spine": [(X, 3)], "thigh.L": [(X, -20)], "thigh.R": [(X, -20)], "foot.L": [(X, -10)], "foot.R": [(X, -10)],
             "fl.L": [(X, 20)], "fl.R": [(X, 20)], "ears": [(X, 10)], "head": [(X, -4)]},
        13: {"hips": {"rot": [], "loc": (0, 0, 0)}, "spine": [], "thigh.L": [], "thigh.R": [], "foot.L": [], "foot.R": [], "fl.L": [], "fl.R": [], "ears": [], "head": []},
    }, 13)
    act(rig, "death", {
        1: {"hips": {"rot": [], "loc": (0, 0, 0)}, "ears": [], "head": [], "thigh.L": [], "thigh.R": []},
        6: {"hips": {"rot": [(Y, 40)], "loc": (0.02, 0, 0.02)}, "ears": [(X, 30)], "head": [(X, 10)]},
        14: {"hips": {"rot": [(Y, 90)], "loc": (0.06, 0, -0.07)}, "ears": [(X, 60)], "head": [(X, -10)], "thigh.L": [(X, -25)], "thigh.R": [(X, -20)]},
        20: {"hips": {"rot": [(Y, 88)], "loc": (0.06, 0, -0.075)}, "ears": [(X, 70)], "head": [(X, -12)], "thigh.L": [(X, -30)], "thigh.R": [(X, -25)]},
    }, 20)


# ------------------------------------------------------------------ Aufräumen der Tripo-Netze
def clean_hare(bm):
    """Hase (schon gedreht/skaliert, vorne = -Y): Lappen am Maul löschen,
    abstehende "Kämme" seitlich am Hals flach drücken und mit Fell daneben einfärben."""
    import bmesh
    dead = [v for v in bm.verts if 0.024 < abs(v.co.x) < 0.068 and -0.245 < v.co.y < -0.195 and 0.232 < v.co.z < 0.305]
    bmesh.ops.delete(bm, geom=dead, context="VERTS")
    # Kämme seitlich am Hals: alles außerhalb der Halswand weg, Löcher klein stopfen
    comb = [v for v in bm.verts if 0.222 < v.co.z < 0.266 and -0.195 < v.co.y < -0.118 and abs(v.co.x) > 0.044]
    bmesh.ops.delete(bm, geom=comb, context="VERTS")
    remove_small_parts(bm, 2000)
    bnd = set(e for e in bm.edges if e.is_boundary and 0.2 < e.verts[0].co.z < 0.31 and e.verts[0].co.y < -0.1)
    new = []
    seen = set()
    for e in list(bnd):   # jede Randschleife einzeln mit Dreiecken schließen
        if e in seen:
            continue
        loop = [e]
        seen.add(e)
        i = 0
        while i < len(loop):
            for v in loop[i].verts:
                for e2 in v.link_edges:
                    if e2 in bnd and e2 not in seen:
                        seen.add(e2)
                        loop.append(e2)
            i += 1
        if len(loop) >= 3:
            new += bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=loop)["geom"]
    faces = [f for f in new if isinstance(f, bmesh.types.BMFace)]
    for f in faces:
        f.smooth = True
    moved = set(v for f in faces for v in f.verts)
    uv = bm.loops.layers.uv.active
    if uv is None:
        return
    # Fellfarbe: UV einer Stelle am Hals knapp über den Kämmen (je Seite)
    for side in (1, -1):
        ref = None
        best = 1e9
        for f in bm.faces:
            if any(v in moved for v in f.verts):
                continue
            c = f.calc_center_median()
            d = (c - Vector((0.05 * side, -0.09, 0.25))).length
            if d < best:
                best, ref = d, f
        ref_uv = ref.loops[0][uv].uv.copy()
        for f in bm.faces:
            if f.calc_center_median().x * side > 0 and any(v in moved for v in f.verts):
                for l in f.loops:
                    l[uv].uv = ref_uv


def remove_small_parts(bm, min_verts):
    import bmesh
    seen = set()
    small = []
    for v in bm.verts:
        if v in seen:
            continue
        comp = [v]
        seen.add(v)
        i = 0
        while i < len(comp):
            for e in comp[i].link_edges:
                o = e.other_vert(comp[i])
                if o not in seen:
                    seen.add(o)
                    comp.append(o)
            i += 1
        if len(comp) < min_verts:
            small += comp
    bmesh.ops.delete(bm, geom=small, context="VERTS")


def rebuild_body(name, src_obj, clean, target_verts, bones, region, power=2.0, post=None):
    """Original-Netz (gedreht, skaliert, verschweißt) aufräumen, verkleinern und als
    name_body ins Rig setzen; Material und Gewichte bleiben/werden neu gesetzt."""
    import bmesh
    me = src_obj.data.copy()
    bm = bmesh.new()
    bm.from_mesh(me)
    if clean:
        clean(bm)
    bm.to_mesh(me)
    bm.free()
    tmp = bpy.data.objects.new(name + "_tmp", me)
    bpy.context.scene.collection.objects.link(tmp)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    tmp.select_set(True)
    bpy.context.view_layer.objects.active = tmp
    m = tmp.modifiers.new("Dec", "DECIMATE")
    m.ratio = min(1.0, target_verts / len(me.vertices))
    bpy.ops.object.modifier_apply(modifier="Dec")
    body = bpy.data.objects[name + "_body"]
    old = body.data
    me.materials.clear()
    me.materials.append(old.materials[0])
    body.data = me
    bpy.data.objects.remove(tmp)
    bpy.data.meshes.remove(old)
    me.name = name + "_mesh"
    set_weights(body, bpy.data.objects[name + "_rig"], bones, region, power, post)
    return body
