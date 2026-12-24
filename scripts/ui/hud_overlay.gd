class_name HudOverlay
extends Control
## In-run HUD drawn directly: XP bar, level, timer, kills, boss bar, the
## floating virtual joystick, the dash button, off-screen arrows to loot and
## elites, and short toasts. Ignores input; Main handles touches.

var world: World
var pal: Dictionary
var font: Font
var _combo: DigitAtlas  # the streak counter's glyphs
var stick_active := false
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var stick_radius := 90.0
var show_perf := false
var quality_tier := 0  # W1 auto quality tier (Main), shown in the perf readout
var sim_ms := 0.0
var fx_count := 0
var cam_pos := Vector2.ZERO  # world position at the screen centre
var cam_zoom := 1.0  # WorldView's camera zoom (arrows map world -> screen with it)
## "Living Specimen" (overhaul builds): HP, XP and dash charges live on the
## cell, the boss's HP rings the boss, the corners stay empty.
var specimen := false
var cell_r := 18.0  # the drawn cell's radius in world units (Main, from WorldView)
var boss_r := 60.0  # ... and the boss's
var popped := false  # the cell burst at death: no rings
var _hp_seen := 1.0
var _hp_ghost := 1.0  # the lost slice lingers a moment
var _hp_hit := 0.0
const XP_H := 22.0  # XP bar height
# Danger readability: a red edge vignette at low HP that pulses with the
# heartbeat (Main sets low_hp and calls beat()), and a soft glow at the screen
# edge on the side a hit came from (hit_from). Edges only: cheap fill rate.
var low_hp := 0.0  # 0 = fine .. 1 = nearly dead
var _beat := 0.0
var _hits: Array = []  # [dir: Vector2, t: float]
var _edge_tex: Array = []  # 4 alpha ramps, opaque at the screen edge: left, right, top, bottom
var _blob_tex: Texture2D  # 64x64 soft radial blob
var juice: Dictionary = {}  # set by Main (balance.juice)
var evo_seq: Dictionary = {}  # Main's evolution sequence while it plays (t, dur, burst, name, desc, color, weapon)
var dash_radius := 72.0
var dash_margin := 40.0
var elite_color := Color("#ffd166")
var toasts: Array = []  # {text, color, t, life}
var _notice_text := ""
var _notice_t := 0.0
var _up_pop := 0.0  # UPGRADE button: 1 when a level-up arrives, fading
var _up_seen := 0
var _xp_flash := 0.0
var cpu_ms := 0.0  # CPU ms spent drawing the HUD since Main last read it
var view_ms := 0.0  # set by Main (smoothed WorldView CPU ms)
var level_word := "VIRULENCE"  # "DIFFICULTY" in the campaign (Main)
var bench_text := ""  # "BENCHMARK 32" while the benchmark runs
var _perf_text := ""  # line 1: fps, refresh rate, quality tier
var _perf_text2 := ""  # line 2: CPU ms, draw calls, counts
var _perf_t := 0.0
var _perf_worst := 0.0  # longest frame in the current 1 s window
var _perf_min_fps := 0.0
# Layers that redraw only when what they show changes (cheap HUD, see
# docs/POLISH_PLAN.md Phase 1): the owned-upgrade strip + button labels, and
# the top bars/readouts (at most 20x a second). Everything that animates every
# frame stays in this node's own _draw.
var _strip_layer: Control
var _keys_layer: Control  # desktop key chips (S2: static, so drawn once per layout instead of every frame)
var _sig_keys := ""
var _bars_layer: BakedLayer  # top panel + weapon strip, rendered to a texture when they change
var _sig_strip := PackedInt32Array()
var _sig_strip_drawn := PackedInt32Array()
var _sig_bars := PackedInt32Array()
var _sig_bars_drawn := PackedInt32Array()
var _bars_wait := 0.0
## A rebake re-renders the panel (a texture pass). In a phone's browser that is
## dear enough to halve its rate: counters every 0.3 s, HP and the like 0.1 s.
var _bake_gap := 0.1 if OS.has_feature("web") else 0.05
var _bake_slow := 0.2 if OS.has_feature("web") else 0.1
var _sig_world: World = null
var icon_atlas: IconAtlas  # set by Main; baked icons for the strip
var _hint_text := ""
var coach := {}  # the tutorial's prompt this frame (World.coach(), set by Main)
var show_keys := false  # desktop (CrazyGames landscape): key chips on the buttons + hover rings
var hover_pos := Vector2(-9999, -9999)  # the mouse (desktop), for the hover ring; set by Main
var _coach_idx := -1
var _coach_t := 0.0  # time the current prompt has been up
var _coach_shown := ""  # the prompt text on screen; a replaced one fades out
var _coach_old := ""
var _coach_old_t := 0.0  # fade-out time left for _coach_old
const COACH_FADE_S := 0.3
var title_t := -1.0  # first-launch title over the dish (>= 0 while showing)
var quiet := false:  # an overlay is open (level-up, chest, pause): no banners, titles or toasts under it
	set(v):
		quiet = v
		if _keys_layer != null:
			_keys_layer.visible = not v  # (the HUD doesn't repaint while paused: stray "E" / "SPACE" chips stayed over the cards)
var _hint_t := 0.0  # time the current hint has been up
const HINT_S := 4.5
var streak_show := 10


func flash_xp() -> void:
	_xp_flash = 0.4


## Big centred message, e.g. "ELITE GERM!" or "EVOLUTION READY".
## Small "hit by X" label under the cell (what hurt you), refreshed per hit.
var _hurt_by := ""
var _hurt_by_t := 0.0


func hurt_by(text: String) -> void:
	_hurt_by = text
	_hurt_by_t = 1.0


## Removes a toast that no longer applies (e.g. "READY" once the thing started).
func drop_toast(text: String) -> void:
	for i in range(toasts.size() - 1, -1, -1):
		if toasts[i].text == text:
			toasts.remove_at(i)
	for i in range(_toast_wait.size() - 1, -1, -1):
		if _toast_wait[i].lines[0].text == text:
			_toast_wait.remove_at(i)


func clear_toasts() -> void:
	toasts.clear()
	_toast_wait.clear()


## Campaign (2026-12-23): one message card at a time (a title and at most its
## own line under it). Others wait their turn (two at most, dropped when
## stale); a bigger one takes over from a smaller one.
var _toast_wait: Array = []  # {lines: [..], born: frame, age: s}


func toast(text: String, color: Color, life: float = 2.0, px: float = 40.0) -> void:
	for t in toasts:
		if t.text == text:
			t.t = 0.0
			return
	var line := {"text": text, "color": color, "t": 0.0, "life": life, "px": px}
	if not lean:
		toasts.append(line)
		while toasts.size() > 3:
			toasts.pop_front()
		return
	var frame := Engine.get_process_frames()
	# A second line sent with a title joins its card.
	if not _toast_wait.is_empty():
		var last: Dictionary = _toast_wait.back()
		if int(last.born) == frame and last.lines.size() == 1 and px <= float(last.lines[0].px):
			last.lines.append(line)
			return
	if toasts.size() == 1 and float(toasts[0].t) == 0.0 and px <= float(toasts[0].px):
		toasts.append(line)
		return
	if toasts.is_empty():
		_lane_low = -1  # a new card picks its lane afresh
		toasts.append(line)
	elif _rank(px) > _rank(float(toasts[0].px)):
		_lane_low = -1
		if toasts[0].has("medal"):  # a trophy card waits its turn again rather than vanishing
			for l in toasts:
				l.t = 0.0
			_toast_wait.push_front({"lines": toasts, "born": frame, "age": -4.0})
		toasts = [line]
	else:
		for g in _toast_wait:
			if g.lines[0].text == text:
				return
		_toast_wait.append({"lines": [line], "born": frame, "age": 0.0})
		if _toast_wait.size() > 2:
			for i in _toast_wait.size():  # the oldest goes, never a trophy
				if not _toast_wait[i].lines[0].has("medal"):
					_toast_wait.remove_at(i)
					break


static func _rank(px: float) -> int:
	return 2 if px >= 50.0 else (1 if px > 30.0 else 0)


## A trophy tier reached: a gold card with its medal, queued like any big
## message (`medal`: emblem, color, metal).
func trophy_toast(name: String, medal: Dictionary) -> void:
	var lines := [{"text": "TROPHY UNLOCKED", "color": Color("#ffd166"), "t": 0.0, "life": 3.2, "px": 31.0, "medal": medal},
		{"text": name, "color": Color.WHITE, "t": 0.0, "life": 3.2, "px": 40.0}]
	if toasts.is_empty():
		_lane_low = -1
		toasts = lines
	else:
		_toast_wait.push_front({"lines": lines, "born": Engine.get_process_frames(), "age": -4.0})  # next, and not stale


## Ages the queue and shows the next card when the screen is free.
func _next_toast(delta: float) -> void:
	for g in _toast_wait:
		g.age += delta
	while not _toast_wait.is_empty() and float(_toast_wait[0].age) > 3.5:
		_toast_wait.pop_front()  # stale news
	if toasts.is_empty() and not _toast_wait.is_empty():
		_lane_low = -1
		toasts = _toast_wait.pop_front().lines


## A short skill callout (PERFECT!, OVERDRIVE!, MEGA KILL...) that pops just
## above your cell and rises, instead of joining the centre toasts (critic
## round 1: text piled up over the fight).
var pops: Array = []


func pop(text: String, color: Color, life: float = 1.0, key: String = "") -> void:
	for t in pops:
		if t.text == text or (key != "" and str(t.get("key", "")) == key):
			t.t = 0.0
			t.text = text  # a counter (GULP x5) updates in place
			return
	pops.append({"text": text, "color": color, "t": 0.0, "life": life, "key": key})
	if pops.size() > (1 if lean else 2):
		pops.pop_front()


func _draw_pops() -> void:
	if pops.is_empty() or world == null or not evo_seq.is_empty():  # (nothing under an evolution reveal)
		return
	var base: Vector2 = (world.p_pos - cam_pos) * cam_zoom + size / 2.0 - Vector2(0, (world.p_radius + 46.0) * cam_zoom)
	var y := 0.0
	for k in range(pops.size() - 1, -1, -1):
		var t: Dictionary = pops[k]
		var f: float = t.t / t.life
		var pop_s := 1.0 + 0.3 * maxf(0.0, 1.0 - t.t * 8.0)
		var a := clampf((1.0 - f) * 2.5, 0.0, 1.0)
		var at := base + Vector2(0, y - 30.0 * f)
		# Big and coloured with a heavy outline (a grey box read as a debug tag);
		# the outline keeps it readable over a boss or a hazard.
		_stext(t.text, at, 1, (40.0 if lean else 30.0) * pop_s, 14.0 if lean else 7.0, Color(t.color, a), 0.92 if lean else 0.6)
		y -= 46.0 if lean else 36.0


func dash_center() -> Vector2:
	return Vector2(size.x - dash_margin - dash_radius, size.y - dash_margin - dash_radius - 40.0)


func in_dash_button(p: Vector2) -> bool:
	return p.distance_to(dash_center()) <= dash_radius * 1.15


## UPGRADE sits in the right column above Outbreak and DASH (bottom-left
## clashed with the drag-anywhere joystick; the top-right pill was too small
## and too far).
const UPGRADE_R := 54.0


func upgrade_center() -> Vector2:
	if lean:  # no Surge button: UPGRADE sits right above DASH and its Surge ring
		return dash_center() + Vector2(0, -(dash_radius + UPGRADE_R + 40.0))
	return outbreak_center() + Vector2(0, -(OUTBREAK_R + UPGRADE_R + 26.0))


## Experimental overhaul campaign: the Surge fires itself, so the buttons are
## UPGRADE and DASH (the Surge meter rings DASH).
var lean := false


func in_upgrade_button(p: Vector2) -> bool:
	return world != null and world.pending_levelups > 0 and p.distance_to(upgrade_center()) <= UPGRADE_R * 1.2


## The Outbreak button sits above DASH (right thumb owns both).
const OUTBREAK_R := 46.0


func outbreak_center() -> Vector2:
	return dash_center() + Vector2(0, -(dash_radius + OUTBREAK_R + 26.0))


func outbreak_on() -> bool:
	return not lean and world != null and bool(world.bal.get("outbreak", {}).get("enabled", false))


func in_outbreak_button(p: Vector2) -> bool:
	return outbreak_on() and p.distance_to(outbreak_center()) <= OUTBREAK_R * 1.25


## Swarm orders: a button left of Outbreak shows the current order; tapping
## it fans out the three orders and pauses the run (Main stops stepping);
## tap one to switch, or anywhere else to close.
const ORDER_R := 44.0
const ORDER_OPT_R := 42.0
const ORDER_FAN := 124.0
var orders_open := false
var _orders_t := 0.0


func orders_on() -> bool:
	return world != null and world.conv_on


func order_center() -> Vector2:
	if lean:  # UPGRADE sits where the orders' row was: left of the ability (or in its place)
		var x := ability_center().x - (POWER_R + ORDER_R + 24.0 if world != null and world.ability != "" else 0.0)
		return Vector2(x, ability_center().y)
	return outbreak_center() + Vector2(-(OUTBREAK_R + ORDER_R + 30.0), 0)


## Fan positions: left, up-left, up (clear of UPGRADE on the right).
func order_option_center(k: int) -> Vector2:
	var a := PI + k * PI / 4.0
	return order_center() + Vector2(cos(a), sin(a)) * ORDER_FAN


## -2 = the order button, 0..2 = an option of the open fan, -1 = neither.
func order_button_at(p: Vector2) -> int:
	if not orders_on():
		return -1
	if orders_open:
		for k in World.ORDER_IDS.size():
			if p.distance_to(order_option_center(k)) <= ORDER_OPT_R * 1.2:
				return k
	if p.distance_to(order_center()) <= ORDER_R * 1.2:
		return -2
	return -1


func set_orders_open(on: bool) -> void:
	orders_open = on
	_orders_t = 0.0


func _order_color(k: int) -> Color:
	return GameData.color(world.bal.conversion.orders[World.ORDER_IDS[k]].color)


func _draw_order_icon(key: String, c: Vector2, px: float, col: Color) -> void:
	if icon_atlas != null and icon_atlas.has_icon(key, false):
		icon_atlas.draw_icon(self, key, c, px)
	else:
		IconArt.draw(self, key, c, px, col)


