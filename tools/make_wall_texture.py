# Durchgehendes Mauerwerk aus dem Steinmauer-Modell: Fassaden senkrecht abnehmen, die Steinlagen versetzt zu einer
# kachelbaren Fläche (4 m x 2 m) zusammensetzen, dazu glatter Stein für die Krone (1 m x 1 m).
# blender -b --python tools/make_wall_texture.py -- assets/models/stone_wall.glb <Ordner für Zwischenbilder> assets/textures
import bpy, sys, math, os
import numpy as np
src, tmp, out = (os.path.abspath(p) for p in sys.argv[-3:])
VIEWS = {'front': ((0, -3, 1), (math.pi / 2, 0, 0)), 'back': ((0, 3, 1), (math.pi / 2, 0, math.pi)),
         'right': ((3, 0, 1), (math.pi / 2, 0, math.pi / 2)), 'left': ((-3, 0, 1), (math.pi / 2, 0, -math.pi / 2)), 'top': ((0, 0, 5), (0, 0, 0))}
# Achsen je Ansicht: rechts, oben, heraus
AX = {'front': ((1, 0, 0), (0, 0, 1), (0, -1, 0)), 'back': ((-1, 0, 0), (0, 0, 1), (0, 1, 0)), 'right': ((0, 1, 0), (0, 0, 1), (1, 0, 0)),
      'left': ((0, -1, 0), (0, 0, 1), (-1, 0, 0)), 'top': ((1, 0, 0), (0, 1, 0), (0, 0, 1))}


