extends Node
## Frost- und Hitzerand (Shader aus hud.gd) auf grauem Grund, je zwei Stärken.
func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.3, 0.42, 0.28)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var c := ColorRect.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = preload("res://scripts/hud.gd").CLIMATE_SHADER
	c.material = m
	add_child(c)
	var out: Image
	var i := 0
	for v in [[0.4, 0.0], [1.0, 0.0], [0.0, 0.4], [0.0, 1.0]]:
		m.set_shader_parameter("cold", v[0])
		m.set_shader_parameter("heat", v[1])
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		var im := get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.resize(800, 450)
		print("TEST Mitte ", im.get_pixel(400, 225), " Rand ", im.get_pixel(4, 225))
		if out == null:
			out = Image.create(1600, 900, false, Image.FORMAT_RGB8)
		out.blit_rect(im, Rect2i(0, 0, 800, 450), Vector2i(i % 2 * 800, i / 2 * 450))
		i += 1
	out.save_png(OS.get_environment("SHOT_DIR") + "/climate.png")
	print("TEST DONE")
	get_tree().quit()
