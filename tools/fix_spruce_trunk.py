# Fichte: kantigen, löchrigen Stamm mit Splitter-"Stacheln" durch einen glatten, runden Stamm ersetzen.
# Rindenflächen (nicht grün im Atlas) nah an der Stammachse fliegen raus, dafür kommt ein Kegelstumpf
# mit 20 Seiten und Wurzelanlauf hinein. Die UV zeigt auf eine Rindenstelle des Atlas
# (tree_bark.gdshader legt dort die kachelbare Rinde darüber).
# Aufruf: blender -b --factory-startup -P tools/fix_spruce_trunk.py -- <Quelle.glb> <Ziel.glb>
import bpy, bmesh, sys, math
from mathutils import Vector

A = sys.argv[sys.argv.index("--") + 1:]
SRC, DST = A[0], A[1]
SEG = 20

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC, merge_vertices=True)
ob = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
img = ob.data.materials[0].node_tree.nodes["Image Texture"].image if "Image Texture" in ob.data.materials[0].node_tree.nodes else \
    next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type == 'TEX_IMAGE')
W, H = img.size
px = img.pixels[:]

def col(uv):
    x = min(W - 1, max(0, int(uv.x % 1.0 * W)))
    y = min(H - 1, max(0, int(uv.y % 1.0 * H)))
    i = (y * W + x) * 4
    return px[i], px[i + 1], px[i + 2]

bm = bmesh.new()
bm.from_mesh(ob.data)
uvl = bm.loops.layers.uv.active
zmin = min(v.co.z for v in bm.verts)
zmax = max(v.co.z for v in bm.verts)
h = zmax - zmin
info = []
for f in bm.faces:
    uv = sum((l[uvl].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    r, g, b = col(uv)
    bark = g - max(r, b) < 0.03
    info.append((f, bark, f.calc_center_median(), uv))
band = [c for f, bark, c, uv in info if bark and zmin + h * 0.01 < c.z < zmin + h * 0.07]
mid = sum((Vector((c.x, c.y)) for c in band), Vector((0, 0))) / max(1, len(band))
ds = sorted((Vector((c.x, c.y)) - mid).length for c in band)
r0 = min(ds[int(len(ds) * 0.5)], h * 0.03) if ds else h * 0.02
print('DS', [round(x, 3) for x in ds[::max(1, len(ds) // 12)]])
print("TRUNK mid", mid, "r", r0, "h", h, "bark band faces", len(band))
top = zmin + h * 0.93
kill = [f for f, bark, c, uv in info if bark and c.z < top and ((Vector((c.x, c.y)) - mid).length < r0 * 2.2 or (c.z < zmin + h * 0.04 and (Vector((c.x, c.y)) - mid).length < r0 * 6.0))]
bark_uv = [uv for f, bark, c, uv in info if f in set(kill)]
buv = bark_uv[len(bark_uv) // 2] if bark_uv else Vector((0.5, 0.5))
bmesh.ops.delete(bm, geom=kill, context='FACES')
print("REMOVED", len(kill))

# neuer Stamm: Ringe von unten (Wurzelanlauf) bis kurz unter die Spitze
rings = []
n_r = 26
for k in range(n_r + 1):
    t = k / n_r
    z = zmin - h * 0.01 + t * (top - zmin)
    rad = r0 * 1.15 * (1.0 - t) ** 0.85 + r0 * 0.08
    rad *= 1.0 + 0.9 * math.exp(-t * 28.0)   # Anlauf am Boden
    ring = []
    for s in range(SEG):
        a = s / SEG * math.tau
        ring.append(bm.verts.new((mid.x + math.cos(a) * rad, mid.y + math.sin(a) * rad, z)))
    rings.append(ring)
tip = bm.verts.new((mid.x, mid.y, top + h * 0.02))
for k in range(n_r):
    for s in range(SEG):
        a, b2 = rings[k][s], rings[k][(s + 1) % SEG]
        c, d = rings[k + 1][(s + 1) % SEG], rings[k + 1][s]
        f = bm.faces.new((a, b2, c, d))
        f.smooth = True
        for l in f.loops:
            l[uvl].uv = buv
for s in range(SEG):
    f = bm.faces.new((rings[-1][s], rings[-1][(s + 1) % SEG], tip))
    f.smooth = True
    for l in f.loops:
        l[uvl].uv = buv
bm.to_mesh(ob.data)
bm.free()
ob.data.update()
bpy.ops.export_scene.gltf(filepath=DST, export_format='GLB', use_selection=True, export_yup=True, export_image_format='AUTO')
print("DONE", DST)
