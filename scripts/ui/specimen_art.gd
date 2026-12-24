class_name SpecimenArt
extends RefCounted
## "Living Specimen" look (overhaul builds): the shared pieces of the
## under-the-microscope style. Drawn with Strokes / textured quads only.

const INK := Color("#04121c")
const GLASS := Color(0.04, 0.12, 0.18, 0.62)
const RIM := Color("#8fe9ff")
const PAPER := Color("#eaf4f2")
const PAPER_INK := Color("#10303c")
const HEALTHY := Color("#6dffa8")
const HURT := Color("#ffb547")
const DYING := Color("#ff3d5e")


## A translucent plate (one style box: overlapping translucent shapes show seams).
static func plate(ci: CanvasItem, r: Rect2, radius: int, col: Color) -> void:
	var key := "%d|%s" % [radius, col.to_html()]
	if not _plates.has(key):
		_plates[key] = UiKit._box(col, radius, 0)
	ci.draw_style_box(_plates[key], r)


static var _plates := {}


## A round or capsule glass button in every state (hover brightens it).
static func glass_button(b: Button, radius: int, ring: Color = RIM) -> void:
	for st in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		var lit: bool = st in ["hover", "hover_pressed", "pressed"]
		var sb := UiKit._box(Color(0.18, 0.4, 0.52, 0.95) if lit else Color(0.06, 0.16, 0.24, 0.94), radius, 0)
		sb.set_border_width_all(3)
		sb.border_color = ring
		b.add_theme_stylebox_override(st, sb)


static func hp_color(f: float) -> Color:
	return HEALTHY if f > 0.6 else (HURT if f > 0.3 else DYING)


## A gauge ring: dark bed, track, then the filled part clockwise from the top.
static func gauge(ci: CanvasItem, c: Vector2, r: float, f: float, col: Color, width: float, pts: int = 56) -> void:
	Strokes.arc(ci, c, r, 0.0, TAU, pts, Color(INK, 0.6), width + 5.0)
	Strokes.arc(ci, c, r, 0.0, TAU, pts, Color(1, 1, 1, 0.14), width)
	if f > 0.0:
		Strokes.arc(ci, c, r, -PI / 2.0, -PI / 2.0 + TAU * clampf(f, 0.0, 1.0), maxi(4, int(pts * f)), col, width)


## Cuts across a ring (membrane segments, boss phase marks).
static func ticks(ci: CanvasItem, c: Vector2, r: float, at: Array, width: float, col: Color, thick: float = 3.0) -> void:
	for f in at:
		var d := Vector2.from_angle(-PI / 2.0 + TAU * float(f))
		ci.draw_line(c + d * (r - width / 2.0 - 1.0), c + d * (r + width / 2.0 + 1.0), col, thick)
