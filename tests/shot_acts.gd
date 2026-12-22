extends Node
## Arbeitsbewegungen als Bilderreihe: je Arbeit ein Arbeiter pro Schlüsselphase nebeneinander.
## ACTS=chop,mine (Standard: alle), SHOT_DIR = Zielordner.
const JOB := {"drink": "farm", "chop": "wood", "mine": "stone", "hoe": "farm", "pick": "farm", "sow": "farm", "angle": "fish", "stir": "cook", "scoop": "pitch",
	"hammer": "mason", "saw": "saw", "carve": "fletch", "shovel": "coal", "shoot": "hunt", "crank": "ballista"}


func _ready() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	main.hour = 12.0
	main.player.set_physics_process(false)
	for n in main.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var floor_y := 60.0
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	fl.mesh.size = Vector2(60, 60)
	fl.material_override = StandardMaterial3D.new()
	fl.material_override.albedo_color = Color(0.3, 0.4, 0.25)
	main.add_child(fl)
	fl.global_position = Vector3(0, floor_y, 0)
	var cam := Camera3D.new()
	cam.fov = 32.0
	main.add_child(cam)
	cam.current = true
	var want := OS.get_environment("ACTS")
	var list: PackedStringArray = want.split(",") if want != "" else PackedStringArray(JOB.keys())
	for act in list:
		var ks: Array = preload("res://scripts/work_pose.gd").ACTS[act].keys
		var ws := []
		for i in ks.size():
			var w = main.spawn_worker("A%d" % i, {}, true)
			w.set_job(JOB[act], true)
			w.set_physics_process(false)
			w.global_position = Vector3(i * 2.2, floor_y, 0)
			w.rotation.y = 0.0
			w.label.visible = false
			w._show_craft_tool(true)
			if w.farm_bucket:
				w.farm_bucket.visible = false
			w.pose.act = act
			if act == "shoot":
				w.bow_node.visible = true
				w.pose.draw = ks[i][0]
				w._bow_string()
			w.pose.phase = minf(ks[i][0], 0.999)
			var tr := MeshInstance3D.new()   # Stamm bzw. Stein im Arbeitsabstand
			tr.mesh = CylinderMesh.new()
			tr.mesh.top_radius = 0.28
			tr.mesh.bottom_radius = 0.28
			tr.mesh.height = 3.0 if act == "chop" else 0.9
			main.add_child(tr)
			tr.global_position = w.global_position + Vector3(0, tr.mesh.height / 2.0, 1.5)
			tr.visible = act in ["chop", "mine"]
			ws.append(w)
			ws.append(tr)
		await get_tree().create_timer(0.7).timeout
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = ks.size() * 1.5 + 0.6
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		for w in ws:
			if w is MeshInstance3D:
				w.visible = false
		for v in [["a", -0.6], ["b", PI - 0.9]]:   # schräg von vorn, schräg von hinten
			for i in ks.size():
				ws[i * 2].global_position = Vector3(i * 1.5, floor_y, 0)
				ws[i * 2].rotation.y = v[1]
			var mid := Vector3((ks.size() - 1) * 0.75, floor_y + 0.95, 0)
			cam.global_position = mid + Vector3(0, 1.5, 12)
			cam.look_at(mid)
			await get_tree().create_timer(0.3).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/act_%s_%s.png" % [act, v[0]])
		if act in ["chop", "mine"]:   # Treffer von der Seite, mit Stamm
			cam.size = 3.4
			ws[0].rotation.y = 0.0
			ws[0].global_position = Vector3(0, floor_y, 0)
			ws[1].visible = true
			ws[1].global_position = Vector3(0, floor_y + ws[1].mesh.height / 2.0, 1.3 if act == "chop" else 1.4)
			for k in range(2, ws.size(), 2):
				ws[k].global_position.x = 50.0
			cam.global_position = Vector3(-6, floor_y + 1.6, 0.6)
			cam.look_at(Vector3(0, floor_y + 0.95, 0.6))
			await get_tree().create_timer(0.3).timeout
			get_viewport().get_texture().get_image().save_png(dir + "/act_%s_side.png" % act)
		for w in ws:
			w.free()
	print("TEST DONE")
	get_tree().quit()
