extends Node
## Bilder vom Pyramideninneren mit Hinweisen für Meshy (Innenraum passend zur Pyramide).
func _shot(n: String) -> void:
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/" + n + ".png")
func _note(text: String, pos: Vector2, size: Vector2) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.78)
	sb.set_content_margin_all(10)
	pc.add_theme_stylebox_override("panel", sb)
	pc.position = pos
	pc.custom_minimum_size = size
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(1, 0.93, 0.75))
	pc.add_child(l)
	return pc
func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): print("TEST TIMEOUT"); get_tree().quit())
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.game_over = true
	main.hour = 12.0
	main.trickle_timer = 9999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		e.free()
	var lm: Dictionary = {}
	for l in main.landmarks:
		if l.kind == "pyramid":
			lm = l
			break
	var fr: Array = main._desert_frame(lm)
	var fw: Vector2i = fr[0]
	var c := Vector2(lm.center) + Vector2(0.5, 0.5)
	var p = main.player
	p.hud.visible = false
	var ui := CanvasLayer.new()
	ui.layer = 50
	add_child(ui)
	var help := Node3D.new()
	add_child(help)
	for k in 3:   # Arbeitslicht fürs Foto (im Spiel nur Öllampen)
		var lt := OmniLight3D.new()
		lt.omni_range = 14.0
		lt.light_energy = 1.4
		lt.position = Vector3(c.x + fw.x * (k * 6 - 4), lm.h + 4.5, c.y + fw.y * (k * 6 - 4))
		help.add_child(lt)
	var shots := {}
	# 1) Halle von der Tür aus
	p.global_position = Vector3(c.x + fw.x * 6.0, lm.h + 0.2, c.y + fw.y * 6.0)
	p.rotation.y = atan2(fw.x, fw.y)
	p.cam.rotation.x = 0.05
	await get_tree().create_timer(2.0).timeout
	shots.hall = ImageTexture.create_from_image(get_viewport().get_texture().get_image())
	# 2) Grabkammer aus der Halle
	var sd: Vector2i = fr[1]
	p.global_position = Vector3(c.x + sd.x * 2.0, lm.h + 0.2, c.y + sd.y * 2.0)
	p.rotation.y = atan2(-sd.x, -sd.y)
	await get_tree().create_timer(1.0).timeout
	shots.chamber = ImageTexture.create_from_image(get_viewport().get_texture().get_image())
	# 3) Außen: Pyramide mit Tür (Stil/Farbe zum Abgleich)
	help.visible = false
	p.global_position = Vector3(c.x + fw.x * 48.0, main.h_at(int(c.x + fw.x * 48.0), int(c.y + fw.y * 48.0)) + 1.5, c.y + fw.y * 48.0)
	p.rotation.y = atan2(fw.x, fw.y)   # Blick zur Tür
	p.cam.rotation.x = 0.12
	await get_tree().create_timer(2.5).timeout
	shots.outside = ImageTexture.create_from_image(get_viewport().get_texture().get_image())
	# Blatt zusammensetzen
	var sv := SubViewport.new()   # festes 1920x1080-Blatt, unabhängig von Fenster/Skalierung
	sv.size = Vector2i(1920, 1080)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sv)
	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.09, 0.07)
	bg.size = Vector2(1920, 1080)
	sv.add_child(bg)
	var pic := func(tex: Texture2D, pos: Vector2, size: Vector2, cap: String) -> void:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.position = pos
		tr.size = size
		tr.clip_contents = true
		bg.add_child(tr)
		var n := _note(cap, pos + Vector2(8, 8), Vector2(size.x - 16, 0))
		bg.add_child(n)
	pic.call(shots.hall, Vector2(16, 16), Vector2(1000, 562), "1  CURRENT INTERIOR (block placeholder) – main hall seen from the entrance corridor. REPLACE THIS.")
	pic.call(shots.outside, Vector2(16, 594), Vector2(492, 277), "2  EXTERIOR (existing model) – match this sandstone colour & style")
	pic.call(shots.chamber, Vector2(524, 594), Vector2(492, 277), "3  burial chamber (2x, left + right)")
	var title := Label.new()
	title.text = "Blockdevense – desert pyramid INTERIOR for Meshy"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	title.position = Vector2(1040, 16)
	bg.add_child(title)
	# Grundriss (1 Feld = 1 m), Tür unten
	var plan := Control.new()
	plan.position = Vector2(1040, 60)
	plan.size = Vector2(860, 520)
	bg.add_child(plan)
	var S := 16.0
	var o := Vector2(430, 136)   # Hallenmitte
	var free := func(u0: int, v0: int, u1: int, v1: int, col: Color) -> void:
		plan.draw_rect(Rect2(o + Vector2(u0, v0) * S, Vector2(u1 - u0 + 1, v1 - v0 + 1) * S), col)
	plan.draw.connect(func():
		plan.draw_rect(Rect2(o + Vector2(-14, -8) * S, Vector2(29, 30) * S), Color(0.36, 0.28, 0.2))
		var sand := Color(0.86, 0.74, 0.52)
		free.call(-6, -6, 6, 6, sand)                 # Halle
		free.call(-1, 7, 1, 20, sand.darkened(0.08))  # Gang + Halleneingang
		free.call(-7, -1, -7, 1, sand)                # Seitenöffnungen
		free.call(7, -1, 7, 1, sand)
		free.call(-12, -2, -8, 2, sand.darkened(0.12))  # Grabkammern
		free.call(8, -2, 12, 2, sand.darkened(0.12))
		for q in [Vector2(-4, -4), Vector2(4, -4), Vector2(-4, 4), Vector2(4, 4)]:
			free.call(int(q.x), int(q.y), int(q.x), int(q.y), Color(0.45, 0.35, 0.25))
		plan.draw_rect(Rect2(o + Vector2(-1, 21) * S, Vector2(3, 1) * S), Color(0.9, 0.3, 0.2))   # Tür im Modell
		plan.draw_circle(o + Vector2(0.5, 0.5) * S, 4, Color(0.9, 0.2, 0.2)))
	var lab := func(t: String, at: Vector2, size := 14) -> void:
		var l := Label.new()
		l.text = t
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", Color(0.1, 0.07, 0.04) if size < 14 else Color(1, 0.93, 0.75))
		l.position = at
		plan.add_child(l)
	lab.call("HALL 13 x 13 m\nheight 6 m\n4 pillars 1x1 m", o + Vector2(-4.2, -1.5) * S, 12)
	lab.call("CORRIDOR\n3 m wide\n2 m high\n13 m long", o + Vector2(2.3, 12) * S)
	lab.call("BURIAL\nCHAMBER\n5x5 m, 3 m high", o + Vector2(-14, 3.3) * S)
	lab.call("BURIAL\nCHAMBER\n5x5 m, 3 m high", o + Vector2(8, 3.3) * S)
	lab.call("ENTRANCE (door of the\nexisting pyramid, +Z)", o + Vector2(2.5, 20) * S)
	lab.call("● origin = hall centre, floor y = 0", o + Vector2(-14, 27.9) * S)
	lab.call("hall → corridor opening 3 m wide x 4 m high\nhall → chambers openings 3 m wide x 3 m high\nwhole interior must fit 27 m (X) x 29 m (Z) x 7 m (Y)", o + Vector2(-14, 23.2) * S)
	var notes := _note("""NOTES FOR MESHY (prompt):
• Ancient Egyptian tomb interior, hollow rooms seen from INSIDE (normals facing inward). No outer pyramid shell – the exterior model already exists.
• Exact layout & sizes as in the floor plan (1 unit = 1 m, Y up). Floor perfectly flat and walkable at y = 0, pivot at hall centre floor, corridor points to +Z.
• Warm sandstone, same colour as picture 2 (≈ #D2B07A). Large worn blocks, hieroglyph reliefs and painted friezes (ochre, faded blue/red), cracks, sand piles in corners.
• Hall: 4 square carved pillars, oil-lamp wall niches, low stone dais at the back wall (treasure chest 1 m wide stands there). Keep the floor between pillars free.
• Each burial chamber: one stone sarcophagus against the back wall, some urns/pottery.
• Game-ready low-poly: ≤ 40k triangles total, PBR textures 2K, no lights/cameras, closed ceilings.""", Vector2(1040, 700), Vector2(864, 0))
	bg.add_child(notes)
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	sv.get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/pyramid_meshy_sheet.png")
	print("TEST pyramid at ", lm.center, " face ", fw, " h ", lm.h)
	print("TEST DONE")
	get_tree().quit()
