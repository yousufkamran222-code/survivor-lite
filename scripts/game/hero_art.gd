class_name HeroArt
extends RefCounted
## The player's cell in the overhaul: a SHAPE (cosmetics.json "shape" items,
## Cosmetics.SHAPES) in a COLOUR (the "skin" items). One drawing for the run,
## the menu, the Style screen and the unlock cards. Visual only.
##
## A colour's look: body, nucleus, glow, cilia*, pattern, alpha, rainbow, plus
## `band` (the headband) and `visor` (the visor's eyes), each falling back to
## red / cyan. Every shape turns smoothly through all directions.
##
## Everything here is a textured quad from one small atlas (disc, soft line,
## two rings), so the renderer merges a whole cell into a draw call or two:
## each polygon, line or other texture would be its own (perf.yml caught +27).
## Keep the quad count low: each is a GDScript call every frame.

const INK := Color("#100a22")
const WHITE := Color("#f4f1ff")
const CYAN := Color("#5ce1e6")
const RED := Color("#ff3d5e")
const MOUTH := Color("#4a1036")
const TONGUE := Color("#ff6f96")
const PANEL := Color("#22305c")
const LIGHT_LINE := Color("#e4e2ff")  # features on a dark body
const DEFAULT_SHAPE := "bandana"

static var _cell_tex: Texture2D
static var _atlas: Texture2D
static var _qp := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
static var _qc := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])

# The atlas corners each kind of quad samples (built once: turning an Array into
# a PackedVector2Array per quad was most of the hero's CPU time).
static var UV_SOLID := PackedVector2Array([Vector2(0.125, 0.5), Vector2(0.125, 0.5), Vector2(0.125, 0.5), Vector2(0.125, 0.5)])
static var UV_DISC := _cell_uv(0)
static var UV_RING := _cell_uv(2)  # thin: width 8.5% of its outer radius
static var UV_RING_WIDE := _cell_uv(3)  # 20%
static var UV_LINE := PackedVector2Array([Vector2(0.375, 0.0), Vector2(0.375, 0.0), Vector2(0.375, 1.0), Vector2(0.375, 1.0)])


static func shape_of(look: Dictionary) -> String:
	var s := str(look.get("shape", ""))
	return s if s in Cosmetics.SHAPES else DEFAULT_SHAPE


## Where the nucleus is (the bolt's charge glows there): [offset, radius].
static func nucleus(shape: String, pose: Dictionary, r: float) -> Array:
	var head: Vector2 = pose.get("head", Vector2.RIGHT)
	match shape:
		"original":
			return [Vector2.from_angle(float(pose.get("ang", 0.0))) * r * -0.22, r * 0.36]
		"cover":
			return [_cover_nucleus(head, r), r * 0.2]
		"amoeba":
			return [Vector2(-0.38, 0).rotated(float(pose.get("ang", 0.0))) * r, r * 0.22]
	return [head * r * -0.3, r * 0.24]


