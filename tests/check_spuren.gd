extends Node
## Kampfspuren und Schadensrauch: Flecken bei Treffern und Tod, Stampfer, Rauch ab halben HP, weg nach Reparatur.
func ok(b: bool, t: String) -> void:
	print("TEST ", "OK   " if b else "FAIL ", t)


func _ready() -> void:
	var w: Node = load("res://main.tscn").instantiate()
	add_child(w)
	await get_tree().create_timer(1.5).timeout
	var L := preload("res://scripts/shot_look.gd")
	var at: Vector3 = w.player.global_position + Vector3(6, 0, 0)
	at.y = w.ground_y(at.x, at.z)
	var e: Node3D = w._spawn_enemy("orc", at)
	await get_tree().create_timer(0.3).timeout
	e.global_position = at
	e.take_damage(9999.0)
	await get_tree().process_frame
	ok(L._marks.size() >= 1, "Fleck beim Tod (%d)" % L._marks.size())
	var n: int = L._marks.size()
	e.slam_fx(at)
	ok(L._marks.size() > n, "Stampfer reißt den Boden auf")
	var c := Vector3i(4, w.h_at(4, 4), 4)
	w.place_structure("archer_tower", c)
	var s: Node3D
	for x in get_tree().get_nodes_in_group("structures"):
		if x.id == "archer_tower":
			s = x
	s.take_damage(s.max_hp * 0.8)
	ok(s.has_node("DamageSmoke/Smoke") and s.get_node("DamageSmoke/Embers").emitting, "Turm raucht und glüht")
	s.hp = s.max_hp
	s._shade()
	await get_tree().process_frame
	ok(not s.has_node("DamageSmoke"), "repariert: kein Rauch")
	print("TEST DONE")
	get_tree().quit()
