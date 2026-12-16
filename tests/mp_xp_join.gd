extends Node
## Mehrspieler-XP (Mitspieler): siehe tests/mp_xp_host.gd.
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
	get_tree().create_timer(190.0).timeout.connect(get_tree().quit)
	Game.alerted.connect(func(t): print("TEST join alert: ", t))
	var was := false
	var hit := false
	while true:
		await get_tree().create_timer(0.1).timeout
		if Game.xp_unlocked != was:
			was = Game.xp_unlocked
			print("TEST join unlocked=", was)
		if was and not hit:
			for e in get_tree().get_nodes_in_group("enemies"):
				if e.puppet and e.kind == "orc" and e.hp > 0:
					hit = true
					var xp0: float = Game.xp
					e.take_damage(99999.0)
					await get_tree().create_timer(3.0).timeout
					print("TEST join kill xp ", xp0, " -> ", Game.xp, " orc hp=", e.hp if is_instance_valid(e) else -1.0)
					break