## Draws `shape` in colour `skin` at `p` with body radius `r`. `pose` (all
## optional): head (eased heading vector), ang (eased heading), move_ang,
## look, speed (0..1), chomp (0..1: swallowing), t (seconds), tint (hurt /
## cloak), scale (squash), rim (0..1: the find-me ring on a busy screen).
## Leaves the canvas transform reset.
static func draw(ci: CanvasItem, p: Vector2, r: float, shape: String, skin: Dictionary, pose: Dictionary) -> void:
	var head: Vector2 = pose.get("head", Vector2.RIGHT)
	var ang := float(pose.get("ang", 0.0))
	var sc: Vector2 = pose.get("scale", Vector2.ONE)
	var d := {
		"ci": ci, "p": p, "r": r, "rot": 0.0, "skin": skin, "shape": shape,
		"head": head, "ang": ang, "move_ang": float(pose.get("move_ang", ang)),
		"look": pose.get("look", head), "speed": float(pose.get("speed", 0.0)),
		"chomp": float(pose.get("chomp", 0.0)), "t": float(pose.get("t", 0.0)),
		"tint": pose.get("tint", Color.WHITE), "tex": _texture(),
		"rim": float(pose.get("rim", 0.0)),
		"scale": sc if shape == "original" else Vector2.ONE.lerp(sc, 0.6),
	}
	_colours(d)
	_frame(d, 0.0)
	if float(d.rim) > 0.0 and shape != "amoeba":  # (the amoeba outlines its own shape)
		_ring(d, Vector2.ZERO, r * 1.22 + 4.0, Color(0.02, 0.02, 0.08, 0.45 * float(d.rim)), true)
		_ring(d, Vector2.ZERO, r * 1.22 + 1.5, Color(1, 1, 1, 0.55 * float(d.rim)))
	match shape:
		"original":
			_original(d)
		"cover":
			_cover(d)
		"visor":
			_visor(d)
		"amoeba":
			_amoeba(d)
		_:
			_bandana(d)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _colours(d: Dictionary) -> void:
	var skin: Dictionary = d.skin
	var tint: Color = d.tint
	var body := CosmeticArt.body_color(skin, WHITE, float(d.t))
	d["alpha"] = body.a
	d["body"] = body * tint
	d["shade"] = Color(body.r * 0.80, body.g * 0.85, body.b * 0.94, body.a) * tint
	d["dark"] = body.get_luminance() < 0.42
	d["line"] = (LIGHT_LINE if d.dark else INK) * tint
	d["nucleus"] = CosmeticArt.nucleus_color(skin, CYAN) * tint
	d["band"] = CosmeticArt._c(skin.get("band"), RED) * tint
	d["visor"] = CosmeticArt._c(skin.get("visor"), CYAN) * tint
	if skin.get("rainbow", false):  # the accents cycle opposite the body
		var hue := fposmod(float(d.t) * 0.12 + 0.5, 1.0)
		d["band"] = Color.from_hsv(hue, 0.8, 0.95) * tint
		d["visor"] = Color.from_hsv(hue, 0.55, 1.0) * tint


## The colour's own cilia (long, thick or flaming), if it has any.
static func _own_cilia(d: Dictionary) -> bool:
	var skin: Dictionary = d.skin
	return int(skin.get("cilia", -1)) != 0 and (skin.has("cilia_color") or skin.has("cilia"))


# ----------------------------------------------------------------- helpers

## The canvas frame at the cell, turned by `rot` (0 = upright).
static func _frame(d: Dictionary, rot: float) -> void:
	d.rot = rot
	(d.ci as CanvasItem).draw_set_transform(d.p, rot, d.scale)


## The atlas, four 128px cells: disc, soft line profile, thin ring, wide ring.
static func _texture() -> Texture2D:
	if _atlas == null:
		var img := Image.create(512, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			var line := clampf(minf(y + 0.5, 127.5 - y) / 24.0, 0.0, 1.0)
			for x in 128:
				var dist := Vector2(x + 0.5 - 64.0, y + 0.5 - 64.0).length()
				var disc := clampf((62.0 - dist) / 1.6 + 0.5, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, disc))
				img.set_pixel(x + 128, y, Color(1, 1, 1, line))
				img.set_pixel(x + 256, y, Color(1, 1, 1, minf(disc, clampf((dist - 62.0 * 0.915) / 1.6 + 0.5, 0.0, 1.0))))
				img.set_pixel(x + 384, y, Color(1, 1, 1, minf(disc, clampf((dist - 62.0 * 0.8) / 1.6 + 0.5, 0.0, 1.0))))
		_atlas = ImageTexture.create_from_image(img)
	return _atlas


static func _cell_uv(i: int) -> PackedVector2Array:
	var x0 := (i * 128 + 1.0) / 512.0
	var x1 := (i * 128 + 127.0) / 512.0
	return PackedVector2Array([Vector2(x0, 1.0 / 128.0), Vector2(x1, 1.0 / 128.0), Vector2(x1, 127.0 / 128.0), Vector2(x0, 127.0 / 128.0)])


static func _quad(d: Dictionary, a: Vector2, b: Vector2, c: Vector2, e: Vector2, col: Color, uv: PackedVector2Array = UV_SOLID) -> void:
	_qp[0] = a
	_qp[1] = b
	_qp[2] = c
	_qp[3] = e
	_qc.fill(col)
	(d.ci as CanvasItem).draw_primitive(_qp, _qc, uv, d.tex)


## A disc; `col` already carries the tint (ink and whites pass it in).
static func _disc(d: Dictionary, at: Vector2, rr: float, col: Color) -> void:
	_oval(d, at, rr, rr, col)


static func _c(d: Dictionary, c: Color) -> Color:
	return c * (d.tint as Color)


