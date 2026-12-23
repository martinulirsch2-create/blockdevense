extends Node3D
## Gegner sitzt fest (traps.gd hold): steckt in der Fallgrube oder zappelt unter dem Netz.

var left := 5.0
var tall := 1.8
var wide := 0.4
var sink := 0.0
var in_net := false
var _e: Node3D
var _drape: MeshInstance3D
var _age := 0.0
var _y0 := 0.0


func _ready() -> void:
	_e = get_parent()
	if _e.model:
		_y0 = _e.model.position.y
	if in_net:
		var sm := SphereMesh.new()   # Netz hängt wie eine Glocke über dem Gegner
		sm.radius = 1.0
		sm.height = 1.0
		sm.is_hemisphere = true
		sm.radial_segments = 18
		sm.rings = 7
		var arr := sm.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			var a := atan2(vs[i].z, vs[i].x)
			var fold := 1.0 + 0.12 * sin(a * 6.0) * (1.0 - vs[i].y)
			var w := lerpf(1.5, 1.0, sqrt(clampf(vs[i].y, 0.0, 1.0)))   # unten weit ausgebreitet
			vs[i] = Vector3(vs[i].x * fold * w, vs[i].y, vs[i].z * fold * w)
		arr[Mesh.ARRAY_VERTEX] = vs
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var m: StandardMaterial3D = preload("res://scripts/traps.gd").net_material().duplicate()
		m.uv1_scale = Vector3(4, 2, 1)
		am.surface_set_material(0, m)
		_drape = MeshInstance3D.new()
		_drape.mesh = am
		_drape.scale = Vector3(wide + 0.35, tall * 1.06, wide + 0.35)
		_drape.position.y = 1.2
		add_child(_drape)


func _process(delta: float) -> void:
	_age += delta
	left -= delta
	if _e.hp <= 0.0 or left <= 0.0:
		if _e.model:
			_e.model.position.y = _y0
		if left <= 0.0 and _e.hp > 0.0 and in_net:
			Sfx.play("chop", _e.global_position + Vector3.UP, -10.0, 0.2, 0.1)
		queue_free()
		return
	if _drape:
		_drape.position.y = maxf(0.0, 1.2 - _age * 5.0)
		_drape.rotation = Vector3(sin(_age * 9.0) * 0.05, 0, cos(_age * 11.0) * 0.06)
	elif _e.model:   # hineinfallen, am Ende herausklettern
		_e.model.position.y = _y0 - sink * minf(minf(1.0, _age * 5.0), left / 0.6)
