# Rig nach dem Vorbild des Orks (Mixamo: drei Wirbel, Hals, Schlüsselbeine) auf die menschenartigen Figuren legen
# und die Haut neu an die Knochen hängen: die Gewichte breiten sich im Körper aus (Heat-Verfahren auf einer
# geschlossenen Voxelhülle), nicht durch die Luft. So ziehen Arme den Rumpf nicht mehr mit.
# Aufruf: blender -b --factory-startup --python tools/smart_rig.py -- <datei,...|all> [Bilder-Ordner] [--noexport]
# Die 15 alten Knochen behalten Namen und Ruhelage (Werkzeuge, Rüstung, motion.gd), neu dazu kommen
# back01, back02, neck, clavicle.L/.R. Eine schon umgestellte Datei wird erkannt und nur neu gewichtet.
import bpy, sys, math
import numpy as np
from mathutils import Vector, Matrix

D = "C:/Users/marti/Documents/blockdevense/assets/models/"
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
ALL = ["worker_" + n for n in ("lumber", "stone", "chef", "fisher", "knight", "farmer", "angler", "idle", "mason", "sawyer",
                               "fletcher", "archer", "hunter", "coal", "warrior")] + ["player"]
# So weit wurden die Arme beim ersten Riggen aus der T-Haltung gesenkt (worker_rig.py): zum Gewichten wieder anheben
REST_DOWN = {"worker_farmer": 60, "worker_angler": 60, "worker_idle": 60, "worker_mason": 60, "worker_fletcher": 60,
             "worker_archer": 60, "worker_hunter": 28, "worker_coal": 28, "worker_sawyer": 15}
ROLE = {"hips": ["hips"], "chest": ["chest", "spine03"], "head": ["head"],
        "upper.L": ["upperarm.L", "upperarm01.L"], "fore.L": ["forearm.L", "lowerarm01.L"], "hand.L": ["hand.L", "wrist.L"],
        "upper.R": ["upperarm.R", "upperarm01.R"], "fore.R": ["forearm.R", "lowerarm01.R"], "hand.R": ["hand.R", "wrist.R"],
        "thigh.L": ["thigh.L", "upperleg01.L"], "shin.L": ["shin.L", "lowerleg01.L"], "foot.L": ["foot.L"],
        "thigh.R": ["thigh.R", "upperleg01.R"], "shin.R": ["shin.R", "lowerleg01.R"], "foot.R": ["foot.R"]}
ARMED = ("worker_knight", "dark_knight", "cultist", "dwarf", "orc", "orc_chief", "troll")   # Waffe steckt im Netz: darf vom Arm abstehen
NEW = ["back01", "back02", "neck", "clavicle.L", "clavicle.R"]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def only(ob):
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)


def get_co(me):
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def get_w(mesh, names):
    ix = {mesh.vertex_groups[n].index: i for i, n in enumerate(names) if n in mesh.vertex_groups}
    W = np.zeros((len(mesh.data.vertices), len(names)))
    for v in mesh.data.vertices:
        for g in v.groups:
            if g.group in ix:
                W[v.index, ix[g.group]] = g.weight
    return W


def rot_about(p, deg, axis='Y'):
    return np.array(Matrix.Translation(p) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-Vector(p)))


def joints(arm):
    """Gelenke als Weltpunkte je Rolle."""
    out, nm = {}, {}
    for r, ns in ROLE.items():
        for n in ns:
            if n in arm.data.bones:
                nm[r] = n
                out[r] = np.array(arm.matrix_world @ arm.data.bones[n].head_local)
                break
    return out, nm


def skin(co, W, M):
    """Lineares Skinning: W (n,k), M Liste aus k 4x4."""
    A = np.einsum("nk,kij->nij", W, np.stack(M))
    h = np.c_[co, np.ones(len(co))]
    return np.einsum("nij,nj->ni", A, h)[:, :3], A


