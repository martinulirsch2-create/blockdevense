extends StaticBody3D
## Bewohner des Lagers: gibt Aufträge gegen Belohnungen und muss gegen
## Gegnerwellen verteidigt werden.
##
## Ein Auftrag ist ein Dictionary:
##   intro, thanks: Text
##   need: {item_id: menge}
##   reward: {"axe": true} / {"gold": n} / {"blueprint": id} / {"item": id}
##   requires_axe: (optional) erst wenn der Spieler die Axt hat
##   requires_waves: (optional) erst wenn so viele Wellen abgewehrt sind
##   merchant: (optional) danach kommt der Händler ins Lager
##   scholar: (optional) danach kommt der Gelehrte ans Feuer

signal died(npc: Node)
signal all_done(npc: Node)   # letzter Auftrag erledigt
signal summon_merchant(npc: Node)   # Auftrag mit "merchant": der Händler kommt
signal summon_scholar(npc: Node)    # Auftrag mit "scholar": der Gelehrte kommt ans Feuer

const AnimUtil := preload("res://scripts/anim_util.gd")

var npc_name := "Villager"
var shown_name := ""   # nur zur Anzeige, "" = npc_name (das ist der Schlüssel im Spielstand)
var voice := ""        # wer spricht, "" = npc_name
var quests: Array = []
var done_text := "Thanks for everything."
## Fortschritt ist pro Spieler (Game.npc_progress): im Mehrspieler macht jeder die Aufträge selbst und bekommt die Belohnung selbst.
var stage: int:
	get:
		return Game.npc_progress.get(npc_name, [0, false])[0]
	set(v):
		Game.npc_progress[npc_name] = [v, talked]
var talked: bool:
	get:
		return Game.npc_progress.get(npc_name, [0, false])[1]
	set(v):
		Game.npc_progress[npc_name] = [stage, v]
var max_hp := 100.0
var hp := 100.0
var label: Label3D


var regen := 1.0 / 60.0   # Leben je Sekunde
var last_alert := -10000   # ms, Drosselung der Angriffswarnung

func _ready() -> void:
	add_to_group("inhabitants")
	AnimUtil.setup(self)
	label = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.004
	label.outline_size = 10
	label.add_to_group("name_tags")   # nur beim Hinschauen (world._name_tags)
	label.no_depth_test = true
	add_child(label)
	_update_label()


func _process(delta: float) -> void:
	if is_alive() and hp < max_hp:
		var before := ceili(hp)
		hp = minf(max_hp, hp + delta * regen)
		if ceili(hp) != before:
			_update_label()


func set_label_height(h: float) -> void:
	label.position.y = h


func _update_label() -> void:
	var s := title()
	if hp < max_hp:
		s += "\n♥ %d" % maxi(0, ceili(hp))
	label.text = s
	label.modulate = Color(1, 0.4, 0.4) if hp < max_hp * 0.35 else Color.WHITE


## Einleitung geschafft: gilt für alle Mitspieler, sonst bekämen sie nie Erfahrung (auch keine Kill-XP).
func share_intro_unlock() -> bool:
	if not Net.active:
		return false
	var w: Node = get_parent()
	while w and not w.has_method("net_send"):
		w = w.get_parent()
	if w:
		w.net_send("xpon", [Net.my_name])
	return w != null


func title() -> String:
	return shown_name if shown_name else npc_name


func is_alive() -> bool:
	return hp > 0


func get_prompt() -> String:
	return "[E] Talk to %s" % npc_name if is_alive() else ""


func interact(_player: Node) -> void:
	if not is_alive():
		return
	if stage >= quests.size():
		Game.say("%s: %s" % [voice if voice else title(), done_text])
		return
	var q: Dictionary = quests[stage]
	if q.get("requires_axe", false) and not Game.has_axe:
		Game.say("%s: Come back when you have a tool. Maybe the boy can help you." % npc_name)
		return
	var waves: int = q.get("requires_waves", 0)
	if Game.waves_done < waves:
		var left := waves - Game.waves_done
		Game.say("%s: You are not ready yet. First survive %s – then we'll talk again." % [voice if voice else title(), "one more wave" if left == 1 else "%d more waves" % left])
		return
	if not talked:
		talked = true
		Game.say("%s: %s" % [voice if voice else title(), q.intro])
		Game.set_quest(npc_name, q.need)
		return
	if not Game.has_items(q.need):
		Game.say("%s: You don't have everything yet." % (voice if voice else title()))
		return
	Game.remove_items(q.need)
	var reward: Dictionary = q.reward
	var extra := ""
	if reward.get("axe", false) and not Game.has_axe:
		Game.give_axe()
		extra = "\n[Primitive wooden axe received – left mouse button: fell trees and fight]"
	if reward.has("item"):
		Game.add_item(reward.item, 1)
		if reward.item in Game.TOOLS:
			Game.quick_to_hotbar(reward.item)   # nur Werkzeuge und Waffen kommen in die Hotbar
		extra += "\n[%s received]" % Game.item_name(reward.item)
	if reward.has("gold"):
		Game.add_money(reward.gold)
		extra += "\n[+%d gold]" % reward.gold
	if reward.has("blueprint"):
		var ids: Array = reward.blueprint if reward.blueprint is Array else [reward.blueprint]
		var names := []
		for id in ids:
			Game.unlock_blueprint(id)
			names.append(Game.blueprint_title(id))
		extra += "\n[Blueprint received: %s]" % ", ".join(PackedStringArray(names))
	Game.say("%s: %s%s" % [voice if voice else title(), q.thanks, extra])
	Game.set_quest(npc_name, {})
	stage += 1
	talked = false
	var was_unlocked := Game.xp_unlocked
	Game.check_intro()   # Einleitung geschafft? Dann gibt es ab jetzt Erfahrung
	if Game.xp_unlocked and not was_unlocked:
		share_intro_unlock()
	Game.quest_changed.emit()   # Einleitungsfortschritt in der Auftragsanzeige
	if q.get("merchant", false):
		summon_merchant.emit(self)
	if q.get("scholar", false):
		summon_scholar.emit(self)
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
		Game.alert_all("⚠ %s is under attack!" % title())
	if hp <= 0:
		Game.say("%s has fallen!" % title())
		Game.set_quest(npc_name, {})
		_fall()
		collision_layer = 0
		died.emit(self)


## Umkippen.
func _fall() -> void:
	var tw := create_tween()
	tw.tween_property(self, "rotation:x", -PI / 2, 0.6)
