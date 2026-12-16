extends Node3D
## Stimmung der Biome rund um den Spieler (nur Optik/Ton, nichts wird übertragen):
## Wüste: Hitzeflimmern über dem Horizont (tagsüber) und treibender Sandstaub.
## Norden: Schneeverwehungen, die knapp über dem Boden treiben. Eissee: es knarzt unter den Füßen.

const HEAT_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV;
	// nur das Band um den Horizont flimmert, oben Himmel und vorn der Boden bleiben ruhig
	float band = smoothstep(0.38, 0.5, uv.y) * (1.0 - smoothstep(0.62, 0.8, uv.y));
	vec2 off = vec2(sin(uv.y * 160.0 + TIME * 3.1), cos(uv.x * 70.0 + uv.y * 40.0 + TIME * 2.2)) * 0.0016 * strength * band;
	COLOR = vec4(texture(screen, uv + off).rgb, 1.0);
}
"""

var world: Node
var heat: ColorRect
var dust: CPUParticles3D
var drift: CPUParticles3D
var _creak_t := 3.0


func _ready() -> void:
	dust = _particles(Color(0.86, 0.72, 0.5, 0.55), 70, 0.07, Vector3(28, 4, 28), 2.5)
	drift = _particles(Color(0.95, 0.97, 1.0, 0.8), 160, 0.05, Vector3(26, 0.6, 26), 4.0)
	drift.gravity = Vector3(0, -0.2, 0)


func _particles(col: Color, n: int, sz: float, box: Vector3, speed: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = 4.0
	p.local_coords = false   # Körner bleiben in der Welt, der Emitter folgt dem Spieler
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box * 0.5
	p.direction = Vector3(1, 0.05, 0.35)
	p.spread = 12.0
	p.initial_velocity_min = speed * 0.7
	p.initial_velocity_max = speed * 1.3
	p.gravity = Vector3(0, -0.05, 0)
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	q.material = m
	p.mesh = q
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _make_heat() -> void:
	var hud = world.player.get("hud") if world.player else null
	if hud == null:
		return
	heat = ColorRect.new()
	heat.set_anchors_preset(Control.PRESET_FULL_RECT)
	heat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = HEAT_SHADER
	heat.material = sm
	heat.visible = false
	hud.add_child(heat)
	hud.move_child(heat, 0)   # unter allen HUD-Elementen: nur die 3D-Welt flimmert


func _process(delta: float) -> void:
	var pl = world.player
	if pl == null:
		return
	if heat == null:
		_make_heat()
	var p: Vector3 = pl.global_position
	var outdoors: bool = p.y > world.ground_y(p.x, p.z) - 3.0
	var sand: float = world.biome_amount(p.x, p.z, world.BIOME_DESERT) if outdoors else 0.0
	var snow: float = world.biome_amount(p.x, p.z, world.BIOME_SNOW) if outdoors else 0.0
	var day: float = clampf(world.sun.light_energy / 1.1, 0.0, 1.0) if world.sun and world.sun.visible else 0.0
	dust.emitting = sand > 0.5
	drift.emitting = snow > 0.5
	dust.global_position = p + Vector3(-6, 1.5, -2)   # gegen den Wind versetzt: Körner wehen am Spieler vorbei
	drift.global_position = p + Vector3(-6, 0.35, -2)
	if heat:
		var s: float = sand * day * (1.0 - world.weather_k)
		heat.visible = s > 0.05
		if heat.visible:
			(heat.material as ShaderMaterial).set_shader_parameter("strength", s)
	# Eis knarzt, wenn man darauf läuft
	var hv := Vector2(pl.velocity.x, pl.velocity.z).length()
	if pl.is_on_floor() and hv > 1.5 and world.on_ice(p):
		_creak_t -= delta
		if _creak_t <= 0.0:
			_creak_t = randf_range(2.5, 6.0)
			Sfx.play("catapult_creak", p, -18.0, 0.3)
