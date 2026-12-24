extends "res://tests/shot_all.gd"
## Warenstapel, wie sie in den Lagern liegen: s_goods.jpg
const KINDS := ["wood", "stick", "stone", "pebble", "iron_ore", "copper_ore", "silver_ore", "coal", "crystal", "dirt", "arrow", "fish", "cooked_fish", "plank", "stone_brick", "iron_bar", "copper_bar", "silver_bar", "wool", "hide", "egg", "bread", "potato", "carrot", "wheat", "flour", "pitch", "stone_ball"]


func _ready() -> void:
	var W: Node3D = load("res://scripts/world.gd").new()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.52, 0.45)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.85, 1)
	env.environment.ambient_light_energy = 0.5
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35
	add_child(cam)
	for i in KINDS.size():
		for q in W._pile(KINDS[i], Vector3((i % 7 - 3) * 0.62, 0, (i / 7 - 1.5) * 0.72)):
			add_child(q)
	cam.position = Vector3(0, 3.4, 4.4)
	cam.look_at(Vector3(0, 0, 0.1))
	for q in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_goods.jpg")
	print("TEST Waren ", KINDS.size())
	get_tree().quit()
