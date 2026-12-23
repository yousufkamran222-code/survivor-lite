class_name UiKit
extends RefCounted
## Builds the UI theme and common widgets in code (no .tscn editing needed).
## Sizes are for a 720x1280 portrait canvas; buttons are thumb-sized.
##
## Look (2026-11-06, "glossy chunky"): buttons are generated glossy 9-slice
## textures (dark outline, lighter top with a gloss band, a thick darker 3D
## bottom edge that sinks when pressed); titles, buttons, numbers and chips
## use Lilita One (OFL) with a thick dark outline; cards are
## lighter than the deep background, with a border and a soft shadow.

const DISPLAY_FONT := "res://assets/raw/lilita_one/LilitaOne-Regular.ttf"  # OFL (Yousuf allowed OFL fonts, 2026-11-06)
const OUTLINE := Color("#140a24")  # outline around display text and buttons
## Button kinds: [face colour, text colour].
const KINDS := {
	"primary": [Color("#ffd166"), Color("#3a2200")],
	"secondary": [Color("#6a54c8"), Color("#ffffff")],
	"positive": [Color("#3ddc84"), Color("#ffffff")],
	"danger": [Color("#ff5d73"), Color("#ffffff")],
}
const EDGE := 9  # px of 3D bottom edge (3 when pressed)

static var _display: Font
## Height (px) the canvas lost in the CrazyGames landscape layout (1280 minus
## its height; 0 everywhere else). Tall scrolling screens shrink their list by
## part of it (`tall`) so they fit and keep the bigger text. Set by Main.
static var trim := 0.0
## CrazyGames desktop (landscape) layout: screens may use wider grids and two
## columns (Main sets it with the orientation).
static var wide := false
## Smallest font size any text is drawn at (logical px; 0 = none). Main sets it
## on the CrazyGames build: their smallest frame is 800x450, where the 900-tall
## canvas is drawn at half size, so 22 is their 11 px minimum.
static var min_fs := 0
## Desktop hover feedback (CrazyGames build without a touchscreen; set by Main):
## every button grows a little and brightens under the mouse (`hover_feedback`).
static var hover := false
## crazygamesv3 W7 polish (overhaul builds; set by Main): screens slide in,
## hovered controls tick, item names use the display font.
static var motion := false
static var _last_screen := ""
static var _gloss := {}


## A text size raised to the legibility floor (`min_fs`).
static func fs(size: int) -> int:
	return maxi(size, min_fs)


static func display_font() -> Font:
	if _display == null:
		var f: FontFile = load(DISPLAY_FONT)
		if f != null:
			f.fallbacks = [ThemeDB.fallback_font]  # any glyph Lilita lacks (arrows etc.)
		_display = f if f != null else ThemeDB.fallback_font
	return _display


static func make_theme(pal: Dictionary) -> Theme:
	var t := Theme.new()
	t.default_font_size = 30
	var face: Color = KINDS.secondary[0]
	for s in ["normal", "hover", "focus"]:
		t.set_stylebox(s, "Button", gloss(face))
	t.set_stylebox("pressed", "Button", gloss(face, true))
	t.set_stylebox("hover_pressed", "Button", gloss(face, true))
	t.set_stylebox("disabled", "Button", gloss(face.lerp(Color("#4a4462"), 0.7)))
	t.set_font("font", "Button", display_font())
	t.set_constant("outline_size", "Button", 8)
	t.set_color("font_outline_color", "Button", OUTLINE)
	t.set_color("font_color", "Button", pal.text)
	t.set_color("font_hover_color", "Button", pal.text)
	t.set_color("font_pressed_color", "Button", pal.text)
	t.set_color("font_focus_color", "Button", pal.text)
	t.set_color("font_disabled_color", "Button", Color(pal.text, 0.5))
	t.set_stylebox("panel", "PanelContainer", card(pal.ui_panel))
	t.set_color("font_color", "Label", pal.text)
	# W7: desktop tooltips on icon tiles (shop, Lab, Arsenal) look like our cards.
	t.set_stylebox("panel", "TooltipPanel", card(Color("#1f1738", 0.97), Color(1, 1, 1, 0.25), 12, 10))
	t.set_color("font_color", "TooltipLabel", pal.text)
	t.set_font_size("font_size", "TooltipLabel", fs(20))
	_theme = t
	return t


