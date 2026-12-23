extends RefCounted
## Talent tree (key K): start in the middle, ten areas around it, each with its workstation as a big node.
## Branches lead outward from each workstation: three small points (small percentages), then a big node at the end
## with a special, mixed bonus (sometimes with a small drawback). A ring links neighbouring workstations.
## Value = fraction (0.04 = 4 %), except "flat" (fixed number) and "flag" (unlocks something).
## Crafting (top) and Magic (bottom) sit exactly on the vertical axis.

## Effects: name (for "+4 % name"), kind, symbol (item icon or @glyph drawn by the tree)
const STATS := {
	"explore": ["discovery radius", "pct", "torch"],
	"hp_max": ["max health", "pct", "@heart"], "stam_max": ["max stamina", "pct", "@bolt"],
	"craft_free": ["chance to craft for free", "pct", "plank"], "hp_regen": ["natural health regeneration", "pct", "@heart"],
	"rod_bp": ["blueprint Fine Fishing Rod (bites faster, lasts longer)", "flag", "fishing_rod"],
	"ghost_hit": ["arrows hit ghosts (30 % damage)", "flag", "silver_arrow"],
	"xbow_bp": ["blueprint Crossbow (loads slowly, hits hard and flies straight; uses arrows)", "flag", "crossbow"],
	"staff1_bp": ["blueprint Hazel Staff (grade 1)", "flag", "wand_arcane"],
	"staff2_bp": ["blueprint Copper Staff (grade 2, needed for the Fireball)", "flag", "wand_fire"],
	"staff3_bp": ["blueprint Opal Staff (grade 3, needed for Lightning Shot and Frost Shard)", "flag", "wand_frost"],
	"dodge": ["chance to dodge projectiles", "pct", "fur_boots"],
	"mine_speed": ["mining speed", "pct", "pickaxe"], "mine_yield": ["mining yield", "pct", "iron_ore"],
	"craft_dur": ["less tool wear", "pct", "nail"],
	"wood_yield": ["wood yield", "pct", "wood"], "wood_speed": ["chopping speed", "pct", "axe"], "dig_speed": ["digging speed", "pct", "dirt_block"],
	"farm_double": ["chance for a double harvest", "pct", "wheat"], "grow_speed": ["growth of your plants", "pct", "seed_wheat"],
	"cook_extra": ["chance for an extra portion when cooking", "pct", "bread"], "food_eff": ["saturation from food", "pct", "baked_potato"], "food_hp": ["healing from food", "pct", "cooked_meat"],
	"bow_stam": ["less stamina when drawing a bow", "pct", "feather_arrow"], "bow_acc": ["bow accuracy and draw speed", "pct", "arrow"], "headshot": ["headshot damage", "pct", "silver_arrow"],
	"carry": ["carry capacity", "pct", "wood"],
	"stam_regen": ["stamina regeneration", "pct", "@bolt"], "dash": ["Dash (key V)", "flag", "fur_boots"], "dash_cd": ["faster dash cooldown", "pct", "fur_boots"],
	"move_speed": ["movement speed", "pct", "copper_boots"], "sprint_cost": ["less stamina when sprinting", "pct", "fur_legs"],
	"fish_speed": ["fish bite faster", "pct", "fish"], "fish_better": ["chance for a second fish", "pct", "fish"],
	"fish_dur": ["less fishing rod wear", "pct", "stick"], "fish_treasure": ["chance for a treasure (ring, gold)", "pct", "silver_bar"],
	"atk_speed": ["attack speed", "pct", "sword"], "lifesteal": ["melee life steal", "pct", "@heart"], "melee_dmg": ["melee damage", "pct", "iron_sword"],
	"research_save": ["cheaper research at the research table", "pct", "research_table"],
	"xp_all": ["experience", "pct", "@star"], "xp_kill": ["experience from kills", "pct", "silver_sword"], "xp_craft": ["experience from crafting", "pct", "workbench"],
	"proj_prot": ["protection from projectiles", "pct", "copper_helmet"], "magic_prot": ["protection from magic", "pct", "fur_helmet"], "armor_flat": ["armor", "flat", "copper_armor"],
	"charge_save": ["chance a spell uses no staff charge", "pct", "@drop"], "altar_cap": ["sacrificial altar capacity", "pct", "@drop"],
	"altar_charge": ["sacrificial altar charging", "pct", "altar"], "elem_prot": ["protection from fire and poison", "pct", "fur_vest"], "elem_dmg": ["elemental damage (fire, poison, lightning, frost)", "pct", "fire_arrow"],
	"prim_dmg": ["damage: Primitive Shot", "pct", "wand_arcane"], "prim_range": ["range: Primitive Shot", "pct", "wand_arcane"],
	"spell_seek": ["spell Seeking Shot", "flag", "wand_arcane"], "seek_range": ["seeking range: Seeking Shot", "pct", "wand_arcane"],
	"spell_poison": ["spell Poison Bomb", "flag", "mushroom"], "poison_range": ["larger poison cloud", "pct", "mushroom"], "poison_dur": ["poison lasts longer", "pct", "mushroom"],
	"spell_fire": ["spell Fireball (needs Copper Staff)", "flag", "wand_fire"], "fire_radius": ["larger explosion", "pct", "wand_fire"],
	"spell_lightning": ["spell Lightning Shot (needs Opal Staff)", "flag", "wand_frost"], "chain_chance": ["chance for chain lightning", "pct", "wand_frost"],
	"spell_frost": ["spell Frost Shard (needs Opal Staff)", "flag", "wand_frost"], "frost_dur": ["frost lasts longer", "pct", "wand_frost"],
}

