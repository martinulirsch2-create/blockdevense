# Neue Modelle vom 12.12. fürs Spiel aufbereiten (Quellen: Gemüse.glb, Karavane.glb, Pyramide.glb in assets/models).
# Aufruf: blender --background --factory-startup --python tools/dec12_models.py -- <veg|caravan|pyramid|all>
# veg:     drei Pflanzen (veg_wheat/veg_carrot/veg_potato.glb), Ursprung = Bodenhöhe der Pflanze.
# caravan: caravan_rig.glb – Wagen starr, vier Räder als eigene Knoten "Wheel0..3" (drehen um X in Godot),
#          zwei Pferde mit Skelett und Animationen "walk"/"idle". Vorne = Godot +Z, Boden = 0, Länge ~7.4 m.
# pyramid: pyramid_game.glb – Pyramide ~46 m breit, Tür (Godot +Z-Seite) offen, dazu "Col" (grobe Kollision).
import bpy, bmesh, math, sys, os
import numpy as np
from mathutils import Vector, Matrix, Quaternion

# Hilfsfunktionen (load, islands, co_of, split, decimate, shrink_textures) aus props_rig.py – nur der Kopf,
# denn props_rig.py baut beim Import sofort los
_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "props_rig.py"), encoding="utf-8").read()
exec(_src[:_src.index("def place(")])

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export(objs, file, anims=False):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    kw = dict(filepath=MODEL_DIR + file, export_format='GLB', use_selection=True, export_apply=False, export_yup=True,
              export_image_format='JPEG', export_jpeg_quality=85)
    if anims:
        kw["export_animation_mode"] = 'NLA_TRACKS'
    else:
        kw["export_animations"] = False
    bpy.ops.export_scene.gltf(**kw)
    print("EXPORTED", file)


# ------------------------------------------------------------------ Gemüse
def build_veg():
    reset()
    ob = load("Gemüse.glb")
    ground = {"wheat": 0.17, "carrot": 0.45, "potato": 0.3}   # Anteil der Höhe von unten: dort ist der Boden
    parts = {}
    for k in ["wheat", "carrot"]:   # nach jedem Abtrennen neu zählen (Indizes verschieben sich)
        co = co_of(ob)
        ids = [ii for ii in islands(ob.data) if (co[ii, 0].mean() < -0.3 if k == "wheat" else co[ii, 0].mean() <= 0.3)]
        parts[k] = split(ob, np.concatenate(ids), "veg_" + k)
    ob.name = "veg_potato"
    parts["potato"] = ob
    for k, p in parts.items():
        c = co_of(p)
        mn, mx = c.min(0), c.max(0)
        gz = mn[2] + (mx[2] - mn[2]) * ground[k]
        p.data.transform(Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -gz)))
        p.data.transform(Matrix.Scale(1.0 / (mx[2] - gz), 4))   # über dem Boden genau 1 hoch (Godot skaliert)
        decimate(p, 7000)
        shrink_textures([p], 1024)
        export([p], "veg_%s.glb" % k)


# ------------------------------------------------------------------ Karawane
def _local_q(rig, bone, axis_angles):
    q = Quaternion()
    for ax, deg in axis_angles:
        q = Quaternion(Vector(ax).normalized(), math.radians(deg)) @ q
    R = rig.data.bones[bone].matrix_local.to_quaternion()
    return R.inverted() @ q @ R


def action(rig, name, keys, length):
    rig.animation_data_create()
    act = bpy.data.actions.new(name)
    rig.animation_data.action = act
    bones = [b.name for b in rig.data.bones]
    for frame in sorted(keys):
        for bn in bones:
            pb = rig.pose.bones[bn]
            pb.rotation_mode = 'QUATERNION'
            spec = keys[frame].get(bn, [])
            rot = spec.get("rot", []) if isinstance(spec, dict) else spec
            loc = spec.get("loc", (0, 0, 0)) if isinstance(spec, dict) else (0, 0, 0)
            pb.rotation_quaternion = _local_q(rig, bn, rot)
            R = rig.data.bones[bn].matrix_local.to_3x3()
            pb.location = R.inverted() @ Vector(loc)
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            pb.keyframe_insert("location", frame=frame)
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = (0, 0, 0)
    tr = rig.animation_data.nla_tracks.new()
    tr.name = name
    st = tr.strips.new(name, 1, act)
    if hasattr(st, "action_slot") and len(act.slots):
        st.action_slot = act.slots[0]
    st.frame_end = length
    rig.animation_data.action = None


