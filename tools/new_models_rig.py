# Neue Modelle (Zwerg, Skelett, Burghändler, Schwarzmarkthändler, Schaf, Huhn) riggen, animieren, exportieren.
# Aufruf: blender --background --factory-startup --python tools/new_models_rig.py -- <key|all> [render-Ordner]
# Gelenke als Pixel im Front-/Seitenbild (600 px, Ortho 1,1, Bildmitte z = 0,5) des Rohmodells,
# das vorher auf Höhe 1,0 gebracht wird (Füße auf z = 0); bei "cx" wird die Körpermitte auf x = 0 geschoben.
import bpy, bmesh, math, sys
import numpy as np
from mathutils import Vector, Matrix

TOOLS = "C:/Users/marti/Documents/blockdevense/tools/"
exec(open(TOOLS + "tripo_rig.py", encoding="utf-8").read())

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]

HUMANS = {
    "dwarf": dict(src="Zwerg.glb", out="dwarf.glb", height=1.45, verts=6000, cx=352,
                  j=dict(top=(352, 30), neck=(352, 190), chest=(352, 245), pelvis=(352, 330),
                         shR=(268, 192), elR=(238, 265), wrR=(222, 335), tipR=(216, 362),
                         shL=(436, 192), elL=(458, 262), wrL=(480, 255), tipL=(486, 248),
                         hipR=(322, 345), kneeR=(300, 440), ankleR=(290, 525),
                         hipL=(385, 345), kneeL=(410, 440), ankleL=(430, 525)),
                  # Axt an die rechte Hand, Speer an die linke, Waffe auf dem Rücken an die Brust (Pixel-Kästen)
                  props=[("hand.R", (55, 212), (315, 505)), ("hand.L", (466, 500), (180, 570)),
                         ("chest", (430, 548), (38, 150))]),
    "skeleton": dict(src="Skelett.glb", out="skeleton.glb", height=1.78, verts=6000, cx=314, norm=True,
                     j=dict(top=(312, 28), neck=(312, 118), chest=(314, 190), pelvis=(316, 270),
                            shR=(252, 100), elR=(212, 180), wrR=(128, 252), tipR=(112, 262),
                            shL=(372, 100), elL=(398, 175), wrL=(430, 245), tipL=(440, 255),
                            hipR=(285, 292), kneeR=(205, 380), ankleR=(160, 540),
                            hipL=(350, 292), kneeL=(410, 410), ankleL=(478, 535)),
                     # Schwert in der rechten Hand, Schild am linken Unterarm
                     props=[("hand.R", (45, 160), (50, 305)), ("forearm.L", (360, 560), (128, 385))]),
    # Gegner-Boss Schwarzer Ritter: Körpermitte vor dem Gewichten auf x = 0, sonst landen beide Beine auf einer Seite
    "dark_knight": dict(src="dark knight 3d model.glb", out="dark_knight.glb", height=2.3, verts=7000, cx=400, norm=True,
                        j=dict(top=(395, 28), neck=(400, 140), chest=(400, 215), pelvis=(400, 310),
                               shR=(345, 190), elR=(275, 235), wrR=(225, 275), tipR=(205, 290),
                               shL=(460, 190), elL=(520, 215), wrL=(570, 255), tipL=(590, 270),
                               hipR=(370, 345), kneeR=(350, 440), ankleR=(330, 540),
                               hipL=(430, 345), kneeL=(450, 440), ankleL=(470, 540)),
                        props=[("hand.R", (0, 235), (230, 410))]),
    # Hexe (Gegner): langer Mantel, T-Pose, steht mittig
    "witch": dict(src="Hexe.glb", out="witch.glb", height=1.85, verts=7000, cx=300, norm=True,
                  j=dict(top=(300, 30), neck=(300, 152), chest=(300, 212), pelvis=(300, 295),
                         shR=(255, 170), elR=(195, 200), wrR=(140, 228), tipR=(122, 245),
                         shL=(345, 170), elL=(405, 200), wrL=(460, 228), tipL=(478, 245),
                         hipR=(280, 310), kneeR=(275, 420), ankleR=(262, 545),
                         hipL=(320, 310), kneeL=(325, 420), ankleL=(338, 545))),
}
# Figuren mit Arbeiter-Knochennamen (wrist.R usw.), damit Werkzeug, Waffe und Rüstung passen
WORKERS = {
    "warrior": dict(src="Mein_Krieger.glb", out="worker_warrior.glb", height=1.85, verts=7000, cx=300, norm=True, down=8,
                    j=dict(top=(300, 27), neck=(300, 110), chest=(300, 190), pelvis=(300, 320),
                           shR=(240, 150), elR=(185, 230), wrR=(160, 265), tipR=(150, 295),
                           shL=(360, 150), elL=(415, 230), wrL=(440, 265), tipL=(450, 295),
                           hipR=(275, 330), kneeR=(262, 440), ankleR=(255, 535),
                           hipL=(325, 330), kneeL=(338, 440), ankleL=(345, 535))),
    "player": dict(src="Spieler_Character.glb", out="player.glb", height=1.8, verts=7000, cx=300, norm=True, down=68,
                   j=dict(top=(300, 27), neck=(300, 105), chest=(300, 170), pelvis=(300, 300),
                          shR=(245, 135), elR=(165, 148), wrR=(80, 152), tipR=(30, 158),
                          shL=(355, 135), elL=(435, 148), wrL=(520, 152), tipL=(570, 158),
                          hipR=(272, 330), kneeR=(262, 440), ankleR=(250, 530),
                          hipL=(328, 330), kneeL=(338, 440), ankleL=(350, 530))),
}
RENAME = {"chest": "spine03", "upperarm.L": "upperarm01.L", "upperarm.R": "upperarm01.R", "forearm.L": "lowerarm01.L",
          "forearm.R": "lowerarm01.R", "hand.L": "wrist.L", "hand.R": "wrist.R", "thigh.L": "upperleg01.L",
          "thigh.R": "upperleg01.R", "shin.L": "lowerleg01.L", "shin.R": "lowerleg01.R"}