## Staff nodes: effect -> [blueprint, gold, element amount]; each step costs three times the one before.
const STAFFS := {"staff1_bp": ["wand_arcane", 60, 30], "staff2_bp": ["wand_fire", 180, 90], "staff3_bp": ["wand_frost", 540, 270]}

## Areas. Crafting first (top), Magic in the middle of the list (bottom). Right side: the ones between, left side: the rest.
## station: symbol, lv: from level, magic: costs gold and an element.
## buff: what the workstation node gives (no buildings here); unlock: the node unlocks its building (only the Altar).
## Branches: [effect, small value, big value, name of the big node] or, for magic, an explicit node list.
const CLUSTERS := [
	{"id": "craft", "name": "Crafting", "station": "workbench", "lv": 1, "buff": ["craft_dur", 0.05], "branches": [
		["craft_free", 0.03, 0.08, "Master Hand"], ["mine_speed", 0.05, 0.12, "Miner's Swing"], ["mine_yield", 0.04, 0.12, "Rich Vein"],
		["craft_dur", 0.05, 0.12, "Tool Care"], ["wood_yield", 0.04, 0.12, "Timber Wealth"], ["wood_speed", 0.05, 0.12, "Lumberjack's Swing"],
		["dig_speed", 0.05, 0.12, "Mole"]]},
	{"id": "farm", "name": "Farming", "station": "wheat", "lv": 3, "buff": ["grow_speed", 0.05], "branches": [
		["farm_double", 0.04, 0.1, "Bountiful Harvest"], ["grow_speed", 0.05, 0.12, "Green Thumb"]]},
	{"id": "cook", "name": "Cooking", "station": "oven", "lv": 4, "buff": ["cook_extra", 0.04], "branches": [
		["cook_extra", 0.04, 0.1, "Second Helping"], ["food_eff", 0.05, 0.12, "Hearty Meals"], ["food_hp", 0.06, 0.15, "Healing Kitchen"]]},
	{"id": "fish", "name": "Fishing", "station": "well", "icon": "fish", "lv": 4, "buff": ["fish_speed", 0.05], "branches": [
		["fish_speed", 0.05, 0.12, "Patience"], ["fish_better", 0.04, 0.1, "Shoal"], ["fish_dur", 0.06, 0.15, "Fine Line"],
		["fish_treasure", 0.01, 0.03, "Treasure Hunter"]]},
	{"id": "bow", "name": "Archery", "station": "arrow_workshop", "icon": "bow", "lv": 5, "buff": ["bow_acc", 0.04], "branches": [
		["bow_stam", 0.05, 0.12, "Calm Breath"], ["bow_acc", 0.05, 0.12, "Eagle Eye"], ["headshot", 0.06, 0.15, "Headhunter"]]},
	{"id": "magic", "name": "Magic", "station": "altar", "lv": -1, "magic": true, "unlock": true, "branches": [
		[["prim_dmg", 0.06], ["prim_range", 0.1], ["prim_dmg", 0.06], ["prim_dmg", 0.15, "Brute Force"]],
		[["spell_seek", 1.0, "Seeking Shot", "air"], ["seek_range", 0.12], ["seek_range", 0.12], ["seek_range", 0.3, "Hunter's Gaze"]],
		[["spell_poison", 1.0, "Poison Bomb", "water"], ["poison_range", 0.12], ["poison_dur", 0.15], ["poison_range", 0.12], ["poison_dur", 0.4, "Creeping Poison"]],
		[["spell_fire", 1.0, "Fireball", "fire"], ["fire_radius", 0.1], ["fire_radius", 0.1], ["fire_radius", 0.3, "Inferno"]],
		[["spell_lightning", 1.0, "Lightning Shot", "air"], ["chain_chance", 0.08], ["chain_chance", 0.08], ["chain_chance", 0.2, "Chain Lightning"]],
		[["spell_frost", 1.0, "Frost Shard", "earth"], ["frost_dur", 0.15], ["frost_dur", 0.15], ["frost_dur", 0.4, "Eternal Ice"]],
		[["charge_save", 0.04], ["charge_save", 0.04], ["charge_save", 0.04], ["charge_save", 0.12, "Thrifty Caster"]],
		[["altar_cap", 0.1], ["altar_cap", 0.1], ["altar_cap", 0.1], ["altar_cap", 0.3, "Deep Altar"]],
		[["altar_charge", 0.1], ["altar_charge", 0.1], ["altar_charge", 0.1], ["altar_charge", 0.3, "Altar Blessing"]],
		[["elem_prot", 0.05], ["elem_prot", 0.05], ["elem_prot", 0.05], ["elem_prot", 0.12, "Elemental Shield"]],
		[["elem_dmg", 0.05], ["elem_dmg", 0.05], ["elem_dmg", 0.05], ["elem_dmg", 0.12, "Elemental Might"]],
		[["staff1_bp", 1.0, "Hazel Staff", "earth"], ["staff2_bp", 1.0, "Copper Staff", "fire"], ["staff3_bp", 1.0, "Opal Staff", "water"]]]},   # last = far left
	{"id": "melee", "name": "Melee", "station": "anvil", "icon": "sword", "lv": 6, "buff": ["melee_dmg", 0.04], "branches": [
		["atk_speed", 0.04, 0.1, "Blade Whirl"],
		[["hp_max", 0.03], ["hp_regen", 0.1], ["hp_max", 0.03], ["hp_regen", 0.25, "Vigor"]],
		["melee_dmg", 0.05, 0.12, "Heavy Blow"]]},
	{"id": "armor", "name": "Armor", "station": "forge", "lv": 6, "buff": ["armor_flat", 1.0], "branches": [
		["proj_prot", 0.04, 0.1, "Shield Wall"], ["magic_prot", 0.04, 0.1, "Warding Circle"], ["armor_flat", 1.0, 2.0, "Iron Skin"]]},
	{"id": "move", "name": "Movement", "station": "", "icon": "fur_boots", "lv": 2, "buff": ["move_speed", 0.02], "branches": [
		["stam_regen", 0.05, 0.12, "Second Wind"], ["dash_cd", 0.08, 0.0, ""], ["move_speed", 0.02, 0.06, "Light Foot"],
		["stam_max", 0.04, 0.1, "Enduring"], ["sprint_cost", 0.05, 0.12, "Long-Distance Runner"]]},
	{"id": "xp", "name": "Knowledge", "station": "research_table", "lv": 5, "buff": ["research_save", 0.1], "branches": [
		["xp_all", 0.02, 0.05, "Thirst for Knowledge"], ["xp_craft", 0.03, 0.1, "Workshop Scholar"], ["research_save", 0.04, 0.12, "Scholar's Table"]]},
]
## Werkstättenbaum am Forschungstisch: Mitte, je Werkstatt ein Gebäudeknoten im Kreis, die Verbesserungen als Äste nach außen.
## Knoten-Kennung = Forschungs-Kennung; "desc" steht im Hinweis.
static func build_research(clusters: Array, research: Dictionary) -> Dictionary:
	var nodes := {}
	nodes["start"] = {"pos": Vector2.ZERO, "kind": "start", "stat": "", "val": 0.0, "name": "Research Table", "cluster": "", "links": []}
	for ci in clusters.size():
		var c: Dictionary = clusters[ci]
		var a := -PI / 2.0 + TAU * ci / clusters.size()
		var hub: String = c.hub
		nodes[hub] = {"pos": Vector2.from_angle(a) * 250.0 + Vector2(0, 40), "kind": "hub", "stat": "", "val": 0.0, "name": research[hub].name,
			"cluster": "", "links": [], "icon": c.icon, "station": "", "desc": research[hub].desc}
		_link(nodes, "start", hub)
		var nb: int = c.branches.size()
		for bi in nb:
			var prev := hub
			var br: Array = c.branches[bi]
			for j in br.size():
				var id: String = br[j]
				var r := 250.0 + STEP * 1.15 * (j + 1)
				var last := j == br.size() - 1
				nodes[id] = {"pos": Vector2.from_angle(a + (bi - (nb - 1) * 0.5) * 0.36 * 250.0 / r) * r + Vector2(0, 40), "kind": "big" if last else "small",
					"stat": "", "val": 0.0, "name": research[id].name, "cluster": "", "links": [], "icon": _research_icon(id, research[id]),
					"desc": research[id].desc}
				_link(nodes, prev, id)
				prev = id
	return nodes


