extends RefCounted
## Werkzeug-Aussehen nach Material: Kopf/Klinge aus Stein, Holz oder Eisen, Stiel aus Holz.
## Die Textur des Modells bleibt (Maserung, Kratzer), nur die Farbe/der Glanz kommt vom Material.
## Gleich in der Hand des Spielers und beim Rendern der Symbole (tests/make_icons.tscn).

const SHADER := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform sampler2D nor : hint_normal, filter_linear_mipmap;
uniform sampler2D rm : hint_default_white, filter_linear_mipmap;
uniform float real = 0.0;             // 1 = Modell mit guter eigener Textur: Stiel bleibt, nur der Kopf wird umgefärbt
uniform float keep_head = 0.0;        // 1 = auch der Kopf bleibt (geschmiedetes Eisen)
uniform vec3 axis = vec3(0.0, 1.0, 0.0);
uniform float split = 0.0;
uniform float soft = 0.02;
uniform vec3 hc = vec3(0.0);          // Punkt auf der Stielachse
uniform float grip_r = 1000.0;        // weiter weg von der Stielachse = Kopf
uniform vec3 head_col : source_color = vec3(0.6);
uniform float head_metal = 0.0;
uniform float head_rough = 0.9;
uniform vec3 grip_col : source_color = vec3(0.5, 0.34, 0.18);
varying float along;
varying float off_axis;
void vertex() {
	along = dot(VERTEX, axis);
	vec3 d = VERTEX - hc;
	off_axis = length(d - axis * dot(d, axis));
}
void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float l = clamp(dot(c, vec3(0.3, 0.59, 0.11)), 0.0, 1.0);
	float k = max(smoothstep(split - soft, split + soft, along), smoothstep(grip_r, grip_r * 1.25, off_axis));
	vec3 head = head_col * (0.6 + l * 0.6);
	vec3 grip = grip_col * (0.6 + l * 0.6);
	if (real > 0.5) {
		grip = c;
		head = mix(head_col * (0.55 + l * 1.7), c * 1.5, keep_head);
		NORMAL_MAP = texture(nor, UV).rgb;
	}
	ALBEDO = mix(grip, head, k);
	METALLIC = head_metal * k;
	ROUGHNESS = mix(0.95, head_rough, k);
	if (real > 0.5) {
		ROUGHNESS = mix(texture(rm, UV).g, max(head_rough, texture(rm, UV).g), k * (1.0 - keep_head));
	}
}
"""

## Wo der Kopf anfängt (Anteil entlang der langen Achse, vom Griffende aus).
const SPLIT := {"axe": 0.88, "pickaxe": 0.863, "sword": 0.28}
## Axt und Spitzhacke (Meshy): so weit weg von der Stielachse beginnt der Kopf (Anteil der Länge)
const REAL := {"axe": 0.085, "pickaxe": 0.07}
## Schwert: der Schwerpunkt liegt beim Knauf, die Klinge ist das andere Ende
const FLIP := {"sword": true}
## Material -> [Farbe, Metall, Rauheit]
const MATERIALS := {
	"stone": [Color(0.36, 0.35, 0.32), 0.0, 1.0],
	"wood": [Color(0.55, 0.38, 0.2), 0.0, 0.85],
	"pebble": [Color(0.5, 0.48, 0.43), 0.0, 1.0],   # Faustkeil: heller Kiesel
	"iron": [Color(0.76, 0.79, 0.86), 0.5, 0.35],
	"silver": [Color(0.95, 0.97, 1.0), 0.8, 0.18],
}
const GRIP := {"axe": Color(0.52, 0.35, 0.18), "pickaxe": Color(0.5, 0.34, 0.18), "sword": Color(0.36, 0.22, 0.12)}

static var _shader: Shader


## Werkzeugteil eines Modells (MeshInstance "Tool" bzw. alle Meshes ohne Hand) umfärben.
static func apply(root: Node, kind: String, material: String) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if root.find_children("Tool", "MeshInstance3D", true, false).size() > 0 and mi.name != "Tool":
			continue   # Griff-Modelle: die Hand bleibt, wie sie ist
		_apply_mesh(mi, kind, material)


static func _apply_mesh(mi: MeshInstance3D, kind: String, material: String) -> void:
	var pts := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		pts.append_array(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	if pts.is_empty():
		return
	var aabb := mi.mesh.get_aabb()
	var ax := 0
	for i in 3:
		if aabb.size[i] > aabb.size[ax]:
			ax = i
	var sum := 0.0
	for v in pts:
		sum += v[ax]
	var lo := aabb.position[ax]
	var hi := lo + aabb.size[ax]
	var axis := Vector3.ZERO
	axis[ax] = 1.0
	var frac: float = SPLIT.get(kind, 0.7)
	var split: float
	var head_up := sum / pts.size() >= (lo + hi) / 2.0
	if FLIP.get(kind, false):
		head_up = not head_up
	if head_up:   # Kopf am oberen Ende
		split = lo + (hi - lo) * frac
	else:
		axis = -axis
		split = -hi + (hi - lo) * frac
	# Stiel: Mitte und Dicke aus dem Griffdrittel
	var hc := Vector3.ZERO
	var n := 0
	var low := []
	for v in pts:
		var f: float = (v[ax] - lo) / maxf(hi - lo, 0.0001)
		if (f < 0.35) if head_up else (f > 0.65):
			hc += v
			n += 1
			low.append(v)
	var grip_r := 1000.0
	if n > 0:
		hc /= n
		var r := 0.0
		for v in low:
			var d: Vector3 = v - hc
			r = maxf(r, (d - axis * d.dot(axis)).length())
		grip_r = r * 1.5
	if REAL.has(kind):
		grip_r = REAL[kind] * (hi - lo)
	if kind == "sword":
		grip_r = 1000.0   # Parierstange gehört zum Griff
	var m: Array = MATERIALS.get(material, MATERIALS.iron)
	for s in mi.mesh.get_surface_count():
		var base = mi.get_active_material(s)
		var sm := ShaderMaterial.new()
		sm.shader = _shader
		if base is BaseMaterial3D and base.albedo_texture:
			sm.set_shader_parameter("tex", base.albedo_texture)
			if REAL.has(kind):
				sm.set_shader_parameter("real", 1.0)
				sm.set_shader_parameter("keep_head", 1.0 if material == "iron" else 0.0)
				sm.set_shader_parameter("soft", 0.004)
				sm.set_shader_parameter("nor", base.normal_texture)
				sm.set_shader_parameter("rm", base.roughness_texture)
		sm.set_shader_parameter("axis", axis)
		sm.set_shader_parameter("split", split)
		sm.set_shader_parameter("soft", (hi - lo) * 0.01)
		sm.set_shader_parameter("hc", hc)
		sm.set_shader_parameter("grip_r", grip_r)
		sm.set_shader_parameter("head_col", m[0])
		sm.set_shader_parameter("head_metal", m[1])
		sm.set_shader_parameter("head_rough", m[2])
		sm.set_shader_parameter("grip_col", GRIP.get(kind, GRIP.axe))
		mi.set_surface_override_material(s, sm)
