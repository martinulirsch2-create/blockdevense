# Birke spieltauglich machen, ohne die Blätter zu zerdrücken:
#  - Stamm/Äste (helle/dunkle Rinde) behutsam vereinfachen,
#  - aus dem echten Laub des Originals ein Stück als Textur mit Transparenz rendern (Laubkarte),
#  - die Krone aus vielen kleinen Laubkarten aufbauen – genau dort, wo im Original Blätter sitzen.
# Aufruf: blender --background --factory-startup --python tools/make_birch.py -- [Quelle] [Ausgabe] [Karten] [Stamm-Dreiecke]
import bpy, bmesh, sys, math, colorsys, random
import numpy as np
from mathutils import Vector, Matrix

MD = "C:/Users/marti/Documents/blockdevense/assets/models/"
A = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = A[0] if len(A) > 0 else "Birke"
OUT = A[1] if len(A) > 1 else "birke"
CARDS = int(A[2]) if len(A) > 2 else 5000
BARK_TRIS = int(A[3]) if len(A) > 3 else 8000
CARD_PX = 512
DEPTH = float(A[4]) if len(A) > 4 else 0.12   # Dicke der Laubschicht für die Karte (Anteil von box)
SIZE = float(A[5]) if len(A) > 5 else 0.055   # Kartengröße (Anteil der Baumhöhe)
random.seed(7)
rng = np.random.default_rng(7)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=MD + SRC + ".glb", merge_vertices=True)
src = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = src
for o in bpy.data.objects:
    o.select_set(o == src)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = src.data
mat = me.materials[0]
img = next(n.image for n in mat.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image and n.image.name == "Image_0")
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)

# --- Flächen nach Texturfarbe einteilen: grün = Laub, sonst Rinde ---
uv = me.uv_layers.active.data
nf = len(me.polygons)
cu = np.zeros((nf, 2), np.float32)
for p in me.polygons:
    s = Vector((0, 0))
    for li in p.loop_indices:
        s += uv[li].uv
    cu[p.index] = s / len(p.loop_indices)
xs = np.clip((cu[:, 0] % 1.0) * (W - 1), 0, W - 1).astype(int)
ys = np.clip((cu[:, 1] % 1.0) * (H - 1), 0, H - 1).astype(int)
col = px[ys, xs, :3]
r, g, b = col[:, 0], col[:, 1], col[:, 2]
mx, mn = col.max(1), col.min(1)
sat = (mx - mn) / np.maximum(mx, 1e-4)
leaf = (g >= r * 0.92) & (g > b * 1.08) & (sat > 0.18)
print("BIRCH faces", nf, "leaf", int(leaf.sum()), "bark", int((~leaf).sum()))

zs = np.array([v.co.z for v in me.vertices])
z0, z1 = zs.min(), zs.max()
HT = z1 - z0


def split(mask, name):
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not mask[f.index]], context='FACES')
    m2 = bpy.data.meshes.new(name)
    bm.to_mesh(m2)
    bm.free()
    m2.materials.append(mat)   # to_mesh nimmt die Materialliste nicht mit
    ob = bpy.data.objects.new(name, m2)
    bpy.context.scene.collection.objects.link(ob)
    return ob


bark = split(~leaf, "Bark")
leaves = split(leaf, "LeafSrc")
src.hide_render = True
src.hide_viewport = True

# --- Laubkarte: ein Kronenstück von vorne, ohne Licht, mit durchsichtigem Hintergrund ---
lc = np.array([v.co[:] for v in leaves.data.vertices])
# ein dichtes Stück am vorderen Kronenrand suchen
front = lc[lc[:, 1] < np.percentile(lc[:, 1], 25)]
cen = np.median(front, axis=0)
box = HT * 0.10
patch = split(leaf, "Patch")
bm = bmesh.new()
bm.from_mesh(patch.data)
bm.faces.ensure_lookup_table()
far = [f for f in bm.faces if abs(f.calc_center_median().x - cen[0]) > box * 0.75 or abs(f.calc_center_median().z - cen[2]) > box * 0.75
       or abs(f.calc_center_median().y - cen[1]) > box * DEPTH]   # nur eine dünne Schicht: einzelne Zweige mit Lücken
