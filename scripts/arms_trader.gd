extends "res://scripts/trader.gd"
## Waffenhändler (Marktstand "arms_stall", ab Dorf): jeden Tag andere Waffen, Rüstungen und Munition, dazu ein Tagesangebot.
## Kauft auch gebrauchte Waffen und Rüstungen an – immer billiger, als er oder die Karawane verkauft.

const GEAR := {"bow": 25.0, "crossbow": 75.0, "iron_sword": 125.0, "silver_sword": 200.0, "iron_axe": 85.0, "iron_pickaxe": 85.0,
	"copper_helmet": 75.0, "copper_armor": 110.0, "copper_legs": 110.0, "copper_boots": 70.0,
	"iron_helmet": 105.0, "armor": 210.0, "iron_legs": 155.0, "iron_boots": 80.0}
const AMMO := {"feather_arrow": 4.0, "silver_arrow": 11.0, "stone_ball": 3.0}
const GEAR_PER_DAY := 5
const DEAL := 0.75   # Tagesangebot: ein Viertel billiger
const RESALE := 0.45


func _init() -> void:
	title = "Arms Dealer"
	model = "res://assets/models/worker_knight.glb"
	color = Color(1.0, 0.65, 0.5)
	BASE = {}
	for id in GEAR:
		BASE[id] = roundf(GEAR[id] * RESALE)


## Heutiges Angebot (Ware -> Preis): aus Welt und Tag gewürfelt, also bei allen Spielern gleich.
func wares() -> Dictionary:
	var w := get_parent()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([w.world_seed, w.day_count, "arms"])
	var pool := GEAR.keys()
	var out := {}
	for i in GEAR_PER_DAY:
		var id: String = pool.pop_at(rng.randi() % pool.size())
		out[id] = roundf(GEAR[id] * DEAL) if i == 0 else GEAR[id]
	out["arrow"] = 2.0
	var ammo: String = AMMO.keys()[rng.randi() % AMMO.size()]
	out[ammo] = AMMO[ammo]
	return out


func buy(id: String, n: int) -> bool:
	var cost := ceili(wares().get(id, 0.0) * n)
	if cost <= 0 or Game.money < cost or not Game.has_room(id):
		return false
	Game.add_money(-cost)
	Game.add_item(id, n)
	Sfx.ui("coin", -4.0)
	return true


func get_prompt() -> String:
	return "[E] Buy weapons and armor"
