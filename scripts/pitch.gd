extends Node3D
## Pech: Brand an einem Gegner, brennende Pechlache am Boden und die Pechquelle.
## Pitch.ignite(gegner, schaden_pro_s, sekunden) – Gegner brennt eine Weile
## Pitch.puddle(eltern, pos)                      – Pechlache, die brennt und bremst
## Pitch.make_pit(eltern, pos)                    – Pechquelle zum Schöpfen

const PitScript := preload("res://scripts/pitch_pit.gd")
const FireballLib := preload("res://scripts/fireball.gd")

var mode := ""          # "burn" oder "puddle"
var dps := 4.0
var left := 4.0
var tick := 0.0
var radius := 1.6


static func ignite(target: Node, damage_per_s: float, secs: float) -> void:
	if not (target is Node3D) or not target.has_method("take_damage"):
		return
	var b = target.get_node_or_null("Burning")
	if b:
		b.left = maxf(b.left, secs)
		b.dps = maxf(b.dps, damage_per_s)
		return
	b = Node3D.new()
	b.set_script(load("res://scripts/pitch.gd"))
	b.name = "Burning"
	b.mode = "burn"
	b.dps = damage_per_s
	b.left = secs
	target.add_child(b)
	var h: float = 1.0
	if target.get("kind") and target.STATS.has(target.kind):
		h = target.STATS[target.kind].height * 0.5
	b.position = Vector3(0, h, 0)
	var fl := FireballLib._particles(45, 0.7, 0.7, [Color(1, 0.85, 0.35, 1.0), Color(1, 0.45, 0.05, 0.9), Color(0.2, 0.05, 0.02, 0.0)], false)
	fl.gravity = Vector3(0, 3.5, 0)
	fl.emission_sphere_radius = h * 0.6
	b.add_child(fl)
	var l := OmniLight3D.new()
	l.light_color = Color(1, 0.5, 0.15)
	l.omni_range = 4.0
	l.light_energy = 1.6
	b.add_child(l)
	Sfx.play("ignite", target.global_position + Vector3.UP, -4.0)


static func puddle(parent: Node, pos: Vector3, secs := 9.0) -> Node3D:
	var p := Node3D.new()
	p.set_script(load("res://scripts/pitch.gd"))
	p.mode = "puddle"
	p.left = secs
	p.add_to_group("pitch_puddles")   # Gegner laufen drum herum
	p.dps = 10.0
	parent.add_child(p)
	p.global_position = pos + Vector3.UP * 0.03
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = p.radius
	cm.bottom_radius = p.radius
	cm.height = 0.04
	cm.radial_segments = 20
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.025, 0.02)
	m.roughness = 0.3
	m.metallic_specular = 0.25
	cm.material = m
	mi.mesh = cm
	p.add_child(mi)
	var fl := FireballLib._particles(60, 0.8, 0.6, [Color(1, 0.75, 0.25, 0.9), Color(1, 0.35, 0.05, 0.8), Color(0.15, 0.08, 0.05, 0.0)], false)
	fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fl.emission_box_extents = Vector3(p.radius * 0.8, 0.05, p.radius * 0.8)
	fl.gravity = Vector3(0, 2.5, 0)
	fl.initial_velocity_max = 0.4
	p.add_child(fl)
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.5, 0.15)
	light.omni_range = 5.0
	light.light_energy = 1.8
	light.position.y = 0.6
	p.add_child(light)
	Sfx.loop(p, "fire_loop", -4.0, 4.0)
	return p


static func make_pit(parent: Node, pos: Vector3, cells: Array, surface_y: float, spot := {}, rim: Array = []) -> StaticBody3D:
	var pit := StaticBody3D.new()
	pit.set_script(PitScript)
	pit.spot = spot
	parent.add_child(pit)
	pit.global_position = pos
	pit.build(cells, surface_y, rim)
	return pit


func _process(delta: float) -> void:
	left -= delta
	tick -= delta
	if mode == "burn":
		var t = get_parent()
		if left <= 0.0 or (t.get("hp") != null and t.hp <= 0):
			queue_free()
			return
		if tick <= 0.0:
			tick = 0.5
			t.take_damage(dps * 0.5 * (maxf(0.1, 1.0 - Game.ts("elem_prot")) if t.is_in_group("player") else 1.0))
	elif mode == "puddle":
		if left <= 0.0:
			queue_free()
			return
		if left < 1.0:
			scale = Vector3.ONE * maxf(left, 0.05)
		if tick <= 0.0:
			tick = 0.25
			for e in get_tree().get_nodes_in_group("enemies"):
				if e.hp <= 0:
					continue
				var d: Vector3 = e.global_position - global_position
				if Vector2(d.x, d.z).length() < radius + 0.3 and absf(d.y) < 1.5:
					e.slowed = 0.4
					e.take_damage(dps * 0.25)
					ignite(e, 4.0, 2.0)
