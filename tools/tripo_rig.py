# Tripo-Modelle (Szene "Incoming", Objekte in_<name>) riggen, animieren und exportieren.
# In Blender ausführen; lädt creature_kit.py und animal_rig.py (make_rig, action, set_weights).
# Gelenke werden als Pixel im Frontbild angegeben (600 px, Ortho-Größe 1,1, Bildmitte z = 0,5,
# Modell 1,0 hoch, steht bei x = 0); die Tiefe (y) sucht sich das Skript aus dem Netz.
import bpy, bmesh, math
import numpy as np
from mathutils import Vector, Matrix

TOOLS = "C:/Users/marti/Documents/blockdevense/tools/"
exec(open(TOOLS + "creature_kit.py", encoding="utf-8").read())
exec(open(TOOLS + "animal_rig.py", encoding="utf-8").read())

PX = 545.4545


def px(x, y):
    return ((x - 300) / PX, 0.5 - (y - 300) / PX)


HEAD_KEEP = 0      # > 0: so viele Punkte bleiben für den Kopf (oberstes HEAD_FRAC der Höhe), der Rest bekommt target_verts
HEAD_FRAC = 0.14


def _decimate_head(ob, body_verts, head_verts):
    """Kopf und Körper getrennt verkleinern (Auswahl im Bearbeitungsmodus)."""
    me = ob.data
    zs = [v.co.z for v in me.vertices]
    cut = max(zs) - (max(zs) - min(zs)) * HEAD_FRAC
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_mode(type='FACE')
    for head, budget in [(True, head_verts), (False, body_verts)]:
        bm = bmesh.from_edit_mesh(me)
        n = 0
        for v in bm.verts:
            v.select = False
        for e in bm.edges:
            e.select = False
        for f in bm.faces:
            f.select = all(v.co.z > cut for v in f.verts) == head
        bm.select_flush_mode()
        n = sum(1 for v in bm.verts if v.select)
        bmesh.update_edit_mesh(me)
        if n > budget:
            bpy.ops.mesh.decimate(ratio=budget / n)
    bpy.ops.object.mode_set(mode='OBJECT')
    print("HEAD_DEC", ob.name, "verts", len(me.vertices))


def prep(src_name, name, height, target_verts, rot_z=0.0, keep=None, center_x=False):
    """Kopie des Originals: verschweißen, verkleinern, auf height skalieren, in eigene Szene."""
    src = bpy.data.objects[src_name]
    me = src.data.copy()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    if keep:
        keep(bm)
    bm.to_mesh(me)
    bm.free()
    sc = bpy.data.scenes.get("Tripo") or bpy.data.scenes.new("Tripo")
    clear(name)
    ob = bpy.data.objects.new(name + "_body", me)
    sc.collection.objects.link(ob)
    bpy.context.window.scene = sc
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    if HEAD_KEEP > 0:   # Menschen: Kopf mit eigenem Punktebudget, sonst wird das Gesicht grob und eckig
        _decimate_head(ob, target_verts, HEAD_KEEP)
    else:
        m = ob.modifiers.new("Dec", "DECIMATE")
        m.ratio = min(1.0, target_verts / len(me.vertices))
        bpy.ops.object.modifier_apply(modifier="Dec")
    me = ob.data
    me.name = name + "_mesh"
    me.transform(Matrix.Rotation(rot_z, 4, 'Z'))
    pts = np.array([v.co for v in me.vertices])
    mn, mx = pts.min(0), pts.max(0)
    cx = float(np.median(pts[:, 0])) if center_x else 0.0   # Körpermitte auf x = 0 (für links/rechts)
    me.transform(Matrix.Translation((-cx, 0, -mn[2])))
    me.transform(Matrix.Scale(height, 4))
    return ob


