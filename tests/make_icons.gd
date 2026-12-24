extends Node
## Rendert die Werkzeug-/Waffenmodelle aus Blender (assets/models/items) als Symbole
## nach assets/icons/<id>.png (nicht headless starten). Danach einmal --import laufen lassen.

const SIZE := 128
## id -> [Modell, Material (wie in der Hand, scripts/tool_look.gd), Drehung]
const ICONS := {
	"hoe": ["hoe", ""],
	"shovel": ["shovel", ""],
	"hand_axe": ["hand_axe_stone", "", PI / 2],
	"wood_axe": ["axe", "wood"],
	"wood_pickaxe": ["pickaxe", "wood", PI],
	"axe": ["axe", "stone"],
	"iron_axe": ["axe", "iron"],
	"pickaxe": ["pickaxe", "stone", PI],
	"iron_pickaxe": ["pickaxe", "iron", PI],
	"sword": ["sword_wood", ""],
	"iron_sword": ["sword_iron", ""],
	"silver_sword": ["sword_silver", ""],
	"bow": ["hand_bow", ""],
	"ak47": ["ak47", ""],
}
## Bauwerke mit eigenem Modell (assets/models/<Modell>.glb): schräg von oben, wie im Baumenü.
const BUILDINGS := {
	"workbench": "workbench", "oven": "oven", "watchtower": "watchtower",
	"catapult": "catapult", "cannon": "cannon", "ballista": "crossbow",
	"ladder": "ladder", "palisade": "palisade", "well": "well_model", "storage": "storage1", "stone_wall": "stone_wall",
	"rampart": "Steinmauer_mit_Zinnen",
	# Gegenstände aus deinen Modellen
	"fish": "Fisch", "stick": "Stock", "pebble": "Kieselstein", "arrow": "Pfeil_ohne_Federn", "feather_arrow": "Pfeil",
	"food_storage": "food_storage1", "ammo_box": "ammo_box", "stone_ball": "cannonball", "stone": "stone_rock", "mushroom": "glow_shroom",
	"campfire": "campfire_player", "heal_potion": "potion", "mana_potion": "potion_blue", "shield": "shield", "stable": "stable", "crystal": "crystal_group",
}
## Aus dem Spielbau (world.gd make_visual), damit Turm/Mauerstück/Blocktextur mit drauf sind.
const VISUALS := {"windmill": ["windmill"], "watermill": ["watermill"], "pit_trap": ["pit_trap"], "net_trap": ["net_trap"], "log_trap": ["log_trap"], "crystal_lamp": ["crystal_lamp"], "smokehouse": ["smokehouse"], "beehives": ["beehives"], "drawbridge": ["drawbridge"], "hut": ["hut"], "house": ["house"], "big_house": ["big_house"], "spikes": ["spikes"], "magic_table": ["magic_table"], "altar": ["altar"], "forge": ["forge"], "anvil": ["anvil"], "research_table": ["research_table"], "crossbow_tower": ["crossbow_tower"], "archer_tower": ["archer_tower"], "wall_crossbow": ["stone_wall", "wall_crossbow"],
	"market_post": ["market_post"], "worker_stall": ["worker_stall"], "resource_stall": ["resource_stall"], "arms_stall": ["arms_stall"],
	"path": ["path"], "stone_gate": ["stone_gate"], "brazier": ["brazier"], "railing": ["railing"], "stairs": ["stairs"], "rope_bridge": ["rope_bridge"], "platform": ["platform"], "hoarding": ["hoarding"], "stone_pile": ["stone_pile"], "round_tower": ["round_tower"],
	"beam": ["beam"], "bracket": ["bracket"], "wall_step": ["wall_step"], "wood_block": ["wood_block"], "dirt_block": ["dirt_block"], "stone_block": ["stone_block"], "gate": ["gate"], "torch": ["torch"],
	"ammo_depot": ["ammo_depot"], "personal_chest": ["personal_chest"], "farmhouse": ["farmhouse"], "sawmill": ["sawmill"], "stonemason": ["stonemason"], "arrow_workshop": ["arrow_workshop"], "charcoal_kiln": ["charcoal_kiln"], "foundry": ["foundry"]}
const ToolLook := preload("res://scripts/tool_look.gd")


