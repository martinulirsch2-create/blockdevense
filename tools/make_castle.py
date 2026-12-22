"""Burg (castle_model.glb) aus dem Meshy-Rohmodell (Auftrag 01a29ea9-cffd-76cd-a651-49e730e7ba96, nach Burg.glb als Vorlage):
Tortreppe neu (Meshy hatte sie falsch herum gebaut), Stein abgedunkelt, 2,8 Mio. -> 130 000 Dreiecke, feine Formen in der Normalkarte. Maße im Spiel: scripts/castle_model.gd
Aufruf: blender -b --factory-startup --python tools/make_castle.py -- ROH.glb assets/models/castle_model.glb"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh, numpy as np, bake_down as bd
SRC, OUT = sys.argv[sys.argv.index("--") + 1:]
ob = bd.load(SRC)
# Umrechnung wie in castle_model.gd: Spielmeter bei 26 m Breite, x rechts, y hoch, z zum Tor
v = np.array([v.co for v in ob.data.vertices]); lo, hi = v.min(0), v.max(0); K = 26 / max(hi[:2] - lo[:2]); C = (lo + hi) / 2
bm = bmesh.new(); bm.from_mesh(ob.data)
def holz(f):   # Holztreppe im Tor: alles im Torweg außer Hofboden und Weg
    p = f.calc_center_median(); x, y, z = (p.x - C[0]) * K, (p.z - lo[2]) * K, (C[1] - p.y) * K
    return abs(x) < 2.05 and 1.2 < z < 5.15 and y > .2 and not (abs(y - 2.2) < .1 and abs(f.normal.z) > .8)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if holz(f)], context="FACES"); bm.to_mesh(ob.data); bm.free()
fine = ob.copy(); fine.data = ob.data.copy(); bd.bpy.context.collection.objects.link(fine)
bd.decimate(ob, 130000)
ob.name = ob.data.name = "Burg"
def grade(p):   # fast weißer Kalkstein -> grauer Stein; Dach und Holz bleiben
    L = p.mean(1, keepdims=True); grey = np.clip(1 - (p.max(1, keepdims=True) - p.min(1, keepdims=True) - .06) / .06, 0, 1) * np.clip((L - .3) / .15, 0, 1)
    return p * (1 - grey * (1 - np.array([.70, .685, .66], np.float32)))
bd.bake(fine, ob, 4096, .008, "castle_normal")
bd.colour(ob, grade, "castle_color")
# Steintreppe vom Tor (z 5,4, Höhe 0,1) in den Hof (z 2,4, Höhe 2,2), seitlich zugemauert; die Lauframpe dazu steht in castle_model.gd
N = 10; boxes = [((-2.35, 2.35), (0, .1 + 2.1 * (i + 1) / N), (2.3, 5.4 - 3.0 * i / N)) for i in range(N)]
boxes += [((s * 2.7 - .4, s * 2.7 + .4), (0, 2.21), (2.3, 5.2)) for s in (-1, 1)] + [((-2.5, 2.5), (0, .08), (5.0, 7.0)), ((-2.35, 2.35), (1.9, 2.21), (.9, 2.35))]
vs, fs = [], []
for bx, by, bz in boxes:
    n = len(vs); vs += [(x / K + C[0], C[1] - z / K, y / K + lo[2]) for x in bx for y in by for z in bz]
    fs += [tuple(n + i for i in f) for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))]
um = bpy.data.meshes.new("treppe"); um.from_pydata(vs, [], fs); um.update()
mb = bmesh.new(); mb.from_mesh(um); bmesh.ops.recalc_face_normals(mb, faces=mb.faces); mb.to_mesh(um); mb.free()
um.materials.append(bd.tile_material(ob, C[0], C[1] + 1.5 / K, 2.0 / K, "castle_floor")); bd.box_uv(um, 2.0 / K, ob.data.uv_layers.active.name)
uo = bpy.data.objects.new("treppe", um); bpy.context.collection.objects.link(uo)
bpy.ops.object.select_all(action="DESELECT"); uo.select_set(True); ob.select_set(True); bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
bd.export(ob, OUT)