def bake():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    sc = bpy.context.scene
    ob = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    nt = ob.data.materials[0].node_tree
    bs = [n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'][0]
    mo = [n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL'][0]
    em = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(em.outputs[0], mo.inputs['Surface'])
    geo = nt.nodes.new('ShaderNodeNewGeometry')
    socks = {'col': bs.inputs['Base Color'].links[0].from_socket, 'nor': bs.inputs['Normal'].links[0].from_socket, 'pos': geo.outputs['Position']}
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 4
    sc.cycles.use_denoising = False
    sc.render.film_transparent = True
    cam = bpy.data.objects.new('C', bpy.data.cameras.new('C'))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = 'ORTHO'
    sc.render.image_settings.file_format = 'OPEN_EXR'
    sc.render.image_settings.color_depth = '32'
    for v, (loc, rot) in VIEWS.items():
        cam.location = loc
        cam.rotation_euler = rot
        sc.render.resolution_x = 512
        sc.render.resolution_y = 512 if v == 'top' else 1024
        cam.data.ortho_scale = 1.0 if v == 'top' else 2.0
        for k, s in socks.items():
            for l in list(em.inputs['Color'].links):
                nt.links.remove(l)
            nt.links.new(s, em.inputs['Color'])
            sc.render.filepath = f"{tmp}/{v}_{k}.exr"
            bpy.ops.render.render(write_still=True)


def load(n):
    i = bpy.data.images.load(f"{tmp}/{n}.exr", check_existing=False)
    i.colorspace_settings.name = 'Non-Color'
    w, h = i.size
    a = np.empty(w * h * 4, np.float32)
    i.pixels.foreach_get(a)
    return a.reshape(h, w, 4)[..., :3]   # Zeile 0 = unten


def save(name, a):
    h, w, c = a.shape
    i = bpy.data.images.new(name, w, h, alpha=c == 4)
    i.colorspace_settings.name = 'Non-Color'
    i.alpha_mode = 'CHANNEL_PACKED'
    b = np.ones((h, w, 4), np.float32)
    b[..., :c] = a
    i.pixels.foreach_set(np.clip(b, 0, 1).ravel())
    i.filepath_raw = f"{out}/{name}.png"
    i.file_format = 'PNG'
    i.save()


def resize(a, h, w):
    y = (np.arange(h) + .5) / h * a.shape[0] - .5
    x = (np.arange(w) + .5) / w * a.shape[1] - .5
    y0 = np.clip(np.floor(y).astype(int), 0, a.shape[0] - 2)
    x0 = np.clip(np.floor(x).astype(int), 0, a.shape[1] - 2)
    fy = np.clip(y - y0, 0, 1)[:, None, None]
    fx = np.clip(x - x0, 0, 1)[None, :, None]
    return (a[y0][:, x0] * (1 - fx) + a[y0][:, x0 + 1] * fx) * (1 - fy) + (a[y0 + 1][:, x0] * (1 - fx) + a[y0 + 1][:, x0 + 1] * fx) * fy


def noise(h, w, n, rng):   # kachelbares weiches Rauschen
    g = rng.random((max(1, h // n), max(1, w // n)))
    y = np.arange(h) / n
    x = np.arange(w) / n
    y0, x0 = y.astype(int), x.astype(int)
    fy, fx = y - y0, x - x0
    fy = (fy * fy * (3 - 2 * fy))[:, None]
    fx = (fx * fx * (3 - 2 * fx))[None]
    a = lambda i, j: g[(y0 + i) % g.shape[0]][:, (x0 + j) % g.shape[1]]
    return (a(0, 0) * (1 - fx) + a(0, 1) * fx) * (1 - fy) + (a(1, 0) * (1 - fx) + a(1, 1) * fx) * fy


def tangent(n, v):
    r, u, o = (np.array(x, np.float32) for x in AX[v])
    return np.stack([n @ r, n @ u, n @ o], -1)


os.makedirs(tmp, exist_ok=True)
os.makedirs(out, exist_ok=True)
bake()
rng = np.random.default_rng(11)
PX = 512
CUTS = [.218, .422, .631, .833, 1.039, 1.241, 1.443]   # Mitten der waagrechten Fugen (m): sechs volle Lagen
strips = []
for v in ('front', 'right', 'back', 'left'):
    col, nor, pos = load(v + '_col'), tangent(load(v + '_nor'), v), load(v + '_pos')
    dep = pos @ np.array(AX[v][2], np.float32)
    x0, x1 = (27, 485)
    lo, hi = np.percentile(dep[110:730, x0:x1], (4, 70))
    ht = np.clip((dep - lo) / (hi - lo), 0, 1)[..., None]
    full = np.concatenate([np.clip(col, 0, 1) ** (1 / 2.2), nor, ht], -1)
    for i in range(6):
        strips.append(resize(full[int(CUTS[i] * PX):int(CUTS[i + 1] * PX), x0:x1], PX // 4, PX))
# Mörtelfarbe: tiefste Stellen
allp = np.concatenate([s.reshape(-1, 7) for s in strips])
low = allp[allp[:, 6] < 0.12]
bright = low[low[:, :3].mean(1) > np.percentile(low[:, :3].mean(1), 55)]
mortar = np.median(bright[:, :3], 0)
print("MORTAR", mortar)
W, H = PX * 4, PX * 2
img = np.zeros((H, W, 7), np.float32)
order = []
pool = list(rng.permutation(24)) + list(rng.permutation(24))[:8]
for r in range(8):
    row = []
    while len(row) < 4:
        for k, s in enumerate(pool):   # nicht zweimal dieselbe Lage (vorn und hinten sind fast gleich) in einer Reihe
            if all(s % 12 != q % 12 for q in row) and not (order and s % 12 in [q % 12 for q in order[-1]]):
                break
        row.append(pool.pop(k))
    order.append(row)
    band = np.concatenate([strips[s] for s in row], 1)
    # senkrechte Fuge an den Stoßstellen
    h = band.shape[0]
    x = np.arange(W)
    wob = (noise(h, 64, 16, rng)[:, :4] - .5) * 12
    grit = noise(h, W, 2, rng) * .5 + noise(h, W, 8, rng) * .5
    for b in range(4):
        d = np.abs((x[None] - b * PX - wob[:, b:b + 1] + W / 2) % W - W / 2)
        m = np.clip(1 - (d - 5) / 8, 0, 1) ** 1.0
        m = (m * m * (3 - 2 * m))[..., None]
        band[..., :3] = band[..., :3] * (1 - m) + mortar * (0.8 + 0.36 * grit[..., None]) * m
        sgn = np.sign((x[None] - b * PX - wob[:, b:b + 1] + W / 2) % W - W / 2)
        edge = np.clip(1 - np.abs(d - 10) / 7, 0, 1) * .5
        band[..., 3] = band[..., 3] * (1 - m[..., 0]) - sgn * edge
        band[..., 4] *= (1 - m[..., 0])
        band[..., 6:7] *= 1 - m
    img[r * h:(r + 1) * h] = np.roll(band, int(rng.integers(0, PX)) + r * 97, 1)
for r in range(8):   # Lagenfuge weich überblenden
    for d in range(-4, 4):
        y = r * (PX // 4) + d
        k = (1 - abs(d + .5) / 4.5) * .5
        img[y % H] = img[y % H] * (1 - k) + img[(2 * r * (PX // 4) - 1 - y) % H] * k
n = img[..., 3:6]
n[..., 2] = np.maximum(n[..., 2], .25)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
save('wall_stone', np.concatenate([img[..., :3], img[..., 6:7]], -1))
save('wall_stone_n', n * .5 + .5)
# Krone: Mitte der Abdeckplatte, kachelbar überblendet
c = np.concatenate([np.clip(load('top_col'), 0, 1) ** (1 / 2.2), tangent(load('top_nor'), 'top')], -1)[30:482, 30:482]
c[..., :3] -= (resize(resize(c[..., :3], 4, 4), 452, 452) - c[..., :3].mean((0, 1)))   # große Flecken glätten
p, f = 384, 68
t = c[:p, :p].copy()
k = np.linspace(0, 1, f)[:, None, None]
k = k * k * (3 - 2 * k)
a = c[:p, :].copy()
a[:f] = c[p:p + f, :] * (1 - k) + c[:f, :] * k
t = a[:, :p].copy()
k2 = k.transpose(1, 0, 2)
t[:, :f] = a[:, p:p + f] * (1 - k2) + a[:, :f] * k2
t = resize(t, 512, 512)
nn = t[..., 3:6]
nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
save('wall_cap', t[..., :3])
save('wall_cap_n', nn * .5 + .5)
