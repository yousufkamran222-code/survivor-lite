class_name ChestShow
extends Control
## The chest on the opening screen: it drops in, rattles (light leaking out of
## the seam), bursts open with rays and a treasure fountain, then throws one
## orb of light at each reward card. A tap skips to the burst. Presentation
## only; the rewards were applied before the screen opened.

signal opened

const DROP_S := 0.32
const RATTLE_S := 1.25  # the lid bursts at this time
const ATLAS := WorldView.CHEST_ATLAS
const SKIP_GRACE_S := 0.25  # a finger already tapping DASH shouldn't skip it

var color := Color("#ffd166")
var rich := false  # 3 items or an evolution: more of everything
var t := 0.0
var is_open := false
var _tex: Texture2D
var _rays: Texture2D
var _landed := false
var _rattling := false
var _open_t := 0.0
var _sparks: Array = []  # [pos, vel, life, max, radius, colour]
var _orbs: Array = []  # [from, to, t, colour] (local coordinates)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_tex = load(ATLAS)
	_rays = load("res://assets/processed/overhaul/chest_rays.png")


func skip() -> void:
	if not is_open and t >= SKIP_GRACE_S:
		t = RATTLE_S


## The chest's mouth, where the light comes from.
func mouth() -> Vector2:
	return Vector2(size.x / 2.0, size.y * 0.56)


## Sends an orb from the mouth to a point (global); it lands after ORB_S.
const ORB_S := 0.26


func launch(to_global: Vector2, col: Color) -> void:
	_orbs.append([mouth(), to_global - global_position, 0.0, col])
	_spray(mouth(), 10, col, 260.0)


func _spray(at: Vector2, n: int, col: Color, power: float) -> void:
	for k in n:
		var a := -PI / 2.0 + randf_range(-1.25, 1.25)
		var life := randf_range(0.6, 1.2)
		var c := col if randf() < 0.6 else Color.WHITE
		_sparks.append([at + Vector2(randf_range(-50, 50), 0), Vector2.from_angle(a) * power * randf_range(0.5, 1.5), life, life, randf_range(4.0, 9.0), c])


func _process(delta: float) -> void:
	t += delta
	if not _landed and t >= DROP_S:
		_landed = true
		Sfx.play("chest_land", 0.04)
		Sfx.vibrate(30)
	if _landed and not _rattling and t >= DROP_S + 0.08 and t < RATTLE_S - 0.3:
		_rattling = true
		Sfx.play("chest_rattle", 0.0)
	if not is_open and t >= RATTLE_S:
		is_open = true
		_landed = true
		Sfx.play("chest_burst", 0.0)
		Sfx.vibrate(120)
		_spray(mouth(), 70 if rich else 40, color, 620.0)
		opened.emit()
	if is_open:
		_open_t += delta
		if randf() < delta * (14.0 if rich else 8.0):
			_spray(mouth(), 1, color, 220.0)
	for q in _sparks:
		var v: Vector2 = q[1]
		v.y += 620.0 * delta
		v *= exp(-1.2 * delta)
		q[1] = v
		q[0] = q[0] + v * delta
		q[2] = float(q[2]) - delta
	_sparks = _sparks.filter(func(q: Array) -> bool: return q[2] > 0.0)
	for o in _orbs:
		o[2] = float(o[2]) + delta
	_orbs = _orbs.filter(func(o: Array) -> bool: return o[2] < ORB_S)
	queue_redraw()