func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 1.4
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.5, 0)
	sun.light_energy = 2.0
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position = Vector3(0, 0, 10)
	vp.add_child(cam)
	var only := OS.get_environment("ONLY")   # z. B. ONLY=ammo_depot: nur diese Symbole neu
	for id in ICONS:
		if only != "" and id not in only.split(","):
			continue
		var m: Node3D = load("res://assets/models/items/%s.glb" % ICONS[id][0]).instantiate()
		var holder := Node3D.new()
		holder.add_child(m)
		vp.add_child(holder)
		if ICONS[id][1] != "":
			ToolLook.apply(m, ICONS[id][0], ICONS[id][1])
		_frame(holder, m, cam, ICONS[id][2] if ICONS[id].size() > 2 else 0.0)
		for i in 4:
			await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png("res://assets/icons/%s.png" % id)
		print("ICON ", id)
		holder.free()
	for id in BUILDINGS:
		if only != "" and id not in only.split(","):
			continue
		var m: Node3D = load("res://assets/models/%s.glb" % BUILDINGS[id]).instantiate()
		var holder := Node3D.new()
		holder.add_child(m)
		vp.add_child(holder)
		_frame_iso(holder, m, cam)
		for i in 4:
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://assets/icons/%s.png" % id)
		print("ICON ", id)
		holder.free()
	if only == "" or "crossbow" in only.split(","):   # Armbrust: das echte Modell aus crossbow.glb (wie in der Hand)
		var m: Node3D = preload("res://scripts/anim_util.gd").crossbow_model()
		var holder := Node3D.new()
		holder.add_child(m)
		vp.add_child(holder)
		_frame(holder, m, cam, float(OS.get_environment("XROT")) if OS.get_environment("XROT") != "" else 0.0)
		for i in 4:
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://assets/icons/crossbow.png")
		print("ICON crossbow")
		holder.free()
	for rid in ["fishing_rod", "fine_rod"]:
		if only != "" and rid not in only.split(","):
			continue
		var holder := Node3D.new()
		var rm: Node3D = preload("res://scripts/anim_util.gd").rod(rid == "fine_rod")
		var wrap := Node3D.new()
		rm.scale *= Vector3(2.4, 1.0, 2.4)   # im kleinen Bild wäre die Rute sonst ein Strich
		wrap.add_child(rm)
		holder.add_child(wrap)
		vp.add_child(holder)
		_frame(holder, wrap, cam, PI)
		for i in 4:
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://assets/icons/%s.png" % rid)
		print("ICON ", rid)
		holder.free()
	for fid in ["egg", "fried_egg", "mushroom_soup", "cooked_fish", "wool", "dirt", "feather"]:
		if only != "" and fid not in only.split(","):
			continue
		var m: Node3D = preload("res://scripts/food_look.gd").make(fid) if not fid in ["wool", "dirt", "feather"] else call("_" + fid)
		var pale: bool = fid in ["egg", "fried_egg", "wool", "feather"]
		env.environment.ambient_light_energy = 0.55 if pale else 1.4
		sun.light_energy = 0.95 if pale else 2.0
		if fid == "egg":   # drei Eier beieinander, eins allein sieht verloren aus
			for q in [Vector3(0.05, 0, 0.02), Vector3(0.02, 0, -0.055)]:
				var e2: Node3D = preload("res://scripts/food_look.gd").make("egg")
				e2.position = q
				e2.rotation = Vector3(0.5, q.x * 40.0, 0.4)
				m.add_child(e2)
		var holder := Node3D.new()
		holder.add_child(m)
		vp.add_child(holder)
		_frame_iso(holder, m, cam)
		for i in 4:
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://assets/icons/%s.png" % fid)
		print("ICON ", fid)
		holder.free()
	env.environment.ambient_light_energy = 1.4
	sun.light_energy = 2.0
	if only == "" or "heal_staff" in only.split(","):
		var m: Node3D = preload("res://scripts/anim_util.gd").staff_model("heal_staff")
		var holder := Node3D.new()
		holder.add_child(m)
		vp.add_child(holder)
		_frame(holder, m, cam, 0.0)
		for i in 4:
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://assets/icons/heal_staff.png")
		print("ICON heal_staff")
		holder.free()
	for b in [["bucket", ""], ["water_bucket", "water"], ["pitch_bucket_full", "pitch"]]:
		if only != "" and b[0] not in only.split(","):
			continue
		var m: Node3D = preload("res://scripts/anim_util.gd").bucket(b[1])
		var holder := Node3D.new()
		holder.add_child(m)
		vp.add_child(holder)
		_frame_iso(holder, m, cam)
		for i in 4:
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://assets/icons/%s.png" % b[0])
		print("ICON ", b[0])
		holder.free()
	var W: Node3D = load("res://scripts/world.gd").new()
	for id in VISUALS:
		if only != "" and id not in only.split(","):
			continue
		var holder := Node3D.new()
		var m := Node3D.new()
		holder.add_child(m)
		var y := 0.0
		if id == "ammo_depot":   # Truhe wie das Werkstofflager plus eigene Details, mit etwas Ware
			W._model_parts(m, "res://assets/models/storage1.glb")
			for d in W._depot_details():
				m.add_child(d)
			for sp in [Vector3(-0.5, 0.15, -0.4), Vector3(0.1, 0.15, -0.3), Vector3(-0.2, 0.15, 0.35)]:
				for d in W._pile("arrow", sp, 1.35):
					m.add_child(d)
		for part in ([] if id == "ammo_depot" else VISUALS[id]):
			var v: Node3D = W.make_visual(part)
			v.position.y = y
			m.add_child(v)
			y += 2.0 if part == "stone_wall" else 0.0
		if id == "torch":   # Flamme sofort brennen lassen, schräg stellen, Flamme mit einrahmen
			m.rotation.z = -0.45
			for pp in m.find_children("*", "CPUParticles3D", true, false):
				pp.preprocess = 2.0
			var mark := MeshInstance3D.new()
			mark.mesh = BoxMesh.new()
			mark.mesh.size = Vector3.ONE * 0.05
			mark.position = Vector3(0, 1.75, 0)
			mark.visible = false
			m.get_child(0).add_child(mark)
		if id == "brazier":   # ohne Feuer, mit Pech in der Schale
			for fl in m.find_children("Flame", "", true, false):
				fl.free()
		if id == "wall_crossbow":
			m.get_child(0).scale.y = 0.35   # nur ein flaches Mauerstück unter der Armbrust
			m.get_child(1).position.y = 0.7
		vp.add_child(holder)
		_frame_iso(holder, m, cam)
		for i in 4:
			await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://assets/icons/%s.png" % id)
		print("ICON ", id)
		holder.free()
	W.free()
	get_tree().quit()


