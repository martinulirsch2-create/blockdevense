extends Node
## Wasserfälle: ein fester an einer Bachstufe und einer in einen selbst gegrabenen Graben (s_wf_*.jpg).
var m: Node3D
var cam := Camera3D.new()


func pic(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(OS.get_environment("SHOT_DIR") + "/s_wf_%s.jpg" % n, 0.9)


func look(from: Vector3, to: Vector3) -> void:
	from.y = maxf(from.y, m.ground_y(from.x, from.z) + 0.8)
	cam.look_at_from_position(from, to)
	m.player.global_position = from + Vector3.UP * 30.0


func _ready() -> void:
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(2.0).timeout
	m.autosave_t = -1e9
	m.hour = 10.5
	m.player.set_physics_process(false)
	for c in m.get_children():
		if c is CanvasLayer:
			c.visible = false
	add_child(cam)
	cam.fov = 65
	cam.make_current()
	var drop_h := 0.0
	var fall := Vector2i.ZERO
	var dir := Vector2i.RIGHT
	for q: Vector2i in m.stream_cells:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if m.stream_cells.has(q + d) and m.stream_cells[q] - m.stream_cells[q + d] > drop_h:
				drop_h = m.stream_cells[q] - m.stream_cells[q + d]
				fall = q + d
				dir = d
	print("TEST fester Fall ", drop_h, " ", fall)
	var f := Vector3(fall.x + 0.5, m.stream_cells[fall], fall.y + 0.5)
	var o := Vector3(dir.x, 0, dir.y)
	look(f + o * 5.0 + o.cross(Vector3.UP) * 2.0 + Vector3.UP * 1.8, f + Vector3.UP * drop_h * 0.4)
	await get_tree().create_timer(2.0).timeout
	await pic("fest")
	# Graben quer zum Bach
	var best := Vector2i.ZERO
	var bd := INF
	for q: Vector2i in m.stream_cells:
		if m.stream_dir.has(q) and Vector2(q).length() < bd and Vector2(q).length() > 25.0:
			bd = Vector2(q).length()
			best = q
	var sd: Vector2 = m.stream_dir[best]
	var side := Vector2i(roundi(-sd.y), roundi(sd.x)) if absf(sd.x) != absf(sd.y) else Vector2i(1, 0)
	if absi(side.x) + absi(side.y) != 1:
		side = Vector2i(1, 0)
	var e := best
	while m.stream_cells.has(e):
		e += side
	var al := Vector2i(side.y, side.x)
	var top: int = m.stream_cells[best]
	for i in 12:
		for j in range(-1, 2):
			var c := e + side * i + al * j
			m._dig_apply(c.x, c.y, top - (1 if i == 0 else 5))
	m.live_water.wake(best)
	while not m.live_water.running:
		await get_tree().process_frame
	var g := Vector3(e.x + 0.5, top, e.y + 0.5)
	var s3 := Vector3(side.x, 0, side.y)
	for t in 3:
		look(g + s3 * (7.0 if t < 2 else 4.0) + s3.cross(Vector3.UP) * [0.6, 1.0, 1.2][t] + Vector3.UP * [0.2, -1.8, 1.8][t], g + s3 * 1.0 + Vector3.DOWN * 1.8)
		await get_tree().create_timer(2.5).timeout
		await pic("graben%d" % t)
	print("TEST DONE")
	get_tree().quit()
