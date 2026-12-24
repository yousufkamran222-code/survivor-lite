class_name StageArt
extends Button
## The campaign menu's picture: the chosen stage's boss looming behind your
## cell, on a glow in the stage's colour. Tapping it opens the stage's details.
## Main gives it the boss portrait; drawn in code, no image files of its own.

static var _glow: Texture2D  # kept: a texture made inside _draw is freed before it renders

var accent := Color("#5ce1e6")
var look := {}  # Cosmetics.look: the hero wears your shape and colour
var _boss: Control
var _hero: Control
var _info: Control
var _t := 0.0
## "Living Specimen" (overhaul): the picture is a view down a microscope, a
## round lens holding the organ's tissue, the boss and your cell.
var lens := false
var floor_tex: Texture2D = null
var lens_tag := ""  # "SPECIMEN 03"


func _init() -> void:
	for st in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED  # the tissue inside the lens tiles
	_hero = _layer(_draw_hero)
	_info = _layer(_draw_info)
	resized.connect(_layout)
	_layout()


func _layer(draw_fn: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(draw_fn)
	add_child(c)
	return c


## The boss to show (a Main._boss_portrait), behind the hero.
func set_stage(portrait: Control, col: Color) -> void:
	accent = col
	if is_instance_valid(_boss):
		_boss.queue_free()
	_boss = portrait
	add_child(_boss)
	move_child(_boss, 0)
	_layout()
	queue_redraw()


## The lens radius: the picture's height, or its square size.
func lens_radius() -> float:
	var h := size.y if size.y > 0.0 else custom_minimum_size.y
	var w := size.x if size.x > 0.0 else maxf(custom_minimum_size.x, custom_minimum_size.y)
	return maxf(minf(w, h) / 2.0 - 18.0, 60.0)


func boss_size() -> float:
	if lens:
		return (maxf(minf(custom_minimum_size.x if custom_minimum_size.x > 0.0 else custom_minimum_size.y, custom_minimum_size.y) / 2.0 - 18.0, 60.0)) * 1.4
	return minf(custom_minimum_size.y * 1.18, 470.0)  # the sprite keeps a margin of its own


func _radius() -> float:
	if lens:
		return lens_radius() * 0.29
	return minf(size.y * 0.27, 108.0)


func _layout() -> void:
	if is_instance_valid(_boss):
		_boss.position = _boss_pos()


func _boss_pos() -> Vector2:
	if lens:
		var lr := lens_radius()
		return size / 2.0 + Vector2(lr * 0.24, -lr * 0.16) - _boss.size / 2.0
	var c := size / 2.0 + Vector2(_radius() * 1.1, -size.y * 0.04)
	return c - _boss.size / 2.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	if is_instance_valid(_boss):
		_boss.position = _boss_pos() + Vector2(0, sin(_t * 1.5) * 6.0)
	if _hero != null:
		_hero.queue_redraw()


func _draw() -> void:
	if _glow == null:
		_glow = ShapeTextures.glow(128)
	if lens:
		_draw_lens_field()
		return
	var c := size / 2.0
	var g := size.y * 1.25
	draw_texture_rect(_glow, Rect2(c - Vector2(g, g) / 2.0, Vector2(g, g)), false, Color(accent, 0.42))
	draw_texture_rect(_glow, Rect2(c + Vector2(-g * 0.36, size.y * 0.24), Vector2(g * 0.72, size.y * 0.26)), false, Color(0, 0, 0, 0.75))


func _draw_hero() -> void:
	var r := _radius()
	var p := size / 2.0 + Vector2(-r * 0.9, size.y * 0.17 + sin(_t * 2.1 + 1.0) * 5.0)
	if lens:
		var lr := lens_radius()
		p = size / 2.0 + Vector2(-lr * 0.27, lr * 0.3 + sin(_t * 2.1 + 1.0) * 5.0)  # (the headband's tails stay inside)
		for k in 14:  # motes drifting through the focal plane
			var a := k * 2.39996 + _t * (0.03 + 0.004 * (k % 5))
			var d := lr * (0.18 + 0.76 * fposmod(k * 0.381966, 1.0))
			var mr := 3.0 + (k % 4) * 2.5
			_hero.draw_texture_rect(_glow, Rect2(size / 2.0 + Vector2.from_angle(a) * d - Vector2(mr, mr) * 2.0, Vector2(mr, mr) * 4.0), false, Color(1, 1, 1, 0.22))
	_hero.draw_texture_rect(_glow, Rect2(p + Vector2(-r * 1.5, r * 0.6), Vector2(r * 3.0, r * 0.9)), false, Color(0, 0, 0, 0.8))
	var head := Vector2(1, -0.3).normalized()
	HeroArt.draw(_hero, p, r, HeroArt.shape_of(look.get("shape", {})), look.get("skin", {}),
		{"head": head, "ang": head.angle(), "look": head, "speed": 0.45, "t": _t, "chomp": 0.0})


## The tissue on the slide, lit from below, darkening towards the rim.
func _draw_lens_field() -> void:
	var c := size / 2.0
	var r := lens_radius()
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in 72:
		var v := Vector2.from_angle(TAU * k / 72.0) * r
		pts.append(c + v)
		uvs.append((v + Vector2(r, r)) / 420.0)
	if floor_tex != null:
		draw_colored_polygon(pts, Color(1.35, 1.35, 1.4), uvs, floor_tex)
	else:
		draw_colored_polygon(pts, Color("#1c4356"))
	var g := r * 1.5
	draw_texture_rect(_glow, Rect2(c - Vector2(g, g) / 1.6, Vector2(g, g) * 1.25), false, Color(accent.lightened(0.35), 0.55))
	for k in 7:  # the eyepiece falloff
		draw_arc(c, r - 4.0 - k * r * 0.022, 0.0, TAU, 72, Color(0, 0.02, 0.05, 0.42 * (1.0 - k / 7.0)), r * 0.026)


## The rim, the reticle and the lab marks, drawn over everything in the lens.
func _draw_scope() -> void:
	var c := size / 2.0
	var r := lens_radius()
	_info.draw_arc(c, r + 7.0, 0.0, TAU, 96, Color("#02070d"), 16.0, true)
	_info.draw_arc(c, r + 15.0, 0.0, TAU, 96, Color("#3d6878"), 5.0, true)
	_info.draw_arc(c, r - 1.0, 0.0, TAU, 96, SpecimenArt.RIM, 2.5, true)
	_info.draw_arc(c, r + 15.0, PI * 1.08, PI * 1.38, 24, Color(1, 1, 1, 0.55), 5.0, true)  # glint
	var col := Color(SpecimenArt.RIM, 0.55)
	for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:  # crosshair stubs with graduations
		var n := side.orthogonal()
		_info.draw_line(c + side * r, c + side * (r * 0.8), col, 2.0)
		for k in 5:
			var at := c + side * (r * (0.99 - 0.045 * k))
			_info.draw_line(at - n * (9.0 if k % 2 == 0 else 5.0), at + n * (9.0 if k % 2 == 0 else 5.0), col, 2.0)
	var font := UiKit.display_font()
	var fs := UiKit.fs(20)
	_info.draw_string_outline(font, Vector2(c.x - r, c.y - r * 0.66), lens_tag, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, 6, SpecimenArt.INK)
	_info.draw_string(font, Vector2(c.x - r, c.y - r * 0.66), lens_tag, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, SpecimenArt.PAPER)
	var y := c.y + r * 0.72  # scale bar
	_info.draw_line(Vector2(c.x - 40.0, y), Vector2(c.x + 40.0, y), Color.WHITE, 4.0)
	_info.draw_line(Vector2(c.x - 40.0, y - 8.0), Vector2(c.x - 40.0, y + 8.0), Color.WHITE, 3.0)
	_info.draw_line(Vector2(c.x + 40.0, y - 8.0), Vector2(c.x + 40.0, y + 8.0), Color.WHITE, 3.0)
	_info.draw_string_outline(font, Vector2(c.x - 80.0, y + 26.0), "10 µm", HORIZONTAL_ALIGNMENT_CENTER, 160.0, fs, 5, SpecimenArt.INK)
	_info.draw_string(font, Vector2(c.x - 80.0, y + 26.0), "10 µm", HORIZONTAL_ALIGNMENT_CENTER, 160.0, fs, Color.WHITE)


## A small "i" in the corner says the picture can be tapped.
func _draw_info() -> void:
	var p := Vector2(size.x / 2.0 + size.y * 0.66, size.y - 34.0)
	p.x = minf(p.x, size.x - 34.0)
	if lens:
		_draw_scope()
		p = size / 2.0 + Vector2(0.707, 0.707) * (lens_radius() + 2.0)
	_info.draw_circle(p, 23.0, Color("#02070d") if lens else Color("#140a24"))
	_info.draw_circle(p, 19.0, Color("#2f7f99") if lens else Color("#6a54c8"))
	_info.draw_circle(p + Vector2(0, -8), 3.6, Color.WHITE)
	_info.draw_rect(Rect2(p + Vector2(-3.2, -2), Vector2(6.4, 13)), Color.WHITE)
