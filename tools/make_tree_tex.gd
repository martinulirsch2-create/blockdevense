extends SceneTree
## Schneidet aus assets/models/Skilltree_Optik1.png die Teile für den Talentbaum:
## tree_strip.png (gerades Bahnstück, waagerecht, kachelbar) und tree_medal.png (rundes Medaillon der Kreuzung).
## Aufruf: Godot --headless --path . --script res://tools/make_tree_tex.gd -- [Ordner für Kontrollbilder]


func _init() -> void:
	var src := Image.load_from_file(ProjectSettings.globalize_path("res://assets/models/Skilltree_Optik1.png"))
	src.convert(Image.FORMAT_RGBA8)
	# gerades Bahnstück (oben, zweites von links): Mittelteil ohne Zierknoten und Enden
	var strip := src.get_region(Rect2i(292, 226, 72, 72))
	strip.rotate_90(CLOCKWISE)   # Bahn läuft jetzt waagerecht
	_fade_edges(strip)
	strip.save_png(ProjectSettings.globalize_path("res://assets/ui/tree_strip.png"))
	# Medaillon in der Mitte des Kreuzes, rund ausgeschnitten
	var c := Vector2(866, 556)
	var r := 46
	var med := src.get_region(Rect2i(int(c.x) - r, int(c.y) - r, r * 2, r * 2))
	for y in med.get_height():
		for x in med.get_width():
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var col := med.get_pixel(x, y)
			col.a *= clampf((r - 1.0 - d) / 2.0, 0.0, 1.0)
			med.set_pixel(x, y, col)
	med.save_png(ProjectSettings.globalize_path("res://assets/ui/tree_medal.png"))
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		strip.save_png(args[0] + "/chk_strip.png")
		med.save_png(args[0] + "/chk_medal.png")
	print("TREE_TEX DONE")
	quit()


## Ränder quer zur Bahn weich ausblenden (Hintergrund des Blattes weg).
func _fade_edges(img: Image) -> void:
	var h := img.get_height()
	for y in h:
		for x in img.get_width():
			var e := minf(y, h - 1 - y)
			var col := img.get_pixel(x, y)
			col.a *= clampf((e - 1.0) / 3.0, 0.0, 1.0)
			img.set_pixel(x, y, col)
