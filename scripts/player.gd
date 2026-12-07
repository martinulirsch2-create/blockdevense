extends CharacterBody3D
## Ego-Spieler.
## WASD/Maus/Leertaste/Shift, E interagieren, 1-9 oder Mausrad: Hotbar,
## Linksklick: Axt schwingen oder Bauplan setzen, Rechtsklick: Bauwerk abreißen,
## Tab: Inventar, F: Baumenü.

var swing_n := 0   # zählt Schläge (Mehrspieler: Mitspieler sehen das Ausholen)
const SPEED := 4.0          # Gehen (etwas langsamer als früher: 5)
const SPRINT := 6.8        # Sprinten (früher 8,5)
const JUMP := 8.0
const SENS := 0.0025
## Schaden je Werkzeug/Waffe
const DAMAGE := {"shovel": 4.0, "hoe": 4.0, "axe": 5.0, "pickaxe": 8.0, "sword": 12.0, "iron_axe": 12.0, "iron_pickaxe": 10.0, "iron_sword": 24.0}
const REACH := 3.0
const BUILD_REACH := 6.0
const SPAWN := Vector3(0.5, 6, 6)
const STAMINA_MAX := 150.0   # wie Game.STAMINA_MAX
const SPRINT_COST := 20.0   # pro Sekunde
const JUMP_COST := 12.0
const SWING_COST := 10.0
const STAMINA_REGEN := 28.0
const REGEN_DELAY := 0.7

var cam: Camera3D
var ray: RayCast3D
var axe: Node3D
var pickaxe: Node3D
var sword: Node3D
var bow: Node3D
var tools := {}   # Gegenstands-ID -> Modell vor der Kamera
var manning: Node = null   # bemanntes Armbrustgeschütz
const AnimUtil := preload("res://scripts/anim_util.gd")
const IRON := Color(0.72, 0.74, 0.78)
const ARROW_DAMAGE := 13.0   # voll gespannt, ungeübt (früher 22 und sofort)
const BOW_COST := 6.0
var ghost: Node3D
var ghost_id := ""
var ghost_cell := Vector3i.ZERO
var ghost_ok := false
## Mauern ziehen: erster Linksklick setzt den Anfang, zweiter baut die ganze Reihe.
const LINE_IDS := ["stone_wall", "rampart", "palisade"]
const LINE_MAX := 24
var line_active := false
var line_flip := false   # Palisadenreihe: Innenseite (Querlatten) auf der anderen Seite
var line_start := Vector3i.ZERO
var line_ghosts: Array = []
var hud
var world
var gravity := 25.0  # stärker als Standard (9.8)
var hp := 100.0
var attack_cd := 0.0
var stamina := STAMINA_MAX
var regen_wait := 0.0
var exhausted := false   # leer gelaufen: erst ab 25 wieder sprinten
var tired_jump := false  # Sprung ohne Ausdauer: niedrig und träge
var shake := 0.0
var knock := Vector3.ZERO   # Rückstoß durch Treffer, klingt ab
var build_rot := 0   # Drehung des Bauplans in 90°-Schritten (R)
var fishing := {}    # ausgeworfene Angel: {"node": Schwimmer, "t": Wartezeit, "from": Standort}
var starve_t := 0.0  # Hunger/Durst bei 0: kostet regelmäßig Leben
const HUNGER_RATE := 100.0 / 1500.0   # in 25 Minuten von satt auf hungrig
const THIRST_RATE := 100.0 / 900.0    # in 15 Minuten durstig
# Eigener Körper: Arme vor der Kamera, Beine sieht man beim Runterschauen
const SKIN := Color(0.72, 0.5, 0.36)
const SHIRT := Color(0.36, 0.42, 0.25)
const PANTS := Color(0.32, 0.24, 0.16)
const BOOTS := Color(0.2, 0.14, 0.09)
var skin_mat: StandardMaterial3D
var sleeve_mat: StandardMaterial3D
var hand: Node3D   # leere Hand (kein Werkzeug ausgewählt)
var body: Node3D
var legs: Array[Node3D] = []
var walk_phase := 0.0
var walk_amount := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_mask = 1 | 4
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = Game.settings.fov
	cam.far = Game.settings.view
	add_child(cam)
	Game.settings_changed.connect(func():
		cam.fov = Game.settings.fov
		cam.far = Game.settings.view)
	cam.current = true
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -BUILD_REACH)
	ray.collision_mask = 1 | 2 | 4 | 8   # 8 = Tore
	ray.add_exception(self)
	cam.add_child(ray)
	skin_mat = _mat(SKIN)
	sleeve_mat = _mat(SHIRT)
	_make_axe()
	_make_body()
	Game.hotbar_changed.connect(_on_hotbar_changed)
	Game.inventory_changed.connect(_on_hotbar_changed)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _make_axe() -> void:
	# Primitive Holzaxt (Stein als Klinge) und Eisenaxt
	axe = _tool_root("axe", "stone")
	tools["axe"] = axe
	tools["iron_axe"] = _tool_root("axe", "iron")
	# Spitzhacken: Stiel mit spitzem Kopf nach beiden Seiten
	pickaxe = _tool_root("pickaxe", "stone")
	tools["pickaxe"] = pickaxe
	tools["iron_pickaxe"] = _tool_root("pickaxe", "iron")
	# Schwerter: Griff, Parierstange und Klinge
	sword = _tool_root("sword", "wood")
	tools["sword"] = sword
	tools["iron_sword"] = _tool_root("sword", "iron")
	tools["hoe"] = _hoe_model()
	tools["shovel"] = _shovel_model()
	tools["fishing_rod"] = _rod_model()
	# Bogen: gebogener Holzstab mit Sehne, links vor der Kamera
	bow = Node3D.new()
	bow.position = Vector3(0.3, -0.25, -0.55)
	bow.rotation = Vector3(0, 0.1, 0.25)
	cam.add_child(bow)
	bow.add_child(AnimUtil.item_model("bow", Vector3(0, 0.3, 0), 1.05, -PI / 2, 0.8, Color.WHITE, false))
	_add_arm(bow, Vector3.ZERO, Vector3(0.62, -0.75, 0.05))
	hand = _tool_root()
	_on_hotbar_changed()


## grip: Modell aus Blender, in dem Hand und Werkzeug zusammen stecken (grip_axe usw.).
func _tool_root(grip := "", look := "") -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(0.42, -0.38, -0.6)
	n.rotation = Vector3(0.2, 0.3, 0.15)
	n.scale = Vector3.ONE * 0.8
	n.visible = false
	cam.add_child(n)
	_add_arm(n, Vector3(0, 0.1, 0), Vector3(0.6, -0.85, -0.05), grip, look)
	return n


func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 1.0
	m.metallic_specular = 0.1
	return m


## Arm vom Schultergelenk (unten rechts, knapp hinter der Kamera) bis zur Hand.
## grip: Griffstelle im Werkzeug, shoulder: Schulter in Kamera-Koordinaten.
## Der Arm hängt am Werkzeug und schwingt mit.
const HAND_ROLL := 0.0
const HAND_SIZE := 0.8
const GRIP_SIZE := 0.8   # Hand mit Werkzeug aus Blender (so groß wie die alte Hand)
const GRIP_SLIDE := {"pickaxe": 0.14}   # Anteil der Stiellänge, um den das Werkzeug nach oben rückt


