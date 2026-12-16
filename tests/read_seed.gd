extends SceneTree
func _init() -> void:
	var f := FileAccess.open(OS.get_environment("SAVE_COPY"), FileAccess.READ)
	var d = f.get_var()
	var ids := {}
	for s in d.get("structures", []):
		ids[s.id] = ids.get(s.id, 0) + 1
	print("SEED ", d.get("seed"), " structs ", ids)
	for w in d.get("workers", []):
		print("WORKER ", w.get("name"), " job=", w.get("job", w.get("stats", {}).get("job", "?")), " keys=", w.keys())
	quit()