def process(stem):
    arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
    mesh = next(o for o in bpy.data.objects if o.type == 'MESH' and any(m.type == 'ARMATURE' for m in o.modifiers))
    J, N = joints(arm)
    assert len(J) == 15, (stem, set(ROLE) - set(J))
    me = mesh.data
    mw, mi = np.array(mesh.matrix_world), np.array(mesh.matrix_world.inverted())
    co = get_co(me) @ mw[:3, :3].T + mw[:3, 3]
    H = co[:, 2].max() - co[:, 2].min()
    old_names = [N[r] for r in ROLE] + [n for n in NEW if n in arm.data.bones]
    oldW = get_w(mesh, old_names)
    oldW /= np.maximum(oldW.sum(1, keepdims=True), 1e-6)
    roles = list(ROLE)
    # fest in der Hand steckende Waffen (100 % an einem Knochen, deutlich vom Arm entfernt): bleiben starr
    pin = np.zeros(len(co), bool)
    if stem in ("worker_knight", "dark_knight", "cultist", "dwarf", "witch"):
        for r in ("hand.L", "hand.R"):
            pin |= oldW[:, roles.index(r)] > 0.999
    # ------------------------------------------------ Arme für das Gewichten anheben (alte Verformung genau rückwärts)
    down = REST_DOWN.get(stem, 0) if "back01" not in arm.data.bones else 0
    Jw = {k: v.copy() for k, v in J.items()}
    cw = co.copy()
    if down:
        M = []
        for n in old_names:
            r = next((k for k in roles if N[k] == n), "")
            sd = r[-1:] if r[:2] in ("up", "fo", "ha") and not r.startswith("foot") else ""
            M.append(rot_about(J["upper." + sd], down if sd == "L" else -down) if sd in ("L", "R") else np.eye(4))
        _, A = skin(co, oldW, M)
        cw = np.einsum("nij,nj->ni", np.linalg.inv(A), np.c_[co, np.ones(len(co))])[:, :3]
        for sd, s in (("L", 1), ("R", -1)):
            R = np.linalg.inv(rot_about(J["upper." + sd], down * s))
            for p in ("fore.", "hand."):
                Jw[p + sd] = (R @ np.r_[J[p + sd], 1])[:3]
    # ------------------------------------------------ Hilfsskelett mit sauberen Strecken
    def lerp(a, b, t):
        return a + (b - a) * t
    hip, chest, head = Jw["hips"], Jw["chest"], Jw["head"]
    body = np.abs(cw[:, 0]) < 0.6 * abs(Jw["upper.L"][0])

    def mid_y(z):
        m = body & (np.abs(cw[:, 2] - z) < 0.02 * H)
        if m.sum() < 8:
            return (hip[1] + head[1]) / 2
        return float(np.percentile(cw[m, 1], 10) * 0.45 + np.percentile(cw[m, 1], 90) * 0.55)
    sh_z = (Jw["upper.L"][2] + Jw["upper.R"][2]) / 2
    zs = {"hips": hip[2] - 0.0 * H, "back01": lerp(hip[2], chest[2], 0.34), "back02": lerp(hip[2], chest[2], 0.68), "chest": chest[2],
          "neck": max(lerp(sh_z, head[2], 0.45), chest[2] + 0.3 * (head[2] - chest[2])), "head": head[2] + 0.01 * H}
    ys = {k: mid_y(z) for k, z in zs.items()}
    ys["neck"] = (ys["chest"] + head[1]) / 2
    ys["head"] = head[1]
    P = {k: np.array([0.0, ys[k], zs[k]]) for k in zs}
    top = np.array([0.0, head[1], cw[:, 2][np.abs(cw[:, 0]) < 0.1 * H].max() - 0.03 * H])
    seg = {"hips": (P["hips"] - np.array([0, 0, 0.02 * H]), P["back01"]), "back01": (P["back01"], P["back02"]), "back02": (P["back02"], P["chest"]),
           "chest": (P["chest"], P["neck"]), "neck": (P["neck"], P["head"]), "head": (P["head"], top)}
    for sd in ("L", "R"):
        u, f, h = Jw["upper." + sd], Jw["fore." + sd], Jw["hand." + sd]
        c0 = np.array([0.18 * u[0], P["chest"][1], u[2] + 0.005 * H])
        seg["clav." + sd] = (c0, lerp(c0, u, 0.92))
        seg["upper." + sd] = (u, f)
        seg["fore." + sd] = (f, h)
        seg["hand." + sd] = (h, h + (h - f) / np.linalg.norm(h - f) * 0.075 * H)
        t, s, a = Jw["thigh." + sd], Jw["shin." + sd], Jw["foot." + sd]
        seg["thigh." + sd] = (t, s)
        seg["shin." + sd] = (s, a)
        seg["foot." + sd] = (a, np.array([a[0], a[1] - 0.09 * H, cw[:, 2].min() + 0.015 * H]))
    keys = list(seg)
    ad = bpy.data.armatures.new("tmp_arm")
    tmp = bpy.data.objects.new("tmp_arm", ad)
    bpy.context.scene.collection.objects.link(tmp)
    only(tmp)
    bpy.ops.object.mode_set(mode='EDIT')
    for k in keys:
        b = ad.edit_bones.new(k)
        b.head, b.tail = Vector(seg[k][0]), Vector(seg[k][1])
    bpy.ops.object.mode_set(mode='OBJECT')
    # ------------------------------------------------ geschlossene Hülle, Gewichte per Heat, auf das Netz übertragen
    faces = [tuple(p.vertices) for p in me.polygons if not pin[list(p.vertices)].any()]

    def hull(thick):
        """Geschlossene Voxelhülle (größtes Stück). thick > 0: löchrige Netze erst zu einer Schale verdicken."""
        for o in [o for o in bpy.context.scene.objects if o.name.startswith("proxy")]:
            bpy.data.objects.remove(o, do_unlink=True)
        pm = bpy.data.meshes.new("proxy")
        pm.from_pydata([tuple(c) for c in cw], [], faces)
        proxy = bpy.data.objects.new("proxy", pm)
        bpy.context.scene.collection.objects.link(proxy)
        only(proxy)
        md = proxy.modifiers.new("W", 'WELD')
        md.merge_threshold = 0.0006 * H
        bpy.ops.object.modifier_apply(modifier="W")
        if thick:
            md = proxy.modifiers.new("S", 'SOLIDIFY')
            md.thickness = thick * H
            md.offset = 0.0
            bpy.ops.object.modifier_apply(modifier="S")
        md = proxy.modifiers.new("R", 'REMESH')
        md.mode = 'VOXEL'
        md.voxel_size = 0.0065 * H
        bpy.ops.object.modifier_apply(modifier="R")
        bpy.ops.object.mode_set(mode='EDIT')   # lose Innenteile weg
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.mesh.separate(type='LOOSE')
        bpy.ops.object.mode_set(mode='OBJECT')
        parts = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.name.startswith("proxy")]
        parts.sort(key=lambda o: -len(o.data.vertices))
        z = get_co(parts[0].data)[:, 2]
        print("PARTS", stem, thick, [len(o.data.vertices) for o in parts[:6]], "Hoehe", round((z.max() - z.min()) / H, 2))
        for o in parts[1:]:
            bpy.data.objects.remove(o, do_unlink=True)
        return parts[0], (z.max() - z.min()) / H > 0.93
    for thick in (0.0, 0.014, 0.022):
        proxy, ok = hull(thick)
        if ok:
            break
    only(proxy)
    md = proxy.modifiers.new("D", 'DECIMATE')
    md.ratio = min(1.0, 16000 / len(proxy.data.vertices))
    bpy.ops.object.modifier_apply(modifier="D")
    tmp.select_set(True)
    bpy.context.view_layer.objects.active = tmp
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    PW = get_w(proxy, keys)
    pc = get_co(proxy.data)
    good = PW.sum(1) > 0.05
    print("HEAT", stem, "verts", len(pc), "ohne Gewicht", int((~good).sum()))
    assert good.mean() > 0.9, stem
    from mathutils.bvhtree import BVHTree
    tris = [t for p in proxy.data.polygons for t in [tuple(p.vertices)] if good[list(p.vertices)].all()]
    bvh = BVHTree.FromPolygons([Vector(c) for c in pc], tris)
    W = np.zeros((len(cw), len(keys)))
    for i, c in enumerate(cw):
        loc, _, fi, _ = bvh.find_nearest(Vector(c))
        vs = list(tris[fi])
        d = np.linalg.norm(pc[vs] - np.array(loc), axis=1)
        w = 1.0 / (d + 1e-5)
        W[i] = (PW[vs] * (w / w.sum())[:, None]).sum(0)
    # ------------------------------------------------ Nachbessern
    ki = {k: i for i, k in enumerate(keys)}
    x = cw[:, 0]
    tor = [ki[k] for k in ("hips", "back01", "back02", "chest", "neck")]

    def to_torso(amount, names):
        """Gewicht der Knochen names (Anteil amount je Punkt) an den Rumpf in gleicher Höhe geben."""
        mv = np.zeros(len(cw))
        for k in names:
            q = W[:, ki[k]] * amount
            W[:, ki[k]] -= q
            mv += q
        lv = np.array([P["hips"][2], P["back01"][2], P["back02"][2], P["chest"][2]])
        mids = (np.r_[lv, P["neck"][2]][1:] + np.r_[lv, P["neck"][2]][:-1]) / 2
        z = cw[:, 2]
        for j, k in enumerate(("hips", "back01", "back02", "chest")):
            up = smooth(mids[j - 1], mids[j], z) if j > 0 else np.ones(len(z))
            dn = 1 - smooth(mids[j], mids[j + 1], z) if j < 3 else np.ones(len(z))
            W[:, ki[k]] += mv * np.minimum(up, dn) / 1.0
    for sd, s in (("L", 1.0), ("R", -1.0)):
        u, f = seg["upper." + sd]
        dr = (f - u) / np.linalg.norm(f - u)
        t = (cw - u) @ dr
        armk = ["upper." + sd, "fore." + sd, "hand." + sd]
        to_torso(1 - smooth(-0.045 * H, 0.015 * H, t), armk)      # diesseits der Schulter gehört die Haut dem Rumpf
        to_torso((x * s < -0.01 * H).astype(float), armk + ["clav." + sd])
        far = np.full(len(cw), np.inf)                              # was weit neben dem Arm hängt (Pfeile, Beutel, Umhang), gehört zum Rumpf
        for k in armk:
            p0, p1 = seg[k]
            q = np.clip((cw - p0) @ (p1 - p0) / ((p1 - p0) @ (p1 - p0)), 0.0, 2.0 if k.startswith("hand") else 1.0)
            far = np.minimum(far, np.linalg.norm(cw - p0 - q[:, None] * (p1 - p0), axis=1))
        if stem not in ARMED:
            to_torso(smooth(0.065 * H, 0.11 * H, far), armk)
        for k in ("thigh.", "shin.", "foot."):                      # Beine nur auf ihrer Seite
            q = W[:, ki[k + sd]] * (1 - smooth(-0.02 * H, 0.015 * H, x * s))
            W[:, ki[k + sd]] -= q
            W[:, ki["hips"]] += q
    back = (cw[:, 1] > ys["chest"] + 0.085 * H) & (cw[:, 2] > P["hips"][2] - 0.1 * H) & (np.abs(x) < abs(Jw["upper.L"][0]) * 1.15)
    to_torso(back * 1.0, [k for k in keys if k[:4] in ("uppe", "fore", "hand", "clav", "thig", "shin")])   # Köcher, Sack, Säge am Rücken
    to_torso((back & (np.abs(x) > 0.06 * H)) * 1.0, ["neck", "head"])   # Sensenblatt neben dem Kopf bleibt am Rücken
    W[W < 0.02] = 0
    order = np.argsort(-W, axis=1)
    for j in range(4, W.shape[1]):
        W[np.arange(len(W)), order[:, j]] = 0
    W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
    # ------------------------------------------------ Arme mit den neuen Gewichten wieder senken
    if down:
        M = [rot_about(J["upper." + k[-1]], down if k[-1] == "L" else -down) if k[:4] in ("uppe", "fore", "hand") else np.eye(4) for k in keys]
        new, _ = skin(cw, W, M)
        new[pin] = co[pin]
        loc = new @ mi[:3, :3].T + mi[:3, 3]
        me.vertices.foreach_set("co", loc.ravel())
        me.update()
    # ------------------------------------------------ neue Knochen ins richtige Skelett
    final = {"clav.L": "clavicle.L", "clav.R": "clavicle.R", "back01": "back01", "back02": "back02", "neck": "neck"}
    final.update(N)
    if "back01" not in arm.data.bones:
        only(arm)
        bpy.ops.object.mode_set(mode='EDIT')
        eb = arm.data.edit_bones
        iw = arm.matrix_world.inverted()
        ch = eb[N["chest"]]
        cm = ch.matrix.copy()
        made = {}

        def add(nm, pos, parent, like):
            b = eb.new(nm)
            b.head = (0, 0, 0)
            b.tail = (0, 0.05 * H, 0)
            m = like.copy()
            m.translation = iw @ Vector(pos)
            b.matrix = m
            b.parent = parent
            made[nm] = b
            return b
        hb = eb[N["hips"]]
        s1 = add("back01", P["back01"], hb, cm)
        s2 = add("back02", P["back02"], s1, cm)
        ch.use_connect = False
        ch.parent = s2
        hd = eb[N["head"]]
        nk = add("neck", P["neck"], ch, cm)
        hd.use_connect = False
        hd.parent = nk
        for sd in ("L", "R"):
            ua = eb[N["upper." + sd]]
            c = add("clavicle." + sd, seg["clav." + sd][0], ch, cm)
            ua.use_connect = False
            ua.parent = c
        bpy.ops.object.mode_set(mode='OBJECT')
    for g in list(mesh.vertex_groups):
        mesh.vertex_groups.remove(g)
    vg = {k: mesh.vertex_groups.new(name=final[k]) for k in keys}
    for k in keys:
        c = W[:, ki[k]]
        for v in np.nonzero(c > 0)[0]:
            if not pin[v]:
                vg[k].add([int(v)], float(c[v]), 'REPLACE')
    for v in np.nonzero(pin)[0]:
        r = "hand.L" if oldW[v, roles.index("hand.L")] > 0.5 else "hand.R"
        vg[r].add([int(v)], 1.0, 'REPLACE')
    bpy.data.objects.remove(proxy, do_unlink=True)
    bpy.data.objects.remove(tmp, do_unlink=True)
    return arm, mesh, N