static func _research_icon(id: String, r: Dictionary) -> String:
	var bps: Array = r.get("blueprint", [])
	var fix := {"saw_fast1": "plank", "saw_fast2": "plank", "mason_fast1": "stone_brick", "mason_fast2": "stone_brick", "fletch_fast1": "arrow",
		"fletch_fast2": "arrow", "smelt_fast1": "iron", "smelt_fast2": "iron", "iron_armor": "iron_helmet", "fire_arrows": "brazier", "fortification": "stone_block", "copper": "foundry"}
	if fix.has(id):
		return fix[id]
	if not bps.is_empty():
		return bps[0]
	return {"tools": "pickaxe", "whetstone": "sword", "warcraft": "iron_sword", "hardened_wood": "palisade", "sharp_bolts": "ballista",
		"masonry": "stone_wall", "medicine": "cooked_meat", "scouting": "torch"}.get(id, "@star")


## Curly side branches: "<cluster>_<branch>" -> [after which node of the branch, nodes]
const SIDE := {
	"xp_0": [1, [["xp_kill", 0.03], ["xp_kill", 0.03], ["xp_kill", 0.03], ["xp_kill", 0.1, "War Glory"]]],
	"fish_0": [1, [["fish_speed", 0.03], ["fish_dur", 0.04], ["rod_bp", 1.0, "Fine Fishing Rod"]]],
	"bow_1": [2, [["bow_acc", 0.03], ["headshot", 0.04], ["xbow_bp", 1.0, "Crossbow"]]],
	"bow_2": [1, [["headshot", 0.04], ["headshot", 0.04], ["ghost_hit", 1.0, "Spirit Arrows"]]],
	"move_0": [1, [["carry", 0.1], ["carry", 0.1], ["carry", 0.3, "Pack Mule"]]],
}
const MAGIC_INDEX := 5   # position of Magic in CLUSTERS (bottom); 1..4 right side, 6..9 left side

