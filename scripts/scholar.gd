extends "res://scripts/npc.gd"
## Der Gelehrte am Lagerfeuer: erforscht Neues, wenn man ihm viele Rohstoffe bringt (Liste in Game.RESEARCH).
## Wird er niedergeschlagen, ist das nicht das Ende: er erholt sich nach einer Weile.

var down_t := 0.0


func get_prompt() -> String:
	if not is_alive():
		return "The scholar is recovering ..."
	return "[E] Talk to the scholar"


func interact(p: Node) -> void:
	if not is_alive():
		return
	var w := get_parent().get_parent()
	if not w.has_structure("research_table"):   # geforscht wird am Forschungstisch
		Game.say("Scholar: Build a Research Table (talent tree, Knowledge) – there we research workshops.")
		return
	Game.say("Scholar: Let us see what we can research.")
	if p and p.get("hud"):
		p.hud.open_research(null)


func take_damage(amount: float) -> void:
	if not is_alive():
		return
	hp -= amount
	_update_label()
	var now := Time.get_ticks_msec()
	if hp > 0 and now - last_alert > 5000:
		last_alert = now
		Game.alert_all("⚠ %s is under attack!" % npc_name)
	if hp <= 0:
		Game.say("%s is wounded and must recover." % npc_name)
		down_t = 90.0
		collision_layer = 0
		create_tween().tween_property(self, "rotation:x", -PI / 2, 0.6)


func _process(delta: float) -> void:
	if down_t > 0.0:
		down_t -= delta
		if down_t <= 0.0:
			hp = max_hp * 0.5
			collision_layer = 1
			create_tween().tween_property(self, "rotation:x", 0.0, 0.6)
			_update_label()
		return
	super._process(delta)
