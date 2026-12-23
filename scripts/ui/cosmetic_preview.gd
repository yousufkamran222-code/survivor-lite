class_name CosmeticPreview
extends Control
## A small live scene for the Style screen: your cell (skin) in a tiny dish,
## orbiting antibodies and bolts (weapon style) shooting germs that burst
## with the pop style (and its sound). Uses CosmeticArt, the same drawing
## the run uses. Presentation only; no World.

## The default goo pop, as a pop-style look (the run keeps its own code).
const GOO := {"shape": "disc", "colors": ["germ"], "count": 8, "speed": [140, 380], "drag": 3.0, "life": 0.4, "size": [6, 12], "ring": true, "sparks": 2}

var look := {}  # {skin, weapon, pop} (Cosmetics.look)
var pal := {}
var germ_colors: Array = []  # Color per enemy type
var germ_rows: Array = []  # that type's row in the dark-field germ atlas
var germ_row_count := 1
var darkfield := false  # overhaul art (StyleScreen.darkfield): slide floor, rim-lit cell and germs, glowing bolts
var _df_floor: Texture2D
var _df_germs: Texture2D
var sound := true
## WD D3: the weapon whose tab is open (its newer-weapon effect is drawn too,
## and its normal and evolved looks take turns every few seconds).
var focus := ""
const EVO_CYCLE_S := 5.0

var _t := 0.0
var _cell_tex: Texture2D
var _disc: Texture2D
var _glow: Texture2D
var _ring: Texture2D
var _germs: Array = []  # {pos, r, c, dead_t}
var _bullets: Array = []  # {pos, vel, target}
var _fx: Array = []
var _splats: Array = []  # {pos, r, c, t}
var _fire_t := 0.3
var _path := 0.0  # where the cell is on its little loop
var _dash_t := 1.0  # time to the next dash
var _dashing := 0.0  # > 0 while dashing (trail on)
var _pos := Vector2.ZERO
var _head_ang := 0.0  # the cell's heading, eased (as in a run)
var _note := 0  # Melody: next note of the scale
var _nova_t := 1.2
var _nova := -1.0
var _chain_t := 2.0
var _chain := -1.0
var _chain_pts := PackedVector2Array()


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell_tex = load("res://assets/processed/overhaul/player_df.png") if darkfield else ShapeTextures.player_cell()
	if darkfield:
		_df_floor = load("res://assets/processed/overhaul/bg_df.png")
		_df_germs = load("res://assets/processed/overhaul/germs_df.png")
	_disc = ShapeTextures.disc()
	_glow = ShapeTextures.glow(64)
	_ring = ShapeTextures.ring()
	for k in 4:
		_germs.append({"pos": Vector2.ZERO, "r": 0.0, "c": Color.WHITE, "row": 0, "dead_t": 0.2 * k})


func set_look(l: Dictionary) -> void:
	look = l
	_fx.clear()
	_splats.clear()


## The cell drifts on a small figure-eight and dashes every couple of
## seconds (so trails show), always in the left part of the dish.
func _cell_pos() -> Vector2:
	return _pos


func _move(delta: float) -> void:
	_dash_t -= delta
	if _dash_t <= 0.0:
		_dash_t = 2.2
		_dashing = 0.28
	var speed := 0.6
	if _dashing > 0.0:
		_dashing -= delta
		speed = 6.5
	_path += delta * speed
	var was := _pos
	_pos = Vector2(size.x * 0.3 + cos(_path) * size.x * 0.13, size.y * 0.52 + sin(_path * 2.0) * size.y * 0.2)
	if was != Vector2.ZERO and _pos != was:
		_head_ang = rotate_toward(_head_ang, (_pos - was).angle(), 10.0 * delta)
	if _dashing > 0.0:
		var trail: Dictionary = look.get("trail", {})
		var body := CosmeticArt.body_color(look.get("skin", {}), pal.get("player", Color.WHITE), _t)
		if trail.is_empty() or trail.get("afterimage", false):
			_fx.append({"kind": "dot", "pos": _pos, "vel": Vector2.ZERO, "color": Color(body, 0.6), "r": 30.0, "life": 0.22, "t": 0.0})
		for f in CosmeticArt.trail_burst(trail, _pos, body, _t, delta):
			f["t"] = 0.0
			_fx.append(f)


