extends SceneTree
## Vermisst das Regal (HUD_Voll/HUD_Leer): je Flasche 101 Füllhöhen nach Volumen (0..100 %),
## dazu die Brote allein (assets/ui/hud_bread.png) und je Spalte die Oberkante des vorderen Korbrands.
## Ergebnis: scripts/hud_shelf_data.gd und assets/ui/hud_bread.png. Aufruf: godot --headless --path . -s tools/make_shelf_data.gd
const SLOTS := [[47, 474], [494, 774], [793, 1073]]
func _init():
	var full: Image = load("res://assets/models/HUD_Voll.png").get_image()
	var empty: Image = load("res://assets/models/HUD_Leer.png").get_image()
	full.decompress(); empty.decompress()
	full.convert(Image.FORMAT_RGBA8); empty.convert(Image.FORMAT_RGBA8)
	var w := full.get_width()
	var h := full.get_height()
	var data := {"flasks": []}
	var diff := func(x: int, y: int) -> bool:
		var a := full.get_pixel(x, y)
		var b := empty.get_pixel(x, y)
		return a.a > 0.5 and (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a)) > 0.18
	for k in [1, 2]:
		var rows := {}
		var ext := {}
		var total := 0
		for y in range(100, 620):
			var n := 0
			var x0 := 9999
			var x1 := -1
			for x in range(SLOTS[k][0], SLOTS[k][1]):
				if full.get_pixel(x, y).a > 0.5 and empty.get_pixel(x, y).a < 0.6:   # Flüssigkeit: im leeren Bild ist das Glas durchsichtig
					n += 1
					x0 = mini(x0, x); x1 = maxi(x1, x)
			if n >= 20:   # Einzelpixel am Korken zählen nicht
				rows[y] = n
				ext[y] = [x0, x1]
				total += n
		var ys := rows.keys()
		ys.sort()
		while ys.size() > 1 and ys[1] - ys[0] > 2:   # nur der zusammenhängende Flüssigkeitskörper
			total -= rows[ys[0]]
			ys.remove_at(0)
		var levels := []
		var surf := []
		for p in 101:
			var want := total * p / 100.0
			var acc := 0.0
			var lv: int = ys[-1] + 1
			for i in range(ys.size() - 1, -1, -1):
				if acc >= want - 0.5:
					break
				acc += rows[ys[i]]
				lv = ys[i]
			levels.append(lv)
			surf.append(ext.get(lv, [0, 0]))
		data.flasks.append({"levels": levels, "surface": surf, "top": ys[0], "bottom": ys[-1]})
		print("flask ", k, " rows ", ys[0], "-", ys[-1], " total ", total)
	# Brote: was sich im Korb unterscheidet
	var bread := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bottom := []
	var top := 9999
	for x in range(SLOTS[0][0], SLOTS[0][1]):
		var bt := -1
		var gap := 0
		for y in range(100, 470):   # zusammenhängend von oben: Brote bis zum vorderen Korbrand
			if diff.call(x, y):
				bread.set_pixel(x, y, full.get_pixel(x, y))
				bt = y
				gap = 0
				top = mini(top, y)
			elif bt >= 0:
				gap += 1
				if gap > 4:
					break
		bottom.append(bt)
	var rim := []   # Rand = tiefste Brotkante in der Nähe (Brote liegen am Rand an)
	for i in bottom.size():
		var m := -1
		for j in range(maxi(0, i - 30), mini(bottom.size(), i + 31)):
			m = maxi(m, bottom[j])
		rim.append(m)
	bread.save_png("res://assets/ui/hud_bread.png")
	data["bread"] = {"x0": SLOTS[0][0], "rim": rim, "top": top}
	var f := FileAccess.open("res://scripts/hud_shelf_data.gd", FileAccess.WRITE)   # als Skript: kommt sicher mit in den Export
	f.store_string("## Erzeugt von tools/make_shelf_data.gd – nicht von Hand ändern.\nextends RefCounted\nconst DATA := " + JSON.stringify(data) + "\n")
	print("bread top ", top, " rim max ", rim.max())
	quit()
