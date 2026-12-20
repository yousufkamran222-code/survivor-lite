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
var cell := Vector2(24, 40)
var advance := 18.0  # distance between digit centres at scale 1
var _adv := PackedFloat32Array()  # per-glyph advance (the dot is narrow)


func bake() -> void:
	# The display font by path (not UiKit: tool scripts compile this without the autoloads UiKit uses).
	var font: Font = load(DISPLAY_FONT)
	if font == null:
		font = ThemeDB.fallback_font
	var w := 0.0
	for ch in GLYPHS:
		w = maxf(w, font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	advance = font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x - 1.0
	_adv.resize(GLYPHS.length())
	for i in GLYPHS.length():
		_adv[i] = font.get_string_size(GLYPHS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x - 1.0
	cell = Vector2(ceilf(w) + OUTLINE * 2 + 2, FONT_SIZE + OUTLINE * 2)
	var vp := SubViewport.new()
	vp.size = Vector2i(int(cell.x) * GLYPHS.length(), int(cell.y))
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var painter := Control.new()
	painter.size = Vector2(vp.size)
	painter.draw.connect(func() -> void:
		for d in GLYPHS.length():
			var gw := font.get_string_size(GLYPHS[d], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
			var base := Vector2(d * cell.x + (cell.x - gw) / 2.0, OUTLINE + FONT_SIZE * 0.82)
			painter.draw_string_outline(font, base, GLYPHS[d], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE, Color(0.04, 0.03, 0.1, 0.95))
			painter.draw_string(font, base, GLYPHS[d], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE))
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


## Draws a non-negative integer centred at `c`; `height` in pixels.
func draw_number(ci: CanvasItem, value: int, c: Vector2, height: float, col: Color) -> void:
	var s := compact(value)
	var k := height / cell.y
	var total := 0.0
	for ch in s:
		total += _adv[GLYPHS.find(ch)] * k
	var x := c.x - total / 2.0
	var size := cell * k
	for ch in s:
		var d := GLYPHS.find(ch)
		var a := _adv[d] * k
		ci.draw_texture_rect_region(texture, Rect2(Vector2(x + a / 2.0, c.y) - size / 2.0, size), Rect2(d * cell.x, 0, cell.x, cell.y), col)
		x += a