## W7: an item name (weapon, shop upgrade, Lab node) in the display font with
## a thin outline, like the titles (body font outside the overhaul).
static func item_name(l: Label) -> Label:
	return display(l, 4) if motion else l


## W7: a hover tooltip on desktop (overhaul builds with a mouse); nothing on touch.
## QA Q5: our own tip, placed under the control (above it, or beside it, when
## there is no room) so it never covers what it describes: Godot's tooltip
## opens at the mouse, on top of the hovered tile.
static func tip(c: Control, text: String) -> void:
	if not (motion and hover and text != ""):
		return
	c.set_meta("ui_tip", text)
	if c.has_meta("_tip_fb"):
		return
	c.set_meta("_tip_fb", true)
	c.mouse_entered.connect(func() -> void:
		_tip_n += 1
		var n := _tip_n
		var id := c.get_instance_id()  # the tile may be rebuilt before the delay ends
		c.get_tree().create_timer(TIP_DELAY_S).timeout.connect(func() -> void:
			var t := instance_from_id(id) as Control
			if n == _tip_n and t != null and t.is_visible_in_tree():
				_tip_show(t)))
	c.mouse_exited.connect(_tip_hide)
	c.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_tip_hide())
	c.visibility_changed.connect(func() -> void:
		if not c.is_visible_in_tree():
			_tip_hide())
	c.tree_exiting.connect(_tip_hide)


const TIP_DELAY_S := 0.45
const TIP_MAX_W := 560.0
static var _tip: PanelContainer
static var _tip_label: Label
static var _tip_n := 0
static var _theme: Theme


static func _tip_hide() -> void:
	_tip_n += 1
	if is_instance_valid(_tip):
		_tip.visible = false


static func _tip_show(c: Control) -> void:
	if not c.is_inside_tree():
		return
	if not is_instance_valid(_tip):
		var layer := CanvasLayer.new()
		layer.layer = 120
		layer.name = "UiTipLayer"
		_tip = PanelContainer.new()
		_tip.name = "UiTip"
		_tip.theme = _theme
		_tip.theme_type_variation = "TooltipPanel"
		_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tip_label = Label.new()
		_tip_label.theme_type_variation = "TooltipLabel"
		_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tip.add_child(_tip_label)
		layer.add_child(_tip)
		c.get_tree().root.add_child(layer)
	var text := str(c.get_meta("ui_tip", ""))
	_tip_label.text = text
	var font := _tip_label.get_theme_font("font")
	var fs := _tip_label.get_theme_font_size("font_size")
	var w := 0.0
	for line in text.split("\n"):
		w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	_tip_label.custom_minimum_size.x = minf(ceilf(w) + 2.0, TIP_MAX_W)
	_tip.size = Vector2.ZERO
	_tip.reset_size()
	var ts := _tip.get_combined_minimum_size()
	_tip.size = ts
	var xf := c.get_global_transform_with_canvas()
	_tip.position = tip_pos(Rect2(xf.origin, c.size * xf.get_scale()), ts, c.get_viewport().get_visible_rect().size)
	_tip.visible = true


## Where a tip of size `ts` goes for a control at `r` (screen space) in a
## window of size `vp`: centred under it, else above it, else beside it (a
## tile as tall as the window), always inside the window.
static func tip_pos(r: Rect2, ts: Vector2, vp: Vector2) -> Vector2:
	var gap := 8.0
	var p := Vector2(r.get_center().x - ts.x / 2.0, r.end.y + gap)
	if p.y + ts.y > vp.y - gap:
		p.y = r.position.y - gap - ts.y  # no room below: above
	if p.y < gap:  # no room above either: beside it
		p.y = clampf(r.get_center().y - ts.y / 2.0, gap, maxf(gap, vp.y - gap - ts.y))
		p.x = r.end.x + gap if r.end.x + gap + ts.x <= vp.x - gap else r.position.x - gap - ts.x
	return Vector2(clampf(p.x, gap, maxf(gap, vp.x - gap - ts.x)), p.y)


