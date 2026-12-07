extends CanvasLayer
## Ladebildschirm aus dem Bild des Spielers (assets/ui/loading.png).
## Das Bild wird auf den ganzen Bildschirm gestreckt.
## Liegt an der Wurzel und bleibt über den Szenenwechsel stehen; die goldene Füllung
## wächst, während die Welt lädt, danach blendet er aus.
## Aufruf: LoadingScreen.go(get_tree()) statt change_scene_to_file("res://main.tscn").

const BG := preload("res://assets/ui/loading.png")
const FILL := preload("res://assets/ui/loading_fill.png")
const TROUGH := Rect2(139, 683, 710, 47)   # leere Rinne in loading.png (Pixel)

var path := "res://main.tscn"
var threaded := true   # Szene im Hintergrund laden (Beitritt im Mehrspieler: sofort wechseln)
var _shown := 0.0      # gezeigte Füllung 0..1
var _target := 0.05
var _phase := 0        # 0 lädt, 1 Welt baut sich auf, 2 fertig
var _wait := 0.0
var _frames := 0
var _view: Control


static func go(tree: SceneTree, scene := "res://main.tscn", in_background := true) -> void:
	var ls = load("res://scripts/loading_screen.gd").new()
	ls.path = scene
	ls.threaded = in_background
	tree.root.add_child(ls)


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.025, 0.02)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	add_child(_view)
	if threaded:
		ResourceLoader.load_threaded_request(path)


func _process(delta: float) -> void:
	_frames += 1
	match _phase:
		0:
			if _frames < 3:   # erst den Ladebildschirm zeigen, dann blockiert das Laden nicht das Bild
				pass
			elif not threaded:
				_change(null)
			else:
				var prog := []
				var st := ResourceLoader.load_threaded_get_status(path, prog)
				if not prog.is_empty():
					_target = maxf(_target, 0.7 * float(prog[0]))
				if st == ResourceLoader.THREAD_LOAD_LOADED:
					# erst auf 80 % füllen: der Weltaufbau danach hält das Bild für einige Sekunden an
					_target = 0.8
					if _shown >= 0.78:
						_change(ResourceLoader.load_threaded_get(path))
				elif st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:   # fehlgeschlagen: normal laden
					_change(null)
		1:
			_wait += delta
			_target = minf(0.98, 0.8 + _wait * 0.3)
			if _wait > 0.7:
				_phase = 2
				_target = 1.0
		2:
			if _shown >= 0.999:
				_phase = 3
				var tw := create_tween()
				tw.tween_interval(0.15)
				tw.tween_property(_view, "modulate:a", 0.0, 0.4)
				tw.parallel().tween_property(get_child(0), "modulate:a", 0.0, 0.4)
				tw.tween_callback(queue_free)
	_shown = move_toward(_shown, _target, delta * 1.6)
	_view.queue_redraw()


func _change(packed: PackedScene) -> void:
	_phase = 1
	_target = 0.8
	if packed:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(path)


func _draw_view() -> void:
	# Bild auf den ganzen Bildschirm gestreckt (passt sich jedem Seitenverhältnis an)
	var vs := _view.size
	var sc := vs / Vector2(BG.get_size())
	_view.draw_texture_rect(BG, Rect2(Vector2.ZERO, vs), false)
	if _shown <= 0.002:
		return
	# Gold in der Rinne: so viel vom Gold-Bild, wie schon geladen ist (wird nicht gestaucht)
	var fs := Vector2(FILL.get_size())
	var dst := Rect2(TROUGH.position * sc, Vector2(TROUGH.size.x * _shown, TROUGH.size.y) * sc)
	var src := Rect2(0, 0, fs.x * _shown, fs.y)
	_view.draw_texture_rect_region(FILL, dst, src)
