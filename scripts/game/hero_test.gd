class_name HeroTest
extends RefCounted
## TEMPORARY (2026-12-23): player cell designs for the playtest, so Yousuf can
## switch between them in a run and pick one. A test skin is a cosmetics.json
## skin with look.hero = one of the ids below; `balance.hero_test` turns the
## quick switch on. Once he has picked: keep the winner, delete the rest, this
## file's unused branches and the flag. Presentation only.
##
## Every design turns through all directions: `ang` is the eased heading
## (rotate_toward) and `head` the eased heading vector (shorter mid-reversal).

const INK := Color("#100a22")
const WHITE := Color("#f0f6ff")
const SHADE := Color("#bed0ec")
const CYAN := Color("#5ce1e6")
const RED := Color("#ff3d5e")


static func id_of(skin: Dictionary) -> String:
	var h := str(skin.get("hero", ""))
	return "" if h == "cover" else h


## Draws one design at `p` with body radius `r`. `pose`: head (Vector2),
## ang (float), look (Vector2), speed (0..1), chomp (0..1), t (seconds),
## tint (Color), scale (Vector2: squash along the movement), dash (bool),
## rim (0..1: the find-me outline on a busy screen).
## Leaves the canvas transform reset.
static func draw(ci: CanvasItem, p: Vector2, r: float, skin: Dictionary, pose: Dictionary) -> void:
	var d := {
		"ci": ci, "p": p, "r": r, "rot": 0.0,
		"head": pose.get("head", Vector2.RIGHT), "ang": float(pose.get("ang", 0.0)),
		"look": pose.get("look", Vector2.RIGHT), "speed": float(pose.get("speed", 0.0)),
		"chomp": float(pose.get("chomp", 0.0)), "t": float(pose.get("t", 0.0)),
		"tint": pose.get("tint", Color.WHITE), "disc": ShapeTextures.disc_shared(256),
		"rim": float(pose.get("rim", 0.0)), "dash": bool(pose.get("dash", false)),
		"scale": pose.get("scale", Vector2.ONE),
	}
	var id := id_of(skin)
	_frame(d, 0.0)
	if d.rim > 0.0 and id != "amoeba":  # (the amoeba outlines its own shape)
		Strokes.arc(ci, Vector2.ZERO, r * 1.22, 0, TAU, 32, Color(0.02, 0.02, 0.08, 0.45 * float(d.rim)), 8.0)
		Strokes.arc(ci, Vector2.ZERO, r * 1.22, 0, TAU, 32, Color(1, 1, 1, 0.55 * float(d.rim)), 3.0)
	match id:
		"visor":
			_visor(d)
		"bandana":
			_bandana(d)
		"chomper":
			_chomper(d)
		"mitts":
			_mitts(d)
		"amoeba":
			_amoeba(d)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ----------------------------------------------------------------- helpers

## The canvas frame at the cell, turned by `rot` (0 = upright).
static func _frame(d: Dictionary, rot: float) -> void:
	d.rot = rot
	(d.ci as CanvasItem).draw_set_transform(d.p, rot, d.scale)


static func _c(d: Dictionary, c: Color) -> Color:
	return c * (d.tint as Color)


