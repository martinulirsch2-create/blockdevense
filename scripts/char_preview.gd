extends VBoxContainer
## Inventar rechts: die eigene Figur mit angelegter Rüstung (mit der Maus drehbar), darunter die
## aktuellen Werte als Symbol + Zahl. Erklärungen erscheinen nur beim Darüberfahren (Tooltip).

const AnimUtil := preload("res://scripts/anim_util.gd")
const Hud := preload("res://scripts/hud.gd")
const FIG := Vector2i(230, 268)
## Rüstung je Platz: Knochen, deren Haut die Schale bildet, und der Höhenbereich in der Grundhaltung (m)
const REGION := {
	"head": {"bones": ["head"], "lo": 1.64, "hi": 9.0},
	"chest": {"bones": ["spine03", "hips", "upperarm01.L", "upperarm01.R"], "lo": 0.98, "hi": 1.47},
	"legs": {"bones": ["hips", "upperleg01.L", "upperleg01.R", "lowerleg01.L", "lowerleg01.R"], "lo": 0.36, "hi": 0.98},
	"feet": {"bones": ["foot.L", "foot.R", "lowerleg01.L", "lowerleg01.R"], "lo": -1.0, "hi": 0.36},
}
const ELBOW := 0.46   # Ärmel der Brustrüstung enden hier (Abstand von der Körpermitte)
## Werte unter der Figur: Schlüssel -> Erklärung
const STATS := [
	["armor", "Armor\nSum of your armor pieces, rings and talents. Each point blocks 2.5 % damage."],
	["proj", "Projectile protection\nLess damage from arrows and other projectiles, on top of armor."],
	["magic", "Magic protection\nLess damage from spells and fireballs, on top of armor."],
	["elem", "Fire and poison protection\nLess damage from burning, poison and pitch."],
	["health", "Health\nCurrent / maximum."],
	["stamina", "Stamina\nCurrent / maximum. Used for sprinting, hitting and drawing the bow."],
	["dodge", "Dodge\nChance that a projectile misses you completely."],
	["warmth", "Warmth\nYour clothing slows down cooling and keeps you warmer in the cold."],
	["melee", "Melee damage\nBonus on every hit with a sword, axe or tool."],
	["bow", "Bow damage\nBonus on every arrow you shoot."],
	["speed", "Movement speed\nBonus from rings and talents."],
	["regen", "Health regeneration\nBonus on how fast you heal by yourself."],
]

