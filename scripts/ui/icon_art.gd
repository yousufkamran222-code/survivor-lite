class_name IconArt
extends RefCounted
## Chunky icons for upgrades, evolutions, permanent upgrades and menus, built
## in code (no image files; the same ink outline and shading as the chest).
## draw(ci, key, center, size, color): a badge with a coloured rim and a
## glyph; "bare_<key>" is the glyph alone. Content glyphs have their own
## colours (so things can be told apart), button glyphs take `color`; a grey or
## faded `color` turns the whole icon into that shade (locked). Evolved weapons
## have their own glyph, a gold rim and a star. Each icon is one triangle list
## (IconMesh), cached. Unknown keys fall back to a simple dot.

## Meta (permanent) upgrades reuse the glyph of the matching stat.
const META_KEYS := {
	"max_hp": "vitality", "might": "might", "haste": "haste", "armor": "armor",
	"regen": "regen", "move": "swift", "magnet": "magnet", "xp_gain": "growth",
	"gold_gain": "gold", "amount": "multishot", "dash_cd": "adrenaline",
	"dash_charges": "flagella2", "dash_damage": "lunge", "dash_decoy": "afterimage",
	"convert": "viral", "outbreak_tier": "outbreak",
	"evo_bolt": "bolt", "evo_orbit": "orbit", "evo_nova": "nova", "evo_chain": "chain",
	"evo_lash": "lash", "evo_mines": "mines", "evo_tcells": "tcells", "evo_ray": "ray",
}

const COLORS := {
	"bolt": Color("#e8fbff"), "orbit": Color("#9be7ff"), "nova": Color("#7cc6ff"), "chain": Color("#c8a6ff"), "lash": Color("#ffb3dc"), "mines": Color("#8affc1"), "tcells": Color("#b6ff5c"), "ray": Color("#ffcf6b"),
	"dash": Color("#5ce1e6"), "swarm": Color("#7cff9b"), "passive": Color("#ffd166"), "gold": Color("#ffd166"),
}


## Category colour for an upgrade id / def.
static func color_for(def: Dictionary) -> Color:
	var id: String = def.get("id", "")
	if COLORS.has(id):
		return COLORS[id]
	if def.has("modes"):
		return COLORS.swarm
	if id in ["flagella2", "lunge", "afterimage", "adrenaline", "volatile"]:
		return COLORS.dash
	return COLORS.passive


## Data names that share a drawing.
const ALIASES := {"shield": "armor", "dash": "flagella2", "evo_bolt": "bolt!"}
const CACHE_MAX := 600
static var _cache := {}  # "key|size|colour|evolved" -> [points, colors, indices]


static func draw(ci: CanvasItem, key: String, c: Vector2, size: float, col: Color, evolved: bool = false) -> void:
	var px := roundi(size)
	if px < 4:
		return
	var id := "%s|%d|%x|%d" % [key, px, col.to_rgba32(), int(evolved)]
	var m: Array = _cache.get(id, [])
	if m.is_empty():
		if _cache.size() >= CACHE_MAX:
			_cache.clear()
		m = build(key, px, col, evolved)
		_cache[id] = m
	if (m[0] as PackedVector2Array).is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), m[2], Transform2D(0.0, c) * (m[0] as PackedVector2Array), m[1])


## The mesh of one icon, centred on zero.
static func build(key: String, size: float, col: Color, evolved: bool = false) -> Array:
	var r := size * 0.5
	var bare := key.begins_with("bare_")  # no badge behind it (stamps, ticks)
	if bare:
		key = key.substr(5)
	var g := IconMesh.new()
	g.tint = col
	g.muted = col.a < 0.6 or (col.s < 0.32 and col.v < 0.85)
	if not bare:
		# The badge: ink edge, coloured rim, deep well.
		var rim: Color = COLORS.gold if evolved else col
		g.k = r
		g.ow = maxf(1.0, size * 0.035)
		g.dot(Vector2.ZERO, 1.0 - g.ow / r, rim, true)
		var well := Color("#1e1138").lerp(rim.darkened(0.45), 0.16)
		well.a = col.a
		var inner := 1.0 - maxf(3.0, size * 0.115) / r
		g.dot(Vector2.ZERO, inner, well, false)
		g.mark(Vector2(0, -inner * 0.34), inner * 0.72, Color(1, 1, 1, 0.05), inner * 0.52)
	g.k = r * (0.9 if bare else 0.66)
	g.ow = maxf(1.0, g.k * 0.085)
	_glyph(g, key + ("!" if evolved else ""), col)
	if evolved and not bare:
		g.k = r
		g.ow = maxf(1.0, size * 0.035)
		g.star(Vector2(0.64, -0.62), 0.38, 0.18, 5, COLORS.gold)
	return [g.points, g.colors, g.indices]