NPCS = {   # nur Hüfte, Brust, Kopf: Händler stehen oder sitzen an ihrem Stand
    "trader": dict(src="Händler_in_der_Burg_nach_Befreiung.glb", out="trader.glb", height=1.8, verts=7000, norm=True,
                   cx=298, pelvis=(298, 300), chest=(298, 200), neck=(296, 98), top=(296, 28)),
    "black_market": dict(src="Schwarzmarkthändler.glb", out="black_market.glb", height=1.5, verts=7000, norm=True,
                         cx=300, pelvis=(300, 370), chest=(300, 260), neck=(296, 150), top=(296, 30)),
    # alter Mann am Lagerfeuer: sitzt auf einem Baumstumpf (Stumpf bleibt an der Hüfte)
    "elder": dict(src="Alter_Mann_aktuell.glb", out="elder.glb", height=1.35, verts=8000, norm=True,
                  cx=298, pelvis=(298, 400), chest=(298, 255), neck=(298, 135), top=(298, 28)),
    "camp_boy": dict(src="Junge.glb", out="camp_boy.glb", height=1.0, verts=7000, norm=True,
                     cx=300, pelvis=(300, 430), chest=(300, 300), neck=(300, 185), top=(300, 28)),
}
ANIMALS = {
    # rot: das Rohmodell steht in der Draufsicht 37,6° schräg -> erst geradedrehen (sonst läuft es schief)
    "sheep": dict(src="schaf.glb", out="sheep.glb", s=1.05, verts=5000, rot=math.radians(-37.6),
                  spec=dict(rump=(540, 262), mid=(400, 258), withers=(240, 228), neck=(155, 172), snout=(45, 175),
                            fl=((282, 372), (278, 465), (270, 560)), hl=((520, 372), (515, 468), (505, 560))),
                  belly=392, neckpx=165),
    "chicken": dict(src="huhn.glb", out="chicken.glb", s=0.5, verts=12000, rot=-math.pi / 2),
}


def import_src(file, key, norm):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=MODEL_DIR + file)
    new = [o for o in bpy.data.objects if o not in before]
    mesh = [o for o in new if o.type == 'MESH'][0]
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = mesh
    mesh.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh.name = "in_" + key
    for o in new:
        if o != mesh:
            bpy.data.objects.remove(o, do_unlink=True)
    if norm:   # mittig stehende Modelle: Füße auf 0, Höhe 1
        co = co_of(mesh)
        z0, z1 = co[:, 2].min(), co[:, 2].max()
        mesh.data.transform(Matrix.Translation((0, 0, -z0)))
        mesh.data.transform(Matrix.Scale(1.0 / (z1 - z0), 4))
    return mesh