CAR_SCALE = 3.9


def build_caravan():
    reset()
    ob = load("Karavane.glb")
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    # Quellkoordinaten: Pferde bei -X, Räder bei y = ±0.21. Ziel: Pferde nach -Y (= Godot +Z), Boden 0, Maßstab.
    M = Matrix.Scale(CAR_SCALE, 4) @ Matrix.Rotation(math.pi / 2, 4, 'Z') @ Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -mn[2]))
    isl = islands(ob.data)
    # Räder: Inseln dicht an der Radebene, unterhalb des Wagenkastens
    wheels = []
    for wx in [0.22, 0.75]:
        for ys in [-0.21, 0.21]:
            cand = [ii for ii in isl if np.all(np.abs(co[ii, 1] - ys) < 0.06) and np.all(np.abs(co[ii, 0] - wx) < 0.22) and co[ii, 2].max() < -0.05]
            if not cand:
                continue
            allv = np.concatenate(cand)
            zmin = co[allv, 2].min()
            xs = co[allv, 0]
            r = (xs.max() - xs.min()) / 2
            cx = (xs.max() + xs.min()) / 2
            cz = zmin + r
            keep = [ii for ii in cand if np.all(np.hypot(co[ii, 0] - cx, co[ii, 2] - cz) < r * 1.08)]
            if keep:
                wheels.append((np.concatenate(keep), Vector((cx, ys, cz)), r))
    print("WHEELS", [(round(w[1].x, 3), round(w[1].y, 3), round(w[1].z, 3), round(w[2], 3), len(w[0])) for w in wheels])
    taken = np.zeros(len(co), bool)
    for w in wheels:
        taken[w[0]] = True
    horse_mask = (co[:, 0] < -0.33) & ~taken
    # Gewichte der Pferde in Quellkoordinaten vorbereiten
    hco = co[horse_mask]
    yc = {0: hco[hco[:, 1] < 0][:, 1].mean(), 1: hco[hco[:, 1] > 0][:, 1].mean()}
    LEG_TOP, FRONT_SPLIT = -0.2, -0.56
    legx = {}
    for h in (0, 1):
        sel = hco[(np.sign(hco[:, 1]) == (1 if h else -1)) & (hco[:, 2] < -0.3)]
        legx[(h, "f")] = sel[sel[:, 0] < FRONT_SPLIT][:, 0].mean()
        legx[(h, "b")] = sel[sel[:, 0] >= FRONT_SPLIT][:, 0].mean()
    print("HORSES yc", yc, "legx", legx)
    horse = split(ob, np.where(horse_mask)[0], "Horses")
    wobs = []
    # Indizes verschieben sich nach dem Abtrennen: Räder über Lage neu finden
    co2 = co_of(ob)
    isl2 = islands(ob.data)
    for k, (_, c, r) in enumerate(wheels):
        ids = [ii for ii in isl2 if np.all(np.abs(co2[ii, 1] - c.y) < 0.06) and np.all(np.hypot(co2[ii, 0] - c.x, co2[ii, 2] - c.z) < r * 1.08)]
        if not ids:
            continue
        w = split(ob, np.concatenate(ids), "WheelMesh%d" % k)
        co2 = co_of(ob)
        isl2 = islands(ob.data)
        wobs.append((w, c))
    ob.name = "Cart"
    # Pferde: Knochen und Gewichte (vor dem Umformen, in Quellkoordinaten)
    hc = co_of(horse)
    vg = {}

    def group(name):
        if name not in vg:
            vg[name] = horse.vertex_groups.new(name=name)
        return vg[name]
    bones = {}
    for h in (0, 1):
        s = "R" if h else "L"
        y0 = yc[h]
        bones["body." + s] = ((-0.58, y0, -0.12), (-0.58, y0, 0.0))
        bones["head." + s] = ((-0.78, y0, -0.04), (-0.92, y0, 0.06))
        for fb in ("f", "b"):
            for side, dy in (("in", 1), ("out", -1)):
                pass
    # Beine: je Pferd vorn/hinten, links/rechts vom Pferdemittelpunkt
    for h in (0, 1):
        s = "R" if h else "L"
        for fb in ("f", "b"):
            for lr in ("l", "r"):
                bx = legx[(h, fb)]
                by = yc[h] + (-0.04 if lr == "l" else 0.04)
                bones["%s%s.%s" % (fb, lr, s)] = ((bx, by, LEG_TOP), (bx, by, -0.43))
    for i, v in enumerate(hc):
        h = 1 if v[1] > 0 else 0
        s = "R" if h else "L"
        w_leg = min(1.0, max(0.0, (LEG_TOP - v[2]) / 0.06))
        w_head = min(1.0, max(0.0, (-0.8 - v[0]) / 0.05)) if v[2] > -0.15 else 0.0
        fb = "f" if v[0] < FRONT_SPLIT else "b"
        lr = "l" if v[1] < yc[h] else "r"
        rest = 1.0 - w_leg - w_head
        if w_leg > 0:
            group("%s%s.%s" % (fb, lr, s)).add([i], w_leg, 'REPLACE')
        if w_head > 0:
            group("head." + s).add([i], w_head, 'REPLACE')
        if rest > 0:
            group("body." + s).add([i], rest, 'REPLACE')
    # alles in Spielkoordinaten bringen
    for o in [ob, horse] + [w for w, _ in wobs]:
        o.data.transform(M)
    arm = bpy.data.armatures.new("HorseRig")
    rig = bpy.data.objects.new("HorseRig", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    for name, (a, b) in bones.items():
        eb = arm.edit_bones.new(name)
        eb.head = M @ Vector(a)
        eb.tail = M @ Vector(b)
    for name in list(bones):
        if not name.startswith("body"):
            arm.edit_bones[name].parent = arm.edit_bones["body." + name.split(".")[1]]
    bpy.ops.object.mode_set(mode='OBJECT')
    horse.parent = rig
    mod = horse.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    # Laufen: diagonale Beinpaare, Rumpf wippt, Kopf nickt. Seitliche Achse ist jetzt X.
    keys = {}
    L = 24
    for i in range(9):
        f = 1 + round(i * L / 8)
        ph = i / 8
        k = {}
        for h in ("L", "R"):
            for leg, off in (("fl", 0.0), ("br", 0.0), ("fr", 0.5), ("bl", 0.5)):
                k["%s.%s" % (leg, h)] = [(X, 24 * math.sin((ph + off) * math.tau))]
            k["body." + h] = {"rot": [(X, 1.5 * math.sin(ph * math.tau * 2))], "loc": (0, 0, 0.04 * abs(math.sin(ph * math.tau)))}
            k["head." + h] = [(X, 5 * math.sin(ph * math.tau * 2 + 1.0))]
        keys[f] = k
    action(rig, "walk", keys, L)
    action(rig, "idle", {1: {}, 30: {"head.L": [(X, -8)], "head.R": [(X, 4)]}, 60: {"head.L": [(X, 3)], "head.R": [(X, -7)]}, 90: {}}, 90)
    # Räder: Knoten in der Nabe, Netz darunter
    nodes = [ob, rig, horse]
    for k, (w, c) in enumerate(wobs):
        hub = M @ c
        e = bpy.data.objects.new("Wheel%d" % k, None)
        bpy.context.scene.collection.objects.link(e)
        e.location = hub
        w.data.transform(Matrix.Translation(-hub))
        w.parent = e
        nodes += [e, w]
    decimate(ob, 30000)
    decimate(horse, 14000)
    for w, _ in wobs:
        decimate(w, 2500)
    shrink_textures([ob], 2048)
    export(nodes, "caravan_rig.glb", anims=True)


# ------------------------------------------------------------------ Pyramide
PYR_SCALE = 24.0


def build_pyramid():
    reset()
    ob = load("Pyramide.glb")
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    # Tür auf der -Y-Seite (Godot +Z), Mitte x = 0: der Gang unten (siehe rooms) schneidet sie unten auf
    dy = mn[1]
    M = Matrix.Scale(PYR_SCALE, 4) @ Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -mn[2]))
    ob.data.transform(M)
    print("PYR size", (mx - mn) * PYR_SCALE, "door_front_y", (dy - (mn[1] + mx[1]) / 2) * PYR_SCALE)
    # Innenräume (wie world.gd _pyramid_model, in Feldern; vorn = -Y): Flächen darin löschen, sonst verdecken sie die Räume
    # Gang (bis in die Halle hinein), Halle, Seitenkammern (bis in die Halle hinein): Flächen, die auch nur mit
    # einer Ecke hineinragen, löschen – sonst hängen Fetzen in den Durchgängen
    rooms = [((-1.5, 1.5), (6.0, 24.0), 2.0), ((-6.5, 6.5), (-6.5, 6.5), 6.0), ((6.0, 12.5), (-2.5, 2.5), 3.0), ((-12.5, -6.0), (-2.5, 2.5), 3.0)]

    def carve(o):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        inside = [f for f in bm.faces if any(any(u0 - 0.3 < v.co.x < u1 + 0.3 and v0 - 0.3 < -v.co.y < v1 + 0.3 and v.co.z < hy + 0.3
                                                 for (u0, u1), (v0, v1), hy in rooms) for v in f.verts)]
        bmesh.ops.delete(bm, geom=inside, context="FACES")
        bm.to_mesh(o.data)
        bm.free()
        return len(inside)
    print("INSIDE faces", carve(ob))
    ob.name = "Pyramid"
    col = ob.copy()
    col.data = ob.data.copy()
    col.name = "Col"
    bpy.context.scene.collection.objects.link(col)
    decimate(ob, 45000)
    decimate(col, 6000)
    print("COL re-carve", carve(col))   # Vereinfachen kann Löcher wieder überspannen
    col.data.materials.clear()
    shrink_textures([ob], 2048)
    export([ob, col], "pyramid_game.glb")


