class_name ItemArt
## Draws items (data/items.json): the pictures for buttons, shop and chests,
## and what they do in the dish (WorldView calls the static functions with the
## run's RunItems). Everything comes from one atlas (tools/build_assets.py
## --items), plus the germ atlas for the germs stuck to the gumball.
## No UiKit here (the benchmarks compile the view without autoloads).

const ATLAS := "res://assets/processed/overhaul/items.png"
const CELL := {"gumball": Rect2(0, 0, 256, 256), "soda": Rect2(256, 0, 256, 256), "coin": Rect2(0, 256, 256, 256), "tails": Rect2(256, 256, 256, 256)}
const PINK := Color("#ff7ac8")
const FOAM := Color("#dff4ff")

static var _tex: Texture2D


static func tex() -> Texture2D:
	if _tex == null:
		_tex = load(ATLAS)
	return _tex


## The item's picture, `w` px wide, centred on `at`.
static func draw(ci: CanvasItem, id: String, at: Vector2, w: float, tint: Color = Color.WHITE) -> void:
	if CELL.has(id):
		ci.draw_texture_rect_region(tex(), Rect2(at - Vector2(w, w) / 2.0, Vector2(w, w)), CELL[id], tint)


## The gumball with everything stuck to it. `squash` comes from the view.
static func draw_ball(ci: CanvasItem, it: RunItems, disc: Texture2D, germs: Texture2D, dirs: int, rows: int, cols: Array, germ_scale: float, squash: float, t: float) -> void:
	var g: Dictionary = it.defs.gumball
	var at := it.ball_pos
	var r := it.ball_r
	var fall := 0.0
	if it.ball == RunItems.BALL_DROP:
		var k := clampf(it.ball_t / float(g.drop_s), 0.0, 1.0)
		fall = 520.0 * (1.0 - k * k)
	var sh := r * (1.0 - fall / 900.0)
	ci.draw_texture_rect(disc, Rect2(at.x - sh * 1.05, at.y + r * 0.55 - sh * 0.45, sh * 2.1, sh * 0.9), false, Color(0, 0, 0, 0.34))
	if it.ball == RunItems.BALL_SIT:  # germs smell it: a soft pink haze that breathes; it trembles before it pops
		var left := float(g.sit_s) - it.ball_t
		var hr := r + 26.0 + 8.0 * sin(t * 3.0)
		ci.draw_texture_rect(disc, Rect2(at - Vector2(hr, hr), Vector2(hr, hr) * 2.0), false, Color(PINK, 0.2))
		if left < 1.5 or it.stuck.size() >= int(g.max_stuck):
			at += Vector2(sin(t * 70.0), cos(t * 57.0)) * 3.0
	at.y -= fall
	var w := r * 2.0 * 256.0 / 232.0  # (the ball fills 232 of the picture's 256 px)
	ci.draw_set_transform(at, 0.0, Vector2(1.0 + squash, 1.0 - squash))
	ci.draw_texture_rect_region(tex(), Rect2(-w / 2.0, -w / 2.0, w, w), CELL.gumball)
	if germs != null:
		var fw := germs.get_width() / float(dirs)
		var fh := germs.get_height() / float(rows * 2)
		for pass_i in 2:  # bodies, then eyes: two runs of the same atlas
			for s in it.stuck:
				var a: float = float(s.a) + it.ball_spin
				var p := Vector2.from_angle(a) * float(s.d)
				var sz: float = float(s.rad) * germ_scale
				var dir := posmod(roundi((a + 0.5 * sin(t * 9.0 + float(s.a) * 7.0)) / TAU * dirs), dirs)
				var ty := int(s.type)
				var c: Color = (cols[ty] as Color).lerp(PINK, 0.35) if pass_i == 0 else Color.WHITE
				ci.draw_texture_rect_region(germs, Rect2(p - Vector2(sz, sz) / 2.0, Vector2(sz, sz)), Rect2(dir * fw, (ty + pass_i * rows) * fh, fw, fh), c)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The can under you: it points where you fly, foam out of the back.
static func draw_can(ci: CanvasItem, it: RunItems, at: Vector2, r: float, disc: Texture2D, t: float) -> void:
	var dir := it.ride_dir
	var side := dir.orthogonal()
	for k in 7:  # the jet right behind it
		var d := 40.0 + 17.0 * k
		var pr := (13.0 + 3.6 * k) * (1.0 + 0.2 * sin(t * 41.0 + k * 2.1))
		var p := at - dir * d + side * sin(t * 33.0 + k * 1.7) * (3.0 + 2.2 * k)
		ci.draw_texture_rect(disc, Rect2(p - Vector2(pr, pr), Vector2(pr, pr) * 2.0), false, Color(FOAM, 0.85 - 0.1 * k))
	var w := r * 5.0
	ci.draw_set_transform(at + side * sin(t * 47.0) * 2.0, dir.angle() - PI / 2.0, Vector2.ONE)
	ci.draw_texture_rect_region(tex(), Rect2(-w / 2.0, -w / 2.0, w, w), CELL.soda)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The coin over your head: it spins up, then shows its side for a moment.
## `show` = the view's {heads, t} after the flip ({} = none).
static func draw_coin(ci: CanvasItem, it: RunItems, at: Vector2, show: Dictionary) -> void:
	if it.coin == RunItems.COIN_FLIP:
		var k := clampf(it.coin_t / float(it.defs.coin.flip_s), 0.0, 1.0)
		var up := at + Vector2(0, -110.0 - 130.0 * sin(PI * minf(k * 1.08, 1.0)))
		var turns := 9.0
		var ph := k * turns * PI  # lands on its real side
		var c := cos(ph)
		var odd := posmod(floori(ph / PI + 0.5), 2) == 1  # which face you see now
		var last_odd := int(turns) % 2 == 1
		var heads := (odd == last_odd) == it.coin_heads
		var w := 92.0 + 34.0 * sin(PI * k)
		var sq := maxf(absf(c), 0.1)
		ci.draw_texture_rect_region(tex(), Rect2(up.x - w * 0.5, up.y - w * sq * 0.5, w, w * sq), CELL.coin if heads else CELL.tails)
	elif not show.is_empty():
		var t := float(show.t)
		var a := clampf((1.0 - t) / 0.25, 0.0, 1.0)
		var w := 92.0 * (1.0 + 0.9 * exp(-t * 7.0) + 0.35 * t)
		draw(ci, "coin" if show.heads else "tails", at + Vector2(0, -110.0 - 30.0 * t), w, Color(1, 1, 1, a))