func _add_arm(parent: Node3D, grip_local: Vector3, shoulder: Vector3, grip := "", look := "") -> void:
	var arm := Node3D.new()
	var dir := parent.transform * grip_local - shoulder
	var length := dir.length()
	var cam_xf := Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), shoulder)
	arm.transform = parent.transform.affine_inverse() * cam_xf
	var sleeve := MeshInstance3D.new()   # Ärmel bis kurz vor den Unterarm
	var bm := BoxMesh.new()
	var sl := maxf(length - 0.42, 0.1)
	bm.size = Vector3(0.14, 0.14, sl)
	bm.material = sleeve_mat
	sleeve.mesh = bm
	sleeve.position = Vector3(0, 0, -sl / 2.0)
	sleeve.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm.add_child(sleeve)
	# Hand-Modell: Handfläche im Ursprung, Unterarm zeigt zur Schulter (+Z)
	var h: Node3D = load("res://assets/models/items/%s.glb" % ("grip_" + grip if grip != "" else "hand_r")).instantiate()
	h.position = Vector3(0, 0, -length)
	h.rotation.z = HAND_ROLL
	h.scale = Vector3.ONE * (GRIP_SIZE if grip != "" else HAND_SIZE)
	for mi in h.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if look != "":   # Kopf/Klinge aus Stein, Holz oder Eisen (wie das Symbol)
		preload("res://scripts/tool_look.gd").apply(h, grip, look)
	if GRIP_SLIDE.has(grip):   # Werkzeug im Griffmodell entlang des Stiels verschieben (Hand weiter unten am Stiel)
		var tool := h.find_child("Tool", true, false) as Node3D
		if tool and tool is MeshInstance3D:
			var ab: AABB = (tool as MeshInstance3D).get_aabb()
			var ax := 0 if ab.size.x >= ab.size.y and ab.size.x >= ab.size.z else (1 if ab.size.y >= ab.size.z else 2)
			var dir_l := Vector3.ZERO
			dir_l[ax] = 1.0
			tool.position += (tool.basis * dir_l).normalized() * ab.size[ax] * tool.scale[ax] * GRIP_SLIDE[grip]
	arm.add_child(h)
	parent.add_child(arm)


## Rumpf, Beine und (nur als Schatten) Kopf und Arme des Spielers.
func _make_body() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	var torso := _box(Vector3(0.44, 0.62, 0.26), SHIRT, Vector3(0, 1.08, 0.1))
	torso.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY   # würde beim Runterschauen die Sicht verdecken
	body.add_child(torso)
	for sx in [-1, 1]:
		var hip := Node3D.new()
		hip.position = Vector3(sx * 0.12, 0.78, -0.02)
		hip.add_child(_box(Vector3(0.19, 0.62, 0.19), PANTS, Vector3(0, -0.31, 0)))
		hip.add_child(_box(Vector3(0.2, 0.08, 0.2), Color(0.25, 0.17, 0.1), Vector3(0, -0.04, 0)))   # Gürtel
		hip.add_child(_box(Vector3(0.21, 0.18, 0.3), BOOTS, Vector3(0, -0.69, -0.05)))
		body.add_child(hip)
		legs.append(hip)
		var arm := _box(Vector3(0.14, 0.62, 0.14), SHIRT, Vector3(sx * 0.3, 1.07, 0.1))
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		body.add_child(arm)
	var head := _box(Vector3(0.32, 0.34, 0.32), SKIN, Vector3(0, 1.58, 0.1))
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	body.add_child(head)


## Beine schwingen beim Laufen.
func _animate_legs(delta: float) -> void:
	var flat := Vector2(velocity.x, velocity.z).length()
	var moving := flat > 0.5 and is_on_floor()
	walk_amount = move_toward(walk_amount, 1.0 if moving else 0.0, delta * 5.0)
	walk_phase += delta * flat * 1.9
	var swing := sin(walk_phase) * 0.6 * walk_amount
	legs[0].rotation.x = swing
	legs[1].rotation.x = -swing


func _hoe_model() -> Node3D:
	var n := _tool_root()
	n.add_child(_box(Vector3(0.04, 0.75, 0.04), Color(0.45, 0.3, 0.15), Vector3(0, 0.25, 0)))
	n.add_child(_box(Vector3(0.05, 0.04, 0.12), Color(0.4, 0.4, 0.42), Vector3(0, 0.6, -0.05)))
	n.add_child(_box(Vector3(0.16, 0.12, 0.025), Color(0.5, 0.5, 0.52), Vector3(0, 0.55, -0.11)))
	return n


func _rod_model() -> Node3D:
	var n := _tool_root()
	var stick := _box(Vector3(0.03, 1.3, 0.03), Color(0.5, 0.36, 0.2), Vector3(0, 0.5, -0.25))
	stick.rotation.x = -0.5
	n.add_child(stick)
	n.add_child(_box(Vector3(0.06, 0.08, 0.06), Color(0.35, 0.35, 0.38), Vector3(0, 0.05, 0.02)))   # Rolle
	return n


func _shovel_model() -> Node3D:
	var n := _tool_root()
	n.add_child(_box(Vector3(0.04, 0.7, 0.04), Color(0.45, 0.3, 0.15), Vector3(0, 0.22, 0)))
	n.add_child(_box(Vector3(0.16, 0.04, 0.04), Color(0.45, 0.3, 0.15), Vector3(0, -0.13, 0)))   # Griff
	n.add_child(_box(Vector3(0.17, 0.22, 0.025), Color(0.55, 0.55, 0.58), Vector3(0, 0.66, -0.02)))   # Blatt
	return n


