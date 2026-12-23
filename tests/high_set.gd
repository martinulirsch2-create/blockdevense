extends RefCounted
## Versuchsaufbau für check_highsave und mp_high_*: alle Bauten für oben, auch auf schrägem Balken.
const X := 22
const Z := 4
const FAR := Vector3(0, 100, 0)


static func top(main) -> int:
	var g := 0
	for i in 16:
		for k in 7:
			g = maxi(g, main.h_at(X + i, Z + k))
	return g + 3


static func pillar(main, x: int, z: int, y: int) -> void:
	for h in range(main.h_at(x, z), y):
		main.place_structure("stone_block", Vector3i(x, h, z), 0)


static func put(main, id: String, cell: Vector3i, rot: int) -> void:
	var why: String = main.high.block(id, cell, rot, FAR) if id in ["railing", "hoarding", "stairs", "torch"] else ""
	if why != "":
		print("TEST set ", id, " ", cell, " BLOCKED: ", why)
	main.place_structure(id, cell, rot)


## Boden auf alle Felder eines Balkens.
static func floor_on(main, beam: Vector3i) -> void:
	for c in main.structures[beam].cells.duplicate():
		main.place_structure("platform", c + main.high.DECK, 0)


static func build(main) -> Dictionary:
	var t := top(main)
	for e in [Vector2i(X, Z), Vector2i(X + 6, Z), Vector2i(X + 6, Z + 6)]:
		pillar(main, e.x, e.y, t)
	pillar(main, X + 15, Z, t + 1)
	var a := Vector3i(X, t - 1, Z)
	var out := {"top": t}
	var pl: Dictionary = main.beam_plan(a, Vector3i(X + 6, t - 1, Z), FAR)
	main.place_structure("beam", pl.cell, pl.rot)
	out.beam = pl.cell
	floor_on(main, pl.cell)
	pl = main.beam_plan(a, Vector3i(X + 6, t - 1, Z + 6), FAR)
	print("TEST set slanted why='", pl.why, "'")
	main.place_structure("beam", pl.cell, pl.rot)
	out.slant = pl.cell
	floor_on(main, pl.cell)
	put(main, "railing", Vector3i(X + 1, t, Z), 8)
	put(main, "hoarding", Vector3i(X + 3, t, Z), 3)
	main.place_structure("stone_pile", Vector3i(X + 5, t, Z), 0)
	put(main, "railing", Vector3i(X + 2, t, Z + 2), 1)
	put(main, "railing", Vector3i(X + 3, t, Z + 3), 3)
	put(main, "hoarding", Vector3i(X + 4, t, Z + 4), 1)
	var st: Dictionary = main.high.snap("stairs", Vector3i(X - 1, t - 2, Z), {"point": Vector3(X, t - 1.5, Z + 0.5), "normal": Vector3(-1, 0, 0), "node": main.structures[a]}, Vector3(1, 0, 0))
	if st.is_empty():
		print("TEST set stairs EMPTY")
	else:
		put(main, "stairs", st.cell, st.rot)
		out.stairs = st.cell
	var tc: Dictionary = main.high.snap("torch", a, {"point": Vector3(X + 0.5, t - 1.3, Z), "normal": Vector3(0, 0, -1), "node": main.structures[a]}, Vector3(0, 0, 1))
	put(main, "torch", tc.cell, tc.rot)
	out.torch = tc.cell
	var bz := Vector3i(X + 6, t, Z + 6)   # gefüllte, ausgemachte Feuerschale oben auf dem Pfeiler
	main.place_structure("brazier", bz, 0)
	main.structures[bz].inv.add("pitch", 5)
	main.structures[bz].set_meta("out", true)
	return out


static func rope(main) -> void:
	var t := top(main)
	var r: Dictionary = main.high.rope_plan(Vector3i(X + 6, t - 1, Z), Vector3i(X + 15, t, Z), FAR)
	print("TEST set rope why='", r.why, "'")
	main.place_structure("rope_bridge", r.cell, r.rot)


static func tower(main) -> void:
	var c := Vector3i(X + 2, 0, Z - 9)
	c.y = main.anchor_height("round_tower", c)
	main.place_structure("round_tower", c, 0)


## Alles, was bei beiden Spielern bzw. nach dem Laden gleich sein muss.
static func sig(main) -> Array:
	var out := []
	for s in main.get_tree().get_nodes_in_group("structures"):
		if s.is_queued_for_deletion() or s.cells.is_empty() or not (s.has_meta("hb") or s.id in ["stone_pile", "beam", "brazier"]):
			continue
		var cs: Array = s.cells.duplicate()   # Kopie: sort() darf die Zellen des Bauwerks nicht umordnen
		cs.sort()
		out.append("%s %s hb=%s p=%s r=%.2f n=%d c=%d st=%s pitch=%s out=%s" % [s.id, s.cells[0], s.get_meta("hb", "-"), s.position.snappedf(0.01), wrapf(s.rotation.y, -PI, PI), cs.size(), hash(cs), s.get_meta("stones", "-"), s.inv.count("pitch") if s.id == "brazier" else "-", s.get_meta("out", "-")])
	out.sort()
	return out


static func diff(a: Array, b: Array) -> Array:
	return a.filter(func(x): return not b.has(x)).map(func(x): return "- " + x) + b.filter(func(x): return not a.has(x)).map(func(x): return "+ " + x)
