extends Camera3D
## Zuschauen: Die Kamera folgt einem Mitspieler (nach dem Tod 15 s lang, nach dem Spielende bis man weitergeht).
## Maus dreht die Sicht um die Figur, Leertaste/Linksklick wechselt zur nächsten Figur.
## Ohne Mitspieler (oder nach dem Spielende) schaut man auch Arbeitern, Bewohnern und Gegnern zu.

signal finished

var time_left := -1.0      # < 0: ohne Ende (Spielende)
var target: Node3D = null
var yaw := 0.0
var pitch := -0.35
var dist := 5.5
var others_only := true    # nach dem Tod: nur Mitspieler (und notfalls das Lager)
var _i := 0


func _ready() -> void:
	far = 600.0
	current = true
	if not Game.ui_open:   # Spielende: die Übersicht ist offen und braucht den Mauszeiger
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	next_target(0)


## Wen kann man gerade anschauen? Erst die Mitspieler, dann (beim Spielende) alle anderen.
func candidates() -> Array:
	var c: Array = []
	for r in Net.remotes.values():
		if is_instance_valid(r) and not r.get("down"):
			c.append(r)
	if not others_only or c.is_empty():
		for g in ["workers", "inhabitants"]:
			for n in get_tree().get_nodes_in_group(g):
				if n is Node3D and n.visible and (not n.has_method("is_alive") or n.is_alive()):
					c.append(n)
		if not others_only:
			var foes := get_tree().get_nodes_in_group("enemies").filter(func(e): return e.hp > 0)
			foes.sort_custom(func(a, b): return a.global_position.length() < b.global_position.length())
			c.append_array(foes.slice(0, 6))   # die Gegner, die dem Lager am nächsten sind
	return c


func next_target(step := 1) -> void:
	var c := candidates()
	if c.is_empty():
		target = null
		return
	_i = posmod(_i + step, c.size())
	target = c[_i]
	if target.get("target_rot") != null:
		yaw = target.target_rot + PI
	else:
		yaw = target.global_rotation.y + PI


## Name dessen, dem man zuschaut (für die Anzeige unten).
func target_name() -> String:
	if target == null or not is_instance_valid(target):
		return "the camp"
	for k in ["worker_name", "npc_name"]:
		if target.get(k) != null:
			return str(target.get(k))
	if target.get("label") is Label3D and target.label.text != "":
		return target.label.text.get_slice("\n", 0).get_slice(" /", 0)
	if target.get("kind") != null:
		return "an enemy"
	return "someone"


func _unhandled_input(e: InputEvent) -> void:
	if Game.ui_open and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= e.relative.x * 0.004
		pitch = clampf(pitch - e.relative.y * 0.004, -1.2, 0.4)
	elif (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or e.is_action_pressed("jump"):
		next_target()
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
		dist = maxf(2.5, dist - 0.5)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		dist = minf(14.0, dist + 0.5)


func _process(delta: float) -> void:
	if time_left >= 0.0:
		time_left -= delta
		if time_left <= 0.0:
			finished.emit()
			return
	if target == null or not is_instance_valid(target) or (target.get("down") == true) or (target.get("hp") != null and target.hp <= 0 and not target.is_in_group("inhabitants")):
		next_target(0)
	var focus := Vector3(0, 4.0, 0)   # niemand da: das Lagerfeuer
	if target and is_instance_valid(target):
		focus = target.global_position
	focus += Vector3.UP * 1.6
	var off := Vector3(sin(yaw), 0, cos(yaw)) * cos(pitch) * dist + Vector3.UP * (-sin(pitch) * dist)
	var want := focus + off
	# nicht durch Wände schauen: Kamera vor das erste Hindernis ziehen
	var q := PhysicsRayQueryParameters3D.create(focus, want, 1)
	if target is CollisionObject3D:
		q.exclude = [target.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		want = hit.position + (focus - want).normalized() * 0.3
	global_position = global_position.lerp(want, minf(1.0, 10.0 * delta)) if global_position.distance_to(want) < 30.0 else want
	look_at(focus, Vector3.UP)