def co_of(ob):
    n = len(ob.data.vertices)
    co = np.empty(n * 3)
    ob.data.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def depth(co, x, z, h, r=0.05):
    """Mittlere Tiefe der Punkte nahe (x, z) (alles in Metern)."""
    m = (np.abs(co[:, 0] - x) < r * h) & (np.abs(co[:, 2] - z) < r * h)
    if m.sum() < 5:
        return float(np.median(co[:, 1]))
    return float(co[m, 1].mean())


def bones_from_px(ob, h, spec):
    """spec: [(name, (px,py) Kopf, (px,py) Ende, parent, dy Ende oder None)] -> Knochen in Metern."""
    co = co_of(ob)
    out = []
    for bn, a, b, parent, *extra in spec:
        ax, az = px(*a)
        bx, bz = px(*b)
        ha = (ax * h, depth(co, ax * h, az * h, h), az * h)
        hb = (bx * h, depth(co, bx * h, bz * h, h), bz * h)
        if extra and extra[0] is not None:   # Fuß: nach vorne
            hb = (hb[0], ha[1] + extra[0] * h, hb[2])
        out.append((bn, ha, hb, parent))
    return out


def humanoid_region(bones, props=None):
    """Seiten trennen: .L nur bei x > -eps, .R nur bei x < eps; Beine nur unten, Arme/Kopf nur oben."""
    B = {b[0]: b for b in bones}
    hip_z = B["hips"][1][2]
    neck_z = B["head"][1][2]

    def region(co):
        x, z = co[:, 0], co[:, 2]
        eps = 0.03
        masks = {}
        for bn, hd, tl, p in bones:
            m = np.ones(len(co), bool)
            if bn.endswith(".L"):
                m &= x > -eps
            if bn.endswith(".R"):
                m &= x < eps
            if bn.startswith(("thigh", "shin", "foot")):
                m &= z < hip_z + 0.08 * (neck_z / 0.8)
            if bn.startswith(("upperarm", "forearm", "hand")):
                m &= z > hip_z - 0.25 * (neck_z / 0.8)
            if bn == "head":
                m &= z > neck_z - 0.04
            masks[bn] = m
        return masks
    return region


def pin_props(ob, rig, boxes):
    """Waffen/Stäbe starr an einen Knochen: boxes = [(bone, (xmin,xmax), (zmin,zmax))] in Metern."""
    co = co_of(ob)
    for bone, (x0, x1), (z0, z1) in boxes:
        m = (co[:, 0] > x0) & (co[:, 0] < x1) & (co[:, 2] > z0) & (co[:, 2] < z1)
        idx = np.nonzero(m)[0].tolist()
        for vg in ob.vertex_groups:
            vg.remove(idx)
        ob.vertex_groups[bone].add(idx, 1.0, 'REPLACE')


def rig_tripo(ob, name, bones, region, power=2.0):
    rig = make_rig(name, 0, bones)
    ob.parent = rig
    set_weights(ob, rig, bones, region, power)
    return rig


def clear_tracks(rig):
    if rig.animation_data:
        for t in list(rig.animation_data.nla_tracks):
            rig.animation_data.nla_tracks.remove(t)


def export_tripo(name, file, tex=1024):
    """Texturen verkleinern (Kopien) und als GLB mit JPEG-Bildern exportieren."""
    body = bpy.data.objects[name + "_body"]
    mat = body.data.materials[0]
    if not mat.get("small"):
        mat = mat.copy()
        mat["small"] = True
        for n in mat.node_tree.nodes:
            if n.type == 'TEX_IMAGE' and n.image:
                im = n.image.copy()
                im.scale(tex, tex)
                n.image = im
        body.data.materials[0] = mat
    rig = bpy.data.objects[name + "_rig"]
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=MODEL_DIR + file, export_format='GLB', use_selection=True,
                              export_animation_mode='NLA_TRACKS', export_apply=False, export_yup=True,
                              export_image_format='JPEG', export_jpeg_quality=85, use_active_scene=True)


