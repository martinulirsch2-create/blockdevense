extends Node
## Mehrspieler (Mitspieler) zu mp27_host.
var checker := false
var log := []


func _has(t: String) -> int:
	return log.filter(func(x): return t.to_lower() in x.to_lower()).size()


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	Game.notified.connect(func(t): log.append(t))
	Game.announced.connect(func(t): log.append(t))
	var w: Node = null
	while w == null:
		await get_tree().create_timer(0.25).timeout
		var c := get_tree().current_scene
		if c and c.has_method("save_data") and c.player:
			w = c
	w.player.set_physics_process(false)
	w.player.global_position = Vector3(3, w.h_at(3, 6) + 0.3, 6)
	var hp0: float = w.player.hp
	var t := 0.0
	while _has("poisoned") == 0 and t < 25.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	await get_tree().create_timer(3.0).timeout
	print("TEST join poison messages=", _has("poisoned"), " (soll >0) hp ", hp0, " -> ", snappedf(w.player.hp, 0.1))
	Game.choose_class("gelehrter")
	var tp: int = Game.talent_points
	Game.npc_progress["Boy"] = [Game.INTRO_BOY, false]
	Game.npc_progress["Old Man"] = [Game.INTRO_OLD_MAN, false]
	Game.check_intro()
	w.find_children("*", "", true, false).filter(func(n): return n.has_method("share_intro_unlock"))[0].share_intro_unlock()
	print("TEST join intro complete=", _has("Introduction complete"), " (soll 1) scholar +", Game.talent_points - tp)
	t = 0.0
	while _has("caravan has been") == 0 and t < 40.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	print("TEST join caravan told=", _has("caravan has been"), " day=", w.day_count, " h=", snappedf(w.hour, 0.1))
	w.player.hp = 1.0e6
	await get_tree().create_timer(12.0).timeout
	var most := 0
	var day: int = w.day_count
	t = 0.0
	while t < 170.0 and is_instance_valid(w) and not (w.day_count > day and w.hour > 6.5 and w.hour < 12.0):
		w.player.hp = 1.0e6
		await get_tree().create_timer(1.0).timeout
		t += 1.0
		most = maxi(most, get_tree().get_nodes_in_group("enemies").size())
		if int(t) % 20 == 0:
			print("TEST join night h=", snappedf(w.hour, 0.1), " enemies=", get_tree().get_nodes_in_group("enemies").size(), " structures=", w.structures.size())
	print("TEST join morning day=", w.day_count, " h=", snappedf(w.hour, 0.1), " most=", most, " waves=", Game.waves_done, " structures=", w.structures.size(), " connected=", Net.active)
	print("TEST DONE")
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()
