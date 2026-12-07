extends Node
## Bildschirmfotos der neuen Bewegungen (scripts/motion.gd): alle Figuren nebeneinander,
## je Animation mehrere Zeitpunkte, von der Seite und schräg vorn. SHOT_DIR = Zielordner.
## MOTION_SET = "humans" | "animals" | "workers" (Standard: alle)
const Motion := preload("res://scripts/motion.gd")
const AnimUtil := preload("res://scripts/anim_util.gd")

var dir := ""
var cam: Camera3D
var figs := []   # [Name, Wurzel, AnimationPlayer]


func _ready() -> void:
	dir = OS.get_environment("SHOT_DIR")
	var set_name := OS.get_environment("MOTION_SET")
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.7, 0.85)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.35, 0.5, 0.3)
	ground.material_override = gm
	add_child(ground)
	cam = Camera3D.new()
	add_child(cam)
	var sets := {
		"humans": [["orc", "melee"], ["dwarf", "melee"], ["skeleton", "melee"], ["troll", "melee"], ["orc_archer", "archer"], ["dark_knight", "melee"]],
		"animals": [["sheep", "animal"], ["wolf", "animal"], ["rat", "animal"], ["deer", "animal"], ["chicken", "animal"]],
		"beasts": [["spider", "melee"], ["wraith", "melee"], ["cultist", "melee"], ["orc_chief", "melee"]],
		"workers": [["worker_lumber", "worker"], ["worker_warrior", "worker"], ["player", "worker"], ["cultist", "melee"], ["orc_chief", "melee"]],
	}
	var names: Array = sets[set_name] if sets.has(set_name) else sets.humans
	var x := 0.0
	for n in names:
		var m: Node3D = load("res://assets/models/%s.glb" % n[0]).instantiate()
		add_child(m)
		var ap := AnimUtil.setup(m)
		var body := Motion.apply(ap, n[1])
		var w := 2.6
		m.position = Vector3(x, 0, 0)
		figs.append([n[0], m, ap])
		print("TEST motion ", n[0], " body=", body, " anims=", ap.get_animation_list() if ap else [])
		x += w
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var shots := [["walk", [0.0, 0.25, 0.5, 0.75]], ["run", [0.0, 0.25, 0.5]], ["idle", [0.3]], ["attack", [0.0, 0.38, 0.47, 0.6, 0.8]],
		["strafe_l", [0.0, 0.25, 0.5, 0.75]], ["graze", [0.3]]]
	var cell := 300
	for view in ["side", "front"]:
		for s in shots:
			var any := false
			for f in figs:
				any = any or (f[2] and f[2].has_animation(s[0]))
			if not any:
				continue
			var sheet := Image.create(cell * figs.size(), cell * s[1].size(), false, Image.FORMAT_RGBA8)
			for ti in s[1].size():
				var t: float = s[1][ti]
				for fi in figs.size():
					var f: Array = figs[fi]
					var ap: AnimationPlayer = f[2]
					if ap == null:
						continue
					var an: String = s[0] if ap.has_animation(s[0]) else "idle"
					ap.play(an)
					ap.seek(t * ap.get_animation(an).length, true)
					ap.pause()
				for fi in figs.size():
					var f: Array = figs[fi]
					var m: Node3D = f[1]
					m.rotation.y = PI / 2 if view == "side" else PI / 5
					var h := 0.0
					for mi in m.find_children("*", "MeshInstance3D", true, false):
						h = maxf(h, mi.get_aabb().end.y)
					cam.size = maxf(h * 1.25, 0.6)
					cam.position = m.position + Vector3(0, h * 0.5, 6)
					cam.look_at(m.position + Vector3(0, h * 0.5, 0))
					for o in figs:
						o[1].visible = o == f
					await get_tree().process_frame
					await get_tree().process_frame
					var img := get_viewport().get_texture().get_image()
					var sz := img.get_size()
					var side := mini(sz.x, sz.y)
					var reg := img.get_region(Rect2i((sz.x - side) / 2, (sz.y - side) / 2, side, side))
					reg.resize(cell, cell)
					reg.convert(Image.FORMAT_RGBA8)
					sheet.blit_rect(reg, Rect2i(0, 0, cell, cell), Vector2i(fi * cell, ti * cell))
			sheet.save_png("%s/motion_%s_%s_%s.png" % [dir, set_name, view, s[0]])
	get_tree().quit()
