extends Node
## Geräusche und Musik. Alle Klänge liegen in assets/sounds (selbst erzeugt mit tools/make_sounds.py).
## Varianten wie hit_0, hit_1 werden unter "hit" zusammengefasst und zufällig gewählt.
## Sfx.play("hit", pos)  – Geräusch im Raum
## Sfx.ui("ui_click")    – Geräusch ohne Ort (Menü)
## Sfx.loop(node, "fire_loop") – Dauergeräusch, das an einem Knoten hängt
## Sfx.set_mood("day"/"night"/"battle") – Musik wechseln (sanft überblendet)

const DIR := "res://assets/sounds/"
const BUSES := {"Music": -14.0, "SFX": 0.0, "Ambience": -8.0}
const MOODS := {"menu": "music_day", "day": "music_day", "village": "music_village", "forest": "music_forest", "cave": "music_forest", "night": "music_night", "battle": "music_battle", "boss": "music_boss"}
const AMB := {"menu": "amb_day", "day": "amb_day", "village": "amb_day", "forest": "amb_day", "cave": "amb_cave", "night": "amb_night", "battle": "amb_day", "boss": "amb_day"}
const CFG_NAME := "audio.cfg"

var sounds := {}         # name -> Array[AudioStream]
var _last_var := {}      # name -> zuletzt gespielte Variante
var last_play := {}      # name -> Zeit (gegen Dauerfeuer)
var pool: Array[AudioStreamPlayer3D] = []
var ui_player: AudioStreamPlayer
var music: Array[AudioStreamPlayer] = []
var amb: Array[AudioStreamPlayer] = []
var cur_music := 0
var mood := ""
var volumes := {"Music": 0.5, "SFX": 0.5, "Ambience": 0.5}   # Standard: alles auf 50 %


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	_load_all()
	_load_cfg()
	for i in 24:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.unit_size = 6.0
		p.max_distance = 45.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		pool.append(p)
	ui_player = AudioStreamPlayer.new()
	ui_player.bus = "SFX"
	add_child(ui_player)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = -80.0
		add_child(m)
		music.append(m)
		var a := AudioStreamPlayer.new()
		a.bus = "Ambience"
		a.volume_db = -80.0
		add_child(a)
		amb.append(a)
	# Jeder Knopf im Spiel klickt
	get_tree().node_added.connect(_on_node_added)
	Game.announced.connect(func(_t): ui("notify", -10.0))


## Kopf unter Wasser: alles klingt dumpf.
func muffle(on: bool) -> void:
	for b in ["SFX", "Ambience", "Music"]:
		var i := AudioServer.get_bus_index(b)
		if AudioServer.get_bus_effect_count(i) == 0:
			if not on:
				continue
			var f := AudioEffectLowPassFilter.new()
			f.cutoff_hz = 520.0
			AudioServer.add_bus_effect(i, f)
		AudioServer.set_bus_effect_enabled(i, 0, on)


var was_open := false


func _process(_delta: float) -> void:
	if Game.ui_open != was_open:   # Menüs auf/zu
		was_open = Game.ui_open
		ui("ui_open" if was_open else "ui_close", -8.0)


func _load_all() -> void:
	var d := DirAccess.open(DIR)
	if d == null:
		return
	for f in d.get_files():
		f = f.trim_suffix(".import").trim_suffix(".remap")
		if not f.ends_with(".wav") and not f.ends_with(".ogg"):   # Musik als OGG (klein), Geräusche als WAV
			continue
		var base := f.get_basename()
		var key := base
		var us := base.rfind("_")
		if us > 0 and base.substr(us + 1).is_valid_int():
			key = base.substr(0, us)
		var s: AudioStream = load(DIR + f)
		if s == null:
			continue
		if key.ends_with("loop") or key.begins_with("music") or key.begins_with("amb"):
			_make_loop(s)
		if not sounds.has(key):
			sounds[key] = []
		if not s in sounds[key]:
			sounds[key].append(s)


func _make_loop(s: AudioStream) -> void:
	if s is AudioStreamOggVorbis:
		s.loop = true
	elif s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)


func get_stream(name: String) -> AudioStream:
	var arr: Array = sounds.get(name, [])
	if arr.is_empty():
		return null
	var i := randi() % arr.size()
	if arr.size() > 1 and i == int(_last_var.get(name, -1)):   # nie zweimal hintereinander dieselbe Aufnahme (klingt sonst wie ein Maschinengewehr)
		i = (i + 1) % arr.size()
	_last_var[name] = i
	return arr[i]