# ------------------------------------------------------------------ Menschenartige
def humanoid_anims(rig, kind="melee"):
    """idle, walk, attack (rechter Arm schlägt von oben), dazu je nach kind:
    caster: cast (linker Arm reckt den Stab nach vorn), carrier: carry (Gehen mit Armen
    unten nach vorn, die einen Stamm unter den Armen halten)."""
    clear_tracks(rig)
    sides = ("L", "R")
    act(rig, "idle", {
        1: {"chest": [], "head": [], "upperarm.L": [], "upperarm.R": []},
        24: {"chest": [(X, -3)], "head": [(X, 3)], "upperarm.L": [(Y, -4)], "upperarm.R": [(Y, 4)]},
        48: {"chest": [], "head": [], "upperarm.L": [], "upperarm.R": []},
    }, 48)

    def gait(name, length, arms):
        keys = {}
        for i in range(9):
            f = 1 + round(i * length / 8)
            ph = i / 8 * math.tau
            s = math.sin(ph)
            k = {
                "thigh.L": [(X, -28 * s)], "thigh.R": [(X, 28 * s)],
                "shin.L": [(X, 35 * max(0.0, -math.cos(ph)))], "shin.R": [(X, 35 * max(0.0, math.cos(ph)))],
                "hips": {"rot": [(Z, 4 * s)], "loc": (0, 0, 0.03 * abs(math.cos(ph)))},
                "chest": [(Z, -6 * s)],
            }
            k.update(arms(s))
            keys[f] = k
        act(rig, name, keys, length)

    gait("walk", 32, lambda s: {"upperarm.L": [(X, 22 * s)], "upperarm.R": [(X, -22 * s)],
                                "forearm.L": [(X, -15)], "forearm.R": [(X, -15)]})
    if kind == "carrier":   # Stamm rechts unter dem Arm: rechter Arm klemmt ihn fest, linker schwingt
        gait("carry", 32, lambda s: {"upperarm.L": [(X, 22 * s)], "forearm.L": [(X, -15)],
                                     "upperarm.R": [(X, -10), (Y, -10)], "forearm.R": [(X, -50)]})
    # Angriff: rechter Arm holt hoch aus und schlägt nach vorn unten
    act(rig, "attack", {
        1: {"upperarm.R": [], "forearm.R": [], "chest": [], "hips": []},
        9: {"upperarm.R": [(X, -160)], "forearm.R": [(X, -30)], "chest": [(X, 6), (Z, 15)]},
        14: {"upperarm.R": [(X, -40)], "forearm.R": [(X, -10)], "chest": [(X, -18), (Z, -12)], "hips": [(X, -5)]},
        24: {"upperarm.R": [], "forearm.R": [], "chest": [], "hips": []},
    }, 24)
    if kind == "caster":   # Feuerstab (linke Hand) nach vorn recken und zustoßen
        act(rig, "cast", {
            1: {"upperarm.L": [], "forearm.L": [], "chest": []},
            10: {"upperarm.L": [(X, -95)], "forearm.L": [(X, -20)], "chest": [(Z, -12), (X, 4)]},
            16: {"upperarm.L": [(X, -100)], "forearm.L": [(X, -5)], "chest": [(Z, -14), (X, -6)]},
            30: {"upperarm.L": [], "forearm.L": [], "chest": []},
        }, 30)


def humanoid_spec(j):
    """j: Pixelpunkte: pelvis, chest, neck, top, sh/el/wr/tip je Seite, hip/knee/ankle je Seite."""
    s = [("hips", j["pelvis"], j["chest"], None),
         ("chest", j["chest"], j["neck"], "hips"),
         ("head", j["neck"], j["top"], "chest")]
    for sd in ("L", "R"):
        s += [("upperarm." + sd, j["sh" + sd], j["el" + sd], "chest"),
              ("forearm." + sd, j["el" + sd], j["wr" + sd], "upperarm." + sd),
              ("hand." + sd, j["wr" + sd], j["tip" + sd], "forearm." + sd),
              ("thigh." + sd, j["hip" + sd], j["knee" + sd], "hips"),
              ("shin." + sd, j["knee" + sd], j["ankle" + sd], "thigh." + sd),
              ("foot." + sd, j["ankle" + sd], (j["ankle" + sd][0], 595), "shin." + sd, -0.09)]
    return s


