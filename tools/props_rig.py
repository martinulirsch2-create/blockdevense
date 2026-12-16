# Kanone, Katapult, Marktstand, Lagerfeuer, Wachturm (+ Leiter daraus) und Armbrust (Tripo-Modelle) für das Spiel aufbereiten.
# Aufruf: blender --background --factory-startup --python tools/props_rig.py -- <cannon|catapult|stall|campfire|watchtower|ladder|crossbow|hut|oven|workbench|palisade|palisade_half|all> [render-Ordner]
# Kanone: Lafette starr, Rohr unter dem Knoten "Head" (kippt beim Zielen, Mündung nach -Z in Godot).
# Katapult: alles unter "Head" (dreht sich), Wurfarm unter "Head/Arm" (schwingt um seine Achse).
import bpy, bmesh, math, sys
import numpy as np
from mathutils import Vector, Matrix

MODEL_DIR = "C:/Users/marti/Documents/blockdevense/assets/models/"
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]


def load(file, merge=False):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=MODEL_DIR + file, merge_vertices=merge)   # merge: Nähte zu, sonst reißt es beim Verkleinern auf
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH']
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    for m in meshes:
        m.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    for o in new:
        if o != ob and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    return ob


def islands(me):
    """Liste der Inseln (Vertex-Indizes) eines Netzes."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    seen = np.zeros(len(bm.verts), bool)
    out = []
    for v in bm.verts:
        if seen[v.index]:
            continue
        stack, isl = [v], []
        seen[v.index] = True
        while stack:
            x = stack.pop()
            isl.append(x.index)
            for e in x.link_edges:
                y = e.other_vert(x)
                if not seen[y.index]:
                    seen[y.index] = True
                    stack.append(y)
        out.append(np.array(isl))
    bm.free()
    return out


def co_of(ob):
    n = len(ob.data.vertices)
    co = np.empty(n * 3)
    ob.data.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def split(ob, mask, name):
    """Vertices mit mask in ein neues Objekt auslagern."""
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    sel = np.zeros(len(ob.data.vertices), bool)
    sel[mask] = True
    ob.data.vertices.foreach_set("select", sel)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.separate(type='SELECTED')
    bpy.ops.object.mode_set(mode='OBJECT')
    part = [o for o in bpy.context.selected_objects if o != ob][0]
    part.name = name
    return part


def decimate(ob, target):
    n = len(ob.data.vertices)
    if n <= target:
        return
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    m = ob.modifiers.new("Dec", "DECIMATE")
    m.ratio = target / n
    bpy.ops.object.modifier_apply(modifier="Dec")


def shrink_textures(obs, tex=1024):
    done = set()
    for ob in obs:
        for mat in ob.data.materials:
            if mat is None or mat.name in done:
                continue
            done.add(mat.name)
            for n in mat.node_tree.nodes:
                if n.type == 'TEX_IMAGE' and n.image and max(n.image.size) > tex:
                    n.image.scale(tex, tex)


def place(ob, rot_z, scale):
    """Drehen (Vorderseite nach +Y = Godot -Z), skalieren, Füße auf 0, mittig."""
    ob.data.transform(Matrix.Rotation(rot_z, 4, 'Z'))
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    ob.data.transform(Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -mn[2])))
    ob.data.transform(Matrix.Scale(scale, 4))


def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    if parent:
        e.parent = parent
    return e


def attach(ob, parent):
    """Objekt unter parent hängen, Weltlage bleibt (Netz wird verschoben)."""
    bpy.context.view_layer.update()
    pw = parent.matrix_world.copy()
    ob.data.transform(pw.inverted())
    ob.parent = parent
    ob.matrix_parent_inverse = Matrix.Identity(4)
    ob.matrix_basis = Matrix.Identity(4)


def export(objs, file):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=MODEL_DIR + file, export_format='GLB', use_selection=True,
                              export_apply=False, export_yup=True, export_animations=False,
                              export_image_format='JPEG', export_jpeg_quality=85)


def build_cannon():
    ob = load("Kanone.glb")
    place(ob, -math.pi / 2, 2.0 / 1.9)   # Mündung (Rohmodell -X) nach +Y, 2 m lang
    co = co_of(ob)
    # Rohrachse aus dem vorderen Rohrstück (dort ist nur das Rohr)
    front = co[co[:, 1] > 0.55]
    c = front.mean(0)
    _, _, vt = np.linalg.svd(front - c)
    ax = vt[0] if vt[0][1] > 0 else -vt[0]
    rel = co - c
    along = rel @ ax
    dist = np.linalg.norm(rel - np.outer(along, ax), axis=1)
    barrel = []
    for isl in islands(ob.data):
        p = co[isl]
        if dist[isl].max() < 0.2 and along[isl].min() > -1.55 and np.abs(p[:, 0]).max() < 0.2:
            barrel.append(isl)
    mask = np.concatenate(barrel)
    # Drehpunkt: auf der Achse über der Radachse (Mitte zwischen den Rädern)
    wheels = co[np.abs(co[:, 0]) > 0.3]
    pivot_y = float(wheels[:, 1].mean())
    t = (pivot_y - c[1]) / ax[1]
    pivot = c + ax * t
    print("CANNON barrel verts", len(mask), "pivot", pivot.round(3), "axis", ax.round(3))
    bar = split(ob, mask, "Barrel")
    ob.name = "Carriage"
    decimate(ob, 9000)
    decimate(bar, 4000)
    shrink_textures([ob, bar])
    root = empty("cannon", (0, 0, 0))
    head = empty("Head", Vector(pivot), root)
    attach(ob, root)
    attach(bar, head)
    return [root, head, ob, bar], "cannon.glb"


def build_catapult():
    ob = load("Katapult.glb")
    # Rohmodell: Schale bei -X, Gegengewicht bei +X; geworfen wird über den Drehpunkt nach +X
    co0 = co_of(ob)
    arm = []
    for isl in islands(ob.data):
        p = co0[isl]
        mn, mx = p.min(0), p.max(0)
        if mx[0] < 0.47 and mn[2] > -0.07 and mx[2] < 0.22 and np.abs(p[:, 1]).max() < 0.25:
            arm.append(isl)
    # dazu alles, was eng am Balken liegt (Seilwicklungen, die mit langen Seilen eine Insel bilden)
    near = np.nonzero((co0[:, 0] < 0.3) & (co0[:, 2] > -0.07) & (co0[:, 2] < 0.16) & (np.abs(co0[:, 1]) < 0.2))[0]
    mask = np.union1d(np.concatenate(arm), near)
    place(ob, math.pi / 2, 2.4 / 1.9)   # Wurfrichtung (+X) nach +Y, 2,4 m lang
    co = co_of(ob)
    a = co[mask]
    # Drehpunkt: hinteres (vorderes in Wurfrichtung) Ende des Arms, Höhe der Armmitte
    pivot = Vector((0.0, float(a[:, 1].max()) - 0.12, float(np.median(a[:, 2]))))
    print("CATAPULT arm verts", len(mask), "pivot", pivot)
    armo = split(ob, mask, "ArmMesh")
    ob.name = "Frame"
    decimate(ob, 14000)
    decimate(armo, 5000)
    shrink_textures([ob, armo])
    root = empty("catapult", (0, 0, 0))
    head = empty("Head", (0, 0, 0), root)
    armn = empty("Arm", pivot, head)
    attach(ob, head)
    attach(armo, armn)
    return [root, head, armn, ob, armo], "catapult.glb"


def build_stall():
    ob = load("Marktstand.glb")
    place(ob, 0.0, 2.6 / 1.9)   # Kundenseite (Rohmodell -Y) bleibt vorn, 2,6 m breit
    ob.name = "Stall"
    decimate(ob, 25000)
    shrink_textures([ob], 1024)
    return [ob], "market_stall.glb"


def render_check(objs, key, folder):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'FLAT'
    sc.display.shading.color_type = 'TEXTURE'
    sc.render.resolution_x = 400
    sc.render.resolution_y = 400
    cd = bpy.data.cameras.new("cam")
    cd.type = 'ORTHO'
    co = np.vstack([co_of(o) @ np.array(o.matrix_world)[:3, :3].T + np.array(o.matrix_world)[:3, 3] for o in objs if o.type == 'MESH'])
    zc = float(co[:, 2].max() + co[:, 2].min()) / 2
    cd.ortho_scale = max(3.0, float(np.ptp(co, axis=0).max()) * 1.15)
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    head = bpy.data.objects.get("Head")
    arm = bpy.data.objects.get("Arm")
    for pose in ("rest", "aim"):
        if pose == "aim":
            if key == "cannon":
                head.rotation_euler.x = 0.35   # Rohr hoch
            elif arm:
                arm.rotation_euler.x = -1.6   # wie rotation.x = -1.6 in Godot (gleiche Achse)
        for view, loc, rot in (("side", (6, 0, zc), (math.pi / 2, 0, math.pi / 2)), ("front", (0, 6, zc), (math.pi / 2, 0, math.pi)), ("back", (0, -6, zc), (math.pi / 2, 0, 0))):
            cam.location = loc
            cam.rotation_euler = rot
            sc.render.filepath = "%s/prop_%s_%s_%s.png" % (folder, key, pose, view)
            bpy.ops.render.render(write_still=True)
    if head:
        head.rotation_euler.x = 0
    if arm:
        arm.rotation_euler.x = 0


def norm_co(ob):
    """Punkte auf Höhe 1 gebracht, Mitte der Grundfläche bei 0 (zum Auswählen nach Bildpixeln)."""
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    return (co - [(mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, mn[2]]) / (mx[2] - mn[2])


def fit(ob, sxy, sz):
    """Auf Höhe 1 normieren, Grundfläche mittig, dann waagerecht sxy und senkrecht sz Meter je Einheit."""
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    h = mx[2] - mn[2]
    ob.data.transform(Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -mn[2])))
    ob.data.transform(Matrix.Diagonal((sxy / h, sxy / h, sz / h, 1.0)))


def build_campfire():
    ob = load("Lagerfeuer.glb", True)
    fit(ob, 0.68, 0.68)   # etwa 1,6 m breit, Holzstapel 0,68 m hoch
    ob.name = "Campfire"
    decimate(ob, 7000)
    shrink_textures([ob], 1024)
    return [ob], "campfire.glb"


TOWER_SXY, TOWER_SZ = 2.4, 4.0   # Wachturm: Plattform auf etwa 3 m, Grundfläche etwa 1,25 m (Leiter vorn = Godot +Z)


def ladder_mask(n):
    """Leiter vorn am Wachturm (Rohmodell -Y): schräge Linie vom Fuß zur Plattformkante."""
    xr = (n[:, 0] > -0.012) & (n[:, 0] < 0.178)
    low = xr & (n[:, 2] < 0.35) & (n[:, 1] < -0.22)
    a, b = np.polyfit(n[low][:, 2], n[low][:, 1], 1)   # y = a*z + b (Mitte der Leiter)
    print("LADDER line y = %.3f z + %.3f" % (a, b))
    return xr & (np.abs(n[:, 1] - (a * n[:, 2] + b)) < 0.035) & (n[:, 2] < 0.765), a


def build_watchtower():
    ob = load("Wachturm.glb", True)
    # über der Leiter ist die Brüstung offen: dort steigt man auf die Plattform
    n = norm_co(ob)
    lmask, slope = ladder_mask(n)
    lad = split(ob, np.nonzero(lmask)[0], "TowerLadder")
    # Turm (ohne Leiter) mittig ins Feld, Leiter gleich mit verschieben und skalieren (ihr Fuß landet im Feld davor)
    co_t = co_of(ob)
    mn, mx = co_t.min(0), co_t.max(0)
    h = mx[2] - mn[2]
    for o in (ob, lad):
        o.data.transform(Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -mn[2])))
        o.data.transform(Matrix.Diagonal((TOWER_SXY / h, TOWER_SXY / h, TOWER_SZ / h, 1.0)))
    ob.name = "Tower"
    lad.name = "TowerLadder"
    decimate(ob, 9000)
    decimate(lad, 2500)
    shrink_textures([ob, lad], 1024)
    c = co_of(ob)
    print("TOWER x %.2f..%.2f  y %.2f..%.2f  h %.2f, ladder foot y %.2f" % (c[:, 0].min(), c[:, 0].max(), c[:, 1].min(), c[:, 1].max(), c[:, 2].max(), co_of(lad)[:, 1].min()))
    return [ob, lad], "watchtower.glb"


def build_ladder():
    """Leiterstück aus der Wachturmleiter: senkrecht gestellt, genau drei Sprossenabstände lang, 0,72 m breit.
    Im Spiel werden die Stücke übereinander gesetzt (Leiter-Bauteil, Ork-Leitern)."""
    ob = load("Wachturm.glb", True)
    n = norm_co(ob)
    lmask, slope = ladder_mask(n)
    lad = split(ob, np.nonzero(lmask)[0], "Ladder")
    ob.hide_render = True   # Rest des Turms wird nicht gebraucht (nicht exportiert)
    co = co_of(lad)
    # senkrecht stellen: Neigung y = slope*z wegdrehen (um die X-Achse)
    ang = math.atan(slope)
    lad.data.transform(Matrix.Rotation(ang, 4, 'X'))
    co = co_of(lad)
    mn, mx = co.min(0), co.max(0)
    lad.data.transform(Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -mn[2])))
    co = co_of(lad)
    w = co[:, 0].max() - co[:, 0].min()
    # Sprossen: Punkte zwischen den Holmen, nach Höhe gehäuft
    mid = co[np.abs(co[:, 0]) < w * 0.25][:, 2]
    hist, edges = np.histogram(mid, bins=400)
    peaks = []
    for i in range(1, len(hist) - 1):
        if hist[i] > 0 and hist[i] >= hist[i - 1] and hist[i] >= hist[i + 1] and hist[i] > hist.max() * 0.25:
            z = (edges[i] + edges[i + 1]) / 2
            if not peaks or z - peaks[-1] > (co[:, 2].max() / 30):
                peaks.append(z)
    print("LADDER rungs", np.round(peaks, 3))
    sp = float(np.median(np.diff(peaks)))
    z0 = peaks[1] - sp / 2
    z1 = z0 + 3 * sp
    for o in bpy.context.view_layer.objects:
        o.select_set(o == lad)
    bpy.context.view_layer.objects.active = lad
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.bisect(plane_co=(0, 0, z0), plane_no=(0, 0, 1), clear_inner=True)
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.bisect(plane_co=(0, 0, z1), plane_no=(0, 0, 1), clear_outer=True)
    bpy.ops.object.mode_set(mode='OBJECT')
    lad.data.transform(Matrix.Translation((0, 0, -z0)))
    s = 0.72 / w
    lad.data.transform(Matrix.Scale(s, 4))
    co = co_of(lad)
    print("LADDER piece len %.3f m, width %.3f m, spacing %.3f m" % (co[:, 2].max(), co[:, 0].max() - co[:, 0].min(), sp * s))
    decimate(lad, 1500)
    shrink_textures([lad], 512)
    return [lad], "ladder.glb"


def build_crossbow():
    """Armbruststation: Fuß starr, Bogen mit Schaft unter "Head" (dreht und kippt beim Zielen, schießt nach -Z in Godot)."""
    ob = load("Armbruststation.glb", True)
    n = norm_co(ob)
    post = n[(n[:, 2] > 0.4) & (n[:, 2] < 0.6)]
    px, py = float(post[:, 0].mean()), float(post[:, 1].mean())
    head_mask = np.nonzero(n[:, 2] > 0.75)[0]
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    h = mx[2] - mn[2]
    s = 0.66   # Meter je Einheit: 1,3 m lang, Schaft auf 0,5 m
    # Pfosten in den Ursprung, Bogen (Rohmodell -X) nach +Y = Godot -Z
    ob.data.transform(Matrix.Translation((-((mn[0] + mx[0]) / 2 + px * h), -((mn[1] + mx[1]) / 2 + py * h), -mn[2])))
    ob.data.transform(Matrix.Rotation(-math.pi / 2, 4, 'Z'))
    ob.data.transform(Matrix.Scale(s / h, 4))
    pivot = (0.0, 0.0, 0.75 * s)
    headm = split(ob, head_mask, "Bow")
    ob.name = "Stand"
    decimate(ob, 3500)
    decimate(headm, 6000)
    shrink_textures([ob, headm], 1024)
    root = empty("crossbow", (0, 0, 0))
    head = empty("Head", pivot, root)
    attach(ob, root)
    attach(headm, head)
    return [root, head, ob, headm], "crossbow.glb"


def build_simple(src, s, verts, out, name):
    """Gebäude ohne bewegliche Teile: Vorderseite (Rohmodell -Y) wird Godot +Z, s Meter je Einheit Höhe."""
    ob = load(src, True)
    fit(ob, s, s)
    ob.name = name
    decimate(ob, verts)
    shrink_textures([ob], 1024)
    return [ob], out


def build_palisade(half):
    """Palisade: 1 m breit (Godot x), 2 m hoch. Die Pfähle des Rohmodells stehen mit großen Lücken;
    sie werden zusammengeschoben, bis sie sich fast berühren (Querlatten passen sich an).
    half: nur x >= 0 (ein Arm von der Mitte zur Kante, für Ecken/Schrägen)."""
    ob = load("Pallisade.glb", True)
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    h = mx[2] - mn[2]
    # Pfähle finden: oberhalb der Latten (65–80 % Höhe) gibt es nur Pfähle
    band = co[(co[:, 2] > mn[2] + 0.65 * h) & (co[:, 2] < mn[2] + 0.8 * h), 0]
    xs = np.sort(band)
    cut = np.where(np.diff(xs) > 0.03)[0]
    posts = [(xs[0], xs[cut[0]] if len(cut) else xs[-1])]
    for i, c in enumerate(cut):
        posts.append((xs[c + 1], xs[cut[i + 1]] if i + 1 < len(cut) else xs[-1]))
    print("PALISADE posts", [(round(a, 3), round(b, 3)) for a, b in posts])
    gap = 0.008
    src, dst, x = [], [], 0.0
    for a, b in posts:
        if src:
            x += gap
        src += [a, b]
        dst += [x, x + (b - a)]
        x += b - a
    src, dst = np.array(src), np.array(dst)
    nx = np.interp(co[:, 0], src, dst)   # Lücken schrumpfen, Pfähle behalten ihre Breite
    nx[co[:, 0] < src[0]] = dst[0] - (src[0] - co[co[:, 0] < src[0], 0])   # Lattenenden außen verschieben
    nx[co[:, 0] > src[-1]] = dst[-1] + (co[co[:, 0] > src[-1], 0] - src[-1])
    span = dst[-1] - dst[0]
    k = 1.0 / span   # Pfahlreihe genau 1 m breit
    co[:, 0] = np.clip((nx - (dst[0] + dst[-1]) / 2) * k, -0.5, 0.5)
    co[:, 1] = (co[:, 1] - (mn[1] + mx[1]) / 2) * k
    co[:, 2] = (co[:, 2] - mn[2]) * 2.0 / h   # 2 m hoch
    ob.data.vertices.foreach_set("co", co.ravel())
    ob.data.update()
    if half:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(-0.172, 0, 0), plane_no=(-1, 0, 0), clear_outer=True)   # Mittelpfahl bleibt ganz (kein offener Schnitt)
        bm.to_mesh(ob.data)
        bm.free()
    ob.name = "PalisadeHalf" if half else "Palisade"
    decimate(ob, 2500 if half else 5000)
    shrink_textures([ob], 1024)
    return [ob], "palisade_half.glb" if half else "palisade.glb"


def build_simple_xy(src, w, verts, out, name):
    """Gleichmäßig skaliert, bis die größere Grundseite w Meter misst."""
    ob = load(src, True)
    co = co_of(ob)
    d = co.max(0) - co.min(0)
    k = w / max(d[0], d[1])
    fit_box(ob, d[0] * k, d[1] * k, d[2] * k)
    ob.name = name
    decimate(ob, verts)
    shrink_textures([ob], 1024)
    return [ob], out


def fit_box(ob, sx, sy, sz):
    """Grundfläche mittig, Boden auf 0, dann genau sx (Breite) x sy (Tiefe) x sz (Höhe) Meter."""
    co = co_of(ob)
    mn, mx = co.min(0), co.max(0)
    ob.data.transform(Matrix.Translation((-(mn[0] + mx[0]) / 2, -(mn[1] + mx[1]) / 2, -mn[2])))
    d = mx - mn
    ob.data.transform(Matrix.Diagonal((sx / d[0], sy / d[1], sz / d[2], 1.0)))


def build_box(src, sx, sy, sz, verts, out, name):
    ob = load(src, True)
    fit_box(ob, sx, sy, sz)
    ob.name = name
    decimate(ob, verts)
    shrink_textures([ob], 1024)
    return [ob], out


def build_well():
    ob = load("Brunnen.glb", True)
    co = co_of(ob)
    d = co.max(0) - co.min(0)
    k = 1.3 / max(d[0], d[1])   # passt auf ein Feld (etwas überstehend ist ok)
    fit_box(ob, d[0] * k, d[1] * k, d[2] * k)
    ob.name = "Well"
    decimate(ob, 6000)
    shrink_textures([ob], 1024)
    return [ob], "well.glb"


def build_merlon():
    """Zinnenkranz der Steinmauer mit Zinnen: nur die Seite zur Kamera (Rohmodell -Y = Godot +Z),
    Unterkante auf 0. Das Spiel setzt ihn je offene Kante der Wehrmauer oben auf (2 m)."""
    ob = load("Steinmauer_mit_Zinnen.glb", True)
    fit_box(ob, 1.0, 1.0, 2.0)
    co = co_of(ob)
    mid = co[(np.abs(co[:, 0]) < 0.2) & (np.abs(co[:, 1]) < 0.2)]
    top = mid[:, 2].max() - 0.03   # Oberkante der Mauer in der Mitte (dort gibt es keine Zinnen)
    print("MERLON top", top)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, top), plane_no=(0, 0, -1), clear_outer=True)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, -0.25, 0), plane_no=(0, 1, 0), clear_outer=True)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.transform(Matrix.Translation((0, 0, -top)))
    ob.name = "Merlon"
    decimate(ob, 2000)
    shrink_textures([ob], 1024)
    return [ob], "rampart_merlon.glb"


def build_small(src, longest, verts, out, name, tex=512):
    """Kleiner Gegenstand (Stock, Kiesel, Fisch): gleichmäßig auf longest Meter (längste Seite), Boden auf 0."""
    ob = load(src, True)
    co = co_of(ob)
    d = co.max(0) - co.min(0)
    k = longest / max(d)
    fit_box(ob, d[0] * k, d[1] * k, d[2] * k)
    ob.name = name
    decimate(ob, verts)
    shrink_textures([ob], tex)
    return [ob], out


def cut_faces(ob, lo, hi, name=None):
    """Alles im Kasten lo..hi (Rohmodell-Koordinaten) an den Kastenkanten aufschneiden und dann
    löschen (name=None) oder als eigenes Objekt abtrennen (Rückgabe)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for ax in range(3):
        for val, sgn in ((lo[ax], 1), (hi[ax], -1)):
            no = [0, 0, 0]
            no[ax] = sgn
            co = [0, 0, 0]
            co[ax] = val
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)
    inside = [f for f in bm.faces if all(lo[i] < f.calc_center_median()[i] < hi[i] for i in range(3))]
    if name is None:
        bmesh.ops.delete(bm, geom=inside, context='FACES')
        bm.to_mesh(ob.data)
        bm.free()
        return None
    for f in bm.faces:
        f.select = f in inside
    bm.to_mesh(ob.data)
    bm.free()
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_mode(type='FACE')
    bpy.ops.mesh.separate(type='SELECTED')
    bpy.ops.object.mode_set(mode='OBJECT')
    part = [o for o in bpy.context.selected_objects if o != ob][0]
    part.name = name
    return part


