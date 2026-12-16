# Arbeiter-Figuren (Tripo, ohne Skelett) riggen und als GLB exportieren.
# Aufruf: blender --background --factory-startup --python tools/worker_rig.py -- <key|all> [render-Ordner]
# Knochen heißen wie beim alten Arbeiter (boy.glb), damit Arbeitsbewegung, Werkzeug und Rüstung passen.
import bpy, math, sys
import numpy as np
from mathutils import Vector, Matrix

TOOLS = "C:/Users/marti/Documents/blockdevense/tools/"
exec(open(TOOLS + "tripo_rig.py", encoding="utf-8").read())
HEAD_KEEP = 100000   # Gesichter wie im Originalmodell (Kopf wird nicht vereinfacht)

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
SRC = {"lumber": "Holzfäller.glb", "stone": "Steinhauer.glb", "chef": "chef character 3d model.glb",
       "fisher": "fisherman character 3d model.glb", "knight": "dark knight 3d model.glb",
       "farmer": "Bauer.glb", "angler": "Angler.glb", "idle": "Arbeitsloser.glb", "mason": "Steinmetz.glb", "sawyer": "Sägewerkarbeiter.glb",
       "fletcher": "Pfeilmacher.glb", "archer": "Bogenschütze.glb", "hunter": "Jäger.glb", "coal": "Köhler.glb"}
OUT = {"lumber": "worker_lumber.glb", "stone": "worker_stone.glb", "chef": "worker_chef.glb",
       "fisher": "worker_fisher.glb", "knight": "worker_knight.glb",
       "farmer": "worker_farmer.glb", "angler": "worker_angler.glb", "idle": "worker_idle.glb", "mason": "worker_mason.glb", "sawyer": "worker_sawyer.glb",
       "fletcher": "worker_fletcher.glb", "archer": "worker_archer.glb", "hunter": "worker_hunter.glb", "coal": "worker_coal.glb"}
