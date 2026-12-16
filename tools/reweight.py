# Menschenfiguren neu gewichten: Arme und Beine ziehen den Rumpf nicht mehr mit.
# Aufruf: blender -b --factory-startup --python tools/reweight.py -- <datei.glb,...|all> [render-Ordner] [--noexport]
#
# Statt "jeder Punkt hängt an den 3 nächsten Knochen" wird erst entschieden, zu welchem Körperteil ein Punkt gehört:
#   Arm  = nur jenseits der Schulterebene (Projektion auf den Oberarm >= 0) und näher am Arm als am Rumpf
#   Bein = nur unterhalb des Hüftgelenks und auf der richtigen Seite
#   sonst Rumpf (Hüfte / Brust / Kopf)
# Weiche Übergänge nur in einer schmalen Zone direkt am Gelenk. Rock/Mantel zwischen und neben den Beinen
# hängt teilweise an der Hüfte (reißt beim Schritt nicht auf). Waffen, die fest in der Hand stecken
# (alte Gewichte: 100 % an Hand/Unterarm), bleiben so.
import bpy, sys, os, math
import numpy as np
from mathutils import Vector

D = "C:/Users/marti/Documents/blockdevense/assets/models/"
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
ALL = ["orc.glb", "orc_chief.glb", "troll.glb", "cultist.glb", "dwarf.glb",
       "dark_knight.glb", "witch.glb", "player.glb", "worker_chef.glb", "worker_fisher.glb", "worker_knight.glb",
       "worker_lumber.glb", "worker_stone.glb", "worker_warrior.glb"]
ROLE = {"hips": ["hips"], "chest": ["chest", "spine03"], "head": ["head"],
        "upper.L": ["upperarm.L", "upperarm01.L"], "fore.L": ["forearm.L", "lowerarm01.L"], "hand.L": ["hand.L", "wrist.L"],
        "upper.R": ["upperarm.R", "upperarm01.R"], "fore.R": ["forearm.R", "lowerarm01.R"], "hand.R": ["hand.R", "wrist.R"],
        "thigh.L": ["thigh.L", "upperleg01.L"], "shin.L": ["shin.L", "lowerleg01.L"], "foot.L": ["foot.L"],
        "thigh.R": ["thigh.R", "upperleg01.R"], "shin.R": ["shin.R", "lowerleg01.R"], "foot.R": ["foot.R"]}


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def seg(co, a, b, ext=0.0):
    d = b - a
    L2 = max(float(d @ d), 1e-9)
    t = (co - a) @ d / L2
    tc = np.clip(t, 0.0, 1.0 + ext)
    return np.linalg.norm(co - (a + tc[:, None] * d), axis=1), t