## Special end nodes: extra effects on top of the branch effect (sometimes a drawback).
const EXTRA := {
	"craft_free": [["xp_craft", 0.03]], "mine_speed": [["stam_max", 0.03]], "mine_yield": [["mine_speed", -0.04]],
	"craft_dur": [["craft_free", 0.02]], "wood_yield": [["wood_speed", -0.04]], "wood_speed": [["stam_regen", 0.04]],
	"dig_speed": [["grow_speed", 0.04]], "farm_double": [["food_eff", 0.04]], "grow_speed": [["farm_double", 0.02]],
	"cook_extra": [["food_hp", 0.05]], "food_eff": [["hp_max", 0.04], ["move_speed", -0.02]], "food_hp": [["stam_regen", 0.05]],
	"fish_speed": [["fish_better", 0.03]], "fish_better": [["food_eff", 0.04]], "fish_dur": [["craft_dur", 0.03]],
	"fish_treasure": [["fish_speed", -0.05]], "bow_stam": [["sprint_cost", 0.04]], "bow_acc": [["headshot", 0.05]],
	"headshot": [["bow_acc", -0.04]], "atk_speed": [["melee_dmg", -0.04]], "lifesteal": [["hp_max", -0.04], ["melee_dmg", 0.04]],
	"melee_dmg": [["atk_speed", -0.04]], "proj_prot": [["move_speed", -0.02], ["hp_max", 0.03]], "magic_prot": [["elem_prot", 0.04]],
	"armor_flat": [["move_speed", -0.03]], "stam_regen": [["stam_max", 0.04]], "dash_cd": [["move_speed", 0.02]],
	"move_speed": [["stam_max", -0.03], ["sprint_cost", 0.05]], "stam_max": [["hp_max", 0.03]], "sprint_cost": [["stam_regen", 0.03]],
	"xp_all": [["explore", 0.06]], "xp_kill": [["melee_dmg", 0.03]], "xp_craft": [["craft_free", 0.02]], "hp_regen": [["hp_max", 0.03]],
	"prim_dmg": [["prim_range", -0.1]], "seek_range": [["mana_max", 0.04]], "poison_dur": [["elem_dmg", 0.03]],
	"fire_radius": [["elem_prot", -0.05], ["elem_dmg", 0.04]], "chain_chance": [["move_speed", 0.02]], "frost_dur": [["magic_prot", 0.04]],
	"charge_save": [["elem_dmg", 0.03]], "altar_cap": [["altar_charge", 0.1]], "altar_charge": [["altar_cap", 0.1]],
	"elem_prot": [["proj_prot", 0.03]], "dodge": [["move_speed", 0.02]], "elem_dmg": [["magic_prot", -0.05], ["hp_max", 0.02]],
}
const MAGIC_ELEM := {"prim_dmg": "air", "prim_range": "air", "seek_range": "air", "poison_range": "water", "poison_dur": "water",
	"fire_radius": "fire", "chain_chance": "air", "frost_dur": "earth", "charge_save": "water", "altar_cap": "water",
	"altar_charge": "earth", "elem_prot": "earth", "elem_dmg": "fire"}

