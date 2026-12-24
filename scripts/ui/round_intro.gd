class_name RoundIntro
extends Control
## The short screen before a round (cosmetics "intro"): your cell and the boss
## you're about to fight. Four styles, drawn in code, no image files of their
## own. A tap or any key skips it. The Style screen plays it on a loop.

signal finished

const SKIP_AFTER := 0.2  # a tap on PLAY that's still going down doesn't skip it
const FADE := 0.16  # into the arena
const HOLD := 0.9  # the preview rests on the last frame before replaying

static var _glow: Texture2D  # kept: a texture made inside _draw is freed before it renders

var style := "versus"
var duration := 3.2
var hint := ""  # "TAP TO SKIP", shown once the picture has landed
var loop := false  # the Style screen's preview: silent, replays
var boss := {}  # {sprite, color, name}
var stage_name := ""
var stage_label := ""
var accent := Color("#5ce1e6")
var look := {}  # Cosmetics.look: the hero wears your shape and colour

var _t := 0.0
var _cue := 0  # sounds played so far
var _done := false
var _tex: Texture2D
var _tex_of := "-"
var _shake := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE if loop else Control.MOUSE_FILTER_STOP
	clip_contents = true
	if _glow == null:
		_glow = ShapeTextures.glow(128)


func restart() -> void:
	_t = 0.0
	_cue = 0
	_done = false


func skip() -> void:
	if not loop and _t >= SKIP_AFTER:
		_t = maxf(_t, duration - FADE)


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		skip()
		accept_event()


func _process(delta: float) -> void:
	_t += minf(delta, 0.05)  # a hitch on the first frame must not eat the screen
	if loop:
		if _t > duration + HOLD:
			restart()
	else:
		modulate.a = clampf((duration - _t) / FADE, 0.0, 1.0)
		if _t >= duration and not _done:
			_done = true
			finished.emit()
	queue_redraw()


# ------------------------------------------------------------------ helpers

func _p() -> float:
	return clampf(_t / duration, 0.0, 1.0)


func _seg(a: float, b: float) -> float:
	return clampf((_p() - a) / (b - a), 0.0, 1.0)


## Ease out with a small overshoot.
func _back(x: float) -> float:
	var y := x - 1.0
	return y * y * (2.7 * y + 1.7) + 1.0


func _unit() -> float:
	return minf(size.x, size.y) / 720.0


func _portrait() -> bool:
	return size.y > size.x * 1.15


func _boss_color() -> Color:
	return GameData.color(str(boss.get("color", "#ff2d55")))


func _boss_name() -> String:
	return str(boss.get("name", "Mother Cell")).to_upper()


func _sound(at: float, n: int, id: String, pitch: float = 1.0) -> void:
	if not loop and _cue == n and _p() >= at:
		_cue += 1
		Sfx.play(id, 0.0, pitch)


## The boss's campaign sprite, facing you, in her colour.
func _boss_at(c: Vector2, sz: float, alpha: float = 1.0) -> void:
	var spr := str(boss.get("sprite", ""))
	if spr != _tex_of:
		_tex_of = spr
		_tex = load("res://assets/processed/overhaul/boss_df%s.png" % ("_" + spr if spr != "" else ""))
	if _tex == null:
		return
	var cell := _tex.get_width() / 16
	var r := Rect2(c + _shake - Vector2(sz, sz) / 2.0, Vector2(sz, sz))
	draw_texture_rect_region(_tex, r, Rect2(4 * cell, 0, cell, cell), Color(_boss_color(), alpha))
	draw_texture_rect_region(_tex, r, Rect2(4 * cell, cell, cell, cell), Color(1, 1, 1, alpha))


func _hero(c: Vector2, r: float, head: Vector2) -> void:
	HeroArt.draw(self, c + _shake, r, HeroArt.shape_of(look.get("shape", {})), look.get("skin", {}),
		{"head": head.normalized(), "ang": head.angle(), "look": head.normalized(), "speed": 0.7, "t": _t, "chomp": 0.0})


func _glow_at(c: Vector2, w: float, h: float, col: Color) -> void:
	draw_texture_rect(_glow, Rect2(c - Vector2(w, h) / 2.0, Vector2(w, h)), false, col)


## Display text centred on `c`, narrowed to `max_w`.
func _text(s: String, c: Vector2, sz: float, col: Color, max_w: float = 0.0) -> void:
	var font := UiKit.display_font()
	var z := maxi(int(sz), 9)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x
	var room := max_w if max_w > 0.0 else size.x * 0.94
	if w > room:
		z = maxi(int(z * room / w), 9)
		w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x
	var at := c + Vector2(-w / 2.0, z * 0.35)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, z, maxi(int(z * 0.22), 4), Color(UiKit.OUTLINE, col.a))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, z, col)


