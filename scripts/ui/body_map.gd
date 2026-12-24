class_name BodyMap
extends Control
## The campaign's stage select: a body with one landmark per organ, a route
## between them and your cell standing on the chosen one. Drawn in code (no
## image files). Main makes the stage buttons; this places them.

const DESIGN := Vector2(670, 470)
const NODE := 76.0
## Organ -> where its stage button sits (design space).
const SPOTS := {"wound": Vector2(122, 362), "blood": Vector2(164, 232), "lungs": Vector2(335, 214), "gut": Vector2(335, 370), "brain": Vector2(335, 66)}
const ORDER := ["wound", "blood", "lungs", "gut", "brain"]
const FLESH := Color("#6b3a58")
const FLESH_HOT := Color("#7a2740")  # the Relapse body runs a fever
const LOCKED := Color("#4d4763")
static var _glow: Texture2D  # kept: a texture made inside _draw is freed before it renders

var stages: Array = []  # {organ, open, done, accent, button, extras: [Control]}
var selected := 0  # index into stages
var relapse := false
var look := {}  # Cosmetics.look: the hero wears your shape and colour
var orbit: Array = []  # your weapons' colours, circling the hero
var corners: Array = []  # [left, right] Controls for the empty top corners (the Relapse tabs)
var _top: Control  # hero and selection ring: above the buttons
var _t := 0.0
var _hero := Vector2.INF  # it hops to the newly chosen organ


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for st in stages:
		var b: Button = st.button
		add_child(b)
		for e in st.extras:
			add_child(e)
	for c: Control in corners:
		add_child(c)
	_top = Control.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top.draw.connect(_draw_top)
	add_child(_top)
	resized.connect(_layout)
	_layout()


func _scale() -> float:
	return minf(1.15, minf(size.x / DESIGN.x, size.y / DESIGN.y))


func _origin() -> Vector2:
	return (size - DESIGN * _scale()) / 2.0


func spot(i: int) -> Vector2:
	return SPOTS.get(stages[i].organ, Vector2(335, 235))


func _layout() -> void:
	var k := _scale()
	var o := _origin()
	for i in stages.size():
		var c := o + spot(i) * k
		var b: Button = stages[i].button
		b.size = Vector2(NODE, NODE) * k
		b.position = c - b.size / 2.0
		b.pivot_offset = b.size / 2.0
		var extras: Array = stages[i].extras
		if extras.size() > 0:  # the boss peeks over the node's top right
			var face: Control = extras[0]
			face.position = c + Vector2(NODE * 0.5, -NODE * 0.42) * k - face.size / 2.0
		var y := c.y + NODE * 0.5 * k
		for e in extras.slice(1):  # the organ's name, then your stars
			var w: Vector2 = e.get_combined_minimum_size()
			e.size = w
			e.position = Vector2(c.x - w.x / 2.0, y)
			y += w.y - 4.0
	if corners.size() == 2:
		var right: Control = corners[1]
		(corners[0] as Control).position = Vector2(maxf(0.0, o.x), 0)
		right.size = right.custom_minimum_size
		right.position = Vector2(minf(size.x, o.x + DESIGN.x * k) - right.size.x, 0)
	_hero = Vector2.INF
	queue_redraw()


func _process(delta: float) -> void:
	if stages.is_empty() or not is_visible_in_tree():
		return
	_t += delta
	var want := _origin() + (spot(selected) + Vector2(-70, -32)) * _scale()
	_hero = want if _hero == Vector2.INF else _hero.lerp(want, 1.0 - exp(-12.0 * delta))
	_top.queue_redraw()


func select(i: int) -> void:
	selected = i
	queue_redraw()


func _draw_top() -> void:
	if stages.is_empty() or _hero == Vector2.INF:
		return
	var k := _scale()
	var c := _origin() + spot(selected) * k
	var beat := 0.5 + 0.5 * sin(_t * 4.0)
	_top.draw_arc(c, (NODE * 0.56 + 5.0 * beat) * k, 0, TAU, 40, Color(1.0, 0.95, 0.75, 0.9 - 0.5 * beat), 5.0 * k, true)
	var skin: Dictionary = look.get("skin", {})
	var hop := sin(_t * 3.0) * 4.0
	var at := _hero + Vector2(0, hop) * k
	var head := (c - at).normalized().lerp(Vector2.RIGHT, 0.4).normalized()
	_top.draw_circle(_hero + Vector2(0, 34) * k, 20.0 * k, Color(0, 0, 0, 0.22))  # its shadow
	HeroArt.draw(_top, at, 31.0 * k, HeroArt.shape_of(look.get("shape", {})), skin,
		{"head": head, "ang": head.angle(), "look": head, "speed": 0.35, "t": _t, "chomp": 0.0})
	for i in orbit.size():
		var a := _t * 1.4 + TAU * i / float(orbit.size())
		var p := at + Vector2(cos(a), sin(a) * 0.8) * 46.0 * k
		_top.draw_circle(p, 8.0 * k, UiKit.OUTLINE)
		_top.draw_circle(p, 6.0 * k, orbit[i])


