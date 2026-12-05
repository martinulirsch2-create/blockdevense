extends RefCounted
## Spitzpfähle: gemeinsame Logik für die baubaren Spitzpfähle und die vor den Burgen.
## Wer hineinläuft, bekommt einen kräftigen Stich und wird stark gebremst. Jeder Treffer
## bricht Pfähle ab (sichtbar in Stufen), nach einigen Opfern zerfallen sie ganz.

const FxLib := preload("res://scripts/fx.gd")
const USES := 6           # so viele Gegner halten baubare Spitzpfähle aus
const HIT := 18.0         # Stich beim Hineinlaufen
const BLEED := 4.0        # Schaden pro Sekunde, solange man drinsteht
const WOOD := Color(0.5, 0.35, 0.18)


static func _stakes(root: Node) -> Array:
	return root.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.mesh is CylinderMesh)


## Pfähle passend zum Zustand (1 = heil, 0 = kaputt) abknicken oder wieder aufstellen.
static func update_phase(root: Node3D, frac: float) -> void:
	var st := _stakes(root)
	var keep := ceili(clampf(frac, 0.0, 1.0) * st.size() - 0.001)
	for i in st.size():
		var m: MeshInstance3D = st[i]
		if not m.has_meta("orig"):
			m.set_meta("orig", m.transform)
		var broken := i >= keep
		if broken and not m.has_meta("broken"):
			m.set_meta("broken", true)
			var t: Transform3D = m.get_meta("orig")
			m.transform = t
			m.rotation.x = 1.35 if i % 2 == 0 else -1.35   # umgeknickt
			m.rotation.y = 0.4 * (i % 3 - 1)
			m.position.y = 0.1
			m.scale = Vector3(1, 0.6, 1)
			if root.is_inside_tree():
				FxLib.burst(root.get_parent(), m.global_position + Vector3.UP * 0.2, WOOD, 10, 2.8, 0.06)
		elif not broken and m.has_meta("broken"):
			m.remove_meta("broken")
			m.transform = m.get_meta("orig")


## Stich beim Hineinlaufen: Schaden, Bremse, Splitter und Blut.
static func strike(trap: Node3D, victim: Node3D) -> void:
	if victim.has_method("take_damage"):
		if victim.is_in_group("player"):
			victim.take_damage(HIT * 0.6, trap.global_position)
		elif victim.is_in_group("enemies"):
			victim.take_damage(HIT, true)
		else:
			victim.take_damage(HIT * 0.6)
	if "slowed" in victim:
		victim.slowed = 1.6
	if "tar_slow" in victim:
		victim.tar_slow = 1.2
	FxLib.burst(trap.get_parent(), trap.global_position + Vector3.UP * 0.5, WOOD, 8, 2.5, 0.05)
	Sfx.play("hit", trap.global_position + Vector3.UP * 0.5, -6.0, 0.15, 0.1)


## Ganz zerbrochen: großer Splitterregen.
static func shatter(trap: Node3D) -> void:
	FxLib.burst(trap.get_parent(), trap.global_position + Vector3.UP * 0.4, WOOD, 30, 4.0, 0.08)
	Sfx.play("break", trap.global_position + Vector3.UP * 0.5, -2.0)