func _draw() -> void:
	_shake = Vector2.ZERO
	match style:
		"dive":
			_dive()
		"monitor":
			_monitor()
		"casefile":
			_casefile()
		_:
			_versus()
	if hint != "" and not loop:
		var on := clampf((_t - 0.9) * 3.0, 0.0, 1.0) * 0.6
		if on > 0.0:
			_text(hint, Vector2(size.x / 2.0, size.y * 0.966), 24.0 * _unit(), Color(1, 1, 1, on))


# ------------------------------------------------------------------ versus

func _versus() -> void:
	var w := size.x
	var h := size.y
	var tall := _portrait()
	var u := _unit() if tall else minf(h / 720.0, w / 1200.0)  # both fighters fit a squarer window
	var slide := (1.0 - _back(_seg(0.0, 0.2))) * w * 0.8
	var shake := (1.0 - _seg(0.3, 0.45)) if _p() > 0.3 else 0.0
	_shake = Vector2(sin(_t * 90.0), cos(_t * 70.0)) * shake * 12.0 * u
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0d0616"))
	var mine := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.36), Vector2(0, h * 0.64)]) if tall \
		else PackedVector2Array([Vector2(0, 0), Vector2(w * 0.62, 0), Vector2(w * 0.38, h), Vector2(0, h)])
	var theirs := PackedVector2Array([Vector2(w, h * 0.36), Vector2(w, h), Vector2(0, h), Vector2(0, h * 0.64)]) if tall \
		else PackedVector2Array([Vector2(w * 0.62, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.38, h)])
	var bc := _boss_color()
	for half in [[mine, Color("#0c4f63"), Color("#19b3b6"), -slide], [theirs, bc.darkened(0.62), bc.darkened(0.22 if bc.get_luminance() > 0.45 else 0.0), slide]]:
		var pts: PackedVector2Array = half[0]
		for i in pts.size():
			pts[i] += Vector2(half[3], 0)
		draw_polygon(pts, PackedColorArray([half[1], half[2], half[1], half[2]]))
	for i in 16:  # speed lines, rushing both ways
		var dir := 1.0 if i % 2 == 0 else -1.0
		var x := fposmod(dir * _t * w * 1.4 + i * w * 0.37, w * 1.6) - w * 0.3
		draw_rect(Rect2(x, h * (i + 0.5) / 16.0, w * 0.28, 3.0 * u), Color(1, 1, 1, 0.14))
	var a := Vector2(0, h * 0.64) if tall else Vector2(w * 0.38, h)
	var b := Vector2(w, h * 0.36) if tall else Vector2(w * 0.62, 0)
	draw_line(a, b, Color(1, 1, 1, 0.25), 30.0 * u)
	draw_line(a, b, Color.WHITE, 10.0 * u)
	var bob := sin(_t * 5.0) * 7.0 * u
	var me := Vector2(w * 0.4, h * 0.3) if tall else Vector2(w * 0.28, h * 0.54)
	var foe := Vector2(w * 0.6, h * 0.71) if tall else Vector2(w * 0.75, h * 0.51)
	var fz := 430.0 * u if tall else 500.0 * u
	_glow_at(me + Vector2(-slide, 150.0 * u), 440.0 * u, 110.0 * u, Color(0, 0, 0, 0.5))
	_glow_at(foe + Vector2(slide, 170.0 * u), 440.0 * u, 110.0 * u, Color(0, 0, 0, 0.5))
	_boss_at(foe + Vector2(slide, -bob), fz)
	_hero(me + Vector2(-slide, bob), (125.0 if tall else 140.0) * u, Vector2(1, -0.12))
	if _p() > 0.22:  # VS slams down
		var s := lerpf(3.2, 1.0, _back(_seg(0.22, 0.34)))
		draw_set_transform(size / 2.0 + _shake, -0.14, Vector2(s, s))
		_text("VS", Vector2.ZERO, 150.0 * u, Color("#ffd166"))
		draw_set_transform(Vector2.ZERO)
	var on := _seg(0.12, 0.3)
	_text("%s  ·  %s" % [stage_label, stage_name] if stage_label != "" else stage_name, Vector2(w / 2.0, h * (0.075 if tall else 0.1)), 52.0 * u, Color(1, 1, 1, on))
	_text(_boss_name(), Vector2(w * (0.62 if tall else 0.75), h * (0.875 if tall else 0.88)), 54.0 * u, Color(1, 1, 1, _seg(0.3, 0.4)), w * (0.7 if tall else 0.46))
	_sound(0.0, 0, "dash", 0.8)
	_sound(0.3, 1, "thump", 0.9)


