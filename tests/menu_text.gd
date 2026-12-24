extends RefCounted
## Alle sichtbaren Texte je Menü als Zeilen nach user://-freiem Pfad: für den Vergleich Host/Mitspieler (mp_menus).


static func texts(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is CanvasItem and not c.visible:
			continue
		if (c is Label or c is Button or c is RichTextLabel) and c.text.strip_edges() != "":
			out.append(c.text.strip_edges().replace("\n", " / "))
		texts(c, out)


static func dump(m: Node, who: String) -> void:
	var hud = m.player.hud
	var tree := m.get_tree()
	var by := {}
	for s in tree.get_nodes_in_group("structures"):
		by[s.id] = s
	var ws := tree.get_nodes_in_group("workers")
	ws.sort_custom(func(a, b): return a.worker_name < b.worker_name)
	print("TEST %s bauwerke=%d leute=%d" % [who, by.size(), ws.size()])
	var f := FileAccess.open(OS.get_environment("SHOT_DIR") + "/mt_%s.txt" % who, FileAccess.WRITE)
	var pages := {
		"leute": func(): hud._toggle_village(0), "waren": func(): hud._toggle_village(1), "dorf": func(): hud._toggle_village(2),
		"arbeiter": func(): hud.open_worker(ws[0]), "lager": func(): hud.open_store(by.storage), "nahrung": func(): hud.open_store(by.food_storage),
		"munition": func(): hud.open_store(by.ammo_depot), "saege": func(): hud.open_building(by.sawmill), "haus": func(): hud.open_building(by.house),
		"hof": func(): hud.open_building(by.farmhouse), "altar": func(): hud.open_altar(by.altar), "forschung": func(): hud.open_research(null),
		"diplomatie": hud.toggle_diplomacy, "karte": hud.toggle_map, "steuer": func(): hud.open_tax(m.tax)}
	for k in pages:
		hud.close_menus()
		await tree.process_frame
		var before := []
		texts(hud, before)
		pages[k].call()
		await tree.create_timer(1.2).timeout
		var after := []
		texts(hud, after)
		for t in before:
			after.erase(t)
		f.store_line("## %s (%d)" % [k, after.size()])
		for t in after:
			f.store_line("%s: %s" % [k, t])
	hud.close_menus()
	f.close()
	print("TEST %s seiten fertig" % who)