func _draw() -> void:
	if _tex == null:
		return
	var m := mouth()
	var side := minf(size.y * 0.98, 300.0)
	var base := Vector2(size.x / 2.0, size.y * 0.94)  # where the chest stands
	# Light rays: faint and growing while it rattles, full once open.
	var glow := 0.0
	if is_open:
		glow = minf(1.0, _open_t / 0.15)
	elif t > DROP_S:
		glow = 0.3 * pow(clampf((t - DROP_S) / (RATTLE_S - DROP_S), 0.0, 1.0), 2.0)
	if glow > 0.0:
		var reach := side * (1.7 if rich else 1.35) * (0.7 + 0.3 * glow)
		for k in (2 if rich else 1):  # a second set turning the other way for a big one
			draw_set_transform(m, t * (0.55 if k == 0 else -0.35), Vector2.ONE)
			draw_texture_rect(_rays, Rect2(-reach, -reach, reach * 2.0, reach * 2.0), false, Color(color if k == 0 else Color.WHITE, 0.4 * glow))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for k in 3:
			var r := side * (0.5 - 0.12 * k)
			draw_circle(m, r, Color(color, 0.07 * glow))
	# Shadow on the floor.
	draw_set_transform(base, 0.0, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, side * 0.4, Color(0, 0, 0, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# The chest: falling, squashing, shaking.
	var offset := Vector2.ZERO
	var stretch := Vector2.ONE
	var tilt := 0.0
	if t < DROP_S:
		var k := t / DROP_S
		offset.y = -side * 1.4 * (1.0 - k * k)
		stretch = Vector2(0.9, 1.12)
	else:
		var since := t - DROP_S
		var squash := 0.22 * exp(-since * 9.0) * cos(since * 26.0)
		stretch = Vector2(1.0 + squash, 1.0 - squash)
		if not is_open:
			var k := clampf(since / (RATTLE_S - DROP_S), 0.0, 1.0)
			tilt = sin(since * (26.0 + 30.0 * k)) * 0.11 * k * k
			offset.y -= absf(sin(since * 17.0)) * 14.0 * k * k
			stretch *= 1.0 + 0.06 * k * k
		else:
			var pop := exp(-_open_t * 7.0) * cos(_open_t * 22.0)
			stretch *= Vector2(1.0 + 0.2 * pop, 1.0 - 0.2 * pop)
	draw_set_transform(base + offset, tilt, stretch)
	var at := Rect2(-side / 2.0, -side * 214.0 / 256.0, side, side)  # the art's floor line is y 214 of 256
	if not is_open:
		draw_texture_rect_region(_tex, at, Rect2(0, 0, 256, 256))
		# Light leaking from the seam as it winds up.
		var k := clampf((t - DROP_S) / (RATTLE_S - DROP_S), 0.0, 1.0)
		if k > 0.25:
			var seam := at.position.y + side * 131.0 / 256.0
			var w := side * 0.36 * (k - 0.25) / 0.75
			draw_line(Vector2(-w, seam), Vector2(w, seam), Color(1.0, 0.95, 0.7, k), 4.0 + 6.0 * k)
			draw_line(Vector2(-w * 1.15, seam), Vector2(w * 1.15, seam), Color(color, 0.45 * k), 14.0 + 10.0 * k)
	else:
		draw_texture_rect_region(_tex, at, Rect2(256, 0, 256, 256))
		# The lid: thrown up and back, then hanging there.
		var k := minf(1.0, _open_t / 0.28)
		var lift := side * (0.3 * (1.0 - pow(1.0 - k, 3.0)) + 0.015 * sin(t * 3.0))
		var lid_c := base + offset + Vector2(side * 0.06 * k, at.position.y + side * 92.0 / 256.0 - lift)
		draw_set_transform(lid_c, 0.16 * k, Vector2.ONE)
		draw_texture_rect_region(_tex, Rect2(-side / 2.0, -side * 92.0 / 256.0, side, side), Rect2(0, 256, 256, 256))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for q in _sparks:
		var f: float = q[2] / q[3]
		var p: Vector2 = q[0]
		var r: float = q[4] * (0.35 + 0.65 * f)
		var c := Color(q[5], minf(1.0, f * 2.0))
		draw_texture_rect_region(_tex, Rect2(p - Vector2(r, r) * 1.8, Vector2(r, r) * 3.6), Rect2(384, 256, 128, 128), c)  # glints: one batch
	for o in _orbs:
		var k: float = o[2] / ORB_S
		var from: Vector2 = o[0]
		var to: Vector2 = o[1]
		var c: Color = o[3]
		for n in 6:
			var kk := maxf(0.0, k - n * 0.05)
			var mid := from.lerp(to, 0.35) + Vector2(0, -150)
			var p := from.lerp(mid, kk).lerp(mid.lerp(to, kk), kk)
			draw_circle(p, 17.0 - 2.4 * n, Color(c if n > 0 else Color.WHITE, 0.95 - 0.14 * n))
	# A white flash on the burst.
	if is_open and _open_t < 0.22:
		draw_circle(m, side * (0.35 + 2.4 * _open_t), Color(1, 1, 0.92, 0.75 * (1.0 - _open_t / 0.22)))