# ------------------------------------------------------------------ dive

func _dive() -> void:
	var w := size.x
	var h := size.y
	var u := _unit()
	var mid := Vector2(w * 0.5 + sin(_t * 1.9) * w * 0.02, h * (0.45 if _portrait() else 0.4) + cos(_t * 2.3) * h * 0.015)
	var reach := maxf(w, h) * 0.62
	draw_rect(Rect2(Vector2.ZERO, size), Color("#4a0c1e"))
	var rings: Array = []
	for i in 14:
		rings.append([fposmod(i / 14.0 + _t * 0.7, 1.0), float(i) * 2.3])
	rings.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for ring in rings:
		var z: float = ring[0]
		var rad := reach * 0.06 / (1.04 - z)
		var pts := PackedVector2Array()
		for i in 33:
			var a := i / 32.0 * TAU
			var wob: float = 1.0 + 0.09 * sin(a * 5.0 + ring[1]) + 0.05 * sin(a * 9.0 + ring[1] * 3.0)
			pts.append(mid + Vector2(cos(a), sin(a)) * rad * wob)
		var alpha := minf(1.0, z * 4.0)
		draw_polyline(pts, Color(Color("#ff5a74").lerp(Color("#3d0716"), z), alpha), rad * 0.6)
		draw_polyline(pts, Color(1.0, 0.5, 0.58, 0.3 * z), maxf(rad * 0.05, 1.0))
	_glow_at(mid, reach, reach, Color(1.0, 0.72, 0.56, 0.55))
	# The boss waits at the far end, closer every moment.
	var near := _seg(0.05, 0.9)
	_boss_at(mid, lerpf(70.0 * u, minf(560.0 * u, h * 0.56), near * near), minf(1.0, _p() * 4.0))
	for i in 22:  # red cells rushing past
		var z := fposmod(i * 0.618 + _t * (0.7 + (i % 5) * 0.08), 1.0)
		var ang := i * 2.39996
		var d := reach * 0.075 * (0.45 + (i % 4) * 0.17) / (1.03 - z)
		var s := minf(minf(w, h) * 0.1, 5.0 * u / (1.03 - z))
		var at := mid + Vector2(cos(ang), sin(ang)) * d * 1.5
		draw_circle(at, s + maxf(1.0, s * 0.1), Color("#1a0410", z))
		draw_circle(at, s, Color("#e0304a", z))
		draw_circle(at, s * 0.48, Color("#a3142f", z))
	_hero_behind(Vector2(w / 2.0 + sin(_t * 4.0) * 26.0 * u, h * (0.76 if _portrait() else 0.75) + sin(_t * 6.0) * 10.0 * u), 92.0 * u)
	_text("%s  ·  %s" % [stage_label, stage_name] if stage_label != "" else stage_name, Vector2(w / 2.0, h * 0.09), 54.0 * u, Color.WHITE)
	_text(_boss_name(), Vector2(w / 2.0, h * 0.91), 58.0 * u, Color(Color("#ffd166"), _seg(0.45, 0.6)))
	_sound(0.0, 0, "dash", 0.6)
	_sound(0.55, 1, "thump", 0.7)


## Your cell seen from behind: the body in your colour, the headband's knot and
## its two ribbons streaming out.
func _hero_behind(p: Vector2, r: float) -> void:
	var skin: Dictionary = look.get("skin", {})
	var body := GameData.color(str(skin.get("body", "#f4f1ff")))
	var band := GameData.color(str(skin.get("band", "#ff3d5e")))
	var bandana := HeroArt.shape_of(look.get("shape", {})) == "bandana"
	if bandana:
		for side in [-1.0, 1.0]:
			var top := PackedVector2Array()
			var low := PackedVector2Array()
			for i in 9:
				var k := i / 8.0
				var at := p + Vector2(side * r * (0.8 + k * 1.6), -r * 0.12 + k * r * (0.75 if side < 0 else 0.45) + sin(_t * 9.0 + k * 5.0 + side) * r * 0.2 * k)
				var half := r * 0.2 * (1.0 - k * 0.45)
				top.append(at - Vector2(0, half))
				low.append(at + Vector2(0, half))
			low.reverse()
			var shape := top + low
			draw_colored_polygon(shape, band.darkened(0.15) if side < 0 else band)
			shape.append(shape[0])
			draw_polyline(shape, HeroArt.INK, r * 0.07)
	draw_circle(p, r * 1.1, HeroArt.INK)
	draw_circle(p, r, body.darkened(0.3))
	draw_circle(p + Vector2(-r * 0.08, -r * 0.1), r * 0.86, body.darkened(0.08))
	draw_circle(p + Vector2(-r * 0.24, -r * 0.3), r * 0.48, body.lightened(0.25))
	if bandana:
		draw_arc(p + Vector2(0, -r * 1.05), r * 1.02, PI * 0.26, PI * 0.74, 18, band, r * 0.34)
		draw_circle(p + Vector2(0, -r * 0.04), r * 0.22, HeroArt.INK)
		draw_circle(p + Vector2(0, -r * 0.04), r * 0.15, band)


