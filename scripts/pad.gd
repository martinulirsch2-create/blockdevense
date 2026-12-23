extends Node
## Controller: übersetzt Knöpfe und Sticks in die gerade belegten Tasten, damit überall sonst nichts geändert werden muss.
## Im Spiel: linker Stick laufen, rechter Stick umsehen. In Menüs: linker Stick bewegt den Mauszeiger, A klickt, B schließt.

const DEAD := 0.2
const LOOK := 900.0     # Pixel je Sekunde bei vollem Ausschlag
const POINTER := 800.0
const PLAY := {JOY_BUTTON_A: "jump", JOY_BUTTON_B: "dash", JOY_BUTTON_X: "interact", JOY_BUTTON_Y: "inventory", JOY_BUTTON_LEFT_STICK: "sprint",
	JOY_BUTTON_DPAD_UP: "build_menu", JOY_BUTTON_DPAD_LEFT: "workers_menu", JOY_BUTTON_DPAD_RIGHT: "map", JOY_BUTTON_DPAD_DOWN: "skill_book", JOY_BUTTON_BACK: "wheel",
	JOY_BUTTON_RIGHT_STICK: "tear_down"}
## Für die Übersicht in den Einstellungen
const HELP := [["Left stick", "walk"], ["Right stick", "look around"], ["RT", "hit, mine, build"], ["LT", "rotate building, block"], ["A", "jump"], ["B", "Dash"], ["X", "use, talk, open"], ["Y", "Inventory"],
	["LB / RB", "choose hotbar slot"], ["L3", "sprint"], ["R3 (hold)", "demolish"], ["D-pad up", "Build menu"], ["D-pad left", "Workers"], ["D-pad right", "Map"], ["D-pad down", "Talent tree"], ["Back (hold)", "choose arrow type / spell (hold)"], ["Start", "Menu / close"]]

var held := {}      # Knopf -> gesendetes Ereignis, damit das Loslassen genau dazu passt
var walking := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _menu() -> bool:
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton:
		_button(e.button_index, e.pressed)
		get_viewport().set_input_as_handled()
	elif e is InputEventJoypadMotion and e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		_trigger(e.axis, e.axis_value)
		get_viewport().set_input_as_handled()


func _trigger(axis: int, v: float) -> void:
	var k := 100 + axis
	if v > 0.5 and not held.has(k):
		_press(k, _event("attack" if axis == JOY_AXIS_TRIGGER_RIGHT else "demolish"))
	elif v < 0.35:
		_release(k)


func _button(b: int, down: bool) -> void:
	if not down:
		_release(b)
	elif b == JOY_BUTTON_START or b == JOY_BUTTON_B and _menu():
		_press(b, _key(KEY_ESCAPE))
	elif b == JOY_BUTTON_A and _menu():
		_press(b, _mouse(MOUSE_BUTTON_LEFT))
	elif b in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_press(b, _mouse(MOUSE_BUTTON_WHEEL_UP if b == JOY_BUTTON_LEFT_SHOULDER else MOUSE_BUTTON_WHEEL_DOWN))
	elif PLAY.has(b):
		_press(b, _event(PLAY[b]))


func _press(k: int, ev: InputEvent) -> void:
	held[k] = ev
	ev.pressed = true
	Input.parse_input_event(ev)


func _release(k: int) -> void:
	if held.has(k):
		var ev: InputEvent = held[k].duplicate()
		ev.pressed = false
		held.erase(k)
		Input.parse_input_event(ev)


func _key(k: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	return ev


func _mouse(b: MouseButton) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = b
	ev.position = get_viewport().get_screen_transform() * get_viewport().get_mouse_position()
	ev.global_position = ev.position
	return ev


## Die Taste oder Maustaste, die gerade zu dieser Aktion gehört.
func _event(action: String) -> InputEvent:
	var src: InputEvent = InputMap.action_get_events(action)[0]
	return _mouse(src.button_index) if src is InputEventMouseButton else src.duplicate()


func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var v := Vector2(Input.get_joy_axis(0, x), Input.get_joy_axis(0, y))
	return Vector2.ZERO if v.length() < DEAD else v.normalized() * (minf(v.length(), 1.0) - DEAD) / (1.0 - DEAD)


func _process(delta: float) -> void:
	if Input.get_connected_joypads().is_empty() and not walking:
		return
	drive(_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y), _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y), delta)


func drive(l: Vector2, r: Vector2, delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.01)   # Zeitlupe bremst den Blick nicht
	var menu := _menu()
	var go := Vector2.ZERO if menu else l
	if go != Vector2.ZERO or walking:   # nur eingreifen, wenn der Stick benutzt wird: sonst stört er die Tastatur
		walking = go != Vector2.ZERO
		for m in [["move_left", -go.x], ["move_right", go.x], ["move_forward", -go.y], ["move_back", go.y]]:
			if m[1] > 0.0:
				Input.action_press(m[0], m[1])
			else:
				Input.action_release(m[0])
	if menu:
		if l != Vector2.ZERO:
			get_viewport().warp_mouse(get_viewport().get_mouse_position() + l * l.length() * POINTER * delta)
		if absf(r.y) > 0.5 and Engine.get_process_frames() % 6 == 0:   # Listen rollen
			var w := _mouse(MOUSE_BUTTON_WHEEL_DOWN if r.y > 0.0 else MOUSE_BUTTON_WHEEL_UP)
			w.pressed = true
			Input.parse_input_event(w)
	elif r != Vector2.ZERO:
		var mo := InputEventMouseMotion.new()
		mo.relative = r * r.length() * LOOK * delta
		Input.parse_input_event(mo)