NORM = {"farmer", "angler", "idle", "mason", "sawyer", "fletcher", "archer", "hunter", "coal"}   # Rohmodell erst auf 1,0 Höhe bringen (diese sind 1,9 hoch)
REST_DOWN = {"farmer": 60, "angler": 60, "idle": 60, "mason": 60, "sawyer": 15, "fletcher": 60, "archer": 60, "hunter": 28, "coal": 28}   # T-Haltung: Arme in der Ruhehaltung so weit senken
RAW_H = {"knight": 0.865, "angler": 0.905}   # Rohhöhe, wenn das Modell nicht 1,0 hoch ist (Schwert macht es breit)
HEIGHT = {"lumber": 1.72, "stone": 1.72, "chef": 1.72, "fisher": 1.7, "knight": 1.85,
          "farmer": 1.72, "angler": 1.7, "idle": 1.7, "mason": 1.74, "sawyer": 1.72, "fletcher": 1.72, "archer": 1.76, "hunter": 1.76, "coal": 1.72}   # fertige Größe in m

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
    "farmer": dict(top=(300, 28), neck=(300, 100), chest=(300, 175), pelvis=(300, 320),
                   shR=(245, 128), elR=(170, 133), wrR=(105, 138), tipR=(78, 140),
                   shL=(355, 128), elL=(430, 133), wrL=(495, 138), tipL=(522, 140),
                   hipR=(273, 345), kneeR=(262, 455), ankleR=(252, 545), hipL=(327, 345), kneeL=(338, 455), ankleL=(350, 545)),
    "angler": dict(top=(300, 80), neck=(300, 150), chest=(300, 205), pelvis=(300, 340),
                   shR=(240, 180), elR=(170, 185), wrR=(110, 188), tipR=(85, 190),
                   shL=(360, 180), elL=(430, 185), wrL=(490, 188), tipL=(515, 190),
                   hipR=(270, 370), kneeR=(262, 470), ankleR=(255, 550), hipL=(330, 370), kneeL=(340, 470), ankleL=(345, 550)),
    "idle": dict(top=(300, 30), neck=(300, 105), chest=(300, 170), pelvis=(300, 320),
                 shR=(245, 125), elR=(175, 135), wrR=(110, 143), tipR=(75, 147),
                 shL=(355, 125), elL=(425, 135), wrL=(490, 143), tipL=(525, 147),
                 hipR=(272, 345), kneeR=(262, 455), ankleR=(255, 545), hipL=(328, 345), kneeL=(338, 455), ankleL=(350, 545)),
    "mason": dict(top=(300, 28), neck=(300, 100), chest=(300, 165), pelvis=(300, 320),
                  shR=(245, 122), elR=(170, 130), wrR=(110, 137), tipR=(78, 142),
                  shL=(355, 122), elL=(430, 130), wrL=(490, 137), tipL=(522, 142),
                  hipR=(272, 345), kneeR=(262, 455), ankleR=(255, 545), hipL=(328, 345), kneeL=(338, 455), ankleL=(350, 545)),
    "fletcher": dict(top=(300, 33), neck=(300, 105), chest=(300, 170), pelvis=(300, 330),
                     shR=(240, 135), elR=(165, 142), wrR=(100, 148), tipR=(68, 150),
                     shL=(360, 135), elL=(435, 142), wrL=(500, 148), tipL=(532, 150),
                     hipR=(272, 355), kneeR=(262, 460), ankleR=(255, 548), hipL=(328, 355), kneeL=(338, 460), ankleL=(350, 548)),
    "archer": dict(top=(300, 35), neck=(300, 110), chest=(300, 180), pelvis=(300, 335),
                   shR=(245, 135), elR=(170, 142), wrR=(100, 148), tipR=(70, 150),
                   shL=(355, 135), elL=(430, 142), wrL=(500, 148), tipL=(530, 150),
                   hipR=(272, 355), kneeR=(262, 460), ankleR=(255, 548), hipL=(328, 355), kneeL=(338, 460), ankleL=(345, 548)),
    "sawyer": dict(top=(300, 30), neck=(300, 110), chest=(300, 180), pelvis=(300, 320),
                   shR=(240, 140), elR=(190, 205), wrR=(140, 250), tipR=(115, 285),
                   shL=(360, 140), elL=(410, 205), wrL=(460, 250), tipL=(485, 285),
                   hipR=(272, 345), kneeR=(262, 455), ankleR=(255, 545), hipL=(328, 345), kneeL=(338, 455), ankleL=(350, 545)),
    "hunter": dict(top=(300, 30), neck=(300, 112), chest=(300, 185), pelvis=(300, 330),
                   shR=(228, 165), elR=(182, 215), wrR=(132, 266), tipR=(106, 294),
                   shL=(372, 165), elL=(418, 215), wrL=(468, 266), tipL=(494, 294),
                   hipR=(272, 355), kneeR=(268, 460), ankleR=(262, 545), hipL=(328, 355), kneeL=(334, 460), ankleL=(340, 545)),
    "coal": dict(top=(300, 30), neck=(300, 110), chest=(300, 180), pelvis=(300, 320),
                 shR=(234, 152), elR=(192, 205), wrR=(132, 250), tipR=(106, 275),
                 shL=(366, 152), elL=(408, 205), wrL=(468, 250), tipL=(494, 275),
                 hipR=(275, 345), kneeR=(268, 450), ankleR=(262, 545), hipL=(325, 345), kneeL=(334, 450), ankleL=(342, 545)),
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
    if key in NORM:   # auf 1,0 Höhe, wie die Gelenk-Pixel es erwarten
        zs = [v.co.z for v in mesh.data.vertices]
        mesh.data.transform(Matrix.Scale(1.0 / (max(zs) - min(zs)), 4))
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
    bpy.data.objects.remove(src, do_unlink=True)   # Rohmodell nicht mehr nötig (sonst steht es in den Prüfbildern)
    bones = bones_from_px(ob, h, humanoid_spec(j))
    rig = rig_tripo(ob, key, bones, humanoid_region(bones), 2.0)
    set_weights(ob, rig, bones, humanoid_region(bones), 2.0, body_post(bones, h, key in REST_DOWN and REST_DOWN[key] >= 45))
    if key == "knight":   # Schwert starr an die rechte Hand
        pin_props(ob, rig, [("hand.R", (-0.56 * h, -0.128 * h), (0.24 * h, 0.545 * h))])
    for old, new in RENAME.items():
        rig.data.bones[old].name = new
        if ob.vertex_groups.get(old):
            ob.vertex_groups[old].name = new
    if key in REST_DOWN:
        rest_down(rig, ob, REST_DOWN[key])
    B = {b[0]: b for b in bones}
    anims(rig, ARM_DOWN.get(key, 0), B["thigh.L"][1][2] - B["foot.L"][1][2])
    cx = CENTER_X.get(key)
    if cx:   # Körpermitte auf x = 0
        rig.location.x = -(cx - 300) / PX * h
    return rig, ob


