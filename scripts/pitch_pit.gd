extends StaticBody3D
## Pechquelle: schwarzer, blubbernder Tümpel weit draußen. Mit E schöpft man Pech.
## Nur wenige Ladungen, die langsam nachquellen.

const MAX := 6
const REFILL := 75.0   # Sekunden pro neue Ladung

var charges := MAX
var refill_t := 0.0
var bubbles: Array[MeshInstance3D] = []
var t := 0.0


func build() -> void:
	add_to_group("pitch_pits")
	var tar := StandardMaterial3D.new()
	tar.albedo_color = Color(0.03, 0.025, 0.02)
	tar.roughness = 0.3
	tar.metallic_specular = 0.25
	var pool := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.7
	cm.bottom_radius = 1.5
	cm.height = 0.25
	cm.radial_segments = 24
	cm.material = tar
	pool.mesh = cm
	pool.position.y = 0.02
	add_child(pool)
	# Rand aus dunklen, verschmierten Steinen
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.2, 0.18, 0.16)
	for i in 11:
		var a := TAU * i / 11.0 + randf_range(-0.15, 0.15)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := randf_range(0.3, 0.55)
		bm.size = Vector3(s, randf_range(0.2, 0.4), s)
		bm.material = stone
		mi.mesh = bm
		mi.position = Vector3(cos(a) * 1.9, 0.08, sin(a) * 1.9)
		mi.rotation.y = randf() * TAU
		add_child(mi)
	# Blasen, die aufsteigen und platzen
	for i in 5:
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.12
		sm.height = 0.24
		sm.material = tar
		b.mesh = sm
		add_child(b)
		bubbles.append(b)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.2, 0.3, 3.2)
	cs.shape = box
	cs.position.y = 0.15
	add_child(cs)
	Sfx.loop(self, "pitch_loop", -2.0, 3.0)


func _process(delta: float) -> void:
	t += delta
	for i in bubbles.size():
		var ph := fmod(t * (0.5 + i * 0.13) + i * 0.37, 1.0)
		var a := i * 2.4
		bubbles[i].position = Vector3(cos(a) * 0.9 * (i % 3) / 2.0, 0.12 + ph * 0.1, sin(a) * 0.9 * (i % 3) / 2.0)
		bubbles[i].scale = Vector3.ONE * (0.3 + ph) * (1.0 if ph < 0.9 else 0.2)
	if charges < MAX:
		refill_t += delta
		if refill_t >= REFILL:
			refill_t = 0.0
			charges += 1


func get_prompt() -> String:
	if charges <= 0:
		return "Pechquelle – leer, quillt langsam nach"
	return "[E] Pech schöpfen  (Pechquelle: %d/%d)" % [charges, MAX]


func interact(_p: Node) -> void:
	if charges <= 0:
		Game.notify("Die Pechquelle ist leer – komm später wieder.")
		return
	charges -= 1
	var n := 2 if randf() < 0.5 else 1
	Game.add_item("pitch", n)
	Sfx.play("pitch_pour", global_position, -4.0)
	Game.notify("+%d Pech" % n)
	var a := Game.unlock_blueprint("fire_arrows")
	var b := Game.unlock_blueprint("pitch_nose")
	if a or b:
		Game.announce("Pech gefunden!\nNeu: Brandpfeile und Pechnase")