# ------------------------------------------------------------------ Brücke
def build_bridge():
    """bridge_model.glb: Länge entlang +Z (Godot), Mitte = 0, y = 0 an den Rampenenden; Maße wie im Quellmodell
    (Länge 1.9, Breite 0.6) – world.gd skaliert Länge und Breite selbst."""
    reset()
    ob = load("Brücke_Neu.glb")
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    ends = co[np.abs(co[:, 0]) > mx[0] - 0.03]
    deck = co[(np.abs(co[:, 0]) < 0.3) & (np.abs(co[:, 1]) < 0.12)]
    z0 = ends[:, 2].max()
    print("BRIDGE len", mx[0] - mn[0], "width", mx[1] - mn[1], "ramp_end_z", z0, "deck_z", deck[:, 2].max(), "bottom", mn[2])
    ob.data.transform(Matrix.Rotation(-math.pi / 2, 4, 'Z') @ Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -z0)))
    ob.name = "Bridge"
    decimate(ob, 14000)
    shrink_textures([ob], 1024)
    export([ob], "bridge_model.glb")


if __name__ == "__main__":
    what = ARGS[0] if ARGS else "all"
    if what in ("veg", "all"):
        build_veg()
    if what in ("caravan", "all"):
        build_caravan()
    if what in ("pyramid", "all"):
        build_pyramid()
    if what in ("bridge", "all"):
        build_bridge()
