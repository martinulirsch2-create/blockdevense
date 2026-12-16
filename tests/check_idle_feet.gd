extends Node
const AnimUtil := preload("res://scripts/anim_util.gd")
## Ruhepose: Füße bleiben stehen, Oberkörper schaukelt (Weg der Knochen über eine Idle-Schleife).
func _ready() -> void:
	for key in ["worker_lumber", "worker_mason", "player"]:
		var m: Node3D = load("res://assets/models/%s.glb" % key).instantiate()
		add_child(m)
		var ap: AnimationPlayer = AnimUtil.setup(m, "worker")
		var sk: Skeleton3D = m.find_child("*", true, false) as Skeleton3D
		if sk == null:
			sk = m.find_children("*", "Skeleton3D", true, false)[0]
		ap.play("idle")
		var len := ap.current_animation_length
		var track := {}
		for b in sk.get_bone_count():
			var n := sk.get_bone_name(b).to_lower()
			if "foot" in n or "head" in n:
				track[sk.get_bone_name(b)] = []
		for i in 12:
			ap.seek(len * i / 12.0, true)
			for bn in track:
				track[bn].append(sk.get_bone_global_pose(sk.find_bone(bn)).origin)
		var out := []
		for bn in track:
			var mx := 0.0
			for p in track[bn]:
				mx = maxf(mx, p.distance_to(track[bn][0]))
			out.append("%s %.3f" % [bn, mx])
		print("TEST ", key, " max move: ", ", ".join(PackedStringArray(out)))
		m.queue_free()
	print("TEST DONE")
	get_tree().quit()
