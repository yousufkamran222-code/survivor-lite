class_name MedalArt
extends RefCounted
## A trophy medal drawn in code around the game's own painted art (germs,
## boss, chest, pickups, your cell), so the medals add nothing to the
## download. Used by the Trophy Room, the results screen and the HUD banner.

const METALS := {
	"bronze": [Color("#d98a4e"), Color("#ffc08a"), Color("#8a4a22")],
	"silver": [Color("#c3cde0"), Color("#ffffff"), Color("#6c7896")],
	"gold": [Color("#ffc93c"), Color("#fff0a8"), Color("#a86f0c")],
	"": [Color("#4a4470"), Color("#6a6394"), Color("#2a2546")],  # not earned yet
}
const INK := Color("#140a24")
const SHADE := Color(0.36, 0.33, 0.55)  # an emblem still to earn
const OVERHAUL := "res://assets/processed/overhaul/"

## Set once by the game: the enemy defs (germ atlas rows) and the worn look.
static var enemies: Array = []
static var look: Dictionary = {}

static var _disc: Texture2D
static var _tex := {}


static func _load(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(OVERHAUL + name)
	return _tex[name]


static func metal_color(metal: String) -> Color:
	return METALS.get(metal, METALS[""])[0]


static func _dot(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if _disc == null:
		_disc = ShapeTextures.disc(128)
	ci.draw_texture_rect(_disc, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


## `c` the disc's centre, `r` its radius. `metal` "" = not earned (the emblem
## is a shadow). `progress` 0..1 draws a ring toward the next tier (< 0: none).
## `ribbon` hangs two tails below the disc (they reach about 1.55 r down).
static func draw(ci: CanvasItem, c: Vector2, r: float, emblem: String, accent: Color, metal: String, progress: float = -1.0, ribbon: bool = true) -> void:
	var m: Array = METALS.get(metal, METALS[""])
	var earned := metal != ""
	if ribbon:
		var rc := accent if earned else Color("#3a3360")
		for side in [-1.0, 1.0]:
			var top := c + Vector2(side * r * 0.34, r * 0.45)
			var pts := PackedVector2Array([
				top + Vector2(-r * 0.3, 0), top + Vector2(r * 0.3, 0),
				top + Vector2(side * r * 0.34 + r * 0.3, r * 1.08),
				top + Vector2(side * r * 0.34, r * 0.82),
				top + Vector2(side * r * 0.34 - r * 0.3, r * 1.08)])
			ci.draw_colored_polygon(pts, rc.darkened(0.12 if side < 0.0 else 0.0))
			pts.append(pts[0])
			ci.draw_polyline(pts, INK, maxf(2.0, r * 0.045), true)
	_dot(ci, c + Vector2(0, r * 0.09), r * 1.02, Color(0, 0, 0, 0.35))  # drop shadow
	_dot(ci, c, r, INK)
	_dot(ci, c, r * 0.94, m[2])
	_dot(ci, c + Vector2(0, -r * 0.035), r * 0.90, m[0])
	ci.draw_arc(c, r * 0.84, PI * 1.08, PI * 1.72, 20, Color(m[1], 0.95), maxf(2.0, r * 0.07), true)  # the shine
	if earned:  # studs round the rim
		for k in 12:
			_dot(ci, c + Vector2.from_angle(TAU * k / 12.0 + 0.26) * r * 0.83, r * 0.035, m[1])
	_dot(ci, c, r * 0.74, INK)
	var face := accent.darkened(0.55) if earned else Color("#211c3a")
	_dot(ci, c, r * 0.70, face)
	_dot(ci, c + Vector2(0, -r * 0.06), r * 0.52, Color(accent, 0.28 if earned else 0.06))
	_emblem(ci, c, r * 0.62, emblem, accent, earned)
	if progress >= 0.0:
		ci.draw_arc(c, r * 1.11, 0, TAU, 40, Color(1, 1, 1, 0.12), maxf(3.0, r * 0.09), true)
		if progress > 0.005:
			ci.draw_arc(c, r * 1.11, -PI / 2.0, -PI / 2.0 + TAU * clampf(progress, 0.0, 1.0), 40, Color("#7cff9b"), maxf(3.0, r * 0.09), true)


static func _sprite(ci: CanvasItem, tex: Texture2D, src: Rect2, c: Vector2, half: float, col: Color) -> void:
	ci.draw_texture_rect_region(tex, Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0), src, col)


static func _germ(ci: CanvasItem, c: Vector2, r: float, id: String, earned: bool) -> void:
	var tex := _load("germs_df.png")
	var row := 0
	for i in enemies.size():
		if str(enemies[i].id) == id:
			row = i
	var cell := tex.get_width() / 16.0
	var body := GameData.color(str(enemies[row].color)) if row < enemies.size() else Color.WHITE
	var half := r * 1.35  # (a germ fills about 0.6 of its atlas cell)
	_sprite(ci, tex, Rect2(4 * cell, row * cell, cell, cell), c, half, body if earned else SHADE)
	_sprite(ci, tex, Rect2(4 * cell, (row + enemies.size()) * cell, cell, cell), c, half, Color.WHITE if earned else SHADE)


static func _cell(ci: CanvasItem, c: Vector2, r: float, earned: bool) -> void:
	if not earned:
		_dot(ci, c, r * 0.66, SHADE)
		return
	var head := Vector2.from_angle(0.15)
	HeroArt.draw(ci, c, r * 0.62, HeroArt.shape_of(look.get("shape", {})), look.get("skin", {}),
		{"head": head, "ang": 0.15, "look": head, "speed": 0.3, "t": 1.0})


static func _emblem(ci: CanvasItem, c: Vector2, r: float, emblem: String, accent: Color, earned: bool) -> void:
	var kind := emblem.get_slice(":", 0)
	var arg := emblem.get_slice(":", 1) if emblem.contains(":") else ""
	var white := Color.WHITE if earned else SHADE
	match kind:
		"germ":
			_germ(ci, c, r, arg, earned)
		"boss":
			var tex := _load("boss_df.png")
			var cell := tex.get_width() / 16.0
			_sprite(ci, tex, Rect2(4 * cell, 0, cell, cell), c, r * 1.3, Color("#ff2d55") if earned else SHADE)
			_sprite(ci, tex, Rect2(4 * cell, cell, cell, cell), c, r * 1.3, white)
		"pickup":
			var cell: int = {"heal": 0, "heart": 0, "bomb": 1, "vacuum": 2}.get(arg, 0)
			_sprite(ci, _load("pickups.png"), Rect2(cell * 128, 0, 128, 128), c, r * 1.02, white)
		"chest":
			_sprite(ci, _load("chest.png"), Rect2(256, 256, 128, 128), c + Vector2(0, -r * 0.08), r * 1.12, white)
		"gem":
			var tex := _load("gem.png")
			_sprite(ci, tex, Rect2(Vector2.ZERO, tex.get_size()), c, r * 1.25, accent if earned else SHADE)
		"antibody":
			var tex := _load("antibody.png")
			_sprite(ci, tex, Rect2(Vector2.ZERO, tex.get_size()), c, r * 1.05, accent.lightened(0.35) if earned else SHADE)
			if earned:
				_star(ci, c + Vector2(r * 0.52, -r * 0.5), r * 0.3, Color("#ffe27a"))
		"calendar":
			var s := r * 0.62
			var page := Rect2(c + Vector2(-s, -s * 0.8), Vector2(s * 2.0, s * 1.75))
			ci.draw_rect(page.grow(maxf(2.0, r * 0.07)), INK)
			ci.draw_rect(page, white)
			ci.draw_rect(Rect2(page.position, Vector2(page.size.x, s * 0.5)), Color("#ff4d6d") if earned else SHADE.darkened(0.2))
			for x in [-0.5, 0.5]:
				ci.draw_rect(Rect2(c + Vector2(x * s - r * 0.06, -s * 1.05), Vector2(r * 0.12, s * 0.45)), INK)
			for k in 6:
				_dot(ci, page.position + Vector2(s * 0.42 + (k % 3) * s * 0.58, s * 0.85 + (k / 3) * s * 0.55), r * 0.1, accent.darkened(0.25) if earned else SHADE.darkened(0.3))
		"champion":
			_cell(ci, c + Vector2(0, r * 0.2), r * 0.9, earned)
			var cc := Color("#ffd166") if earned else SHADE.lightened(0.15)
			var w := r * 0.5
			var y := c.y - r * 0.55
			var crown := PackedVector2Array([Vector2(c.x - w, y + r * 0.22), Vector2(c.x - w * 1.08, y - r * 0.24),
				Vector2(c.x - w * 0.45, y - r * 0.02), Vector2(c.x, y - r * 0.36), Vector2(c.x + w * 0.45, y - r * 0.02),
				Vector2(c.x + w * 1.08, y - r * 0.24), Vector2(c.x + w, y + r * 0.22)])
			ci.draw_colored_polygon(crown, cc)
			crown.append(crown[0])
			ci.draw_polyline(crown, INK, maxf(2.0, r * 0.07), true)
		"dash":
			for k in 3:
				var y := (k - 1) * r * 0.42
				ci.draw_line(c + Vector2(-r * (1.02 - 0.12 * absf(k - 1.0)), y), c + Vector2(-r * 0.35, y), Color(accent.lightened(0.4), 0.9) if earned else SHADE, maxf(3.0, r * 0.13), true)
			_cell(ci, c + Vector2(r * 0.24, 0), r * 0.9, earned)
		_:  # hero
			_cell(ci, c, r, earned)


static func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		pts.append(c + Vector2.from_angle(-PI / 2.0 + TAU * k / 10.0) * (r if k % 2 == 0 else r * 0.45))
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, INK, maxf(1.5, r * 0.14), true)


## A medal as a Control, `px` wide (the ribbon hangs inside its height). A
## medal with gold waiting turns rays behind itself.
class Medal extends Control:
	var emblem := "hero"
	var accent := Color.WHITE
	var metal := ""
	var progress := -1.0
	var ribbon := true
	var glowing := false
	var _t := 0.0
	var _rays: Texture2D

	static func make(emblem_key: String, col: Color, metal_key: String, px: float, ring: float = -1.0, with_ribbon: bool = true) -> Medal:
		var m := Medal.new()
		m.emblem = emblem_key
		m.accent = col
		m.metal = metal_key
		m.progress = ring
		m.ribbon = with_ribbon
		m.custom_minimum_size = Vector2(px, px * (1.2 if with_ribbon else 1.0))
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return m

	func _ready() -> void:
		set_process(glowing)
		if glowing:
			_rays = load(MedalArt.OVERHAUL + "chest_rays.png")

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var r := minf(size.x, size.y / (1.2 if ribbon else 1.0)) * 0.41
		var c := Vector2(size.x / 2.0, r * 1.18)
		if glowing and _rays != null:
			var half := r * (1.75 + 0.08 * sin(_t * 4.0))
			draw_set_transform(c, _t * 0.7, Vector2.ONE)
			draw_texture_rect(_rays, Rect2(-half, -half, half * 2.0, half * 2.0), false, Color(1.0, 0.86, 0.45, 0.7))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		MedalArt.draw(self, c, r, emblem, accent, metal, progress, ribbon)
