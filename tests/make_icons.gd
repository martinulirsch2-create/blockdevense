extends Node
## Rendert die Werkzeug-/Waffenmodelle aus Blender (assets/models/items) als Symbole
## nach assets/icons/<id>.png (nicht headless starten). Danach einmal --import laufen lassen.

const SIZE := 128
## id -> [Modell, Einfärbung] (wie player._tint: Stein/Holz heller-bräunlich, Eisen wie im Modell)
const ICONS := {
	"axe": ["axe", Color(0.5, 0.5, 0.48) * 1.35],
	"iron_axe": ["axe", Color.WHITE],
	"pickaxe": ["pickaxe", Color(0.45, 0.45, 0.47) * 1.35, -PI / 4],
	"iron_pickaxe": ["pickaxe", Color.WHITE, -PI / 4],
	"sword": ["sword", Color(0.62, 0.46, 0.26) * 1.35, PI],
	"iron_sword": ["sword", Color.WHITE, PI],
	"bow": ["bow", Color.WHITE],
}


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
	for id in ICONS:
		var m: Node3D = load("res://assets/models/items/%s.glb" % ICONS[id][0]).instantiate()
		var holder := Node3D.new()
		holder.add_child(m)
		vp.add_child(holder)
		_tint(m, ICONS[id][1])
		_frame(holder, m, cam, ICONS[id][2] if ICONS[id].size() > 2 else 0.0)
		for i in 4:
			await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.save_png("res://assets/icons/%s.png" % id)
		print("ICON ", id)
		holder.free()
	get_tree().quit()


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
