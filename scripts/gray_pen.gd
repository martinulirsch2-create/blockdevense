extends RefCounted
## Zeichnet auf ein Control wie dieses selbst, aber leicht ausgegraut (erledigte Orte auf der Karte).

var v: Control


func _init(to: Control) -> void:
	v = to


func _g(c: Color) -> Color:
	var l := c.get_luminance()
	return Color(lerpf(c.r, l, 0.85) * 0.72, lerpf(c.g, l, 0.85) * 0.72, lerpf(c.b, l, 0.85) * 0.74, c.a * 0.6)


func draw_rect(r: Rect2, c: Color, filled := true, w := -1.0) -> void:
	v.draw_rect(r, _g(c), filled, w)


func draw_colored_polygon(p: PackedVector2Array, c: Color) -> void:
	v.draw_colored_polygon(p, _g(c))


func draw_line(a: Vector2, b: Vector2, c: Color, w := -1.0) -> void:
	v.draw_line(a, b, _g(c), w)


func draw_polyline(p: PackedVector2Array, c: Color, w := -1.0) -> void:
	v.draw_polyline(p, _g(c), w)


func draw_circle(p: Vector2, r: float, c: Color) -> void:
	v.draw_circle(p, r, _g(c))


func draw_arc(p: Vector2, r: float, a0: float, a1: float, n: int, c: Color, w := -1.0) -> void:
	v.draw_arc(p, r, a0, a1, n, _g(c), w)