func _draw() -> void:
	if stages.is_empty():
		return
	var k := _scale()
	draw_set_transform(_origin(), 0.0, Vector2(k, k))
	var accent: Color = stages[selected].accent
	if _glow == null:
		_glow = ShapeTextures.glow(64)
	draw_texture_rect(_glow, Rect2(spot(selected) - Vector2(200, 200), Vector2(400, 400)), false, Color(accent, 0.3))
	_body()
	for i in stages.size():
		_organ(str(stages[i].organ), spot(i), _tint(i))
	_route()
	draw_set_transform(Vector2.ZERO)
	for st in stages:  # a dark backing: empty stars vanished into the flesh
		if st.extras.size() > 2:
			var sr: Control = st.extras[2]
			_capsule(sr.position + Vector2(8, sr.size.y / 2.0), sr.position + Vector2(sr.size.x - 8, sr.size.y / 2.0), sr.size.y * 0.68, Color(0.08, 0.04, 0.12, 0.8))


func _tint(i: int) -> Color:
	var st: Dictionary = stages[i]
	if not st.open:
		return LOCKED
	var col: Color = Color("#e8404e") if st.organ == "wound" else st.accent  # a gash is red
	return col if i == selected else col.darkened(0.22)


## Head, neck, torso and arms as one silhouette: every part's outline first,
## then every fill, so no seams show inside.
func _body() -> void:
	var flesh := FLESH_HOT if relapse else FLESH
	for pass_i in 3:
		var grow: float = [7.0, 0.0, -9.0][pass_i]
		var col: Color = [UiKit.OUTLINE, flesh, flesh.lightened(0.09)][pass_i]
		_oval(Vector2(335, 72), 90.0 + grow, 80.0 + grow, col)
		_capsule(Vector2(335, 120), Vector2(335, 180), 34.0 + grow, col)
		for side: float in [-1.0, 1.0]:
			var shoulder := Vector2(335 + side * 122, 188)
			var elbow := Vector2(335 + side * 176, 272)
			var hand := Vector2(335 + side * 224, 386)
			_capsule(shoulder, elbow, 40.0 + grow, col)
			_capsule(elbow, hand, 33.0 + grow, col)
			draw_circle(hand + Vector2(side * 6, 14), 36.0 + grow, col)
			_capsule(Vector2(335 + side * 68, 420), Vector2(335 + side * 72, 456), 42.0 + grow, col)
		var torso := PackedVector2Array([Vector2(214, 150), Vector2(280, 142), Vector2(390, 142), Vector2(456, 150),
			Vector2(466, 214), Vector2(432, 320), Vector2(452, 424), Vector2(335, 440), Vector2(218, 424), Vector2(238, 320), Vector2(204, 214)])
		if grow != 0.0:
			var grown := Geometry2D.offset_polygon(torso, grow, Geometry2D.JOIN_ROUND)
			if not grown.is_empty():
				torso = grown[0]
		draw_colored_polygon(torso, col)