static func _glyph(g: IconMesh, key: String, col: Color) -> void:
	var white := Color("#f6f4ff")
	var gold := Color("#ffc83d")
	var steel := Color("#cdd9f2")
	var red := Color("#ff5468")
	var green := Color("#5fe06a")
	var teal := Color("#39d6e0")
	var blue := Color("#4f9bff")
	var purple := Color("#a679ff")
	var pink := Color("#ff7ac0")
	var orange := Color("#ff8a3d")
	var lime := Color("#a6ee3c")
	var ink := IconMesh.INK
	match ALIASES.get(key, key):
		# ------------------------------------------------------- weapons
		"bolt":  # a charged shot with its tail
			g.poly([Vector2(-0.98, 0.86), Vector2(0.02, -0.64), Vector2(0.66, 0.06)], blue)
			g.line([Vector2(-0.98, 0.3), Vector2(-0.6, -0.04)], 0.15, teal)
			g.line([Vector2(-0.3, 0.98), Vector2(0.02, 0.66)], 0.15, teal)
			g.dot(Vector2(0.3, -0.3), 0.64, Color("#5fdcff"))
			g.mark(Vector2(0.32, -0.32), 0.34, white)
		"bolt!":  # Cytotoxic Storm: a fan of three comets
			for h: Vector2 in [Vector2(-0.34, -0.66), Vector2(0.66, 0.34), Vector2(0.4, -0.42)]:
				var tail := Vector2(-0.92, 0.92)
				var d := (h - tail).normalized()
				var s := Vector2(-d.y, d.x)
				var big := 1.2 if h.x > 0.0 and h.y < 0.0 else 0.92
				g.poly([tail, h + s * 0.29 * big, h - s * 0.29 * big], pink)
				g.dot(h, 0.33 * big, Color("#ff5ccf"))
				g.mark(h + d * 0.04, 0.16 * big, white)
		"orbit":  # an antibody
			g.line([Vector2(0, 0.86), Vector2(0, 0.08), Vector2(-0.52, -0.66)], 0.36, blue)
			g.line([Vector2(0, 0.08), Vector2(0.52, -0.66)], 0.36, blue)
			g.line([Vector2(-0.48, 0.12), Vector2(-0.93, -0.5)], 0.24, teal)
			g.line([Vector2(0.48, 0.12), Vector2(0.93, -0.5)], 0.24, teal)
			g.mark(Vector2(-0.52, -0.66), 0.09, white)
			g.mark(Vector2(0.52, -0.66), 0.09, white)
		"orbit!":  # Immune Wall: a shield of antibodies
			g.poly([Vector2(-0.86, -0.72), Vector2(0, -0.96), Vector2(0.86, -0.72), Vector2(0.76, 0.3), Vector2(0, 0.98), Vector2(-0.76, 0.3)], green)
			g.line([Vector2(0, 0.55), Vector2(0, 0.02), Vector2(-0.38, -0.46)], 0.24, white)
			g.line([Vector2(0, 0.02), Vector2(0.38, -0.46)], 0.24, white)
		"nova":  # Fever Pulse: heat rings off a hot core
			g.ring(Vector2.ZERO, 0.8, 0.2, Color("#62b7ff"))
			g.dot(Vector2.ZERO, 0.42, orange)
			g.mark(Vector2(0, 0.05), 0.2, Color("#ffe27a"))
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				g.dot(d * 0.82, 0.17, white)
		"nova!":  # Fever Spike: a double burst
			g.star(Vector2.ZERO, 1.04, 0.62, 10, Color("#ff5e3a"))
			g.star(Vector2.ZERO, 0.72, 0.42, 8, gold, true, -PI / 2.0 + 0.4)
			g.dot(Vector2.ZERO, 0.26, white)
		"chain":  # Nerve Spark: a bolt between two germs' nerves
			g.poly([Vector2(0.18, -1.0), Vector2(-0.52, 0.12), Vector2(-0.06, 0.12), Vector2(-0.26, 1.0), Vector2(0.56, -0.2), Vector2(0.08, -0.2), Vector2(0.56, -1.0)], purple)
			g.dot(Vector2(-0.74, -0.5), 0.2, Color("#d9c2ff"))
			g.dot(Vector2(0.74, 0.52), 0.2, Color("#d9c2ff"))
		"chain!":  # Neural Storm: three sparks from a nerve cell
			for q in 3:
				var a := -PI / 2.0 + TAU * q / 3.0
				var d := Vector2.from_angle(a)
				var s := Vector2(-d.y, d.x)
				g.poly([d * 0.2 + s * 0.2, d * 0.72 + s * 0.3, d * 0.62 + s * 0.04, d * 1.08, d * 0.5 - s * 0.24, d * 0.6 - s * 0.02, d * 0.2 - s * 0.2], Color("#ffe066"))
			g.dot(Vector2.ZERO, 0.38, purple)
			g.mark(Vector2(-0.08, -0.08), 0.14, white)
		"lash":  # Phago Lash: a sweeping claw
			g.poly([Vector2(-0.72, -0.82), Vector2(0.06, -0.98), Vector2(0.7, -0.62), Vector2(0.98, 0.08), Vector2(0.82, 0.8), Vector2(0.56, 0.12), Vector2(0.18, -0.34), Vector2(-0.26, -0.6)], pink)
			g.dot(Vector2(-0.45, 0.45), 0.42, white)
			g.mark(Vector2(-0.34, 0.4), 0.09, ink)
		"lash!":  # Engulfing Maw: a snapping mouth, all round the cell
			g.dot(Vector2.ZERO, 0.98, Color("#ff7ac8"))
			g.oval(Vector2.ZERO, 0.74, 0.68, Color("#3a0f2e"), false)
			for q in 3:
				var x := -0.42 + q * 0.42
				var lift := 0.12 if q == 1 else 0.0
				g.poly([Vector2(x - 0.2, -0.56 - lift), Vector2(x + 0.2, -0.56 - lift), Vector2(x, -0.06 - lift)], white)
			for q in 2:
				var x := -0.21 + q * 0.42
				g.poly([Vector2(x - 0.2, 0.62), Vector2(x, 0.1), Vector2(x + 0.2, 0.62)], white)
		"mines":  # a spiked mine
			for q in 8:
				var d := Vector2.from_angle(TAU * q / 8.0)
				g.line([d * 0.4, d * 0.86], 0.2, green)
			g.dot(Vector2.ZERO, 0.6, green)
			g.dot(Vector2.ZERO, 0.24, Color("#eafff2"))
			g.gloss(Vector2(-0.24, -0.3), 0.14, 0.09)
		"mines!":  # Cytokine Field: a linked cluster
			var at: Array = [Vector2(0.0, -0.52), Vector2(-0.55, 0.45), Vector2(0.55, 0.45)]
			g.line([at[0], at[1], at[2], at[0]], 0.13, white)
			for p: Vector2 in at:
				for q in 6:
					var d := Vector2.from_angle(TAU * q / 6.0)
					g.line([p + d * 0.22, p + d * 0.44], 0.13, gold)
				g.dot(p, 0.31, gold)
				g.mark(p, 0.11, white)
		"tcells":  # Killer T-Cells: a hunter cell with a mean look
			g.line([Vector2(-0.98, 0.34), Vector2(-0.6, 0.18)], 0.15, lime)
			g.line([Vector2(-0.8, 0.82), Vector2(-0.45, 0.55)], 0.15, lime)
			g.dot(Vector2(0.14, -0.1), 0.78, lime)
			g.oval(Vector2(0.24, 0.04), 0.46, 0.42, Color("#2f8f45"), false)
			g.poly([Vector2(-0.1, -0.3), Vector2(0.22, -0.14), Vector2(0.16, 0.06), Vector2(-0.08, -0.02)], white, false)
			g.poly([Vector2(0.68, -0.3), Vector2(0.36, -0.14), Vector2(0.42, 0.06), Vector2(0.66, -0.02)], white, false)
			g.gloss(Vector2(-0.22, -0.52), 0.2, 0.1)
		"tcells!":  # T-Cell Squadron: a formation
			for p: Vector2 in [Vector2(-0.56, 0.46), Vector2(0.52, 0.6), Vector2(0.16, -0.42)]:
				var s := 1.25 if p.y < 0.0 else 0.95
				g.line([p + Vector2(-0.52, 0.34) * s, p], 0.16 * s, Color("#7ec820"))
				g.dot(p, 0.38 * s, lime)
				g.mark(p + Vector2(0.06, -0.02) * s, 0.16 * s, Color("#2f8f45"))
		"ray":  # Complement Ray: a charged beam from a pore
			g.line([Vector2(-0.4, 0.4), Vector2(0.76, -0.76)], 0.5, orange)
			g.line([Vector2(-0.4, 0.4), Vector2(0.72, -0.72)], 0.18, Color("#fff0b8"), false)
			g.ring(Vector2(-0.45, 0.45), 0.4, 0.22, gold)
			g.dot(Vector2(-0.45, 0.45), 0.2, white)
		"ray!":  # Membrane Attack: three beams
			for a: float in [-0.5, 0.5, 0.0]:
				var d := Vector2.from_angle(-PI / 4.0 + a)
				g.line([Vector2(-0.45, 0.45), Vector2(-0.45, 0.45) + d * 1.5], 0.32, Color("#ff6b6b"))
				g.line([Vector2(-0.45, 0.45), Vector2(-0.45, 0.45) + d * 1.46], 0.1, Color("#ffe2d0"), false)
			g.ring(Vector2(-0.45, 0.45), 0.36, 0.22, gold)
			g.dot(Vector2(-0.45, 0.45), 0.17, white)
		# ------------------------------------------------------- passives
		"might":  # a blade
			g.poly([Vector2(0.92, -0.92), Vector2(0.82, -0.36), Vector2(0.0, 0.46), Vector2(-0.46, 0.0), Vector2(0.36, -0.82)], steel)
			g.line([Vector2(0.56, -0.56), Vector2(-0.14, 0.14)], 0.09, white, false)
			g.line([Vector2(-0.66, -0.06), Vector2(0.06, 0.66)], 0.25, gold)
			g.line([Vector2(-0.34, 0.34), Vector2(-0.72, 0.72)], 0.26, Color("#b8562f"))
			g.dot(Vector2(-0.78, 0.78), 0.19, gold)
		"haste":  # a stopwatch
			g.box(Rect2(-0.2, -1.04, 0.4, 0.34), 0.08, gold)
			g.line([Vector2(0.55, -0.62), Vector2(0.72, -0.8)], 0.2, gold)
			g.dot(Vector2(0, 0.1), 0.86, gold)
			g.dot(Vector2(0, 0.1), 0.6, white)
			g.line([Vector2(0, 0.1), Vector2(0, -0.34)], 0.14, ink, false)
			g.line([Vector2(0, 0.1), Vector2(0.34, 0.26)], 0.14, red, false)
			g.mark(Vector2(0, 0.1), 0.11, ink)
		"swift":  # a winged boot
			g.poly([Vector2(-0.3, -0.82), Vector2(0.26, -0.82), Vector2(0.3, 0.02), Vector2(0.94, 0.3), Vector2(0.96, 0.62), Vector2(-0.34, 0.62)], Color("#2fc8d8"))
			g.box(Rect2(-0.36, 0.56, 1.34, 0.26), 0.12, white)
			g.poly([Vector2(-0.24, -0.34), Vector2(-1.02, -0.74), Vector2(-0.74, -0.34), Vector2(-1.0, -0.22), Vector2(-0.7, 0.04), Vector2(-0.88, 0.2), Vector2(-0.2, 0.14)], white)
		"vitality":  # a heart
			_heart(g, Vector2(0, 0.04), 1.0, red)
			g.box(Rect2(-0.13, -0.3, 0.26, 0.74), 0.07, white, false)
			g.box(Rect2(-0.37, -0.06, 0.74, 0.26), 0.07, white, false)
		"armor":  # a shield
			g.poly([Vector2(-0.84, -0.74), Vector2(0, -0.98), Vector2(0.84, -0.74), Vector2(0.74, 0.28), Vector2(0, 0.98), Vector2(-0.74, 0.28)], steel)
			g.poly([Vector2(-0.56, -0.52), Vector2(0, -0.68), Vector2(0.56, -0.52), Vector2(0.48, 0.18), Vector2(0, 0.64), Vector2(-0.48, 0.18)], blue, false)
			g.gloss(Vector2(-0.26, -0.34), 0.13, 0.24, 0.45, 0.5)
		"regen":  # a healing cross
			g.poly([Vector2(-0.3, -0.88), Vector2(0.3, -0.88), Vector2(0.3, -0.3), Vector2(0.88, -0.3), Vector2(0.88, 0.3), Vector2(0.3, 0.3), Vector2(0.3, 0.88), Vector2(-0.3, 0.88), Vector2(-0.3, 0.3), Vector2(-0.88, 0.3), Vector2(-0.88, -0.3), Vector2(-0.3, -0.3)], green)
			g.gloss(Vector2(-0.08, -0.66), 0.1, 0.16, 0.5, 0.3)
			g.star(Vector2(0.66, -0.66), 0.36, 0.13, 4, white)
		"magnet":
			g.arc(Vector2(0, 0.02), 0.6, 0.0, PI, 0.44, red)
			for x: float in [-0.6, 0.6]:
				g.box(Rect2(x - 0.22, -0.5, 0.44, 0.56), 0.04, red)
				g.box(Rect2(x - 0.22, -0.88, 0.44, 0.4), 0.06, white)
		"multishot":  # three shots fanning out
			for a: float in [-0.62, 0.62, 0.0]:
				var d := Vector2(sin(a), -cos(a))
				var base := Vector2(0, 0.78)
				g.line([base, base + d * 1.05], 0.19, orange)
				g.dot(base + d * 1.42, 0.3, gold)
				g.mark(base + d * 1.44 + Vector2(-0.07, -0.07), 0.09, white)
		"viral":  # a germ with knobbed spikes
			for q in 7:
				var d := Vector2.from_angle(TAU * q / 7.0 - 0.3)
				g.line([d * 0.4, d * 0.82], 0.17, green)
				g.dot(d * 0.86, 0.17, green)
			g.dot(Vector2.ZERO, 0.6, green)
			g.mark(Vector2(-0.18, -0.08), 0.13, ink)
			g.mark(Vector2(0.2, -0.04), 0.13, ink)
			g.line([Vector2(-0.14, 0.24), Vector2(0.18, 0.26)], 0.1, ink, false)
		"hive":  # honeycomb
			for p: Vector2 in [Vector2(-0.45, -0.3), Vector2(0.45, -0.3), Vector2(0.0, 0.48)]:
				g.star(p, 0.5, 0.45, 3, gold, true, -PI / 2.0)
				g.mark(p, 0.2, Color("#8a4c08"))
		"incubate":  # an egg about to hatch
			var egg: Array = []
			for t in 24:
				var a := TAU * t / 24.0
				egg.append(Vector2(cos(a) * 0.74, sin(a) * (0.98 if sin(a) < 0.0 else 0.84) + 0.06))
			g.poly(egg, Color("#ffe9c4"))
			g.line([Vector2(-0.72, 0.08), Vector2(-0.34, -0.14), Vector2(-0.02, 0.16), Vector2(0.32, -0.12), Vector2(0.72, 0.1)], 0.11, ink, false)
			g.gloss(Vector2(-0.28, -0.52), 0.14, 0.24, 0.7, 0.5)
		"flagella2":  # double dash
			for x: float in [-0.46, 0.34]:
				g.poly([Vector2(x - 0.44, -0.74), Vector2(x, -0.74), Vector2(x + 0.56, 0.0), Vector2(x, 0.74), Vector2(x - 0.44, 0.74), Vector2(x + 0.1, 0.0)], teal)
		"lunge":  # a spearing strike
			g.line([Vector2(-0.96, 0.0), Vector2(0.1, 0.0)], 0.3, teal)
			g.line([Vector2(-0.8, -0.46), Vector2(-0.3, -0.46)], 0.14, white)
			g.line([Vector2(-0.8, 0.46), Vector2(-0.3, 0.46)], 0.14, white)
			g.poly([Vector2(1.02, 0.0), Vector2(-0.02, -0.66), Vector2(0.24, 0.0), Vector2(-0.02, 0.66)], steel)
		"afterimage":  # a cell and its ghosts
			g.dot(Vector2(-0.52, 0.12), 0.44, Color(0.36, 0.88, 0.9, 0.45))
			g.dot(Vector2(-0.12, 0.04), 0.52, Color(0.36, 0.88, 0.9, 0.7))
			g.dot(Vector2(0.36, -0.04), 0.62, white)
			g.mark(Vector2(0.24, -0.1), 0.1, ink)
			g.mark(Vector2(0.6, -0.1), 0.1, ink)
		"adrenaline":  # a syringe
			g.line([Vector2(0.4, -0.4), Vector2(0.92, -0.92)], 0.1, steel)
			g.line([Vector2(-0.4, 0.4), Vector2(0.3, -0.3)], 0.56, white)
			g.line([Vector2(-0.34, 0.34), Vector2(0.04, -0.04)], 0.34, gold, false)
			g.line([Vector2(0.12, -0.56), Vector2(0.56, -0.12)], 0.14, steel)
			g.line([Vector2(-0.5, 0.5), Vector2(-0.76, 0.76)], 0.16, steel)
			g.line([Vector2(-0.98, 0.54), Vector2(-0.54, 0.98)], 0.2, red)
		"volatile":  # a germ going off
			g.star(Vector2.ZERO, 1.06, 0.54, 9, orange)
			g.dot(Vector2.ZERO, 0.46, gold)
			g.mark(Vector2.ZERO, 0.2, white)
		"growth":  # an XP gem
			g.poly([Vector2(0, -1.0), Vector2(0.72, -0.14), Vector2(0, 0.98), Vector2(-0.72, -0.14)], green)
			g.poly([Vector2(0, -0.72), Vector2(0.4, -0.16), Vector2(0, 0.12), Vector2(-0.4, -0.16)], Color("#b9ffc4"), false)
		"gold":  # a coin
			g.dot(Vector2.ZERO, 0.94, gold)
			g.dot(Vector2.ZERO, 0.62, Color("#ffdf7a"), false)
			g.star(Vector2.ZERO, 0.44, 0.2, 5, Color("#c98712"), false)
			g.gloss(Vector2(-0.46, -0.46), 0.22, 0.09, 0.7)
		"outbreak":
			for t in 3:
				var a := -PI / 2.0 + TAU * t / 3.0
				g.dot(Vector2.from_angle(a) * 0.52, 0.45, gold)
			g.dot(Vector2.ZERO, 0.42, ink, false)
			for t in 3:
				var a := -PI / 2.0 + TAU * t / 3.0
				g.mark(Vector2.from_angle(a) * 0.68, 0.17, ink)
			g.mark(Vector2.ZERO, 0.18, orange)
		# ------------------------------------------------------- Lab nodes
		"crit":  # a hit burst
			g.star(Vector2.ZERO, 1.04, 0.44, 6, red)
			g.star(Vector2.ZERO, 0.6, 0.27, 6, gold, false)
			g.mark(Vector2.ZERO, 0.17, white)
		"arsenal":  # crossed blades
			for sx: float in [-1.0, 1.0]:
				g.line([Vector2(0.74 * sx, -0.74), Vector2(-0.3 * sx, 0.3)], 0.26, steel)
				g.line([Vector2(-0.58 * sx, 0.1), Vector2(-0.14 * sx, 0.54)], 0.2, gold)
				g.line([Vector2(-0.4 * sx, 0.4), Vector2(-0.76 * sx, 0.76)], 0.22, Color("#b8562f"))
		"precision":  # a crosshair
			g.ring(Vector2.ZERO, 0.66, 0.22, red)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				g.line([d * 0.4, d * 0.98], 0.18, white)
			g.dot(Vector2.ZERO, 0.18, gold)
		"lysis":  # a chain of bursts
			g.star(Vector2(-0.34, 0.3), 0.7, 0.38, 8, red)
			g.star(Vector2(0.48, -0.44), 0.54, 0.3, 8, orange)
			g.mark(Vector2(-0.34, 0.3), 0.18, white)
			g.mark(Vector2(0.48, -0.44), 0.13, white)
		"recoil":  # a blow thrown back
			g.dot(Vector2.ZERO, 0.34, white)
			for q in 4:
				var d := Vector2.from_angle(PI / 4.0 + q * PI / 2.0)
				var s := Vector2(-d.y, d.x)
				g.poly([d * 1.12, d * 0.58 + s * 0.38, d * 0.58 - s * 0.38], blue)
		"clot":  # a drop of blood
			var drop: Array = [Vector2(0, -1.0)]
			for t in 17:
				var a := -0.45 + (PI + 0.9) * t / 16.0
				drop.append(Vector2(cos(a) * 0.68, 0.28 + sin(a) * 0.68))
			g.poly(drop, red)
			g.gloss(Vector2(-0.3, 0.14), 0.12, 0.24, 0.65, 0.35)
		"biofilm":  # a cell in its bubble
			g.ring(Vector2.ZERO, 0.84, 0.19, Color("#7cc6ff"))
			g.dot(Vector2.ZERO, 0.46, white)
			g.mark(Vector2(0.08, 0.06), 0.18, blue)
			g.gloss(Vector2(-0.46, -0.46), 0.17, 0.08)
		"second_wind":  # a heart that gets up again
			_heart(g, Vector2(0, 0.04), 1.0, pink)
			g.poly([Vector2(0, -0.46), Vector2(0.4, 0.0), Vector2(0.14, 0.0), Vector2(0.14, 0.44), Vector2(-0.14, 0.44), Vector2(-0.14, 0.0), Vector2(-0.4, 0.0)], white, false)
		"phase":  # passing through
			g.box(Rect2(-0.16, -0.98, 0.32, 1.96), 0.1, purple)
			g.line([Vector2(-0.98, 0.0), Vector2(0.4, 0.0)], 0.28, white)
			g.poly([Vector2(1.04, 0.0), Vector2(0.36, -0.52), Vector2(0.36, 0.52)], white)
		"slipstream":  # a cell riding its wake
			for row: float in [-0.52, 0.0, 0.52]:
				var x := -1.0 if row == 0.0 else -0.82
				g.line([Vector2(x, row), Vector2(-0.1, row * 0.7)], 0.17, teal)
			g.dot(Vector2(0.38, 0.0), 0.58, white)
			g.mark(Vector2(0.56, -0.12), 0.12, ink)
		"reroll":  # a die
			g.box(Rect2(-0.8, -0.8, 1.6, 1.6), 0.3, white)
			for p: Vector2 in [Vector2(-0.4, -0.4), Vector2(0.4, -0.4), Vector2.ZERO, Vector2(-0.4, 0.4), Vector2(0.4, 0.4)]:
				g.mark(p, 0.15, ink)
		"ready":  # a charged battery
			g.box(Rect2(-0.24, -1.02, 0.48, 0.3), 0.08, steel)
			g.box(Rect2(-0.6, -0.8, 1.2, 1.78), 0.2, steel)
			for i in 3:
				g.box(Rect2(-0.36, -0.5 + i * 0.46, 0.72, 0.34), 0.07, green, false)
		"lucky":  # a clover
			g.line([Vector2(0.06, 0.3), Vector2(0.34, 0.98)], 0.16, Color("#2f8f45"))
			for q in 4:
				var d := Vector2.from_angle(PI / 4.0 + q * PI / 2.0)
				g.dot(d * 0.5 + Vector2(0, -0.08), 0.42, green)
			g.mark(Vector2(0, -0.08), 0.17, Color("#2f8f45"))
		"keystone":
			g.star(Vector2.ZERO, 1.06, 0.48, 5, col)
			g.mark(Vector2.ZERO, 0.2, white)
		"star":
			g.star(Vector2.ZERO, 1.06, 0.48, 5, gold)
		"heart":
			_heart(g, Vector2(0, 0.04), 1.0, red)
		"split":  # one germ becoming two
			g.dot(Vector2(0, -0.5), 0.46, green)
			g.line([Vector2(-0.14, -0.04), Vector2(-0.46, 0.34)], 0.14, white)
			g.line([Vector2(0.14, -0.04), Vector2(0.46, 0.34)], 0.14, white)
			g.dot(Vector2(-0.54, 0.6), 0.32, green)
			g.dot(Vector2(0.54, 0.6), 0.32, green)
			g.mark(Vector2(-0.14, -0.54), 0.09, ink)
			g.mark(Vector2(0.14, -0.54), 0.09, ink)
		"boss":  # the Mother Cell, scowling
			for t in 10:
				var d := Vector2.from_angle(TAU * t / 10.0 + 0.2)
				g.line([d * 0.5, d * 0.88], 0.2, red)
			g.dot(Vector2.ZERO, 0.74, red)
			g.poly([Vector2(-0.52, -0.36), Vector2(-0.08, -0.16), Vector2(-0.14, 0.08), Vector2(-0.44, 0.0)], white, false)
			g.poly([Vector2(0.52, -0.36), Vector2(0.08, -0.16), Vector2(0.14, 0.08), Vector2(0.44, 0.0)], white, false)
			g.mark(Vector2(-0.22, -0.07), 0.08, ink)
			g.mark(Vector2(0.22, -0.07), 0.08, ink)
			g.poly([Vector2(-0.38, 0.48), Vector2(0, 0.24), Vector2(0.38, 0.48), Vector2(0, 0.4)], ink, false)
		# ------------------------------------------------------- abilities
		"stasis":  # an hourglass
			g.poly([Vector2(-0.64, -0.78), Vector2(0.64, -0.78), Vector2(0.12, 0.0), Vector2(0.64, 0.78), Vector2(-0.64, 0.78), Vector2(-0.12, 0.0)], Color("#d8f4ff"))
			g.poly([Vector2(-0.3, -0.42), Vector2(0.3, -0.42), Vector2(0, -0.02)], teal, false)
			g.poly([Vector2(0, 0.24), Vector2(0.44, 0.72), Vector2(-0.44, 0.72)], teal, false)
			g.box(Rect2(-0.82, -1.0, 1.64, 0.26), 0.11, gold)
			g.box(Rect2(-0.82, 0.74, 1.64, 0.26), 0.11, gold)
		"engulf":  # a big mouth taking a germ
			var mouth: Array = [Vector2.ZERO]
			for t in 21:
				var a := 0.6 + (TAU - 1.2) * t / 20.0
				mouth.append(Vector2.from_angle(a) * 0.96)
			g.poly(mouth, Color("#7cc6ff"))
			g.dot(Vector2(0.56, 0.02), 0.24, green)
			g.mark(Vector2(-0.04, -0.52), 0.13, ink)
		"cloak":  # a hood with two eyes in it
			g.poly([Vector2(0, -1.0), Vector2(0.62, -0.62), Vector2(0.86, 0.14), Vector2(0.96, 0.92), Vector2(0.46, 0.72), Vector2(0, 0.96), Vector2(-0.46, 0.72), Vector2(-0.96, 0.92), Vector2(-0.86, 0.14), Vector2(-0.62, -0.62)], purple)
			g.oval(Vector2(0, -0.06), 0.52, 0.48, Color("#231042"), false)
			g.mark(Vector2(-0.22, -0.06), 0.13, teal)
			g.mark(Vector2(0.22, -0.06), 0.13, teal)
		"mitosis":  # one cell becoming two
			g.dot(Vector2(-0.42, 0.1), 0.56, green)
			g.dot(Vector2(0.42, -0.1), 0.56, Color("#b9ffc4"))
			g.mark(Vector2(-0.46, 0.12), 0.2, Color("#2f8f45"))
			g.mark(Vector2(0.46, -0.12), 0.2, Color("#2f8f45"))
		# ------------------------------------------------------- objects
		"gene":
			var a1: Array = []
			var a2: Array = []
			for t in 13:
				var y := -0.92 + 1.84 * t / 12.0
				var x := sin(t / 12.0 * TAU) * 0.54
				a1.append(Vector2(x, y))
				a2.append(Vector2(-x, y))
			for t: int in [1, 3, 5, 7, 9, 11]:
				g.line([a1[t], a2[t]], 0.11, white, false)
			g.line(a2, 0.22, purple)
			g.line(a1, 0.22, green)
		"lab":
			g.box(Rect2(-0.22, -0.98, 0.44, 0.7), 0.05, white)
			g.dot(Vector2(0, 0.26), 0.72, white)
			g.oval(Vector2(0, 0.42), 0.56, 0.42, green, false)
			g.mark(Vector2(-0.16, 0.3), 0.11, white)
			g.mark(Vector2(0.2, 0.52), 0.08, white)
			g.box(Rect2(-0.34, -1.02, 0.68, 0.22), 0.08, steel)
		"chest":
			g.box(Rect2(-0.92, -0.64, 1.84, 0.8), 0.34, Color("#a33a4c"))
			g.box(Rect2(-0.88, -0.06, 1.76, 0.86), 0.1, Color("#8a2c42"))
			for x: float in [-0.62, 0.4]:
				g.box(Rect2(x, -0.62, 0.22, 1.4), 0.03, gold, false)
			g.box(Rect2(-0.98, -0.16, 1.96, 0.26), 0.1, gold)
			g.box(Rect2(-0.24, -0.28, 0.48, 0.52), 0.12, gold)
			g.mark(Vector2(0, -0.03), 0.12, teal)
		"trophy":
			g.arc(Vector2(-0.56, -0.36), 0.32, PI * 0.45, PI * 1.55, 0.16, gold)
			g.arc(Vector2(0.56, -0.36), 0.32, -PI * 0.55, PI * 0.55, 0.16, gold)
			g.box(Rect2(-0.15, 0.1, 0.3, 0.5), 0.02, Color("#e8a91f"))
			g.poly([Vector2(-0.6, -0.84), Vector2(0.6, -0.84), Vector2(0.5, -0.2), Vector2(0.24, 0.18), Vector2(-0.24, 0.18), Vector2(-0.5, -0.2)], gold)
			g.box(Rect2(-0.52, 0.52, 1.04, 0.38), 0.1, Color("#b8562f"))
			g.gloss(Vector2(-0.3, -0.5), 0.1, 0.24, 0.6, 0.25)
		"crown":
			g.poly([Vector2(-0.92, -0.62), Vector2(-0.42, -0.08), Vector2(0, -0.86), Vector2(0.42, -0.08), Vector2(0.92, -0.62), Vector2(0.72, 0.5), Vector2(-0.72, 0.5)], gold)
			g.box(Rect2(-0.74, 0.46, 1.48, 0.34), 0.08, Color("#e8a91f"))
			g.mark(Vector2(0, 0.62), 0.12, red)
		"flame":
			g.poly([Vector2(0.06, -1.04), Vector2(0.4, -0.44), Vector2(0.68, -0.6), Vector2(0.8, 0.18), Vector2(0.5, 0.74), Vector2(0, 0.96), Vector2(-0.5, 0.74), Vector2(-0.76, 0.18), Vector2(-0.46, -0.42), Vector2(-0.22, -0.14)], orange)
			g.poly([Vector2(0.04, -0.14), Vector2(0.38, 0.36), Vector2(0.22, 0.72), Vector2(-0.2, 0.74), Vector2(-0.38, 0.4)], Color("#ffe27a"), false)
		"style":  # a brush and paint
			g.dot(Vector2(-0.38, 0.44), 0.48, pink)
			g.dot(Vector2(-0.8, -0.06), 0.18, teal)
			g.dot(Vector2(0.14, 0.82), 0.18, gold)
			g.line([Vector2(0.86, -0.86), Vector2(0.12, -0.12)], 0.24, Color("#d99a5b"))
			g.line([Vector2(0.16, -0.16), Vector2(-0.14, 0.14)], 0.36, white)
		"handbook":
			g.poly([Vector2(-0.96, -0.62), Vector2(0, -0.42), Vector2(0.96, -0.62), Vector2(0.96, 0.66), Vector2(0, 0.88), Vector2(-0.96, 0.66)], Color("#b8562f"))
			g.poly([Vector2(-0.8, -0.72), Vector2(-0.04, -0.52), Vector2(-0.04, 0.68), Vector2(-0.8, 0.5)], white)
			g.poly([Vector2(0.04, -0.52), Vector2(0.8, -0.72), Vector2(0.8, 0.5), Vector2(0.04, 0.68)], white)
			for i in 3:
				var y := -0.24 + i * 0.27
				g.line([Vector2(-0.62, y - 0.1), Vector2(-0.22, y)], 0.08, blue, false)
				g.line([Vector2(0.22, y), Vector2(0.62, y - 0.1)], 0.08, blue, false)
		# ------------------------------------------------------- buttons
		"settings":
			for t in 8:
				var d := Vector2.from_angle(TAU * t / 8.0)
				g.line([d * 0.4, d * 0.84], 0.34, col)
			g.dot(Vector2.ZERO, 0.66, col)
			g.dot(Vector2.ZERO, 0.27, Color("#231042"))
		"sound_on", "sound_off":
			g.poly([Vector2(-0.9, -0.34), Vector2(-0.46, -0.34), Vector2(0.1, -0.84), Vector2(0.1, 0.84), Vector2(-0.46, 0.34), Vector2(-0.9, 0.34)], white)
			if key == "sound_on":
				g.arc(Vector2(0.1, 0), 0.46, -0.9, 0.9, 0.18, col)
				g.arc(Vector2(0.1, 0), 0.84, -0.9, 0.9, 0.18, col)
			else:
				g.line([Vector2(0.38, -0.36), Vector2(0.96, 0.36)], 0.2, red)
				g.line([Vector2(0.38, 0.36), Vector2(0.96, -0.36)], 0.2, red)
		"play":
			g.poly([Vector2(-0.56, -0.84), Vector2(0.88, 0.0), Vector2(-0.56, 0.84)], col)
		"check":
			g.line([Vector2(-0.72, 0.02), Vector2(-0.2, 0.54), Vector2(0.74, -0.54)], 0.36, col)
		"swap":
			g.arc(Vector2.ZERO, 0.62, -PI * 0.12, PI * 0.72, 0.24, col)
			g.arc(Vector2.ZERO, 0.62, PI * 0.88, PI * 1.72, 0.24, col)
			g.poly([Vector2(0.98, -0.5), Vector2(0.98, 0.14), Vector2(0.34, -0.14)], white)
			g.poly([Vector2(-0.98, 0.5), Vector2(-0.98, -0.14), Vector2(-0.34, 0.14)], white)
		"levelup":
			for i in 2:
				var y := -0.46 + i * 0.66
				g.line([Vector2(-0.68, y + 0.36), Vector2(0, y - 0.3), Vector2(0.68, y + 0.36)], 0.3, col if i == 0 else white)
		"lock":
			g.arc(Vector2(0, -0.26), 0.42, PI, TAU, 0.22, col)
			g.line([Vector2(-0.42, -0.26), Vector2(-0.42, 0.0)], 0.22, col)
			g.line([Vector2(0.42, -0.26), Vector2(0.42, 0.0)], 0.22, col)
			g.box(Rect2(-0.7, -0.12, 1.4, 1.04), 0.18, col)
			g.mark(Vector2(0, 0.3), 0.15, ink)
			g.box(Rect2(-0.07, 0.3, 0.14, 0.36), 0.05, ink, false)
		"skull":  # a popped germ
			for t in 10:
				var d := Vector2.from_angle(TAU * t / 10.0)
				g.dot(d * 0.72, 0.19, col)
			g.dot(Vector2.ZERO, 0.72, col, false)
			for sx: float in [-1.0, 1.0]:
				var e := Vector2(sx * 0.28, -0.08)
				g.line([e - Vector2(0.15, 0.15), e + Vector2(0.15, 0.15)], 0.11, ink, false)
				g.line([e - Vector2(0.15, -0.15), e + Vector2(0.15, -0.15)], 0.11, ink, false)
			g.line([Vector2(-0.24, 0.34), Vector2(0.24, 0.34)], 0.11, ink, false)
		"dodge":
			for i in 3:
				var y := (i - 1) * 0.44
				g.line([Vector2(-0.98, y), Vector2(-0.3 - absf(i - 1) * 0.16, y)], 0.18, col)
			g.dot(Vector2(0.38, 0), 0.52, white)
			g.mark(Vector2(0.54, -0.12), 0.12, ink)
		"order_guard":
			g.poly([Vector2(-0.8, -0.78), Vector2(0.8, -0.78), Vector2(0.74, 0.2), Vector2(0, 0.96), Vector2(-0.74, 0.2)], col)
			g.dot(Vector2(0, -0.14), 0.32, white, false)
		"order_hunt":
			g.ring(Vector2.ZERO, 0.62, 0.22, col)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				g.line([d * 0.36, d * 0.98], 0.17, white)
			g.dot(Vector2.ZERO, 0.16, col)
		"order_harvest":
			g.poly([Vector2(0.24, -0.96), Vector2(0.86, -0.24), Vector2(0.24, 0.5), Vector2(-0.4, -0.24)], col)
			g.line([Vector2(-0.02, 0.28), Vector2(-0.6, 0.78)], 0.2, white)
			g.poly([Vector2(-0.92, 1.02), Vector2(-0.9, 0.42), Vector2(-0.3, 1.0)], white)
		"mode_infection":  # a dish with claimed land
			g.ring(Vector2.ZERO, 0.86, 0.16, white)
			var wedge: Array = [Vector2.ZERO]
			for t in 13:
				wedge.append(Vector2.from_angle(-PI * 0.15 + PI * 1.1 * t / 12.0) * 0.66)
			g.poly(wedge, col)
		"mode_swarm":
			for t in 6:
				g.dot(Vector2.from_angle(TAU * t / 6.0) * 0.76, 0.23, col)
			g.dot(Vector2.ZERO, 0.38, white)
		"mode_nucleus":
			for t in 6:
				g.dot(Vector2.from_angle(-PI / 2.0 + TAU * t / 6.0) * 0.82, 0.18, white)
			g.dot(Vector2.ZERO, 0.46, col)
			g.mark(Vector2.ZERO, 0.19, white)
		"mode_classic":
			g.ring(Vector2.ZERO, 0.68, 0.2, col)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				g.line([d * 0.45, d * 0.98], 0.16, white)
			g.dot(Vector2.ZERO, 0.17, white)
		_:
			g.dot(Vector2.ZERO, 0.52, col)


static func _heart(g: IconMesh, at: Vector2, s: float, col: Color) -> void:
	var pts: Array = []
	for t in 26:
		var a := TAU * t / 26.0
		var x := 16.0 * pow(sin(a), 3.0)
		var y := -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))
		pts.append(at + Vector2(x, y - 2.0) * s / 16.5)
	g.poly(pts, col)
	g.gloss(at + Vector2(-0.5, -0.44) * s, 0.16 * s, 0.11 * s, 0.6)
