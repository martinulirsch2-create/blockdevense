extends Control
## Bogen mit allen Gegenstands- und Bauplan-Symbolen (Name darunter), zum Prüfen auf Doppelte. SHOT_DIR = Bild.

const HudScript := preload("res://scripts/hud.gd")
var ids: Array = []
var hud: Node


func _ready() -> void:
	ids = Game.ITEM_NAMES.keys()
	for b in Game.BLUEPRINTS:
		if not b in ids and not Game.BLUEPRINTS[b].get("item", "") in ids:
			ids.append(b)
	hud = HudScript.new()
	size = Vector2(1920, 1080)
	var cols := 10
	for i in ids.size():
		var c := Control.new()
		c.position = Vector2(20 + (i % cols) * 134, 20 + (i / cols) * 96)
		c.size = Vector2(48, 48)
		var id: String = ids[i]
		var draw_id: String = Game.BLUEPRINTS[id].get("item", id) if Game.BLUEPRINTS.has(id) else id
		c.draw.connect(func(): hud._draw_icon(c, draw_id))
		add_child(c)
		var l := Label.new()
		l.text = Game.item_name(id) if Game.ITEM_NAMES.has(id) else str(Game.BLUEPRINTS[id].get("name", id)).get_slice(" (", 0)
		l.position = c.position + Vector2(-30, 52)
		l.size = Vector2(110, 20)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 11)
		l.clip_text = true
		add_child(l)
	print("ICONS n=", ids.size())
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png(OS.get_environment("SHOT_DIR") + "/icon_sheet.png")
	get_tree().quit()