func _organ(organ: String, c: Vector2, col: Color) -> void:
	var dark := col.darkened(0.45)
	match organ:
		"brain":
			var lumps := [Vector3(-44, 4, 34), Vector3(-22, -20, 36), Vector3(18, -22, 38), Vector3(46, 2, 33), Vector3(-18, 16, 32), Vector3(22, 18, 32)]
			for l: Vector3 in lumps:
				draw_circle(c + Vector2(l.x, l.y), l.z + 5.0, UiKit.OUTLINE)
			for l: Vector3 in lumps:
				draw_circle(c + Vector2(l.x, l.y), l.z, col)
			for l: Vector3 in lumps:
				draw_arc(c + Vector2(l.x, l.y), l.z * 0.62, PI * 0.9, PI * 1.9, 12, dark, 4.0, true)
		"lungs":
			_capsule(c + Vector2(0, -74), c + Vector2(0, -30), 9.0, UiKit.OUTLINE)
			_capsule(c + Vector2(0, -74), c + Vector2(0, -30), 5.0, col.lightened(0.3))
			for side: float in [-1.0, 1.0]:
				_line([c + Vector2(0, -34), c + Vector2(side * 40, -8)], col.lightened(0.3), 9.0)
				var lobe := PackedVector2Array()
				for p: Vector2 in [Vector2(18, -52), Vector2(46, -62), Vector2(76, -34), Vector2(90, 14), Vector2(90, 56), Vector2(58, 68), Vector2(22, 46), Vector2(30, 12), Vector2(16, -22)]:
					lobe.append(c + Vector2(p.x * side, p.y))
				_shape(lobe, col)
				_line([c + Vector2(side * 40, -8), c + Vector2(side * 56, 30), c + Vector2(side * 66, 48)], dark, 4.0)
				_line([c + Vector2(side * 46, 8), c + Vector2(side * 72, 6)], dark, 4.0)
		"gut":
			var coil := PackedVector2Array()
			for row in 5:
				var y := c.y - 52 + row * 26
				var side := 1.0 if row % 2 == 0 else -1.0
				coil.append(Vector2(c.x - 62 * side, y))
				coil.append(Vector2(c.x + 58 * side, y))
				if row < 4:
					coil.append(Vector2(c.x + 70 * side, y + 13))
			_tube(coil, col, 17.0)
		"blood":
			var vein := [c + Vector2(62, -54), c + Vector2(22, -30), c + Vector2(4, 8), c + Vector2(-22, 40), c + Vector2(-30, 82)]
			_tube(PackedVector2Array(vein), col, 24.0)
			for p: Vector2 in [Vector2(36, -40), Vector2(-12, 24), Vector2(-28, 66)]:
				draw_circle(c + p, 11.0, col.lightened(0.35))
				draw_circle(c + p, 4.5, col)
		"wound":
			var gash := PackedVector2Array()
			for p: Vector2 in [Vector2(-50, 40), Vector2(-24, 6), Vector2(-28, -6), Vector2(8, -16), Vector2(16, -38), Vector2(54, -52), Vector2(36, -20), Vector2(40, -8), Vector2(8, 10), Vector2(2, 34), Vector2(-24, 30)]:
				gash.append(c + p)
			_shape(gash, col.darkened(0.15))
			_line([c + Vector2(-44, 34), c + Vector2(-8, 4), c + Vector2(48, -46)], col.darkened(0.55), 10.0)
			for p: Vector3 in [Vector3(-44, -18, 8), Vector3(42, 30, 11), Vector3(14, 56, 7)]:
				draw_circle(c + Vector2(p.x, p.y), p.z + 3.0, UiKit.OUTLINE)
				draw_circle(c + Vector2(p.x, p.y), p.z, col)


## The route through the body: dots from organ to organ, lit once cleared.
func _route() -> void:
	for i in stages.size() - 1:
		var a := spot(i)
		var b := spot(i + 1)
		var bend := Vector2.ZERO
		if str(stages[i].organ) == "gut":
			bend = Vector2(190, -10)  # round the right side, up to the head
		var lit: bool = stages[i].done
		var n := int((a.distance_to(b) + bend.length()) / 24.0)
		for j in range(1, n):
			var t := j / float(n)
			var p := a.lerp(b, t) + bend * 4.0 * t * (1.0 - t)
			if p.distance_to(a) > NODE * 0.62 and p.distance_to(b) > NODE * 0.62:
				draw_circle(p, 7.5, UiKit.OUTLINE)
				draw_circle(p, 4.5, Color("#7cff9b") if lit else Color(1, 1, 1, 0.45))


func _oval(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 36:
		var a := TAU * i / 36.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _capsule(a: Vector2, b: Vector2, r: float, col: Color) -> void:
	draw_line(a, b, col, r * 2.0)
	draw_circle(a, r, col)
	draw_circle(b, r, col)


func _line(pts: Array, col: Color, w: float) -> void:
	draw_polyline(PackedVector2Array(pts), col, w, true)
	draw_circle(pts[0], w / 2.0, col)
	draw_circle(pts[pts.size() - 1], w / 2.0, col)


func _tube(pts: PackedVector2Array, col: Color, w: float) -> void:
	for layer in [[w + 10.0, UiKit.OUTLINE, 0.0], [w, col, 0.0], [w * 0.3, col.lightened(0.28), -w * 0.18]]:
		var shift := Vector2(0, layer[2])
		for i in pts.size():
			draw_circle(pts[i] + shift, float(layer[0]) / 2.0, layer[1])
			if i > 0:
				draw_line(pts[i - 1] + shift, pts[i] + shift, layer[1], layer[0])


## A filled shape with an ink outline.
func _shape(pts: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(pts, col)
	var loop := pts.duplicate()
	loop.append(pts[0])
	draw_polyline(loop, UiKit.OUTLINE, 5.0, true)
