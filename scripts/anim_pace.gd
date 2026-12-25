extends Node
## Leistung: Animationen von Figuren in der Ferne nur in jedem zweiten Bild rechnen, außerhalb des Blickfelds nur in jedem
## sechsten. Bei 60 Figuren kostete das Rechnen der Knochen sonst mehrere Millisekunden je Bild.
const NEAR := 18.0    # bis hierhin immer in jedem Bild
const LOOK := 0.35    # so oft wird neu eingeteilt (s)

var _t := 0.0
var _n := 0
var _slow := {}   # AnimationPlayer -> [Takt, Versatz, aufgelaufene Zeit]


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = LOOK
		_sort()
	_n += 1
	for a in _slow.keys():
		if not is_instance_valid(a):
			_slow.erase(a)
			continue
		var e: Array = _slow[a]
		e[2] += delta
		if (_n + e[1]) % e[0] == 0:
			if a.can_process():
				a.advance(e[2])
			e[2] = 0.0


func _sort() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var seen := {}
	for g in ["enemies", "workers"]:
		for f in get_tree().get_nodes_in_group(g):
			if f.process_mode == Node.PROCESS_MODE_DISABLED or f.anim == null or not is_instance_valid(f.anim):
				continue
			var at: Vector3 = f.global_position
			var every := 1
			if cam.global_position.distance_squared_to(at) > NEAR * NEAR:
				every = 2 if cam.is_position_in_frustum(at + Vector3.UP) or cam.is_position_in_frustum(at + Vector3.UP * 3.0) else 6
			if every > 1:
				seen[f.anim] = true
				if _slow.has(f.anim):
					_slow[f.anim][0] = every
				else:
					f.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
					_slow[f.anim] = [every, _slow.size(), 0.0]
	for a in _slow.keys():
		if is_instance_valid(a) and not seen.has(a):   # wieder nah, gestorben oder eingeschlafen: normal weiter
			a.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
			_slow.erase(a)
