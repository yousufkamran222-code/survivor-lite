class_name Strokes
## Thin arcs and lines for things redrawn every frame. draw_arc and
## draw_polyline build a new GPU vertex buffer and a draw call each time,
## which costs a phone's browser dearly; draw_multiline becomes plain quads
## the renderer merges. Same arguments as draw_arc / draw_polyline. Wide
## strokes keep the old path (separate quads would show gaps at the corners).

const MAX_W := 8.0

static var _circles := {}


static func _circle(n: int) -> PackedVector2Array:
	var pts: PackedVector2Array = _circles.get(n, PackedVector2Array())
	if pts.is_empty():
		pts.resize(n * 2)
		for i in n:
			pts[i * 2] = Vector2(cos(TAU * i / n), sin(TAU * i / n))
			pts[i * 2 + 1] = Vector2(cos(TAU * (i + 1) / n), sin(TAU * (i + 1) / n))
		_circles[n] = pts
	return pts


static func arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, points: int, col: Color, w: float) -> void:
	if w > MAX_W or w <= 0.0 or points < 3:
		ci.draw_arc(c, r, a0, a1, points, col, w)
		return
	var n := points - 1
	if absf(a1 - a0 - TAU) < 0.001:  # a full circle: a cached unit one, scaled and moved by the engine (no script loop)
		ci.draw_multiline(Transform2D(Vector2(r, 0.0), Vector2(0.0, r), c) * _circle(n), col, w)
		return
	var pts := PackedVector2Array()
	pts.resize(n * 2)
	var step := (a1 - a0) / n
	var prev := c + Vector2(cos(a0), sin(a0)) * r
	for i in n:
		var a := a0 + step * (i + 1)
		var next := c + Vector2(cos(a), sin(a)) * r
		pts[i * 2] = prev
		pts[i * 2 + 1] = next
		prev = next
	ci.draw_multiline(pts, col, w)


static func polyline(ci: CanvasItem, line: PackedVector2Array, col: Color, w: float) -> void:
	if w > MAX_W or w <= 0.0 or line.size() < 2:
		ci.draw_polyline(line, col, w)
		return
	var pts := PackedVector2Array()
	pts.resize((line.size() - 1) * 2)
	for i in line.size() - 1:
		pts[i * 2] = line[i]
		pts[i * 2 + 1] = line[i + 1]
	ci.draw_multiline(pts, col, w)