func _draw_orders() -> void:
	if not orders_on():
		return
	var cur := world.ally_order
	var c := order_center()
	var col := _order_color(cur)
	if orders_open:
		# Paused: dim the field and say so.
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35 * clampf(_orders_t / 0.12, 0.0, 1.0)))
		var ty := c.y - ORDER_FAN - 90.0
		draw_string_outline(font, Vector2(0, ty), "SWARM ORDERS", HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.fs(34), 8, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(0, ty), "SWARM ORDERS", HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.fs(34), Color.WHITE)
		draw_string(font, Vector2(0, ty + 34), "Paused. Tap an order, or anywhere to resume.", HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.fs(20), Color(1, 1, 1, 0.75))
	_dot(self, c, ORDER_R, Color(col, 0.22 if orders_open else 0.12))
	Strokes.arc(self, c, ORDER_R, 0, TAU, 40, Color(col, 0.85), 3.0)
	if world.order_cd > 0.0:
		var f := 1.0 - world.order_cd / maxf(float(world.bal.conversion.get("order_switch_s", 1.0)), 0.01)
		Strokes.arc(self, c, ORDER_R - 5.0, -PI / 2.0, -PI / 2.0 + TAU * f, 40, Color(1, 1, 1, 0.6), 4.0)
	_draw_order_icon("order_" + World.ORDER_IDS[cur], c, ORDER_R * 1.25, col)
	if not orders_open:
		return
	var grow := clampf(_orders_t / 0.12, 0.0, 1.0)
	for k in World.ORDER_IDS.size():
		var oc := _order_color(k)
		var p := c.lerp(order_option_center(k), grow)
		var on := k == cur
		_dot(self, p, ORDER_OPT_R + 4.0, Color(0, 0, 0, 0.45))
		_dot(self, p, ORDER_OPT_R, Color(oc, 0.35 if on else 0.16))
		Strokes.arc(self, p, ORDER_OPT_R, 0, TAU, 36, Color.WHITE if on else Color(oc, 0.9), 4.0 if on else 3.0)
		_draw_order_icon("order_" + World.ORDER_IDS[k], p, ORDER_OPT_R * 1.2, oc)
		var name := str(world.bal.conversion.orders[World.ORDER_IDS[k]].name).to_upper()
		var lp := p + Vector2(-60, ORDER_OPT_R + 22.0)
		draw_string_outline(font, lp, name, HORIZONTAL_ALIGNMENT_CENTER, 120, UiKit.fs(18), 5, Color(0, 0, 0, 0.7))
		draw_string(font, lp, name, HORIZONTAL_ALIGNMENT_CENTER, 120, UiKit.fs(18), Color.WHITE if on else oc)


## Small, non-blocking reminder above the UPGRADE button.
func notice(text: String) -> void:
	_notice_text = text
	_notice_t = 1.8


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	font = UiKit.display_font()  # chunky HUD text (Lilita One)
	_strip_layer = _layer(func() -> void: _draw_strip(_strip_layer))
	_keys_layer = _layer(func() -> void: _draw_key_chips(_keys_layer))
	_bars_layer = BakedLayer.new()
	_bars_layer.setup(Rect2(0, 0, 720, BARS_H), func(ci: CanvasItem) -> void:
		if world != null:
			var t0 := Time.get_ticks_usec()
			_draw_bars(ci)
			_draw_owned(ci)
			Prof.add("hud.panel_rebake", t0 if Prof.on else 0)
			cpu_ms += (Time.get_ticks_usec() - t0) / 1000.0)
	add_child(_bars_layer)
	_combo = DigitAtlas.new()  # the streak counter changes on every kill: baked glyphs, no text layout
	_combo.glyphs = "0123456789x"
	_combo.px = 64
	_combo.edge = 12
	_combo.columns = 6
	add_child(_combo)
	_combo.bake()
	_edge_tex = _make_edge_texs()
	_blob_tex = _make_blob_tex()
	_sig_strip.resize(6)
	_sig_bars.resize(17)


func _layer(painter: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(func() -> void:
		if world != null:
			var t0 := Time.get_ticks_usec()
			painter.call()
			cpu_ms += (Time.get_ticks_usec() - t0) / 1000.0)
	add_child(c)
	return c

func _process(delta: float) -> void:
	_notice_t = maxf(0.0, _notice_t - delta)
	_up_pop = maxf(0.0, _up_pop - delta * 2.2)
	if world != null:
		if world.pending_levelups > _up_seen:
			_up_pop = 1.0
		_up_seen = world.pending_levelups
	_xp_flash = maxf(0.0, _xp_flash - delta)
	if specimen and world != null:
		var hf := clampf(world.p_hp / maxf(world.p_max_hp, 1.0), 0.0, 1.0)
		if hf < _hp_seen - 0.001:
			_hp_hit = 1.0
		_hp_seen = hf
		_hp_hit = maxf(0.0, _hp_hit - delta * 3.0)
		_hp_ghost = maxf(hf, _hp_ghost - delta * 0.45) if _hp_ghost > hf else hf
	_update_streak(delta)
	_beat = maxf(0.0, _beat - delta * 3.0)
	var hl := float(juice.get("hurt_dir_s", 0.45))
	var hi := 0
	while hi < _hits.size():
		_hits[hi][1] += delta
		if _hits[hi][1] >= hl:
			_hits.remove_at(hi)
		else:
			hi += 1
	if orders_open:
		_orders_t += delta
	if _hint_text != "":
		_hint_t += delta
	if int(coach.get("index", -1)) != _coach_idx:
		_coach_idx = int(coach.get("index", -1))
		_coach_t = 0.0
	_coach_t += delta
	var ctxt := str(coach.get("text", "")) if evo_seq.is_empty() else ""
	if ctxt != _coach_shown:
		if _coach_shown != "" and ctxt == "":
			_coach_old = _coach_shown  # it leaves by fading up instead of vanishing
			_coach_old_t = COACH_FADE_S
		elif ctxt != "":
			_coach_old_t = 0.0  # a new line replaces it outright (no overlap)
		_coach_shown = ctxt
		if ctxt != "":
			_coach_t = 0.0  # a new line pops in fresh
	if _coach_old_t > 0.0:
		_coach_old_t = maxf(0.0, _coach_old_t - delta)
	if title_t >= 0.0 and not quiet:  # the title waits under an overlay (it shows again after)
		title_t += delta
		if title_t > TITLE_S:
			title_t = -1.0
	if show_perf and world != null:
		_update_perf(delta)
	_next_toast(delta)
	var i := 0
	for p in pops:
		p.t += delta
	while not pops.is_empty() and pops[0].t >= pops[0].life:
		pops.pop_front()
	while i < toasts.size():
		toasts[i].t += delta
		if toasts[i].t >= toasts[i].life:
			toasts.remove_at(i)
		else:
			i += 1
	if visible:
		queue_redraw()
		if world != null:
			var tl := Prof.t()
			_update_layers(delta)
			Prof.add("hud.layer_sig", tl)


func _draw() -> void:
	if world == null:
		return
	var t0 := Time.get_ticks_usec()
	_draw_hud()
	cpu_ms += (Time.get_ticks_usec() - t0) / 1000.0


func _draw_hud() -> void:
	var w := size.x
	if world.stasis_on():  # Lab ability: time stopped
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.6, 0.88, 1.0, 0.15))
	var tp := Prof.t()
	_draw_danger()
	_draw_hurt_info()
	if not specimen:
		_draw_xp_live(w)
	elif not (quiet and evo_seq.is_empty()):
		_draw_cell_rings()
		_draw_boss_ring()
	if world.def_on:
		_draw_defense_live(w)
	Prof.add("hud.danger_xp", tp)
	tp = Prof.t()
	_draw_arrows()
	Prof.add("hud.arrows", tp)
	tp = Prof.t()
	var covered := quiet and evo_seq.is_empty()  # an overlay is open: its buttons would look tappable through it
	if not covered:
		_draw_dash_button()
		_draw_upgrade_button()
		_draw_outbreak_button()
		_draw_rift_power_button()
		_draw_ability_button()
	_draw_rift_hud(w)
	_draw_orders()
	if show_keys and not covered and not quiet:  # no stray key chips over the level-up or pause
		_draw_keys()
	elif _sig_keys != "":
		_sig_keys = ""
		_keys_layer.queue_redraw()  # clears the chips
	Prof.add("hud.buttons", tp)
	tp = Prof.t()
	if quiet and evo_seq.is_empty():
		Prof.add("hud.text", tp)
		return
	# Toasts (below the first-launch title while it shows, so STAGE 1 never sits on the name).
	var ty := 290.0 if title_t < 0.0 or title_text == "" else 370.0
	var tsc := (0.72 if w > size.y else 0.82) if lean else 1.0  # (phone: a little smaller over the fight, critic round 6)  # campaign desktop: a smaller card in a lane clear of the fight (critic round 4)
	if lean and not toasts.is_empty():
		ty = _toast_lane(w, tsc)
	if lean:
		_draw_toast_card(w, ty, tsc)
	else:
		for t in toasts:
			var k: float = t.t / t.life
			var pop := 1.0 + 0.25 * maxf(0.0, 1.0 - t.t * 6.0)
			var a := clampf((1.0 - k) * 3.0, 0.0, 1.0)
			var px: float = t.get("px", 40.0)
			_stext(t.text, Vector2(w / 2.0, ty), 1, px * pop, 8.0 * px / 40.0, Color(t.color, a), 0.6)
			ty += px * 1.45  # room for the pop-in (x1.25) without touching the next line
	_draw_pops()
	_draw_streak(w)
	_draw_symptom(w)
	_draw_hint(w)
	_draw_coach(w)
	_draw_title(w)
	Prof.add("hud.text", tp)
	# Perf readout for playtests (balance.json debug.show_perf).
	if show_perf:
		# Two short lines on a dark strip under the top panel (2026-12-01: at the
		# very bottom it was too long for a phone and hidden by screen edges).
		var py := TOP_PANEL.end.y + 76.0
		draw_rect(Rect2(w / 2.0 - 250.0, py - 4.0, 500.0, 54.0), Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(0, py + 20.0), _perf_text, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(22), Color(1, 1, 0.6))
		draw_string(font, Vector2(0, py + 44.0), _perf_text2, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(18), Color(1, 1, 0.6, 0.85))
	if bench_text != "":
		draw_string_outline(font, Vector2(0, 200), bench_text, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(34), 8, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(0, 200), bench_text, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(34), Color(1, 1, 0.6))
	if not evo_seq.is_empty():
		_draw_evolution(w)
		return
	# Floating joystick.
	if stick_active:
		_dot(self, stick_origin, stick_radius, Color(1, 1, 1, 0.08))
		Strokes.arc(self, stick_origin, stick_radius, 0, TAU, 48, Color(1, 1, 1, 0.25), 3.0)
		var off := (stick_pos - stick_origin).limit_length(stick_radius)
		var knob := stick_origin + off
		_dot(self, knob, 34, Color(1, 1, 1, 0.35))
		# Direction marker on the base rim once you're past the dead zone.
		if off.length() > stick_radius * 0.15:
			var d := off.normalized()
			var tip := stick_origin + d * (stick_radius + 14.0)
			var side := d.orthogonal() * 9.0
			draw_primitive(PackedVector2Array([tip, tip - d * 14.0 + side, tip - d * 14.0 - side]), PackedColorArray([Color(1, 1, 1, 0.5)]), PackedVector2Array())


## Evolution sequence overlay: the field dims while the cell charges
## ("EVOLVING..."), a white flash at the burst, then a banner with the evolved
## icon, "EVOLUTION!", the name (popping in) and what it does.
func _draw_evolution(w: float) -> void:
	var t := float(evo_seq.t)
	var burst := float(evo_seq.burst)
	var dur := float(evo_seq.dur)
	var col: Color = evo_seq.color
	var fade_out := clampf((dur - t) / 0.25, 0.0, 1.0)
	var dim := clampf(t / 0.25, 0.0, 1.0) * fade_out
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.0, 0.06, 0.55 * dim))
	var cy := size.y * 0.30
	if t < burst:
		var pulse := 0.6 + 0.4 * sin(t * 18.0)
		var es := int(36.0 + 10.0 * t / burst)
		draw_string_outline(font, Vector2(0, cy + 40), "EVOLVING...", HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(es), 9, Color(0, 0, 0, 0.7 * dim))
		draw_string(font, Vector2(0, cy + 40), "EVOLVING...", HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(es), Color(col.lightened(0.35), (0.7 + 0.3 * pulse) * dim))
		return
	var k := t - burst
	if k < 0.3:
		if lean:  # campaign: a short flash in the weapon's colour, not a white-out (critic round 4: it read as a grey wash)
			draw_rect(Rect2(Vector2.ZERO, size), Color(col.lightened(0.4), 0.3 * (1.0 - k / 0.3)))
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.85 * (1.0 - k / 0.3)))
	var pop := 1.0 + 0.6 * exp(-9.0 * k) * cos(14.0 * k)
	var a := clampf(k / 0.08, 0.0, 1.0) * fade_out
	var ip := 120.0 * minf(pop, 1.3)
	var key: String = evo_seq.weapon
	var ic := Vector2(w / 2.0, cy - 40.0)
	IconArt.draw(self, key, ic, ip, col, true)  # not the atlas: it is drawn big
	var t1 := cy + 60.0
	draw_string_outline(font, Vector2(0, t1), "EVOLUTION!", HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(32), 8, Color(0, 0, 0, 0.7 * a))
	draw_string(font, Vector2(0, t1), "EVOLUTION!", HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(32), Color(pal.ui_accent, a))
	var name := str(evo_seq.name).to_upper()
	_stext(name, Vector2(w / 2.0, t1 + 76), 1, 64.0 * pop, 12.0, Color(col.lightened(0.15), a), 0.75)
	draw_string_outline(font, Vector2(0, t1 + 122), str(evo_seq.desc), HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(24), 6, Color(0, 0, 0, 0.6 * a))
	draw_string(font, Vector2(0, t1 + 122), str(evo_seq.desc), HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(24), Color(1, 1, 1, 0.9 * a))


## Rift Power button (left of DASH, once you've won one): kill meter ring,
## the power's weapon icon, level pips; glows when ready.
const POWER_R := 46.0
const POWER_ICON := {"lance": "chain", "barrage": "bolt", "phalanx": "orbit", "heatwave": "nova"}