func _spawn(g: Dictionary) -> void:
	g.pos = Vector2(randf_range(size.x * 0.55, size.x * 0.92), randf_range(size.y * 0.2, size.y * 0.82))
	g.r = randf_range(14.0, 22.0)
	var j := randi() % maxi(germ_colors.size(), 1)
	g.c = germ_colors[j] if not germ_colors.is_empty() else Color("#ff5d73")
	g.row = germ_rows[j] if j < germ_rows.size() else 0
	g.dead_t = 0.0


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x <= 0.0:
		return
	_t += delta
	_move(delta)
	var cp := _cell_pos()
	for g in _germs:
		if g.dead_t > 0.0:
			g.dead_t -= delta
			if g.dead_t <= 0.0:
				_spawn(g)
		else:
			g.pos += Vector2(-1, sin(_t * 2.0 + g.r)) * 10.0 * delta  # creep toward you
	_fire_t -= delta
	if _fire_t <= 0.0:
		_fire_t = 0.42
		var tgt := _pick()
		if tgt >= 0:
			_bullets.append({"pos": cp, "vel": (_germs[tgt].pos - cp).normalized() * 520.0, "target": tgt})
	var i := 0
	while i < _bullets.size():
		var b: Dictionary = _bullets[i]
		b.pos += b.vel * delta
		var g: Dictionary = _germs[b.target]
		if g.dead_t <= 0.0 and b.pos.distance_to(g.pos) < g.r:
			_pop(g)
			_bullets.remove_at(i)
			continue
		if not Rect2(Vector2.ZERO, size).grow(40).has_point(b.pos):
			_bullets.remove_at(i)
			continue
		i += 1
	_nova_t -= delta
	if _nova_t <= 0.0:
		_nova_t = 2.6
		_nova = 0.0
	if _nova >= 0.0:
		_nova += delta / 0.35
		if _nova >= 1.0:
			_nova = -1.0
	_chain_t -= delta
	if _chain_t <= 0.0:
		_chain_t = 1.9
		var tgt := _pick()
		if tgt >= 0:
			_chain = 0.0
			var a := cp
			var b2: Vector2 = _germs[tgt].pos
			var mid := (a + b2) / 2.0 + (b2 - a).orthogonal().normalized() * 16.0
			_chain_pts = PackedVector2Array([a, mid, b2])
	if _chain >= 0.0:
		_chain += delta / 0.18
		if _chain >= 1.0:
			_chain = -1.0
	i = 0
	while i < _fx.size():
		var f: Dictionary = _fx[i]
		f.t += delta
		if f.t >= f.life:
			_fx.remove_at(i)
			continue
		if f.has("vel"):
			if f.has("grav"):
				f.vel.y += f.grav * delta
			if f.has("drag"):
				f.vel *= exp(-float(f.drag) * delta)
			f.pos += f.vel * delta
		i += 1
	i = 0
	while i < _splats.size():
		_splats[i].t += delta
		if _splats[i].t > 2.5:
			_splats.remove_at(i)
			continue
		i += 1
	queue_redraw()


func _pick() -> int:
	var alive := []
	for k in _germs.size():
		if _germs[k].dead_t <= 0.0:
			alive.append(k)
	return alive[randi() % alive.size()] if not alive.is_empty() else -1