def reweight(arm, mesh):
    mw = np.array(mesh.matrix_world)
    aw = np.array(arm.matrix_world)
    n = len(mesh.data.vertices)
    co = np.empty(n * 3)
    mesh.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3) @ mw[:3, :3].T + mw[:3, 3]
    H = co[:, 2].max() - co[:, 2].min()
    B, HD, TL = {}, {}, {}
    for role, names in ROLE.items():
        for nm in names:
            if nm in arm.data.bones:
                b = arm.data.bones[nm]
                B[role] = nm
                HD[role] = aw[:3, :3] @ np.array(b.head_local) + aw[:3, 3]
                TL[role] = aw[:3, :3] @ np.array(b.tail_local) + aw[:3, 3]
                break
    if len(B) < 15:
        print("SKIP fehlende Knochen", set(ROLE) - set(B))
        return False
    # alte Gewichte: fest an Hand/Unterarm gepinnte Waffen behalten
    gname = {g.index: g.name for g in mesh.vertex_groups}
    old_pin = {}
    bone_role = {B[r]: r for r in B}
    old_dom = np.full(n, "", dtype=object)    # Rolle mit dem größten alten Gewicht
    old_part = {}                              # alte Gewichtssumme je Gliedmaße ("arm.L", "leg.R", ...)
    for k in ("arm.L", "arm.R", "leg.L", "leg.R"):
        old_part[k] = np.zeros(n)
    lim_of = {"upper": "arm", "fore": "arm", "hand": "arm", "thigh": "leg", "shin": "leg", "foot": "leg"}
    for v in mesh.data.vertices:
        gs = [(gname[g.group], g.weight) for g in v.groups if g.weight > 0.001]
        tot = sum(w for _, w in gs) or 1.0
        for bn, w in gs:
            r = bone_role.get(bn, "")
            if "." in r and r.split(".")[0] in lim_of:
                old_part[lim_of[r.split(".")[0]] + "." + r.split(".")[1]][v.index] += w / tot
        if gs:
            bn = max(gs, key=lambda x: x[1])[0]
            old_dom[v.index] = bone_role.get(bn, "")
        if len(gs) == 1 and gs[0][1] > 0.999 and gs[0][0] in (B["hand.L"], B["hand.R"], B["fore.L"], B["fore.R"]):
            old_pin[v.index] = gs[0][0]
    x0 = HD["hips"][0]
    sL = np.sign(HD["upper.L"][0] - x0) or 1.0
    side = np.sign(co[:, 0] - x0) * sL            # +1 = linke Seite, -1 = rechte
    roles = list(ROLE)
    ri = {r: i for i, r in enumerate(roles)}
    W = np.zeros((n, len(roles)))
    # Abstände zu allen Knochenstrecken
    dist, tpar = {}, {}
    for r in roles:
        dist[r], tpar[r] = seg(co, HD[r], TL[r], 0.35 if r.startswith("hand") else 0.0)
    d_torso = np.minimum(np.minimum(dist["hips"], dist["chest"]), np.where(co[:, 2] > HD["head"][2] - 0.02 * H, dist["head"], np.inf))
    INF = np.full(n, np.inf)
    R_SH = {}
    cand = {"torso": d_torso * 0.5}   # Rumpf ist dicker als Arme/Beine
    for sd, sg in (("L", 1.0), ("R", -1.0)):
        d_arm = np.minimum(np.minimum(dist["upper." + sd], dist["fore." + sd]), dist["hand." + sd])
        # Armdicke je Knochen aus dem Modell schätzen (alte Gewichte): dicke Troll-Arme vs. dünne Arme in Roben
        rel = np.full(n, np.inf)
        rads = {}
        for c in ("upper." + sd, "fore." + sd, "hand." + sd):
            m = (old_dom == c) & (tpar[c] > 0.15) & (tpar[c] < 0.85)
            r = np.percentile(dist[c][m], 60) if m.sum() > 20 else 0.04 * H
            r = float(np.clip(r, 0.02 * H, 0.09 * H))
            rads[c] = r
            rel = np.minimum(rel, dist[c] / r)
        R_SH[sd] = rads["upper." + sd]
        lim = np.where(co[:, 2] > HD["chest"][2], 1.9, 1.45)   # unter der Taille enger (Robe neben der Hand)
        ok = (tpar["upper." + sd] >= -0.02) & (side * sg > -0.2) & (rel < lim)
        cand["arm." + sd] = np.where(ok, d_arm, INF)
        d_leg = np.minimum(np.minimum(dist["thigh." + sd], dist["shin." + sd]), dist["foot." + sd])
        ok = (co[:, 2] <= HD["thigh." + sd][2] + 0.02 * H) & (side * sg >= 0)
        cand["leg." + sd] = np.where(ok, d_leg * 0.8, INF)
    keep = {}
    for sd, sg in (("L", 1.0), ("R", -1.0)):
        d_arm = np.minimum(np.minimum(dist["upper." + sd], dist["fore." + sd]), dist["hand." + sd])
        keep["arm." + sd] = (old_part["arm." + sd] >= 0.75) & (tpar["upper." + sd] >= -0.02) & (side * sg > -0.2) & (d_arm < d_torso)
        keep["leg." + sd] = old_part["leg." + sd] >= 0.75
    if os.environ.get("RW_DEBUG"):
        for sd, sg in (("L", 1.0), ("R", -1.0)):
            m = np.array([str(r).split(".")[0] in ("upper", "fore", "hand") and str(r).endswith(sd) for r in old_dom])
            d_arm = np.minimum(np.minimum(dist["upper." + sd], dist["fore." + sd]), dist["hand." + sd])
            print("DBG", sd, "olddom", m.sum(), "cand", np.isfinite(cand["arm." + sd][m]).sum(), "keep", keep["arm." + sd][m].sum(),
                  "t<", (tpar["upper." + sd][m] < -0.02).sum(), "side", (side[m] * sg <= -0.2).sum(),
                  "old<.75", (old_part["arm." + sd][m] < 0.75).sum(), "dArm>dT", (d_arm[m] >= d_torso[m]).sum(), "R", R_SH[sd] / H)
            m = np.array([str(r).split(".")[0] in ("thigh", "shin", "foot") and str(r).endswith(sd) for r in old_dom])
            print("DBGLEG", sd, m.sum(), "cand", np.isfinite(cand["leg." + sd][m]).sum(), "keep", keep["leg." + sd][m].sum(),
                  "z>", (co[m, 2] > HD["thigh." + sd][2] + 0.02 * H).sum(), "side", (side[m] * sg < 0).sum(), "x0", x0, "sL", sL)
    keys = list(cand)
    owner = np.argmin(np.stack([cand[k] for k in keys]), axis=0)
    geo = owner.copy()
    raw = {}
    for sd in ("L", "R"):
        raw["arm." + sd] = np.minimum(np.minimum(dist["upper." + sd], dist["fore." + sd]), dist["hand." + sd])
        raw["leg." + sd] = np.minimum(np.minimum(dist["thigh." + sd], dist["shin." + sd]), dist["foot." + sd])
    # Gliedmaße im alten Rig fast leer (Ritter: rechtes Bein hing am Arm)? Dann dort nur Geometrie.
    cnt_old = {}
    for i in range(n):
        r = old_dom[i]
        if r and "." in r and r.split(".")[0] in ("upper", "fore", "hand", "thigh", "shin", "foot"):
            k = ("arm." if r.split(".")[0] in ("upper", "fore", "hand") else "leg.") + r.split(".")[1]
            cnt_old[k] = cnt_old.get(k, 0) + 1
    broken = set()
    for k in ("arm.L", "arm.R", "leg.L", "leg.R"):
        mir = k[:-1] + ("R" if k.endswith("L") else "L")
        if cnt_old.get(k, 0) < 0.3 * cnt_old.get(mir, 0):
            broken.add(k)
            print("KAPUTT im alten Rig:", k, cnt_old.get(k, 0), "vs", cnt_old.get(mir, 0))
    # Basis: alte Zuordnung (welcher Körperteil hatte das größte Gewicht). Arm/Bein behalten ihre Punkte nur,
    # wenn sie geometrisch passen; sonst Rumpf. Was vorher Rumpf war, bleibt Rumpf.
    reg = {"upper": "arm", "fore": "arm", "hand": "arm", "thigh": "leg", "shin": "leg", "foot": "leg"}
    for i in range(n):
        r = old_dom[i]
        if not r:
            continue
        part, sd = r.split(".") if "." in r else (r, "")
        k = (reg[part] + "." + sd) if part in reg else "torso"
        g = keys[geo[i]]
        if g in broken:
            owner[i] = geo[i]
        elif k != "torso" and g != "torso" and g != k and raw[g][i] < 0.6 * raw[k][i]:
            owner[i] = geo[i]      # alte Gewichte falsch (z. B. Bein am Arm): Geometrie gewinnt
        elif k == "torso":
            owner[i] = keys.index("torso")
        elif np.isfinite(cand[k][i]) or keep[k][i]:
            owner[i] = keys.index(k)
        else:
            owner[i] = keys.index("torso")
    wj = {"shoulder": 0.035 * H, "elbow": 0.03 * H, "wrist": 0.02 * H, "hip": 0.03 * H, "knee": 0.03 * H,
          "ankle": 0.02 * H, "waist": 0.06 * H, "neck": 0.03 * H}

    def chain_weights(idx, chain, parent, joints):
        """Punkte idx gehören zur Kette chain (Knochen von innen nach außen), Elternknochen parent."""
        P = co[idx]
        dd = np.stack([dist[c][idx] for c in chain])
        near = np.argmin(dd, axis=0)
        for k, c in enumerate(chain):
            sel = idx[near == k]
            if len(sel) == 0:
                continue
            p = co[sel]
            w = np.ones(len(sel))
            # Übergang zum vorigen Knochen (bzw. Eltern) am Kopf dieses Knochens
            prev = chain[k - 1] if k > 0 else parent
            dirc = (TL[c] - HD[c]) / np.linalg.norm(TL[c] - HD[c])
            u = (p - HD[c]) @ dirc
            wb = smooth(-wj[joints[k]], wj[joints[k]], u)
            W[sel, ri[c]] += wb
            W[sel, ri[prev]] += 1 - wb
            # Übergang zum nächsten Knochen der Kette am Ende dieses Knochens
            if k + 1 < len(chain):
                nx = chain[k + 1]
                dirn = (TL[nx] - HD[nx]) / np.linalg.norm(TL[nx] - HD[nx])
                u2 = (p - HD[nx]) @ dirn
                wn = smooth(-wj[joints[k + 1]], wj[joints[k + 1]], u2)
                moved = W[sel, ri[c]] * wn
                W[sel, ri[c]] -= moved
                W[sel, ri[nx]] += moved

    for sd in ("L", "R"):
        idx = np.nonzero(owner == keys.index("arm." + sd))[0]
        chain_weights(idx, ["upper." + sd, "fore." + sd, "hand." + sd], "chest", ["shoulder", "elbow", "wrist"])
        idx = np.nonzero(owner == keys.index("leg." + sd))[0]
        chain_weights(idx, ["thigh." + sd, "shin." + sd, "foot." + sd], "hips", ["hip", "knee", "ankle"])
        # Rock/Mantel: zwischen den Beinen und weit weg vom Bein teilweise an die Hüfte
        if len(idx):
            hx = abs(HD["thigh." + sd][0] - x0)
            m = np.abs(co[idx, 0] - x0) / max(hx, 1e-4)
            mid = (1 - smooth(0.15, 0.75, m)) * 0.85
            dl = np.minimum(np.minimum(dist["thigh." + sd][idx], dist["shin." + sd][idx]), dist["foot." + sd][idx])
            R = 0.055 * H
            skirt = smooth(R, 2.2 * R, dl) * 0.8
            ex = np.maximum(mid, skirt)
            for c in ("thigh." + sd, "shin." + sd, "foot." + sd):
                W[idx, ri[c]] *= (1 - ex)
            W[idx, ri["hips"]] += ex * (1 - W[idx, ri["hips"]] * 0)   # Rest an die Hüfte
    # Rumpf: Hüfte -> Brust -> Kopf
    idx = np.nonzero(owner == keys.index("torso"))[0]
    if len(idx):
        p = co[idx]
        dch = (TL["chest"] - HD["chest"]) / np.linalg.norm(TL["chest"] - HD["chest"])
        wc = smooth(-wj["waist"], wj["waist"], (p - HD["chest"]) @ dch)
        dhd = (TL["head"] - HD["head"]) / np.linalg.norm(TL["head"] - HD["head"])
        wh = smooth(-wj["neck"], wj["neck"], (p - HD["head"]) @ dhd)
        W[idx, ri["hips"]] += 1 - wc
        W[idx, ri["chest"]] += wc * (1 - wh)
        W[idx, ri["head"]] += wc * wh
        # Schulter: Rumpfpunkte direkt am Schultergelenk gehen weich ein Stück mit dem Oberarm mit
        for sd, sg in (("L", 1.0), ("R", -1.0)):
            ds = np.linalg.norm(p - HD["upper." + sd], axis=1)
            Rs = 2.2 * R_SH[sd]
            ws = 0.6 * (1 - smooth(0.0, Rs, ds)) * (side[idx] * sg > 0)
            W[idx] *= (1 - ws)[:, None]
            W[idx, ri["upper." + sd]] += ws
    s = W.sum(1, keepdims=True)
    s[s == 0] = 1
    W /= s
    # schreiben (gepinnte Waffen unverändert)
    keep_names = {B[r] for r in roles}
    for g in list(mesh.vertex_groups):
        if g.name in keep_names:
            mesh.vertex_groups.remove(g)
    vgs = {r: mesh.vertex_groups.new(name=B[r]) for r in roles}
    for r in roles:
        col = W[:, ri[r]]
        for v in np.nonzero(col > 0.005)[0]:
            v = int(v)
            if v in old_pin:
                continue
            vgs[r].add([v], float(col[v]), 'REPLACE')
    for v, gnm in old_pin.items():
        mesh.vertex_groups[gnm].add([v], 1.0, 'REPLACE')
    cnt = {k: int((owner == i).sum()) for i, k in enumerate(keys)}
    print("WEIGHTS", mesh.name, cnt, "pins", len(old_pin))
    return True


