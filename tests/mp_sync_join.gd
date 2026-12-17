extends Node
## Mehrspieler-Abgleich (Mitspieler): siehe tests/mp_sync_host.gd.
var checker := false
func _ready() -> void:
	if checker:
		_check()
		return
	var c := Node.new()
	c.set_script(get_script())
	c.checker = true
	get_tree().root.add_child.call_deferred(c)
	await get_tree().create_timer(85.0).timeout   # Host baut die Welt ~70 s ohne Netz-Abfrage
	Net.my_name = "Gast"
	Net.join("127.0.0.1")

func _check() -> void:
	get_tree().create_timer(300.0).timeout.connect(get_tree().quit)
	var t := 0.0
	while t < 200.0:
		await get_tree().create_timer(1.0).timeout
		t += 1.0
		var w := get_tree().current_scene
		if w and w.has_method("save_data") and w.player:
			await get_tree().create_timer(14.0).timeout
			w = get_tree().current_scene   # nach dem Warten neu holen (Szene kann gewechselt sein)
			print("TEST world quarries=", w.quarries, " lakes=", w.lakes.map(func(l): return snappedf(l.r, 0.1)), " streams=", w.stream_cells.size())
			var sts := get_tree().get_nodes_in_group("storages")
			var st = sts[0] if not sts.is_empty() else null
			var pal = w.structures.get(Vector3i(14, w.h_at(14, 3), 3))
			var npc = get_tree().get_nodes_in_group("inhabitants")[0]
			print("TEST join store_cells=", sts.map(func(x): return x.cells.slice(0, 2)))
			print("TEST join wood=", sts.map(func(x): return x.inv.count("wood")) if st else [], " pal_hp=", pal.hp if pal else -1.0, "/", pal.max_hp if pal else -1.0,
				" wall_gone=", not w.structures.has(Vector3i(16, w.h_at(16, 3), 3)), " npc_stage=", npc.stage)
			get_tree().quit()
			return
