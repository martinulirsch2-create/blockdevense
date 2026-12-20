extends StaticBody3D
## Verschlossene Tür in einem Dungeon. Mit dem passenden Schlüssel (wird verbraucht) geht sie auf:
## das Gitter fährt in die Decke. Geöffnet bleibt sie für alle (Mehrspieler, Spielstand).

var key_id := ""
var idx := -1
var opened := false
var leaf: Node3D


func _ready() -> void:
	add_to_group("dungeon_doors")


func get_prompt() -> String:
	if opened:
		return ""
	if Game.count(key_id) > 0:
		return "[E] Unlock door (%s)" % Game.item_name(key_id)
	return "Locked – %s needed" % Game.item_name(key_id)


func interact(_player: Node) -> void:
	if opened:
		return
	if Game.count(key_id) <= 0:
		Game.notify("The door is locked. You need: %s" % Game.item_name(key_id))
		Sfx.play("hit_wood_0", global_position + Vector3.UP, -6.0)
		return
	Game.remove_items({key_id: 1})
	open_door(true)
	var w := get_parent()
	if w and w.has_method("net_send"):
		w.net_send("dgdoor", [idx])


## Aufschließen: Gitter hoch, Durchgang frei. instant: ohne Bewegung (Spielstand laden).
func open_door(sound: bool, instant := false) -> void:
	if opened:
		return
	opened = true
	if get_parent() and get_parent().has_method("forget_sites"):
		get_tree().create_timer(0.5).timeout.connect(get_parent().forget_sites)   # Gegner finden jetzt hindurch
	for c in get_children():
		if c is CollisionShape3D:
			c.set_deferred("disabled", true)
	if leaf:
		if instant:
			leaf.position.y += 3.7
		else:
			create_tween().tween_property(leaf, "position:y", leaf.position.y + 3.7, 2.2).set_trans(Tween.TRANS_SINE)
	if sound:
		Sfx.play("ram", global_position + Vector3.UP * 2.0, -4.0)
		Game.announce("The door is open!")