func _box(size: Vector3, color: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	return mi


func _on_hotbar_changed() -> void:
	var item := Game.selected_item()
	for id in tools:
		tools[id].visible = item == id and Game.count(id) > 0
	bow.visible = item == "bow" and Game.count("bow") > 0
	var holding := bow.visible
	for id in tools:
		holding = holding or tools[id].visible
	hand.visible = not holding and (manning == null or on_bow_tower())
	sleeve_mat.albedo_color = Color(0.55, 0.57, 0.6) if Game.player_gear.chest != "" else SHIRT
	# Nur Bauwerke haben eine Bauvorschau (Gegenstände wie Bogen nicht)
	var bp := item if Game.BLUEPRINTS.has(item) and not Game.BLUEPRINTS[item].has("item") else ""
	if bp != ghost_id:
		if ghost:
			ghost.queue_free()
			ghost = null
		_cancel_line()
		ghost_id = bp
		if bp != "" and world:
			ghost = world.make_visual(bp, true)
			world.add_child(ghost)
			ghost.visible = false


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_T and Net.active and not Game.ui_open:
		hud.open_chat()
		get_viewport().set_input_as_handled()
		return
	if game_ended and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		hud.toggle_end()
		get_viewport().set_input_as_handled()
		return
	if downed > 0.0 or game_ended:
		return
	if e.is_action_pressed("inventory"):
		hud.toggle_inventory()
		return
	if e.is_action_pressed("workers_menu"):
		hud.toggle_workers()
		return
	if e.is_action_pressed("map"):
		hud.toggle_map()
		return
	if e.is_action_pressed("build_menu"):
		var t = _target()
		if t and t.is_in_group("workers") and t.job == "warrior" and not Game.ui_open:
			t.toggle_hold()   # Krieger anschauen + F: hier bleiben / folgen
			Game.notify("%s: %s" % [t.worker_name, "bleibt hier" if t.hold else "folgt dir"])
			return
		hud.toggle_build_menu()
		return
	if Game.ui_open:
		if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
			hud.close_menus()
		elif e.is_action_pressed("interact") and ((hud.bench_mode and hud.build_panel.visible) or (hud.store_panel and hud.store_panel.visible) or (hud.workers_panel and hud.workers_panel.visible and hud.worker_sel != null)):
			hud.close_menus()   # E schließt Werkbank, Lager und Arbeiter-Inventar wieder
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-e.relative.x * SENS * Game.settings.sens)
		cam.rotate_x(-e.relative.y * SENS * Game.settings.sens)
		cam.rotation.x = clamp(cam.rotation.x, -1.5, 1.5)
	elif e.is_action_pressed("interact") and manning:
		unman()
	elif e.is_action_pressed("attack") and manning:
		if not on_bow_tower():
			manning.fire(-cam.global_transform.basis.z)
		elif Game.selected_item() == "bow":
			_start_draw()
		else:
			Game.notify("Nimm deinen Bogen in die Hand (Hotbar), um vom Turm zu schießen.")
	elif e.is_action_pressed("interact"):
		var target = _target()
		if target:
			target.interact(self)
		elif _can_drink():
			_drink()
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if world.pause_menu:
				world.pause_menu.open()
		elif e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_9:
			Game.select_slot(e.physical_keycode - KEY_1)
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var d := -1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1
		Game.select_slot(wrapi(Game.selected + d, 0, Game.HOTBAR_SIZE))
	elif e.is_action_pressed("attack"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif ghost_id != "":
			_place()
		else:
			_attack()
	elif e.is_action_pressed("demolish"):
		if ghost_id == "":
			_demolish()
		elif line_active and ghost_id == "palisade":
			line_flip = not line_flip   # Rechtsklick beim Ziehen: Innenseite wechseln
		elif line_active:
			_cancel_line()
		elif not ghost_id in world.PLOTS:   # Lagergebäude stehen fest
			build_rot = (build_rot + 1) % 4   # Rechtsklick dreht das Bauwerk


func _hit_distance() -> float:
	return ray.get_collision_point().distance_to(cam.global_position) if ray.is_colliding() else INF


## Linksklick gedrückt halten: an Baum oder Stein immer weiter zuschlagen.
func _hold_mine() -> void:
	if attack_cd > 0 or manning or ghost_id != "" or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if not Input.is_action_pressed("attack"):
		return
	var item := Game.selected_item()
	if not tools.has(item) or not tools[item].visible or item.ends_with("sword"):
		return
	var n: Node = ray.get_collider() if ray.is_colliding() and _hit_distance() <= 2.8 else null
	while n and not n.has_method("chop"):
		n = n.get_parent()
	if n:
		_attack()


func _attack() -> void:
	var item := Game.selected_item()
	if item == "bow":
		_start_draw()
		return
	if item == "fishing_rod" and Game.count(item) > 0:
		_cast_rod()
		return
	if Game.EDIBLE.has(item) and Game.count(item) > 0:
		_eat(item)
		return
	if item.begins_with("seed_") and Game.count(item) > 0:
		_plant(item)
		return
	if item == "sapling" and Game.count(item) > 0:
		_plant(item)
		return
	if item == "hoe" and Game.count("hoe") > 0 and attack_cd <= 0 and _try_till():
		return
	if item == "shovel" and Game.count("shovel") > 0 and attack_cd <= 0 and stamina >= SWING_COST * 0.5 and _try_dig():
		return
	var tool_node: Node3D = tools[item] if tools.has(item) and tools[item].visible else null
	if tool_node == null and hand.visible and attack_cd <= 0:
		# leere Hand: nur ausholen (macht keinen Schaden)
		attack_cd = 0.35
		var pt := create_tween()
		pt.tween_property(hand, "position:z", -0.85, 0.08)
		pt.tween_property(hand, "position:z", -0.6, 0.18)
		_try_grass()
		return
	if tool_node == null or attack_cd > 0 or stamina < SWING_COST:
		return
	attack_cd = 0.45
	swing_n += 1   # Mehrspieler: andere sehen den Schlag
	var looked: Node = ray.get_collider() if _hit_distance() <= 2.8 else null
	if looked and looked.has_method("chop") and not item.ends_with("sword"):
		# Abbauen: wer geübt ist, schlägt schneller zu
		attack_cd = 0.45 * (1.25 - 0.55 * Game.skill_frac("wood" if looked.item == "wood" else "mining"))
	var cost := SWING_COST
	if looked and looked.has_method("chop") and not item.ends_with("sword"):
		# geübte Holzfäller und Steinhauer ermüden weniger (bis zu halbe Kosten)
		cost *= 1.0 - 0.5 * Game.skill_frac("wood" if looked.item == "wood" else "mining")
	_use_stamina(cost)
	Sfx.play("swing", global_position + Vector3.UP, -8.0)
	var tw := create_tween()
	tw.tween_property(tool_node, "rotation:x", -1.1, 0.1)
	tw.tween_property(tool_node, "rotation:x", 0.2, 0.25)
	if _hit_distance() > 2.8:
		return
	var n: Node = ray.get_collider()
	while n and not (n.has_method("take_damage") or n.has_method("chop")):
		n = n.get_parent()
	if n == null:
		_try_grass()
		return
	if n.is_in_group("inhabitants") or n.is_in_group("remote_players") or n.is_in_group("workers") or n.is_in_group("structures"):
		return
	if n.has_method("chop"):
		if not item.ends_with("sword"):   # mit Schwertern fällt man keine Bäume
			if n.fits(item):
				Sfx.play("chop" if n.item == "wood" else "mine", ray.get_collision_point(), -9.0 if n.item == "wood" else -3.0)
			else:   # falsches Werkzeug: nur ein dumpfes Klopfen, kein Abbau-Geräusch
				Sfx.play("hit_wood" if n.item == "wood" else "step_stone", ray.get_collision_point(), -6.0)
			var sk: String = "wood" if n.item == "wood" else "mining"
			# Leveln durch Tun: anfangs sehr langsam, mit Übung kräftiger und ergiebiger
			var strength := 0.3 + 1.7 * Game.skill_frac(sk)
			if n.chop(item, false, null, strength, Game.skill_frac(sk) * 0.6) and (n.item == "wood" or item.ends_with("pickaxe")):
				Game.add_xp(sk, 1.0)
				Game.use_tool(item)
	else:
		Sfx.play("hit", ray.get_collision_point(), -2.0)
		n.take_damage(DAMAGE.get(item, 5.0) * (1.0 + Game.skill_frac("combat")) * (1.0 + Game.ring_bonus("melee")))
		Game.add_xp("combat", 1.0)
		Game.use_tool(item)
		shake = maxf(shake, 0.08)


## Grasbüschel am anvisierten Boden abmähen (mit jedem Werkzeug, auch mit der Hand).
## Selten steckt ein Samen darin.
func _try_grass() -> void:
	var p := _ground_point()
	if p == Vector3.INF or not world.cut_grass(p):
		return
	Sfx.play("step_grass", p, -4.0)
	preload("res://scripts/fx.gd").burst(world, p + Vector3.UP * 0.2, Color(0.35, 0.58, 0.22), 8, 1.8, 0.05)
	if randf() < 0.07:
		var sid: String = ["seed_wheat", "seed_potato", "seed_carrot"].pick_random()
		world.drop_items(p + Vector3.UP * 0.2, {sid: 1})


## Boden vor dem Spieler (frei, eben, nah)? Gibt den Punkt zurück oder INF.
func _ground_point() -> Vector3:
	if _hit_distance() > 4.5:
		return Vector3.INF
	var hit: Node = ray.get_collider()
	if hit == null or ray.get_collision_normal().y < 0.7 or hit.has_method("chop") 			or hit.has_method("take_damage") or hit.is_in_group("structures") or hit.is_in_group("crops"):
		return Vector3.INF
	return ray.get_collision_point()


## Linksklick mit Samen (auf einen Acker) oder Setzling (auf freien Boden).
func _plant(seed: String) -> void:
	if attack_cd > 0:
		return
	attack_cd = 0.35
	var p := _ground_point()
	if seed == "sapling":
		if p != Vector3.INF and world.plant_sapling(p):
			world.net_send("sapling", [p])
			Game.remove_items({seed: 1})
		else:
			Game.notify("Zu eng")
		return
	if p != Vector3.INF and world.plant_crop(seed.trim_prefix("seed_"), p):
		world.net_send("crop", [seed.trim_prefix("seed_"), p])
		Game.remove_items({seed: 1})
	elif p != Vector3.INF and not world.farmland.has(Vector2i(floori(p.x), floori(p.z))):
		Game.notify("Nur auf Acker")
	else:
		Game.notify("Hier ist schon etwas gesät.")


## Hacke: Acker anlegen. Gibt false zurück, wenn kein passender Boden anvisiert ist
## (dann schlägt die Hacke ganz normal zu).
func _try_till() -> bool:
	var p := _ground_point()
	if p == Vector3.INF:
		return false
	if world.near_water(floori(p.x), floori(p.z)) < 0 and world.water_level(p.x, p.z) == -INF:
		Game.notify("Zu weit vom Wasser")
		attack_cd = 0.4
		return true
	if world.till(p):
		world.net_send("till", [p])
	else:
		return false
	attack_cd = 0.4
	_use_stamina(SWING_COST * 0.5)
	Game.use_tool("hoe")
	var tw := create_tween()
	tw.tween_property(tools["hoe"], "rotation:x", -1.1, 0.1)
	tw.tween_property(tools["hoe"], "rotation:x", 0.2, 0.25)
	return true


## Schaufel: angeschauten Erdblock abgraben (gibt 1 Erde).
func _try_dig() -> bool:
	if _hit_distance() > REACH + 1.0:
		return false
	var n: Node = ray.get_collider()
	if n == null or not (n.get_parent() is MeshInstance3D and n.get_parent().get_parent() and n.get_parent().get_parent().name == "Terrain"):
		return false
	var p := ray.get_collision_point() - ray.get_collision_normal() * 0.1
	attack_cd = 0.45 * (1.25 - 0.55 * Game.skill_frac("digging"))
	var tw := create_tween()
	tw.tween_property(tools["shovel"], "rotation:x", -1.0, 0.1)
	tw.tween_property(tools["shovel"], "rotation:x", 0.2, 0.25)
	var why: String = world.dig(floori(p.x), floori(p.z))
	if why != "":
		Game.notify(why)
		return true
	_use_stamina(SWING_COST * 0.5)
	var dug_items := {"dirt": 1}
	Game.use_tool("shovel")
	Sfx.play("mine", p, -6.0, 0.2)
	Game.add_xp("digging", 1.0)
	# Gras abgegraben: kleine Chance auf Samen
	if world.last_dig_grass and randf() < 0.1 + 0.15 * Game.skill_frac("digging"):
		var sid: String = ["seed_wheat", "seed_potato", "seed_carrot"].pick_random()
		dug_items[sid] = 1
	world.drop_items(p + Vector3.UP * 0.3, dug_items)
	preload("res://scripts/fx.gd").mine_hit(world, p, "dirt")
	return true


## Bogen wie in Minecraft: Linksklick halten spannt (kostet Ausdauer), Loslassen schießt.
## Je länger gespannt, desto weiter und härter. Ungeübte Schützen wackeln beim Zielen.
const BOW_DRAW := 1.0          # Sekunden bis voll gespannt (geübt schneller)
const BOW_HOLD_COST := 9.0     # Ausdauer pro Sekunde beim Halten
const BOW_COOLDOWN := 0.75
var draw_t := -1.0             # < 0: nicht gespannt
const BOW_AIM_PITCH := 0.45    # so weit kippt der Bogen beim Spannen nach vorn
var sway := Vector2.ZERO       # aktuelles Zielwackeln (wird jedes Bild wieder herausgerechnet)
var sway_clock := 0.0


func _start_draw() -> void:
	if Game.count("bow") <= 0 or attack_cd > 0 or draw_t >= 0.0:
		return
	if Game.count("fire_arrow") <= 0 and Game.count("arrow") <= 0:
		Game.notify("Keine Pfeile")
		attack_cd = 0.5
		return
	if stamina < BOW_COST or exhausted:
		Game.notify("Zu erschöpft zum Spannen")
		attack_cd = 0.4
		return
	draw_t = 0.0
	Sfx.play("swing", global_position + Vector3.UP, -16.0, 0.05, 0.6)


## Wie weit gespannt (0..1).
func draw_frac() -> float:
	if draw_t < 0.0:
		return 0.0
	return clampf(draw_t / (BOW_DRAW * (1.0 - 0.4 * Game.skill_frac("archery"))), 0.0, 1.0)


func _update_bow(delta: float) -> void:
	var skill := Game.skill_frac("archery")
	if draw_t >= 0.0:
		if Game.selected_item() != "bow" or Game.ui_open or (manning and not on_bow_tower()):
			_cancel_draw()
		elif not Input.is_action_pressed("attack"):
			_release_bow()
		else:
			draw_t += delta
			_use_stamina(BOW_HOLD_COST * (1.0 - 0.5 * skill) * delta)
			if stamina <= 0.0:
				_release_bow()   # Arme geben nach: der Pfeil geht los
	var f := draw_frac()
	# Bogen zur Mitte ziehen, Pfeil zurückziehen, leicht heranzoomen
	var e := 1.0 - pow(1.0 - f, 2.0)
	bow.position = Vector3(0.3, -0.25, -0.55).lerp(Vector3(0.17, -0.2, -0.47), e)
	bow.rotation.x = lerpf(0.0, -BOW_AIM_PITCH, e)   # nach vorn kippen: der Pfeil zeigt aufs Ziel
	bow.rotation.z = lerpf(0.25, 0.4, e)
	if f >= 1.0:   # voll gespannt: leichtes Zittern
		bow.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.002
	cam.fov = lerpf(cam.fov, 75.0 - 9.0 * f, minf(1.0, delta * 10.0))
	# Wackeln: ungeübt stark, geübt kaum; lange voll gespannt halten wird zittrig
	cam.rotation.x -= sway.x
	rotation.y -= sway.y
	if draw_t >= 0.0:
		sway_clock += delta
		var amp := (0.004 + 0.032 * (1.0 - skill)) * (0.4 + 0.6 * f) + maxf(0.0, draw_t - 2.5) * 0.01
		sway = Vector2(sin(sway_clock * 1.9) + 0.5 * sin(sway_clock * 4.7 + 1.3), sin(sway_clock * 1.3 + 0.7) + 0.5 * sin(sway_clock * 3.9)) * amp
	else:
		sway = sway.lerp(Vector2.ZERO, minf(1.0, delta * 8.0))
	cam.rotation.x += sway.x
	rotation.y += sway.y


func _cancel_draw() -> void:
	draw_t = -1.0


func _release_bow() -> void:
	var f := draw_frac()
	_cancel_draw()
	if f < 0.15:   # kaum gespannt: Pfeil bleibt im Köcher
		return
	var fire := Game.count("fire_arrow") > 0   # Brandpfeile werden zuerst verschossen
	if not fire and Game.count("arrow") <= 0:
		return
	attack_cd = BOW_COOLDOWN
	cooldown_max = BOW_COOLDOWN
	_use_stamina(BOW_COST)
	Game.remove_items({"fire_arrow" if fire else "arrow": 1})
	Game.use_tool("bow")
	Sfx.play("bow", global_position + Vector3.UP, -4.0 - 6.0 * (1.0 - f))
	var skill := Game.skill_frac("archery")
	var fwd := -cam.global_transform.basis.z
	var from := cam.global_position + fwd * 0.6
	var p := Area3D.new()
	p.set_script(preload("res://scripts/projectile.gd"))
	p.hit_enemies = true
	get_tree().current_scene.add_child(p)
	var dmg := ARROW_DAMAGE * pow(f, 1.5) * (1.0 + 0.8 * skill) * (1.0 + Game.ring_bonus("bow"))
	p.setup(from, from + fwd * 50.0, 14.0 + 28.0 * f, dmg, Color(0.6, 0.45, 0.25), 0.06, false)
	p.fall = 9.0   # Pfeile fliegen im Bogen
	if fire:
		p.make_burning()
	Game.add_xp("archery", 0.3 + 0.5 * f)
	var tw := create_tween()
	tw.tween_property(bow, "position:z", -0.42, 0.05)
	tw.tween_property(bow, "position:z", -0.55, 0.2)


func _place() -> void:
	if ghost_id in LINE_IDS:
		_place_line()
		return
	if not ghost_ok:
		return
	var cost: Dictionary = Game.BLUEPRINTS[ghost_id].cost
	if not Game.has_items(cost):
		Game.notify("Fehlt: " + Game.cost_text(cost))
		return
	Game.remove_items(cost)
	world.place_structure(ghost_id, ghost_cell, 0 if ghost_id in world.PLOTS else build_rot)
	Game.add_stat("built")
	Sfx.play("place", ghost.global_position, -4.0)


## Richtung der gezogenen Reihe, auf 8 Richtungen gerastet (gerade oder schräg).
func _line_dir() -> Vector3i:
	var dx := ghost_cell.x - line_start.x
	var dz := ghost_cell.z - line_start.z
	var ax := absi(dx)
	var az := absi(dz)
	if mini(ax, az) * 5 >= maxi(ax, az) * 2 and mini(ax, az) > 0:   # über ~22°: schräg
		return Vector3i(signi(dx), 0, signi(dz))
	return Vector3i(signi(dx), 0, 0) if ax >= az else Vector3i(0, 0, signi(dz))


## Zellen der Mauerreihe vom Anfang bis zur Zielzelle (gerade oder schräg, folgt dem Gelände).
## Schräge Palisaden stehen Zelle an Zelle diagonal; schräge Stein-/Wehrmauern als
## geschlossene Treppe, damit Mauer und Wehrgang durchgehend bleiben.
func _line_cells() -> Array:
	var a := line_start
	var d := _line_dir()
	var off: int = a.y - world.h_at(a.x, a.z)
	var steps: Array[Vector2i] = []
	if d.x != 0 and d.z != 0:
		var n := (absi(ghost_cell.x - a.x) + absi(ghost_cell.z - a.z)) / 2
		for i in n + 1:
			steps.append(Vector2i(i * d.x, i * d.z))
			if ghost_id != "palisade" and i < n:
				steps.append(Vector2i((i + 1) * d.x, i * d.z))
	else:
		var n := absi(ghost_cell.x - a.x) if d.x != 0 else absi(ghost_cell.z - a.z)
		for i in n + 1:
			steps.append(Vector2i(i * d.x, i * d.z))
	var cells := []
	for st in steps.slice(0, LINE_MAX):
		var x: int = a.x + st.x
		var z: int = a.z + st.y
		cells.append(Vector3i(x, int(world.h_at(x, z)) + off, z))
	return cells


## Drehung je Zelle: 0/1 gerade (x/z), Palisaden schräg 4/5 (+x+z / +x-z); +2 = Innenseite gewechselt.
func _line_rot() -> int:
	var d := _line_dir()
	if d.x != 0 and d.z != 0:
		if ghost_id == "palisade":
			return 4 + (0 if d.x == d.z else 1) + (2 if line_flip else 0)
		return 0
	return (0 if d.x != 0 else 1) + (2 if line_flip else 0)


func _place_line() -> void:
	if not line_active:
		if ghost.visible:
			line_active = true
			line_start = ghost_cell
			line_flip = build_rot >= 2
			if ghost_id == "palisade":
				Game.notify("Reihe ziehen · Rechtsklick: Innenseite wechseln · Klick: bauen")
		return
	var cost: Dictionary = Game.BLUEPRINTS[ghost_id].cost
	var n := 0
	for c in _line_cells():
		if not world.can_place(ghost_id, c, global_position):
			continue
		if not Game.has_items(cost):
			Game.notify("Fehlt: " + Game.cost_text(cost))
			break
		Game.remove_items(cost)
		world.place_structure(ghost_id, c, _line_rot())
		Game.add_stat("built")
		n += 1
	if n > 0:
		Sfx.play("place", ghost.global_position, -4.0)
	_cancel_line()


func _cancel_line() -> void:
	line_active = false
	for g in line_ghosts:
		if is_instance_valid(g):
			g.queue_free()
	line_ghosts.clear()


func _update_line_ghosts() -> void:
	var cells := _line_cells()
	while line_ghosts.size() < cells.size():
		var g: Node3D = world.make_visual(ghost_id, true)
		world.add_child(g)
		line_ghosts.append(g)
	var cost: Dictionary = Game.BLUEPRINTS[ghost_id].cost
	var left := {}
	for k in cost:
		left[k] = Game.count(k)
	for i in line_ghosts.size():
		var g: Node3D = line_ghosts[i]
		g.visible = i < cells.size()
		if not g.visible:
			continue
		var c: Vector3i = cells[i]
		g.position = Vector3(c) + Vector3(0.5, 0, 0.5)
		var r := _line_rot()
		g.rotation.y = r * PI / 2 if r < 4 else (-PI / 4 if r % 2 == 0 else PI / 4)
		g.scale.x = 1.0 if r < 4 else 1.414
		var ok: bool = world.can_place(ghost_id, c, global_position)
		if ok:
			for k in cost:
				left[k] -= cost[k]
				ok = ok and left[k] >= 0
		world.tint_ghost(g, ok)
	ghost.visible = false


func _demolish() -> void:
	if _hit_distance() > BUILD_REACH:
		return
	var n: Node = ray.get_collider()
	if n and n.is_in_group("structures"):
		var refund: Dictionary = n.get_demolish_refund()
		world.drop_items(n.global_position + Vector3.UP * 0.6, refund)
		Game.notify("Abgerissen")
		Sfx.play("demolish", n.global_position, -4.0)
		world.remove_structure(n)


func _update_ghost() -> void:
	if ghost == null:
		return
	var hit = ray.get_collider() if ray.is_colliding() else null
	if hit == null or hit.is_in_group("enemies") or hit.is_in_group("inhabitants"):
		ghost.visible = false
		ghost_ok = false
		return
	var p := ray.get_collision_point() + ray.get_collision_normal() * 0.5
	ghost_cell = Vector3i(floori(p.x), floori(p.y), floori(p.z))
	ghost.position = world.structure_center(ghost_id, ghost_cell)
	ghost.rotation.y = build_rot * PI / 2
	if ghost_id in world.PLOTS:
		# Lager und Werkstätten: schnappen auf ihren festen Platz, wenn man in die Nähe zielt
		var pc: Vector3i = world.plot_cell(ghost_id)
		if Vector2(p.x - world.structure_center(ghost_id, pc).x, p.z - world.structure_center(ghost_id, pc).z).length() < 3.5:
			ghost_cell = pc
		ghost.position = world.structure_center(ghost_id, ghost_cell)
		ghost.rotation.y = 0.0
	elif ghost_id == "ammo_box" or ghost_id == "pitch_bucket":
		ghost_cell = world.snap_down(ghost_cell)
		ghost.position = Vector3(ghost_cell) + Vector3(0.5, 0, 0.5)
		var t = world.turret_next_to(ghost_cell) if ghost_id == "ammo_box" else world.nose_next_to(ghost_cell)
		if t:
			var d: Vector3 = t.global_position - ghost.position
			ghost.rotation.y = atan2(d.x, d.z)
	if ghost_id == "ladder":
		# Leiter schnappt an die Mauer: runter bis zum Boden, Rücken zur Mauer
		ghost_cell = world.snap_ladder(ghost_cell)
		ghost.position = Vector3(ghost_cell) + Vector3(0.5, 0, 0.5)
		var li: Dictionary = world.ladder_info(ghost_cell)
		if li.dir != Vector3i.ZERO:
			ghost.rotation.y = atan2(-float(li.dir.x), -float(li.dir.z))
	ghost.visible = true
	ghost_ok = world.can_place(ghost_id, ghost_cell, global_position)
	var affordable := Game.has_items(Game.BLUEPRINTS[ghost_id].cost)
	world.tint_ghost(ghost, ghost_ok and affordable)
	if line_active:
		_update_line_ghosts()


## from: Position des Angreifers (für den Rückstoß), INF = keiner.
## Essen aus der Hand: heilt sofort.
func _eat(item: String) -> void:
	if attack_cd > 0:
		return
	if hp >= 100 and Game.hunger >= 98.0:
		attack_cd = 0.4
		Game.notify("Du bist satt – %s bleibt im Rucksack." % Game.item_name(item))
		return
	attack_cd = 0.6
	var heal: float = Game.EDIBLE[item]
	var food: float = Game.NUTRITION.get(item, 5.0)
	hp = minf(100.0, hp + heal)
	Game.hunger = minf(100.0, Game.hunger + food)
	Game.set_player_hp(hp)
	Game.remove_items({item: 1})
	Sfx.play("eat", global_position, -4.0)
	Game.notify("+%d Leben" % int(heal))


var downed := 0.0   # Mehrspieler: > 0 = liegt niedergeschlagen am Boden (Sekunden bis zum Lager)
const DOWNED_TIME := 15.0
var spectator: Camera3D = null   # Zuschauen (nach dem Tod im Mehrspieler oder nach dem Spielende)
var game_ended := false


## Zuschauen beginnen: secs < 0 = ohne Ende (Spielende), others_only = nur Mitspieler anschauen.
func start_spectating(secs: float, others_only := true) -> void:
	stop_spectating()
	if manning:
		unman()
	spectator = Camera3D.new()
	spectator.set_script(preload("res://scripts/spectator.gd"))
	spectator.time_left = secs
	spectator.others_only = others_only
	spectator.fov = cam.fov
	spectator.global_transform = cam.global_transform
	get_parent().add_child(spectator)
	spectator.global_transform = cam.global_transform


func stop_spectating() -> void:
	if spectator and is_instance_valid(spectator):
		spectator.queue_free()
	spectator = null
	cam.current = true
	if hud:
		hud.set_spectate("")


func _spectate_tick() -> void:
	if spectator == null or not is_instance_valid(spectator) or hud == null:
		return
	var who: String = spectator.target_name()
	if game_ended:
		hud.set_spectate("Das Lager ist verloren · Du schaust %s zu\nLeertaste: nächste Sicht · Enter: Übersicht" % who)
	else:
		hud.set_spectate("Du schaust %s zu · noch %d s\nLeertaste: nächste Sicht" % [who, ceili(downed)], downed / DOWNED_TIME)


func take_damage(amount: float, from := Vector3.INF) -> void:
	if downed > 0.0:
		return
	amount *= 1.0 - Game.player_armor()   # angelegte Rüstung schützt
	hp -= amount
	if from != Vector3.INF:
		var push := global_position - from
		push.y = 0
		knock = push.normalized() * (4.0 + amount * 0.25)
		if is_on_floor():
			velocity.y = 3.5
	shake = maxf(shake, 0.25)
	Sfx.play("hurt", global_position, -3.0, 0.08, 0.25)
	Game.player_hit.emit(amount)
	if hp <= 0:
		Game.add_stat("downed")
		if Net.active and not Net.remotes.is_empty():   # Mitspieler können aufhelfen
			hp = 0.0
			downed = DOWNED_TIME
			velocity = Vector3.ZERO
			if manning:
				unman()
			cam.rotation.z = 0.5
			start_spectating(DOWNED_TIME, true)
			Game.announce("Du bist gefallen!\nEin Mitspieler kann dir aufhelfen (E), sonst wachst du in %d s am Lager auf." % int(DOWNED_TIME))
		else:
			_respawn()
			Game.announce("Du wurdest niedergeschlagen!")
	Game.set_player_hp(hp)


func _respawn() -> void:
	var lost := Game.lose_inventory()   # Spielregel "Beim Tod"
	if not lost.is_empty():
		if Game.rule("death") < 1.5:
			world.drop_items(global_position + Vector3.UP * 0.8, lost)
			Sfx.play("drop_bag", global_position, 0.0, 0.05, 0.0)
			Game.notify("Dein Inventar liegt, wo du gefallen bist (5 Minuten lang).")
		else:
			Game.notify("Dein Inventar ist verloren.")
	downed = 0.0
	if not game_ended:
		stop_spectating()
	cam.rotation.z = 0.0
	hp = 100
	global_position = SPAWN
	velocity = Vector3.ZERO
	Game.set_player_hp(hp)


## Mehrspieler: ein Mitspieler hilft uns auf.
func revive(by: String) -> void:
	if downed <= 0.0:
		return
	downed = 0.0
	cam.rotation.z = 0.0
	if not game_ended:
		stop_spectating()
	hp = 40.0
	Game.set_player_hp(hp)
	Game.announce("%s hat dir aufgeholfen!" % by)


## Geschütz bemannen: Spieler steht fest dahinter und zielt mit der Maus.
func man(b: Node) -> void:
	if b.id == "archer_tower":   # Bogenturm: oben stehen und mit dem eigenen Bogen schießen
		if Game.count("bow") <= 0:
			Game.notify("Auf dem Bogenturm schießt du mit deinem eigenen Bogen – du hast keinen.")
			return
		manning = b
		b.operator = self
		var i := Game.hotbar.find("bow")
		if i != -1:
			Game.select_slot(i)
		else:
			Game.put_in_hotbar("bow")
		_on_hotbar_changed()
		return
	manning = b
	b.operator = self
	for t in tools.values():
		t.visible = false
	bow.visible = false
	hand.visible = false


## Steht auf einem Bogenturm (schießt mit dem eigenen Bogen statt mit dem Turm).
func on_bow_tower() -> bool:
	return manning != null and is_instance_valid(manning) and manning.id == "archer_tower"


func unman() -> void:
	if manning and is_instance_valid(manning):
		manning.operator = null
		global_position = manning.exit_pos()
	manning = null
	_on_hotbar_changed()


var step_t := 0.0
var tar_slow := 0.0   # > 0: steckt im Pech
var fall_v := 0.0
const FALL_SAFE_V := 17.4   # Aufprall-Tempo ohne Schaden (~6 Blöcke tief bei Schwerkraft 25)


## Schritte und Landen hörbar machen.
func _step_sounds(delta: float, sprinting: bool) -> void:
	if not is_on_floor():
		fall_v = minf(fall_v, velocity.y)
		return
	if fall_v < -7.0:
		Sfx.play("land", global_position, -6.0)
		step_t = 0.0
		Fx.puff(self, global_position + Vector3.UP * 0.05, _dust_color(_ground_kind()), 14, 2.2, 0.12)   # Landewolke
	# Fallschaden: erst ab etwa 6 Blöcken Fallhöhe, danach langsam mehr (Wasser fängt auf, Leitern auch)
	if fall_v < -FALL_SAFE_V and not (world and global_position.y < world.water_level(global_position.x, global_position.z) + 0.2):
		var dmg := (-fall_v - FALL_SAFE_V) * 2.5
		take_damage(dmg)
		Game.notify("Autsch! Sturz: -%d Leben" % ceili(dmg))
	fall_v = 0.0
	var hv := Vector2(velocity.x, velocity.z).length()
	if hv < 1.0:
		step_t = 0.0
		return
	step_t -= delta
	if step_t <= 0.0:
		step_t = 0.3 if sprinting else 0.45
		var gk := _ground_kind()
		Sfx.play("step_" + gk, global_position, -18.0 if not sprinting else -15.0, 0.1, 0.0)
		# Staub bzw. Spritzer bei jedem Schritt (beim Rennen mehr)
		Fx.puff(self, global_position + Vector3.UP * 0.04 - global_transform.basis.z * 0.2, _dust_color(gk), 9 if sprinting else 6, 1.3 if sprinting else 0.8, 0.13)


## Farbe der Bodenpartikel je Untergrund.
func _dust_color(kind: String) -> Color:
	return {"grass": Color(0.55, 0.52, 0.34), "dirt": Color(0.5, 0.38, 0.25), "stone": Color(0.55, 0.55, 0.56),
		"wood": Color(0.6, 0.47, 0.3), "water": Color(0.75, 0.88, 1.0)}.get(kind, Color(0.5, 0.42, 0.3))


## Worauf der Spieler gerade steht: grass, dirt, stone, wood oder water.
func _ground_kind() -> String:
	var p := global_position
	if world and p.y < world.water_level(p.x, p.z) + 0.3:
		return "water"
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.2, p + Vector3.DOWN * 0.7)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var c: Node = hit.get("collider")
	while c != null and not c.is_in_group("structures") and c != world:
		c = c.get_parent()
	if c != null and c.is_in_group("structures"):   # Gebautes: Holz oder Stein je nach Baustoff
		var cost: Dictionary = Game.BLUEPRINTS.get(c.id, {}).get("cost", {})
		if cost.has("dirt"):
			return "dirt"
		return "stone" if cost.get("stone", 0) + cost.get("iron", 0) > cost.get("wood", 0) else "wood"
	if world == null:
		return "grass"
	var x := floori(p.x)
	var z := floori(p.z)
	if not world.in_mine(p).is_empty() or p.y < world.h_at(x, z) - 3.5:
		return "stone"   # Höhle/Steinschicht
	if world.dug.has(Vector2i(x, z)) or world.pitch_soil(x, z) >= 2:
		return "dirt"
	return "grass"