def build_door():
    """Holztor aus Tür.glb: Rahmen starr, Türblatt unter "Door" (Angel links, schwingt um Y).
    1 m breit, 2,1 m hoch, Vorderseite (Rohmodell -Y) wird Godot +Z."""
    ob = load("Tür.glb", True)
    leaf = cut_faces(ob, (-0.336, -1, -1), (0.336, 1, 0.815), "DoorLeaf")
    k = Matrix.Diagonal((1.0 / 0.98, 0.3 / 0.34, 2.1 / 1.9, 1.0))
    off = Matrix.Translation((0, 0, 0.95))
    for o in (ob, leaf):
        o.data.transform(off)
        o.data.transform(k)
    ob.name = "GateFrame"
    decimate(ob, 1500)
    decimate(leaf, 1500)
    shrink_textures([ob, leaf], 512)
    hinge = empty("Door", (-0.343, 0, 0))   # Angel an der Innenkante des linken Pfostens
    attach(leaf, hinge)
    return [ob, hinge, leaf], "gate_door.glb"


def build_cave_entrance():
    """Höhleneingang: Holzgalgen mit Mauerresten. Die Rückwand (Mauer hinter dem Rahmen, zwischen den
    Pfosten) fällt weg, damit man hindurchgehen kann. Pfostenabstand wird 3 m (so breit wie der Höhlengang).
    Rahmen bei z=0 (Godot), die Seitenmauern reichen nach hinten (Godot -Z) in den Gang."""
    ob = load("Höhleneingang.glb", True)
    cut_faces(ob, (-0.43, 0.22, -0.5), (0.43, 0.56, 0.05))
    co = co_of(ob)
    k = 3.0 / 0.98
    ob.data.transform(Matrix.Translation((0.0, 0.09, -co[:, 2].min())))
    ob.data.transform(Matrix.Scale(k, 4))
    ob.name = "CaveEntrance"
    decimate(ob, 5000)
    shrink_textures([ob], 1024)
    return [ob], "cave_entrance.glb"