## A card surface: lighter than the background, a thin light border, a soft
## shadow underneath.
static func card(bg: Color, border: Color = Color(1, 1, 1, 0.1), radius: int = 24, margin: int = 22) -> StyleBoxFlat:
	var sb := _box(bg, radius, margin)
	sb.set_border_width_all(3)
	sb.border_color = border
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	return sb


## Gives a button the glossy chunky look: kind = primary | secondary |
## positive | danger (or pass `face` for any colour), display font + outline.
static func style_button(b: Button, kind: String = "secondary", font_size: int = 0, face: Color = Color(0, 0, 0, 0)) -> Button:
	var k: Array = KINDS.get(kind, KINDS.secondary)
	var c: Color = face if face.a > 0.0 else k[0]
	var fc: Color = k[1]
	for s in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(s, gloss(c))
	b.add_theme_stylebox_override("pressed", gloss(c, true))
	b.add_theme_stylebox_override("hover_pressed", gloss(c, true))
	b.add_theme_stylebox_override("disabled", gloss(c.lerp(Color("#4a4462"), 0.7)))
	for n in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(n, fc)
	b.add_theme_font_override("font", display_font())
	b.add_theme_constant_override("outline_size", 8 if fc.v > 0.5 else 0)
	if font_size > 0:
		b.add_theme_font_size_override("font_size", fs(font_size))
	press_feedback(b)
	return b


## Glossy 9-slice style for a face colour (cached). Pressed = a short 3D edge
## and the content pushed down, so the button "sinks".
static func gloss(face: Color, pressed: bool = false) -> StyleBoxTexture:
	var key := "%s|%s" % [face.to_html(), pressed]
	if _gloss.has(key):
		return _gloss[key]
	var edge := 3 if pressed else EDGE
	var r := 22
	var w := 64
	var h := 64 + edge
	var body_h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var out := OUTLINE
	var side := face.darkened(0.38)
	var top := face.lightened(0.24)
	for y in h:
		for x in w:
			var d := _rr_dist(Vector2(x + 0.5, y + 0.5), Vector2(w, h), r)
			if d > 0.5:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var a := clampf(0.5 - d, 0.0, 1.0)
			var c: Color
			if d > -3.0:
				c = out
			elif y >= body_h - 2:
				c = side  # the 3D edge
			else:
				var t := float(y) / body_h
				c = top.lerp(face, t)
				# Gloss: a soft light band in the upper part of the face.
				var gd := _rr_dist(Vector2(x + 0.5, y + 0.5) - Vector2(7, 6), Vector2(w - 14, body_h * 0.42), r - 8)
				if gd < 0.0:
					c = c.lerp(Color.WHITE, 0.36 * clampf(-gd / 3.0, 0.0, 1.0) * (1.0 - t * 1.6))
			img.set_pixel(x, y, Color(c, c.a * a))
	var tex := ImageTexture.create_from_image(img)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = r + 2
	sb.texture_margin_right = r + 2
	sb.texture_margin_top = r + 2
	sb.texture_margin_bottom = r + edge + 2
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 10 + (EDGE - edge)
	sb.content_margin_bottom = 10 + edge
	_gloss[key] = sb
	return sb


## A round glossy "cell" face (the stage map's nodes): outline, lighter top,
## a soft highlight, a darker lower rim and an optional bright ring. Drawn once
## per colour, scaled to the button.
static var _orbs := {}