## Where the branches of a cluster sit (in branch widths) and how wide the cluster is; default: evenly spaced, one and a half free on each side.
## Room for side branches (bow_1, xp_0); melee: Vigor next to Armor, because Bloodthirst links to it.
const SLOTS := {"bow": [[1.5, 2.5, 5.0], 7.0], "xp": [[3.2, 4.4, 5.6], 7.0], "melee": [[1.5, 3.5, 2.5], 5.0]}
const HUB_R := 440.0     # distance of the workstations from the middle
const STEP := 76.0       # distance between nodes along a branch
const FAN := 0.05        # branches spread further apart towards the end (curved fan)


static func _width(c: Dictionary) -> float:
	return SLOTS[c.id][1] if SLOTS.has(c.id) else c.branches.size() + 2.0


## Builds all nodes: id -> {pos, kind ("start", "hub", "small", "big", "travel"), stat, val, extra, name, cluster, links, elem}
static func build() -> Dictionary:
	var nodes := {}
	nodes["start"] = {"pos": Vector2.ZERO, "kind": "start", "stat": "", "val": 0.0, "name": "Origin", "cluster": "", "links": []}
	# angles: Crafting at -90° (top), Magic at +90° (bottom); each side shares its 180° by branch count
	var angles := []
	angles.resize(CLUSTERS.size())
	for side in 2:
		var ids: Array = range(0, MAGIC_INDEX + 1) if side == 0 else range(MAGIC_INDEX, CLUSTERS.size()) + [0]
		var units := 0.0
		for k in ids.size():
			var w := _width(CLUSTERS[ids[k]])
			units += w * (0.5 if k == 0 or k == ids.size() - 1 else 1.0)
		var deg := -90.0 if side == 0 else 90.0
		for k in ids.size():
			var w := _width(CLUSTERS[ids[k]])
			if k > 0:
				deg += (_width(CLUSTERS[ids[k - 1]]) + w) * 0.5 * 180.0 / units
			if k < ids.size() - 1 or side == 0:
				angles[ids[k]] = [deg, 180.0 / units]
	var hubs := []
	for ci in CLUSTERS.size():
		var c: Dictionary = CLUSTERS[ci]
		var a := deg_to_rad(angles[ci][0])
		var unit := deg_to_rad(angles[ci][1])
		var dir := Vector2.from_angle(a)
		var hub_r := HUB_R * (1.3 if c.get("magic", false) else 1.0)   # Magic: many branches, more room
		var hub_id: String = c.id + "_hub"
		var buff: Array = c.get("buff", ["", 0.0])
		nodes[hub_id] = {"pos": dir * hub_r, "kind": "hub", "stat": buff[0], "val": buff[1], "name": c.name, "cluster": c.id,
			"links": [], "station": c.station, "unlock": c.get("unlock", false), "icon": c.get("icon", c.station), "lv": c.lv, "magic": c.get("magic", false)}
		hubs.append(hub_id)
		# path from the middle: one small node (health or stamina)
		var tid: String = c.id + "_t"
		nodes[tid] = {"pos": dir * hub_r * 0.45, "kind": "travel", "stat": "hp_max" if ci % 2 == 0 else "stam_max", "val": 0.02, "name": "", "cluster": c.id, "links": []}
		_link(nodes, "start", tid)
		_link(nodes, tid, hub_id)
		var nb: int = c.branches.size()
		for bi in nb:
			var br: Array = c.branches[bi]
			var slot: float = SLOTS[c.id][0][bi] if SLOTS.has(c.id) else bi + 1.5
			var off := (slot - _width(c) * 0.5) * unit * 0.9
			var list := []
			if br[0] is Array:
				list = br
			elif br[0] == "dash_cd":   # Movement: first the dash, then a faster cooldown
				list = [["dash", 1.0, "Dash"], ["dash_cd", 0.08], ["dash_cd", 0.08], ["dash_cd", 0.2, "Wind Runner"]]
			else:
				list = [[br[0], br[1]], [br[0], br[1]], [br[0], br[1]], [br[0], br[2], br[3]]]
			var prev := hub_id
			for j in list.size():
				var e: Array = list[j]
				var r := hub_r + STEP * (j + (2.5 if c.get("magic", false) else 1.15))   # Magic: wide fan, paths need room
				# fan: outer branches bend away from the middle the further out they go; small sway for curves
				var aa := a + off * (1.0 + FAN * j * j * 0.5) + sin(j * 1.7 + bi * 2.1) * 4.0 / r
				var nid := "%s_%d_%d" % [c.id, bi, j]
				var last := j == list.size() - 1
				var big: bool = e.size() > 2
				nodes[nid] = {"pos": Vector2.from_angle(aa) * r, "kind": "big" if big else "small", "stat": e[0], "val": float(e[1]),
					"extra": EXTRA.get(e[0], []) if last and big else [],
					"name": e[2] if big else "", "cluster": c.id, "links": [], "magic": c.get("magic", false),
					"elem": e[3] if e.size() > 3 else MAGIC_ELEM.get(e[0], "fire")}
				_link(nodes, prev, nid)
				prev = nid
				var sk := "%s_%d" % [c.id, bi]
				if SIDE.has(sk) and SIDE[sk][0] == j:
					_side(nodes, c, nid, (1.0 if bi - (nb - 1) * 0.5 >= 0.0 else -1.0) * (-1.0 if SIDE[sk].size() > 2 else 1.0), SIDE[sk][1])
	_evasion_and_leech(nodes)
	# ring between workstations: two small nodes each (health, stamina; a few discovery radius)
	for i in hubs.size():
		var h0: String = hubs[i]
		var h1: String = hubs[(i + 1) % hubs.size()]
		var p0: Vector2 = nodes[h0].pos
		var p1: Vector2 = nodes[h1].pos
		var a0 := p0.angle()
		var a1 := a0 + wrapf(p1.angle() - a0, -PI, PI)
		var prev := h0
		for k in 2:
			var f := (k + 1) / 3.0
			var rr := lerpf(p0.length(), p1.length(), f) * 0.86
			var rid := "ring_%d_%d" % [i, k]
			var st := "explore" if i % 3 == 0 and k == 0 else ("hp_max" if k == 0 else "stam_max")
			nodes[rid] = {"pos": Vector2.from_angle(lerpf(a0, a1, f)) * rr, "kind": "travel", "stat": st, "val": 0.04 if st == "explore" else 0.02,
				"name": "", "cluster": "", "links": [], "ring": true}
			_link(nodes, prev, rid)
			prev = rid
		_link(nodes, prev, h1)
	return nodes