def build_humanoid(src, name, height, verts, joints, kind="melee", props=(), rot_z=0.0, power=2.0):
    ob = prep(src, name, height, verts, rot_z)
    bones = bones_from_px(ob, height, humanoid_spec(joints))
    rig = rig_tripo(ob, name, bones, humanoid_region(bones), power)
    if props:
        pin_props(ob, rig, [(b, (x0 * height, x1 * height), (z0 * height, z1 * height)) for b, (x0, x1), (z0, z1) in props])
    humanoid_anims(rig, kind)
    return rig, ob


# ------------------------------------------------------------------ Vierbeiner (Wolf, Ratte)
def side_px(u, v):
    """Seitenbild (Kamera bei +X, Bild rechts = +Y = hinten): Pixel -> (y, z)."""
    return ((u - 300) / PX, 0.5 - (v - 300) / PX)


def quad_bones(ob, s, spec):
    """spec: [(name, (u,v), (u,v), parent, side)] mit side '', 'L' oder 'R'.
    Seitliche Lage (x) der Beine: Mittel der Punkte dieser Seite nahe der Stelle."""
    co = co_of(ob)
    out = []
    for bn, a, b, parent, side in spec:
        pts = []
        for (u, v) in (a, b):
            y, z = side_px(u, v)
            y, z = y * s, z * s
            x = 0.0
            if side:
                m = (np.abs(co[:, 1] - y) < 0.06 * s) & (np.abs(co[:, 2] - z) < 0.06 * s) & ((co[:, 0] > 0) if side == "L" else (co[:, 0] < 0))
                x = float(co[m, 0].mean()) if m.sum() > 3 else (0.08 * s if side == "L" else -0.08 * s)
            pts.append((x, y, z))
        out.append((bn, pts[0], pts[1], parent))
    return out


def quad_region(bones, belly_z, neck_y, mid_x=0.0):
    """mid_x > 0: Beine nur außen (|x| > mid_x), Schwanz nur in der Mitte (Ratte: Schwanz liegt unterm Bauch)."""
    def region(co):
        x, y, z = co[:, 0], co[:, 1], co[:, 2]
        m = {}
        for bn, *_ in bones:
            mm = np.ones(len(co), bool)
            if bn.endswith(".L"):
                mm &= x > -0.01
            if bn.endswith(".R"):
                mm &= x < 0.01
            if bn.startswith(("fl_", "hl_")):
                mm &= z < belly_z
                if mid_x > 0:
                    mm &= np.abs(x) > mid_x
            if bn.startswith("tail") and mid_x > 0:
                mm &= np.abs(x) < max(mid_x, 0.05)
            if bn == "head":
                mm &= y < neck_y
            m[bn] = mm
        return m
    return region