def poses(arm, N):
    """Prüfhaltungen: Axt waagerecht ausgeholt, Arme hoch, Laufen."""
    def rot(role, axis, deg):
        pb = arm.pose.bones[N.get(role, role)]
        h = pb.head.copy()
        pb.matrix = Matrix.Translation(h) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-h) @ pb.matrix
        bpy.context.view_layer.update()

    def clear():
        for pb in arm.pose.bones:
            pb.matrix_basis = Matrix.Identity(4)
        bpy.context.view_layer.update()

    def swing():
        clear()
        rot("chest", 'Z', -35)
        rot("upper.R", 'Y', 55)
        rot("upper.R", 'Z', 10)
        rot("upper.L", 'X', -75)
        rot("upper.L", 'Z', -35)
        rot("fore.L", 'Z', -20)
        rot("thigh.L", 'X', -30)
        rot("shin.L", 'X', 35)

    def up():
        clear()
        rot("upper.R", 'X', -150)
        rot("upper.L", 'X', -90)
        rot("thigh.R", 'X', -50)
        rot("shin.R", 'X', 50)
    return {"swing": swing, "up": up}


def render(arm, N, path):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'TEXTURE'
    sc.render.resolution_x = sc.render.resolution_y = 600
    cam = bpy.data.objects.get("chk")
    if cam is None:
        cd = bpy.data.cameras.new("chk")
        cd.type = 'ORTHO'
        cam = bpy.data.objects.new("chk", cd)
        sc.collection.objects.link(cam)
    for o in bpy.data.objects:
        if o.name.startswith("Icosphere"):
            o.hide_render = True
    if arm.animation_data:
        arm.animation_data.action = None
        for t in arm.animation_data.nla_tracks:
            t.mute = True
    sc.camera = cam
    cam.data.ortho_scale = 2.3
    for nm, f in poses(arm, N).items():
        f()
        for v, a in (("front", 0.5), ("back", math.pi + 0.5)):
            cam.location = (8 * math.sin(a), -8 * math.cos(a), 1.0)
            cam.rotation_euler = (math.pi / 2, 0, a)
            sc.render.filepath = "%s_%s_%s.png" % (path, nm, v)
            bpy.ops.render.render(write_still=True)
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()


files = ALL if ARGS[0] == "all" else ARGS[0].split(",")
folder = ARGS[1] if len(ARGS) > 1 and not ARGS[1].startswith("--") else None
for stem in files:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=D + stem + ".glb")
    if folder:
        a0 = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
        render(a0, joints(a0)[1], "%s/%s_a" % (folder, stem))
    try:
        arm, mesh, N = process(stem)
    except AssertionError as e:
        print("Assert", stem, e)
        continue
    if folder:
        render(arm, N, "%s/%s_b" % (folder, stem))
    if "--noexport" not in ARGS:
        if arm.animation_data:
            arm.animation_data.action = None
            for t in arm.animation_data.nla_tracks:
                t.mute = False
        for o in bpy.data.objects:
            o.select_set(o in (arm, mesh) or (o.type == 'MESH' and not o.name.startswith("Icosphere")))
        bpy.ops.export_scene.gltf(filepath=D + stem + ".glb", export_format='GLB', use_selection=True, export_yup=True,
                                  export_animations=True, export_animation_mode='ACTIONS',
                                  export_image_format='JPEG', export_jpeg_quality=90)
    print("SMART", stem, "fertig")
