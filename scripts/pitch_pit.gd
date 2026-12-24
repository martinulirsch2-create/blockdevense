extends StaticBody3D

const FxLib := preload("res://scripts/fx.gd")
## Pechquelle: ein kleiner, in den Boden eingelassener Pechtümpel (wie ein Teich, nur
## schwarz, zäh und ölig schillernd). Mit E schöpft man Pech. Nur wenige Ladungen,
## die langsam nachquellen.

const MAX := 6
const EDGE := 5.0        # Halbmesser der Pechfläche, das meiste davon liegt unter dem Ufer
const REFILL := 75.0   # Sekunden pro neue Ladung

const TAR_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;
uniform vec3 base : source_color = vec3(0.025, 0.02, 0.016);

float wave(vec2 p, float t) {
	return sin(p.x * 1.7 + t * 0.35) * 0.5 + sin(p.y * 2.3 - t * 0.27) * 0.5
		+ sin((p.x + p.y) * 3.1 + t * 0.5) * 0.25;
}

void fragment() {
	vec2 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
	// Rand: zähe Zungen statt einer geraden Kante
	if (COLOR.a < 0.5 + 0.22 * sin(p.x * 4.1 + sin(p.y * 3.3)) + 0.16 * sin(p.y * 6.7 + sin(p.x * 5.1))) { discard; }
	float t = TIME;
	float w = wave(p, t);
	// zähe, langsame Schlieren: Normale leicht verbogen
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(cos(p.x * 1.7 + t * 0.35) * 0.08, 0.0, cos(p.y * 2.3 - t * 0.27) * 0.08, 0.0)).xyz);
	// öliger Regenbogenschimmer, nur ganz schwach und fleckig
	float film = smoothstep(0.55, 1.1, w);
	vec3 sheen = 0.5 + 0.5 * cos(6.2831 * (w * 0.8 + vec3(0.0, 0.33, 0.67)));
	ALBEDO = base + sheen * film * 0.06;
	ROUGHNESS = 0.35 + 0.15 * (1.0 - film);
	SPECULAR = 0.2;
	METALLIC = 0.0;
}
"""

var charges := MAX
var refill_t := 0.0
var bubbles: Array[MeshInstance3D] = []
var spots: Array[Vector3] = []   # wo Blasen aufsteigen
var t := 0.0
var spot: Dictionary = {}       # Eintrag aus world.pitch_spots (found = entdeckt)
var surface_y := 0.0
var radius := 2.7
var poison_t := 0.0
var warned := false


## Ecke der Pechfläche nie über dem Gelände: wo das Ufer tiefer liegt, legt sich das Pech als
## dünner Film darauf, statt in der Luft zu hängen.
func _on_ground(v: Vector3, o: Vector3) -> Vector3:
	var w = get_parent()
	if w and w.has_method("ground_y"):
		v.y = minf(v.y, float(w.ground_y(v.x + o.x, v.z + o.z)) + 0.03 - o.y)
	return v


## cells: Felder des Tümpels (Vector2i), y: Höhe der Oberfläche (Weltkoordinate).
## Die Fläche ist eine Scheibe mit welligem Rand, größer als die Mulde: das Ufer deckt sie ab. Fällt das Gelände
## darunter weg, liegt sie als Film auf und franst nach unten aus (COLOR.a, siehe Shader).
func build(cells: Array, y: float) -> void:
	add_to_group("pitch_pits")
	surface_y = y
	collision_layer = 2   # nur der Blick trifft es (für E), man watet hindurch
	collision_mask = 0
	var o := global_position
	var yy := y - o.y
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in cells:
		var x: float = c.x - o.x
		var z: float = c.y - o.z
		lo = lo.min(Vector2(x, z))
		hi = hi.max(Vector2(x + 1, z + 1))
		if randf() < 0.5:
			spots.append(Vector3(x + randf_range(0.2, 0.8), yy, z + randf_range(0.2, 0.8)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	const RINGS := 14
	const SEG := 48
	for i in RINGS + 1:
		for k in SEG:
			var ang := k * TAU / SEG
			var r := (EDGE + sin(ang * 3.0 + o.x) * 0.3 + sin(ang * 5.0 - o.z) * 0.2) * i / RINGS
			var v := Vector3(cos(ang) * r, yy, sin(ang) * r)
			if r > radius + 0.4:   # über der Mulde ist die Fläche eben
				v = _on_ground(v, o)
			st.set_color(Color(1, 1, 1, smoothstep(0.75, 0.1, yy - v.y) * smoothstep(1.0, 0.8, float(i) / RINGS)))
			st.add_vertex(v)
	for i in RINGS:
		for k in SEG:
			var q := [i * SEG + k, i * SEG + (k + 1) % SEG, (i + 1) * SEG + (k + 1) % SEG, (i + 1) * SEG + k]
			for j in [0, 1, 2, 0, 2, 3]:
				st.add_index(q[j])
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = TAR_SHADER
	mat.shader = sh
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Blasen, die träge aufsteigen und platzen
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.03, 0.025, 0.02)
	bm.roughness = 0.15
	for i in 7:
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.11
		sm.height = 0.12   # flache Kuppel
		sm.material = bm
		b.mesh = sm
		add_child(b)
		bubbles.append(b)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(hi.x - lo.x, 0.2, hi.y - lo.y)
	cs.shape = box
	cs.position = Vector3((lo.x + hi.x) * 0.5, y - o.y - 0.05, (lo.y + hi.y) * 0.5)
	add_child(cs)
	Sfx.loop(self, "pitch_loop", -2.0, 3.0)


func _process(delta: float) -> void:
	t += delta
	if not spots.is_empty():
		for i in bubbles.size():
			var period := 2.2 + i * 0.37
			var ph := fmod(t + i * 0.9, period) / period
			var k := int((t + i * 0.9) / period) * 7 + i
			var s: Vector3 = spots[k % spots.size()]
			bubbles[i].position = s
			# wächst langsam, platzt am Ende
			bubbles[i].scale = Vector3.ONE * (ph * 1.4 if ph < 0.85 else 0.0)
	poison_t -= delta
	if poison_t <= 0.0:
		poison_t = 1.0
		_poison()
	if charges < MAX:
		refill_t += delta
		if refill_t >= REFILL:
			refill_t = 0.0
			charges += 1


func get_prompt() -> String:
	if charges <= 0:
		return "Pitch spring – empty, slowly refilling"
	if Game.count("bucket") + Game.count("pitch_bucket_full") <= 0:
		return "Pitch spring – you need a bucket to scoop"
	return "[E] Scoop pitch with the bucket  (pitch spring: %d/%d)" % [charges, MAX]


## Giftige Dämpfe: wer im Pech steht, wird langsam und verliert Leben.
func _poison() -> void:
	var c := global_position
	for g in ["player", "enemies", "workers"]:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node3D) or not n.has_method("take_damage"):
				continue
			var d: Vector3 = n.global_position - c
			if Vector2(d.x, d.z).length() > radius - 0.15 or n.global_position.y > surface_y + 0.5:
				continue
			if g == "player":
				n.tar_slow = 1.2
				n.take_damage(4.0)
				if not warned:
					warned = true
					Game.notify("Toxic pitch fumes! Get out of the pitch!")
			elif g == "enemies":
				if n.hp > 0:
					n.slowed = 1.2
					n.take_damage(4.0)
			elif n.is_alive():
				n.take_damage(3.0)
			FxLib.burst(get_parent(), n.global_position + Vector3.UP * 0.4, Color(0.35, 0.45, 0.15), 6, 1.2, 0.06)
	if warned and get_tree().get_first_node_in_group("player") and get_tree().get_first_node_in_group("player").global_position.distance_to(c) > radius + 4.0:
		warned = false


func interact(p: Node) -> void:
	if p.is_in_group("player") and Game.count("bucket") + Game.count("pitch_bucket_full") <= 0:
		Game.notify("Bucket missing")
		return
	if charges <= 0:
		Game.notify("The pitch spring is empty – come back later.")
		return
	charges -= 1
	var n := 2 if randf() < 0.5 else 1
	if p.is_in_group("player") and Game.inventory.get("bucket", 0) > 0:   # leerer Eimer: wird zum Pecheimer
		Game.swap_item("bucket", "pitch_bucket_full")
	elif p.is_in_group("player"):   # alle Eimer schon voll: das Pech fällt daneben
		Net.world().drop_items(global_position + Vector3.UP * 0.6, {"pitch": n})
	else:
		Game.add_item("pitch", n)
	Sfx.play("pitch_pour", global_position, -4.0)