def test_pose(arm):
    """Prüfpose: rechter Arm hoch nach vorn, Ellbogen gebeugt, linkes Bein vor, rechtes zurück, Brust gedreht."""
    from mathutils import Matrix
    if arm.animation_data:
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    names = {r: next((n for n in ns if n in arm.pose.bones), None) for r, ns in ROLE.items()}

    def rot(role, axis, deg):
        pb = arm.pose.bones[names[role]]
        h = pb.head.copy()
        R = Matrix.Translation(h) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-h)
        pb.matrix = R @ pb.matrix
        bpy.context.view_layer.update()
    rot("chest", 'Z', 20)
    ua = arm.pose.bones[names["upper.R"]]
    if abs((ua.tail - ua.head).normalized().z) < 0.6:      # T-Pose: Arme seitlich
        rot("upper.R", 'Y', 75)
        rot("upper.L", 'Y', 65)
        rot("fore.L", 'Z', -60)
    else:
        rot("upper.R", 'X', -150)
        rot("fore.R", 'X', -40)
        rot("upper.L", 'X', 35)
    rot("thigh.L", 'X', -50)
    rot("shin.L", 'X', 40)
    rot("thigh.R", 'X', 30)


def render_pose(arm, path, action, frame, view):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.color_type = 'TEXTURE'
    sc.render.resolution_x = sc.render.resolution_y = 700
    test_pose(arm)
    cam = bpy.data.objects.get("chk_cam")
    if cam is None:
        cd = bpy.data.cameras.new("chk_cam")
        cd.type = 'ORTHO'
        cam = bpy.data.objects.new("chk_cam", cd)
        sc.collection.objects.link(cam)
    meshes = [o for o in sc.objects if o.type == 'MESH']
    zs = [(o.matrix_world @ Vector(c)).z for o in meshes for c in o.bound_box]
    h = max(zs) - min(zs)
    cam.data.ortho_scale = h * 0.75
    zc = min(zs) + h * 0.62
    if view == "front":
        cam.location, cam.rotation_euler = (0, -8, zc), (math.pi / 2, 0, 0)
    else:
        cam.location, cam.rotation_euler = (8, 0, zc), (math.pi / 2, 0, math.pi / 2)
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