bmesh.ops.delete(bm, geom=far, context='FACES')
bm.to_mesh(patch.data)
bm.free()
for o in (bark, leaves):
    o.hide_render = True
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'FLAT'
sc.display.shading.color_type = 'TEXTURE'
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = CARD_PX
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGBA'
sc.view_settings.view_transform = 'Standard'
cd = bpy.data.cameras.new("cardcam")
cd.type = 'ORTHO'
cd.ortho_scale = box * 1.5
cam = bpy.data.objects.new("cardcam", cd)
sc.collection.objects.link(cam)
sc.camera = cam
cam.location = (cen[0], cen[1] - 5, cen[2])
cam.rotation_euler = (math.pi / 2, 0, 0)
card_path = bpy.app.tempdir + "baum_%s_laub.png" % OUT   # steckt danach im GLB
sc.render.filepath = card_path
bpy.ops.render.render(write_still=True)
patch.hide_render = True
# Ränder der Karte weich ausblenden (keine harte Kante, wo das Stück abgeschnitten wurde)
ci = bpy.data.images.load(card_path)
cp = np.array(ci.pixels[:], dtype=np.float32).reshape(CARD_PX, CARD_PX, 4)
yy, xx = np.mgrid[0:CARD_PX, 0:CARD_PX] / (CARD_PX - 1) * 2 - 1
fade = np.clip((1.0 - np.hypot(xx, yy)) / 0.2, 0, 1)
cp[:, :, 3] *= fade
# Farbe unter durchsichtigen Stellen ausdehnen (sonst dunkle Säume beim Filtern)
a = cp[:, :, 3] > 0.5
mean = cp[a, :3].mean(0) if a.any() else np.array([0.3, 0.45, 0.2])
cp[~a, :3] = mean
ci.pixels[:] = cp.ravel()
ci.save()
print("BIRCH card", card_path, "cover %.2f" % a.mean())

# --- Stamm vereinfachen ---
bt = sum(len(p.vertices) - 2 for p in bark.data.polygons)
bpy.context.view_layer.objects.active = bark
for o in bpy.data.objects:
    o.select_set(o == bark)
m = bark.modifiers.new("Dec", 'DECIMATE')
m.ratio = min(1.0, BARK_TRIS / max(1, bt))
bpy.ops.object.modifier_apply(modifier="Dec")
print("BIRCH bark", bt, "->", sum(len(p.vertices) - 2 for p in bark.data.polygons))
for im in bpy.data.images:   # Rindentextur höchstens 1024
    if im.size[0] > 1024:
        im.scale(1024, 1024)
        im.pack()

# --- Laubkarten: Plätze flächengewichtet aus dem Original-Laub ---
lp = leaves.data
areas = np.array([p.area for p in lp.polygons])
cents = np.array([p.center[:] for p in lp.polygons])
pick = rng.choice(len(areas), size=CARDS, p=areas / areas.sum())
crown_c = np.array([0.0, 0.0, np.average(cents[:, 2], weights=areas)])
size = HT * SIZE
bm = bmesh.new()
uvl = bm.loops.layers.uv.new("UVMap")
for i in pick:
    c = Vector(cents[i] + rng.normal(0, size * 0.12, 3))
    out = Vector(cents[i] - crown_c)
    out.z *= 0.5
    out = out.normalized() if out.length > 1e-4 else Vector((0, -1, 0))
    # Karten stehen aufrecht (Zweige im Laubbild hängen nach unten), blicken grob nach außen
    yaw = math.atan2(out.y, out.x) + rng.normal(0, 0.6)
    nrm = Vector((math.cos(yaw), math.sin(yaw), rng.normal(0, 0.15))).normalized()
    t = Vector((0, 0, 1)).cross(nrm).normalized()
    bvec = nrm.cross(t).normalized()
    tilt = rng.normal(0, 0.12)   # leicht schief, nicht alle gleich
    t, bvec = t * math.cos(tilt) + bvec * math.sin(tilt), bvec * math.cos(tilt) - t * math.sin(tilt)
    s = size * rng.uniform(0.75, 1.25)
    corners = [c - t * s - bvec * s, c + t * s - bvec * s, c + t * s + bvec * s, c - t * s + bvec * s]
    vs = [bm.verts.new(p) for p in corners]
    f = bm.faces.new(vs)
    for lo, u in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
        lo[uvl].uv = u
cards_me = bpy.data.meshes.new("Leaves")
bm.to_mesh(cards_me)
bm.free()
cards = bpy.data.objects.new("Leaves", cards_me)
sc.collection.objects.link(cards)
# Laub-Normalen zeigen von der Kronenmitte weg: die Krone wird wie ein Ganzes beleuchtet, nicht Karte für Karte
cn = []
for lo in cards_me.loops:
    v = cards_me.vertices[lo.vertex_index].co - Vector(crown_c)
    v.z *= 0.7
    cn.append(v.normalized())
cards_me.normals_split_custom_set(cn)

lm = bpy.data.materials.new("Leaf")
lm.use_nodes = True
nt = lm.node_tree
bsdf = nt.nodes["Principled BSDF"]
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = bpy.data.images.load(card_path)
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
bsdf.inputs["Roughness"].default_value = 0.9
lm.blend_method = 'CLIP' if hasattr(lm, "blend_method") else None
cards_me.materials.append(lm)

for o in list(bpy.data.objects):
    if o not in (bark, cards):
        bpy.data.objects.remove(o, do_unlink=True)
for o in (bark, cards):
    o.select_set(True)
    o.hide_render = False
bpy.context.view_layer.objects.active = bark
bpy.ops.object.join()
tot = sum(len(p.vertices) - 2 for p in bark.data.polygons)
bpy.ops.export_scene.gltf(filepath=MD + "baum_%s.glb" % OUT, export_format='GLB', use_selection=True, export_yup=True,
                          export_image_format='AUTO')
print("BIRCH DONE tris", tot)
