"""Farbtextur eines Modells an den Rest der Welt angleichen: blaustichige Steine grau, grelle Rot-/Gelbtöne gedeckter, Dunkles heller.
blender -b --factory-startup --python tools/grade_texture.py -- <quelle.glb> <ziel.glb> <gamma> [grell 0..1]   (nur einmal je Modell anwenden)"""
import bpy, sys, numpy as np
A = sys.argv[sys.argv.index('--') + 1:]; G = float(A[2]); K = float(A[3]) if len(A) > 3 else 1.
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=A[0], merge_vertices=False)
S = lambda a, b, t: np.clip((t - a) / (b - a), 0, 1)
done = set()
for m in bpy.data.materials:
    b = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None) if m.use_nodes else None
    if not b or not b.inputs['Base Color'].links: continue
    n = b.inputs['Base Color'].links[0].from_node
    while n.type != 'TEX_IMAGE': n = next(i.links[0].from_node for i in n.inputs if i.links)
    im = n.image
    if im.name in done: continue
    done.add(im.name); p = np.empty(len(im.pixels), np.float32); im.pixels.foreach_get(p); p = p.reshape(-1, 4); c = p[:, :3]
    v = c.max(1, keepdims=True); c = c * (np.maximum(v, 1e-4) ** (G - 1)); l = c @ np.array((.3, .59, .11), np.float32)[:, None]
    r, g, bl = c[:, :1], c[:, 1:2], c[:, 2:]
    blue = S(.0, .05, bl - r)                                              # kühler als grau
    c = c * (1 - blue) + (l * np.array((1.03, 1., .94)) * .8 + c * .2) * blue
    sat = (c.max(1, keepdims=True) - c.min(1, keepdims=True)) / np.maximum(c.max(1, keepdims=True), 1e-4)
    hot = S(.5, .8, sat) * S(.3, .5, c.max(1, keepdims=True)) * K          # grell: hell und satt
    c = c * (1 - hot) + (l * .42 + c * .5) * np.array((1., .97, .92)) * hot
    red = S(.12, .3, c[:, :1] - c[:, 1:2]) * S(.1, .0, np.abs(c[:, 1:2] - c[:, 2:]))   # reines Rot -> gebrannter Ziegel
    c = c + red * np.array((-.07, .055, -.05)) * K
    p[:, :3] = np.clip(c, 0, 1); im.pixels.foreach_set(p.ravel()); im.update(); im.pack(); print('FARBE', im.name, im.size[:], l.mean())
bpy.ops.export_scene.gltf(filepath=A[1], export_format='GLB', export_image_format='JPEG', export_jpeg_quality=88)