func power_center() -> Vector2:
	var c := dash_center() + Vector2(-(dash_radius + POWER_R + 26.0), 0)
	if world != null and world.ability != "":
		c.x -= POWER_R * 2.0 + 20.0  # the Lab ability owns the spot next to DASH
	return c


## Lab ability button (left of DASH): kill-meter ring, the ability's icon,
## level pips; glows when ready; while active the ring drains with the time left.
func ability_center() -> Vector2:
	return dash_center() + Vector2(-(dash_radius + POWER_R + 26.0), 0)


func in_ability_button(p: Vector2) -> bool:
	return world != null and world.ability != "" and p.distance_to(ability_center()) <= POWER_R * 1.25


func _draw_ability_button() -> void:
	if world.ability == "":
		return
	var c := ability_center()
	var col := GameData.color(str(world.ab.get("color", "#ffffff")))
	var t := Time.get_ticks_msec() / 1000.0
	if world.ab_t > 0.0:
		var left := clampf(world.ab_t / float(world.ab.duration_s), 0.0, 1.0)
		_dot(self, c, POWER_R + 7.0, Color(col, 0.3))
		_gloss_disc(self, c, POWER_R, col)
		Strokes.arc(self, c, POWER_R - 5.0, -PI / 2.0, -PI / 2.0 + TAU * left, 40, Color.WHITE, 6.0)
	elif world.ability_ready():
		var pulse := 0.5 + 0.5 * sin(t * 7.0)
		_dot(self, c, POWER_R + 8.0 + 6.0 * pulse, Color(col, 0.16 + 0.14 * pulse))
		_gloss_disc(self, c, POWER_R, col)
	else:
		var f := clampf(world.ab_kills / world.ability_cost(), 0.0, 1.0)
		_gloss_disc(self, c, POWER_R, Color(0.24, 0.2, 0.38, 0.6))
		Strokes.arc(self, c, POWER_R - 5.0, -PI / 2.0, -PI / 2.0 + TAU * f, 40, Color(col, 0.95), 6.0)
	IconArt.draw(self, world.ability, c, POWER_R * 1.1, Color.WHITE if world.ab_t > 0.0 or world.ability_ready() else col)
	for k in world.ability_lv:
		_dot(self, c + Vector2((k - (world.ability_lv - 1) / 2.0) * 13.0, POWER_R - 2.0), 4.5, col)


func in_power_button(p: Vector2) -> bool:
	return world != null and world.rift_power != "" and p.distance_to(power_center()) <= POWER_R * 1.25


func _draw_rift_power_button() -> void:
	if world.rift_power == "":
		return
	var c := power_center()
	var col := GameData.color(world.bal.rift.boss.color)
	var f := clampf(world.rp_kills / world.rift_power_cost(), 0.0, 1.0)
	var ready := world.rift_power_ready()
	var t := Time.get_ticks_msec() / 1000.0
	if ready:
		var pulse := 0.5 + 0.5 * sin(t * 7.0)
		_dot(self, c, POWER_R + 8.0 + 6.0 * pulse, Color(col, 0.16 + 0.14 * pulse))
		_dot(self, c, POWER_R, Color(col, 0.5 + 0.2 * pulse))
		Strokes.arc(self, c, POWER_R, 0, TAU, 40, Color.WHITE, 3.0)
	else:
		_dot(self, c, POWER_R, Color(1, 1, 1, 0.06))
		Strokes.arc(self, c, POWER_R, 0, TAU, 40, Color(1, 1, 1, 0.14), 3.0)
		Strokes.arc(self, c, POWER_R - 4.0, -PI / 2.0, -PI / 2.0 + TAU * f, 40, Color(col, 0.85), 6.0)
	var key: String = POWER_ICON.get(world.rift_power, "outbreak")
	if icon_atlas != null and icon_atlas.has_icon(key, false):
		icon_atlas.draw_icon(self, key, c, POWER_R * 1.1)
	else:
		IconArt.draw(self, key, c, POWER_R * 1.1, Color.WHITE)
	for k in world.rift_power_lv:
		_dot(self, c + Vector2((k - (world.rift_power_lv - 1) / 2.0) * 13.0, POWER_R - 2.0), 4.5, col)


## In the arena: the time left as a bar + seconds. After an ejection: "RUN!"
## and the frozen seconds left.
func _draw_rift_hud(w: float) -> void:
	var col := GameData.color(world.bal.rift.boss.color) if world.rift_on else Color.WHITE
	if world.rift_state == World.RIFT_ACTIVE:
		var dur := float(world.bal.rift.duration_s)
		var left := maxf(dur - world.rift_t, 0.0)
		var r := Rect2(60, 146, w - 120, 6)
		draw_rect(r, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(r.position, Vector2(r.size.x * left / dur, r.size.y)), col if left > 5.0 else pal.player_hurt)
		var txt := "RIFT  %d" % ceili(left)
		draw_string_outline(font, Vector2(0, 184), txt, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(26), 7, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(0, 184), txt, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(26), col if left > 5.0 else pal.player_hurt)
	elif world.rift_grace > 0.0 and world.rift_ejected:
		var pulse := 1.0 + 0.15 * sin(Time.get_ticks_msec() / 60.0)
		var y := size.y * 0.32
		_stext("RUN!", Vector2(w / 2.0, y), 1, 84.0 * pulse, 12.0, pal.player_hurt)
		var sub := "%.1f" % world.rift_grace
		draw_string_outline(font, Vector2(0, y + 56), sub, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(40), 8, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(0, y + 56), sub, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(40), Color.WHITE)


func beat() -> void:
	_beat = 1.0


## A hit from direction `dir` (world space; the camera doesn't rotate). Hits
## from nearly the same side refresh one glow instead of stacking.
func hit_from(dir: Vector2) -> void:
	for h in _hits:
		if (h[0] as Vector2).dot(dir) > 0.85:
			h[0] = dir
			h[1] = 0.0
			return
	_hits.append([dir, 0.0])
	if _hits.size() > 3:
		_hits.pop_front()


func _draw_danger() -> void:
	var col: Color = pal.player_hurt
	if low_hp > 0.0:
		var a := float(juice.get("lowhp_alpha", 0.35)) * (0.45 + 0.55 * low_hp) + 0.22 * _beat
		var ew := float(juice.get("lowhp_width", 150.0)) * (0.7 + 0.3 * low_hp + 0.15 * _beat)
		var c := Color(col, minf(a, 0.8))
		draw_texture_rect(_edge_tex[0], Rect2(0, 0, ew, size.y), false, c)
		draw_texture_rect(_edge_tex[1], Rect2(size.x - ew, 0, ew, size.y), false, c)
		draw_texture_rect(_edge_tex[2], Rect2(0, 0, size.x, ew), false, c)
		draw_texture_rect(_edge_tex[3], Rect2(0, size.y - ew, size.x, ew), false, c)
	var life := float(juice.get("hurt_dir_s", 0.45))
	var ha := float(juice.get("hurt_dir_alpha", 0.22))
	var half := size / 2.0
	for h in _hits:
		var d: Vector2 = h[0]
		var k: float = h[1] / life
		# Where the ray from the centre leaves the screen.
		var tx := INF if absf(d.x) < 0.001 else half.x / absf(d.x)
		var ty := INF if absf(d.y) < 0.001 else half.y / absf(d.y)
		var edge := half + d * minf(tx, ty)
		var gs := Vector2(360, 360)
		draw_texture_rect(_blob_tex, Rect2(edge - gs / 2.0, gs), false, Color(col, ha * (1.0 - k) * (1.0 - k)))


## A text line `below` HUD units under the cell (the floating words go above it).
func _under_player(below: float) -> float:
	if world == null:
		return size.y * 0.5 + below
	return ((world.p_pos - cam_pos) * cam_zoom).y + size.y * 0.5 + below


func _draw_hurt_info() -> void:
	var font := get_theme_default_font()
	var drop := _ring_r() - 20.0 if specimen else 0.0  # clear of the membrane
	if _hurt_by_t > 0.0 and _hurt_by != "":
		_hurt_by_t -= get_process_delta_time()
		var a := clampf(_hurt_by_t * 2.0, 0.0, 1.0)
		var y := _under_player(64.0 + drop)
		draw_string_outline(font, Vector2(0, y), _hurt_by, HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.fs(22), 6, Color(0, 0, 0, 0.7 * a))
		draw_string(font, Vector2(0, y), _hurt_by, HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.fs(22), Color(pal.player_hurt.lightened(0.3), a))
	if low_hp > 0.35:
		var a := 0.55 + 0.45 * _beat
		var y := _under_player(98.0 + drop)
		draw_string_outline(font, Vector2(0, y), "LOW HP", HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.fs(30), 8, Color(0, 0, 0, 0.7 * a))
		draw_string(font, Vector2(0, y), "LOW HP", HORIZONTAL_ALIGNMENT_CENTER, size.x, UiKit.fs(30), Color(pal.player_hurt.lightened(0.55), a))


static func _make_edge_texs() -> Array:
	var h := Image.create(64, 1, false, Image.FORMAT_RGBA8)
	var v := Image.create(1, 64, false, Image.FORMAT_RGBA8)
	for i in 64:
		var t := 1.0 - i / 63.0
		h.set_pixel(i, 0, Color(1, 1, 1, t * t * t))
		v.set_pixel(0, i, Color(1, 1, 1, t * t * t))
	var out := [ImageTexture.create_from_image(h)]
	h.flip_x()
	out.append(ImageTexture.create_from_image(h))
	out.append(ImageTexture.create_from_image(v))
	v.flip_y()
	out.append(ImageTexture.create_from_image(v))
	return out


static func _make_blob_tex() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)


## The animated part of the XP bar (every frame; the bar itself is cached):
## a bright tip at the fill edge, a glow that pulses faster as the bar nears
## full, and a white flash + sweep when it fills.
func _draw_xp_live(_w: float) -> void:
	var r := XP_RECT
	var f := clampf(world.xp / world.xp_next, 0.0, 1.0)
	var t := Time.get_ticks_msec() / 1000.0
	var x := r.size.x * f
	if f > 0.0:
		draw_rect(Rect2(r.position.x + maxf(x - 8.0, 0.0), r.position.y, minf(8.0, x), r.size.y), Color(1, 1, 1, 0.45))
	if f >= 0.75:
		var near := (f - 0.75) / 0.25
		var pulse := 0.5 + 0.5 * sin(t * (6.0 + 10.0 * near))
		draw_rect(Rect2(r.position, Vector2(x, r.size.y)), Color(1, 1, 1, 0.18 * near * pulse))
	if _xp_flash > 0.0:
		var k := _xp_flash / 0.4
		draw_rect(r.grow(3.0), Color(1, 1, 1, 0.6 * k))
		var sx := r.position.x + r.size.x * (1.0 - k)
		draw_rect(Rect2(sx - 30.0, r.position.y, 60.0, r.size.y), Color(1, 1, 1, 0.8 * k))


## The cell's on-screen ring radius (membrane = HP).
func _ring_r() -> float:
	return maxf(cell_r * cam_zoom * 1.3 + 9.0, 44.0)


## HP as the cell's membrane, XP as the arc around it, dash charges as pips
## orbiting both; two lab annotations give the numbers.
func _draw_cell_rings() -> void:
	if popped or world.p_down > 0.0:
		return
	var c := (world.p_pos - cam_pos) * cam_zoom + size / 2.0
	var t := Time.get_ticks_msec() / 1000.0
	var hp_f := clampf(world.p_hp / maxf(world.p_max_hp, 1.0), 0.0, 1.0)
	var col := SpecimenArt.hp_color(hp_f)
	var r := _ring_r() * (1.0 + 0.012 * sin(t * 2.4) + (0.06 * _beat if hp_f <= 0.3 else 0.0))
	# Membrane: the health you just lost stays pale for a moment.
	var w_hp := 8.0 + 5.0 * _hp_hit
	SpecimenArt.gauge(self, c, r, _hp_ghost, Color(1, 1, 1, 0.75), w_hp)
	if hp_f > 0.0:
		Strokes.arc(self, c, r, -PI / 2.0, -PI / 2.0 + TAU * hp_f, maxi(4, int(56 * hp_f)), col, w_hp)
	SpecimenArt.ticks(self, c, r, [0.2, 0.4, 0.6, 0.8], w_hp, Color(SpecimenArt.INK, 0.85), 3.0)
	# XP: a thinner arc outside it.
	var xr := r + 13.0
	var xf := clampf(world.xp / maxf(world.xp_next, 1.0), 0.0, 1.0)
	SpecimenArt.gauge(self, c, xr, xf, pal.xp_bar, 4.0)
	if _xp_flash > 0.0:
		var k := _xp_flash / 0.4
		Strokes.arc(self, c, xr + 14.0 * (1.0 - k), 0.0, TAU, 48, Color(1, 1, 1, k), 6.0 * k + 1.0)
	# Dash charges: pips drifting around the outside.
	var max_c := world.dash_max_charges()
	for k in max_c:
		var a := t * 0.55 + TAU * k / float(max_c) + PI / 2.0
		var p := c + Vector2.from_angle(a) * (xr + 15.0)
		_dot(self, p, 10.0, Color(SpecimenArt.INK, 0.9))
		if k < world.p_dash_charges:
			_dot(self, p, 7.0, Color.WHITE)
			_dot(self, p, 4.0, IconArt.COLORS.dash)
		elif k == world.p_dash_charges:
			var f := 1.0 - world.p_dash_cd / maxf(world.dash_cooldown(), 0.01)
			Strokes.arc(self, p, 6.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(f, 0.02, 1.0), 14, Color(SpecimenArt.RIM, 0.9), 3.0)
	# Annotations: health to the upper left, level to the upper right.
	_annotate(c, r, -1.0, str(ceili(world.p_hp)), col)
	_annotate(c, xr, 1.0, "LV %d" % world.level, pal.xp_bar)


## A lab annotation: a leader line off a ring and a short label at its end.
func _annotate(c: Vector2, r: float, side: float, txt: String, col: Color) -> void:
	var d := Vector2(side * 0.72, -0.69)
	var a := c + d * (r + 3.0)
	var b := c + d * (r + 24.0)
	var e := b + Vector2(side * 14.0, 0)
	draw_line(a, b, Color(col, 0.85), 2.0)
	draw_line(b, e, Color(col, 0.85), 2.0)
	_stext(txt, e + Vector2(side * 5.0, 7.0), 0 if side > 0.0 else 2, 22.0, 6.0, Color.WHITE, 0.85)