def shift_px(j, cx):
    """Pixel so verschieben, als stünde die Körpermitte cx bei 300."""
    return {k: (v[0] - (cx - 300), v[1]) for k, v in j.items()}


def center(ob_in, cx):
    ob_in.data.transform(Matrix.Translation((-(cx - 300) / PX, 0, 0)))


def build_human(key):
    c = HUMANS[key]
    clear(key)
    src = import_src(c["src"], key, c.get("norm", False))
    center(src, c["cx"])
    h = c["height"]
    j = shift_px(c["j"], c["cx"])
    ob = prep(src.name, key, h, c["verts"])
    bones = bones_from_px(ob, h, humanoid_spec(j))
    rig = rig_tripo(ob, key, bones, humanoid_region(bones), 2.0)
    boxes = []
    for bone, (u0, u1), (v0, v1) in c.get("props", []):
        x0, z1 = px(u0 - (c["cx"] - 300), v0)
        x1, z0 = px(u1 - (c["cx"] - 300), v1)
        boxes.append((bone, (x0 * h, x1 * h), (z0 * h, z1 * h)))
    pin_props(ob, rig, boxes)
    humanoid_anims(rig, "melee")
    return rig, ob


def build_worker(key):
    c = WORKERS[key]
    clear(key)
    src = import_src(c["src"], key, c.get("norm", False))
    center(src, c["cx"])
    h = c["height"]
    j = shift_px(c["j"], c["cx"])
    ob = prep(src.name, key, h, c["verts"])
    bones = bones_from_px(ob, h, humanoid_spec(j))
    rig = rig_tripo(ob, key, bones, humanoid_region(bones), 2.0)
    for old, new in RENAME.items():
        rig.data.bones[old].name = new
        if ob.vertex_groups.get(old):
            ob.vertex_groups[old].name = new
    worker_anims(rig, c.get("down", 0))
    return rig, ob


def worker_anims(rig, down):
    """Stehen und Gehen wie bei den Arbeitern; Arme um down Grad gesenkt."""
    clear_tracks(rig)
    base = {"upperarm01.L": [(Y, down)], "upperarm01.R": [(Y, -down)]} if down else {}

    def k(d):
        out = {b: list(v) for b, v in base.items()}
        for b, v in d.items():
            if isinstance(v, dict):
                out[b] = v
            else:
                out[b] = out.get(b, []) + list(v)
        return out
    act(rig, "idle", {
        1: k({"spine03": [], "head": []}),
        24: k({"spine03": [(X, -2)], "head": [(X, 2)], "upperarm01.L": [(Y, 3)], "upperarm01.R": [(Y, -3)]}),
        48: k({"spine03": [], "head": []}),
    }, 48)
    keys = {}
    for i in range(9):
        f = 1 + round(i * 32 / 8)
        ph = i / 8 * math.tau
        s = math.sin(ph)
        keys[f] = k({
            "upperleg01.L": [(X, -26 * s)], "upperleg01.R": [(X, 26 * s)],
            "lowerleg01.L": [(X, 32 * max(0.0, -math.cos(ph)))], "lowerleg01.R": [(X, 32 * max(0.0, math.cos(ph)))],
            "hips": {"rot": [(Z, 4 * s)], "loc": (0, 0, 0.03 * abs(math.cos(ph)))},
            "spine03": [(Z, -5 * s)],
            "upperarm01.L": [(X, 20 * s)], "upperarm01.R": [(X, -20 * s)],
            "lowerarm01.L": [(X, -12)], "lowerarm01.R": [(X, -12)],
        })
    act(rig, "walk", keys, 32)


def build_npc(key):
    c = NPCS[key]
    clear(key)
    src = import_src(c["src"], key, c.get("norm", False))
    center(src, c["cx"])
    h = c["height"]
    p = shift_px({k: c[k] for k in ("pelvis", "chest", "neck", "top")}, c["cx"])
    ob = prep(src.name, key, h, c["verts"])
    spec = [("hips", p["pelvis"], p["chest"], None), ("chest", p["chest"], p["neck"], "hips"), ("head", p["neck"], p["top"], "chest")]
    bones = bones_from_px(ob, h, spec)
    chest_z = bones[1][1][2]
    neck_z = bones[2][1][2]

    def region(co):
        z = co[:, 2]
        return {"hips": z < chest_z + 0.1 * h, "chest": (z > chest_z - 0.15 * h) & (z < neck_z + 0.05 * h), "head": z > neck_z - 0.03 * h}
    rig = rig_tripo(ob, key, bones, region, 2.0)
    clear_tracks(rig)
    # Atmen und ab und zu umsehen
    act(rig, "idle", {
        1: {"chest": [], "head": []},
        30: {"chest": [(X, -2)], "head": [(Z, 12), (X, 2)]},
        60: {"chest": [], "head": [(Z, 12)]},
        90: {"chest": [(X, -2)], "head": [(Z, -10)]},
        120: {"chest": [], "head": []},
    }, 120)
    return rig, ob


