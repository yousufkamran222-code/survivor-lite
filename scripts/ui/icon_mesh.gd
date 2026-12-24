class_name IconMesh
extends RefCounted
## Builds one icon as a single triangle list: chunky shapes with an ink
## outline, a top-to-bottom shade and feathered (anti-aliased) edges. One icon
## is one draw call, and no image files are needed.

const INK := Color("#1b0f30")
const FEATHER := 0.9  # px

var k := 24.0  # glyph radius in px: shapes are given in units of it
var ow := 2.0  # outline width in px
var tint := Color.WHITE  # the caller's colour
var muted := false  # locked / unavailable: everything in shades of `tint`
var points := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()


# ------------------------------------------------------------------ shapes
# Positions and sizes are in glyph units (x right, y down, about -1..1).

func poly(pts: Array, col: Color, outline: bool = true) -> void:
	var p := PackedVector2Array()
	for v: Vector2 in pts:
		p.append(v * k)
	_shape(p, col, outline, true)


func oval(c: Vector2, rx: float, ry: float, col: Color, outline: bool = true, rot: float = 0.0) -> void:
	_shape(_oval_px(c * k, rx * k, ry * k, rot), col, outline, true)


func dot(c: Vector2, r: float, col: Color, outline: bool = true) -> void:
	oval(c, r, r, col, outline)


## A flat detail on top of another shape: no outline, no shading.
func mark(c: Vector2, r: float, col: Color, ry: float = -1.0, rot: float = 0.0) -> void:
	_shape(_oval_px(c * k, r * k, (r if ry < 0.0 else ry) * k, rot), col, false, false)


## A white shine on the top-left of a shape.
func gloss(c: Vector2, rx: float, ry: float, a: float = 0.55, rot: float = -0.6) -> void:
	_shape(_oval_px(c * k, rx * k, ry * k, rot), Color(1, 1, 1, a), false, false)


## A thick round-capped line through `pts`.
func line(pts: Array, width: float, col: Color, outline: bool = true) -> void:
	var p := PackedVector2Array()
	for v: Vector2 in pts:
		p.append(v * k)
	_line_px(p, width * k, col, outline)


func arc(c: Vector2, r: float, a0: float, a1: float, width: float, col: Color, outline: bool = true) -> void:
	var p := PackedVector2Array()
	var n := maxi(4, int(absf(a1 - a0) * 8.0))
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		p.append((c + Vector2(cos(a), sin(a)) * r) * k)
	_line_px(p, width * k, col, outline)


## A closed ring.
func ring(c: Vector2, r: float, width: float, col: Color, outline: bool = true) -> void:
	var r0 := (r - width / 2.0) * k
	var r1 := (r + width / 2.0) * k
	if outline:
		_annulus(c * k, r0 - ow, r1 + ow, _tone(INK), _tone(INK))
	var top := _tone(col.lightened(0.2))
	var bot := _tone(col.darkened(0.22))
	_annulus(c * k, r0, r1, top, bot)


func star(c: Vector2, r_out: float, r_in: float, n: int, col: Color, outline: bool = true, rot: float = -PI / 2.0) -> void:
	var p := PackedVector2Array()
	for i in n * 2:
		var a := rot + PI * i / n
		p.append((c + Vector2(cos(a), sin(a)) * (r_out if i % 2 == 0 else r_in)) * k)
	_shape(p, col, outline, true)


## A rounded rectangle.
func box(r: Rect2, radius: float, col: Color, outline: bool = true) -> void:
	var p := PackedVector2Array()
	var rad := minf(radius, minf(r.size.x, r.size.y) / 2.0 - 0.001)
	var corners := [r.position + Vector2(r.size.x - rad, rad), r.end - Vector2(rad, rad), r.position + Vector2(rad, r.size.y - rad), r.position + Vector2(rad, rad)]
	for q in 4:
		for i in 4:
			var a := -PI / 2.0 + q * PI / 2.0 + i * PI / 6.0
			p.append((corners[q] + Vector2(cos(a), sin(a)) * rad) * k)
	_shape(p, col, outline, true)


# ----------------------------------------------------------------- building