files = ALL if ARGS[0] == "all" else ARGS[0].split(",")
folder = ARGS[1] if len(ARGS) > 1 and not ARGS[1].startswith("--") else None
for f in files:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=D + f)
    arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
    meshes = [o for o in bpy.data.objects if o.type == 'MESH' and any(m.type == 'ARMATURE' for m in o.modifiers)]
    stem = f[:-4]
    pose = ("attack", 9) if "attack" in bpy.data.actions else ("walk", 9)
    if folder:
        for v in ("front", "side"):
            render_pose(arm, "%s/%s_before_%s.png" % (folder, stem, v), pose[0], pose[1], v)
    ok = all(reweight(arm, m) for m in meshes)
    if folder:
        for v in ("front", "side"):
            render_pose(arm, "%s/%s_after_%s.png" % (folder, stem, v), pose[0], pose[1], v)
    if ok and "--noexport" not in ARGS:
        if arm.animation_data:
            arm.animation_data.action = None
        bpy.context.scene.frame_set(0)
        for o in bpy.data.objects:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=D + f, export_format='GLB', use_selection=True, export_yup=True,
                                  export_animations=True, export_animation_mode='ACTIONS',
                                  export_image_format='JPEG', export_jpeg_quality=88)
        print("EXPORT", f)
print("REWEIGHT DONE")
