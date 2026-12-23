extends StaticBody3D
## Ort eines Ereignisses unterwegs (road_events.gd): verletzter Reisender, überfallener Wagen oder vergrabener Schatz.

const AnimUtil := preload("res://scripts/anim_util.gd")
var kind := ""
var id := 0
var done := false
var figure: Node3D
var anim: AnimationPlayer


func setup(k: String, i: int) -> void:
	kind = k
	id = i
	var size := Vector3(1.0, 1.2, 1.0)
	match kind:
		"wounded":
			figure = load("res://assets/models/worker_farmer.glb").instantiate()
			add_child(figure)
			anim = AnimUtil.setup(figure, "worker")
		"wagon":
			var w: Node3D = load("res://assets/models/caravan_rig.glb").instantiate()
			w.find_children("*", "Skeleton3D", true, false)[0].visible = false   # die Pferde sind durchgegangen
			w.position = Vector3(0, 0.05, -1.2)
			w.rotation.z = 0.09
			add_child(w)
			size = Vector3(2.4, 2.2, 4.6)
		"treasure":
			for s in [-1.0, 1.0]:   # zwei gekreuzte Äste auf frischer Erde
				var st: Node3D = load("res://assets/models/Stock.glb").instantiate()
				var bb := AABB()
				for mi in st.find_children("*", "MeshInstance3D", true, false):
					bb = mi.get_aabb()
				var h := Node3D.new()
				h.scale = Vector3.ONE * (1.1 / maxf(bb.size.x, maxf(bb.size.y, bb.size.z)))
				st.position = -bb.get_center()
				h.add_child(st)
				h.rotation.y = s * 0.8
				h.position.y = 0.09
				add_child(h)
			size = Vector3(1.2, 0.35, 1.2)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position.y = size.y / 2.0
	add_child(cs)


func _ready() -> void:
	if kind == "wounded":   # der Sturz, auf halbem Weg angehalten: kniet am Boden
		anim.play("dead", 0.0)
		anim.seek(anim.current_animation_length * 0.52, true)
		anim.pause()


func _foes_near() -> bool:
	return get_tree().get_nodes_in_group("enemies").any(func(e): return e.hp > 0 and e.global_position.distance_to(global_position) < 22.0)


func get_prompt() -> String:
	if done:
		return ""
	match kind:
		"wounded":
			if Game.count("heal_potion") > 0:
				return "[E] Help the wounded traveller (Healing Potion)"
			return "[E] Help the wounded traveller (Bread)" if Game.count("bread") > 0 else "Wounded traveller – needs a Healing Potion or Bread"
		"wagon":
			return "Drive the attackers away first" if _foes_near() else "[E] Search the wagon"
	return "[E] Dig up the treasure" if Game.count("shovel") > 0 else "Something is buried here – you need a shovel"


func interact(_p: Node) -> void:
	if done:
		return
	var road: Node = Net.world().road
	var got := {}
	match kind:
		"wounded":
			var gift := "heal_potion" if Game.count("heal_potion") > 0 else "bread"
			if Game.count(gift) <= 0:
				return
			Game.remove_items({gift: 1})
			got.gold = roundi(randf_range(15, 35) * Game.rule("gold"))
			Game.say("Traveller: Thank you, friend. Take this, and look at my map.")
		"wagon":
			if _foes_near():
				return
			got = {"gold": roundi(randf_range(30, 70) * Game.rule("gold")), "plank": randi_range(6, 12), "iron": randi_range(2, 6), "bread": randi_range(1, 3), "heal_potion": randi_range(0, 1)}
			Sfx.play("hit_wood", global_position + Vector3.UP, -4.0)
		"treasure":
			if Game.count("shovel") <= 0:
				return
			got = {"gold": roundi(randf_range(70, 150) * Game.rule("gold")), "silver_ore": randi_range(3, 7)}
			if randf() < 0.25:
				got[Game.RINGS.keys().pick_random()] = 1
			Sfx.play("mine", global_position, -4.0)
	for k in got.keys():
		if got[k] <= 0:
			got.erase(k)
	Net.world().drop_items(global_position + Vector3.UP * 1.0, got)
	road.solved(id, kind == "wounded" or kind == "wagon" and randf() < 0.4)


func finish() -> void:
	done = true
	match kind:
		"wounded":
			AnimUtil.loop(anim, "idle")
		"treasure":
			for c in get_children():
				if not c is CollisionShape3D:
					c.queue_free()