def build_food_storage(level):
    src = ["Stufe_1_Lebensmittellager.glb", "Stufe_2_Lebensmiteellager.glb", "Stufe_3_Lebensmittellager.glb"][level - 1]
    return build_simple_xy(src, 2.0, [3000, 7000, 9000][level - 1], "food_storage%d.glb" % level, "FoodStorage%d" % level)


BUILD = {"stick": lambda: build_small("Stock.glb", 0.7, 400, "stick.glb", "Stick"),
         "arrow": lambda: build_small("Pfeil.glb", 0.6, 300, "arrow.glb", "Arrow", 256),
         "pebble": lambda: build_small("Kieselstein.glb", 0.26, 300, "pebble.glb", "Pebble"),
         "fish": lambda: build_small("Fisch.glb", 0.45, 800, "fish.glb", "Fish"),
         "stone_wall": lambda: build_box("Steinmauer.glb", 1.0, 1.0, 2.0, 4000, "stone_wall.glb", "StoneWall"),
         "rampart_merlon": build_merlon, "well": build_well,
         "storage1": lambda: build_simple_xy("Stufe1_Lagertruhe.glb", 2.0, 4000, "storage1.glb", "Storage1"),
         "storage2": lambda: build_simple_xy("Stufe2_Lagertruhe.glb", 2.0, 5000, "storage2.glb", "Storage2"),
         "storage3": lambda: build_simple_xy("Stufe3_Lagertruhe.glb", 2.0, 9000, "storage3.glb", "Storage3"),
         "palisade": lambda: build_palisade(False), "palisade_half": lambda: build_palisade(True),
         "hut": lambda: build_simple("Holzhütte.glb", 3.0, 9000, "hut.glb", "Hut"),   # 2x2 Felder, Tür vorn
         "oven": lambda: build_simple("Ofen.glb", 1.45, 8000, "oven.glb", "Oven"),   # Ofenloch vorn
         "workbench": lambda: build_simple("Werkbank.glb", 1.0, 5000, "workbench.glb", "Workbench"),
         "cannon": build_cannon, "catapult": build_catapult, "stall": build_stall, "campfire": build_campfire,
         "watchtower": build_watchtower, "ladder": build_ladder, "crossbow": build_crossbow,
         # neue Modelle (Dez. 8): Pflanzen, Pilz, Brunnen-Fundort, Tor, Munitionskiste, Lebensmittellager 1-3, Höhleneingang
         "glow_shroom": lambda: build_small("Pilz.glb", 1.0, 2500, "glow_shroom.glb", "GlowShroom", 256),
         "reed": lambda: build_small("Schilf.glb", 1.0, 120, "reed.glb", "Reed", 256),
         "lily": lambda: build_small("Seerosen.glb", 1.0, 600, "lily.glb", "Lily", 512),
         "old_well": lambda: build_simple_xy("Verlassener_Brunnen.glb", 3.0, 6000, "old_well.glb", "OldWell"),
         "ammo_box": lambda: build_small("Kleine_Munitionskiste.glb", 0.75, 1500, "ammo_box.glb", "AmmoBox"),
         "gate_door": build_door, "cave_entrance": build_cave_entrance,
         "food_storage1": lambda: build_food_storage(1), "food_storage2": lambda: build_food_storage(2),
         "food_storage3": lambda: build_food_storage(3)}
keys = list(BUILD) if ARGS[0] == "all" else ARGS[0].split(",")
folder = ARGS[1] if len(ARGS) > 1 else None
for key in keys:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs, file = BUILD[key]()
    if folder:
        render_check(objs, key, folder)
    export(objs, file)
print("PROPS DONE", keys)