# ------------------------------------------------------------------ monitor

## The heartbeat trace, 0..1 across the screen -> -1 (down) .. 1 (up).
func _ecg(x: float) -> float:
	var beat := fposmod(x * 3.0 + 0.5, 1.0)  # three beats; the middle one is the boss's
	var big := 2.2 if absf(x - 0.5) < 0.17 else 1.0
	var v := 0.0
	v += 0.12 * exp(-pow((beat - 0.3) / 0.04, 2.0))
	v -= 0.18 * exp(-pow((beat - 0.45) / 0.014, 2.0))
	v += 0.75 * exp(-pow((beat - 0.5) / 0.018, 2.0))
	v -= 0.28 * exp(-pow((beat - 0.55) / 0.016, 2.0))
	v += 0.2 * exp(-pow((beat - 0.72) / 0.055, 2.0))
	return v * big * 0.62


func _monitor() -> void:
	var w := size.x
	var h := size.y
	var u := _unit()
	var tall := _portrait()
	var alarm := _seg(0.44, 0.5)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#03100c").lerp(Color("#1c040a"), alarm))
	var line := Color("#3dffa2").lerp(Color("#ff4560"), alarm)
	var step := 52.0 * u
	for i in int(w / step) + 1:
		draw_rect(Rect2(i * step, 0, 2.0, h), Color(line, 0.08))
	for i in int(h / step) + 1:
		draw_rect(Rect2(0, i * step, w, 2.0), Color(line, 0.08))
	var base := h * (0.69 if tall else 0.72)
	var amp := h * (0.13 if tall else 0.22)
	var head := _seg(0.0, 0.92)
	var pts := PackedVector2Array()
	var n := int(160.0 * head)
	for i in n + 1:
		var x := head * i / maxf(n, 1.0)
		pts.append(Vector2(x * w, base - _ecg(x) * amp))
	if pts.size() > 1:
		draw_polyline(pts, Color(line, 0.25), 18.0 * u, true)
		draw_polyline(pts, line, 6.0 * u, true)
	var thud := exp(-pow((_p() - 0.52) / 0.06, 2.0))
	var foe := Vector2(w / 2.0, h * (0.4 if tall else 0.39))
	if _p() > 0.44:
		_glow_at(foe, 620.0 * u, 620.0 * u, Color(_boss_color(), 0.35 + 0.2 * thud))
		_boss_at(foe, (440.0 + 80.0 * thud) * u * _back(_seg(0.44, 0.62)))
	var tip := Vector2(head * w, base - _ecg(head) * amp)
	_glow_at(tip, 190.0 * u, 190.0 * u, Color(line, 0.45))
	_hero(tip, 44.0 * u, Vector2(1, 0))
	_text("%s  ·  %s" % [stage_label, stage_name] if stage_label != "" else stage_name, Vector2(w / 2.0, h * 0.08), 50.0 * u, Color.WHITE)
	var blink := 1.0 if _p() > 0.75 or fmod(_t, 0.26) < 0.17 else 0.35
	if _p() > 0.5:
		_text("THREAT: %s" % _boss_name(), Vector2(w / 2.0, h * (0.875 if tall else 0.91)), 58.0 * u, Color(Color("#ff6b7f"), blink))
	_sound(0.16, 0, "click", 1.9)
	_sound(0.46, 1, "thump", 0.8)
	_sound(0.6, 2, "click", 2.1)


# ------------------------------------------------------------------ case file