def body_post(bones, h, tpose):
    """Gewichte nachbessern: Sachen am Rücken (Köcher, Pfeile, Säcke) nur an Rumpf/Hüfte – sonst
    verbiegen Arme und Kopf sie. In T-Haltung bekommen die Arme nur, was seitlich der Schultern liegt."""
    B = {b[0]: b for b in bones}
    chest_y = (B["chest"][1][1] + B["chest"][2][1]) / 2
    hip_z = B["hips"][1][2]
    limbs = [nm for nm in B if nm.startswith(("upperarm", "forearm", "hand", "thigh", "shin", "foot")) or nm == "head"]

    def post(co, W, names):
        ix = {nm: i for i, nm in enumerate(names)}
        x, y, z = co[:, 0], co[:, 1], co[:, 2]
        shx = max(abs(B["upperarm.L"][1][0]), abs(B["upperarm.R"][1][0]))
        sh_z = B["upperarm.L"][1][2]
        inside = np.abs(x) < shx   # hinter dem Rumpf, nicht hinter einem Arm (weite Ärmel!)
        if tpose:   # in T-Haltung ist alles deutlich unter Schulterhöhe sicher kein Arm
            inside |= z < sh_z - 0.15 * h
        arm_y = max(B["upperarm.L"][1][1], B["upperarm.R"][1][1], B["forearm.L"][1][1], B["forearm.R"][1][1])
        inside |= y > arm_y + 0.075 * h   # weit hinter den Armen: Köcher, Kescher, Säge über der Schulter
        back = (y > chest_y + 0.065 * h) & (z > hip_z - 0.12 * h) & inside
        moved = np.zeros(len(co))
        for nm in limbs:
            moved += np.where(back, W[:, ix[nm]], 0.0)
            W[:, ix[nm]] = np.where(back, 0.0, W[:, ix[nm]])
        if tpose:   # deutlich über Schulterhöhe und seitlich: Bogen/Köcher über der Schulter, kein Arm
            over = (z > sh_z + 0.07 * h) & (np.abs(x) > shx * 0.8)
            for nm in limbs:
                if nm.startswith(("upperarm", "forearm", "hand")):
                    moved += np.where(over, W[:, ix[nm]], 0.0)
                    W[:, ix[nm]] = np.where(over, 0.0, W[:, ix[nm]])
        if tpose:   # Rumpfseiten nicht mit den Armen mitdrehen (weicher Übergang an der Schulter)
            for sd in ("L", "R"):
                shx = abs(B["upperarm." + sd][1][0])
                f = np.clip((np.abs(x) - (shx - 0.06 * h)) / (0.06 * h), 0.0, 1.0)
                for nm in ("upperarm." + sd, "forearm." + sd, "hand." + sd):
                    moved += W[:, ix[nm]] * (1.0 - f)
                    W[:, ix[nm]] *= f
        up = z > B["chest"][1][2]
        W[:, ix["chest"]] += np.where(up, moved, 0.0)
        W[:, ix["hips"]] += np.where(up, 0.0, moved)
        return W
    return post


def rest_down(rig, ob, deg):
    """T-Haltung -> Arme hängen: Oberarme um die Vorwärtsachse senken und das als neue Ruhehaltung übernehmen."""
    bpy.context.view_layer.update()
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='POSE')
    for nm, sgn in (("upperarm01.L", 1), ("upperarm01.R", -1)):
        pb = rig.pose.bones[nm]
        h = pb.head.copy()
        r = Matrix.Translation(h) @ Matrix.Rotation(math.radians(deg) * sgn, 4, 'Y') @ Matrix.Translation(-h)
        pb.matrix = r @ pb.matrix
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode='OBJECT')
    # Netz in der neuen Haltung festschreiben, dann die Haltung als Ruhehaltung übernehmen
    mod = next(m for m in ob.modifiers if m.type == 'ARMATURE')
    name = mod.name
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=name)
    bpy.context.view_layer.objects.active = rig
    ob.select_set(False)
    rig.select_set(True)
    bpy.ops.object.mode_set(mode='POSE')
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    m2 = ob.modifiers.new(name, 'ARMATURE')
    m2.object = rig


def anims(rig, down, leg=0.5):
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
            "upperleg01.L": [(X, -24 * s)], "upperleg01.R": [(X, 24 * s)],
            "lowerleg01.L": [(X, 32 * max(0.0, -math.cos(ph)))], "lowerleg01.R": [(X, 32 * max(0.0, math.cos(ph)))],
            # Hüfte senkt sich, wenn die Beine gespreizt sind: so bleibt der Standfuß am Boden
            "hips": {"rot": [(Z, 2 * s)], "loc": (0, 0, -leg * (1.0 - math.cos(math.radians(24 * s))))},
            "spine03": [(Z, -3 * s)],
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
    global FOOT_REST
    sc.frame_set(1)
    FOOT_REST = min((rig.matrix_world @ rig.pose.bones[b].head).z for b in ("foot.L", "foot.R"))   # Knöchelhöhe im Stand
    rest_toe = min((rig.matrix_world @ rig.pose.bones[b].tail).z for b in ("foot.L", "foot.R"))
    print("FEET %s rest toe %.3f" % (key, rest_toe))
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
    # Fußkontakt messen: tiefster Fuß je Bild (sollte ~0 bleiben) und seitliches Schwanken
    for t in rig.animation_data.nla_tracks:
        t.mute = t.name != "walk"
    lows, xs = [], []
    for f in range(1, 33, 2):
        sc.frame_set(f)
        pts = [rig.matrix_world @ rig.pose.bones[b].tail for b in ("foot.L", "foot.R")]
        heels = [rig.matrix_world @ rig.pose.bones[b].head for b in ("foot.L", "foot.R")]
        lows.append(min(min(p.z for p in pts), min(p.z for p in heels) - FOOT_REST))
        xs.append(pts[0].x)
    print("FEET %s low %.3f..%.3f  footL x %.3f..%.3f" % (key, min(lows), max(lows), min(xs), max(xs)))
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
