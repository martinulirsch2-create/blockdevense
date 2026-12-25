extends Node3D
## Schatzkarte in den Händen (player.gd tools["treasure_map"]): ein Bogen zwischen zwei Rollstäben, beide Hände halten die Stäbe.
## Gezeichnet wird der Ausschnitt um einen noch nicht gehobenen Schatz (road_events.gd), Linksklick blättert zum nächsten.

const TreasureMap := preload("res://scripts/treasure_map.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const SIZE := Vector2(0.36, 0.27)   # Bogen in Metern
const PX := Vector2i(960, 720)
const ROD := 0.0155
const GRIP_Y := -0.19               # so tief unter der Mitte fassen die Hände
var marks := []
var line := ""
var pick := 0
var _paper: Control
var _vp: SubViewport


func _ready() -> void:
	if get_child_count() > 0:   # Kopie für die Figur eines Mitspielers: alles ist schon da
		return
	_vp = SubViewport.new()
	_vp.size = PX
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	_paper = Control.new()
	_paper.size = PX
	_paper.draw.connect(_draw_paper)
	_vp.add_child(_paper)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _vp.get_texture()
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()   # Bogen, leicht gewellt und zu den Stäben hin eingerollt
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 20
	for i in N:
		for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var u: float = (i + q[0]) / float(N)
			var x := (u - 0.5) * SIZE.x
			var z := -0.012 * sin(u * PI) + 0.003 * sin(u * 11.0)
			st.set_uv(Vector2(u, q[1]))
			st.add_vertex(Vector3(x, (0.5 - q[1]) * SIZE.y, z + ROD * 0.6))
	st.generate_normals()
	_add(st.commit(), mat)
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/textures/wood_dark.jpg") if ResourceLoader.exists("res://assets/textures/wood_dark.jpg") else null
	wood.albedo_color = Color(0.36, 0.23, 0.13)
	wood.roughness = 0.7
	var roll := StandardMaterial3D.new()
	roll.albedo_color = Color(0.7, 0.57, 0.38)
	roll.roughness = 0.95
	var top := SIZE.y * 0.5
	for s in [-1.0, 1.0]:
		var at := Vector3(s * SIZE.x * 0.5, 0, 0)
		_add(preload("res://scripts/small_look.gd").lathe([[0.0, GRIP_Y - 0.075], [0.014, GRIP_Y - 0.072], [0.02, GRIP_Y - 0.062], [0.012, GRIP_Y - 0.05], [ROD, GRIP_Y - 0.045], [ROD, 0.0], [ROD, top + 0.012], [0.02, top + 0.022], [0.014, top + 0.036], [0.0, top + 0.04]], 12, 0.0, 0.0, 1.0), wood).position = at
		var c := CylinderMesh.new()   # aufgerolltes Pergament
		c.top_radius = ROD + 0.006
		c.bottom_radius = ROD + 0.006
		c.height = SIZE.y
		c.radial_segments = 16
		_add(c, roll).position = at


func _add(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Karte neu zeichnen; step 1 = zum nächsten Schatz. Gibt false zurück, wenn keiner mehr zu heben ist.
func read(step := 0) -> bool:
	var w: Node = Net.world()
	var open: Array = w.road.treasures() if w and w.road else []
	marks = []
	line = "Whatever lay here is gone."
	if not open.is_empty():
		pick = posmod(pick + step, open.size())
		var e: Dictionary = open[-1 - pick]
		var d := Vector2(e.pos.x, e.pos.z)
		marks = TreasureMap.sketch(w, e.pos, e.id)
		line = tr("The cross lies %s of the beacon, about %d steps away.") % [tr(w.DIR_NAMES[posmod(roundi((d.angle() + PI / 2.0) / (PI / 4.0)), 8)]), roundi(d.length() / 10.0) * 10]
	_paper.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	return not open.is_empty()


func _draw_paper() -> void:
	var s := Vector2(PX)
	_paper.draw_rect(Rect2(Vector2.ZERO, s), Color(0.8, 0.68, 0.47))
	var g := RandomNumberGenerator.new()
	g.seed = 7
	for i in 70:   # Flecken und Fasern
		_paper.draw_circle(Vector2(g.randf() * s.x, g.randf() * s.y), g.randf_range(20, 110), Color(0.55, 0.38, 0.18, 0.035) if i % 2 else Color(0.95, 0.85, 0.62, 0.04))
	for i in 260:
		var p := Vector2(g.randf() * s.x, g.randf() * s.y)
		_paper.draw_line(p, p + Vector2.from_angle(g.randf() * TAU) * g.randf_range(6, 26), Color(0.42, 0.28, 0.12, 0.12), 1.0)
	for i in 14:   # Rand nachgedunkelt
		_paper.draw_rect(Rect2(Vector2.ONE * i * 5.0, s - Vector2.ONE * i * 10.0), Color(0.32, 0.19, 0.08, 0.16 - i * 0.011), false, 6.0)
	for x in [s.x / 3.0, s.x * 2.0 / 3.0]:   # Knicke
		_paper.draw_line(Vector2(x, 0), Vector2(x, s.y), Color(0.38, 0.25, 0.12, 0.3), 3.0)
		_paper.draw_line(Vector2(x + 3, 0), Vector2(x + 3, s.y), Color(1, 0.94, 0.78, 0.35), 2.0)
	_paper.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * 1.4)
	TreasureMap.draw(_paper, Rect2(Vector2(78, 50) / 1.4, Vector2(s.x - 156, s.y - 185) / 1.4), marks)
	_paper.draw_set_transform(Vector2.ZERO)
	_paper.draw_multiline_string(UiStyle.body_font(), Vector2(70, s.y - 74), tr(line), HORIZONTAL_ALIGNMENT_CENTER, s.x - 140, 31, 2, TreasureMap.INK)
