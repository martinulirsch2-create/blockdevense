extends StaticBody3D
## Aufsammelbares Objekt (Stock, Kieselstein ...). Spieler drückt E.

@export var item_id := "stick"
@export var amount := 1


func _ready() -> void:
	add_to_group("pickups")


func get_prompt() -> String:
	return "[E] %s aufheben" % Game.item_name(item_id)


func interact(_player: Node) -> void:
	Net.send("pickup", [global_position])
	Game.add_item(item_id, amount)
	Game.notify("+%d %s" % [amount, Game.item_name(item_id)])
	queue_free()
