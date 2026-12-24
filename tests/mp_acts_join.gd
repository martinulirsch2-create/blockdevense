extends Node
## Gegenstück zu mp_acts_host.gd: notiert Werkzeug, Bewegung und Haltung des Hosts.
const WANT := ["hand_axe/stone", "iron_pickaxe/mine", "cobble/throw", "water_bucket/dip", "bow/draw", "iron_sword/guard", "fishing_rod/angle", "carry_sheep/hold", "boss/sp_dash"]
var checker := false


func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(1.0).timeout
	Net.my_name = "Gast"
	Net.join("127.0.0.1")


func _check() -> void:
	var seen := {}
	var t := 0.0
	while t < 120.0 and not seen.has("boss/sp_dash"):
		await get_tree().process_frame
		t += get_process_delta_time()
		for r in Net.remotes.values():
			if not is_instance_valid(r):
				continue
			var what: String = r.pose.act if r.pose.act != "" else ("draw" if r.pose.aim > 0.5 else "")
			if what != "":
				seen["%s/%s" % [r.item, what]] = r.hand.get_child_count() + r.bow_hand.get_child_count() + int(is_instance_valid(r._load))
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.puppet and e.anim and e.anim.current_animation == "sp_dash":
				seen["boss/sp_dash"] = 1
	print("TEST gesehen: ", seen)
	var miss := WANT.filter(func(k): return not seen.has(k) or seen[k] == 0)
	print("TEST Mitspieler sieht alles: ", "OK" if miss.is_empty() else "FEHLER " + str(miss))
	get_tree().quit()
