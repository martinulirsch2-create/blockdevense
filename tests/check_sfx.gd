extends Node
## Prüft, dass die neuen Geräusche geladen sind.
func _ready() -> void:
	await get_tree().process_frame
	for k in ["baa", "cluck", "knight", "armor_step", "drop_bag", "crank", "bow", "ui_click", "swing", "hit", "catapult_creak", "cannon", "roar", "growl", "howl", "bones", "magic", "grunt", "die", "hurt", "arrow_hit"]:
		print("SFX %s: %d" % [k, Sfx.sounds.get(k, []).size()])
	Sfx.ui("ui_click")
	Sfx.play("baa", Vector3.ZERO)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()