func _tone(c: Color) -> Color:
	if muted:
		var l := 0.35 + 0.65 * c.get_luminance()
		return Color.from_hsv(tint.h, tint.s, tint.v * l, c.a * tint.a)
	return Color(c.r, c.g, c.b, c.a * tint.a)


static func _oval_px(c: Vector2, rx: float, ry: float, rot: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	var n := clampi(int(maxf(rx, ry) * 0.9) + 10, 12, 40)
	for i in n:
		var a := TAU * i / n
		p.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	return p


func _line_px(p: PackedVector2Array, width: float, col: Color, outline: bool) -> void:
	for q: PackedVector2Array in Geometry2D.offset_polyline(p, width / 2.0, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
		if not Geometry2D.is_polygon_clockwise(q):  # the other winding is a hole
			_shape(q, col, outline, true)


func _shape(p: PackedVector2Array, col: Color, outline: bool, shade: bool) -> void:
	if p.size() < 3:
		return
	if outline:
		var best := PackedVector2Array()
		var area := 0.0
		for q: PackedVector2Array in Geometry2D.offset_polygon(p, ow, Geometry2D.JOIN_ROUND):
			var a := _area(q)
			if absf(a) > area:
				area = absf(a)
				best = q
		if not best.is_empty():
			_fill(best, _tone(INK), _tone(INK))
	if shade:
		_fill(p, _tone(col.lightened(0.2)), _tone(col.darkened(0.24)))
	else:
		_fill(p, _tone(col), _tone(col))


static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		s += a.x * b.y - b.x * a.y
	return s / 2.0


## Triangulated polygon with a vertical gradient and a soft edge.
func _fill(p: PackedVector2Array, top: Color, bottom: Color) -> void:
	var tri := Geometry2D.triangulate_polygon(p)
	if tri.is_empty():
		return
	var y0 := p[0].y
	var y1 := p[0].y
	for v in p:
		y0 = minf(y0, v.y)
		y1 = maxf(y1, v.y)
	var span := maxf(y1 - y0, 0.001)
	var base := points.size()
	var n := p.size()
	var out := 1.0 if _area(p) > 0.0 else -1.0
	for v in p:
		points.append(v)
		colors.append(top.lerp(bottom, (v.y - y0) / span))
	for i in n:  # the feather ring: same colour, fading to clear
		var prev := (p[i] - p[(i + n - 1) % n]).normalized()
		var next := (p[(i + 1) % n] - p[i]).normalized()
		var n0 := Vector2(prev.y, -prev.x) * out
		var n1 := Vector2(next.y, -next.x) * out
		var m := n0 + n1
		var len2 := m.length_squared()
		var push := n1 if len2 < 0.2 else m * (2.0 / len2)
		points.append(p[i] + push.limit_length(2.0) * FEATHER)
		colors.append(Color(colors[base + i], 0.0))
	for t in tri:
		indices.append(base + t)
	for i in n:
		var j := (i + 1) % n
		indices.append_array([base + i, base + j, base + n + j, base + i, base + n + j, base + n + i])


## The area between two circles (a closed ring can't be one simple polygon).
func _annulus(c: Vector2, r0: float, r1: float, top: Color, bottom: Color) -> void:
	var n := clampi(int(r1 * 0.9) + 14, 16, 48)
	var base := points.size()
	var radii := [maxf(r0 - FEATHER, 0.0), maxf(r0, 0.0), r1, r1 + FEATHER]
	for i in n:
		var d := Vector2(cos(TAU * i / n), sin(TAU * i / n))
		for q in 4:
			var v: Vector2 = c + d * radii[q]
			var col := top.lerp(bottom, clampf((v.y - c.y) / maxf(r1, 0.001) * 0.5 + 0.5, 0.0, 1.0))
			points.append(v)
			colors.append(Color(col, 0.0) if q == 0 or q == 3 else col)
	for i in n:
		var a := base + i * 4
		var b := base + ((i + 1) % n) * 4
		for q in 3:
			indices.append_array([a + q, a + q + 1, b + q + 1, a + q, b + q + 1, b + q])