var cooldown_max := 0.0   # für den Abklingkreis ums Fadenkreuz


## Abklingzeit 0..1 (1 = gerade erst geschossen), für den Kreis ums Fadenkreuz.
func cooldown_frac() -> float:
	if manning and is_instance_valid(manning) and manning.has_method("reload_frac") and not on_bow_tower():
		return manning.reload_frac()
	if Game.selected_item() != "bow" or cooldown_max <= 0.0 or attack_cd <= 0.0:
		return 0.0
	return clampf(attack_cd / cooldown_max, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	_spectate_tick()
	if game_ended:   # Spiel vorbei: man schaut nur noch zu
		velocity = Vector3.ZERO
		return
	if downed > 0.0:   # liegt am Boden: nur fallen, warten (und einem Mitspieler zuschauen)
		downed -= delta
		if downed <= 0.0:
			_respawn()
			Game.announce("Du bist am Lager wieder aufgewacht.")
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return
	attack_cd -= delta
	_update_bow(delta)
	_hold_mine()
	if manning:
		if not is_instance_valid(manning):
			unman()
		else:
			velocity = Vector3.ZERO
			global_position = manning.seat()
			_regen_stamina(delta)
			return
	var ladder: Node = world.ladder_at(global_position) if world else null
	if ladder and not Game.ui_open:
		# Klettern: vorwärts/Springen = hoch, rückwärts = runter, sonst festhalten
		var up := Input.is_action_pressed("move_forward") or Input.is_action_pressed("jump")
		var down := Input.is_action_pressed("move_back")
		velocity.y = 3.2 if up else (-3.2 if down else 0.0)
		tired_jump = false
	elif not is_on_floor():
		# erschöpfter Sprung: träge und langsam, reicht aber noch für einen Block
		velocity.y -= gravity * (0.55 if tired_jump else 1.0) * delta
	elif Input.is_action_pressed("jump") and not Game.ui_open:
		tired_jump = exhausted or stamina < JUMP_COST
		if tired_jump:
			velocity.y = 5.6
		else:
			velocity.y = JUMP
			_use_stamina(JUMP_COST)
	else:
		tired_jump = false
	var dir := Vector2.ZERO if Game.ui_open else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var sprinting := Input.is_action_pressed("sprint") and dir != Vector2.ZERO and not exhausted
	if sprinting:
		_use_stamina(SPRINT_COST * delta * (1.0 - 0.5 * Game.skill_frac("endurance")))
		Game.add_xp("endurance", delta * 0.4)
		if stamina <= 0:
			exhausted = true
	_regen_stamina(delta)
	var speed := (SPRINT if sprinting else SPEED) * (1.0 + Game.ring_bonus("speed"))
	if world and global_position.y + 0.3 < world.water_level(global_position.x, global_position.z):
		speed *= 0.55   # im Wasser waten
	if tar_slow > 0.0:
		tar_slow -= delta
		speed *= 0.4    # zähes Pech
	var v := (transform.basis * Vector3(dir.x, 0, dir.y)) * speed
	velocity.x = v.x + knock.x
	velocity.z = v.z + knock.z
	knock = knock.move_toward(Vector3.ZERO, 16.0 * delta)
	move_and_slide()
	_step_sounds(delta, sprinting)
	_animate_legs(delta)
	if global_position.y < -70:   # durch die Welt gefallen (Höhlen reichen bis etwa -35)
		fall_v = 0.0
		global_position = SPAWN
		velocity = Vector3.ZERO
	_hunger_thirst(delta, sprinting)
	if hp < 100 and Game.hunger > 30.0 and Game.thirst > 30.0:
		hp = minf(100, hp + delta / 60.0 * (2.0 if Game.has_research("medicine") else 1.0) * (1.0 + Game.ring_bonus("regen")))   # 1 Leben pro Minute (nur satt und getrunken)
		Game.set_player_hp(hp)
	_update_fishing(delta)
	_update_ghost()
	if hud:
		var t = _target()
		var pr: String = t.get_prompt() if t else ""
		if pr == "" and Game.thirst < 99.0 and _can_drink():
			pr = "[E] Wasser trinken"
		hud.set_prompt(pr)


## Hunger und Durst sinken langsam (beim Sprinten schneller). Bei 0 kostet es Leben.
func _hunger_thirst(delta: float, sprinting: bool) -> void:
	var k := 1.8 if sprinting else 1.0
	Game.hunger = maxf(0.0, Game.hunger - HUNGER_RATE * k * delta)
	Game.thirst = maxf(0.0, Game.thirst - THIRST_RATE * k * delta)
	if Game.hunger <= 0.0 or Game.thirst <= 0.0:
		starve_t += delta
		if starve_t >= 3.0:
			starve_t = 0.0
			take_damage(2.0)
			Game.notify("Du verdurstest!" if Game.thirst <= 0.0 else "Du verhungerst!")
	else:
		starve_t = 0.0


## Punkt auf dem Wasser, auf den der Spieler schaut (bis max_d weit), sonst INF.
func _water_point(max_d := 12.0) -> Vector3:
	if world == null:
		return Vector3.INF
	var from := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * max_d, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var limit: float = max_d if hit.is_empty() else from.distance_to(hit.position) + 0.05
	var d := 0.4
	while d <= limit:
		var p := from + fwd * d
		var wl: float = world.water_level(p.x, p.z)
		if wl > -INF and p.y <= wl + 0.02:
			return Vector3(p.x, wl, p.z)
		d += 0.2
	return Vector3.INF


## Trinken geht (noch) nur am See: im Wasser stehen oder aufs Wasser schauen.
func _can_drink() -> bool:
	if world == null:
		return false
	if global_position.y + 0.4 > world.water_level(global_position.x, global_position.z) and _water_point(3.5) == Vector3.INF:
		return false
	return true


func _drink() -> bool:
	if attack_cd > 0:
		return false
	attack_cd = 0.5
	if Game.thirst >= 99.0:
		return false
	Game.thirst = minf(100.0, Game.thirst + 35.0)
	Sfx.play("drink", global_position, -4.0)
	preload("res://scripts/fx.gd").burst(world, global_position + Vector3.UP * 0.3 - global_transform.basis.z * 0.8, Color(0.6, 0.8, 1.0), 8, 1.5, 0.05)
	return true


## Angel auswerfen (oder wieder einholen). Fische beißen nach einer Weile von selbst an.
func _cast_rod() -> void:
	if attack_cd > 0:
		return
	attack_cd = 0.5
	if not fishing.is_empty():
		_stop_fishing()
		Game.notify("Angel eingeholt.")
		return
	var p := _water_point(12.0)
	if p == Vector3.INF:
		Game.notify("Nur auf Wasser")
		return
	var bob := Node3D.new()
	bob.add_child(_box(Vector3(0.12, 0.08, 0.12), Color(0.9, 0.15, 0.1), Vector3(0, 0.02, 0)))
	bob.add_child(_box(Vector3(0.08, 0.06, 0.08), Color(0.95, 0.95, 0.95), Vector3(0, 0.08, 0)))
	world.add_child(bob)
	bob.global_position = p
	Sfx.play("plop", p, -4.0)
	var wait := randf_range(5.0, 11.0) * (1.0 - 0.65 * Game.skill_frac("fishing"))
	fishing = {"node": bob, "t": wait, "from": global_position, "y": p.y}
	var tw := create_tween()
	tw.tween_property(tools["fishing_rod"], "rotation:x", -0.9, 0.12)
	tw.tween_property(tools["fishing_rod"], "rotation:x", 0.2, 0.3)


func _stop_fishing() -> void:
	if not fishing.is_empty() and is_instance_valid(fishing.node):
		fishing.node.queue_free()
	fishing = {}


func _update_fishing(delta: float) -> void:
	if fishing.is_empty():
		return
	var bob: Node3D = fishing.node
	if not is_instance_valid(bob) or Game.selected_item() != "fishing_rod" or global_position.distance_to(fishing.from) > 3.0:
		_stop_fishing()
		return
	fishing.t -= delta
	bob.global_position.y = fishing.y + sin(Time.get_ticks_msec() * 0.004) * 0.03
	if fishing.t <= 0.0:
		var p := bob.global_position
		_stop_fishing()
		preload("res://scripts/fx.gd").burst(world, p, Color(0.7, 0.85, 1.0), 12, 2.0, 0.06)
		Game.add_xp("fishing", 3.0)
		if randf() < 0.7 + 0.3 * Game.skill_frac("fishing"):
			world.drop_items(global_position + Vector3.UP * 1.2, {"fish": 1})
			Sfx.play("splash", bob.global_position, -2.0)
			Game.notify("Ein Fisch hat angebissen!")
		else:
			Game.notify("Der Fisch ist entwischt …")


func _use_stamina(amount: float) -> void:
	amount *= 1.0 - Game.ring_bonus("stamina")
	stamina = maxf(0.0, stamina - amount)
	if stamina <= 0.0:
		exhausted = true   # leer: kein Sprint und nur noch schwache Sprünge bis 25
	regen_wait = REGEN_DELAY
	Game.player_stamina = stamina


## Hungrig oder durstig: Ausdauer kommt langsamer wieder (unter 40 % immer weniger, leer nur noch 30 %).
func need_regen_mult() -> float:
	var low := minf(Game.hunger, Game.thirst)
	return 1.0 if low >= 40.0 else lerpf(0.3, 1.0, low / 40.0)


func _regen_stamina(delta: float) -> void:
	if tired_jump:
		return   # erschöpfter Sprung: erst nach der Landung erholen
	if regen_wait > 0:
		regen_wait -= delta
	elif stamina < STAMINA_MAX:
		stamina = minf(STAMINA_MAX, stamina + STAMINA_REGEN * need_regen_mult() * delta)
		Game.player_stamina = stamina
	if exhausted and stamina >= 25.0:
		exhausted = false


func _process(delta: float) -> void:
	# Kamerawackeln bei Treffern
	if shake > 0:
		shake = maxf(0.0, shake - delta)
		var k := shake * 0.25
		cam.h_offset = randf_range(-k, k)
		cam.v_offset = randf_range(-k, k)
	elif cam.h_offset != 0.0:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func _target() -> Node:
	if _hit_distance() > REACH:
		return null
	var n: Node = ray.get_collider()
	while n and not n.has_method("interact"):
		n = n.get_parent()
	return n
