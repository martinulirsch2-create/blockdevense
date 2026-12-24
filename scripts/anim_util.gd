extends RefCounted
## Hilfsfunktionen für die Animationen der Figuren-Modelle (aus Blender).

const LOOPING := ["idle", "walk", "run", "sprint", "graze", "hop", "strafe_l", "strafe_r"]
const ACTIONS := ["attack", "attack2", "attack3", "cast", "cast2", "shoot_l", "shoot_r", "rage", "sp_leap", "sp_quake", "sp_rain", "sp_dash", "sp_whirl", "sp_boulder", "rear", "sleep", "dead", "dead2", "death"]   # laufen zu Ende, bevor Gehen/Stehen übernimmt
const Motion := preload("res://scripts/motion.gd")


## motion: "" = Animationen aus dem Modell; sonst neu berechnete Bewegungen
## (scripts/motion.gd): "melee", "archer", "worker" oder "animal".
static var _seated := {}   # Bewegungen des Modells -> eigene Kopie für den sitzenden König


static func setup(model: Node, motion := "") -> AnimationPlayer:
	var ap := _find(model)
	if ap == null:
		return null
	if motion == "king" and not ap.get_animation_library("") in _seated.values():   # Sitzhaltung nur für ihn: Leute mit demselben Modell teilen sich sonst die Bewegungen
		var lib := ap.get_animation_library("")
		if not _seated.has(lib):
			_seated[lib] = lib.duplicate()
			if _seated[lib].has_meta("motion"):
				_seated[lib].remove_meta("motion")
			if _seated[lib].has_animation("idle"):   # manche Modelle bringen eine Stehbewegung mit, die sonst Vorrang hätte
				_seated[lib].remove_animation("idle")
		ap.remove_animation_library("")
		ap.add_animation_library("", _seated[lib])
	if motion != "":
		Motion.apply(ap, motion)
	Motion.add_fall(ap)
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
	if ap.current_animation in ACTIONS and ap.is_playing():
		return
	if ap.current_animation != anim:
		ap.play(anim, 0.2)
	ap.speed_scale = speed


static func once(ap: AnimationPlayer, anim: String) -> void:
	if ap and ap.has_animation(anim):
		if anim in ["attack", "cast"]:   # verschiedene Hiebe und Zauber zur Abwechslung
			anim = [anim, anim + "2", anim + "3"].filter(ap.has_animation).pick_random()
		if anim in ["dead", "death"] and ap.has_animation("dead2") and randf() < 0.5:   # zweite Todesart: nach hinten umfallen
			anim = "dead2"
		ap.play(anim, 0.1)
		ap.speed_scale = ap.get_meta("act_speed", {}).get(anim, 1.0)   # z. B. lange Angriffsanimation des Orks schneller


## Werkzeug-/Waffenmodell (assets/models/items) so hinstellen, dass die Griffstelle `grip`
## im Ursprung liegt: erst um `tilt` (Z-Achse) aufrichten, dann um `yaw` (Y-Achse) drehen.
## `tint` färbt das Modell ein (z. B. dunkler für Steinwerkzeuge).
static var _items := {}   # Godot vergisst eine Szene, sobald sie eingesetzt ist: ohne das lädt jeder Bogenschütze den Bogen neu (67 ms)


static func item_model(name: String, grip: Vector3, tilt: float, yaw: float, size: float, tint := Color.WHITE, shadows := true) -> Node3D:
	if not _items.has(name):
		_items[name] = load("res://assets/models/items/%s.glb" % name)
	var m: Node3D = _items[name].instantiate()
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt) * Basis.from_scale(Vector3.ONE * size)
	m.transform = Transform3D(b, -(b * grip))
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if tint != Color.WHITE:
			for s in mi.mesh.get_surface_count():
				var mat = mi.mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					mat = mat.duplicate()
					mat.albedo_color = mat.albedo_color * tint
					mi.set_surface_override_material(s, mat)
	return m


const WATER := Color(0.42, 0.62, 0.78, 0.75)
const PITCH := Color(0.05, 0.045, 0.04)


