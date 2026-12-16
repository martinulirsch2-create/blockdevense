extends Node
## Gegenstück zu tests/mp_chop_host.gd: steht beim Host, schaut die geteilte XP an, fällt dann selbst einen Baum.
var checker := false
func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(40.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")

func _check() -> void:
	get_tree().create_timer(220.0).timeout.connect(get_tree().quit)
	Game.xp_gained.connect(func(g): print("TEST join gained ", snappedf(g, 0.01)))
	var w: Node = null
	while w == null or not is_instance_valid(w) or w.get("player") == null or Net.remotes.is_empty():
		await get_tree().create_timer(0.5).timeout
		w = Net._world()
	var p = w.player
	print("TEST join in world unlocked=", Game.xp_unlocked)
	if not Game.xp_unlocked:   # Mitspieler schafft die Einleitung (wie npc.gd nach dem letzten Auftrag)
		Game.npc_progress["Boy"] = [Game.INTRO_BOY, false]
		Game.npc_progress["Old Man"] = [Game.INTRO_OLD_MAN, false]
		Game.check_intro()
		for n in get_tree().get_nodes_in_group("inhabitants"):
			if n.has_method("share_intro_unlock"):
				print("TEST join shared=", n.share_intro_unlock())
				break
	# beim Host bleiben, bis er gefällt hat
	for i in 70:
		var r = Net.remotes.values()[0]
		if is_instance_valid(r):
			p.global_position = r.global_position + Vector3(0, 0.3, 2.5)
		await get_tree().create_timer(0.5).timeout
	print("TEST join xp after host chop=", Game.xp, " lvl=", Game.level)
	var tree = null
	for tr in get_tree().get_nodes_in_group("harvest_wood"):
		if tr.hp > 0 and (tree == null or tr.global_position.distance_to(p.global_position) < tree.global_position.distance_to(p.global_position)):
			tree = tr
	Game.add_item("iron_axe", 1)
	Game.hotbar[0] = "iron_axe"
	Game.selected = 0
	Game.hotbar_changed.emit()
	var tp: Vector3 = tree.global_position
	p.global_position = tp + Vector3(1.4, 0, 0)
	p.global_position.y = w.ground_y(p.global_position.x, p.global_position.z)
	p.look_at(Vector3(tp.x, p.global_position.y, tp.z))
	p.cam.rotation.x = -0.15
	await get_tree().create_timer(1.0).timeout
	var xp0: float = Game.xp
	for i in 60:
		if tree.hp <= 0:
			break
		p.attack_cd = 0.0
		p.stamina = 999.0
		p._attack()
		await get_tree().create_timer(0.15).timeout
	print("TEST join chop tree hp=", tree.hp, " xp ", xp0, " -> ", Game.xp)
