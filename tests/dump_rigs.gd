extends Node
## Listet Knochen und Animationen der Figuren-Modelle (Werkzeug für Animationsarbeit).
func _ready() -> void:
	for m in ["orc", "orc_archer", "dwarf", "cultist", "skeleton", "troll", "wolf", "spider", "wraith", "orc_chief", "dark_knight", "rat", "sheep", "chicken", "deer", "rabbit", "boy", "worker_lumber", "worker_warrior", "player"]:
		var p := "res://assets/models/%s.glb" % m
		if not ResourceLoader.exists(p):
			print("== ", m, " FEHLT"); continue
		var n: Node = load(p).instantiate()
		var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0] if n.find_children("*", "Skeleton3D", true, false).size() else null
		var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0] if n.find_children("*", "AnimationPlayer", true, false).size() else null
		var bones := []
		if sk:
			for i in sk.get_bone_count():
				bones.append(sk.get_bone_name(i))
		var aabb := AABB()
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			aabb = aabb.merge(mi.get_aabb())
		print("== ", m, " anims=", ap.get_animation_list() if ap else [], " aabb=", aabb)
		print("   bones=", bones)
		n.free()
	get_tree().quit()
