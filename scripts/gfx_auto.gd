extends Node
## Passt die Grafik an den PC an: läuft das Spiel länger zu langsam, geht es eine Stufe tiefer (3D-Auflösung, Gras, Schatten,
## Sichtweite), läuft es lange deutlich zu schnell, wieder eine hinauf. Nie über die eingestellte Stufe; gespeichert wird nichts.

var low_t := 0.0
var high_t := 0.0
var since_up := 999.0
var no_up := false      # nach einem Fehlversuch bleibt die Stufe, sonst wechselt das Bild ständig
var warm := 20.0        # Weltaufbau und erste Shader abwarten


func _ready() -> void:
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(func(): tick(Engine.get_frames_per_second(), DisplayServer.window_is_focused()))
	add_child(t)


func tick(fps: float, seen := true) -> void:
	if Game.settings.auto < 0.5:
		if Game.gfx_step > 0:
			_go(0)
		return
	if warm > 0.0:
		warm -= 1.0
		return
	if not seen:   # im Hintergrund bremst Windows
		return
	since_up += 1.0
	var cap: float = Game.settings.fps if Game.settings.fps > 0 else 999.0
	if Game.settings.vsync > 0.5:
		cap = minf(cap, maxf(30.0, DisplayServer.screen_get_refresh_rate()))
	var want := minf(45.0, cap * 0.85)
	low_t = low_t + 1.0 if fps < want else maxf(0.0, low_t - 2.0)
	high_t = high_t + 1.0 if fps >= minf(want * 1.6, cap * 0.96) else 0.0
	if low_t >= 6.0 and Game.gfx_step < Game.GFX_STEPS.size() - 1:
		if since_up < 90.0:
			no_up = true
		_go(Game.gfx_step + 1)
	elif high_t >= 40.0 and Game.gfx_step > 0 and not no_up:
		since_up = 0.0
		_go(Game.gfx_step - 1)


func _go(s: int) -> void:
	Game.gfx_step = s
	low_t = 0.0
	high_t = 0.0
	Game.settings_changed.emit()