## Erde: ein Häufchen Krumen.
func _dirt() -> Node3D:
	var root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for i in 170:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.5
		var mi := MeshInstance3D.new()
		var b := SphereMesh.new()
		b.radius = rng.randf_range(0.05, 0.11)
		b.height = b.radius * 1.7
		b.radial_segments = 6
		b.rings = 3
		mi.mesh = b
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.27, 0.17, 0.09).lerp(Color(0.42, 0.29, 0.17), rng.randf())
		mat.roughness = 1.0
		mi.material_override = mat
		mi.position = Vector3(cos(a) * r, (0.5 - r) * 0.75 * rng.randf_range(0.75, 1.0), sin(a) * r)
		mi.rotation = Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
		root.add_child(mi)
	return root


## Feder: Kiel mit vielen schmalen Ästen, leicht gebogen.
func _feather() -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(t: float) -> Vector3: return Vector3(0.12 * sin(t * 2.2), t, 0.0)
	for i in 90:
		var t := 0.16 + 0.84 * i / 89.0
		var w := 0.17 * pow(sin(PI * clampf((t - 0.1) / 0.92, 0.0, 1.0)), 0.6)
		for s in [-1.0, 1.0]:
			var p: Vector3 = at.call(t)
			var tip := p + Vector3(s * w * (1.0 if s > 0 else 0.8), 0.13 + 0.02 * sin(i * 1.7), 0.03)
			st.set_color(Color(0.93, 0.91, 0.86).darkened(0.05 + 0.13 * float(i % 3) / 2.0 + (0.35 if t > 0.82 else 0.0)))
			st.set_normal(Vector3(s * 0.3, 0.2, 1).normalized())
			for v in [p, tip, p + Vector3(0, 0.024, 0)]:
				st.add_vertex(v)
	for i in 30:
		var a: Vector3 = at.call(i / 30.0)
		var b: Vector3 = at.call((i + 1) / 30.0)
		var k := 0.013 * (1.0 - i / 34.0)
		st.set_color(Color(0.72, 0.64, 0.5))
		st.set_normal(Vector3(0, 0, 1))
		for v in [a - Vector3(k, 0, -0.01), a + Vector3(k, 0, 0.01), b + Vector3(k, 0, 0.01), a - Vector3(k, 0, -0.01), b + Vector3(k, 0, 0.01), b - Vector3(k, 0, -0.01)]:
			st.add_vertex(v)
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var m := st.commit()
	for q in [[0.5, Vector3.ZERO, 1.0], [0.85, Vector3(-0.05, -0.02, -0.05), 0.85]]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		mi.rotation = Vector3(0, 0.6, -q[0])
		mi.position = q[1]
		mi.scale = Vector3.ONE * q[2]
		root.add_child(mi)
	return root


