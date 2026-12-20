extends StaticBody3D
## Sturmleiter der Orks: ein Leiterträger lehnt sie an eine Palisade oder Steinmauer.
## Gegner klettern daran ins Lager, wenn das der kürzeste Weg ist.
## Nur mit der Axt lässt sie sich zerhacken.

const MAX_HP := 80.0

var hp := MAX_HP
var cell := Vector2i.ZERO    # Säule, in der die Leiter steht (vor der Mauer)
var dir := Vector2i.ZERO     # Richtung zur Mauer
var top := 0.0               # Höhe der Mauerkrone (Welt-y)
var land := Vector2i.ZERO    # Säule hinter der Mauer, wo man herunterspringt
var lean := Vector2.ZERO     # geradewegs zur Mauerfläche (bei schrägen Mauern nicht gleich dir)
var back := 0.0              # so weit steht sie von der Feldmitte zurück
var world: Node
var label: Label3D
var _warned := false


func setup(w: Node, c: Vector2i, d: Vector2i, ground: float, wall_top: float, land_cell: Vector2i, lean_dir: Vector2, lean_back: float) -> void:
	lean = lean_dir
	back = lean_back
	world = w
	cell = c
	dir = d
	top = wall_top
	land = land_cell
	add_to_group("enemy_ladders")
	collision_layer = 2   # Spieler kann sie anvisieren, Gegner laufen nicht dagegen
	collision_mask = 0
	var h := wall_top - ground + 0.6
	var root := Node3D.new()
	add_child(root)
	make_ladder(root, h)
	position = Vector3(c.x + 0.5 - lean.x * back, ground, c.y + 0.5 - lean.y * back)
	rotation.y = atan2(-lean.x, -lean.y)   # lokales -Z zeigt zur Mauer
	root.position.z = 0.3
	root.rotation.x = -minf(0.12, 0.32 / h)   # oben an die Mauer gelehnt, lange Leitern steiler (sonst stecken sie im Stein)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.8, h, 0.3)
	cs.shape = bs
	cs.position = Vector3(0, h / 2.0, -0.3)
	add_child(cs)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 36
	label.pixel_size = 0.004
	label.outline_size = 8
	label.modulate = Color(1, 0.6, 0.35)
	label.position = Vector3(0, minf(h, 2.2), 0.2)
	add_child(label)
	_update_label()


## Leiter aus Stücken der Wachturmleiter (assets/models/ladder.glb), übereinander gesetzt und
## leicht gestreckt, bis sie genau h hoch ist. Holme bei z = -0.4, wie die Bau-Leiter.
const LADDER_PIECE := preload("res://assets/models/ladder.glb")
static var _piece_len := 0.0


static func make_ladder(root: Node3D, h: float) -> void:
	if _piece_len <= 0.0:
		var probe: Node3D = LADDER_PIECE.instantiate()
		for mi in probe.find_children("*", "MeshInstance3D", true, false):
			_piece_len = maxf(_piece_len, mi.mesh.get_aabb().end.y)
		probe.free()
	var n := maxi(1, roundi(h / _piece_len))
	var k := h / (n * _piece_len)   # Streckung, damit die Stücke genau bis oben reichen
	for i in n:
		var piece: Node3D = LADDER_PIECE.instantiate()
		piece.position = Vector3(0, i * _piece_len * k, -0.4)
		piece.scale = Vector3(1.0, k, 1.0)
		root.add_child(piece)


## Unten an der Leiter (hier beginnt der Aufstieg).
func foot() -> Vector3:
	return Vector3(position.x + lean.x * 0.15, position.y, position.z + lean.y * 0.15)


## Hinter der Mauer: bis hierher oben hinüber, dann hinunter (weit genug von der Mauer weg).
func land_at() -> Vector2:
	return Vector2(land) + Vector2(0.5, 0.5) + lean * back


func _update_label() -> void:
	label.text = "Orc ladder ♥ %d" % maxi(0, ceili(hp))


## Nur Äxte zerhacken die Leiter (Pfeile, Schwerter usw. richten nichts aus).
func take_damage(amount: float, _from = null) -> void:
	if hp <= 0:
		return
	var item: String = Game.selected_item()
	if not (item.ends_with("axe") and not item.ends_with("pickaxe")):
		if not _warned:
			_warned = true
			Game.notify("Axe only")
		return
	if Net.is_client():   # der Host zählt die Treffer, wir sehen nur Späne
		Net.send("ladhit", [cell, amount])
		Sfx.play("hit_wood", global_position + Vector3.UP, -4.0, 0.1)
		preload("res://scripts/fx.gd").burst(get_parent(), global_position + Vector3.UP * 1.2, Color(0.5, 0.35, 0.2), 10, 2.5, 0.05)
		return
	chop_hit(amount)


## Treffer mit der Axt (auch vom Mitspieler, über den Host).
func chop_hit(amount: float) -> void:
	if hp <= 0:
		return
	hp -= amount * 1.5
	Sfx.play("hit_wood", global_position + Vector3.UP, -4.0, 0.1)
	preload("res://scripts/fx.gd").burst(get_parent(), global_position + Vector3.UP * 1.2, Color(0.5, 0.35, 0.2), 10, 2.5, 0.05)
	_update_label()
	if hp <= 0:
		_break()


func _break() -> void:
	Sfx.play("break", global_position + Vector3.UP, 0.0)
	preload("res://scripts/fx.gd").burst(get_parent(), global_position + Vector3.UP * 1.5, Color(0.55, 0.4, 0.22), 30, 4.0, 0.08)
	collision_layer = 0
	if world and world.has_method("ladder_gone"):
		world.ladder_gone(self)
	var tw := create_tween()
	tw.tween_property(self, "rotation:x", PI / 2, 0.5).set_ease(Tween.EASE_IN)   # kippt um
	tw.tween_property(self, "scale", Vector3(1, 0.01, 1), 0.4)
	tw.tween_callback(queue_free)
