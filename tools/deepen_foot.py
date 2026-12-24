"""Äußeren Fuß eines Burgmodells nach unten verlängern, damit Mauern und Stacheln auf unebenem Boden nicht schweben.
blender -b --factory-startup --python tools/deepen_foot.py -- <quelle.glb> <ziel.glb> <ab Abstand von der Mitte> <Tiefe>"""
import bpy, sys
A = sys.argv[sys.argv.index('--') + 1:]; R, T = float(A[2]), float(A[3])
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=A[0], merge_vertices=False)
n = 0
for o in bpy.data.objects:
    if o.type != 'MESH': continue
    z0 = min((o.matrix_world @ v.co).z for v in o.data.vertices)
    for v in o.data.vertices:
        w = o.matrix_world @ v.co
        if w.z < .3 and max(abs(w.x), w.y) > R and w.y > -6.4 and z0 < .3:   # nicht vorn: Rampe und Tor
            w.z -= T; v.co = o.matrix_world.inverted() @ w; n += 1
print('FUSS Punkte', n)
bpy.ops.export_scene.gltf(filepath=A[1], export_format='GLB', export_image_format='AUTO')