## Curly side branch: starts clearly beside the attach node, then bends outward step by step (a curl).
static func _side(nodes: Dictionary, c: Dictionary, from: String, rel: float, list: Array) -> void:
	var p: Vector2 = nodes[from].pos
	var radial := p.normalized()
	var sgn := 1.0 if rel >= 0.0 else -1.0
	var dir := Vector2(-radial.y, radial.x) * sgn
	var turn := 0.42 * (1.0 if dir.cross(radial) > 0.0 else -1.0)   # dreht zur Außenseite
	var pos := p
	var prev := from
	for k in list.size():
		var e: Array = list[k]
		pos += dir * 54.0
		dir = dir.rotated(turn)
		var nid := "%s_s%d" % [from, k]
		var big: bool = e.size() > 2
		nodes[nid] = {"pos": pos, "kind": "big" if big else "small", "stat": e[0], "val": float(e[1]),
			"extra": EXTRA.get(e[0], []) if big and k == list.size() - 1 else [], "name": e[2] if big else "", "cluster": c.id,
			"links": [], "magic": c.get("magic", false), "elem": "fire", "side": true}
		_link(nodes, prev, nid)
		prev = nid


## Ausweich- und Lebensraub-Äste zwischen Rüstung und Nahkampf, genau nach der Skizze des Spielers.
## Punkte in Skizzen-Pixeln; Bezug: erster Knoten des Rüstungsasts zum Nahkampf hin (ATT) und dessen Astrichtung.
const SKETCH_ATT := Vector2(635, 140)
const SKETCH_U := Vector2(-145, 35)   # Astrichtung in der Skizze (= ein Knotenabstand)
## [id, Skizzenpunkt, Wert, Name(big) oder "", Cluster, Stat, Verbindungen]
const SKETCH := [
	["evade_a", Vector2(605, 215), 0.02, "", "armor", "dodge", ["@att"]],
	["evade_b", Vector2(525, 260), 0.02, "", "armor", "dodge", ["evade_a"]],
	["evade_c", Vector2(440, 275), 0.06, "Evasion", "armor", "dodge", ["evade_b"]],
	["evade_d", Vector2(605, 300), 0.02, "", "armor", "dodge", ["evade_a"]],
	["leech_0", Vector2(665, 370), 0.01, "", "melee", "lifesteal", ["@vigor", "evade_d"]],
	["leech_1", Vector2(575, 370), 0.01, "", "melee", "lifesteal", ["leech_0"]],
	["leech_2", Vector2(505, 335), 0.01, "", "melee", "lifesteal", ["leech_1", "evade_d"]],
	["leech_3", Vector2(515, 440), 0.04, "Bloodthirst", "melee", "lifesteal", ["leech_2"]],
]