## The boss's health rings the boss itself; off screen, a small gauge waits at
## the screen edge in its direction.
func _draw_boss_ring() -> void:
	var bi := world.boss_index
	if bi < 0 or bi >= world.e_hp.size():
		return
	var f := clampf(world.e_hp[bi] / maxf(world.e_maxhp[bi], 1.0), 0.0, 1.0)
	var col := GameData.color(str(world.boss_def.get("color", "#ff2d55")))
	var bname := str(world.bal.rift.boss.name) if world.rift_state == World.RIFT_ACTIVE else str(world.enemy_defs[world.e_type[bi]].name)
	var c := (world.e_pos[bi] - cam_pos) * cam_zoom + size / 2.0
	var r := boss_r * cam_zoom + 14.0
	var phases: Array = world.boss_def.get("phase_at", [])
	var view := Rect2(Vector2.ZERO, size)
	if view.grow(r * 0.4).has_point(c):  # enough of the ring is on screen
		SpecimenArt.gauge(self, c, r, f, pal.hp_bar, 11.0, 72)
		SpecimenArt.ticks(self, c, r, phases, 11.0, Color.WHITE, 4.0)
		var y := c.y - r - 16.0
		if y < 170.0:  # no room above (the timer is there): label under it
			y = minf(c.y + r + 34.0, size.y - 24.0)
		var x := clampf(c.x, 170.0, size.x - 170.0)
		_stext("%s  %d%%" % [bname.to_upper(), ceili(f * 100.0)], Vector2(x, y), 1, 28.0, 7.0, col.lightened(0.45), 0.9)
	else:
		var half := size / 2.0
		var dir := (c - half).normalized()
		var box := Rect2(Vector2(96, 200), size - Vector2(192, 380))
		var tx := INF
		var ty := INF
		if dir.x != 0.0:
			tx = ((box.end.x if dir.x > 0.0 else box.position.x) - half.x) / dir.x
		if dir.y != 0.0:
			ty = ((box.end.y if dir.y > 0.0 else box.position.y) - half.y) / dir.y
		var p := half + dir * minf(tx, ty)
		_dot(self, p, 34.0, SpecimenArt.GLASS)
		SpecimenArt.gauge(self, p, 34.0, f, pal.hp_bar, 8.0, 40)
		_stext("BOSS", p + Vector2(0, 8), 1, 22.0, 5.0, col.lightened(0.45))