## Wolle: ein Bausch aus vielen kleinen Locken.
func _wool() -> Node3D:
	var root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 150:
		var y := 1.0 - 2.0 * i / 149.0
		var a := i * 2.39996
		var d := Vector3(cos(a) * sqrt(1.0 - y * y), y * 0.72, sin(a) * sqrt(1.0 - y * y))
		var mi := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.045
		t.outer_radius = 0.13
		t.rings = 14
		t.ring_segments = 8
		mi.mesh = t
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.9, 0.87, 0.8).darkened(rng.randf() * 0.16)
		mat.roughness = 1.0
		mi.material_override = mat
		mi.position = d * 0.42 * rng.randf_range(0.94, 1.08)
		mi.basis = Basis(Quaternion(Vector3.UP, d.normalized())) * Basis(Vector3.RIGHT, rng.randf_range(-0.6, 0.6))
		root.add_child(mi)
	return root


## Bauwerk: um 35° gedreht, leicht von oben, mittig eingepasst.
func _frame_iso(holder: Node3D, m: Node3D, cam: Camera3D) -> void:
	var to_screen := Basis(Vector3.RIGHT, 0.45) * Basis(Vector3.UP, -0.6)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = holder.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var q: Vector3 = to_screen * (xf * v)
				lo = lo.min(Vector2(q.x, q.y))
				hi = hi.max(Vector2(q.x, q.y))
	for mm in m.find_children("*", "MultiMeshInstance3D", true, false):   # Gras, Blumen und Zaun im Garten gehören mit ins Bild
		var xf: Transform3D = holder.global_transform.affine_inverse() * mm.global_transform
		for i in 8:
			var q: Vector3 = to_screen * (xf * mm.get_aabb().get_endpoint(i))
			lo = lo.min(Vector2(q.x, q.y))
			hi = hi.max(Vector2(q.x, q.y))
	var mid := (lo + hi) / 2.0
	holder.basis = to_screen
	holder.position = Vector3(-mid.x, -mid.y, 0)
	cam.size = maxf(hi.x - lo.x, hi.y - lo.y) * 1.06


func _tint(m: Node, col: Color) -> void:
	if col == Color.WHITE:
		return
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat = mi.get_active_material(s)
			if mat is BaseMaterial3D:
				mat = mat.duplicate()
				mat.albedo_color = mat.albedo_color * col
				mi.set_surface_override_material(s, mat)


## Längste Achse diagonal (schwerer Teil oben rechts), flache Seite zur Kamera, dann einpassen.
func _frame(holder: Node3D, m: Node3D, cam: Camera3D, roll := 0.0) -> void:
	var pts := PackedVector3Array()
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = m.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				pts.append(xf * v)
	var lo := pts[0]
	var hi := pts[0]
	var sum := Vector3.ZERO
	for v in pts:
		lo = lo.min(v)
		hi = hi.max(v)
		sum += v
	var ext := hi - lo
	var mid := (lo + hi) / 2.0
	var cen := sum / pts.size()
	var axes := [0, 1, 2]
	axes.sort_custom(func(a, b): return ext[a] > ext[b])
	var long := Vector3.ZERO
	long[axes[0]] = 1.0
	if cen[axes[0]] < mid[axes[0]]:
		long = -long   # zum schwereren Ende (Kopf/Klinge) zeigen
	var side := Vector3.ZERO
	side[axes[1]] = 1.0
	var depth := long.cross(side)
	# Modellachsen -> Bildachsen: lang = diagonal nach oben rechts, Seite = quer dazu, Tiefe = zur Kamera
	var diag := Vector3(1, 1, 0).normalized()
	var perp := Vector3(-1, 1, 0).normalized()
	var to_screen := Basis(diag, perp, diag.cross(perp)) * Basis(long, side, depth).inverse()
	to_screen = Basis(Vector3(1, -1, 0).normalized(), 0.35) * to_screen   # leicht gedreht: wirkt räumlich
	to_screen = Basis(Vector3.BACK, roll) * to_screen   # pro Werkzeug nachdrehen
	holder.basis = to_screen
	holder.position = -(to_screen * mid)
	var r := 0.0
	for v in pts:
		var q := to_screen * (v - mid)
		r = maxf(r, maxf(absf(q.x), absf(q.y)))
	cam.size = r * 2.0 * 1.08
