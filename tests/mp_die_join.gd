extends Node
## Mehrspieler-Todesanimation (Mitspieler): siehe tests/mp_die_host.gd.
var checker := false
func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(50.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")

func _check() -> void:
	get_tree().create_timer(160.0).timeout.connect(get_tree().quit)
	var seen := {}
	var wt := ""
	while true:
		await get_tree().create_timer(0.1).timeout
		if Game.wave_text != wt:
			wt = Game.wave_text
			print("TEST join wave_text='", wt, "'")
		if Game.research_active != "" and not seen.has("research"):
			seen["research"] = true
			print("TEST join research=", Game.research_active, " left=", int(Game.research_left))
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.puppet and e.kind == "orc":
				var k := "%d hp=%.0f rotx=%.2f phys=%s" % [e.net_id, e.hp, e.rotation.x, e.is_physics_processing()]
				if OS.get_environment("JOIN_KILL") != "" and e.hp > 0 and not e.has_meta("hit_sent"):
					e.set_meta("hit_sent", true)
					await get_tree().create_timer(1.0).timeout
					print("TEST join hits ", e.net_id, " xp_before=", Game.xp)
					e.take_damage(99999.0)
					get_tree().create_timer(3.0).timeout.connect(func(): print("TEST join xp_after=", Game.xp, " unlocked=", Game.xp_unlocked))
				if not seen.has(k):
					seen[k] = true
					print("TEST join ", k)