static var _shells := {}   # Platz -> Schalenform (einmal aus dem Körpermodell berechnet)
var model: Node3D
var skin_mesh: MeshInstance3D
var skel: Skeleton3D
var armor := {}            # Platz -> MeshInstance3D
var values := {}           # Wert -> Label
var _t := 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.075, 0.06, 0.9)
	sb.border_color = Color(0.45, 0.36, 0.2)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(2)
	frame.add_theme_stylebox_override("panel", sb)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(frame)
	var vc := SubViewportContainer.new()
	vc.stretch = true
	vc.custom_minimum_size = FIG
	vc.mouse_filter = Control.MOUSE_FILTER_STOP
	vc.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	vc.gui_input.connect(func(ev):
		if ev is InputEventMouseMotion and ev.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			model.rotation.y += ev.relative.x * 0.012)
	# Rüstung auf die Figur ziehen = anlegen
	vc.set_drag_forwarding(Callable(),
		func(_p, d): return d is Dictionary and d.has("id") and not d.has("gear") and (d.id in Game.RINGS or Game.player_gear.has(Game.gear_slot(d.id))),
		func(_p, d): Game.equip_player(d.id))
	frame.add_child(vc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	vc.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.7)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	vp.add_child(we)
	for l in [[Vector3(-35, 35, 0), 1.5, Color(1, 0.94, 0.84)], [Vector3(-15, -140, 0), 0.8, Color(0.7, 0.8, 1.0)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		sun.light_color = l[2]
		vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 26.0
	cam.position = Vector3(0, 1.02, 4.5)
	cam.rotation_degrees.x = -1.5
	vp.add_child(cam)
	model = load("res://assets/models/player.glb").instantiate()
	vp.add_child(model)
	AnimUtil.setup(model, "worker")
	model.rotation.y = 0.35
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if mi.skin != null:
			skin_mesh = mi
			break
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 3)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(grid)
	for s in STATS:
		var cell := HBoxContainer.new()
		cell.custom_minimum_size = Vector2(72 if s[0] not in ["health", "stamina"] else 72, 26)
		cell.add_theme_constant_override("separation", 3)
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.tooltip_text = s[1]
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(24, 24)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.draw.connect(_draw_stat.bind(ic, s[0]))
		cell.add_child(ic)
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(l)
		values[s[0]] = l
		grid.add_child(cell)
	refresh()


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0 and is_visible_in_tree():   # Leben und Ausdauer laufen weiter, während das Inventar offen ist
		_t = 0.25
		_update_values()


## Nach jeder Änderung am Inventar: Rüstung auf der Figur und Werte neu.
func refresh() -> void:
	if model == null:
		return
	for slot in REGION:
		var id: String = Game.player_gear[slot]
		var old = armor.get(slot)
		if old != null and old.get_meta("id") == id:
			continue
		if old != null:
			old.queue_free()
			armor.erase(slot)
		if id != "":
			armor[slot] = _wear(slot, id)
	_update_values()


func _update_values() -> void:
	var pct := func(v: float) -> String: return "%d %%" % roundi(v * 100.0)
	var plus := func(v: float) -> String: return "%+d %%" % roundi(v * 100.0) if absf(v) >= 0.005 else "0 %"
	var cold := Game.player_warmth()
	var t := {
		"armor": str(Game.player_armor_points()),
		"proj": pct.call(Game.ts("proj_prot")), "magic": pct.call(Game.ts("magic_prot")), "elem": pct.call(Game.ts("elem_prot")),
		"health": "%d/%d" % [ceili(Game.player_hp), roundi(Game.hp_max())],
		"stamina": "%d/%d" % [roundi(Game.player_stamina), roundi(Game.STAMINA_MAX * (1.0 + Game.ts("stam_max")))],
		"dodge": pct.call(Game.ts("dodge")), "warmth": "+%d°" % roundi(cold),
		"melee": plus.call((1.0 + Game.ts("melee_dmg")) * (1.0 + Game.ring_bonus("melee")) - 1.0),
		"bow": plus.call((1.0 + Game.ring_bonus("bow")) * Game.cls("bow") - 1.0),
		"speed": plus.call(Game.ring_bonus("speed") + Game.ts("move_speed")),
		"regen": plus.call((1.0 + Game.ring_bonus("regen")) * (1.0 + Game.ts("hp_regen")) - 1.0),
	}
	for k in t:
		values[k].text = t[k]


# ---------------------------------------------------------------- Rüstung
## Rüstungsteil als Schale: die Haut dieser Körperstelle, etwas nach außen versetzt. Bewegt sich mit.
func _wear(slot: String, id: String) -> MeshInstance3D:
	if not _shells.has(slot):
		_shells[slot] = _shell(slot)
	var mi := MeshInstance3D.new()
	mi.mesh = _shells[slot]
	mi.skin = skin_mesh.skin
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if id.begins_with("fur"):
		m.albedo_color = Color(0.22, 0.14, 0.085)
		m.roughness = 1.0
		m.grow = true
		m.grow_amount = 0.008
	else:
		m.albedo_color = Color(0.52, 0.25, 0.14) if id.begins_with("copper") else (Color(0.1, 0.095, 0.11) if id == "chief_helmet" else Color(0.4, 0.42, 0.46))
		m.metallic = 0.55
		m.roughness = 0.38
	mi.material_override = m
	mi.set_meta("id", id)
	skin_mesh.get_parent().add_child(mi)
	mi.transform = skin_mesh.transform
	mi.skeleton = mi.get_path_to(skel)
	if id == "chief_helmet":   # Hörner des Ork-Häuptlings
		var att := BoneAttachment3D.new()
		att.bone_name = "head"
		skel.add_child(att)
		for sx in [-1, 1]:
			var h := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.004
			cone.bottom_radius = 0.032
			cone.height = 0.2
			var hm := StandardMaterial3D.new()
			hm.albedo_color = Color(0.9, 0.85, 0.7)
			cone.material = hm
			h.mesh = cone
			h.position = Vector3(sx * 0.12, 0.24, 0.0)
			h.rotation.z = -sx * 0.5
			att.add_child(h)
		mi.tree_exited.connect(att.queue_free)
	return mi


func _shell(slot: String) -> ArrayMesh:
	var reg: Dictionary = REGION[slot]
	var arr: Array = skin_mesh.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / vs.size()
	var want := {}
	for i in skin_mesh.skin.get_bind_count():
		var bname: String = skin_mesh.skin.get_bind_name(i)
		if bname == "":
			bname = skel.get_bone_name(skin_mesh.skin.get_bind_bone(i))
		want[i] = bname in reg.bones or bname.replace("_", ".") in reg.bones
	var inside := PackedByteArray()
	inside.resize(vs.size())
	var push := 0.02 if slot in ["head", "chest"] else 0.014
	for v in vs.size():
		var best := 0
		for k in per:
			if weights[v * per + k] > weights[v * per + best]:
				best = k
		var p := vs[v]
		inside[v] = 1 if want.get(bones[v * per + best], false) and p.y >= reg.lo and p.y <= reg.hi and (slot != "chest" or absf(p.x) < ELBOW) else 0
	# gleiche Lage = gleiche Normale, sonst reißt die Schale an den Nähten der Textur auf
	var soft := {}
	for v in vs.size():
		if inside[v]:
			var key := Vector3i((vs[v] * 2000.0).round())
			soft[key] = soft.get(key, Vector3.ZERO) + ns[v]
	for v in vs.size():
		if inside[v]:
			var n: Vector3 = soft[Vector3i((vs[v] * 2000.0).round())].normalized()
			vs[v] += n * push
			ns[v] = n
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if inside[idx[t]] and inside[idx[t + 1]] and inside[idx[t + 2]]:
			keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	out[Mesh.ARRAY_INDEX] = keep
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	return mesh


# ---------------------------------------------------------------- Symbole (24 x 24)
func _shield(c: Control, col: Color) -> void:
	var pts := PackedVector2Array([Vector2(3, 3), Vector2(12, 1), Vector2(21, 3), Vector2(21, 12), Vector2(12, 23), Vector2(3, 12)])
	c.draw_colored_polygon(pts, col)
	c.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.85, 0.7, 0.3), 1.5, true)