def quad_anims(rig, amp=18, knee=25):
    clear_tracks(rig)
    has_tail = "tail" in rig.data.bones
    act(rig, "idle", {
        1: {"spine": [], "neck": [], "head": [], **({"tail": []} if has_tail else {})},
        24: {"spine": {"rot": [], "loc": (0, 0, 0.01)}, "neck": [(X, -4)], "head": [(Z, 8)], **({"tail": [(Z, 12)]} if has_tail else {})},
        48: {"spine": [], "neck": [], "head": [], **({"tail": []} if has_tail else {})},
    }, 48)
    keys = {}
    for i in range(9):
        f = 1 + round(i * 24 / 8)
        ph = i / 8 * math.tau
        k = {}
        for leg, off in (("fl_up.L", 0.0), ("hl_up.R", 0.05), ("fl_up.R", 0.5), ("hl_up.L", 0.55)):
            a = math.sin(ph + off * math.tau)
            k[leg] = [(X, -amp * a)]
            low = leg.replace("_up", "_low")
            lift = max(0.0, math.cos(ph + off * math.tau))
            k[low] = [(X, (knee if leg.startswith("fl") else -knee) * lift)]
        k["spine"] = {"rot": [(X, 3 * math.sin(2 * ph))], "loc": (0, 0, 0.03 * abs(math.sin(ph)))}
        k["neck"] = [(X, 5 * math.sin(2 * ph))]
        if has_tail:
            k["tail"] = [(Z, 15 * math.sin(ph))]
        keys[f] = k
    act(rig, "walk", keys, 24)
    act(rig, "attack", {   # duckt sich und schnappt nach vorn
        1: {"spine": {"rot": [], "loc": (0, 0, 0)}, "neck": [], "head": [], "fl_up.L": [], "fl_up.R": []},
        7: {"spine": {"rot": [(X, 6)], "loc": (0, 0.05, -0.05)}, "neck": [(X, 15)], "head": [(X, -10)], "fl_up.L": [(X, 10)], "fl_up.R": [(X, 10)]},
        12: {"spine": {"rot": [(X, -8)], "loc": (0, -0.18, 0.04)}, "neck": [(X, -20)], "head": [(X, 18)], "fl_up.L": [(X, -35)], "fl_up.R": [(X, -35)]},
        20: {"spine": {"rot": [], "loc": (0, 0, 0)}, "neck": [], "head": [], "fl_up.L": [], "fl_up.R": []},
    }, 20)


def build_quad(src, name, s, verts, spec, belly_px, neck_px, rot_z=0.0, mid_x=0.0):
    ob = prep(src, name, s, verts, rot_z, center_x=True)
    bones = quad_bones(ob, s, spec)
    belly_z = side_px(0, belly_px)[1] * s
    neck_y = side_px(neck_px, 0)[0] * s
    rig = rig_tripo(ob, name, bones, quad_region(bones, belly_z, neck_y, mid_x))
    quad_anims(rig)
    return rig, ob


def quad_spec(p):
    """p: Pixel im Seitenbild: rump, mid, withers, neck, head, snout, tail, tailtip, fl(3), hl(3)."""
    s = [("hips", p["rump"], p["mid"], None, ""),
         ("spine", p["mid"], p["withers"], "hips", ""),
         ("neck", p["withers"], p["neck"], "spine", ""),
         ("head", p["neck"], p["snout"], "neck", "")]
    if "tail" in p:
        s.append(("tail", p["tail"], p["tailtip"], "hips", ""))
    for sd in ("L", "R"):
        s += [("fl_up." + sd, p["fl"][0], p["fl"][1], "spine", sd), ("fl_low." + sd, p["fl"][1], p["fl"][2], "fl_up." + sd, sd),
              ("hl_up." + sd, p["hl"][0], p["hl"][1], "hips", sd), ("hl_low." + sd, p["hl"][1], p["hl"][2], "hl_up." + sd, sd)]
    return s


# ------------------------------------------------------------------ Spinne
SPIDER_LEGS = {   # Draufsicht-Pixel (rechte Seite = .R, Bild-links): Ansatz, Knie, Spitze
    "a": [(262, 318), (180, 365), (60, 545)],
    "b": [(278, 345), (238, 420), (280, 570)],
    "c": [(265, 288), (185, 272), (75, 272)],
    "d": [(272, 265), (195, 160), (215, 30)],
}


def top_px(u, v):
    """Draufsicht (Bild oben = +Y = hinten), Modell beim Rendern um 0,5 nach vorn verschoben."""
    return ((u - 300) / PX, (300 - v) / PX + 0.5)