## Specimen top: only the run clock, centred like a label on the eyepiece,
## with the boss countdown and the run's two counters under it.
func _draw_specimen_top(ci: CanvasItem) -> void:
	var w := size.x
	var mx := w / 2.0
	SpecimenArt.plate(ci, Rect2(mx - 104.0, 6.0, 208.0, 88.0), 14, SpecimenArt.GLASS)
	ci.draw_line(Vector2(mx - 176.0, 34.0), Vector2(mx - 112.0, 34.0), Color(SpecimenArt.RIM, 0.55), 2.0)
	ci.draw_line(Vector2(mx + 112.0, 34.0), Vector2(mx + 176.0, 34.0), Color(SpecimenArt.RIM, 0.55), 2.0)
	for k in 5:
		ci.draw_line(Vector2(mx - 176.0 + k * 16.0, 34.0), Vector2(mx - 176.0 + k * 16.0, 42.0), Color(SpecimenArt.RIM, 0.55), 2.0)
		ci.draw_line(Vector2(mx + 176.0 - k * 16.0, 34.0), Vector2(mx + 176.0 - k * 16.0, 42.0), Color(SpecimenArt.RIM, 0.55), 2.0)
	_text(ci, Vector2(mx - 100.0, 52.0), UiKit.fmt_time(world.time), 200.0, 46, pal.player_hurt if world.final_minute else Color.WHITE, 6, HORIZONTAL_ALIGNMENT_CENTER)
	var line := ""
	var lcol := SpecimenArt.RIM
	var vlev := int(world.bal.get("virulence", 1))
	if world.bal.has("stage"):
		var due := world.boss_due_t()
		lcol = GameData.color(str(world.boss_def.get("color", "#ff2d55"))).lightened(0.35)
		if due > 0.0 and not world.boss_killed and world.boss_spawn_t < 0.0:
			var soon := world.boss_arrive_t > 0.0 or due - world.time < 1.0
			line = "INCOMING!" if soon else "BOSS IN %s" % UiKit.fmt_time(maxf(due - world.time, 0.0))
		else:
			line = "CLEARED!" if world.boss_killed else "BOSS FIGHT!"
	elif vlev > 1:
		line = "%s %d" % [level_word, vlev]
	if line != "":
		_text(ci, Vector2(mx - 100.0, 82.0), line, 200.0, 20, lcol, 4, HORIZONTAL_ALIGNMENT_CENTER)
	# Kills and gold: one quiet line.
	var kt := str(world.kills)
	var gt := str(world.run_gold_now())
	var fs := UiKit.fs(20)
	var kw := font.get_string_size(kt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var gw := font.get_string_size(gt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := mx - (kw + gw + 76.0) / 2.0
	IconArt.draw(ci, "bare_skull", Vector2(x + 10.0, 112.0), 20.0, Color("#cfd2ff"))
	ci.draw_string_outline(font, Vector2(x + 24.0, 119.0), kt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, SpecimenArt.INK)
	ci.draw_string(font, Vector2(x + 24.0, 119.0), kt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	x += 24.0 + kw + 18.0
	var gcol: Color = pal.ui_accent if world.outbreak_t <= 0.0 else Color(1, 0.95, 0.6)
	IconArt.draw(ci, "gold", Vector2(x + 10.0, 112.0), 20.0, pal.ui_accent)
	ci.draw_string_outline(font, Vector2(x + 24.0, 119.0), gt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, SpecimenArt.INK)
	ci.draw_string(font, Vector2(x + 24.0, 119.0), gt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, gcol)


## Top bars and readouts (bars layer): XP, level, timer, kills, mode readout,
## Nucleus bars, boss bar. Redrawn only when one of them changes.
## Top panel (bars layer): level badge, HP and XP bars, timer, kills and run
## gold; the mode readout on the second row (right); Nucleus and boss bars
## below. Redrawn only when one of them changes.
func _draw_bars(ci: CanvasItem) -> void:
	var w := size.x
	if specimen:
		_draw_specimen_top(ci)
		_draw_mode_readout(ci)
		return
	# Panel.
	_rrect(ci, TOP_PANEL, 22.0, Color(0.06, 0.03, 0.13, 0.9 if lean else 0.72))
	# Level badge: a glossy gold disc with the level.
	var bc := Vector2(58, 58)
	_gloss_disc(ci, bc, 34.0, pal.ui_accent)
	var lt := str(world.level)
	var lfs := 36 if world.level < 100 else 28
	_text(ci, bc + Vector2(-34, 13), lt, 68.0, lfs, Color("#3a2200"), 0, HORIZONTAL_ALIGNMENT_CENTER)
	# HP bar (with the number) and XP bar.
	var hp_f := clampf(world.p_hp / maxf(world.p_max_hp, 1.0), 0.0, 1.0)
	_bar(ci, HP_RECT, hp_f, pal.hp_bar if hp_f > 0.3 else Color("#ff2e4d"))
	_text(ci, HP_RECT.position + Vector2(10, 19), "%d / %d" % [ceili(world.p_hp), roundi(world.p_max_hp)], HP_RECT.size.x - 20.0, 18, Color.WHITE, 5, HORIZONTAL_ALIGNMENT_LEFT)
	_bar(ci, XP_RECT, clampf(world.xp / world.xp_next, 0.0, 1.0), pal.xp_bar)
	# Timer (red in the final minute) and the Virulence level under it.
	_text(ci, Vector2(372, 74), UiKit.fmt_time(world.time), 156.0, 46, pal.player_hurt if world.final_minute else Color.WHITE, 9, HORIZONTAL_ALIGNMENT_CENTER)
	var vlev := int(world.bal.get("virulence", 1))
	if world.bal.has("stage"):  # campaign: the stage, and how long until its boss (critic round 2: no visible goal)
		var due := world.boss_due_t()
		var bcol := GameData.color(str(world.boss_def.get("color", "#ff2d55")))
		if due > 0.0 and not world.boss_killed and world.boss_spawn_t < 0.0:
			var soon := world.boss_arrive_t > 0.0 or due - world.time < 1.0  # (critic round 4: "BOSS IN 0:00" sat through her telegraph)
			_text(ci, Vector2(372, 100), "INCOMING!" if soon else "BOSS IN %s" % UiKit.fmt_time(maxf(due - world.time, 0.0)), 156.0, 20, bcol, 5, HORIZONTAL_ALIGNMENT_CENTER)
		elif world.boss_killed:
			_text(ci, Vector2(372, 98), "CLEARED!", 156.0, 16, Color("#7cff9b"), 4, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_text(ci, Vector2(372, 98), "BOSS FIGHT!", 156.0, 16, bcol, 4, HORIZONTAL_ALIGNMENT_CENTER)
	elif vlev > 1:
		_text(ci, Vector2(372, 98), "%s %d" % [level_word, vlev], 156.0, 16, Color("#ff5a7a"), 4, HORIZONTAL_ALIGNMENT_CENTER)
	# Kills and run gold, two matching rows (gold brightens in a frenzy).
	var gcol: Color = pal.ui_accent if world.outbreak_t <= 0.0 else Color(1, 0.95, 0.6)
	var rows := [["skull", Color("#cfd2ff"), str(world.kills), Color.WHITE, 46.0], ["gold", pal.ui_accent, str(world.run_gold_now()), gcol, 84.0]]
	for row in rows:
		var tw := font.get_string_size(row[2], HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(24)).x
		IconArt.draw(ci, "bare_" + str(row[0]) if row[0] == "skull" else str(row[0]), Vector2(600.0 - tw - 17.0, row[4]), 24.0, row[1])
		_text(ci, Vector2(500, float(row[4]) + 9.0), row[2], 100.0, 24, row[3], 5, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_mode_readout(ci)


## Second row, right: the mode's readout; then the Nucleus and boss bars.
func _draw_mode_readout(ci: CanvasItem) -> void:
	var w := size.x
	var readout := ""
	if world.conv_on:
		readout = "SWARM %d/%d" % [world.ally_count, world._ally_cap()]
		if world.swarm_power > 0.0:
			readout += "  +%d%%" % roundi(world.swarm_power * 100.0)
	elif world.terr != null:
		readout = GameData.text(world.bal, "INFECTED %d%%") % roundi(world.terr.infected_fraction() * 100.0)
	var goal: Dictionary = world.bal.territory.get("objective", {}) if world.terr != null else {}
	if readout != "" and not goal.is_empty():
		# crazygamesv2 V2: Disinfection progress bar under the readout (fills
		# to the last milestone, a tick per milestone; red once the Mother
		# Cell is called).
		_text(ci, Vector2(w - 330.0, 154), readout, 314.0, 24, pal.player_nucleus, 6, HORIZONTAL_ALIGNMENT_RIGHT)
		var ms: Array = goal.get("milestones", [])
		var top := float(ms[ms.size() - 1].at) if not ms.is_empty() else 1.0
		var f := clampf(world.terr.infected_fraction() / top, 0.0, 1.0)
		var done := world.clean_goal >= ms.size() and not ms.is_empty()
		var bar := Rect2(w - 236.0, 166.0, 220.0, 14.0)
		ci.draw_rect(bar.grow(3.0), Color(0, 0, 0, 0.6))
		if f > 0.0:
			ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), pal.player_hurt if done else pal.player_nucleus)
		for k in ms.size():
			var x := bar.position.x + bar.size.x * float(ms[k].at) / top
			ci.draw_line(Vector2(x, bar.position.y - 5.0), Vector2(x, bar.end.y + 5.0), Color.WHITE if k < world.clean_goal else Color(1, 1, 1, 0.5), 3.0)
	elif readout != "":
		_text(ci, Vector2(w - 330.0, 154), readout, 314.0, 24, pal.player_nucleus, 6, HORIZONTAL_ALIGNMENT_RIGHT)
	var by := 214.0
	if world.def_on:
		_draw_defense_bars(ci, w)
		by = 248.0
	if not specimen and world.boss_index >= 0 and world.boss_index < world.e_hp.size():
		var f := world.e_hp[world.boss_index] / world.e_maxhp[world.boss_index]
		var r := Rect2(60, by, w - 120, 20)
		var bname := str(world.bal.rift.boss.name) if world.rift_state == World.RIFT_ACTIVE else str(world.enemy_defs[world.e_type[world.boss_index]].name)
		if lean and size.x > size.y:  # campaign desktop: in the top strip beside the panel, out of the fight (critic round 2)
			r = Rect2(TOP_PANEL.end.x + 40.0, 58.0, w - TOP_PANEL.end.x - 40.0 - 150.0, 20.0)
			_rrect(ci, Rect2(r.position.x - 16.0, 16.0, r.size.x + 32.0, 76.0), 20.0, Color(0.06, 0.03, 0.13, 0.86))  # damage numbers ran through her name
			_text(ci, Vector2(r.position.x, 46.0), bname.to_upper(), r.size.x, 24, GameData.color(str(world.boss_def.get("color", "#ffffff"))).lightened(0.3), 6, HORIZONTAL_ALIGNMENT_CENTER)
			_bar(ci, r, f, pal.hp_bar)
			for ph in world.boss_def.get("phase_at", []):  # her phase marks
				var x := r.position.x + r.size.x * float(ph)
				ci.draw_line(Vector2(x, r.position.y - 3.0), Vector2(x, r.end.y + 3.0), Color(1, 1, 1, 0.7), 3.0)
			return
		_text(ci, Vector2(0, by - 8.0), bname.to_upper(), w, 22, Color.WHITE, 6, HORIZONTAL_ALIGNMENT_CENTER)
		_bar(ci, r, f, pal.hp_bar)


# ---- HUD drawing helpers (glossy chunky look, no textures)

const TOP_PANEL := Rect2(10, 8, 604, 102)
const BARS_H := 290.0  # the baked top area: panel, weapon strip, mode readout, boss / nucleus bars
const HP_RECT := Rect2(102, 24, 262, 26)
const XP_RECT := Rect2(102, 60, 262, 16)


## A rounded rectangle (a few rects + 4 circles: cheap, batched).
func _rrect(ci: CanvasItem, r: Rect2, rad: float, col: Color) -> void:
	rad = minf(rad, minf(r.size.x, r.size.y) / 2.0)
	ci.draw_rect(Rect2(r.position.x + rad, r.position.y, r.size.x - rad * 2.0, r.size.y), col)
	ci.draw_rect(Rect2(r.position.x, r.position.y + rad, rad, r.size.y - rad * 2.0), col)
	ci.draw_rect(Rect2(r.end.x - rad, r.position.y + rad, rad, r.size.y - rad * 2.0), col)
	for p in [r.position + Vector2(rad, rad), Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.position.x + rad, r.end.y - rad), r.end - Vector2(rad, rad)]:
		_dot(ci, p, rad, col)


## A chunky bar: dark outline, dark track, coloured fill with a light band.
func _bar(ci: CanvasItem, r: Rect2, f: float, col: Color) -> void:
	var rad := r.size.y / 2.0
	_rrect(ci, r.grow(3.0), rad + 3.0, UiKit.OUTLINE)
	_rrect(ci, r, rad, Color(0.16, 0.11, 0.27))
	if f > 0.0:
		var fw := maxf(r.size.x * f, r.size.y)
		_rrect(ci, Rect2(r.position, Vector2(fw, r.size.y)), rad, col)
		_rrect(ci, Rect2(r.position + Vector2(rad * 0.5, 3.0), Vector2(maxf(fw - rad, 2.0), r.size.y * 0.3)), r.size.y * 0.15, Color(1, 1, 1, 0.3))


## Text with an optional dark outline (outline 0 = none).
func _text(ci: CanvasItem, pos: Vector2, txt: String, width: float, fs: int, col: Color, outline: int, align: HorizontalAlignment) -> void:
	if outline > 0:
		ci.draw_string_outline(font, pos, txt, align, width, UiKit.fs(fs), outline, UiKit.OUTLINE)
	ci.draw_string(font, pos, txt, align, width, UiKit.fs(fs), col)


## A filled circle as one textured quad (perf: draw_circle builds a polygon
## every call; the HUD drew ~30 a frame, ~0.5 ms on his phone). The 256 px
## disc keeps the edge crisp at the biggest button size.
func _dot(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	if r <= 0.0:
		return
	ci.draw_texture_rect(ShapeTextures.disc_shared(256), Rect2(c.x - r, c.y - r, r * 2.0, r * 2.0), false, col)


## A glossy disc button face: dark outline, a darker lower edge (3D), the
## face, and a soft highlight on top.
func _gloss_disc(ci: CanvasItem, c: Vector2, r: float, face: Color) -> void:
	_dot(ci, c + Vector2(0, 3), r + 4.0, Color(0, 0, 0, 0.35 * face.a))
	_dot(ci, c, r + 3.0, Color(UiKit.OUTLINE, face.a))
	_dot(ci, c, r, Color(face.darkened(0.35), face.a))
	_dot(ci, c - Vector2(0, r * 0.1), r * 0.9, face)
	ci.draw_set_transform(c - Vector2(0, r * 0.42), 0.0, Vector2(1.0, 0.5))
	_dot(ci, Vector2.ZERO, r * 0.62, Color(1, 1, 1, 0.3 * face.a))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Desktop (show_keys): a small key chip under each button and a soft ring
## around the one under the mouse. Fixed font size, a handful of quads.
func _draw_keys() -> void:
	var btns := [[dash_center(), dash_radius, "SPACE"]]
	if world.pending_levelups > 0:
		btns.append([upgrade_center(), UPGRADE_R, "E"])
	if outbreak_on():
		btns.append([outbreak_center(), OUTBREAK_R, "Q"])
	if world.ability != "":
		btns.append([ability_center(), POWER_R, "R"])
	if orders_on() and not orders_open:
		btns.append([order_center(), ORDER_R, "1-3"])
	for b in btns:
		var c: Vector2 = b[0]
		var r: float = b[1]
		if hover_pos.distance_to(c) <= r * 1.15:
			Strokes.arc(self, c, r + 9.0, 0.0, TAU, 48, Color(1, 1, 1, 0.55), 4.0)
	var br := build_rect()
	if br.grow(6).has_point(hover_pos):
		draw_rect(br.grow(4), Color(1, 1, 1, 0.5), false, 3.0)
	# The chips themselves never change while the layout stays the same:
	# they live on their own layer, redrawn only when this signature changes.
	var sig := "%d|%s|%s|%s|%s" % [world.get_instance_id(), size, dash_radius, br, btns.map(func(b: Array) -> String: return str(b[2]))]
	if sig != _sig_keys:
		_sig_keys = sig
		_keys_layer.queue_redraw()


func _draw_key_chips(ci: CanvasItem) -> void:
	if not show_keys:
		return
	var btns := [[dash_center(), dash_radius, "SPACE"]]
	if world.pending_levelups > 0:
		btns.append([upgrade_center(), UPGRADE_R, "E"])
	if outbreak_on():
		btns.append([outbreak_center(), OUTBREAK_R, "Q"])
	if world.ability != "":
		btns.append([ability_center(), POWER_R, "R"])
	if orders_on() and not orders_open:
		btns.append([order_center(), ORDER_R, "1-3"])
	for b in btns:
		_key_chip(ci, (b[0] as Vector2) + Vector2(0, float(b[1]) + 2.0), str(b[2]))
	var br := build_rect()
	_key_chip(ci, Vector2(br.end.x + 52.0, br.position.y + br.size.y / 2.0 - 10.0), "B BUILD")  # clear of the strip (it read "3 BUILD")


func _key_chip(ci: CanvasItem, at: Vector2, key: String) -> void:
	var fs := UiKit.fs(15)  # measured at the size it is drawn (the floor made "B BUILD" read "B BUIL")
	var tw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(at.x - tw / 2.0 - 8.0, at.y - 10.0, tw + 16.0, fs + 7.0)
	_rrect(ci, r.grow(2.0), 8.0, Color(1, 1, 1, 0.22))
	_rrect(ci, r, 7.0, Color(0.09, 0.05, 0.17, 0.92))
	ci.draw_string(font, Vector2(r.position.x, r.position.y + fs + 1.0), key, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(1, 1, 1, 0.78))


## True when the mouse is over one of the HUD's own buttons (pointer cursor).
func hovering_button() -> bool:
	if not show_keys or world == null:
		return false
	var p := hover_pos
	return in_dash_button(p) or in_upgrade_button(p) or in_outbreak_button(p) or in_ability_button(p) or in_build_button(p) or (orders_on() and order_button_at(p) != -1)


## The DASH / UPGRADE labels (strip layer; the owned strip itself is baked
## with the top panel).
func _draw_strip(ci: CanvasItem) -> void:
	if quiet and evo_seq.is_empty():
		return  # under an overlay (the buttons aren't drawn either)
	var dc := dash_center()
	_text(ci, dc + Vector2(-dash_radius, 10), "DASH", dash_radius * 2.0, 28, Color(1, 1, 1, 1.0 if world.can_dash() else 0.45), 7 if world.can_dash() else 0, HORIZONTAL_ALIGNMENT_CENTER)
	if lean and size.y > size.x and world.ability != "":  # phone: an hourglass alone said nothing
		var ac := ability_center()
		_text(ci, ac + Vector2(-90.0, POWER_R + 30.0), str(world.ab.get("name", world.ability)).to_upper(), 180.0, 20, Color.WHITE, 6, HORIZONTAL_ALIGNMENT_CENTER)
	var uc := upgrade_center()
	var n := world.pending_levelups
	if n > 0:
		_text(ci, uc + Vector2(-UPGRADE_R, 8.0), "UPGRADE", UPGRADE_R * 2.0, 18, pal.ui_accent if specimen else Color("#3a2200"), 0, HORIZONTAL_ALIGNMENT_CENTER)
		var b := uc + Vector2(UPGRADE_R * 0.72, -UPGRADE_R * 0.72)
		_dot(ci, b, 21.0, UiKit.OUTLINE)
		_dot(ci, b, 18.0, pal.player_hurt)
		_text(ci, b + Vector2(-20, 8), str(n), 40.0, 22, Color.WHITE, 0, HORIZONTAL_ALIGNMENT_CENTER)


## Decides which cached layers need a redraw this frame.
func _update_layers(delta: float) -> void:
	_bars_layer.region = Rect2(0, 0, size.x, BARS_H)
	var fresh := world != _sig_world
	_sig_world = world
	var owned_sum := 0
	for id in world.owned:
		owned_sum = owned_sum * 31 + int(world.owned[id]) + id.hash() % 997
	_sig_strip[0] = owned_sum
	_sig_strip[1] = world.evolved.size()
	_sig_strip[2] = world.pending_levelups
	_sig_strip[3] = 1 if world.can_dash() else 0
	_sig_strip[4] = 1 if icon_atlas != null and icon_atlas.baked else 0
	_sig_strip[5] = 1 if quiet and evo_seq.is_empty() else 0
	if fresh or _sig_strip != _sig_strip_drawn:
		_sig_strip_drawn = _sig_strip.duplicate()
		_strip_layer.queue_redraw()
		_bars_layer.refresh()  # the owned strip lives in the baked panel
	var w := size.x
	_sig_bars[0] = int(clampf(world.xp / world.xp_next, 0.0, 1.0) * w)
	_sig_bars[1] = int(_xp_flash * 20.0)
	_sig_bars[2] = world.level
	_sig_bars[3] = int(world.time)
	_sig_bars[4] = world.kills
	_sig_bars[13] = world.run_gold_now()
	_sig_bars[14] = 1 if world.outbreak_t > 0.0 else 0
	_sig_bars[15] = ceili(world.p_hp)
	_sig_bars[16] = roundi(world.p_max_hp)
	_sig_bars[5] = world.ally_count * 1000 + roundi(world.swarm_power * 100.0)
	_sig_bars[6] = roundi(world.terr.infected_fraction() * 100.0) if world.terr != null else 0
	var bi := world.boss_index
	_sig_bars[7] = int(world.e_hp[bi] / world.e_maxhp[bi] * w) if bi >= 0 and bi < world.e_hp.size() else -1
	if world.def_on:
		_sig_bars[8] = world.wave * 4 + (0 if world.wave_state == "breather" else 1) + (2 if world.free_mode else 0)
		_sig_bars[9] = ceili(world.wave_t) if world.wave_state == "breather" else 0
		_sig_bars[10] = floori(world.biomass)
		_sig_bars[11] = int(world.core_hp / maxf(world.core_max, 1.0) * w)
		_sig_bars[12] = int(fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.25) if world.core_hp < world.core_max * 0.3 else 0
	_bars_wait -= delta
	if fresh or (_bars_wait <= -_bake_slow and _sig_bars != _sig_bars_drawn) or (_bars_wait <= 0.0 and _bars_urgent()):
		_sig_bars_drawn = _sig_bars.duplicate()
		_bars_wait = _bake_gap
		_bars_layer.refresh()


## W8: a rebake re-renders the whole panel (a texture pass), and late in a run
## kills, gold and XP change every frame. Those counters refresh at most every
## 0.15 s (web 0.3 s); the clock, HP, level, the boss bar, Outbreak and the
## nucleus within 0.05 s (web 0.1 s).
func _bars_urgent() -> bool:
	for k in [2, 3, 7, 11, 12, 14, 15, 16]:  # (3: the run clock ticks evenly)
		if _sig_bars[k] != _sig_bars_drawn[k]:
			return true
	return false


## Arrows at the screen edge pointing to off-screen chests, elites and boss.
func _draw_arrows() -> void:
	var half := size / 2.0
	var inset := Rect2(Vector2(36, 150), size - Vector2(72, 330))
	var targets := []
	for p in world.c_pos:
		targets.append([p, pal.gem_large, true])
	for i in world.e_pos.size():
		if world.is_elite(i):
			targets.append([world.e_pos[i], elite_color, false])
	if world.boss_index >= 0 and world.boss_index < world.e_pos.size():
		targets.append([world.e_pos[world.boss_index], GameData.color(str(world.boss_def.get("color", "#ff2d55"))), false, 2.0])  # big: where the fight is
	if world.def_on:
		targets.append([world.core_pos, pal.core, false])
	if world.rift_state == World.RIFT_OPEN:
		targets.append([world.rift_pos, GameData.color(world.bal.rift.boss.color), false])
	for tg in targets:
		var sp: Vector2 = (tg[0] - cam_pos) * cam_zoom + half
		if Rect2(Vector2.ZERO, size).grow(-10).has_point(sp):
			continue
		var dir := (sp - half).normalized()
		# Walk from the centre to the inset rect edge along dir.
		var tx := INF
		var tyy := INF
		if dir.x != 0.0:
			tx = ((inset.end.x if dir.x > 0.0 else inset.position.x) - half.x) / dir.x
		if dir.y != 0.0:
			tyy = ((inset.end.y if dir.y > 0.0 else inset.position.y) - half.y) / dir.y
		var edge := half + dir * minf(tx, tyy)
		var c: Color = tg[1]
		var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 120.0)
		var sc: float = tg[3] if tg.size() > 3 else 1.0
		var tip := edge + dir * 18.0 * sc
		var side := dir.orthogonal() * 13.0 * sc
		if sc > 1.0:
			draw_primitive(PackedVector2Array([tip + dir * 4.0, edge - dir * 12.0 + side * 1.25, edge - dir * 12.0 - side * 1.25]), PackedColorArray([Color(0, 0, 0, 0.6 * pulse)]), PackedVector2Array())
		draw_primitive(PackedVector2Array([tip, edge - dir * 8.0 * sc + side, edge - dir * 8.0 * sc - side]), PackedColorArray([Color(c, pulse)]), PackedVector2Array())
		if tg[2]:
			draw_rect(Rect2(edge - dir * 28.0 - Vector2(9, 7), Vector2(18, 14)), Color(c, pulse))


func _draw_dash_button() -> void:
	var c := dash_center()
	var ready := world.can_dash()
	var max_c := world.dash_max_charges()
	if specimen:  # a glass lens: bright rim when ready
		_dot(self, c, dash_radius, Color(0.08, 0.36, 0.46, 0.72) if ready else SpecimenArt.GLASS)
		Strokes.arc(self, c, dash_radius, 0.0, TAU, 48, SpecimenArt.RIM if ready else Color(SpecimenArt.RIM, 0.28), 5.0 if ready else 3.0)
		Strokes.arc(self, c, dash_radius - 10.0, PI * 1.05, PI * 1.45, 12, Color(1, 1, 1, 0.45 if ready else 0.15), 4.0)
	else:
		_gloss_disc(self, c, dash_radius, Color(IconArt.COLORS.dash, 0.82) if ready else Color(0.24, 0.2, 0.38, 0.6))
	if world.p_dash_charges < max_c:
		var f := 1.0 - world.p_dash_cd / world.dash_cooldown()
		Strokes.arc(self, c, dash_radius - 6.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(f, 0.0, 1.0), 48, Color(pal.xp_bar, 0.8), 6.0)
	# Charge pips under the label when you have more than one.
	if max_c > 1:
		for k in max_c:
			var p := c + Vector2((k - (max_c - 1) / 2.0) * 16.0, 28.0)
			_dot(self, p, 5.0, Color(pal.xp_bar, 0.9) if k < world.p_dash_charges else Color(1, 1, 1, 0.2))


func _draw_upgrade_button() -> void:
	if lean:
		_draw_surge_ring()
	var c := upgrade_center()
	var n := world.pending_levelups
	var on := n > 0
	var accent: Color = pal.ui_accent
	if _notice_t > 0.0:
		var na := clampf(_notice_t / 0.5, 0.0, 1.0)
		var nfs := UiKit.fs(22)
		var tw := font.get_string_size(_notice_text, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
		var right := c.x - UPGRADE_R - 12.0
		var pr := Rect2(right - tw - 28.0, c.y - 18.0, tw + 28.0, 38.0)  # a pill: loose text read as debris
		if lean:  # under the weapon strip, where the weapons it talks about are
			var br := build_rect()
			pr.position = Vector2(br.position.x, br.end.y + 10.0)
			if size.y > size.x and world.boss_index >= 0:  # phone: the boss bar spans that line
				pr.position.y = maxf(pr.position.y, (248.0 if world.def_on else 214.0) + 30.0)
		var sb := UiKit._box(Color(0.07, 0.04, 0.13, 0.8 * na), 19, 0)
		sb.set_border_width_all(2)
		sb.border_color = Color(accent, 0.6 * na)
		draw_style_box(sb, pr)
		draw_string(font, Vector2(pr.position.x, pr.position.y + 26.0), _notice_text, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, nfs, Color(accent, na))
	if not on:
		return  # nothing banked: no button (it swallowed drags and dash taps)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0)
	if on:
		_dot(self, c, UPGRADE_R + 8.0 + 6.0 * pulse, Color(accent, 0.14 + 0.14 * pulse))
		# A level just arrived: a ring bursts off the button (nothing covers the fight).
		if _up_pop > 0.0:
			var k := 1.0 - _up_pop
			Strokes.arc(self, c, UPGRADE_R + 8.0 + 46.0 * k, 0.0, TAU, 40, Color(accent, _up_pop), 7.0 * _up_pop + 1.0)
		for s in 4:  # sparks circling while it waits
			var a := Time.get_ticks_msec() / 520.0 + s * TAU / 4.0
			_dot(self, c + Vector2.from_angle(a) * (UPGRADE_R + 9.0), 4.0, Color(1.0, 0.97, 0.8, 0.55 + 0.45 * pulse))
	if specimen:
		var ur := UPGRADE_R * (1.0 + 0.22 * _up_pop * _up_pop)
		_dot(self, c, ur, Color(SpecimenArt.INK, 0.85))
		Strokes.arc(self, c, ur - 3.0, 0.0, TAU, 48, accent, 6.0)
	else:
		_gloss_disc(self, c, UPGRADE_R * (1.0 + 0.22 * _up_pop * _up_pop), Color(accent, 0.95))


## Lean HUD: the Surge meter as a ring around DASH (fills with kills, white
## while the Surge runs). It fires by itself, so there is nothing to tap.
func _draw_surge_ring() -> void:
	if world == null or not bool(world.bal.get("outbreak", {}).get("enabled", false)):
		return
	var c := dash_center()
	var r := dash_radius + 12.0
	var col: Color = pal.get("outbreak", Color("#ff5dd6"))
	Strokes.arc(self, c, r, 0.0, TAU, 48, Color(0, 0, 0, 0.35), 7.0)
	if world.outbreak_t > 0.0:
		var left := world.outbreak_t / float(world.bal.outbreak.duration_s)
		Strokes.arc(self, c, r, -PI / 2.0, -PI / 2.0 + TAU * left, 48, Color.WHITE, 7.0)
	elif world.outbreak > 0.0:
		Strokes.arc(self, c, r, -PI / 2.0, -PI / 2.0 + TAU * world.outbreak, 48, Color(col, 0.95), 7.0)


## Outbreak: the rim fills with kills, the button glows when ready, and
## during the frenzy the rim shows the time left.
func _draw_outbreak_button() -> void:
	if not outbreak_on():
		return
	var c := outbreak_center()
	var col: Color = pal.get("outbreak", Color("#ff5dd6"))
	var r := OUTBREAK_R
	var t := Time.get_ticks_msec() / 1000.0
	if world.outbreak_t > 0.0:
		var left := world.outbreak_t / float(world.bal.outbreak.duration_s)
		_dot(self, c, r + 8.0 + 4.0 * sin(t * 12.0), Color(col, 0.3))
		_gloss_disc(self, c, r, col)
		Strokes.arc(self, c, r - 5.0, -PI / 2.0, -PI / 2.0 + TAU * left, 40, Color.WHITE, 6.0)
	elif world.outbreak_ready():
		var pulse := 0.5 + 0.5 * sin(t * 7.0)
		_dot(self, c, r + 8.0 + 6.0 * pulse, Color(col, 0.18 + 0.15 * pulse))
		_gloss_disc(self, c, r, col)
	else:
		_gloss_disc(self, c, r, Color(0.24, 0.2, 0.38, 0.6))
		if world.outbreak > 0.0:
			Strokes.arc(self, c, r - 5.0, -PI / 2.0, -PI / 2.0 + TAU * world.outbreak, 40, Color(col, 0.95), 6.0)
	var ready := world.outbreak_ready() or world.outbreak_t > 0.0
	if icon_atlas != null and icon_atlas.has_icon("outbreak", false):
		icon_atlas.draw_icon(self, "outbreak", c, r * 1.1)
	else:
		IconArt.draw(self, "outbreak", c, r * 1.1, Color.WHITE if ready else Color(1, 1, 1, 0.4))


## Left-edge column of owned upgrades: icon plus level number (weapons
## first, evolved ones starred).
func _draw_owned(ci: CanvasItem) -> void:
	# Weapon strip (second row, left): each weapon as a big icon with its level
	# in a badge (the evolved icon carries its own star), then a "+N" chip for
	# passives. Tapping it opens the paused build overlay (Main / BuildScreen).
	var r := build_rect()
	if specimen:
		SpecimenArt.plate(ci, r, 34, Color(SpecimenArt.INK, 0.4))  # barely there
	else:
		_rrect(ci, r, 20.0, Color(0.06, 0.03, 0.13, 0.86 if lean else 0.62))
	var px := STRIP_PX
	var x := r.position.x + STRIP_PAD + px / 2.0
	var cy := r.position.y + r.size.y / 2.0
	var passives := 0
	for u in world.upgrade_list:
		if not world.owned.has(u.id):
			continue
		if u.type != "weapon":
			passives += 1
			continue
		var evo: bool = world.evolved.has(u.id)
		var c := Vector2(x, cy)
		if icon_atlas != null and icon_atlas.has_icon(u.id, evo):
			icon_atlas.draw_icon(ci, u.id, c, px, evo)
		else:
			IconArt.draw(ci, u.id, c, px, IconArt.color_for(u), evo)
		if not evo:
			var lv := int(world.owned[u.id])
			var full := lv >= Upgrades.max_level(u)
			var b := c + Vector2(px * 0.34, px * 0.32)
			_dot(ci, b, 14.0, UiKit.OUTLINE)
			_dot(ci, b, 11.5, pal.ui_accent if full else Color("#3a2866"))
			_text(ci, b + Vector2(-14, 6.5), str(lv), 28.0, 18, Color("#2a1600") if full else Color.WHITE, 0, HORIZONTAL_ALIGNMENT_CENTER)
		x += px + STRIP_GAP
	if passives > 0:
		var c := Vector2(x, cy)
		_dot(ci, c, px / 2.0, UiKit.OUTLINE)
		_dot(ci, c, px / 2.0 - 3.0, Color("#2b1c50"))
		Strokes.arc(ci, c, px / 2.0 - 4.5, 0, TAU, 28, Color(pal.ui_accent, 0.85), 2.5)
		_text(ci, c + Vector2(-px / 2.0, 8.0), "+%d" % passives, px, 22, Color.WHITE, 4, HORIZONTAL_ALIGNMENT_CENTER)


const STRIP_PX := 56.0
const STRIP_GAP := 10.0
const STRIP_PAD := 9.0
const BUILD_RECT := Rect2(12, 116, 284, 70)  # second row, left (tap: build overlay)


## The weapon strip's rect, as wide as its chips (weapons + the passives chip).
func build_rect() -> Rect2:
	if world == null:
		return BUILD_RECT
	var n := 0
	var passives := false
	for id in world.owned:
		if world.upgrade_defs[id].type == "weapon":
			n += 1
		else:
			passives = true
	n += 1 if passives else 0
	return Rect2(BUILD_RECT.position, Vector2(maxf(STRIP_PAD * 2.0 + n * (STRIP_PX + STRIP_GAP) - STRIP_GAP, 70.0), BUILD_RECT.size.y))


func in_build_button(p: Vector2) -> bool:
	return world != null and build_rect().grow(10).has_point(p)


## Nucleus mode: wave counter / countdown, nucleus health, biomass, the pad
## you're standing on, and the respawn countdown.
func _draw_defense_bars(ci: CanvasItem, w: float) -> void:
	var wd := world
	var txt := ""
	if wd.wave_state == "breather":
		txt = "WAVE %d IN %d" % [wd.wave + 1, ceili(wd.wave_t)]
	elif wd.free_mode:
		txt = "FREE MODE  WAVE %d" % wd.wave
	else:
		txt = "FINAL WAVE" if wd.wave >= wd.wave_count else "WAVE %d / %d" % [wd.wave, wd.wave_count]
	_text(ci, Vector2(w - 330.0, 142), txt, 314.0, 24, pal.core, 6, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(ci, Vector2(w - 330.0, 168), "BIOMASS %d" % floori(wd.biomass), 314.0, 20, pal.pad, 5, HORIZONTAL_ALIGNMENT_RIGHT)
	var f := wd.core_hp / maxf(wd.core_max, 1.0)
	var r := Rect2(60, 204, w - 120, 18)
	var low := f < 0.3 and fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.25
	_text(ci, Vector2(0, 197), "NUCLEUS", w, 18, Color.WHITE, 5, HORIZONTAL_ALIGNMENT_CENTER)
	_bar(ci, r, f, pal.player_hurt if low else pal.core)


## Nucleus mode parts that animate every frame.
func _draw_defense_live(w: float) -> void:
	var wd := world
	# Big 3-2-1 before each wave, and a warning before the boss.
	if wd.wave_state == "breather" and wd.state == "playing":
		if wd.next_wave_is_boss():
			var a := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 150.0)
			draw_string_outline(font, Vector2(0, 202), "BOSS INCOMING", HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(34), 8, Color(0, 0, 0, 0.6 * a))
			draw_string(font, Vector2(0, 202), "BOSS INCOMING", HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(34), Color(pal.player_hurt, a))
		if wd.wave_t <= 3.0 and wd.wave_t > 0.0:
			var frac := wd.wave_t - floorf(wd.wave_t)
			var fs := 96.0 * (1.0 + 0.35 * frac)
			var num := str(ceili(wd.wave_t))
			_stext(num, Vector2(w / 2.0, size.y * 0.3 + fs * 0.35), 1, fs, 12.0, Color(pal.core, 1.0 - frac * 0.5), 0.55)
	if tower_bar_visible():
		_draw_tower_bar()
	var pad := wd.pad_under_player()
	if pad >= 0 and wd.pad_tower[pad] >= 0:
		var cost := wd.pad_next_cost(pad)
		var hint := "Fully upgraded" if cost < 0 else "Hold to upgrade" if wd.biomass >= cost else "Need %d biomass" % cost
		draw_string_outline(font, Vector2(0, size.y * 0.5 + 100.0), hint, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(30), 6, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(0, size.y * 0.5 + 100.0), hint, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(30), pal.pad if cost >= 0 and wd.biomass >= cost else Color(pal.text, 0.75))
	if wd.p_down > 0.0:
		draw_string_outline(font, Vector2(0, size.y * 0.42), "REFORMING  %d" % ceili(wd.p_down), HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(46), 8, Color(0, 0, 0, 0.6))
		draw_string(font, Vector2(0, size.y * 0.42), "REFORMING  %d" % ceili(wd.p_down), HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(46), pal.player)


# ---------------------------------------------------- Nucleus tower bar

const BAR_W := 122.0
const BAR_H := 118.0
const BAR_GAP := 8.0


## Shown while standing on an empty pad: tap a tower to build it (no pause).
func tower_bar_visible() -> bool:
	return world != null and world.def_on and world.state == "playing" and world.empty_pad_under_player() >= 0


func _tower_rect(i: int) -> Rect2:
	# Left side: the right column holds UPGRADE / Outbreak / DASH.
	return Rect2(20.0 + i * (BAR_W + BAR_GAP), size.y - 540.0, BAR_W, BAR_H)


## Index of the tower button under a screen point, or -1.
func tower_button_at(p: Vector2) -> int:
	if not tower_bar_visible():
		return -1
	for i in world.tower_defs.size():
		if _tower_rect(i).grow(6).has_point(p):
			return i
	return -1


func _draw_tower_bar() -> void:
	var first := _tower_rect(0)
	var bar_w := _tower_rect(world.tower_defs.size() - 1).end.x - first.position.x
	draw_string_outline(font, Vector2(first.position.x, first.position.y - 14), "TAP A TOWER TO BUILD", HORIZONTAL_ALIGNMENT_CENTER, bar_w, UiKit.fs(24), 6, Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(first.position.x, first.position.y - 14), "TAP A TOWER TO BUILD", HORIZONTAL_ALIGNMENT_CENTER, bar_w, UiKit.fs(24), pal.pad)
	for i in world.tower_defs.size():
		var d: Dictionary = world.tower_defs[i]
		var r := _tower_rect(i)
		var cost := world.tower_cost(i)
		var ok := world.biomass >= float(cost)
		var tc := GameData.color(d.get("color", "#ffffff"))
		var a := 1.0 if ok else 0.4
		draw_rect(r, Color(0.16, 0.11, 0.29, 0.9))
		draw_rect(r, Color(tc, 0.85 * a), false, 3.0)
		IconArt.draw(self, d.weapon, r.position + Vector2(r.size.x / 2.0, 40), 52, Color(tc, a))
		draw_string(font, r.position + Vector2(0, 86), str(d.name), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiKit.fs(15), Color(1, 1, 1, a))
		draw_string(font, r.position + Vector2(0, 109), str(cost), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiKit.fs(22), Color(pal.pad, a) if ok else Color("#ff9a9a"))


## Perf readout (debug.show_perf): FPS with the worst 1 s minimum, the
## screen's refresh rate, and CPU ms per part. Rebuilt 4x a second so the
## readout itself costs almost nothing.
func _update_perf(delta: float) -> void:
	_perf_worst = maxf(_perf_worst, delta)
	_perf_t += delta
	if _perf_t < 0.25:
		return
	_perf_t = 0.0
	_perf_min_fps = 1.0 / maxf(_perf_worst, 0.001)
	_perf_worst = 0.0
	var hz := DisplayServer.screen_get_refresh_rate()
	_perf_text = "%d fps (min %d)  %s  Q%d" % [
		Engine.get_frames_per_second(), roundi(_perf_min_fps), ("%dHz" % roundi(hz)) if hz > 0.0 else "?Hz", quality_tier]
	_perf_text2 = "sim %.1f view %.1f hud %.1f ms | dc %d | %d germs fx %d" % [
		sim_ms, view_ms, cpu_ms, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		world.enemy_count(), fx_count]


## Cosmetic kill streak ("x25"), shown from juice.streak_show kills.
## Kill streak (World.streak): a big "x123" under the pause button that
## punches on every kill, grows and changes colour with the tier
## (balance.streak.tiers), shakes harder the higher it goes, shows the tier
## name and a bar draining until the streak breaks, bursts with a ring on
## milestones, and floats away when the streak ends.
var _shown_streak := 0
var _streak_pop := 0.0
var _streak_burst := 0.0  # milestone ring, 1 -> 0
var _streak_end_n := 0  # last streak, fading out after it broke
var _streak_end_t := 9.0


func streak_burst() -> void:
	_streak_burst = 1.0


func _update_streak(delta: float) -> void:
	_streak_pop = maxf(0.0, _streak_pop - delta * 7.0)
	_streak_burst = maxf(0.0, _streak_burst - delta * 2.2)
	_streak_end_t += delta
	if world == null:
		return
	var n := world.streak
	if n > _shown_streak:
		_streak_pop = 1.0
	elif n < _shown_streak and _shown_streak >= streak_show:
		_streak_end_n = _shown_streak
		_streak_end_t = 0.0
	_shown_streak = n


func _streak_style(n: int) -> Array:
	var tiers: Array = world.bal.streak.tiers
	var t := world.streak_tier(n)
	if t < 0:
		return [Color.WHITE, "", 0]
	var col := GameData.color(tiers[t].color)
	if t == tiers.size() - 1:  # top tier shimmers through the colours
		col = Color.from_hsv(fmod(Time.get_ticks_msec() / 1400.0, 1.0), 0.55, 1.0)
	return [col, str(tiers[t].name), t]


func _draw_streak(w: float) -> void:
	if lean and _big_toast():
		return  # a boss name card is up: the combo counter waits (critic round 4: they collided on phones)
	var right := w - 24.0
	var base_y := 380.0  # right edge, below the toasts and the boss bar
	# The last streak floats up and fades after it breaks.
	if _streak_end_t < 0.6 and world.streak < streak_show:
		var k := _streak_end_t / 0.6
		var st0 := _streak_style(_streak_end_n)
		_streak_number(_streak_end_n, Vector2(right, base_y - 50.0 * k), _streak_font(_streak_end_n) * (0.6 if lean else 1.0), Color(st0[0], 1.0 - k))
	var n := world.streak
	if n < streak_show:
		return
	var st := _streak_style(n)
	var col: Color = st[0]
	var tier: int = st[2]
	var fs := _streak_font(n) * (1.0 + 0.32 * _streak_pop * _streak_pop) * (0.6 if lean else 1.0)  # campaign: quieter than the fight (critic round 3)
	var jit := Vector2.ZERO
	if _streak_pop > 0.0:
		jit = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (1.0 + tier * 1.3) * _streak_pop
	var pos := Vector2(right, base_y) + jit
	if _streak_burst > 0.0 and not lean:
		var tw := _stext_w("x%d" % n, fs)
		var c := pos + Vector2(-tw / 2.0, -fs * 0.35)
		var rk := 1.0 - _streak_burst
		Strokes.arc(self, c, tw * 0.6 + 120.0 * rk, 0, TAU, 40, Color(col, 0.9 * _streak_burst), 6.0 * _streak_burst + 1.0)
		_dot(self, c, tw * 0.5 + 30.0 * rk, Color(col, 0.18 * _streak_burst))
	_streak_number(n, pos, fs, col)
	var name: String = st[1]
	if name != "":
		# The tier name swells on a milestone (that's the milestone call-out).
		_stext(name, pos + Vector2(0, 30.0 + 18.0 * _streak_burst), 2, 20.0 + 22.0 * _streak_burst, 6.0, col)
	# The streak's power (balance.skill.streak_buffs) under the bar.
	if world.streak_buff >= 0:
		var bt := "+%d%% DMG  +%d%% SPD" % [roundi(world.skill_buff("damage") * 100.0), roundi(world.skill_buff("speed") * 100.0)]
		_rtext(bt, pos + Vector2(0, 78.0 + 18.0 * _streak_burst), 22, 6, Color(col, 0.95))
	# Time left before the streak breaks.
	var left := clampf(1.0 - world.streak_t / float(world.bal.streak.window_s), 0.0, 1.0)
	var bw := 150.0
	var br := Rect2(right - bw, base_y + 44.0 + 18.0 * _streak_burst, bw, 6)
	draw_rect(br, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(br.position + Vector2(bw * (1.0 - left), 0), Vector2(bw * left, 6)), Color(col, 0.9))


func _streak_number(n: int, at: Vector2, fs: float, col: Color) -> void:
	if _combo.baked:
		_combo.draw_right(self, "x%d" % n, at, fs, col)
	else:  # (the first two frames after launch)
		_stext("x%d" % n, at, 2, fs, 10.0, col)


## Symptoms: while one is announced, a big banner (name + what it does +
## a countdown) mid-screen; while it runs, a compact card under the top
## panel with the name, what it does and the time left. Each event has its
## own colour (SYM_COLORS), matching its look in the dish.
const SYM_COLORS := {"fever": Color("#ff7a3d"), "antibiotics": Color("#9be7ff"), "burst": Color("#ff5a7a"), "bloom": Color("#7cff9b")}


func _draw_symptom(w: float) -> void:
	if world.sym_state == 0 or world.sym_id == "":
		return
	var ev: Dictionary = {}
	for e in world.bal.symptoms.events:
		if str(e.id) == world.sym_id:
			ev = e
	var col: Color = SYM_COLORS.get(world.sym_id, Color("#ff9e5a"))
	var name := str(ev.get("name", ""))
	var desc := str(ev.get("desc", ""))
	var t := Time.get_ticks_msec() / 1000.0
	if world.sym_state == 1:
		# The warning: big and centred, with the seconds until it starts.
		var cy := size.y * 0.3
		_rrect(self, Rect2(40.0, cy - 78.0, w - 80.0, 150.0), 26.0, Color(0.05, 0.02, 0.1, 0.78))
		_rrect(self, Rect2(40.0, cy - 78.0, w - 80.0, 6.0), 3.0, col)
		_stext("%s IN %d" % [name, ceili(world.sym_t)], Vector2(w / 2.0, cy - 6.0), 1, 52.0 * (1.0 + 0.04 * sin(t * 9.0)), 10.0, col)
		_stext(desc, Vector2(w / 2.0, cy + 46.0), 1, 28.0, 6.0, Color.WHITE)
	else:
		# Running: a compact card under the panel.
		var oy := 70.0 if world.boss_index >= 0 else 0.0  # under the boss bar while she lives (it sat on her name)
		var r := Rect2(w / 2.0 - 220.0, 190.0 + oy, 440.0, 74.0)
		_rrect(self, r, 18.0, Color(0.05, 0.02, 0.1, 0.7))
		_rrect(self, Rect2(r.position, Vector2(r.size.x * clampf(world.sym_t / maxf(float(ev.get("s", 1.0)), 0.01), 0.0, 1.0), 5.0)), 2.5, col)
		_stext("%s  %ds" % [name, ceili(world.sym_t)], Vector2(w / 2.0, 228.0 + oy), 1, 30.0, 7.0, col)
		_stext(desc, Vector2(w / 2.0, 255.0 + oy), 1, 20.0, 4.0, Color(1, 1, 1, 0.85))


## Right-aligned outlined text ending at pos.x (draw_string's RIGHT alignment
## needs a width, so measure instead).
func _rtext(txt: String, pos: Vector2, fs: int, outline: int, col: Color) -> void:
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(fs)).x
	var p := Vector2(pos.x - tw, pos.y)
	draw_string_outline(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(fs), outline, Color(0, 0, 0, 0.7 * col.a))
	draw_string(font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fs(fs), col)


## Bigger as the streak grows (roughly logarithmic), capped.
func _streak_font(n: int) -> float:
	return clampf(40.0 + 14.0 * log(maxf(float(n), 1.0) / 10.0) / log(2.0), 40.0, 88.0)  # (was up to 104: it out-shouted the fight)


## Font sizes text is actually rendered at. Every new size (and outline
## width) renders all its glyphs again on the CPU and uploads them: on a
## phone that was a stutter each time the streak counter or a toast popped
## to a size it hadn't used yet. Animated text renders at the next size up
## from this list and is scaled down to the exact size (downscaling keeps it
## sharp), so only these few sizes are ever rasterised.
const TEXT_BASES := [20, 28, 36, 44, 56, 72, 92, 116, 140]


func _text_base(fs: float) -> int:
	for b in TEXT_BASES:
		if b >= fs - 0.5:
			return b
	return TEXT_BASES[-1]


## Outlined text at any (animated) size: anchor is the left (align 0),
## centre (1) or right (2) end of the baseline; the outline keeps roughly
## its on-screen width (quantised to even pixels at the base size).
func _stext_w(txt: String, fs: float) -> float:
	fs = maxf(fs, UiKit.min_fs)
	var base := _text_base(fs)
	return font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x * fs / base


## Campaign: the toast block sits on the half of the screen away from your
## cell (critic round 4: the boss name card covered the player when the camera
## leaned toward her). Returns the first baseline.
## The campaign's message card: a rounded plate with a coloured edge, the
## title and its line; it thins when it would cover your cell or the boss.
func _draw_toast_card(w: float, ty: float, tsc: float) -> void:
	if toasts.is_empty():
		return
	var head: Dictionary = toasts[0]
	var k: float = float(head.t) / float(head.life)
	var a := clampf((1.0 - k) * 3.0, 0.0, 1.0) * clampf(0.35 + float(head.t) * 8.0, 0.0, 1.0)
	var sizes := []
	var wide_px := 0.0
	var hgt := 0.0
	for t in toasts:
		var px: float = float(t.px) * (tsc if float(t.px) > 30.0 else 1.0)
		px = maxf(px, UiKit.min_fs)
		var tw := _stext_w(t.text, px)
		if tw > w - 80.0:
			px *= (w - 80.0) / tw
			tw = w - 80.0
		sizes.append(px)
		wide_px = maxf(wide_px, tw)
		hgt += px * 1.3
	var card := Rect2(w / 2.0 - wide_px / 2.0 - 30.0, ty - float(sizes[0]) * 0.95 - 8.0, wide_px + 60.0, hgt + 18.0)
	var medal: Dictionary = head.get("medal", {})
	var medal_w := 0.0
	if not medal.is_empty():  # a trophy card: the medal sits left of its two lines
		medal_w = card.size.y + 4.0
		card = Rect2(card.position.x - medal_w / 2.0, card.position.y, card.size.x + medal_w, card.size.y)
	var see := 1.0
	if world != null:
		var me := (world.p_pos - cam_pos) * cam_zoom + size / 2.0
		if card.grow(world.p_radius * cam_zoom).has_point(me):
			see = 0.45
		if world.boss_index >= 0 and world.boss_index < world.e_pos.size():
			var bs := (world.e_pos[world.boss_index] - cam_pos) * cam_zoom + size / 2.0
			if card.grow(world.e_rad[world.boss_index] * cam_zoom * 0.6).has_point(bs):
				see = minf(see, 0.6)
	var sb := UiKit._box(Color(0.07, 0.04, 0.13, 0.86 * a * see), 22, 0)
	sb.set_border_width_all(3)
	sb.border_color = Color(head.color, 0.85 * a * see)
	draw_style_box(sb, card)
	var cx := w / 2.0 + medal_w / 2.0
	if not medal.is_empty():
		var mr := card.size.y * 0.36
		MedalArt.draw(self, Vector2(card.position.x + medal_w / 2.0 + 10.0, card.position.y + card.size.y * 0.42), mr, str(medal.emblem), medal.color, str(medal.metal))
	var y := ty
	for i in toasts.size():
		var t: Dictionary = toasts[i]
		var px: float = sizes[i]
		var pop := 1.0 + 0.18 * maxf(0.0, 1.0 - float(t.t) * 6.0)
		var shown := minf(px * pop, px * (w - 80.0) / maxf(_stext_w(t.text, px), 1.0))
		_stext(t.text, Vector2(cx, y), 1, shown, 7.0 * px / 40.0, Color(t.color, a), 0.6)
		if i + 1 < toasts.size():
			y += px * 0.45 + float(sizes[i + 1])


func _toast_lane(w: float, tsc: float) -> float:
	var hgt := 0.0
	for t in toasts:
		hgt += float(t.get("px", 40.0)) * (tsc if float(t.get("px", 40.0)) > 30.0 else 1.0) * 1.45
	var first := float(toasts[0].get("px", 40.0)) * (tsc if float(toasts[0].get("px", 40.0)) > 30.0 else 1.0)
	var top := (128.0 if w > size.y else 290.0) + first * 0.9
	var low := size.y - (150.0 if w > size.y else 330.0) - hgt + first
	if _lane_low < 0:  # chosen once per card, so it never jumps lanes mid-card (critic round 6)
		# The farther lane from you and from her. Where you both will be on
		# screen: the camera settles leaning toward her (WorldView).
		var me := size.y * 0.5
		var her := me
		if world != null:
			var at := Vector2.INF
			if world.boss_index >= 0 and world.boss_index < world.e_pos.size():
				at = world.e_pos[world.boss_index]
			elif world.boss_arrive_t > 0.0:
				at = world.boss_arrive_at
			if at == Vector2.INF:
				me = ((world.p_pos - cam_pos) * cam_zoom + size / 2.0).y
				her = me
			else:
				var lean := (0.45 * (at - world.p_pos)).limit_length(240.0)
				me = size.y * 0.5 - lean.y * cam_zoom
				her = me + (at.y - world.p_pos.y) * cam_zoom
		var clear := func(c: float) -> float: return minf(absf(c - me), absf(c - her))
		var half := hgt * 0.5 - first * 0.5
		_lane_low = 1 if float(clear.call(low + half)) > float(clear.call(top + half)) else 0
	return low if _lane_low == 1 else top


var _lane_low := -1  # campaign toast lane for the current card: 1 low, 0 high, -1 not chosen


func _big_toast(older_than: float = -1.0) -> bool:
	for t in toasts:
		if float(t.get("px", 40.0)) >= 50.0 and float(t.t) > older_than:
			return true
	return false


func _stext(txt: String, anchor: Vector2, align: int, fs: float, outline_px: float, col: Color, outline_a: float = 0.7) -> void:
	fs = maxf(fs, UiKit.min_fs)  # legibility floor (800x450 frames)
	var base := _text_base(fs)
	var s := fs / base
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x
	var x := 0.0 if align == 0 else (-tw / 2.0 if align == 1 else -tw)
	var o := maxi(2, int(round(outline_px / s / 2.0)) * 2)
	draw_set_transform(anchor, 0.0, Vector2(s, s))
	draw_string_outline(font, Vector2(x, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, base, o, Color(0, 0, 0, outline_a * col.a))
	draw_string(font, Vector2(x, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, base, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## First-run hint banner (Main queues them, one at a time).
func show_hint(text: String) -> void:
	_hint_text = text
	_hint_t = 0.0


func clear_hint() -> void:
	_hint_t = HINT_S


func hint_showing() -> bool:
	return _hint_text != "" and _hint_t < HINT_S


func _draw_hint(w: float) -> void:
	if not hint_showing():
		return
	var a := clampf(minf(_hint_t / 0.25, (HINT_S - _hint_t) / 0.4), 0.0, 1.0)
	var width := minf(w - 220.0, 540.0)  # the right column holds the buttons
	if lean and size.y > size.x and world != null and world.ability != "":
		width = minf(width, ability_center().x - POWER_R - 16.0 - 24.0)  # beside the ability button, not under it
	var fs := 26
	var sz := font.get_multiline_string_size(_hint_text, HORIZONTAL_ALIGNMENT_CENTER, width - 40.0, fs)
	# Above the DASH/UPGRADE buttons; higher when the Nucleus tower bar is up.
	var bottom := size.y - (660.0 if tower_bar_visible() else (520.0 if orders_on() else 360.0))  # above the Swarm order fan
	if lean:
		bottom = size.y - (150.0 if size.y > size.x else 28.0)  # campaign: low in the corner, out of the fight (critic round 3)
	var rect := Rect2(24.0, bottom - sz.y - 28.0 + 12.0 * (1.0 - a), width, sz.y + 28.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.14, 0.88 * a)
	sb.set_corner_radius_all(18)
	sb.set_border_width_all(2)
	sb.border_color = Color(pal.ui_accent, 0.7 * a)
	draw_style_box(sb, rect)
	draw_multiline_string(font, rect.position + Vector2(20, 14 + fs * 0.85), _hint_text, HORIZONTAL_ALIGNMENT_CENTER, width - 40.0, fs, -1, Color(1, 1, 1, a))


# ------------------------------------------------- new-player start (coach)

const TITLE_S := 3.6
var title_text := ""
var title_sub := ""


## The tutorial prompt: a big line of text that pops in, plus a pointer at
## what to touch (a pulsing ring and a bouncing arrow on a button, a ghost
## finger for moving, a circling dot for Infection's loop, a ring on a pad).
func _draw_coach(w: float) -> void:
	if _coach_old_t > 0.0:  # the previous line drifts up and fades out
		var f := _coach_old_t / COACH_FADE_S
		_coach_line(w, _coach_old, f, 1.0, -26.0 * (1.0 - f))
	if coach.is_empty() or not evo_seq.is_empty():
		return
	var txt := _coach_shown
	var k := _coach_t
	if txt != "":
		var pop := 1.0 + 0.35 * exp(-k * 9.0) * cos(k * 22.0)
		_coach_line(w, txt, clampf(k / 0.12, 0.0, 1.0), pop, 0.0)
	var col: Color = pal.ui_accent
	match str(coach.get("target", "none")):
		"upgrade":
			if world.pending_levelups > 0:  # only while there is something to spend
				_point_at(upgrade_center(), 66.0, col)
		"dash":
			_point_at(dash_center(), dash_radius, col)
		"outbreak":
			_point_at(outbreak_center(), 58.0, col)
		"orders":
			_point_at(order_center(), 54.0, col)
		"move" when show_keys:
			# Desktop (CrazyGames landscape): W A S D keycaps, one lit at a time.
			var base := Vector2(w * 0.5, size.y * 0.74)
			var ks := 58.0
			var lit := int(k * 2.5) % 4
			var keys := [["W", Vector2(0, -1)], ["A", Vector2(-1, 0)], ["S", Vector2(0, 0)], ["D", Vector2(1, 0)]]
			for n in keys.size():
				var c: Vector2 = base + keys[n][1] * (ks + 8.0)
				var r := Rect2(c - Vector2(ks, ks) / 2.0, Vector2(ks, ks))
				var on := n == lit
				draw_rect(r, Color(1, 1, 1, 0.28 if on else 0.1))
				draw_rect(r, Color(1, 1, 1, 0.75 if on else 0.35), false, 3.0)
				_text(self, Vector2(r.position.x, c.y + 10.0), keys[n][0], ks, 28, Color(1, 1, 1, 0.95 if on else 0.6), 4, HORIZONTAL_ALIGNMENT_CENTER)
		"move":
			# Ghost finger dragging left and right, low on the screen.
			var base := Vector2(w * 0.5, size.y * 0.72)
			var off := Vector2(sin(k * 2.6) * 120.0, 0.0)
			Strokes.arc(self, base, 90.0, 0, TAU, 40, Color(1, 1, 1, 0.18), 3.0)
			_dot(self, base + off, 34.0, Color(1, 1, 1, 0.35))
			_dot(self, base + off, 22.0, Color(1, 1, 1, 0.6))
		"loop":
			# A dot circling out of the cell and back: draw a loop.
			var c := size / 2.0
			var r := 150.0
			Strokes.arc(self, c, r, 0, TAU, 48, Color(col, 0.3), 4.0)
			var a2 := fmod(k * 1.8, TAU)
			_dot(self, c + Vector2.from_angle(a2) * r, 16.0, Color(col, 0.9))
		"elite":
			# The tutorial elite: a ring on it, or an arrow at the screen edge.
			for i in world.e_pos.size():
				if world.is_elite(i) and world.e_team[i] == 0:
					_point_world(world.e_pos[i], world.enemy_radius(i) * 1.6, pal.ui_accent)
					break
		"lancer":
			# The tutorial's Lancer: a ring on it (it can't die before your dash).
			var g := world.tut.guard_index(world) if world.tut != null else -1
			if g >= 0:
				_point_world(world.e_pos[g], world.enemy_radius(g) * 1.8, Color("#ff5d73"))
		"pad":
			var best := -1
			var bd := INF
			for i in world.pad_pos.size():
				if world.pad_tower[i] < 0 and world.pad_pos[i].distance_to(world.p_pos) < bd:
					bd = world.pad_pos[i].distance_to(world.p_pos)
					best = i
			if best >= 0:
				_point_world(world.pad_pos[best], 70.0, Color("#7cff9b"))


## One coach line: shrinks to fit one line (down to 30 px), else wraps onto
## two; below the streak counter, above the cell. The pop is a scale around
## the line's centre, never a new font size (each size renders its glyphs
## again: a hitch on the phone at every prompt).
func _coach_line(w: float, txt: String, a: float, pop: float, dy: float) -> void:
	var room := w - 60.0
	var base := 46
	while base > 30 and font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x > room:
		base -= 2
	var y := (500.0 if size.x <= size.y else size.y * 0.36) + dy  # landscape (CrazyGames): keep it above the cell
	if lean and size.x > size.y:
		y = size.y - 110.0 + dy  # campaign desktop: low, under the WASD keys, off the cell (critic round 4: it lay across the player)
	elif title_t >= 0.0 and title_text != "" and size.x > size.y:
		y += 70.0  # under a stage's title card
	if lean:  # a dark plate (readable over any floor)
		var tw := minf(font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x, room) + 48.0
		draw_rect(Rect2(w / 2.0 - tw / 2.0, y - base * 1.0, tw, base * 1.4), Color(0.02, 0.03, 0.08, 0.55 * a))
	var pivot := Vector2(w / 2.0, y - base * 0.35)
	draw_set_transform(pivot * (1.0 - pop), 0.0, Vector2(pop, pop))
	if font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x > room:
		draw_multiline_string_outline(font, Vector2(30, y - base * 0.6), txt, HORIZONTAL_ALIGNMENT_CENTER, room, base, -1, 12, Color(UiKit.OUTLINE, 0.9 * a))
		draw_multiline_string(font, Vector2(30, y - base * 0.6), txt, HORIZONTAL_ALIGNMENT_CENTER, room, base, -1, Color(1, 1, 1, a))
	else:
		draw_string_outline(font, Vector2(30, y), txt, HORIZONTAL_ALIGNMENT_CENTER, room, UiKit.fs(base), 12, Color(UiKit.OUTLINE, 0.9 * a))
		draw_string(font, Vector2(30, y), txt, HORIZONTAL_ALIGNMENT_CENTER, room, UiKit.fs(base), Color(1, 1, 1, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Points at a spot in the dish: a ring on it when it is on screen, else an
## arrow at the screen edge in its direction.
func _point_world(at: Vector2, r: float, col: Color) -> void:
	var sp: Vector2 = (at - cam_pos) * cam_zoom + size / 2.0
	var inner := Rect2(Vector2(60, 220), size - Vector2(120, 420))
	if inner.has_point(sp):
		_point_at(sp, r * cam_zoom, col)
	else:
		var dir := (sp - size / 2.0).normalized()
		var edge := size / 2.0 + dir * minf(size.x, size.y) * 0.36
		_arrow(edge, dir, col)


func _point_at(c: Vector2, r: float, col: Color) -> void:
	var k := _coach_t
	var pulse := 0.5 + 0.5 * sin(k * 7.0)
	Strokes.arc(self, c, r + 10.0 + 8.0 * pulse, 0, TAU, 40, Color(col, 0.9), 6.0)
	Strokes.arc(self, c, r + 26.0 + 14.0 * fmod(k * 1.4, 1.0), 0, TAU, 40, Color(col, 0.5 * (1.0 - fmod(k * 1.4, 1.0))), 3.0)
	var tip := c + Vector2(0, -(r + 30.0 + 12.0 * absf(sin(k * 5.0))))
	_arrow(tip, Vector2.DOWN, col)


func _arrow(tip: Vector2, dir: Vector2, col: Color) -> void:
	var side := dir.orthogonal() * 20.0
	var back := tip - dir * 34.0
	draw_primitive(PackedVector2Array([tip, back + side, back - side]), PackedColorArray([col]), PackedVector2Array())
	draw_line(back, back - dir * 26.0, col, 10.0)


## First-launch title over the dish: the game name and the tagline, fading.
func _draw_title(w: float) -> void:
	if title_t < 0.0 or title_text == "":
		return
	var a := clampf(minf(title_t / 0.5, (TITLE_S - title_t) / 0.8), 0.0, 1.0)
	var rise := 20.0 * (1.0 - clampf(title_t / 0.6, 0.0, 1.0))
	var ts := 84
	while ts > 40 and font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x > w - 36.0:
		ts -= 4  # "RELAPSE: BLOODSTREAM" ran off a phone
	draw_string_outline(font, Vector2(0, 250 + rise), title_text, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(ts), 16, Color(UiKit.OUTLINE, a))
	draw_string(font, Vector2(0, 250 + rise), title_text, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.fs(ts), Color(pal.ui_accent, a))
	var fs := 28  # a long stage line wraps (shrunk to one line it was unreadable on a phone)
	var sw := minf(w - 40.0, 900.0)
	var at := Vector2((w - sw) / 2.0, 300 + rise)
	var box := font.get_multiline_string_size(title_sub, HORIZONTAL_ALIGNMENT_CENTER, sw, fs, 4)
	var plate := UiKit._box(Color(0.05, 0.03, 0.11, 0.72 * a), 18, 0)
	draw_style_box(plate, Rect2(w / 2.0 - box.x / 2.0 - 22.0, at.y - fs - 8.0, box.x + 44.0, box.y + 18.0))
	draw_multiline_string_outline(font, at, title_sub, HORIZONTAL_ALIGNMENT_CENTER, sw, fs, 4, 8, Color(UiKit.OUTLINE, a))
	draw_multiline_string(font, at, title_sub, HORIZONTAL_ALIGNMENT_CENTER, sw, fs, 4, Color(1, 1, 1, a))
