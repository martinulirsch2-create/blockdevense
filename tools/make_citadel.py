"""Endburg (citadel_model.glb) aus dem Meshy-Rohmodell (multi-image-to-3d nach 4 Bildern von citadel_template.py, Auftrag siehe Notiz).
Maße in Spielmetern wie castle_model.gd (x rechts, y hoch, z zum Tor), Ursprung = Mitte unten; Knochen, Banner und Stein eingefärbt, Tortreppe neu.
Aufruf: blender -b --factory-startup --python tools/make_citadel.py -- ROH.glb assets/models/citadel_model.glb"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh, numpy as np, bake_down as bd
SRC, OUT = sys.argv[sys.argv.index("--") + 1:]
LO, HI = np.array([-14.298, -13.0, -.121]), np.array([13.6, 13.6, 27.0])   # Umriss der Vorlage
ob = bd.load(SRC); me = ob.data
v = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", v); v = v.reshape(-1, 3)
v = (v - v.min(0)) / np.ptp(v, 0) * (HI - LO) + LO; me.vertices.foreach_set("co", v.astype(np.float32).ravel()); me.update()
bm = bmesh.new(); bm.from_mesh(me)
def weg(f):   # alles im Torweg außer Hofboden und Weg
    p = f.calc_center_median(); x, y, z = p.x, p.z, -p.y
    return abs(x) < 2.05 and 1.0 < z < 5.15 and .2 < y < (4.4 if z < 4.4 else 3.4) and not (abs(y - 2.2) < .12 and abs(f.normal.z) > .8)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if weg(f)], context="FACES"); 
def schaedel(f): p = f.calc_center_median(); return p.z > 4.62 and abs(p.x) < 4.2 and -p.y > 6.72   # grober Schädel über dem Tor: dort sitzt der Kopf der alten Totems (castle_model.gd)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if schaedel(f)], context="FACES")
bm.to_mesh(me); bm.free()
fine = ob.copy(); fine.data = me.copy(); bpy.context.collection.objects.link(fine)
bd.decimate(ob, 130000); ob.name = ob.data.name = "Burg"
def rauschen(n, zellen, seed):   # weiches Rauschen 0..1, n x n
    r = np.random.default_rng(seed).random((zellen + 1, zellen + 1)); q = np.linspace(0, zellen, n, endpoint=False); i = q.astype(int); f = q - i; f = f * f * (3 - 2 * f)
    a = r[i][:, i] * (1 - f) + r[i][:, i + 1] * f; b = r[i + 1][:, i] * (1 - f) + r[i + 1][:, i + 1] * f; return (a * (1 - f[:, None]) + b * f[:, None]).astype(np.float32)
def grade(p):
    n = int(len(p) ** .5); r = sum(rauschen(n, z, z) * g for z, g in ((60, .3), (220, .3), (800, .4))).reshape(-1, 1); L = p.mean(1, keepdims=True); mx, mn = p.max(1, keepdims=True), p.min(1, keepdims=True); s = mx - mn
    bein = np.clip((L - .62) / .12, 0, 1) * np.clip((.22 - s) / .08, 0, 1); rot = np.clip((p[:, :1] - p[:, 1:2] - .3) / .15, 0, 1) * np.clip((.35 - (p[:, 1:2] - p[:, 2:3])) / .1, 0, 1)
    knochen = np.array([.74, .65, .47], np.float32) * (.62 + .42 * r); tuch = np.array([.40, .045, .035], np.float32) * (.45 + 1.0 * r)
    stein = p * np.array([1.25, 1.15, 1.07], np.float32) * (.8 + .45 * r)
    q = stein * (1 - bein) + knochen * bein; return (q * (1 - rot) + tuch * rot).astype(np.float32)
bd.bake(fine, ob, 4096, .12, "citadel_normal")
bd.colour(ob, grade, "citadel_color")
N = 10; boxes = [((-2.35, 2.35), (0, .1 + 2.1 * (i + 1) / N), (2.3, 5.4 - 3.0 * i / N)) for i in range(N)]
boxes += [((s * 2.7 - .4, s * 2.7 + .4), (0, 2.21), (2.3, 5.2)) for s in (-1, 1)] + [((-2.5, 2.5), (0, .08), (5.0, 7.0)), ((-2.35, 2.35), (1.9, 2.21), (.9, 2.35))]
vs, fs = [], []
for bx, by, bz in boxes:
    n = len(vs); vs += [(x, -z, y) for x in bx for y in by for z in bz]
    fs += [tuple(n + i for i in f) for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))]
um = bpy.data.meshes.new("treppe"); um.from_pydata(vs, [], fs); um.update()
mb = bmesh.new(); mb.from_mesh(um); bmesh.ops.recalc_face_normals(mb, faces=mb.faces); mb.to_mesh(um); mb.free()
um.materials.append(bd.tile_material(ob, 0, 1.5, 2.0, "citadel_floor", top=9.0)); bd.box_uv(um, 2.0, ob.data.uv_layers.active.name)
uo = bpy.data.objects.new("treppe", um); bpy.context.collection.objects.link(uo)
bpy.ops.object.select_all(action="DESELECT"); uo.select_set(True); ob.select_set(True); bpy.context.view_layer.objects.active = ob
bpy.ops.object.join(); bd.export(ob, OUT)
