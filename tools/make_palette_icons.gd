extends SceneTree
## Iconpalette des Nutzers (assets/source/Iconpalette.png, grauer Hintergrund) -> einzelne Symbole in assets/icons (128 px).
## Bereiche in Pixeln des Originals; Hintergrund wie in make_coal_tip_icons.gd vom Rand her weggefüllt.
const CUTS := {
	"nail": [Rect2i(10, 300, 115, 165), 0.5], "fur_helmet": [Rect2i(134, 300, 132, 170), 0.12], "fur_vest": [Rect2i(268, 292, 138, 182), 0.12],
	"fur_legs": [Rect2i(410, 284, 120, 198), 0.12], "fur_boots": [Rect2i(534, 312, 138, 156), 0.12], "copper_helmet": [Rect2i(678, 330, 126, 126), 0.12],
	"copper_armor": [Rect2i(806, 296, 132, 170), 0.12], "copper_legs": [Rect2i(954, 284, 108, 198), 0.12], "copper_boots": [Rect2i(1070, 308, 140, 158), 0.12],
	"fire_arrow": [Rect2i(1206, 236, 138, 228), 0.12]}
var vmin := 0.3


func _init() -> void:
	var pal := Image.load_from_file("res://assets/source/Iconpalette.png")
	pal.convert(Image.FORMAT_RGBA8)
	for id in CUTS:
		vmin = CUTS[id][1]
		_save(_cut(pal.get_region(CUTS[id][0])), id)
	quit()


func _bg(c: Color) -> bool:
	return c.s < 0.14 and c.v > vmin
func _cut(img: Image) -> Image:
	var sz := img.get_size()
	var mark := PackedByteArray()
	mark.resize(sz.x * sz.y)
	var stack: Array[Vector2i] = []
	for x in sz.x:
		stack.append(Vector2i(x, 0)); stack.append(Vector2i(x, sz.y - 1))
	for y in sz.y:
		stack.append(Vector2i(0, y)); stack.append(Vector2i(sz.x - 1, y))
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= sz.x or p.y >= sz.y:
			continue
		var i := p.y * sz.x + p.x
		if mark[i] == 1 or not _bg(img.get_pixelv(p)):
			continue
		mark[i] = 1
		stack.append(p + Vector2i.RIGHT); stack.append(p + Vector2i.LEFT); stack.append(p + Vector2i.DOWN); stack.append(p + Vector2i.UP)
	# nur was nah am kräftig gefärbten (bzw. beim Nagel: dunklen) Kern liegt, gehört zum Gegenstand
	var core := PackedByteArray()
	core.resize(sz.x * sz.y)
	for y in sz.y:
		for x in sz.x:
			var c := img.get_pixel(x, y)
			core[y * sz.x + x] = 0 if (c.s > 0.3 or (vmin > 0.4 and c.v < 0.4)) else 1
	_drop_specks(core, sz)
	for k in 5:
		var m4 := core.duplicate()
		for y in range(1, sz.y - 1):
			for x in range(1, sz.x - 1):
				var i := y * sz.x + x
				if core[i] == 1 and (core[i - 1] + core[i + 1] + core[i - sz.x] + core[i + sz.x]) < 4:
					m4[i] = 0
		core = m4
	# Löcher im Kern (helles Fell innen) gehören dazu: nur vom Rand erreichbares gilt als außen
	var outside := PackedByteArray()
	outside.resize(sz.x * sz.y)
	var st: Array[int] = []
	for x in sz.x:
		st.append(x); st.append((sz.y - 1) * sz.x + x)
	for y in sz.y:
		st.append(y * sz.x); st.append(y * sz.x + sz.x - 1)
	while not st.is_empty():
		var i: int = st.pop_back()
		if outside[i] == 1 or core[i] == 0:
			continue
		outside[i] = 1
		var x := i % sz.x
		var y := i / sz.x
		if x + 1 < sz.x: st.append(i + 1)
		if x > 0: st.append(i - 1)
		if y + 1 < sz.y: st.append(i + sz.x)
		if y > 0: st.append(i - sz.x)
	for i in core.size():
		if outside[i] == 1:
			mark[i] = 1
	# dünne Schattenlinien weg: Öffnen (2x schrumpfen, Krümel weg, 2x innerhalb des Originals wieder wachsen)
	var orig := mark.duplicate()
	for k in 3:
		var m2 := mark.duplicate()
		for y in range(1, sz.y - 1):
			for x in range(1, sz.x - 1):
				var i := y * sz.x + x
				if mark[i] == 0 and (mark[i - 1] + mark[i + 1] + mark[i - sz.x] + mark[i + sz.x]) > 0:
					m2[i] = 1
		mark = m2
	_drop_specks(mark, sz)
	for k in 4:
		var m3 := mark.duplicate()
		for y in range(1, sz.y - 1):
			for x in range(1, sz.x - 1):
				var i := y * sz.x + x
				if mark[i] == 1 and orig[i] == 0 and (mark[i - 1] + mark[i + 1] + mark[i - sz.x] + mark[i + sz.x]) < 4:
					m3[i] = 0
		mark = m3
	for y in sz.y:
		for x in sz.x:
			if mark[y * sz.x + x] == 1:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:   # Randpixel neben Hintergrund halb durchsichtig (weicher Umriss)
				var n := 0
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2i = Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < sz.x and q.y < sz.y and mark[q.y * sz.x + q.x] == 1:
						n += 1
				if n > 0:
					var c := img.get_pixel(x, y)
					c.a = 1.0 - n * 0.2
					img.set_pixel(x, y, c)
	var r := img.get_used_rect()
	var side := maxi(r.size.x, r.size.y)
	var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
	sq.blit_rect(img, r, Vector2i((side - r.size.x) / 2, (side - r.size.y) / 2))
	return sq


func _save(img: Image, id: String) -> void:
	img.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://assets/icons/%s.png" % id)
	print("ICON ", id)


## Lose Krümel vom Hintergrund (kleine Inseln) auch wegnehmen, nur der Gegenstand bleibt.
func _drop_specks(mark: PackedByteArray, sz: Vector2i) -> void:
	var comp := PackedInt32Array()
	comp.resize(sz.x * sz.y)
	comp.fill(-1)
	var sizes: Array[int] = []
	for start in sz.x * sz.y:
		if mark[start] == 1 or comp[start] >= 0:
			continue
		var id := sizes.size()
		var n := 0
		var st: Array[int] = [start]
		comp[start] = id
		while not st.is_empty():
			var i: int = st.pop_back()
			n += 1
			var x := i % sz.x
			var y := i / sz.x
			for q in [i + 1 if x + 1 < sz.x else -1, i - 1 if x > 0 else -1, i + sz.x if y + 1 < sz.y else -1, i - sz.x if y > 0 else -1]:
				if q >= 0 and mark[q] == 0 and comp[q] < 0:
					comp[q] = id
					st.append(q)
		sizes.append(n)
	var big: int = sizes.max() if not sizes.is_empty() else 0
	for i in comp.size():
		if comp[i] >= 0 and sizes[comp[i]] < big * 0.15:
			mark[i] = 1