static func orb(face: Color, ring: Color = Color(0, 0, 0, 0)) -> StyleBoxTexture:
	var key := "%s|%s" % [face.to_html(), ring.to_html()]
	if _orbs.has(key):
		return _orbs[key]
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) / 2.0
	var r := n / 2.0 - 1.0
	var inner := r - (10.0 if ring.a > 0.0 else 0.0)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			if d > r + 0.5:
				continue
			var col: Color
			if ring.a > 0.0 and d > inner + 3.0:
				col = ring
			elif d > inner - 4.0:
				col = OUTLINE
			else:
				var t := clampf((p.y - (c.y - inner)) / (inner * 2.0), 0.0, 1.0)
				col = face.lightened(0.28).lerp(face, clampf(t * 1.6, 0.0, 1.0))
				if p.distance_to(c - Vector2(0, inner * 0.12)) > inner * 0.86:  # the lower rim
					col = col.lerp(face.darkened(0.45), clampf((t - 0.45) * 2.2, 0.0, 1.0))
				var g := (p - (c - Vector2(inner * 0.22, inner * 0.48))) * Vector2(1.0, 2.1)
				if g.length() < inner * 0.5:  # the highlight
					col = col.lerp(Color.WHITE, 0.5 * clampf((inner * 0.5 - g.length()) / 6.0, 0.0, 1.0))
			img.set_pixel(x, y, Color(col, col.a * clampf(r + 0.5 - d, 0.0, 1.0)))
	var tex := ImageTexture.create_from_image(img)
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	_orbs[key] = sb
	return sb


## Signed distance to a rounded rectangle at the origin of size `size`.
static func _rr_dist(p: Vector2, size: Vector2, r: float) -> float:
	var c := size / 2.0
	var q := (p - c).abs() - (c - Vector2(r, r))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


