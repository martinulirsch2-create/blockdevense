extends RefCounted
## Spitzpfähle: gemeinsame Logik für die baubaren Spitzpfähle und die vor den Burgen.
## Wer hineinläuft, bekommt einen kräftigen Stich und wird stark gebremst. Jeder Treffer
## bricht Pfähle ab (sichtbar in Stufen), nach einigen Opfern zerfallen sie ganz.

const FxLib := preload("res://scripts/fx.gd")
const USES := 3           # so viele Gegner halten baubare Spitzpfähle aus (nach 3 kaputt)
const HIT := 13.0         # Stich beim Hineinlaufen (etwas abgeschwächt)
const BLEED := 3.0        # Schaden pro Sekunde, solange man drinsteht
const WOOD := Color(0.5, 0.35, 0.18)


static func _stakes(root: Node) -> Array:
	return root.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.mesh is CylinderMesh)


## Pfähle passend zum Zustand (1 = heil, 0 = kaputt) abknicken oder wieder aufstellen.
## Ein einzelner Stock ("Stake") hat drei Stufen: heil · angeknackst und schiefer · abgebrochen
## (die Spitze liegt daneben). Jeder Stufenwechsel splittert sichtbar.
static func update_phase(root: Node3D, frac: float) -> void:
	var stake: Node3D = root.find_child("Stake", true, false)
	if stake:
		var stage := 2 if frac > 0.66 else (1 if frac > 0.33 else 0)
		if not stake.has_meta("orig"):
			stake.set_meta("orig", stake.transform)
		if stake.get_meta("stage", 2) == stage:
			return
		var worse: bool = stage < stake.get_meta("stage", 2)
		stake.set_meta("stage", stage)
		var t: Transform3D = stake.get_meta("orig")
		stake.transform = t
		if stage <= 1:
			stake.rotation.x -= 0.3   # vom Druck weiter umgebogen
			stake.rotation.z = 0.15
		var upper: Node3D = stake.find_child("Upper", true, false)
		var fallen: Node3D = root.find_child("Fallen", true, false)
		if upper:
			upper.visible = stage > 0
		if fallen:
			fallen.visible = stage == 0
		if worse and root.is_inside_tree():
			var tip := stake.global_position + stake.global_transform.basis.y * 0.6
			FxLib.burst(root.get_parent(), tip, WOOD, 14 if stage == 0 else 9, 3.0, 0.06)
			Sfx.play("chop", tip, -10.0, 0.2, 0.05)
		return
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
			victim.take_damage(HIT * 0.6)   # kein Rückstoß mehr, nur Stich und Bremsen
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