func _casefile() -> void:
	var w := size.x
	var h := size.y
	var u := _unit()
	var tall := _portrait()
	var ink := Color("#33200f")
	var hit := _seg(0.55, 0.65)
	var shake := (1.0 - _seg(0.65, 0.8)) if _p() > 0.65 else 0.0
	draw_rect(Rect2(Vector2.ZERO, size), Color("#231409"))
	_glow_at(size / 2.0, w * 1.5, h * 1.5, Color(1.0, 0.82, 0.55, 0.3))
	var sheet := Vector2(640, 940) if tall else Vector2(1020, 620)
	sheet *= u * minf(1.0, minf(w / ((sheet.x + 40.0) * u), h / ((sheet.y + 40.0) * u)))
	var k := sheet.x / (640.0 if tall else 1020.0)  # sheet units
	var c := size / 2.0 + Vector2(sin(_t * 80.0), cos(_t * 66.0)) * shake * 12.0 * u
	c.y += (1.0 - _back(_seg(0.0, 0.18))) * h
	draw_set_transform(c, -0.025)
	var r := Rect2(-sheet / 2.0, sheet)
	draw_rect(Rect2(r.position + Vector2(14, 18) * k, r.size), Color(0, 0, 0, 0.4))
	draw_rect(Rect2(r.position + Vector2(40, -34) * k, Vector2(260, 60) * k), Color("#c9a060"))  # the folder's tab
	draw_rect(r, Color("#e6c88e"))
	draw_rect(r.grow(-20.0 * k), Color("#fbf3df"))
	# The mugshot.
	var photo := Rect2(Vector2(-170, -440) * k, Vector2(340, 340) * k) if tall else Rect2(Vector2(-450, -210) * k, Vector2(390, 390) * k)
	draw_rect(Rect2(photo.position + Vector2(8, 10) * k, photo.size), Color(0, 0, 0, 0.25))
	draw_rect(photo, Color.WHITE)
	var inner := photo.grow(-18.0 * k)
	draw_rect(inner, Color("#2a1a30"))
	for i in 5:  # height lines
		draw_rect(Rect2(inner.position.x, inner.position.y + inner.size.y * (i + 0.5) / 5.0, inner.size.x, 3.0 * k), Color(1, 1, 1, 0.16))
	var was := _shake
	_shake = Vector2.ZERO
	_boss_at(inner.get_center(), inner.size.x * 1.12)
	_shake = was
	draw_rect(Rect2(photo.position + Vector2(photo.size.x * 0.4, -26.0 * k), Vector2(70, 44) * k), Color(0.8, 0.82, 0.85, 0.95))  # the clip
	# The typed lines.
	var lines := [["PATIENT FILE", 58.0], ["SITE:  %s" % stage_name.trim_prefix("THE "), 36.0], ["THREAT:  %s" % _boss_name(), 36.0], ["ORDER:  EAT ON SIGHT", 36.0]]
	var x0 := -270.0 * k if tall else -10.0 * k
	var y := 0.0 if tall else -200.0 * k
	var room := 540.0 * k if tall else 480.0 * k
	var typed := _seg(0.14, 0.55) * lines.size()
	var font := UiKit.display_font()
	for i in lines.size():
		var full: String = lines[i][0]
		var z := int(float(lines[i][1]) * k)
		var fw := font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x
		if fw > room:
			z = int(z * room / fw)
		draw_string(font, Vector2(x0, y + z), full.left(int(full.length() * clampf(typed - i, 0.0, 1.0))), HORIZONTAL_ALIGNMENT_LEFT, -1, z, ink)
		y += float(lines[i][1]) * k * (1.75 if i == 0 else 1.6)
		if i == 0:
			draw_rect(Rect2(x0, y - 30.0 * k, room, 4.0 * k), Color(ink, 0.6))
	draw_set_transform(Vector2.ZERO)
	_hero(Vector2(c.x + sheet.x * 0.38, c.y + sheet.y * 0.47), 74.0 * u, Vector2(-0.8, -0.6))
	if _p() > 0.55:  # the stamp
		var s := lerpf(2.6, 1.0, hit * hit)
		var at := c + (Vector2(40, 355) * k if tall else Vector2(190, 185) * k)
		draw_set_transform(at, -0.2, Vector2(s, s))
		var box := Rect2(Vector2(-200, -68) * k, Vector2(400, 136) * k)
		var red := Color(0.82, 0.08, 0.16, hit)
		draw_rect(box, red, false, 12.0 * k)
		draw_rect(box.grow(-18.0 * k), red, false, 4.0 * k)
		draw_string(font, Vector2(-200 * k, 32.0 * k), "EAT IT", HORIZONTAL_ALIGNMENT_CENTER, 400 * k, int(92 * k), red)
		draw_set_transform(Vector2.ZERO)
	_sound(0.0, 0, "dash", 1.3)
	_sound(0.65, 1, "thump", 0.65)
