class_name Frenzy
extends RefCounted
## Prototype B "Frenzy Cabinet": the arcade look's shared colours, shapes and
## motion (overhaul builds only). Presentation only; no shaders, and nothing
## covers the whole screen.

const INK := Color("#0b0414")
const PANEL := Color("#160a2c")
const YELLOW := Color("#ffe14a")
const PINK := Color("#ff2e88")
const CYAN := Color("#22f0ff")


## A slanted slab (parallelogram): `skew` px of lean, top edge shifted right.
static func slant(ci: CanvasItem, r: Rect2, skew: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([
		r.position + Vector2(skew, 0), Vector2(r.end.x + skew, r.position.y),
		Vector2(r.end.x - skew, r.end.y), Vector2(r.position.x - skew, r.end.y)]), col)


## A chunky slanted plate: drop shadow, coloured border, dark face.
static func plate(ci: CanvasItem, r: Rect2, skew: float, edge: Color, bw: float = 5.0, face: Color = PANEL) -> void:
	slant(ci, Rect2(r.position + Vector2(5, 7), r.size), skew, Color(0, 0, 0, 0.45 * edge.a))
	slant(ci, r.grow(3.0), skew, Color(INK, edge.a))
	slant(ci, r, skew, edge)
	slant(ci, r.grow(-bw), skew, Color(face, face.a * edge.a))


## Scale a control in from `from` with an overshoot (a slam). Only the scale
## and alpha move, so it is safe inside containers.
static func slam(c: Control, delay: float, from: float = 2.4, dur: float = 0.24) -> void:
	c.resized.connect(func() -> void: c.pivot_offset = c.size / 2.0)
	c.pivot_offset = c.size / 2.0
	c.modulate.a = 0.0
	var tw := c.create_tween()
	tw.tween_interval(maxf(delay, 0.001))
	tw.tween_callback(func() -> void:
		c.pivot_offset = c.size / 2.0
		c.modulate.a = 1.0
		c.scale = Vector2(from, from))
	tw.tween_property(c, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Slowly turning sunburst rays behind a headline or the menu hero.
class Burst extends Control:
	var color := Color("#ffe14a")
	var radius := 300.0
	var rays := 14
	var alpha := 0.16
	var speed := 0.12
	var _t := 0.0

	static func behind(parent: Control, col: Color, r: float, a: float = 0.16) -> Burst:
		var b := Burst.new()
		b.color = col
		b.radius = r
		b.alpha = a
		b.show_behind_parent = true
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent.add_child(b)
		return b

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			_t += delta
			queue_redraw()

	func _draw() -> void:
		Frenzy.rays_at(self, size / 2.0, radius, rays, _t * speed, Color(color, alpha))


static func rays_at(ci: CanvasItem, c: Vector2, r: float, n: int, turn: float, col: Color) -> void:
	var half := PI / n * 0.5
	var clear := Color(col, 0.0)
	for i in n:
		var a := turn + TAU * i / n
		ci.draw_primitive(PackedVector2Array([c, c + Vector2.from_angle(a - half) * r, c + Vector2.from_angle(a + half) * r]),
			PackedColorArray([col, clear, clear]), PackedVector2Array())


## Marquee light bulbs around a control's edge, chasing slowly (each bulb
## changes twice a second: lively, never a flash).
class Bulbs extends Control:
	var gap := 34.0
	var grow := 8.0
	var _t := 0.0
	var _step := -1

	static func around(parent: Control, grow_px: float = 8.0) -> Bulbs:
		var b := Bulbs.new()
		b.grow = grow_px
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		parent.add_child(b)
		return b

	func _process(delta: float) -> void:
		_t += delta
		var s := int(_t * 6.0)
		if s != _step and is_visible_in_tree():
			_step = s
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size).grow(grow)
		var nx := maxi(2, int(r.size.x / gap))
		var ny := maxi(1, int(r.size.y / gap))
		var pts: Array[Vector2] = []
		for i in nx:
			pts.append(r.position + Vector2(r.size.x * i / nx, 0))
		for i in ny:
			pts.append(Vector2(r.end.x, r.position.y + r.size.y * i / ny))
		for i in nx:
			pts.append(r.end - Vector2(r.size.x * i / nx, 0))
		for i in ny:
			pts.append(Vector2(r.position.x, r.end.y - r.size.y * i / ny))
		var tex := ShapeTextures.disc_shared(256)
		for i in pts.size():
			var on := posmod(i - _step, 3) == 0
			var rad := 7.0 if on else 5.0
			draw_texture_rect(tex, Rect2(pts[i] - Vector2(rad + 2, rad + 2), Vector2(rad + 2, rad + 2) * 2.0), false, Frenzy.INK)
			draw_texture_rect(tex, Rect2(pts[i] - Vector2(rad, rad), Vector2(rad, rad) * 2.0), false, Color("#fff6b0") if on else Color("#c4742a"))
