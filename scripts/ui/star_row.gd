class_name StarRow
extends Control
## A row of stars (campaign stage goals, round 2): gold when earned, dim
## outlines when not. `pop` makes the newly earned ones pop in after `delay`.

var got: Array = []
var star_px := 16.0
var gap := 4.0
var col := Color("#ffd166")
var _pop_t: Array = []  # per star: seconds until it pops (-1 = static)
var _t := 0.0


static func make(earned: Array, px: float = 16.0, new_ones: Array = [], delay: float = 0.4) -> StarRow:
	var r := StarRow.new()
	r.got = earned.duplicate()
	r.star_px = px
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.custom_minimum_size = Vector2(earned.size() * (px + r.gap) - r.gap, px)
	for k in earned.size():
		r._pop_t.append(delay + 0.35 * new_ones.find(k) if new_ones.has(k) else -1.0)
	return r


func _process(delta: float) -> void:
	if _pop_t.any(func(v: float) -> bool: return v >= 0.0 and _t < v + 0.4):
		var t0 := _t
		_t += delta
		queue_redraw()
		for k in _pop_t.size():  # round 6: each new star lands with a rising chime
			if _pop_t[k] >= 0.0 and t0 < _pop_t[k] and _t >= _pop_t[k]:
				var sfx := get_node_or_null("/root/Sfx")  # (no autoload names: tool scripts compile this class)
				if sfx != null:
					sfx.play("upgrade", 0.0, 1.0 + 0.18 * k)


func _draw() -> void:
	var x := (size.x - custom_minimum_size.x) / 2.0
	for k in got.size():
		var c := Vector2(x + k * (star_px + gap) + star_px / 2.0, size.y / 2.0)
		var on: bool = got[k]
		var s := 1.0
		if k < _pop_t.size() and _pop_t[k] >= 0.0:
			var t: float = _t - _pop_t[k]
			if t < 0.0:
				on = false
			else:
				s = 1.0 + 0.6 * maxf(0.0, 1.0 - t / 0.35)
		_star(c, star_px * 0.5 * s, on)


func _star(c: Vector2, r: float, on: bool) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(c + Vector2.from_angle(a) * (r if i % 2 == 0 else r * 0.45))
	if on:
		draw_colored_polygon(pts, col)
		pts.append(pts[0])
		draw_polyline(pts, col.darkened(0.45), maxf(1.5, r * 0.14))
	else:
		draw_colored_polygon(pts, Color(0, 0, 0, 0.35))
		pts.append(pts[0])
		draw_polyline(pts, Color(1, 1, 1, 0.35), maxf(1.2, r * 0.1))