def build_sheep():
    c = ANIMALS["sheep"]
    clear("sheep")
    src = import_src(c["src"], "sheep", False)
    rig, ob = build_quad(src.name, "sheep", c["s"], c["verts"], quad_spec(c["spec"]), c["belly"], c["neckpx"], c["rot"])
    animal_extras(rig, 18, 25, "neck")
    return rig, ob


def animal_extras(rig, amp, knee, neck):
    """Rennen (schneller, weiter ausholend) und Grasen (Kopf runter, kauen)."""
    legs = [b.name for b in rig.data.bones if b.name.startswith(("fl_", "hl_"))]
    keys = {}
    for i in range(9):
        f = 1 + round(i * 14 / 8)
        ph = i / 8 * math.tau
        k = {}
        for leg in legs:
            if not leg.endswith(("_up.L", "_up.R")):
                continue
            off = {"fl_up.L": 0.0, "fl_up.R": 0.15, "hl_up.L": 0.5, "hl_up.R": 0.65}.get(leg, 0.0)
            if leg.startswith("hl_") and not any(l.startswith("fl_") for l in legs):   # Zweibeiner: abwechselnd
                off = 0.0 if leg.endswith("L") else 0.5
            a = math.sin(ph + off * math.tau)
            k[leg] = [(X, -amp * 1.7 * a)]
            lift = max(0.0, math.cos(ph + off * math.tau))
            k[leg.replace("_up", "_low")] = [(X, (knee if leg.startswith("fl") else -knee) * 1.4 * lift)]
        root = "spine" if "spine" in rig.data.bones else "hips"
        k[root] = {"rot": [(X, 4 * math.sin(2 * ph))], "loc": (0, 0, 0.05 * abs(math.sin(ph)))}
        keys[f] = k
    act(rig, "run", keys, 14)
    act(rig, "graze", {
        1: {neck: [(X, 50)], "head": [(X, 15)]},
        12: {neck: [(X, 55)], "head": [(X, 25)]},
        24: {neck: [(X, 50)], "head": [(X, 15)]},
        36: {neck: [(X, 55)], "head": [(X, 25)]},
        48: {neck: [(X, 50)], "head": [(X, 15)]},
    }, 48)


def build_chicken():
    c = ANIMALS["chicken"]
    clear("chicken")
    src = import_src(c["src"], "chicken", False)
    s = c["s"]
    ob = prep(src.name, "chicken", s, c["verts"], c["rot"], center_x=True)
    spec = [("hips", (440, 370), (240, 330), None, ""),
            ("neck", (240, 330), (115, 175), "hips", ""),
            ("head", (115, 175), (32, 185), "neck", ""),
            ("tail", (440, 370), (560, 245), "hips", "")]
    for sd in ("L", "R"):
        spec += [("hl_up." + sd, (285, 455), (278, 505), "hips", sd), ("hl_low." + sd, (278, 505), (262, 552), "hl_up." + sd, sd)]
    bones = quad_bones(ob, s, spec)
    belly_z = side_px(0, 470)[1] * s
    neck_y = side_px(150, 0)[0] * s
    rig = rig_tripo(ob, "chicken", bones, quad_region(bones, belly_z, neck_y), 2.0)
    clear_tracks(rig)
    act(rig, "idle", {   # Kopf ruckt, Schwanz wippt
        1: {"neck": [], "head": [], "tail": []},
        10: {"neck": [(X, -6)], "head": [(Z, 18)], "tail": [(X, 5)]},
        22: {"neck": [(X, -6)], "head": [(Z, 18)], "tail": []},
        30: {"neck": [], "head": [(Z, -15)], "tail": [(X, 4)]},
        44: {"neck": [], "head": [(Z, -15)], "tail": []},
        48: {"neck": [], "head": [], "tail": []},
    }, 48)
    keys = {}
    for i in range(9):
        f = 1 + round(i * 16 / 8)
        ph = i / 8 * math.tau
        sn = math.sin(ph)
        keys[f] = {"hl_up.L": [(X, -30 * sn)], "hl_up.R": [(X, 30 * sn)],
                   "hl_low.L": [(X, -35 * max(0.0, math.cos(ph)))], "hl_low.R": [(X, -35 * max(0.0, -math.cos(ph)))],
                   "hips": {"rot": [(Z, 6 * sn)], "loc": (0, 0, 0.012 * abs(math.cos(ph)))},
                   "neck": {"rot": [(X, 10 * math.sin(2 * ph))], "loc": (0, -0.02 * math.sin(2 * ph), 0)}}
    act(rig, "walk", keys, 16)
    animal_extras(rig, 22, 25, "neck")
    return rig, ob


