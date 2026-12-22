extends Node3D
## Alle Figuren in Bewegung: je Figur eine Zeile (Gehen, Rennen, Angriff), dazu die Knochenstellungen als JSON
## (tools/rig_check.py misst damit, wie stark sich die Haut verzerrt). BD_FIGS = "name:art,...", SHOT_DIR, BD_TAG.
const AnimUtil := preload("res://scripts/anim_util.gd")

func _ready() -> void:
	var S := OS.get_environment("SHOT_DIR")
	var tag := OS.get_environment("BD_TAG")
	var dir := OS.get_environment("BD_DIR")   # Probeordner für neue Modelle
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.65, 0.75)
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	add_child(sun)
	var cam := Camera3D.new()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var dump := {}
	var list := OS.get_environment("BD_FIGS").split(",")
	const C := 240
	var rows := []
	for e in list:
		var nm := e.get_slice(":", 0)
		var m: Node3D = load("res://%s/%s.glb" % [dir if ResourceLoader.exists("res://%s/%s.glb" % [dir, nm]) else "assets/models", nm]).instantiate()
		add_child(m)
		var ap := AnimUtil.setup(m, e.get_slice(":", 1))
		var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
		var h := 0.0
		var w := 0.0
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var bb: AABB = mi.get_aabb()
			h = maxf(h, bb.end.y)
			w = maxf(w, maxf(bb.size.x, bb.size.z))
		cam.size = maxf(h, w) * 1.2
		var bind := {}   # Bindehaltung der Haut (kann von der Ruhehaltung der Knochen abweichen)
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			if mi.skin:
				for k in mi.skin.get_bind_count():
					var bi: int = mi.skin.get_bind_bone(k) if mi.skin.get_bind_name(k) == &"" else sk.find_bone(mi.skin.get_bind_name(k))
					bind[bi] = mi.skin.get_bind_pose(k)
		var row := Image.create(C * 9, C, false, Image.FORMAT_RGBA8)
		var names := []
		for i in sk.get_bone_count():
			names.append(sk.get_bone_name(i))
		var rec := {"bones": names, "poses": {}}
		var col := 0
		for v in [["walk", 0.0, 0], ["walk", 0.25, 1], ["walk", 0.5, 0], ["walk", 0.75, 1], ["run", 0.05, 0], ["attack", 0.38, 1], ["attack", 0.48, 1], ["attack", 0.62, 0], ["cast", 0.5, 1]]:
			var an: String = v[0]
			if not ap.has_animation(an):
				an = {"run": "hop", "attack": "graze"}.get(an, "idle")
				if not ap.has_animation(an):
					an = "idle"
			ap.play(an)
			ap.seek(v[1] * ap.get_animation(an).length, true)
			ap.pause()
			m.rotation.y = PI / 2 if v[2] == 0 else PI / 6
			var at := Vector3(0, h * 0.5, 0)
			cam.look_at_from_position(at + Vector3(0, 0, 12), at)
			for k in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var mats := []
			for i in sk.get_bone_count():
				var t: Transform3D = sk.get_bone_global_pose(i) * (bind[i] if bind.has(i) else sk.get_bone_global_rest(i).affine_inverse())
				mats.append([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z])
			rec.poses["%s_%s" % [an, v[1]]] = mats
			var img := get_viewport().get_texture().get_image()
			var s := mini(img.get_width(), img.get_height())
			var reg := img.get_region(Rect2i((img.get_width() - s) / 2, (img.get_height() - s) / 2, s, s))
			reg.resize(C, C, Image.INTERPOLATE_LANCZOS)
			reg.convert(Image.FORMAT_RGBA8)
			row.blit_rect(reg, Rect2i(0, 0, C, C), Vector2i(col * C, 0))
			col += 1
		dump[nm] = rec
		rows.append(row)
		m.free()
	for part in ceili(rows.size() / 6.0):
		var n := mini(6, rows.size() - part * 6)
		var sheet := Image.create(C * 9, C * n, false, Image.FORMAT_RGBA8)
		for i in n:
			sheet.blit_rect(rows[part * 6 + i], Rect2i(0, 0, C * 9, C), Vector2i(0, i * C))
		sheet.save_png("%s/rigs%s_%d.png" % [S, tag, part])
	var f := FileAccess.open("%s/rigs%s.json" % [S, tag], FileAccess.WRITE)
	f.store_string(JSON.stringify(dump))
	f.close()
	print("TEST figuren ", dump.keys())
	print("TEST DONE")
	get_tree().quit()
