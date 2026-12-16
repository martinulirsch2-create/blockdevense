extends Node3D
## Menschenfiguren nebeneinander in Angriffs- und Laufposen. SHOT_DIR = Zielordner.

const AnimUtil := preload("res://scripts/anim_util.gd")
const ALL := ["orc", "witch", "player", "worker_warrior", "skeleton", "dwarf", "dark_knight", "troll"]
var aps := []
var MODELS: Array = ALL


func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + name + ".png")


func _pose(anim: String, t: float) -> void:
	for ap in aps:
		if ap.has_animation(anim):
			ap.play(anim)
			ap.seek(t * ap.current_animation_length, true)
			ap.pause()


func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.75, 0.8, 0.85)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	add_child(sun)
	var side := OS.get_environment("SIDE") == "1"
	if OS.get_environment("MODELS") != "":
		MODELS = OS.get_environment("MODELS").split(",")
	for i in MODELS.size():
		var m: Node3D = load("res://assets/models/" + MODELS[i] + ".glb").instantiate()
		add_child(m)
		var mot := "melee"
		var ap: AnimationPlayer = AnimUtil.setup(m, mot)
		if ap:
			aps.append(ap)
		m.position = Vector3((i - (MODELS.size() - 1) / 2.0) * 1.5, 0, 0)
		m.rotation.y = -PI / 2 if side else 0.0
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.3, 1.5 + 1.6 * MODELS.size())
	cam.fov = 55
	add_child(cam)
	cam.look_at(Vector3(0, 0.9, 0))
	for p in [["attack", 0.0], ["attack", 0.38], ["attack", 0.47], ["attack", 0.6], ["walk", 0.25]]:
		_pose(p[0], p[1])
		await _shot("rig_%s_%02d%s" % [p[0], int(p[1] * 100), "_side" if side else ""])
	print("TEST DONE ", aps.size())
	get_tree().quit()