static func _disc(d: Dictionary, at: Vector2, rr: float, col: Color) -> void:
	(d.ci as CanvasItem).draw_texture_rect(d.disc, Rect2(at - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, _c(d, col))


## Screen-space light (from the top left) in the current frame.
static func _light(d: Dictionary) -> Vector2:
	return Vector2(-0.6, -0.8).rotated(-float(d.rot))


## The white ball: ink outline, shaded rim, lit face.
static func _ball(d: Dictionary, at: Vector2 = Vector2.ZERO, rr: float = -1.0) -> void:
	var r: float = d.r if rr < 0.0 else rr
	_disc(d, at, r + float(d.r) * 0.09, INK)
	_disc(d, at, r, SHADE)
	_disc(d, at + _light(d) * r * 0.09, r * 0.88, WHITE)


static func _poly(d: Dictionary, pts: PackedVector2Array, fill: Color, ink_w: float = 0.09) -> void:
	var ci: CanvasItem = d.ci
	ci.draw_colored_polygon(pts, _c(d, fill))
	if ink_w > 0.0:
		var loop := pts.duplicate()
		loop.append(pts[0])
		loop.append(pts[1])
		ci.draw_polyline(loop, _c(d, INK), float(d.r) * ink_w, true)


## The find-me outline for a design that is not round.
static func _halo(d: Dictionary, pts: PackedVector2Array) -> void:
	if float(d.rim) <= 0.0:
		return
	var loop := pts.duplicate()
	loop.append(pts[0])
	loop.append(pts[1])
	(d.ci as CanvasItem).draw_polyline(loop, Color(0.02, 0.02, 0.08, 0.45 * float(d.rim)), float(d.r) * 0.4, true)
	(d.ci as CanvasItem).draw_polyline(loop, Color(1, 1, 1, 0.55 * float(d.rim)), float(d.r) * 0.22, true)


static func _line(d: Dictionary, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	(d.ci as CanvasItem).draw_line(a, b, _c(d, col), w, true)


static func _capsule(d: Dictionary, c: Vector2, half: float, rr: float, col: Color) -> void:
	_disc(d, c - Vector2(half, 0), rr, col)
	_disc(d, c + Vector2(half, 0), rr, col)
	(d.ci as CanvasItem).draw_rect(Rect2(c - Vector2(half, rr * 0.985), Vector2(half * 2.0, rr * 1.97)), _c(d, col))


static func _eye(d: Dictionary, at: Vector2, er: float) -> void:
	_disc(d, at, er * 1.24, INK)
	_disc(d, at, er, Color.WHITE)
	var pc := at + (d.look as Vector2) * er * 0.38
	_disc(d, pc, er * 0.58, INK)
	_disc(d, pc + _light(d) * er * 0.26, er * 0.2, Color.WHITE)


## Two eyes side by side (never stacked), sliding with the heading; the one
## turning away gets a little smaller. Brows lowered toward the middle.
static func _face_eyes(d: Dictionary, c: Vector2, gap: float, er: float, brow: float) -> void:
	var head: Vector2 = d.head
	var r: float = d.r
	for side: float in [-1.0, 1.0]:
		var k := 1.0 - 0.14 * maxf(0.0, side * head.x)
		var at := c + Vector2(side * gap, 0) * r
		_eye(d, at, er * r * k)
		if brow > 0.0:
			_line(d, at + Vector2(side * er * 1.2, -er * 1.6) * r * k, at + Vector2(-side * er, -er * 0.95) * r * k, INK, brow * r)


## A D-shaped mouth: flat top, round bottom, teeth and tongue.
static func _mouth(d: Dictionary, c: Vector2, w: float, h: float, top_teeth: int, low_teeth: int) -> void:
	var pts := PackedVector2Array()
	var n := 16
	for i in n + 1:  # the bottom curve, right corner to left
		var a := PI * i / n
		pts.append(c + Vector2(cos(a) * w * 0.5, sin(a) * h))
	_poly(d, pts, Color("#2a0820"), 0.0)
	if h > w * 0.2:
		_disc(d, c + Vector2(0, h * 0.68), minf(w * 0.2, h * 0.3), Color("#ff6f96"))
	var tw := w * 0.82 / maxi(top_teeth, 1)
	var th := minf(h * 0.36, float(d.r) * 0.22)
	for i in top_teeth:
		var x := c.x - w * 0.41 + tw * i
		(d.ci as CanvasItem).draw_rect(Rect2(x + tw * 0.06, c.y, tw * 0.88, th), _c(d, Color.WHITE))
	for i in low_teeth:
		var x := c.x + (i - (low_teeth - 1) * 0.5) * w * 0.26
		var y := c.y + h * 0.92
		_poly(d, PackedVector2Array([Vector2(x - w * 0.09, y), Vector2(x, y - th), Vector2(x + w * 0.09, y)]), Color.WHITE, 0.0)
	var loop := pts.duplicate()
	loop.append(pts[0])
	loop.append(pts[1])
	(d.ci as CanvasItem).draw_polyline(loop, _c(d, INK), float(d.r) * 0.09, true)


## Two bumps trailing behind, at the back of the ball (show the heading).
static func _rear_bumps(d: Dictionary, rr: float) -> void:
	for side: float in [-1.0, 1.0]:
		_ball(d, Vector2.from_angle(float(d.ang) + side * 2.6) * float(d.r), float(d.r) * rr)


# ----------------------------------------------------------------- designs

## Visor: an armoured cell; a dark wraparound visor with two angry glowing
## eyes slides to where it heads.
static func _visor(d: Dictionary) -> void:
	var r: float = d.r
	var head: Vector2 = d.head
	_ball(d)
	var vc := Vector2(head.x * 0.24, -0.06 + head.y * 0.36) * r
	var half := r * (0.38 - 0.05 * absf(head.x))
	var h := r * 0.37
	_capsule(d, vc, half, h * 1.28, INK)
	_capsule(d, vc, half, h, Color("#22305c"))
	var slit := vc + Vector2(head.x * 0.1, head.y * 0.06) * r
	var open := 1.0 + 0.5 * float(d.chomp)
	for side: float in [-1.0, 1.0]:
		var at := slit + Vector2(side * 0.25, 0) * r
		_disc(d, at, r * 0.25, Color(CYAN, 0.12))
		var eye := PackedVector2Array()
		for v: Vector2 in [Vector2(0.14, -0.13), Vector2(-0.13, -0.01), Vector2(-0.11, 0.1), Vector2(0.11, 0.08)]:
			eye.append(at + Vector2(v.x * side, v.y * open) * r * 1.45)
		_poly(d, eye, CYAN.lightened(0.25), 0.0)


## Bandana: an action hero; red headband with tails that stream behind.
static func _bandana(d: Dictionary) -> void:
	var r: float = d.r
	var head: Vector2 = d.head
	var back := -Vector2.from_angle(float(d.ang))  # (eased, so the tails never jump)
	var up := maxf(0.0, -back.y)  # tails standing above the head: splay them, shorter (not rabbit ears)
	var knot := back * r * 0.85 + Vector2(0, -0.42 * r)
	for side: float in [-1.0, 1.0]:  # tails, always behind the ball
		var pts := PackedVector2Array()
		var dir := back.rotated(side * (0.3 + 0.45 * up))
		var n := 8
		var length := r * (1.1 + 0.55 * float(d.speed)) * (1.0 - 0.25 * up)
		for i in n + 1:
			var f := float(i) / n
			var wave := sin(float(d.t) * (7.0 + 9.0 * float(d.speed)) - f * 5.0 + side) * r * 0.16 * f
			pts.append(knot + dir * length * f + dir.orthogonal() * wave)
		(d.ci as CanvasItem).draw_polyline(pts, _c(d, INK), r * 0.4, true)
		(d.ci as CanvasItem).draw_polyline(pts, _c(d, RED), r * 0.24, true)
	_ball(d)
	# The band across the brow, following the round of the ball.
	var y := (-0.47 + head.y * 0.08) * r
	var band := PackedVector2Array()
	var half := 0.19 * r
	var n := 10
	for i in n + 1:  # top edge, left to right
		var x := lerpf(-1.0, 1.0, float(i) / n)
		var yy := y - half
		var w := sqrt(maxf(r * r - yy * yy, 0.0))
		band.append(Vector2(x * w, yy + (1.0 - x * x) * r * 0.08))
	for i in n + 1:  # bottom edge, right to left
		var x := lerpf(1.0, -1.0, float(i) / n)
		var yy := y + half
		var w := sqrt(maxf(r * r - yy * yy, 0.0))
		band.append(Vector2(x * w, yy + (1.0 - x * x) * r * 0.08))
	_poly(d, band, RED, 0.08)
	_disc(d, Vector2(head.x * 0.5 * r, y + r * 0.07), r * 0.09, Color.WHITE)  # emblem
	_face_eyes(d, Vector2(head.x * 0.34, 0.08 + head.y * 0.24) * r, 0.31, 0.25, 0.11)
	_mouth(d, Vector2(head.x * 0.4, 0.47 + head.y * 0.18) * r, r * 0.8, r * (0.25 + 0.22 * float(d.chomp)), 1, 0)


## Chomper: a big-mouthed eater. Eyes bulge over the top, a mouth full of
## teeth leans where it heads and munches as it moves.
static func _chomper(d: Dictionary) -> void:
	var r: float = d.r
	var head: Vector2 = d.head
	_rear_bumps(d, 0.28)
	var eyes := Vector2(head.x * 0.28, -0.74 + head.y * 0.2) * r
	for side: float in [-1.0, 1.0]:
		_disc(d, eyes + Vector2(side * 0.37, 0) * r, r * 0.4, INK)
	_ball(d)
	for side: float in [-1.0, 1.0]:
		_disc(d, eyes + Vector2(side * 0.37, 0) * r, r * 0.33, WHITE)
	_face_eyes(d, eyes, 0.37, 0.28, 0.15)
	var munch := 0.5 + 0.18 * absf(sin(float(d.t) * (5.0 + 6.0 * float(d.speed)))) * float(d.speed)
	var h := lerpf(munch, 0.9, float(d.chomp))
	var w := 1.2 + 0.1 * float(d.chomp)
	_mouth(d, Vector2(head.x * 0.36, 0.02 + head.y * 0.22 - 0.2 * float(d.chomp)) * r, r * w, r * h, 3, 2)


## Two fists on thick pseudopod arms, out in front. `behind` picks which pass.
static func _fists(d: Dictionary, behind: bool) -> void:
	var r: float = d.r
	var t: float = d.t
	var spread := 0.72
	if d.dash:
		spread = 1.25
	spread += 0.34 * maxf(0.0, sin(float(d.ang)))  # moving down: keep them off the face
	spread = lerpf(spread, 0.24, float(d.chomp))  # clap on a swallow
	for side: float in [-1.0, 1.0]:
		var a := float(d.ang) + side * spread
		var up := maxf(0.0, -sin(float(d.ang)))  # moving up: further out, so the arms show
		var dist := 1.34 + 0.2 * up + 0.26 * sin(t * 12.0 + (0.0 if side < 0.0 else PI)) * float(d.speed)
		var dir := Vector2.from_angle(a)
		if (dir.y < -0.25) != behind:
			continue
		var at := dir * r * dist
		_line(d, dir * r * 0.96, at, INK, r * 0.5)
		_line(d, dir * r * 0.9, at, SHADE, r * 0.3)
		_ball(d, at, r * 0.39)
		_ball(d, at + dir.rotated(-side * 1.9) * r * 0.34, r * 0.15)  # a thumb, on the inside


## Brawler: the cover's face with two fists out in front.
static func _mitts(d: Dictionary) -> void:
	_fists(d, true)
	var r: float = d.r
	var head: Vector2 = d.head
	CosmeticArt.draw_hero_face(d.ci, load(CosmeticArt.HERO_FACE), d.p, r, d.scale, head, float(d.ang), d.look, float(d.chomp), d.tint)
	_frame(d, 0.0)
	_fists(d, false)


## Amoeba: the body itself reaches the way it goes (a long pseudopod leads,
## bumps trail), so the outline shows the direction. The face stays upright.
static func _amoeba(d: Dictionary) -> void:
	var r: float = d.r
	var t: float = d.t
	var head: Vector2 = d.head
	_frame(d, float(d.ang))
	var reach := 0.42 + 0.16 * float(d.speed) + 0.06 * sin(t * 7.0) * float(d.speed) + 0.2 * float(d.chomp)
	var pts := PackedVector2Array()
	var inner := PackedVector2Array()
	var n := 56
	var lit := _light(d) * r * 0.08
	for i in n:
		var a := TAU * i / n
		var k := 0.9 + reach * exp(-pow(angle_difference(0.0, a) / 0.46, 2.0))
		k -= 0.17 * exp(-pow(angle_difference(PI, a) / 0.5, 2.0))  # pinched rear
		k += 0.13 * exp(-pow(angle_difference(2.5, a) / 0.26, 2.0)) * (1.0 + 0.4 * sin(t * 5.0))
		k += 0.13 * exp(-pow(angle_difference(-2.5, a) / 0.26, 2.0)) * (1.0 - 0.4 * sin(t * 5.0))
		k += 0.03 * sin(3.0 * a + t * 3.0) + 0.02 * sin(5.0 * a - t * 4.0)
		var v := Vector2.from_angle(a) * r * k
		pts.append(v)
		inner.append(v * 0.86 + lit)
	_halo(d, pts)
	_poly(d, pts, SHADE, 0.14)
	_poly(d, inner, WHITE, 0.0)
	_disc(d, Vector2(-0.38, 0) * r, r * 0.22, CYAN)
	_frame(d, 0.0)
	_face_eyes(d, head * r * 0.38 + Vector2(0, -0.16 * r), 0.3, 0.25, 0.1)
	_mouth(d, head * r * 0.46 + Vector2(0, 0.24 * r), r * 0.46, r * (0.17 + 0.25 * float(d.chomp)), 1, 0)