func _heart(c: Control, at: Vector2, h: float) -> void:
	var k := Color(0.9, 0.2, 0.22)
	c.draw_circle(at + Vector2(-h * 0.48, -h * 0.25), h * 0.52, k)
	c.draw_circle(at + Vector2(h * 0.48, -h * 0.25), h * 0.52, k)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(-h * 0.98, -h * 0.1), at + Vector2(h * 0.98, -h * 0.1), at + Vector2(0, h * 0.95)]), k)


func _pic(c: Control, id: String) -> void:
	var tex := Hud.model_icon(id)
	if tex:
		c.draw_texture_rect(tex, Rect2(-1, -1, 26, 26), false)


func _draw_stat(c: Control, key: String) -> void:
	var gold := Color(0.85, 0.7, 0.3)
	match key:
		"armor":   # Brustpanzer
			var pts := PackedVector2Array([Vector2(1, 5), Vector2(7, 1), Vector2(12, 5), Vector2(17, 1), Vector2(23, 5), Vector2(20, 11), Vector2(19, 23), Vector2(5, 23), Vector2(4, 11)])
			c.draw_colored_polygon(pts, Color(0.6, 0.63, 0.68))
			c.draw_polyline(pts + PackedVector2Array([pts[0]]), gold, 1.5, true)
			c.draw_line(Vector2(12, 6), Vector2(12, 21), gold, 1.2)
		"proj":   # Schild mit Pfeil
			_shield(c, Color(0.36, 0.42, 0.5))
			c.draw_line(Vector2(6, 15), Vector2(16, 6), Color(0.95, 0.9, 0.8), 2.0, true)
			c.draw_colored_polygon(PackedVector2Array([Vector2(19, 3.5), Vector2(17.5, 9), Vector2(13.5, 5)]), Color(0.95, 0.95, 0.95))
			c.draw_line(Vector2(6, 15), Vector2(5.5, 11.5), Color(0.9, 0.5, 0.3), 1.5)
			c.draw_line(Vector2(6, 15), Vector2(9.5, 15.5), Color(0.9, 0.5, 0.3), 1.5)
		"magic":   # Schild mit Stern
			_shield(c, Color(0.38, 0.24, 0.55))
			var st := PackedVector2Array()
			for i in 8:
				st.append(Vector2(12, 10.5) + Vector2.from_angle(-PI / 2 + i * PI / 4) * (7.0 if i % 2 == 0 else 2.6))
			c.draw_colored_polygon(st, Color(0.85, 0.75, 1.0))
		"elem":   # Schild mit Flamme
			_shield(c, Color(0.3, 0.2, 0.16))
			c.draw_colored_polygon(PackedVector2Array([Vector2(12, 3), Vector2(16.5, 9), Vector2(16.5, 14), Vector2(12, 18), Vector2(7.5, 14), Vector2(8, 10), Vector2(10, 11)]), Color(1.0, 0.5, 0.12))
			c.draw_colored_polygon(PackedVector2Array([Vector2(12, 9), Vector2(14.5, 13), Vector2(12, 16.5), Vector2(9.8, 13.5)]), Color(1.0, 0.88, 0.4))
		"health":
			_heart(c, Vector2(12, 12), 11.0)
		"stamina":
			var h := 11.0
			var o := Vector2(12, 12)
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(h * 0.2, -h), o + Vector2(-h * 0.6, h * 0.15), o + Vector2(-h * 0.05, h * 0.15),
				o + Vector2(-h * 0.25, h), o + Vector2(h * 0.6, -h * 0.2), o + Vector2(h * 0.05, -h * 0.2)]), Color(1.0, 0.85, 0.2))
		"dodge":   # Figur weicht aus: zwei Bögen und ein Pfeil vorbei
			c.draw_circle(Vector2(8, 5), 3.2, Color(0.95, 0.88, 0.72))
			c.draw_polyline(PackedVector2Array([Vector2(8, 8), Vector2(5.5, 14), Vector2(8, 22)]), Color(0.95, 0.88, 0.72), 3.0, true)
			c.draw_line(Vector2(13, 13), Vector2(22, 13), Color(0.75, 0.8, 0.9), 1.8)
			c.draw_colored_polygon(PackedVector2Array([Vector2(10.5, 13), Vector2(14.5, 10), Vector2(14.5, 16)]), Color(0.75, 0.8, 0.9))
		"warmth":   # Thermometer
			c.draw_rect(Rect2(9, 1, 6, 15), Color(0.9, 0.9, 0.88))
			c.draw_circle(Vector2(12, 18), 5.0, Color(0.9, 0.9, 0.88))
			c.draw_rect(Rect2(10.5, 6, 3, 11), Color(0.9, 0.3, 0.15))
			c.draw_circle(Vector2(12, 18), 3.4, Color(0.9, 0.3, 0.15))
		"melee":
			_pic(c, "iron_sword")
		"bow":
			_pic(c, "bow")
		"speed":
			_pic(c, "fur_boots")
		"regen":   # Herz mit Plus
			_heart(c, Vector2(10, 11), 9.0)
			c.draw_line(Vector2(19, 13), Vector2(19, 23), Color(0.5, 1.0, 0.5), 2.6)
			c.draw_line(Vector2(14, 18), Vector2(24, 18), Color(0.5, 1.0, 0.5), 2.6)