static func _oval(d: Dictionary, at: Vector2, rx: float, ry: float, col: Color, uv: PackedVector2Array = UV_DISC) -> void:
	var x := rx * 63.0 / 62.0
	var y := ry * 63.0 / 62.0
	_quad(d, at + Vector2(-x, -y), at + Vector2(x, -y), at + Vector2(x, y), at + Vector2(-x, y), col, uv)


## Screen-space light (from the top left) in the current frame.
static func _light(d: Dictionary) -> Vector2:
	return Vector2(-0.6, -0.8).rotated(-float(d.rot))


static func _line(d: Dictionary, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var n := (b - a).orthogonal().normalized() * w * 0.62  # (the soft edge eats ~20%)
	_quad(d, a + n, b + n, b - n, a - n, col, UV_LINE)


## A polyline with mitred joints (no notches, and no doubled corners on
## see-through colours): one quad per segment, one normal per segment.
static func _strip(d: Dictionary, pts: PackedVector2Array, col: Color, w: float, closed: bool = false) -> void:
	var n := pts.size()
	var segs := n if closed else n - 1
	var normals := PackedVector2Array()
	normals.resize(segs)
	for i in segs:
		var t := (pts[(i + 1) % n] - pts[i]).normalized()
		normals[i] = Vector2(-t.y, t.x)
	var half := w * 0.62
	var side := PackedVector2Array()
	side.resize(n)
	for i in n:
		var n1 := normals[i] if i < segs else normals[segs - 1]
		var n0 := normals[(i - 1 + segs) % segs] if closed or i > 0 else n1
		var m := (n0 + n1).normalized()
		side[i] = m * (half / maxf(m.dot(n1), 0.5))
	for i in segs:
		var j := (i + 1) % n
		_quad(d, pts[i] + side[i], pts[j] + side[j], pts[j] - side[j], pts[i] - side[i], col, UV_LINE)


static func _loop(d: Dictionary, pts: PackedVector2Array, col: Color, w: float) -> void:
	_strip(d, pts, col, w, true)


## A whole circle of outer radius `r`: one quad.
static func _ring(d: Dictionary, c: Vector2, r: float, col: Color, wide: bool = false) -> void:
	_oval(d, c, r, r, col, UV_RING_WIDE if wide else UV_RING)


static func _arc(d: Dictionary, c: Vector2, r: float, a0: float, a1: float, points: int, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in points:
		pts.append(c + Vector2.from_angle(a0 + (a1 - a0) * i / (points - 1)) * r)
	_strip(d, pts, col, w)


## A filled outline, as a fan around `c` (any shape that `c` can see all of).
static func _poly(d: Dictionary, pts: PackedVector2Array, col: Color, c: Vector2) -> void:
	var n := pts.size()
	for i in range(0, n, 2):
		_quad(d, c, pts[i], pts[(i + 1) % n], pts[(i + 2) % n], col)


## The body ball: outline, shaded rim, lit face. A see-through colour gets
## its outline as a ring, so the ink doesn't muddy the middle.
static func _ball(d: Dictionary, at: Vector2 = Vector2.ZERO, rr: float = -1.0) -> void:
	var r: float = d.r if rr < 0.0 else rr
	var ink := _c(d, Color(INK, maxf(float(d.alpha), 0.85)))
	if float(d.alpha) < 1.0 or d.dark:
		_disc(d, at, r, d.shade)
		_disc(d, at + _light(d) * r * 0.09, r * 0.88, d.body)
		_ring(d, at, r + float(d.r) * 0.09, ink)
		if d.dark:  # a dark body needs a light edge to stand off a dark floor
			_ring(d, at, r, _c(d, Color(LIGHT_LINE, 0.7)))
		return
	_disc(d, at, r + float(d.r) * 0.09, ink)
	_disc(d, at, r, d.shade)
	_disc(d, at + _light(d) * r * 0.09, r * 0.88, d.body)


## The colour's pattern, bold enough to read on the run-sized cell. (The
## classic look has CosmeticArt.draw_pattern.)
static func _pattern(d: Dictionary) -> void:
	var skin: Dictionary = d.skin
	var t: float = d.t
	var r: float = d.r * (0.8 if d.shape == "amoeba" else 1.0)  # inside its pinched outline
	var pc := _c(d, CosmeticArt._c(skin.get("pattern_color"), Color.WHITE))
	if skin.get("rainbow", false):
		for k in 7:
			var a := TAU * k / 7.0 + t * 0.9
			_arc(d, Vector2.ZERO, r * 0.86, a, a + TAU / 7.0, 8, _c(d, Color.from_hsv(k / 7.0, 0.8, 1.0, 0.9)), r * 0.16)
	match str(skin.get("pattern", "")):
		"stars":
			if d.dark:  # a soft nebula
				_disc(d, Vector2(-0.3, -0.35) * r, r * 0.45, Color(d.nucleus, 0.35))
			var pts := [Vector2(0.55, -0.35), Vector2(-0.5, -0.4), Vector2(-0.6, 0.3), Vector2(0.32, 0.6), Vector2(0.68, 0.15), Vector2(-0.12, -0.7), Vector2(-0.18, 0.68)]
			for k in pts.size():
				var tw := 0.5 + 0.5 * sin(t * 3.0 + k * 1.9)
				if not d.dark and k % 2 == 0:  # on a pale body plain dots read as freckles
					_twinkle(d, pts[k] * r, r * (0.16 + 0.07 * tw), Color(pc, 0.95))
				else:
					_disc(d, pts[k] * r, r * (0.07 + 0.06 * tw), Color(pc, 0.55 + 0.45 * tw))
		"sparkle":
			for k in 3:
				var ph := fmod(t * 0.7 + k / 3.0, 1.0)
				var at := Vector2.from_angle(PI + fposmod(k * 2.1 + floorf(t * 0.7 + k / 3.0) * 1.3, PI)) * r * 0.82  # upper half: never on the chin
				_twinkle(d, at, r * 0.34 * sin(ph * PI), Color(pc, sin(ph * PI)))
			if not skin.get("rainbow", false):  # gold reads as metal
				_arc(d, Vector2.ZERO, r * 0.68, 1.05 * PI, 1.45 * PI, 10, _c(d, Color(1, 1, 1, 0.85)), r * 0.11)
		"stripes":  # claws in from both sides, leaving the face clear
			for side: float in [0.0, PI]:
				for k in [-1.0, 0.0, 1.0]:
					var a: float = side + k * 0.55
					var tip := Vector2.from_angle(a) * r * 0.45
					_quad(d, Vector2.from_angle(a - 0.15) * r * 0.97, tip, tip, Vector2.from_angle(a + 0.15) * r * 0.97, Color(pc, 0.9))
		"shine":  # metal: a dark horizon, its bright lip, a big highlight and a sweep
			_arc(d, Vector2.ZERO, r * 0.66, -0.1 * PI, 0.5 * PI, 14, _c(d, Color("#5b6b8a", 0.65)), r * 0.22)  # off centre: not a grin
			_arc(d, Vector2.ZERO, r * 0.51, 0.0, 0.4 * PI, 10, Color(pc, 0.95), r * 0.07)
			_disc(d, Vector2(-0.42, -0.42) * r, r * 0.2, Color(pc, 0.95))
			var a := fmod(t * 1.4, TAU)
			_arc(d, Vector2.ZERO, r * 0.82, a, a + 0.9, 10, Color(pc, 0.9), r * 0.11)
		"bubbles":
			_disc(d, Vector2(-0.44, -0.4) * r, r * 0.17, _c(d, Color(1, 1, 1, 0.8)))
			_arc(d, Vector2.ZERO, r * 0.72, 0.1 * PI, 0.4 * PI, 10, _c(d, Color(1, 1, 1, 0.7)), r * 0.1)  # wet gloss
			for k in 4:
				var ph := fmod(t * 0.35 + k * 0.25, 1.0)
				var at := Vector2((-0.5 + 0.33 * k) * r, lerpf(0.6, -0.65, ph) * r)
				var br := r * (0.12 + 0.04 * float(k % 2))
				var a := sin(ph * PI)
				_disc(d, at, br, Color(pc, 0.25 * a))
				_ring(d, at, br * 1.1, Color(pc, 0.95 * a), true)
		"glitch":  # torn scan bars in the two ghost colours, jumping in bursts
			var other := _c(d, CosmeticArt.nucleus_color(skin, CYAN))
			var burst := 1.0 if fmod(t, 1.7) < 0.18 else 0.0
			var ys := [-0.66, 0.02, 0.7]
			for k in 3:
				var y: float = ys[k] * r
				var half := sqrt(maxf(r * r - y * y, 0.0))
				var shift := r * (0.16 if k % 2 == 0 else -0.16) * (1.0 + burst * sin(t * 60.0 + k))
				var x0 := shift - half
				var x1: float = x0 + half * 2.0 * [1.0, 0.7, 0.55][k]
				_quad(d, Vector2(x0, y - r * 0.065), Vector2(x1, y - r * 0.065), Vector2(x1, y + r * 0.065), Vector2(x0, y + r * 0.065), Color(pc if k % 2 == 0 else other, 0.85))
		"spots":
			for s in [[Vector2(0.42, -0.3), 0.16], [Vector2(-0.48, -0.18), 0.12], [Vector2(-0.2, 0.5), 0.14], [Vector2(0.38, 0.42), 0.1], [Vector2(-0.05, -0.58), 0.09]]:
				_disc(d, s[0] * r, float(s[1]) * r, Color(pc, 0.75))


## A tapered four-point star.
static func _twinkle(d: Dictionary, at: Vector2, size: float, col: Color) -> void:
	if size < 1.0:
		return
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(at + Vector2.from_angle(TAU * i / 8.0) * (size if i % 2 == 0 else size * 0.24))
	_poly(d, pts, col, at)


## Glitch colours: red and cyan ghosts of the silhouette, in bursts.
static func _glitch_ghosts(d: Dictionary, pts: PackedVector2Array = PackedVector2Array()) -> void:
	var skin: Dictionary = d.skin
	if str(skin.get("pattern", "")) != "glitch":
		return
	var burst := 1.0 if fmod(float(d.t), 1.7) < 0.18 else 0.0
	var o := Vector2(float(d.r) * (0.18 + 0.08 * burst), 0.0)
	var red := Color(CosmeticArt._c(skin.get("pattern_color"), Color("#ff2e88")), 0.6 + 0.3 * burst)
	var cyan := Color(CosmeticArt.nucleus_color(skin, CYAN), 0.6 + 0.3 * burst)
	for side in [[-1.0, red], [1.0, cyan]]:
		if pts.is_empty():
			_disc(d, o * side[0], float(d.r) * 1.09, side[1])
		else:
			_poly(d, Transform2D(0.0, o * side[0]) * pts, side[1], o * side[0])


## The colour's cilia (CosmeticArt.draw_cilia, as atlas quads).
static func _cilia(d: Dictionary, default_n: int = 24, always: bool = false) -> void:
	if not (always or _own_cilia(d)):
		return
	var skin: Dictionary = d.skin
	var n := int(skin.get("cilia", default_n))
	var r: float = d.r
	var t: float = d.t
	var speed: float = d.speed
	var cc := Color(CosmeticArt._c(skin.get("cilia_color"), d.body), 0.55 if not skin.has("cilia_color") else 0.8)
	var length := float(skin.get("cilia_len", 1.32))
	var w := float(skin.get("cilia_w", 2.0))
	var flame := str(skin.get("pattern", "")) == "flame"
	for k in n:
		var a := TAU * k / n
		var wave := sin(t * (6.0 + 10.0 * speed) + k * 1.7) * 0.35
		var ln := length + 0.08 * speed
		if flame:  # flickering flame tongues
			ln += 0.18 * sin(t * 17.0 + k * 2.3) + 0.1 * sin(t * 29.0 + k)
		var tip := Vector2.from_angle(a + wave * 0.5) * r * ln
		_line(d, Vector2.from_angle(a) * r, tip, cc, w)
		if flame:
			_disc(d, tip, w * 0.9, Color(CosmeticArt._c(skin.get("pattern_color"), Color.WHITE), 0.8))


static func _nucleus_dot(d: Dictionary, at: Vector2, rr: float, a: float = 1.0) -> void:
	var col: Color = d.nucleus
	_disc(d, at, rr, Color(col, col.a * a))
	_disc(d, at + _light(d) * rr * 0.4, rr * 0.34, _c(d, Color(1, 1, 1, 0.75 * a)))


static func _eye(d: Dictionary, at: Vector2, er: float) -> void:
	_disc(d, at, er * 1.2, _c(d, INK))
	_disc(d, at, er, _c(d, Color.WHITE))
	var pc := at + (d.look as Vector2) * er * 0.38 + Vector2(0, er * 0.08)
	_disc(d, pc, er * 0.56, _c(d, INK))
	_disc(d, pc + _light(d) * er * 0.24, er * 0.19, _c(d, Color.WHITE))


## Two eyes side by side, sliding with the heading; the one turning away gets
## a little smaller. Brows lowered toward the middle.
static func _face_eyes(d: Dictionary, c: Vector2, gap: float, er: float, brow: float) -> void:
	var head: Vector2 = d.head
	var r: float = d.r
	for side: float in [-1.0, 1.0]:
		var k := 1.0 - 0.14 * maxf(0.0, side * head.x)
		var at := c + Vector2(side * gap, 0) * r
		_eye(d, at, er * r * k)
		if brow > 0.0:
			_line(d, at + Vector2(side * er * 1.15, -er * 1.7) * r * k, at + Vector2(-side * er, -er * 0.98) * r * k, d.line, brow * r)


## A D-shaped grin: flat top, round bottom, a bar of teeth.
static func _grin(d: Dictionary, c: Vector2, w: float, h: float, teeth: bool) -> void:
	var pts := PackedVector2Array()
	var n := 10
	for i in n + 1:  # the bottom curve, right corner to left
		var a := PI * i / n
		pts.append(c + Vector2(cos(a) * w * 0.5, sin(a) * h))
	_poly(d, pts, _c(d, MOUTH), c + Vector2(0, h * 0.3))
	if h > w * 0.2:
		_oval(d, c + Vector2(0, h * 0.68), w * 0.2, h * 0.28, _c(d, TONGUE))
	if teeth:
		var t := minf(h * 0.36, float(d.r) * 0.2)
		_quad(d, c + Vector2(-w * 0.39, 0), c + Vector2(w * 0.39, 0), c + Vector2(w * 0.39, t), c + Vector2(-w * 0.39, t), _c(d, Color.WHITE))
	_loop(d, pts, d.line, float(d.r) * 0.08)


## The swallow: a wide open mouth, `grow` 0..1.
static func _gape(d: Dictionary, c: Vector2, rx: float, ry: float, grow: float) -> void:
	var k := 0.6 + 0.4 * grow
	_oval(d, c, rx * k * 1.12, ry * k * 1.12, d.line)
	_oval(d, c, rx * k, ry * k, _c(d, MOUTH))
	_oval(d, c + Vector2(0, ry * k * 0.5), rx * k * 0.62, ry * k * 0.42, _c(d, TONGUE))


# ------------------------------------------------------------------ shapes

## The first hero: a soft cell, its nucleus trailing and two googly eyes that
## look where it goes. Stretches along the movement.
static func _original(d: Dictionary) -> void:
	var ci: CanvasItem = d.ci
	var r: float = d.r
	if _cell_tex == null:
		_cell_tex = load("res://assets/processed/overhaul/player_df.png")
	var sc: Vector2 = d.scale
	var q := r / ShapeTextures.CELL_BODY
	_glitch_ghosts(d)
	ci.draw_set_transform(d.p, d.move_ang, sc)
	_cilia(d, 12, true)
	ci.draw_texture_rect(_cell_tex, Rect2(-q, -q, q * 2.0, q * 2.0), false, d.body)
	if d.dark:
		_ring(d, Vector2.ZERO, r * 1.005, _c(d, Color(LIGHT_LINE, 0.75)))
	elif float(d.alpha) < 1.0:
		_ring(d, Vector2.ZERO, r * 1.045, _c(d, Color(INK, 0.7)))
	_frame(d, 0.0)  # patterns stay upright while the body turns under them
	_pattern(d)
	ci.draw_set_transform(d.p, 0.0, Vector2.ONE.lerp(sc, 0.5))
	var face := Vector2.from_angle(float(d.ang))
	_nucleus_dot(d, face * r * -0.22 + CosmeticArt.nucleus_jitter(d.skin, float(d.t), r), r * 0.36)
	for k: float in [-1.0, 1.0]:  # CosmeticArt.draw_eyes, as atlas quads
		var ec := face * r * 0.5 + face.orthogonal() * r * 0.3 * k
		var er := r * 0.25
		var pc: Vector2 = ec + (d.look as Vector2) * er * 0.38
		_disc(d, ec, er * 1.22, _c(d, Color("#123048")))
		_disc(d, ec, er, _c(d, Color.WHITE))
		_disc(d, pc, er * 0.56, _c(d, Color("#0b1622")))
		_disc(d, pc + Vector2(-0.35, -0.4) * er * 0.56, er * 0.2, _c(d, Color.WHITE))


static func _cover_nucleus(head: Vector2, r: float) -> Vector2:
	# (mid-turn, when the face looks at you, it drops below the mouth)
	return Vector2(-head.x * 0.55, 0.3 - head.y * (0.95 if head.y > 0.0 else 0.28) + 0.38 * maxf(0.0, 1.0 - head.length())) * r


## The store cover's face: brows, a grin that gapes to swallow, cilia parted
## in front and two bumps trailing behind.
static func _cover(d: Dictionary) -> void:
	var r: float = d.r
	var head: Vector2 = d.head
	var ang: float = d.ang
	var skin: Dictionary = d.skin
	_glitch_ghosts(d)
	if _own_cilia(d):
		_cilia(d)
	elif int(skin.get("cilia", -1)) != 0:  # parted in front
		var cc := _c(d, Color(CosmeticArt._c(skin.get("cilia_color"), Color("#d6ecff")), float(d.alpha)))
		for i in 30:
			var a := TAU * i / 30
			if absf(angle_difference(a, ang)) < 0.75:
				continue
			_line(d, Vector2.from_angle(a) * r, Vector2.from_angle(a - 0.12) * r * 1.2, cc, r * 0.055)
	for side: float in [-1.0, 1.0]:
		_ball(d, Vector2.from_angle(ang + side * 2.6) * r, r * 0.24)
	_ball(d)
	_pattern(d)
	_nucleus_dot(d, _cover_nucleus(head, r) + CosmeticArt.nucleus_jitter(skin, float(d.t), r), r * 0.2, 0.7)
	var mouth := Vector2(head.x * 0.52, 0.22 + head.y * 0.27) * r
	if float(d.chomp) > 0.0:
		_gape(d, mouth, r * 0.52, r * 0.48, float(d.chomp))
	else:
		_grin(d, mouth + Vector2(0, -0.06 * r), r * 0.86, r * 0.34, false)
	_face_eyes(d, Vector2(head.x * 0.38, -0.34 + head.y * 0.31) * r, 0.3, 0.25, 0.09)


## An action hero: a headband whose tails stream behind, and a wide grin that
## gapes to swallow.
static func _bandana(d: Dictionary) -> void:
	var r: float = d.r
	var head: Vector2 = d.head
	var t: float = d.t
	var band_col: Color = d.band
	var back := -Vector2.from_angle(float(d.ang))  # (eased, so the tails never jump)
	var up := maxf(0.0, -back.y)  # tails standing above the head: splay them, shorter (not rabbit ears)
	var knot := (back * r * 0.85 + Vector2(0, -0.42 * r)).limit_length(r * 0.95)  # tied to the ball, never floating
	_glitch_ghosts(d)
	_cilia(d)
	for side: float in [-1.0, 1.0]:  # tails, always behind the ball
		var pts := PackedVector2Array()
		var dir := back.rotated(side * (0.3 + 0.45 * up))
		var n := 6
		var length := r * (1.1 + 0.55 * float(d.speed)) * (1.0 - 0.25 * up)
		for i in n + 1:
			var f := float(i) / n
			var wave := sin(t * (7.0 + 9.0 * float(d.speed)) - f * 5.0 + side) * r * 0.16 * f
			pts.append(knot + dir * length * f + dir.orthogonal() * wave)
		_strip(d, pts, _c(d, INK), r * 0.4)
		_strip(d, pts, band_col, r * 0.24)
	_ball(d)
	_pattern(d)
	# The band across the brow, following the round of the ball.
	var y := (-0.49 + head.y * 0.07) * r
	var band := PackedVector2Array()
	var half := 0.19 * r
	var n := 7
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
	for i in n:  # top i, i+1 against the matching bottom points
		_quad(d, band[i], band[i + 1], band[2 * n - i], band[2 * n + 1 - i], band_col)
	_loop(d, band, _c(d, INK), r * 0.08)
	_disc(d, Vector2(head.x * 0.5 * r, y + r * 0.07), r * 0.09, _c(d, Color.WHITE))  # emblem
	var chomp: float = d.chomp
	var lift := 0.1 * minf(1.0, chomp * 3.0)  # the eyes make room for the gulp
	_face_eyes(d, Vector2(head.x * 0.34, 0.06 - lift + head.y * 0.17) * r, 0.31, 0.25, 0.11)
	var mouth := Vector2(head.x * 0.4, 0.49 + head.y * 0.13) * r
	if chomp > 0.0:
		_gape(d, mouth + Vector2(0, 0.02 * r), r * 0.5, r * 0.4, chomp)
	else:
		_grin(d, mouth, r * 0.8, r * 0.25, true)


static func _capsule(d: Dictionary, c: Vector2, half: float, rr: float, col: Color) -> void:
	_disc(d, c - Vector2(half, 0), rr, col)
	_disc(d, c + Vector2(half, 0), rr, col)
	_quad(d, c + Vector2(-half, -rr * 0.985), c + Vector2(half, -rr * 0.985), c + Vector2(half, rr * 0.985), c + Vector2(-half, rr * 0.985), col)


## A dark wraparound visor with two sharp glowing eyes.
static func _visor(d: Dictionary) -> void:
	var r: float = d.r
	var head: Vector2 = d.head
	var glow: Color = d.visor
	_glitch_ghosts(d)
	_cilia(d)
	_ball(d)
	_pattern(d)
	var vc := Vector2(head.x * 0.24, -0.06 + head.y * 0.36) * r
	var half := r * (0.38 - 0.05 * absf(head.x))
	var h := r * 0.37
	_capsule(d, vc, half, h * 1.28, d.line)
	_capsule(d, vc, half, h, _c(d, Color("#0b0822") if d.dark else PANEL))
	var slit := vc + Vector2(head.x * 0.1, head.y * 0.06) * r
	var open := 1.0 + 0.6 * float(d.chomp)
	var odd := str((d.skin as Dictionary).get("pattern", "")) == "glitch"
	for side: float in [-1.0, 1.0]:
		var at := slit + Vector2(side * 0.25, 0) * r
		var lit := _c(d, CosmeticArt._c(d.skin.get("pattern_color"), RED)) if odd and side > 0.0 else glow
		_disc(d, at, r * 0.25, Color(lit, lit.a * 0.18))
		var eye := PackedVector2Array()
		for v: Vector2 in [Vector2(0.14, -0.13), Vector2(-0.13, -0.01), Vector2(-0.11, 0.1), Vector2(0.11, 0.08)]:
			eye.append(at + Vector2(v.x * side, v.y * open) * r * 1.45)
		_quad(d, eye[0], eye[1], eye[2], eye[3], lit)


## The body itself reaches the way it goes (a pseudopod leads, bumps trail);
## the face stays upright.
static func _amoeba(d: Dictionary) -> void:
	var r: float = d.r
	var t: float = d.t
	var head: Vector2 = d.head
	_frame(d, float(d.ang))
	var reach := 0.42 + 0.16 * float(d.speed) + 0.06 * sin(t * 7.0) * float(d.speed) + 0.2 * float(d.chomp)
	var pts := PackedVector2Array()
	var inner := PackedVector2Array()
	var n := 40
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
	if float(d.rim) > 0.0:
		var coarse := PackedVector2Array()  # half the points: it's a soft halo
		for i in range(0, n, 2):
			coarse.append(pts[i])
		_loop(d, coarse, Color(0.02, 0.02, 0.08, 0.45 * float(d.rim)), r * 0.4)
		_loop(d, coarse, Color(1, 1, 1, 0.55 * float(d.rim)), r * 0.22)
	_glitch_ghosts(d, pts)
	if _own_cilia(d):
		var skin: Dictionary = d.skin
		var cc := Color(CosmeticArt._c(skin.get("cilia_color"), d.body), 0.85) * (d.tint as Color)
		var length := float(skin.get("cilia_len", 1.32))
		for i in range(0, n, 2):
			var wave := sin(t * (6.0 + 10.0 * float(d.speed)) + i * 1.7) * 0.12
			_line(d, pts[i], pts[i] * (length * 0.96) + pts[i].orthogonal() * wave, cc, float(skin.get("cilia_w", 2.0)))
	_poly(d, pts, d.shade, Vector2.ZERO)
	_poly(d, inner, d.body, lit)
	_loop(d, pts, _c(d, Color(INK, maxf(float(d.alpha), 0.85))), r * 0.14)
	if d.dark:
		_loop(d, Transform2D(0.0, Vector2(0.92, 0.92), 0.0, Vector2.ZERO) * pts, _c(d, Color(LIGHT_LINE, 0.7)), r * 0.06)
	_frame(d, 0.0)
	_pattern(d)
	_nucleus_dot(d, Vector2(-0.38, 0).rotated(float(d.ang)) * r, r * 0.22)
	_face_eyes(d, head * r * 0.38 + Vector2(0, -0.16 * r), 0.3, 0.25, 0.1)
	var mouth := head * r * 0.46 + Vector2(0, 0.24 * r)
	if float(d.chomp) > 0.0:
		_gape(d, mouth + Vector2(0, 0.05 * r), r * 0.34, r * 0.3, float(d.chomp))
	else:
		_grin(d, mouth, r * 0.46, r * 0.17, true)