static func _box(c: Color, radius: int, margin: int = 18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.7
	sb.content_margin_bottom = margin * 0.7
	return sb


## Full-screen dimmed overlay with a centred column. Returns [root, column].
## A scrolling list's height `h` (designed for the 1280-tall portrait canvas),
## shorter by `share` of `trim` in the landscape layout. Unchanged when trim is 0.
static func tall(h: float, share: float = 0.6) -> float:
	return maxf(h * 0.4, h - trim * share)


static func overlay(parent: Node, dim: float = 0.72) -> Array:
	var root := ColorRect.new()
	root.color = Color(0, 0, 0, dim)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	parent.add_child(root)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	col.custom_minimum_size = Vector2(600, 0)
	center.add_child(col)
	col.set_meta("_ov_center", center)  # W7: screen_in slides this (its parent is no container)
	KeyNav.register(root)  # keyboard menus: its buttons form one scope
	return [root, col]


## Text label. 34 px and up counts as a title/number: display font with a
## thick dark outline (the chunky look); smaller text stays in the readable
## body font.
static func label(text: String, size: int = 30, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", color)
	if size >= 34:
		l.add_theme_font_override("font", display_font())
		l.add_theme_constant_override("outline_size", maxi(8, size / 5))
		l.add_theme_color_override("font_outline_color", OUTLINE)
	return l


## Puts any label in the chunky display font with a dark outline.
static func display(l: Label, outline: int = 6) -> Label:
	l.add_theme_font_override("font", display_font())
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	return l


static func button(text: String, on_press: Callable, height: float = 96.0, kind: String = "") -> Button:
	var b := Button.new()
	b.text = text
	if kind != "":
		style_button(b, kind)
	b.custom_minimum_size = Vector2(0, height)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		on_press.call())
	press_feedback(b)
	return b


# ------------------------------------------------- motion and small widgets

## Squash and spring: a button squeezes while held and bounces back a
## little past full size on release (every glossy button gets this; safe to
## call twice).
static func press_feedback(b: Control) -> void:
	if b.has_meta("_press_fb"):
		return
	b.set_meta("_press_fb", true)
	b.resized.connect(func() -> void: b.pivot_offset = b.size / 2.0)
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			var tw := b.create_tween()
			if e.pressed:
				tw.tween_property(b, "scale", Vector2(0.93, 0.9), 0.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			else:
				var rest := float(b.get_meta("_hover_s", 1.0))  # back to the hover size if the mouse is still on it
				tw.tween_property(b, "scale", Vector2(1.05, 1.05) * rest, 0.09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				tw.tween_property(b, "scale", Vector2(rest, rest), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))


## Desktop hover: under the mouse a control springs up a little (less for big
## ones) and brightens (self_modulate, so entrance fades on modulate still
## work), with a pointing-hand cursor. Idempotent; disabled buttons don't react;
## `no_scale` keeps controls with their own scale animation (PLAY's pulse) still.
static func hover_feedback(c: Control, no_scale: bool = false) -> void:
	if c.has_meta("_hover_fb"):
		return
	c.set_meta("_hover_fb", true)
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.mouse_entered.connect(func() -> void:
		if c is BaseButton and c.disabled:
			return
		if motion:
			Sfx.play("tick", 0.03, 1.5)  # W7: a soft tick under the mouse
		var g := 1.0 if no_scale else 1.0 + clampf(10.0 / maxf(maxf(c.size.x, c.size.y), 1.0), 0.015, 0.06)
		c.set_meta("_hover_s", g)
		c.pivot_offset = c.size / 2.0
		var tw := c.create_tween().set_parallel(true)
		if not no_scale:
			tw.tween_property(c, "scale", Vector2(g, g), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "self_modulate", Color(1.15, 1.15, 1.15), 0.1))
	c.mouse_exited.connect(func() -> void:
		c.set_meta("_hover_s", 1.0)
		var tw := c.create_tween().set_parallel(true)
		if not no_scale:
			tw.tween_property(c, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "self_modulate", Color.WHITE, 0.12))


## Shows an overlay with a short fade; its column's parts pop in one after
## another (and, with `motion`, the column rises into place).
static func reveal(overlay: Array) -> void:
	var root: Control = overlay[0]
	var col: Control = overlay[1]
	root.visible = true
	root.modulate.a = 0.0
	root.create_tween().tween_property(root, "modulate:a", 1.0, 0.16)
	fade_in(col)
	_last_screen = ""  # the next menu screen after an overlay slides in again
	if motion:
		_slide(col, Vector2(0, 26))


## W7: a menu screen's entrance: the usual pop-in, plus (with `motion`) a short
## slide from the right when the screen changed (`key`), so moving between
## screens always looks the same. Rebuilding the same screen only pops.
static func screen_in(c: Control, key: String) -> void:
	fade_in(c)
	if motion and key != _last_screen:
		_slide(c, Vector2(44, 0))
	_last_screen = key


## Slides the overlay's centring box (found from `c` up) from `off` to rest.
static func _slide(c: Node, off: Vector2) -> void:
	var n := c
	for k in 4:
		if n == null:
			return
		if n.has_meta("_ov_center"):
			var center: Control = n.get_meta("_ov_center")
			# Slide by shifting both offsets of each axis equally: that moves the
			# full-rect box without fixing its size. (Writing `position` froze the
			# size of the moment into the offsets, so a column caught mid-rebuild,
			# e.g. a label wrapping at zero width, left the box thousands of px tall
			# and the menu off-screen after a run.)
			if center.has_meta("_slide_tw"):
				var old: Tween = center.get_meta("_slide_tw")
				if old != null and old.is_valid():
					old.kill()
			var tw := center.create_tween()
			tw.tween_method(func(k: float) -> void:
				var cur: Vector2 = off * (1.0 - k)
				center.offset_left = cur.x
				center.offset_right = cur.x
				center.offset_top = cur.y
				center.offset_bottom = cur.y, 0.0, 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			center.set_meta("_slide_tw", tw)
			return
		n = n.get_parent()


## Entrance for a screen built in place (menu, shop, Lab, settings ...): a
## container's children pop in one after another (fade + springy scale);
## anything else fades and settles as one.
static func fade_in(c: Control, delay: float = 0.0) -> void:
	if (c is BoxContainer or c is GridContainer) and c.get_child_count() > 1:
		stagger(c, delay)
		return
	_pop(c, delay, 0.97)


## Staggered entrance of a container's children (at most `max_items` get
## their own delay; the rest arrive with the last).
static func stagger(c: Control, delay: float = 0.0, step: float = 0.045, max_items: int = 10) -> void:
	var k := 0
	for ch in c.get_children():
		if ch is Control and ch.visible:
			_pop(ch, delay + step * mini(k, max_items), 0.9)
			k += 1


static func _pop(c: Control, delay: float, from_scale: float) -> void:
	c.modulate.a = 0.0
	c.scale = Vector2(from_scale, from_scale)
	if not c.resized.is_connected(_center_pivot.bind(c)):
		c.resized.connect(_center_pivot.bind(c))
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween().set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(delay).set_trans(Tween.TRANS_SINE)
	tw.tween_property(c, "scale", Vector2.ONE, 0.32).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func _center_pivot(c: Control) -> void:
	c.pivot_offset = c.size / 2.0


## Rounded panel with an optional coloured border.
static func panel(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 20, margin: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	# PASS, not the default STOP: panels inside a DragScroll must let the drag
	# through, or the list only scrolls from the gaps between them.
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_theme_stylebox_override("panel", card(bg, border if border.a > 0.0 else Color(1, 1, 1, 0.1), radius, margin))
	return p


## Small pill with text ("NEW", "EVOLVES", "x2 picks").
static func chip(text: String, bg: Color, fg: Color = Color(0.1, 0.06, 0.15), size: int = 17) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(bg, 12, 8)
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text, size, fg)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", display_font())
	p.add_child(l)
	return p


## Counts a label up from `from` to `to` (format with one %d), ticking.
## Counts a label from `from` to `to`. Returns the tween (null if there was
## nothing to count) so a caller can stop it early.
static func count_up(l: Label, from: int, to: int, dur: float, fmt: String, delay: float = 0.0, tick_pitch: float = 1.0) -> Tween:
	l.text = fmt % from
	if to <= from:
		l.text = fmt % to
		return null
	var last := [from]
	var tw := l.create_tween()
	tw.tween_interval(delay)
	tw.tween_method(func(f: float) -> void:
		var v := roundi(f)
		if v != last[0]:
			last[0] = v
			l.text = fmt % v
			Sfx.play("pickup", 0.0, tick_pitch + 0.5 * (f - from) / maxf(to - from, 1.0)), float(from), float(to), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	return tw

## W7: rolls a number label from what it shows now to `to` (either way), with
## soft ticks; `thousands` formats 12,345. Without `motion` it just sets it.
static func roll_to(l: Label, to: int, thousands: bool = false, dur: float = 0.45) -> void:
	var fmt := func(v: int) -> String: return Cosmetics._thousands(v) if thousands else str(v)
	var from := int(l.text.replace(",", "")) if l.text.replace(",", "").is_valid_int() else to
	if not motion or from == to or not l.is_inside_tree():
		l.text = fmt.call(to)
		return
	var last := [from]
	l.create_tween().tween_method(func(f: float) -> void:
		var v := roundi(f)
		if v != last[0]:
			last[0] = v
			l.text = fmt.call(v)
			Sfx.play("tick", 0.0, 1.3 + 0.4 * absf(f - from) / maxf(absf(to - from), 1.0)), float(from), float(to), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func fmt_time(t: float) -> String:
	var s := int(t)
	return "%d:%02d" % [s / 60, s % 60]


## Level pips: filled dots for owned levels, a bright one for the level you
## are about to get, hollow for the rest.
class Pips:
	extends Control
	var have := 0
	var next := 0
	var total := 5
	var accent := Color.WHITE

	func _draw() -> void:
		for k in total:
			var p := Vector2(9.0 + k * 20.0, size.y / 2.0)
			if k < have:
				draw_circle(p, 6.0, Color(accent, 0.9))
			elif k < next:
				draw_circle(p, 7.0, Color.WHITE)
			else:
				draw_arc(p, 6.0, 0, TAU, 16, Color(1, 1, 1, 0.35), 2.0)


## A card-style button: icon on the left, then title + level pips, body and
## an optional gold hint. The whole card is the tap target.
static func icon_card(icon: Control, title: String, body: String, hint: String, have: int, next: int, total: int, accent: Color, on_press: Callable, height: float = 150.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, height)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#3d2d6b")
	sb.set_corner_radius_all(18)
	sb.set_border_width_all(3)
	sb.border_color = Color(accent, 0.75)
	b.add_theme_stylebox_override("normal", sb)
	var sbp := sb.duplicate()
	sbp.bg_color = Color("#5a45a0")
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_stylebox_override("hover", sb)
	b.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		on_press.call())
	press_feedback(b)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	b.add_child(m)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 16)
	m.add_child(h)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	h.add_child(v)
	var t := _card_label(title, 26, Color.WHITE)
	v.add_child(t)
	if total > 1:
		var pips := Pips.new()
		pips.have = have
		pips.next = next
		pips.total = total
		pips.accent = accent
		pips.custom_minimum_size = Vector2(total * 20.0, 16)
		pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(pips)
	v.add_child(_card_label(body, 21, Color(1, 1, 1, 0.85)))
	if hint != "":
		v.add_child(_card_label(hint, 19, Color("#ffd166")))
	return b


static func _card_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## An icon on a soft glowing disc (level-up and chest cards).
static func glow_icon(key: String, col: Color, px: float, evolved: bool = false) -> GlowIcon:
	var g := GlowIcon.new()
	g.key = key
	g.color = col
	g.evolved = evolved
	g.custom_minimum_size = Vector2(px, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


class GlowIcon:
	extends Control
	var key := ""
	var color := Color.WHITE
	var evolved := false

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c, r, Color(color, 0.10))
		draw_circle(c, r * 0.82, Color(color, 0.14))
		IconArt.draw(self, key, c, r * 1.3, color, evolved)


# ------------------------------------------------- screen frame (2026-12-23)

## A menu screen's top bar: a compact BACK button, the title, and optional
## controls on the right (currency pills, a timer).
static func header(title: String, accent: Color, on_back: Callable, right: Array = [], title_size: int = 46) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var back := button("BACK", on_back, 68)
	back.name = "HeaderBack"
	back.custom_minimum_size.x = 128
	back.add_theme_font_size_override("font_size", fs(24))
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(back)
	var t := display(label(title, title_size, accent), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.clip_text = true
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(t)
	for c: Control in right:
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(c)
	return h


## A dark rounded pill for the header's right side (a timer, a count).
static func pill(text: String, border: Color, size: int = 22) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(Color(0.08, 0.05, 0.14, 0.85), 24, 16)
	sb.set_border_width_all(2)
	sb.border_color = Color(border, 0.7)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := display(label(text, size, Color.WHITE), 4)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


## An icon and an amount ("+150" beside a coin), for rewards and prices.
static func amount(icon_key: String, text: String, color: Color, size: int = 24, icon_px: float = 0.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var px := icon_px if icon_px > 0.0 else float(fs(size)) * 1.3
	var ic := UpgradeIcon.make(icon_key, color, px)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var l := display(label(text, size, color), 5)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h


## A chunky progress bar with its numbers inside.
static func bar(value: float, max_v: float, color: Color, height: float = 30.0, text: String = "") -> Bar:
	var b := Bar.new()
	b.frac = clampf(value / maxf(max_v, 1.0), 0.0, 1.0)
	b.color = color
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


class Bar:
	extends Control
	var frac := 0.0
	var color := Color.WHITE
	var text := ""

	func _draw() -> void:
		var r := size.y / 2.0
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.05, 0.03, 0.1, 0.85)
		bg.set_corner_radius_all(int(r))
		bg.set_border_width_all(3)
		bg.border_color = Color("#140a24")
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		var w := (size.x - 6.0) * frac
		if w > 1.0:
			var fill := StyleBoxFlat.new()
			fill.bg_color = color
			fill.set_corner_radius_all(int(r - 3.0))
			draw_style_box(fill, Rect2(3, 3, maxf(w, size.y - 6.0), size.y - 6.0))
			draw_rect(Rect2(r, 5, maxf(w - size.y + 3.0, 0.0), (size.y - 6.0) * 0.3), Color(1, 1, 1, 0.28))
		if text != "":
			var f := UiKit.display_font()
			var sz := UiKit.fs(int(size.y * 0.66))
			var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
			var at := Vector2((size.x - tw) / 2.0, size.y / 2.0 + sz * 0.34)
			draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 7, Color("#140a24"))
			draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color.WHITE)


## A popup's body: a bordered panel with a title, added to an overlay column.
## Returns the panel's content column.
static func modal(col: VBoxContainer, title: String, accent: Color, width: float = 560.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	var sb := card(Color("#1f1740", 0.98), Color(accent, 0.8), 30, 30)
	sb.shadow_size = 24
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size.x = width
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	panel.add_child(v)
	v.add_child(display(label(title, 46, accent), 10))
	col.add_child(panel)
	return v