## Holzeimer (tools/make_bucket.py), Henkel oben im Ursprung. fill: "" leer, "water" oder "pitch"; der Spiegel heißt "Fill".
static func bucket(fill := "") -> Node3D:
	var n := item_model("bucket", Vector3.ZERO, 0.0, 0.0, 1.0)
	if fill != "":
		var top := MeshInstance3D.new()
		top.name = "Fill"
		var dm := CylinderMesh.new()
		dm.top_radius = BUCKET_R
		dm.bottom_radius = BUCKET_R * 0.97
		dm.height = 0.012
		dm.radial_segments = 20
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(0.16, 0.3, 0.4) if fill == "water" else PITCH
		fm.roughness = 0.06 if fill == "water" else 0.35
		fm.metallic_specular = 0.8 if fill == "water" else 0.4
		dm.material = fm
		top.mesh = dm
		top.position.y = BUCKET_TOP
		n.add_child(top)
	return n
const BUCKET_R := 0.108    # Innenmaß und Höhe des Spiegels (volle Füllung)
const BUCKET_TOP := -0.2


## Ausrichtung für etwas in der Faust (hängender Arm in Ruhe): Stiel (+Y) zeigt nach vorn, Schneide (+Z) nach unten.
## up: so viele Grad hebt sich die Spitze.
static func grip(sk: Skeleton3D, bone: String, up := 0.0) -> Basis:
	return sk.get_bone_global_rest(sk.find_bone(bone)).basis.orthonormalized().inverse() * Basis(Vector3.RIGHT, PI / 2 - deg_to_rad(up))


## Handwaffen aus tools/make_weapons.py in echten Maßen: Griff im Ursprung, Klinge/oben +Y, vorn +Z.
## Bogen und Armbrust haben die Form "draw" (bend: 0 = entspannt, 1 = gespannt), Arme und Sehne biegen sich mit.
static func hand_model(name: String, size := 1.0, shadows := true) -> Node3D:
	return item_model(name, Vector3.ZERO, 0.0, 0.0, size, Color.WHITE, shadows)


## Angel (tools/make_weapons.py angel): Griffmitte im Ursprung, Rute nach +Y, "Tip" = Spitze, dort hängt die Schnur.
static func rod(fine := false, shadows := true) -> Node3D:
	var n := hand_model("rod_fine" if fine else "rod_hazel", 1.0, shadows)
	var tip := Node3D.new()
	tip.name = "Tip"
	tip.position.y = 1.306
	n.add_child(tip)
	return n


static func bend(root: Node, k: float) -> void:
	for mi: MeshInstance3D in root.find_children("hand_*bow*", "MeshInstance3D", true, false):
		if mi.get_blend_shape_count() > 0:
			mi.set_blend_shape_value(0, k)


static func bow_model() -> Node3D:
	return hand_model("hand_bow")


## Handarmbrust, gespannt.
static func crossbow_model() -> Node3D:
	var n := hand_model("hand_crossbow")
	bend(n, 1.0)
	return n


## Stab so gedreht, dass die lange Achse +Y ist (Spitze oben), Mitte im Ursprung, Länge 1.
## Stab nach Gegenstand; der Heilerstab ist der Haselstab mit grün leuchtendem Stein.
static func staff_model(id: String) -> Node3D:
	var h := wand_model({"wand_frost": 2, "wand_fire": 3}.get(id, 1))
	var root := Node3D.new()
	h.scale *= 1.35
	root.add_child(h)
	if id == "heal_staff":
		var g := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.05
		sm.height = 0.13
		sm.radial_segments = 6
		sm.rings = 3
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.75, 0.35)
		m.emission_enabled = true
		m.emission = Color(0.2, 0.9, 0.35)
		m.emission_energy_multiplier = 1.4
		m.roughness = 0.2
		sm.material = m
		g.mesh = sm
		g.position.y = 0.7
		root.add_child(g)
	return root


static func wand_model(n: int) -> Node3D:
	var holder := Node3D.new()
	var m: Node3D = load(["res://assets/models/Zauberstab_1.glb", "res://assets/models/Zauberstab_2.glb", "res://assets/models/Zauberstab_3.glb"][n - 1]).instantiate()
	if n == 1:
		m.rotation.x = -PI / 2   # Modell liegt entlang Z
	holder.add_child(m)
	var ab := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.transform * mi.transform * mi.mesh.get_aabb()
		ab = b if first else ab.merge(b)
		first = false
	m.position = -ab.get_center()
	holder.scale = Vector3.ONE / ab.size.y
	return holder
