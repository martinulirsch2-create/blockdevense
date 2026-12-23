"""Macht den Weg hinter dem Torbogen der Pyramide frei (4 m hoch wie der Gang innen): schneidet in pyramid_game.glb Sicht- und Kollisionsnetz auf.
Aufruf: blender -b --factory-startup --python tools/open_pyramid_door.py -- assets/models/pyramid_game.glb ZIEL.glb   (einmal gelaufen, Dez. 23)"""
import bpy, bmesh, sys
a, b = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=a)
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
    M = o.matrix_world; bm = bmesh.new(); bm.from_mesh(o.data); R = 4.05 if o.name.startswith("Pyr") else 4.3; hx = 1.5
    for co, no in (((hx, 0, 0), (1, 0, 0)), ((-hx, 0, 0), (1, 0, 0)), ((0, 0, R), (0, 0, 1)), ((0, -19.6, 0), (0, 1, 0))):   # an den Kanten glatt schneiden
        g = [f for f in bm.faces if all(abs((M @ v.co).x) < 5 and (M @ v.co).z < 9 and -24 < (M @ v.co).y < -6 for v in f.verts)]
        g = list({e for f in g for e in f.edges} | {v for f in g for v in f.verts} | set(g)); inv = M.inverted()
        bmesh.ops.bisect_plane(bm, geom=g, plane_co=inv @ __import__("mathutils").Vector(co), plane_no=(inv.to_3x3() @ __import__("mathutils").Vector(no)).normalized(), dist=1e-5)
    weg = [f for f in bm.faces if (lambda p: abs(p.x) < hx and .12 < p.z < R and -19.6 < p.y < -7.2)(M @ f.calc_center_median())]
    if o.name.startswith("Col"): weg += [f for f in bm.faces if f not in weg and (lambda p: abs(p.x) < 1.15 and .12 < p.z < R and -22 < p.y <= -19.6)(M @ f.calc_center_median())]
    print("SCHNITT", o.name, len(weg)); bmesh.ops.delete(bm, geom=weg, context="FACES"); bm.to_mesh(o.data); bm.free()
bpy.ops.object.select_all(action="SELECT"); bpy.ops.export_scene.gltf(filepath=b, export_format="GLB", use_selection=True, export_image_format="AUTO", export_yup=True)
