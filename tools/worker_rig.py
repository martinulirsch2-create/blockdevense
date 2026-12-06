# Arbeiter-Figuren (Tripo, ohne Skelett) riggen und als GLB exportieren.
# Aufruf: blender --background --factory-startup --python tools/worker_rig.py -- <key|all> [render-Ordner]
# Knochen heißen wie beim alten Arbeiter (boy.glb), damit Arbeitsbewegung, Werkzeug und Rüstung passen.
import bpy, math, sys
import numpy as np
from mathutils import Vector, Matrix

TOOLS = "C:/Users/marti/Documents/blockdevense/tools/"
exec(open(TOOLS + "tripo_rig.py", encoding="utf-8").read())

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
SRC = {"lumber": "Holzfäller.glb", "stone": "Steinhauer.glb", "chef": "chef character 3d model.glb",
       "fisher": "fisherman character 3d model.glb", "knight": "dark knight 3d model.glb"}
OUT = {"lumber": "worker_lumber.glb", "stone": "worker_stone.glb", "chef": "worker_chef.glb",
       "fisher": "worker_fisher.glb", "knight": "worker_knight.glb"}
RAW_H = {"knight": 0.865}   # Rohhöhe, wenn das Modell nicht 1,0 hoch ist (Schwert macht es breit)
HEIGHT = {"lumber": 1.72, "stone": 1.72, "chef": 1.72, "fisher": 1.7, "knight": 1.85}   # fertige Größe in m

J = {   # Gelenke als Pixel im Frontbild (600 px, .L = Bild rechts)
    "lumber": dict(top=(300, 28), neck=(300, 112), chest=(300, 190), pelvis=(300, 320),
                   shR=(228, 148), elR=(185, 222), wrR=(160, 282), tipR=(150, 322),
                   shL=(372, 148), elL=(415, 222), wrL=(440, 282), tipL=(450, 322),
                   hipR=(268, 342), kneeR=(260, 455), ankleR=(250, 540), hipL=(332, 342), kneeL=(345, 455), ankleL=(355, 540)),
    "stone": dict(top=(298, 28), neck=(298, 110), chest=(298, 190), pelvis=(298, 320),
                  shR=(226, 145), elR=(182, 225), wrR=(156, 285), tipR=(148, 325),
                  shL=(372, 145), elL=(418, 225), wrL=(442, 285), tipL=(450, 325),
                  hipR=(266, 342), kneeR=(260, 440), ankleR=(245, 535), hipL=(332, 342), kneeL=(340, 440), ankleL=(355, 535)),
    "chef": dict(top=(298, 30), neck=(300, 122), chest=(300, 200), pelvis=(300, 322),
                 shR=(230, 150), elR=(186, 225), wrR=(160, 287), tipR=(152, 330),
                 shL=(370, 150), elL=(414, 225), wrL=(440, 287), tipL=(450, 330),
                 hipR=(266, 345), kneeR=(256, 450), ankleR=(250, 535), hipL=(334, 345), kneeL=(344, 450), ankleL=(350, 535)),
    "fisher": dict(top=(255, 30), neck=(258, 112), chest=(258, 190), pelvis=(258, 322),
                   shR=(196, 150), elR=(142, 210), wrR=(112, 270), tipR=(102, 310),
                   shL=(320, 150), elL=(374, 210), wrL=(404, 270), tipL=(410, 310),
                   hipR=(230, 352), kneeR=(220, 450), ankleR=(210, 540), hipL=(290, 352), kneeL=(300, 450), ankleL=(305, 540)),
    "knight": dict(top=(385, 132), neck=(385, 200), chest=(385, 255), pelvis=(385, 352),
                   shR=(340, 236), elR=(282, 280), wrR=(234, 316), tipR=(216, 334),
                   shL=(440, 240), elL=(500, 280), wrL=(544, 305), tipL=(564, 320),
                   hipR=(356, 382), kneeR=(342, 462), ankleR=(328, 545), hipL=(418, 382), kneeL=(430, 462), ankleL=(448, 545)),
}
RENAME = {"chest": "spine03", "upperarm.L": "upperarm01.L", "upperarm.R": "upperarm01.R", "forearm.L": "lowerarm01.L",
          "forearm.R": "lowerarm01.R", "hand.L": "wrist.L", "hand.R": "wrist.R", "thigh.L": "upperleg01.L",
          "thigh.R": "upperleg01.R", "shin.L": "lowerleg01.L", "shin.R": "lowerleg01.R"}
ARM_DOWN = {"knight": 30, "fisher": 12}   # Arme in jeder Haltung so viel tiefer (Grad), wenn sie zu weit abstehen
CENTER_X = {"fisher": 258, "knight": 385}   # Körpermitte im Bild (Rute/Schwert machen das Bild breiter)


