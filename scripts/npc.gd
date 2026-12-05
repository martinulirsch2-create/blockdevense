extends StaticBody3D
## Bewohner des Lagers: gibt Aufträge gegen Belohnungen und muss gegen
## Gegnerwellen verteidigt werden.
##
## Ein Auftrag ist ein Dictionary:
##   intro, thanks: Text
##   need: {item_id: menge}
##   reward: {"axe": true} / {"gold": n} / {"blueprint": id} / {"item": id}
##   requires_axe: (optional) erst wenn der Spieler die Axt hat

signal died(npc: Node)
signal all_done(npc: Node)   # letzter Auftrag erledigt

const AnimUtil := preload("res://scripts/anim_util.gd")

var npc_name := "Bewohner"
var quests: Array = []
var done_text := "Danke für alles."
var stage := 0
var talked := false
var max_hp := 100.0
var hp := 100.0
var label: Label3D


var last_alert := -10000   # ms, Drosselung der Angriffswarnung

func _ready() -> void:
	add_to_group("inhabitants")
	AnimUtil.setup(self)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.004
	label.outline_size = 10
	label.no_depth_test = true
	add_child(label)
	_update_label()


func _process(delta: float) -> void:
	# 1 Leben pro Minute, solange der Bewohner lebt
	if is_alive() and hp < max_hp:
		var before := ceili(hp)
		hp = minf(max_hp, hp + delta / 60.0)
		if ceili(hp) != before:
			_update_label()


func set_label_height(h: float) -> void:
	label.position.y = h


func _update_label() -> void:
	var s := npc_name
	if hp < max_hp:
		s += "\n♥ %d" % maxi(0, ceili(hp))
	label.text = s
	label.modulate = Color(1, 0.4, 0.4) if hp < max_hp * 0.35 else Color.WHITE


func is_alive() -> bool:
	return hp > 0


func get_prompt() -> String:
	return "[E] Mit %s reden" % npc_name if is_alive() else ""


func interact(_player: Node) -> void:
	if not is_alive():
		return
	if stage >= quests.size():
		Game.say("%s: %s" % [npc_name, done_text])
		return
	var q: Dictionary = quests[stage]
	if q.get("requires_axe", false) and not Game.has_axe:
		Game.say("%s: Komm wieder, wenn du ein Werkzeug hast. Vielleicht kann dir der Junge helfen." % npc_name)
		return
	if not talked:
		talked = true
		Game.say("%s: %s" % [npc_name, q.intro])
		Game.set_quest(npc_name, q.need)
		return
	if not Game.has_items(q.need):
		Game.say("%s: Du hast noch nicht alles beisammen." % npc_name)
		return
	Game.remove_items(q.need)
	var reward: Dictionary = q.reward
	var extra := ""
	if reward.get("axe", false):
		Game.give_axe()
		extra = "\n[Primitive Holzaxt erhalten – linke Maustaste: Bäume fällen und kämpfen]"
	if reward.has("item"):
		Game.add_item(reward.item, 1)
		if reward.item in Game.TOOLS:
			Game.quick_to_hotbar(reward.item)   # nur Werkzeuge und Waffen kommen in die Hotbar
		extra = "
[%s erhalten]" % Game.item_name(reward.item)
	if reward.has("gold"):
		Game.add_money(reward.gold)
		extra = "\n[+%d Gold]" % reward.gold
	if reward.has("blueprint"):
		var ids: Array = reward.blueprint if reward.blueprint is Array else [reward.blueprint]
		var names := []
		for id in ids:
			Game.unlock_blueprint(id)
			names.append(Game.blueprint_title(id))
		extra = "\n[Bauplan erhalten: %s – drücke F für das Baumenü]" % ", ".join(PackedStringArray(names))
	Game.say("%s: %s%s" % [npc_name, q.thanks, extra])
	Game.set_quest(npc_name, {})
	stage += 1
	talked = false
	if stage >= quests.size():
		all_done.emit(self)


func take_damage(amount: float) -> void:
	if not is_alive():
		return
	hp -= amount
	_update_label()
	var now := Time.get_ticks_msec()
	if hp > 0 and now - last_alert > 5000:   # höchstens alle 5 s melden
		last_alert = now
		Game.alert("⚠ %s wird angegriffen!" % npc_name)
	if hp <= 0:
		Game.say("%s ist gefallen!" % npc_name)
		Game.set_quest(npc_name, {})
		# umkippen
		var tw := create_tween()
		tw.tween_property(self, "rotation:x", -PI / 2, 0.6)
		collision_layer = 0
		died.emit(self)