func _limited(name: String, gap: float) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(last_play.get(name, -10.0)) < gap:
		return true
	last_play[name] = now
	return false


## Geräusch an einer Stelle (Vector3) oder an einem Knoten (Node3D).
func play(name: String, at = null, vol_db := 0.0, pitch_var := 0.08, gap := 0.04) -> void:
	var s := get_stream(name)
	if s == null or _limited(name, gap):
		return
	var pos := Vector3.ZERO
	if at is Node3D:
		if not at.is_inside_tree():
			return
		pos = at.global_position
	elif at is Vector3:
		pos = at
	else:
		ui(name, vol_db)
		return
	var p: AudioStreamPlayer3D = null
	for c in pool:
		if not c.playing:
			p = c
			break
	if p == null:
		p = pool[randi() % pool.size()]
	p.stream = s
	p.global_position = pos
	p.volume_db = vol_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


func ui(name: String, vol_db := 0.0) -> void:
	var s := get_stream(name)
	if s == null or _limited("ui:" + name, 0.03):
		return
	ui_player.stream = s
	ui_player.volume_db = vol_db
	ui_player.play()


## Dauergeräusch, das mit dem Knoten verschwindet.
func loop(node: Node3D, name: String, vol_db := 0.0, size := 4.0) -> AudioStreamPlayer3D:
	var s := get_stream(name)
	if s == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "SFX"
	p.unit_size = size
	p.max_distance = size * 6.0
	p.volume_db = vol_db
	p.autoplay = true
	node.add_child(p)
	return p


func set_mood(m: String) -> void:
	if m == mood or not MOODS.has(m):
		return
	var was_fight := mood in ["battle", "boss"]
	mood = m
	var track: String = MOODS[m]
	var pitch := 1.0
	if m == "boss" and get_stream(track) == null:   # keine eigene Bossmusik: Kampfmusik schneller und höher
		track = "music_battle"
		pitch = 1.2
	_fade(music, track, 0.0, 3.0 if m in ["battle", "boss"] else (6.0 if was_fight else 4.0), pitch)   # in den Kampf zügig, danach langsam zurück
	_fade(amb, AMB[m], -14.0 if m == "menu" else (-5.0 if m == "village" else 0.0), 4.0)   # Hauptmenü: Vögel leiser


func _fade(pair: Array, name: String, target_db: float, t: float, pitch := 1.0) -> void:
	var s := get_stream(name)
	if s == null:
		return
	var old: AudioStreamPlayer = pair[0]
	var neu: AudioStreamPlayer = pair[1]
	if old.stream == s and old.playing and is_equal_approx(old.pitch_scale, pitch):
		create_tween().tween_property(old, "volume_db", target_db, t)   # gleicher Ton, andere Lautstärke (Menü -> Spiel)
		return
	pair.reverse()
	neu.stream = s
	neu.pitch_scale = pitch
	neu.volume_db = -40.0
	neu.play()
	var tw := create_tween().set_parallel()
	tw.tween_property(neu, "volume_db", target_db, t)
	tw.tween_property(old, "volume_db", -60.0, t)
	tw.chain().tween_callback(old.stop)


func set_volume(bus: String, v: float) -> void:
	volumes[bus] = clampf(v, 0.0, 1.0)
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, BUSES[bus] + linear_to_db(maxf(volumes[bus], 0.0001)))
		AudioServer.set_bus_mute(i, volumes[bus] <= 0.001)
	var c := ConfigFile.new()
	for b in volumes:
		c.set_value("audio", b, volumes[b])
	c.set_value("audio", "version", 2)
	c.save(Game.Profile.file(CFG_NAME))


func _load_cfg() -> void:
	var c := ConfigFile.new()
	c.load(Game.Profile.file(CFG_NAME))
	var old: bool = int(c.get_value("audio", "version", 1)) < 2   # alte Einstellungen: neuer Standard 50 %
	for b in BUSES:
		volumes[b] = 0.5 if old else float(c.get_value("audio", b, 0.5))
		var i := AudioServer.get_bus_index(b)
		AudioServer.set_bus_volume_db(i, BUSES[b] + linear_to_db(maxf(volumes[b], 0.0001)))
		AudioServer.set_bus_mute(i, volumes[b] <= 0.001)


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("no_click"):
		n.pressed.connect(func(): ui("ui_click", -6.0))