def import_src(key):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=MODEL_DIR + SRC[key])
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
    return mesh


def fisher_rod(bm):
    """Rute und Schnur vom Rücken entfernen (das Spiel gibt ihm eine eigene Rute in die Hand)."""
    bm.verts.ensure_lookup_table()
    co = np.array([v.co[:] for v in bm.verts])
    a, b = np.array(px(85, 525)), np.array(px(515, 50))      # (x, z) unten, oben
    s0, s1 = np.array(px(515, 50)), np.array(px(390, 225))   # Schnur
    xz = co[:, [0, 2]]

    def dist(p, q):
        ab = q - p
        t = np.clip(((xz - p) @ ab) / (ab @ ab), 0, 1)
        return np.linalg.norm(xz - (p + t[:, None] * ab), axis=1)
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    rod = ((dist(a, b) < 0.04) & (y > 0.03)) | ((dist(s0, s1) < 0.02) & (y > -0.02))
    rod |= (x > 0.12) & (z > 0.62) & (y > -0.01)   # oberes Ende über der linken Schulter (nur Rute und Schnur)
    rod |= (x < -0.2) & (z < 0.36)      # unteres Ende neben dem rechten Bein
    bmesh.ops.delete(bm, geom=[bm.verts[int(i)] for i in np.nonzero(rod)[0]], context='VERTS')


ROD_LINE = None


def build(key):
    clear(key)
    src = import_src(key)
    raw = RAW_H.get(key, 1.0)
    h = HEIGHT[key] / raw
    j = dict(J[key])
    keep = fisher_rod if key == "fisher" else None
    ob = prep(src.name, key, h, 6000, 0.0, keep)
    bones = bones_from_px(ob, h, humanoid_spec(j))
    rig = rig_tripo(ob, key, bones, humanoid_region(bones), 2.0)
    if key == "knight":   # Schwert starr an die rechte Hand
        pin_props(ob, rig, [("hand.R", (-0.56 * h, -0.128 * h), (0.24 * h, 0.545 * h))])
    for old, new in RENAME.items():
        rig.data.bones[old].name = new
        if ob.vertex_groups.get(old):
            ob.vertex_groups[old].name = new
    anims(rig, ARM_DOWN.get(key, 0))
    cx = CENTER_X.get(key)
    if cx:   # Körpermitte auf x = 0
        rig.location.x = -(cx - 300) / PX * h
    return rig, ob


def anims(rig, down):
    clear_tracks(rig)
    # Arme etwas senken (um die Vorwärtsachse): rechts/links gegengleich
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


def render_check(rig, ob, key, folder):
    """Vorder- und Seitenbild in der Laufhaltung (Bild 9) zum Prüfen."""
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'FLAT'
    sc.display.shading.color_type = 'TEXTURE'
    sc.render.resolution_x = 500
    sc.render.resolution_y = 500
    cam = bpy.data.objects.get("chk_cam")
    if not cam:
        cd = bpy.data.cameras.new("chk_cam")
        cd.type = 'ORTHO'
        cd.ortho_scale = 2.3
        cam = bpy.data.objects.new("chk_cam", cd)
        sc.collection.objects.link(cam)
    sc.camera = cam
    for nm, act_name, frame in (("idle", "idle", 1), ("walk", "walk", 9)):
        a = bpy.data.actions.get(act_name + "_" + key) or next((x for x in bpy.data.actions if x.name.startswith(act_name)), None)
        rig.animation_data_create()
        tr = rig.animation_data.nla_tracks
        for t in tr:
            t.mute = t.name != act_name
        sc.frame_set(frame)
        for view, loc, rot in (("front", (0, -6, 0.95), (math.pi / 2, 0, 0)), ("side", (6, 0, 0.95), (math.pi / 2, 0, math.pi / 2))):
            cam.location = loc
            cam.rotation_euler = rot
            sc.render.filepath = "%s/chk_%s_%s_%s.png" % (folder, key, nm, view)
            bpy.ops.render.render(write_still=True)
    for t in rig.animation_data.nla_tracks:
        t.mute = False


bpy.ops.wm.read_factory_settings(use_empty=True)
keys = list(SRC) if ARGS[0] == "all" else [ARGS[0]]
folder = ARGS[1] if len(ARGS) > 1 else None
for key in keys:
    rig, ob = build(key)
    if folder:
        render_check(rig, ob, key, folder)
    export_tripo(key, OUT[key])
    for o in list(bpy.context.scene.objects):   # nächste Figur allein in der Szene
        if o.name.startswith(key + "_") or o.name == "in_" + key:
            o.hide_render = True
            o.hide_viewport = True
print("WORKER_RIG DONE", keys)