static func _evasion_and_leech(nodes: Dictionary) -> void:
	if not nodes.has("melee_hub") or not nodes.has("armor_hub"):
		return
	var mh: Vector2 = nodes.melee_hub.pos
	var att := ""   # Rüstungsast, dessen erster Knoten dem Nahkampf am nächsten liegt
	for bi in 3:
		var id := "armor_%d_0" % bi
		if nodes.has(id) and (att == "" or nodes[id].pos.distance_to(mh) < nodes[att].pos.distance_to(mh)):
			att = id
	var nxt := att.left(-1) + "1"
	var p: Vector2 = nodes[att].pos
	var step: float = p.distance_to(nodes[nxt].pos)
	var u: Vector2 = (nodes[nxt].pos - p).normalized()
	var v := Vector2(-u.y, u.x)
	if v.dot(mh - p) < 0.0:
		v = -v
	var su := SKETCH_U.normalized()
	var sv := Vector2(-su.y, su.x)
	if sv.dot(Vector2(925, 330) - SKETCH_ATT) < 0.0:   # Nahkampf-Mitte in der Skizze
		sv = -sv
	var sl := SKETCH_U.length()
	for e in SKETCH:
		var d: Vector2 = (e[1] - SKETCH_ATT) / sl
		var big: bool = e[3] != ""
		nodes[e[0]] = {"pos": p + (u * d.dot(su) + v * d.dot(sv)) * step, "kind": "big" if big else "small", "stat": e[5], "val": e[2],
			"extra": EXTRA.get(e[5], []) if big else [], "name": e[3], "cluster": e[4], "links": [], "magic": false, "elem": "fire", "side": true}
	for e in SKETCH:
		for l in e[6]:
			var to: String = l
			if l == "@att":
				to = att
			elif l == "@vigor":   # nächster Knoten des Vigor-Asts (Nahkampf, Ast 1)
				to = ""
				for j in 4:
					var vid := "melee_1_%d" % j
					if nodes.has(vid) and (to == "" or nodes[vid].pos.distance_to(nodes[e[0]].pos) < nodes[to].pos.distance_to(nodes[e[0]].pos)):
						to = vid
			if to != "":
				_link(nodes, e[0], to)


static func _link(nodes: Dictionary, a: String, b: String) -> void:
	nodes[a].links.append(b)
	nodes[b].links.append(a)


## Text of one effect: "+4 % wood yield", "-4 % mining speed", "+1 armor", "unlocks: spell Poison Bomb".
static func effect_text(stat: String, val: float) -> String:
	if stat == "" or not STATS.has(stat):
		return ""
	var s: Array = STATS[stat]
	match s[1]:
		"flag":
			return "unlocks: " + s[0]
		"flat":
			return "%+d %s" % [roundi(val), s[0]]
	return "%s%s %% %s" % ["+" if val >= 0.0 else "−", str(snappedf(absf(val) * 100.0, 0.1)).trim_suffix(".0"), s[0]]


## All effect lines of a node (main effect plus the extras of special end nodes).
static func node_text(n: Dictionary) -> String:
	var lines := [effect_text(n.stat, n.val)]
	for x in n.get("extra", []):
		lines.append(effect_text(x[0], x[1]))
	return "\n".join(lines)


static func icon_of(n: Dictionary) -> String:
	if n.kind == "hub" or n.has("desc"):
		return n.icon
	return STATS[n.stat][2] if STATS.has(n.stat) else ""
