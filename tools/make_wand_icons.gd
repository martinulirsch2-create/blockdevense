extends Node
## Rendert die Zauberstab-Symbole assets/icons/wand_*.png (128 px, durchsichtig) aus Zauberstab_1..3.glb:
## schräg von links unten nach rechts oben, Spitze oben rechts. Mit SIDE=1 zusätzlich Seitenansichten (Prüfung).
const WANDS := {"wand_arcane": 1, "wand_frost": 2, "wand_fire": 3}


func _shot(vp: SubViewport, path: String, px: int) -> void:
	for i in 6:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	img.save_png(path)


func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.72, 0.68)
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.3
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.05
	cam.position = Vector3(0, 0, 3)
	root.add_child(cam)
	cam.current = true
	var side := OS.get_environment("SIDE") != ""
	for id in WANDS:
		var w := preload("res://scripts/anim_util.gd").wand_model(WANDS[id])
		root.add_child(w)
		if side:
			cam.size = 1.05
			for k in 2:
				w.rotation = Vector3(0, PI / 2 * k, 0)
				await _shot(vp, OS.get_environment("SHOT_DIR") + "/side_%s_%d.png" % [id, k], 256)
		w.rotation = Vector3(0, 0.5, -PI / 4)   # schräg, Spitze rechts oben
		cam.size = 0.8
		await _shot(vp, "res://assets/icons/%s.png" % id, 128)
		print("ICON ", id)
		w.queue_free()
		await get_tree().process_frame
	get_tree().quit()
