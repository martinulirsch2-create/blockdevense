extends RefCounted
## Hilfsfunktionen für die Animationen der Figuren-Modelle (aus Blender).

const LOOPING := ["idle", "walk", "run", "graze", "hop"]


static func setup(model: Node) -> AnimationPlayer:
	var ap := _find(model)
	if ap == null:
		return null
	for n in ap.get_animation_list():
		var a := ap.get_animation(n)
		a.loop_mode = Animation.LOOP_LINEAR if n in LOOPING else Animation.LOOP_NONE
	if ap.has_animation("idle"):
		ap.play("idle")
		ap.seek(randf() * ap.current_animation_length)
	return ap


static func _find(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find(c)
		if r:
			return r
	return null


## Spielt eine Schleifen-Animation, ohne eine laufende Angriffsanimation abzuwürgen.
static func loop(ap: AnimationPlayer, anim: String, speed := 1.0) -> void:
	if ap == null or not ap.has_animation(anim):
		return
	if ap.current_animation == "attack" and ap.is_playing():
		return
	if ap.current_animation != anim:
		ap.play(anim, 0.2)
	ap.speed_scale = speed


static func once(ap: AnimationPlayer, anim: String) -> void:
	if ap and ap.has_animation(anim):
		ap.play(anim, 0.1)
		ap.speed_scale = 1.0
