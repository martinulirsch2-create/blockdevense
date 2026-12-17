# Rinde für die Bäume (Laub- und Nadelbäume, nicht Birke): Prozedurales Rindenmaterial aus Blender
# (Furchen, Fasern, Borkenplatten, etwas Moos) wird auf eine Fläche gebacken und nahtlos kachelbar gemacht.
# Aufruf: blender -b --factory-startup -P tools/make_bark_blender.py
# Ausgabe: assets/textures/bark_oak.png (Farbe) – genutzt von shaders/tree_bark.gdshader über world.gd.
import os
import bpy
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures", "bark_oak.png")
RES = 1024


def create_realistic_bark_material(name="Medieval_Realistic_Bark_Mat"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex_coord = nodes.new("ShaderNodeTexCoord")
    mapping_bark = nodes.new("ShaderNodeMapping")
    mapping_bark.inputs["Scale"].default_value = (14.0, 2.4, 14.0)   # Y (Bild hoch) klein: Furchen laufen am Stamm entlang
    links.new(tex_coord.outputs["Object"], mapping_bark.inputs["Vector"])
    noise_coarse = nodes.new("ShaderNodeTexNoise")
    noise_coarse.noise_type = "FBM"
    noise_coarse.inputs["Scale"].default_value = 3.8
    noise_coarse.inputs["Detail"].default_value = 10.0
    noise_coarse.inputs["Roughness"].default_value = 0.68
    noise_coarse.inputs["Distortion"].default_value = 1.65
    links.new(mapping_bark.outputs["Vector"], noise_coarse.inputs["Vector"])
    noise_fine = nodes.new("ShaderNodeTexNoise")
    noise_fine.inputs["Scale"].default_value = 32.0
    noise_fine.inputs["Detail"].default_value = 12.0
    noise_fine.inputs["Roughness"].default_value = 0.78
    links.new(mapping_bark.outputs["Vector"], noise_fine.inputs["Vector"])
    voronoi = nodes.new("ShaderNodeTexVoronoi")
    voronoi.feature = "DISTANCE_TO_EDGE"
    voronoi.inputs["Scale"].default_value = 7.5
    links.new(mapping_bark.outputs["Vector"], voronoi.inputs["Vector"])
    mix_1 = nodes.new("ShaderNodeMix")
    mix_1.data_type = "FLOAT"
    mix_1.inputs["Factor"].default_value = 0.30
    links.new(noise_coarse.outputs["Fac"], mix_1.inputs["A"])
    links.new(noise_fine.outputs["Fac"], mix_1.inputs["B"])
    ramp_edge = nodes.new("ShaderNodeMapRange")
    ramp_edge.inputs["From Min"].default_value = 0.0
    ramp_edge.inputs["From Max"].default_value = 0.25
    ramp_edge.inputs["To Min"].default_value = 0.25
    ramp_edge.inputs["To Max"].default_value = 1.0
    links.new(voronoi.outputs["Distance"], ramp_edge.inputs["Value"])
    mix_height = nodes.new("ShaderNodeMix")
    mix_height.data_type = "FLOAT"
    mix_height.inputs["Factor"].default_value = 0.22
    links.new(mix_1.outputs["Result"], mix_height.inputs["A"])
    links.new(ramp_edge.outputs["Result"], mix_height.inputs["B"])
    ramp_color = nodes.new("ShaderNodeValToRGB")
    elems = ramp_color.color_ramp.elements
    elems[0].position = 0.24
    elems[0].color = (0.035, 0.024, 0.016, 1.0)
    elems[1].position = 0.78
    elems[1].color = (0.185, 0.132, 0.088, 1.0)
    ramp_color.color_ramp.elements.new(0.52).color = (0.095, 0.066, 0.043, 1.0)
    links.new(mix_height.outputs["Result"], ramp_color.inputs["Fac"])
    # Moos: im Original nach der Normalen (oben); die Backfläche steht senkrecht, daher fleckig nach Rauschen
    noise_moss = nodes.new("ShaderNodeTexNoise")
    noise_moss.inputs["Scale"].default_value = 5.5
    noise_moss.inputs["Detail"].default_value = 8.0
    noise_moss.inputs["Roughness"].default_value = 0.65
    links.new(tex_coord.outputs["Object"], noise_moss.inputs["Vector"])
    mul_moss = nodes.new("ShaderNodeMath")
    mul_moss.operation = "MULTIPLY"
    mul_moss.inputs[0].default_value = 0.42
    links.new(noise_moss.outputs["Fac"], mul_moss.inputs[1])
    map_moss = nodes.new("ShaderNodeMapRange")
    map_moss.inputs["From Min"].default_value = 0.22
    map_moss.inputs["From Max"].default_value = 0.55
    map_moss.inputs["To Min"].default_value = 0.0
    map_moss.inputs["To Max"].default_value = 0.55
    links.new(mul_moss.outputs["Value"], map_moss.inputs["Value"])
    mix_albedo = nodes.new("ShaderNodeMix")
    mix_albedo.data_type = "RGBA"
    mix_albedo.inputs["B"].default_value = (0.095, 0.155, 0.048, 1.0)
    links.new(map_moss.outputs["Result"], mix_albedo.inputs["Factor"])
    links.new(ramp_color.outputs["Color"], mix_albedo.inputs["A"])
    links.new(mix_albedo.outputs["Result"], bsdf.inputs["Base Color"])
    return mat


bpy.ops.mesh.primitive_plane_add(size=0.2)   # Ausschnitt: ~10 Furchen nebeneinander, Platten länglich
obj = bpy.context.active_object   # Objektkoordinaten: X quer, Y = Bild hoch = am Stamm entlang
obj.data.materials.append(create_realistic_bark_material())
img = bpy.data.images.new("bark", RES, RES, alpha=False)
tn = obj.data.materials[0].node_tree.nodes.new("ShaderNodeTexImage")
tn.image = img
obj.data.materials[0].node_tree.nodes.active = tn
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 4
sc.render.bake.use_pass_direct = False
sc.render.bake.use_pass_indirect = False
sc.render.bake.use_pass_color = True
obj.select_set(True)
bpy.context.view_layer.objects.active = obj
bpy.ops.object.bake(type="DIFFUSE")
# nahtlos kachelbar, erst quer, dann längs: mit der um eine halbe Breite verschobenen Kopie überblenden
# (am Rand gilt die Kopie, in der Mitte – wo die Kopie ihre Naht hat – das Original)
a = np.array(img.pixels[:]).reshape(RES, RES, 4)
t = np.sin(np.linspace(0, np.pi, RES, endpoint=False) + np.pi / RES / 2) ** 2
a = a * t[None, :, None] + np.roll(a, RES // 2, 1) * (1.0 - t[None, :, None])
a = a * t[:, None, None] + np.roll(a, RES // 2, 0) * (1.0 - t[:, None, None])
img.pixels[:] = a.ravel()
img.filepath_raw = os.path.abspath(OUT)
img.file_format = "PNG"
img.save()
print("bark written", os.path.abspath(OUT))
