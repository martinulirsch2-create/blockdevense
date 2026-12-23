"""Bärenhöhle: Felshügel mit einem Gang darin (alles gerechnet, Stein kommt im Spiel als Triplanar-Textur darüber).
blender -b --factory-startup --python tools/make_den.py -- ZIEL.glb [PRUEFBILD.png]     Eingang zeigt nach -Y (im Spiel +Z)"""
import bpy, sys, math, numpy as np
from mathutils import Vector, noise
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
def kugel(ort, gr, unter=6):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=unter, radius=1, location=ort); o = bpy.context.object; o.scale = gr; bpy.ops.object.transform_apply(location=False); return o
teile = [kugel((0, .6, .2), (3.5, 4.0, 3.0)), kugel((-2.2, -1.6, 0), (1.7, 1.8, 2.1), 5), kugel((2.3, -1.4, 0), (1.6, 1.9, 1.8), 5), kugel((.3, -1.7, 2.3), (1.9, 1.3, .9), 5), kugel((-1.9, 2.4, .1), (1.9, 1.8, 2.0), 5), kugel((2.2, 2.6, 0), (1.7, 1.7, 1.6), 5)]
for o in teile: o.select_set(True)
bpy.context.view_layer.objects.active = teile[0]; bpy.ops.object.join(); berg = bpy.context.object
def mod(o, t, **k):
    m = o.modifiers.new("M", t)
    for n, v in k.items(): setattr(m, n, v)
    bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="M")
mod(berg, "REMESH", mode="VOXEL", voxel_size=.13)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for v in berg.data.vertices:   # Schichten und Brüche statt glatter Kugeln
    p = v.co; n = Vector(p).normalized(); s = noise.noise(p * .55) * .55 + noise.noise(p * 1.4 + Vector((7, 3, 1))) * .28 + abs(noise.noise(p * 2.6)) * .16
    stufe = (math.floor((p.z + noise.noise(p * .5) * .5) * 1.7) / 1.7 - p.z) * .25
    v.co = p + n * s + Vector((0, 0, stufe))
gang = kugel((0, -1.2, .75), (1.25, 4.3, 1.45), 5)
for v in gang.data.vertices: v.co += Vector(v.co).normalized() * noise.noise(v.co * 1.3) * .22
mod(berg, "BOOLEAN", object=gang, operation="DIFFERENCE", solver="EXACT"); bpy.data.objects.remove(gang)
bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -5.9)); k = bpy.context.object; k.scale = (30, 30, 10); bpy.ops.object.transform_apply(location=True, scale=True)
mod(berg, "BOOLEAN", object=k, operation="DIFFERENCE", solver="EXACT"); bpy.data.objects.remove(k)
mod(berg, "DECIMATE", ratio=min(1.0, 5200 / len(berg.data.polygons)))
me = berg.data
for f in me.polygons: f.use_smooth = True
c = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
for l in me.loops:   # innen immer dunkler, unten Erde
    p = me.vertices[l.vertex_index].co; innen = 1.0 if (p.x / 1.75) ** 2 + ((p.z - .75) / 2.0) ** 2 < 1 and p.y > -3.2 and p.y < 3.4 else 0.0
    h = 1.0 - innen * min(1.0, max(0.0, (p.y + 3.2) / 3.0)) * .8
    h *= .78 + .22 * min(1.0, max(0.0, p.z / .7)); c.data[l.index].color = (h, h * .99, h * .97, 1)
m = bpy.data.materials.new("Fels"); m.use_nodes = True; me.materials.clear(); me.materials.append(m)
for f in me.polygons: f.material_index = 0
bpy.context.view_layer.objects.active = berg; berg.select_set(True); berg.name = "Den"
bpy.ops.export_scene.gltf(filepath=a[0], export_format="GLB", use_selection=True, export_yup=True, export_vertex_color="ACTIVE", export_all_vertex_colors=True)
print("FERTIG", len(me.polygons), [round(x, 2) for x in berg.dimensions])
if len(a) > 1:
    n = m.node_tree; vc = n.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Col"; n.links.new(vc.outputs[0], n.nodes["Principled BSDF"].inputs["Base Color"])
    sc = bpy.context.scene; cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam; cam.location = (5, -12, 5); cam.rotation_euler = (math.radians(72), 0, math.radians(22))
    su = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); su.data.energy = 3; su.rotation_euler = (.8, .2, .3); sc.collection.objects.link(su); w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.4, .5, .6, 1); sc.render.engine = "BLENDER_EEVEE"; sc.render.resolution_x = 700; sc.render.resolution_y = 500; sc.render.filepath = a[1]; bpy.ops.render.render(write_still=True)