def render_check(rig, key, folder, anims=("idle", "walk", "attack", "graze", "run")):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'FLAT'
    sc.display.shading.color_type = 'TEXTURE'
    sc.render.resolution_x = 400
    sc.render.resolution_y = 400
    cam = bpy.data.objects.get("chk_cam")
    if not cam:
        cd = bpy.data.cameras.new("chk_cam")
        cd.type = 'ORTHO'
        cam = bpy.data.objects.new("chk_cam", cd)
        sc.collection.objects.link(cam)
    sc.camera = cam
    for o in sc.objects:   # Rohmodell ausblenden, nur die fertige Figur zeigen
        if o.name == "in_" + key:
            o.hide_render = True
    body = bpy.data.objects[key + "_body"]
    hgt = max((body.matrix_world @ Vector(c)).z for c in body.bound_box)
    cam.data.ortho_scale = hgt * 1.3
    tr = rig.animation_data.nla_tracks
    names = [t.name for t in tr]
    for nm in anims:
        if nm not in names:
            continue
        for t in tr:
            t.mute = t.name != nm
        strip = tr[nm].strips[0]
        sc.frame_set(int(strip.frame_start + (strip.frame_end - strip.frame_start) * 0.35))
        for view, loc, rot in (("front", (rig.location.x, -6, hgt / 2), (math.pi / 2, 0, 0)),
                               ("side", (6, 0, hgt / 2), (math.pi / 2, 0, math.pi / 2))):
            cam.location = loc
            cam.rotation_euler = rot
            sc.render.filepath = "%s/chk_%s_%s_%s.png" % (folder, key, nm, view)
            bpy.ops.render.render(write_still=True)
    for t in tr:
        t.mute = False


BUILD = {"dwarf": lambda: build_human("dwarf"), "witch": lambda: build_human("witch"), "skeleton": lambda: build_human("skeleton"),
         "trader": lambda: build_npc("trader"), "black_market": lambda: build_npc("black_market"),
         "sheep": build_sheep, "chicken": build_chicken,
         "dark_knight": lambda: build_human("dark_knight"), "camp_boy": lambda: build_npc("camp_boy"), "elder": lambda: build_npc("elder"),
         "warrior": lambda: build_worker("warrior"), "player": lambda: build_worker("player")}
OUTS = {**{k: v["out"] for k, v in HUMANS.items()}, **{k: v["out"] for k, v in WORKERS.items()}, **{k: v["out"] for k, v in NPCS.items()}, **{k: v["out"] for k, v in ANIMALS.items()}}

bpy.ops.wm.read_factory_settings(use_empty=True)
keys = list(BUILD) if ARGS[0] == "all" else ARGS[0].split(",")
folder = ARGS[1] if len(ARGS) > 1 else None
for key in keys:
    HEAD_KEEP = 0 if key in ANIMALS else 100000   # Menschen: Gesicht wie im Originalmodell, nur der Rest wird vereinfacht
    HEAD_FRAC = 0.3 if key in ["elder", "camp_boy"] else 0.14   # sitzend: Gesicht liegt tiefer
    rig, ob = BUILD[key]()
    if folder:
        render_check(rig, key, folder)
    if "--noexport" not in ARGS:
        export_tripo(key, OUTS[key])
    for o in list(bpy.context.scene.objects):   # nächste Figur allein in der Szene
        if o.name.startswith(key + "_") or o.name == "in_" + key:
            o.hide_render = True
            o.hide_viewport = True
print("NEW_RIG DONE", keys)