func _pop(g: Dictionary) -> void:
	var pop: Dictionary = look.get("pop", {})
	var styled := not CosmeticArt.is_default_pop(pop)
	var burst := CosmeticArt.pop_burst(pop if styled else GOO, g.pos, g.r, g.c)
	for f in burst:
		f["t"] = 0.0
		_fx.append(f)
	var sc: Variant = CosmeticArt.splat_color(pop if styled else {"splat": "germ"}, g.c)
	if sc != null:
		_splats.append({"pos": g.pos, "r": g.r * 1.3 * float(pop.get("splat_scale", 1.0)), "c": sc, "t": 0.0})
	g.dead_t = 0.7
	if sound:
		var snd := str(pop.get("sound", "kill"))
		var ps := CosmeticArt.pop_sound(pop, _note)
		_note += 1
		snd = str(ps[0])
		Sfx.play(Sfx.KILLS[randi() % Sfx.KILLS.size()] if snd == "kill" else snd, 0.05 if ps[2] else 0.0, float(ps[1]))


func _draw() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("#150e2b")
	bg.set_corner_radius_all(24)
	bg.border_color = Color(1, 1, 1, 0.12)
	bg.set_border_width_all(2)
	if darkfield:  # the in-game slide floor (the panel clips it)
		bg.bg_color = Color("#05070d")
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		var tw := float(_df_floor.get_width())
		var y := 0.0
		while y < size.y:
			var x := 0.0
			while x < size.x:
				draw_texture_rect(_df_floor, Rect2(x, y, tw, tw), false)
				x += tw
			y += tw
	else:
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		for x in range(30, int(size.x), 60):  # faint dish dots
			for y in range(30, int(size.y), 60):
				draw_texture_rect(_disc, Rect2(Vector2(x, y) - Vector2(3, 3), Vector2(6, 6)), false, Color("#2a1e48"))
	for s in _splats:
		var a: float = 0.45 * (1.0 - s.t / 2.5)
		draw_texture_rect(_disc, Rect2(s.pos - Vector2(s.r, s.r), Vector2(s.r, s.r) * 2.0), false, Color(s.c, a))
	var cp0 := _cell_pos()
	for g in _germs:
		if g.dead_t > 0.0:
			continue
		if darkfield:  # the in-game rim-lit germ of its type, facing you (16 facings, body = 0.6 of the frame)
			var fw := float(_df_germs.get_width()) / 16.0
			var f16 := posmod(roundi((cp0 - g.pos).angle() / TAU * 16.0), 16)
			var q: float = g.r / 0.6
			var rect := Rect2(g.pos - Vector2(q, q), Vector2(q, q) * 2.0)
			draw_texture_rect_region(_df_germs, rect, Rect2(f16 * fw, int(g.row) * fw, fw, fw), g.c)
			draw_texture_rect_region(_df_germs, rect, Rect2(f16 * fw, (int(g.row) + germ_row_count) * fw, fw, fw), Color(1, 1, 1, g.c.a))  # eyes + gloss
			continue
		draw_texture_rect(_disc, Rect2(g.pos - Vector2(g.r + 2, g.r + 2), Vector2(g.r + 2, g.r + 2) * 2.0), false, Color(0.08, 0.04, 0.14))
		draw_texture_rect(_disc, Rect2(g.pos - Vector2(g.r, g.r), Vector2(g.r, g.r) * 2.0), false, g.c)
		for e in [-1.0, 1.0]:
			var ep: Vector2 = g.pos + Vector2(-g.r * 0.35, e * g.r * 0.3)
			draw_texture_rect(_disc, Rect2(ep - Vector2(3, 3), Vector2(6, 6)), false, Color(0.08, 0.04, 0.14))
	var w: Dictionary = look.get("weapon", {})
	var shape := CosmeticArt.weapon_shape(w, "bolt")
	var stex := CosmeticArt.tex(shape)
	var oshape := CosmeticArt.weapon_shape(w, "orbit")
	var otex := CosmeticArt.tex(oshape)
	var cp := _cell_pos()
	var r := 30.0
	if _nova >= 0.0:
		var nc := _wc("nova", pal.get("nova", Color.SKY_BLUE))
		draw_arc(cp, r * (1.5 + 3.0 * _nova), 0, TAU, 40, Color(nc, 0.9 * (1.0 - _nova)), 5.0)
	var face := 0.0
	var best := INF
	for g in _germs:  # the nucleus looks at the nearest germ
		if g.dead_t <= 0.0 and g.pos.distance_to(cp) < best:
			best = g.pos.distance_to(cp)
			face = (g.pos - cp).angle()
	var ttex := CosmeticArt.tex(str(look.get("trail", {}).get("shape", "disc")))
	for f in _fx:  # dash trail, under the cell
		if f.kind == "tdot":
			var lk := CosmeticArt.pdot_look(f)
			var hs: float = lk[0] / 2.0
			draw_texture_rect(ttex, Rect2(f.pos - Vector2(hs, hs), Vector2(hs, hs) * 2.0), false, lk[1])
	# The overhaul's cell heads where it moves, and gulps every few seconds.
	var gulp := sin(clampf((fmod(_t, 3.2) - 2.7) / 0.4, 0.0, 1.0) * PI)
	CosmeticArt.draw_cell(self, cp, r, look.get("skin", {}), _t, pal, _cell_tex, _disc, _glow, _head_ang if darkfield else face, darkfield, HeroArt.shape_of(look.get("shape", {})), gulp)
	var oc := _wc("orbit", pal.get("orbit", Color.LIGHT_BLUE))
	for k in 3:
		var op := cp + Vector2.from_angle(_t * 2.4 + TAU * k / 3.0) * r * 2.1
		draw_texture_rect(_disc, Rect2(op - Vector2(11, 11), Vector2(22, 22)), false, Color(oc, 0.35))
		if oshape != "disc":
			draw_texture_rect(otex, Rect2(op - Vector2(12, 12), Vector2(24, 24)), false, oc)
		else:
			draw_texture_rect(_disc, Rect2(op - Vector2(8, 8), Vector2(16, 16)), false, oc)
	var bc := _wc("bolt", pal.get("bolt", Color.WHITE))
	for b in _bullets:
		var back: Vector2 = b.vel.normalized() * 7.0
		if darkfield:  # glowing comet, like the run's bolts
			draw_texture_rect(_glow, Rect2(b.pos - Vector2(20, 20), Vector2(40, 40)), false, Color(bc, 0.35))
			for k in 3:
				var tp: Vector2 = b.pos - back * 1.3 * (k + 1)
				var tr := 6.0 * (1.0 - 0.25 * k)
				draw_texture_rect(_disc, Rect2(tp - Vector2(tr, tr), Vector2(tr, tr) * 2.0), false, Color(bc, 0.45 * (1.0 - 0.3 * k)))
		draw_texture_rect(_disc, Rect2(b.pos - back * 1.6 - Vector2(8, 8), Vector2(16, 16)), false, Color(bc, 0.35))
		var hs := 11.0 if shape != "disc" else 7.0
		draw_texture_rect(stex if shape != "disc" else _disc, Rect2(b.pos - Vector2(hs, hs), Vector2(hs, hs) * 2.0), false, bc)
	if _chain >= 0.0:
		var chc := _wc("chain", pal.get("chain", Color.MEDIUM_PURPLE))
		draw_polyline(_chain_pts, Color(chc, 1.0 - _chain), 4.0)
	_draw_focus(cp, r, face)
	var ptex := CosmeticArt.tex(str(look.get("pop", {}).get("shape", "disc")))
	for f in _fx:
		var k: float = f.t / f.life
		match str(f.kind):
			"dot":
				var rr: float = f.r * (1.0 - k)
				draw_texture_rect(_disc, Rect2(f.pos - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, Color(f.color, 1.0 - k))
			"pdot":
				var lk := CosmeticArt.pdot_look(f)
				var tx: Texture2D = ptex if not CosmeticArt.is_default_pop(look.get("pop", {})) else _disc
				var wd: float = lk[0] * lk[2]
				var ht: float = lk[0] / lk[2]
				draw_texture_rect(tx, Rect2(f.pos - Vector2(wd, ht) / 2.0, Vector2(wd, ht)), false, lk[1])
			"kring":
				var rr: float = f.r * (1.0 + 1.6 * k)
				draw_texture_rect(_ring, Rect2(f.pos - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false, Color(f.color.lightened(0.3), 0.9 * (1.0 - k)))



# ------------------------------------------------- WD D3: one weapon in focus

## True while the focused weapon shows its evolved look (second half of the cycle).
func _evolved_now() -> bool:
	return focus != "" and fmod(_t, EVO_CYCLE_S * 2.0) >= EVO_CYCLE_S


func _wc(weapon: String, base: Color) -> Color:
	var evo := weapon == focus and _evolved_now()
	return CosmeticArt.weapon_color(look.get("weapon", {}), weapon, base, evo, base.lightened(0.45))


## The four newer weapons (only when their tab is open), and an EVOLVED tag.
func _draw_focus(cp: Vector2, r: float, face: float) -> void:
	if focus == "":
		return
	var w: Dictionary = look.get("weapon", {})
	var evo := _evolved_now()
	var col := _wc(focus, IconArt.COLORS.get(focus, Color.WHITE))
	var sh := CosmeticArt.weapon_shape(w, focus)
	match focus:
		"lash":  # a swipe toward the germs every 1.1 s
			var k := fmod(_t, 1.1) / 0.35
			if k < 1.0:
				var a0 := face - 1.0 + 2.0 * k
				for j in (2 if evo else 1):
					var rr := r * (3.0 + 0.8 * j)
					draw_arc(cp, rr, a0 - 0.9, a0, 18, Color(col, 0.9 * (1.0 - k)), 10.0 if evo else 7.0)
		"mines":
			for j in (5 if evo else 3):
				var mp := Vector2(size.x * (0.18 + 0.11 * j), size.y * (0.82 if j % 2 == 0 else 0.22))
				var blink := 0.5 + 0.5 * sin(_t * 6.0 + j)
				draw_texture_rect(_glow, Rect2(mp - Vector2(22, 22), Vector2(44, 44)), false, Color(col, 0.2 + 0.15 * blink))
				draw_arc(mp, 13.0 if evo else 11.0, 0, TAU, 16, Color(col, 0.9), 3.0)
				_shape(sh, mp, 7.0, Color(1, 1, 1, 0.55 + 0.45 * blink).lerp(col, 0.3))
		"tcells":
			for j in (5 if evo else 3):
				var a := _t * 1.6 + TAU * j / (5.0 if evo else 3.0)
				var tp := cp + Vector2.from_angle(a) * r * (1.7 + 0.35 * sin(_t * 5.0 + j))
				draw_texture_rect(_glow, Rect2(tp - Vector2(16, 16), Vector2(32, 32)), false, Color(col, 0.3))
				_shape(sh, tp, 10.0 if evo else 8.0, col)
		"ray":  # a beam every 1.8 s (three when evolved)
			var k := fmod(_t, 1.8) / 0.4
			if k < 1.0:
				for j in (3 if evo else 1):
					var dir := Vector2.from_angle(face + deg_to_rad(16.0) * (j - (1 if evo else 0)))
					draw_line(cp, cp + dir * size.x, Color(col, 0.85 * (1.0 - k)), 9.0 * (1.0 - 0.5 * k))
					draw_line(cp, cp + dir * size.x, Color(1, 1, 1, 0.7 * (1.0 - k)), 3.0)
	# Which form is showing, as a pill in the corner.
	var tag := "EVOLVED FORM" if evo else "BASE FORM"
	var fs := UiKit.fs(18)
	var font := UiKit.display_font()
	var w_px := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pr := Rect2(14, size.y - 52, w_px + 28.0, 38)
	draw_style_box(UiKit._box(Color("#ffd166") if evo else Color(0.1, 0.07, 0.2, 0.9), 19, 0), pr)
	draw_string(font, pr.position + Vector2(14, 26), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#2a1a00") if evo else Color(1, 1, 1, 0.75))


func _shape(sh: String, c: Vector2, rr: float, col: Color) -> void:
	var tx := _disc if sh == "disc" else CosmeticArt.tex(sh)
	var h := rr if sh == "disc" else rr * 1.45
	draw_texture_rect(tx, Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0), false, col)
