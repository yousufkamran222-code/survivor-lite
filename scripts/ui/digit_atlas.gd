class_name DigitAtlas
extends Node
## Bakes the glyphs "0123456789.KM" (white with a dark outline, in the chunky
## display font) into one small texture once at startup, so damage numbers are
## same-texture quads that batch into one draw call instead of laying out text
## every frame. Tint per number with the modulate colour. Until baked, callers
## fall back to draw_string. Big values are drawn compact (12.4K, 3.1M).

const FONT_SIZE := 30
const OUTLINE := 7
const GLYPHS := "0123456789.KM"
const DISPLAY_FONT := "res://assets/raw/lilita_one/LilitaOne-Regular.ttf"  # = UiKit.DISPLAY_FONT

var texture: Texture2D
var baked := false
## A second atlas can bake other glyphs at another size (the HUD's streak
## counter). `columns` keeps the texture within the 512 px budget.
var px := FONT_SIZE
var edge := OUTLINE
var glyphs := GLYPHS
var columns := 0  # 0 = one row
var cell := Vector2(24, 40)
var advance := 18.0  # distance between digit centres at scale 1
var _adv := PackedFloat32Array()  # per-glyph advance (the dot is narrow)
var _laid := {}  # number -> [glyph indices, width at scale 1]: the same few hundred numbers come up all fight
var _srcs: Array[Rect2] = []


func bake() -> void:
	# The display font by path (not UiKit: tool scripts compile this without the autoloads UiKit uses).
	var font: Font = load(DISPLAY_FONT)
	if font == null:
		font = ThemeDB.fallback_font
	var w := 0.0
	for ch in glyphs:
		w = maxf(w, font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	advance = font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x - 1.0
	_adv.resize(glyphs.length())
	for i in glyphs.length():
		_adv[i] = font.get_string_size(glyphs[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x - 1.0
	cell = Vector2(ceilf(w) + edge * 2 + 2, px + edge * 2)
	var cols := glyphs.length() if columns <= 0 else columns
	var vp := SubViewport.new()
	vp.size = Vector2i(int(cell.x) * cols, int(cell.y) * ceili(float(glyphs.length()) / cols))
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var painter := Control.new()
	painter.size = Vector2(vp.size)
	painter.draw.connect(func() -> void:
		for d in glyphs.length():
			var gw := font.get_string_size(glyphs[d], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var base := _src(d).position + Vector2((cell.x - gw) / 2.0, edge + px * 0.82)
			painter.draw_string_outline(font, base, glyphs[d], HORIZONTAL_ALIGNMENT_LEFT, -1, px, edge, Color(0.04, 0.03, 0.1, 0.95))
			painter.draw_string(font, base, glyphs[d], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE))
	vp.add_child(painter)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null and not img.is_empty():
		texture = ImageTexture.create_from_image(img)
		baked = true
	vp.queue_free()


## "26890" -> "26.9K": at most 3 significant digits above 9,999.
static func compact(value: int) -> String:
	if value < 10000:
		return str(value)
	if value < 1000000:
		var k := value / 1000.0
		return ("%.1fK" % k) if k < 100.0 else ("%dK" % int(k))
	var m := value / 1000000.0
	return ("%.1fM" % m) if m < 100.0 else ("%dM" % int(m))


func _src(d: int) -> Rect2:
	var cols := glyphs.length() if columns <= 0 else columns
	return Rect2(Vector2(d % cols, d / cols) * cell, cell)


## Draws a non-negative integer centred at `c`; `height` in pixels.
func draw_number(ci: CanvasItem, value: int, c: Vector2, height: float, col: Color) -> void:
	var l := _lay(value)
	var k := height / cell.y
	var x := c.x - float(l[1]) * k / 2.0
	var top := c.y - height / 2.0
	var size := cell * k
	var ids: PackedInt32Array = l[0]
	for d in ids:
		var a := _adv[d] * k
		ci.draw_texture_rect_region(texture, Rect2(x + (a - size.x) / 2.0, top, size.x, size.y), _srcs[d], col)
		x += a


## How wide draw_number draws this number.
func number_width(value: int, height: float) -> float:
	return float(_lay(value)[1]) * height / cell.y


func _lay(value: int) -> Array:
	var got: Variant = _laid.get(value)
	if got != null:
		return got
	if _laid.size() > 600:
		_laid.clear()
	if _srcs.is_empty():
		for d in glyphs.length():
			_srcs.append(_src(d))
	var s := compact(value)
	var ids := PackedInt32Array()
	for ch in s:
		ids.append(glyphs.find(ch))
	var out := [ids, width_of(s, 1.0)]
	_laid[value] = out
	return out


## Draws `s` (only baked glyphs) like draw_string at font size `size` with the
## baseline's right end at `at`, without laying any text out.
func draw_right(ci: CanvasItem, s: String, at: Vector2, size: float, col: Color) -> void:
	var k := size / px
	_draw_glyphs(ci, s, at.x - width_of(s, k), at.y - (edge + px * 0.82) * k, k, col)


func width_of(s: String, k: float) -> float:
	var total := 0.0
	for ch in s:
		total += _adv[glyphs.find(ch)] * k
	return total


func _draw_glyphs(ci: CanvasItem, s: String, x: float, top: float, k: float, col: Color) -> void:
	var size := cell * k
	for ch in s:
		var d := glyphs.find(ch)
		var a := _adv[d] * k
		ci.draw_texture_rect_region(texture, Rect2(Vector2(x + (a - size.x) / 2.0, top), size), _src(d), col)
		x += a