def build_spider(src, name, s, verts):
    ob = prep(src, name, s, verts, center_x=True)
    co = co_of(ob)

    def P(u, v):
        x, y = top_px(u, v)
        x, y = x * s, y * s
        m = (np.abs(co[:, 0] - x) < 0.04 * s) & (np.abs(co[:, 1] - y) < 0.04 * s)
        z = float(co[m, 2].mean()) if m.sum() > 3 else 0.1 * s
        return (x, y, z)
    bones = [("body", P(300, 330), P(300, 280), None), ("abdomen", P(300, 280), P(300, 70), "body"),
             ("head", P(300, 330), P(300, 375), "body")]
    for leg, pts in SPIDER_LEGS.items():
        for sd, mirror in (("R", False), ("L", True)):
            q = [((600 - u) if mirror else u, v) for u, v in pts]
            bones += [("%s1.%s" % (leg, sd), P(*q[0]), P(*q[1]), "body"),
                      ("%s2.%s" % (leg, sd), P(*q[1]), P(*q[2]), "%s1.%s" % (leg, sd))]

    def region(c):
        x = c[:, 0]
        m = {}
        for bn, *_ in bones:
            mm = np.ones(len(c), bool)
            if bn.endswith(".L"):
                mm &= x > -0.02 * s
            if bn.endswith(".R"):
                mm &= x < 0.02 * s
            m[bn] = mm
        return m
    rig = rig_tripo(ob, name, bones, region)
    spider_anims(rig, s)
    return rig, ob


def spider_anims(rig, s):
    """Beine liegen im Modell flach: in jeder Haltung nach unten drücken (Grundstellung),
    Körper anheben. Laufen: abwechselnd vier Beine vor/zurück und hoch."""
    clear_tracks(rig)
    legs = [b.name for b in rig.data.bones if b.name[0] in "abcd" and b.name[1] == "1"]

    def down_axis(bn):
        b = rig.data.bones[bn]
        d = (b.tail_local - b.head_local)
        d.z = 0
        d.normalize()
        return (d.y, -d.x, 0.0)   # d x Z: Drehung um diese Achse, negativ = nach unten

    lift_z = 0.16 * s

    def pose(extra):
        k = {"body": {"rot": extra.get("body_rot", []), "loc": (0, extra.get("body_y", 0.0), lift_z + extra.get("body_z", 0.0))}}
        for bn in legs:
            ax = down_axis(bn)
            sw, up = extra.get(bn, (0.0, 0.0))
            k[bn] = [(ax, -28 + up), (Z, sw)]
            k[bn[0] + "2" + bn[2:]] = [(down_axis(bn), -38)]
        k["abdomen"] = extra.get("abdomen", [])
        return k
    act(rig, "idle", {1: pose({}), 24: pose({"body_z": -0.01 * s, "abdomen": [(X, 4)]}), 48: pose({})}, 48)
    group_a = {"a1.L", "b1.R", "c1.L", "d1.R"}
    keys = {}
    for i in range(9):
        f = 1 + round(i * 16 / 8)
        ph = i / 8 * math.tau
        e = {"body_z": 0.01 * s * abs(math.sin(ph))}
        for bn in legs:
            p = ph if bn in group_a else ph + math.pi
            side = 1 if bn.endswith(".L") else -1
            e[bn] = (14 * math.sin(p) * side, 16 * max(0.0, math.cos(p)))
        keys[f] = pose(e)
    act(rig, "walk", keys, 16)
    act(rig, "attack", {
        1: pose({}),
        7: pose({"body_y": 0.05 * s, "body_rot": [(X, -12)], "a1.L": (0, 50), "a1.R": (0, 50), "b1.L": (0, 30), "b1.R": (0, 30)}),
        12: pose({"body_y": -0.15 * s, "body_rot": [(X, 8)], "a1.L": (0, -5), "a1.R": (0, -5), "abdomen": [(X, -10)]}),
        20: pose({}),
    }, 20)
