class_name DailiesScreen
extends VBoxContainer
## The campaign's daily missions (redesigned 2026-12-23): three big cards
## (easy / medium / hard), the Daily Chest they fill, and the weekly stamp
## track. Rules live in Missions; Main pays and redraws.

var cfg := {}
var st := {}
var data_cos := {}  # data/cosmetics.json
var pal := {}
var on_back: Callable
var on_claim: Callable  # (id) - "all" = the chest
var on_reroll: Callable  # (id)
var show_genes := true  # off until the Lab exists: an unexplained currency reads as noise
var wallet: Control  # the gold pill claims fly into (Main builds it)
var claim_from := Vector2.ZERO  # where the last CLAIM / OPEN was pressed (screen)

const CHEST_TEX := "res://assets/processed/overhaul/chest.png"

const CARD_BG := Color("#231a45")
const DONE_BG := Color("#1c3b2c")
const DONE := Color("#7cff9b")
const GENE := Color("#7cffc4")
const STYLE_PINK := Color("#ff9ef0")


func build(p_cfg: Dictionary, p_st: Dictionary, cosmetics: Dictionary, p_pal: Dictionary) -> void:
	cfg = p_cfg
	st = p_st
	data_cos = cosmetics
	pal = p_pal
	add_theme_constant_override("separation", 16)
	custom_minimum_size.x = 1400 if UiKit.wide else 660
	var now := Time.get_datetime_dict_from_system()
	var left_s := 86400 - (int(now.hour) * 3600 + int(now.minute) * 60 + int(now.second))
	var right: Array = []
	if Missions.unclaimed(st).size() >= 2:  # one press for the lot
		var all := UiKit.button("CLAIM ALL", func() -> void: pass, 60, "positive")
		all.custom_minimum_size.x = 210 if UiKit.wide else 140
		if not UiKit.wide:
			all.add_theme_font_size_override("font_size", UiKit.fs(20))
		all.set_meta("nav_id", "claim_all")
		all.pressed.connect(func() -> void: _claim(all, ""))
		right.append(all)
	if UiKit.wide:
		right.append(UiKit.pill("NEW IN %dh %02dm" % [left_s / 3600, (left_s % 3600) / 60], Color("#5ce1e6"), 22))
	if wallet != null:
		right.append(wallet)
	# (a phone's header with CLAIM ALL and a big wallet must not widen the page)
	add_child(UiKit.header("DAILY MISSIONS", pal.ui_accent, on_back, right, 46 if UiKit.wide else (32 if right.size() < 2 else 27)))
	var cards: BoxContainer = HBoxContainer.new() if UiKit.wide else VBoxContainer.new()
	cards.add_theme_constant_override("separation", 18 if UiKit.wide else 14)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(cards)
	for id in st.ids:
		var c := _card(str(id)) if UiKit.wide else _card_narrow(str(id))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(c)
	var swaps := int(st.get("rerolls", 0))
	if swaps > 0 and Array(st.ids).any(func(i: Variant) -> bool: return Missions.can_reroll(cfg, st, str(i))):  # said once, not on every card
		add_child(UiKit.label("%d free swap%s today" % [swaps, "" if swaps == 1 else "s"], 18, Color(pal.text, 0.6)))
	add_child(_chest_panel())


## The progress line: "320 / 1,500", times as m:ss, "best" for one-run goals.
static func progress_text(state: Dictionary, m: Dictionary) -> String:
	var have := Missions.progress(state, m)
	var n := int(m.n)
	if str(m.stat) == "time":
		return "%s / %s" % [UiKit.fmt_time(have), UiKit.fmt_time(n)]
	var t := "%s / %s" % [Cosmetics._thousands(have), Cosmetics._thousands(n)]
	if str(m.get("agg", "sum")) == "best" and n > 1:
		t = "best " + t
	return t


## A phone's card: the badge beside the goal, bar, and one line with the reward
## and the button, so three cards and the chest fit without shrinking the page.
func _card_narrow(id: String) -> Control:
	var m := Missions.find(cfg, id)
	var g := Missions.group_of(cfg, id)
	var accent := GameData.color(str(g.get("color", "#5ce1e6")))
	var done := Missions.is_done(st, id)
	var claimed := Missions.is_claimed(st, id)
	var card := _card_panel(accent, done, claimed, 16)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	card.add_child(h)
	h.add_child(_mission_icon(m, accent, 88.0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(UiKit.chip(str(g.get("name", "DAILY")), accent, Color("#140a24"), 18))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	if claimed:
		top.add_child(_claimed_stamp(22))
	v.add_child(top)
	var title := UiKit.display(UiKit.label(Missions.title(st, cfg, id), 25, Color.WHITE), 6)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.custom_minimum_size.x = 420
	v.add_child(title)
	v.add_child(UiKit.bar(float(Missions.progress(st, m)), float(m.n), DONE if done else accent, 30.0,
		"COMPLETE!" if done and not claimed else progress_text(st, m)))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	foot.custom_minimum_size.y = 62
	var rw := _rewards(m, 26)
	rw.alignment = BoxContainer.ALIGNMENT_BEGIN
	rw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if claimed:
		rw.modulate = Color(1, 1, 1, 0.55)
	foot.add_child(rw)
	if done and not claimed:
		var cb := _claim_button(id, str(g.get("id", "")), 62)
		cb.custom_minimum_size.x = 200
		foot.add_child(cb)
	elif Missions.can_reroll(cfg, st, id):
		var sw := _swap_button(id, str(g.get("id", "")), Vector2(130, 46))
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(sw)
	v.add_child(foot)
	return card


func _card_panel(accent: Color, done: bool, claimed: bool, pad: int) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := UiKit.card(DONE_BG if done else CARD_BG, Color(DONE if done else accent, 0.9 if done and not claimed else 0.55), 28, pad)
	sb.border_width_top = 10
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	return card


func _claimed_stamp(px: int) -> Label:
	var stamp := UiKit.display(UiKit.label("CLAIMED", px, DONE), 6)
	stamp.autowrap_mode = TextServer.AUTOWRAP_OFF
	stamp.rotation = -0.14
	return stamp


func _mission_icon(m: Dictionary, accent: Color, px: float) -> MissionIcon:
	var icon_key := str(m.get("icon", "mode_classic"))
	if icon_key == "weapon":
		icon_key = str(m.get("param", "bolt"))
	var ic := MissionIcon.new()
	ic.key = icon_key
	ic.accent = accent
	ic.custom_minimum_size = Vector2(px, px)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return ic


func _rewards(m: Dictionary, px: int) -> HBoxContainer:
	var rw := HBoxContainer.new()
	rw.alignment = BoxContainer.ALIGNMENT_CENTER
	rw.add_theme_constant_override("separation", 18)
	rw.add_child(UiKit.amount("gold", "+%d" % int(m.get("reward", 0)), pal.ui_accent, px))
	if int(m.get("genes", 0)) > 0 and show_genes:
		rw.add_child(UiKit.amount("gene", "+%d" % int(m.genes), GENE, px))
	return rw


func _claim_button(id: String, group: String, height: float) -> Button:
	var cb := UiKit.button("CLAIM", func() -> void: pass, height, "positive")
	cb.pressed.connect(func() -> void: _claim(cb, id))
	cb.add_theme_font_size_override("font_size", UiKit.fs(30))
	cb.mouse_filter = Control.MOUSE_FILTER_PASS
	cb.set_meta("nav_id", "claim_%s" % group)
	KeyNav.first(cb)
	_pulse(cb)
	return cb


func _swap_button(id: String, group: String, size_px: Vector2) -> Button:
	var sw := Button.new()
	sw.text = "SWAP"
	sw.custom_minimum_size = size_px
	_quiet(sw)
	sw.set_meta("nav_id", "swap_%s" % group)
	sw.mouse_filter = Control.MOUSE_FILTER_PASS
	sw.pressed.connect(func() -> void:
		Sfx.play("click", 0.0)
		on_reroll.call(id))
	UiKit.tip(sw, "Swap this mission for another")
	return sw


## A desktop's card: stacked, three side by side.
func _card(id: String) -> Control:
	var m := Missions.find(cfg, id)
	var g := Missions.group_of(cfg, id)
	var accent := GameData.color(str(g.get("color", "#5ce1e6")))
	var done := Missions.is_done(st, id)
	var claimed := Missions.is_claimed(st, id)
	var card := _card_panel(accent, done, claimed, 20)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	# Top row: difficulty chip, then the stamp once claimed.
	var top := HBoxContainer.new()
	var chip := UiKit.chip(str(g.get("name", "DAILY")), accent, Color("#140a24"), 20)
	top.add_child(chip)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	if claimed:
		top.add_child(_claimed_stamp(26))
	v.add_child(top)
	v.add_child(_mission_icon(m, accent, 124.0))
	var title := UiKit.display(UiKit.label(Missions.title(st, cfg, id), 30, Color.WHITE), 6)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.custom_minimum_size = Vector2(300, 80)
	v.add_child(title)
	v.add_child(UiKit.bar(float(Missions.progress(st, m)), float(m.n), DONE if done else accent, 34.0,
		"COMPLETE!" if done and not claimed else progress_text(st, m)))
	# Rewards, and the claim button when it's ready.
	var rw := _rewards(m, 28)
	if done and not claimed:
		var cb := _claim_button(id, str(g.get("id", "")), 72)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(rw)
		v.add_child(cb)
	elif Missions.can_reroll(cfg, st, id):  # in CLAIM's place, so the arrow keys reach it along the row
		var slot := CenterContainer.new()
		slot.custom_minimum_size.y = 72
		slot.add_child(_swap_button(id, str(g.get("id", "")), Vector2(190, 52)))
		v.add_child(rw)
		v.add_child(slot)
	else:
		if claimed:
			rw.modulate = Color(1, 1, 1, 0.55)
		var holder := CenterContainer.new()
		holder.custom_minimum_size.y = 72
		holder.add_child(rw)
		v.add_child(holder)
	return card


func _chest_panel() -> Control:
	var ready := Missions.bonus_ready(st)
	var opened := bool(st.get("bonus", false))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.card(Color("#2b1f55") if not ready else Color("#3a2a10"),
		Color(pal.ui_accent, 0.95 if ready else 0.45), 30, 22))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var row: BoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 22 if UiKit.wide else 14)
	v.add_child(row)
	var chest := _chest_pic(140 if UiKit.wide else 92)
	chest.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(chest)
	if ready:
		_pulse(chest)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 6)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)
	var head := UiKit.display(UiKit.label("DAILY CHEST" + ("  OPENED" if opened else ""), 34, pal.ui_accent), 8)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(head)
	var done_n := 0
	for id in st.ids:
		if Missions.is_done(st, str(id)):
			done_n += 1
	var line := "Opened today. Come back tomorrow!" if opened else ("Ready to open!" if ready else "Finish all %d missions  (%d / %d)" % [st.ids.size(), done_n, st.ids.size()])
	var ll := UiKit.label(line, 22, Color(pal.text, 0.8))
	ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(ll)
	var b: Dictionary = cfg.get("all_bonus", {})
	var rw := HFlowContainer.new()
	rw.add_theme_constant_override("h_separation", 18)
	rw.add_child(UiKit.amount("gold", "+%d" % int(b.get("gold", 0)), pal.ui_accent, 26))
	if int(b.get("genes", 0)) > 0 and show_genes:
		rw.add_child(UiKit.amount("gene", "+%d" % int(b.genes), GENE, 26))
	var cos := str(st.get("cosmetics", {}).get("all", ""))
	if cos != "":
		var it := Cosmetics.find(data_cos, cos)
		var pic := StyleScreen.Swatch.new()
		pic.item = it
		pic.pal = pal
		pic.weapon = str(it.get("weapon", "bolt"))
		pic.custom_minimum_size = Vector2(180, 100) if UiKit.wide else Vector2(128, 66)
		pic.clip_contents = true
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tile := PanelContainer.new()
		tile.add_theme_stylebox_override("panel", UiKit._box(Color(0.09, 0.05, 0.17, 0.9), 16, 4))
		tile.add_child(pic)
		rw.add_child(tile)
		var nm := UiKit.display(UiKit.label("NEW STYLE: %s" % style_name(it).to_upper(), 24 if UiKit.wide else 19, STYLE_PINK), 6)
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rw.add_child(nm)
	info.add_child(rw)
	if ready:
		var open := UiKit.button("OPEN", func() -> void: pass, 96, "primary")
		open.pressed.connect(func() -> void: _claim(open, "all"))
		open.custom_minimum_size.x = 220 if UiKit.wide else 164
		open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		open.add_theme_font_size_override("font_size", UiKit.fs(36 if UiKit.wide else 30))
		KeyNav.first(open)
		_pulse(open)
		row.add_child(open)
	v.add_child(_week_track())
	return panel


## The 7-chest week: a stamp for every Daily Chest, a big prize on the 7th.
func _week_track() -> Control:
	var week: Dictionary = cfg.get("week", {})
	var n := maxi(int(week.get("stamps", 7)), 1)
	var total := Missions.chests(Save.profile)
	var filled := total % n
	if filled == 0 and total > 0 and bool(st.get("bonus", false)):
		filled = n  # today's chest completed the week
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in n:
		var last := i == n - 1
		var got := i < filled
		var d := (72.0 if last else 54.0) if UiKit.wide else (68.0 if last else 50.0)
		var cell := PanelContainer.new()
		var sb := UiKit._box(Color("#ffd166") if got else Color(0.06, 0.04, 0.12, 0.55), int(d / 2.0), 0)
		sb.set_border_width_all(3)
		sb.border_color = Color(pal.ui_accent, 0.9 if got or last else 0.22)
		cell.add_theme_stylebox_override("panel", sb)
		cell.custom_minimum_size = Vector2(d, d)
		cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var inner := CenterContainer.new()
		cell.add_child(inner)
		if got:
			inner.add_child(UpgradeIcon.make("bare_check", Color("#2a1f52"), d * 0.7))
		elif last:
			inner.add_child(_chest_pic(d * 0.8))
		else:
			var num := UiKit.display(UiKit.label(str(i + 1), 24, Color(pal.text, 0.45)), 4)
			num.autowrap_mode = TextServer.AUTOWRAP_OFF
			inner.add_child(num)
		if i > 0:  # the track between stamps
			var rail := ColorRect.new()
			rail.color = Color(pal.ui_accent, 0.7 if got else 0.18)
			rail.custom_minimum_size = Vector2(26 if UiKit.wide else 14, 5)
			rail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(rail)
		line.add_child(cell)
	v.add_child(line)
	var prize := "7th chest: +%s gold" % Cosmetics._thousands(int(week.get("gold", 0)))
	if show_genes:
		prize += "  +%d Genes" % int(week.get("genes", 0))
	v.add_child(UiKit.label(prize + "  ·  missed days don't reset it", 18, Color(pal.text, 0.6)))
	return v


func _claim(from: Control, id: String) -> void:
	claim_from = from.get_global_rect().get_center()
	on_claim.call(id)


## A style's name with what it dresses: "Abyss Antibodies".
static func style_name(it: Dictionary) -> String:
	var n := str(it.get("name", it.get("id", "")))
	var w := str(it.get("weapon", ""))
	if w != "":
		n += " " + str(StyleScreen.weapon_names.get(w, w.capitalize()))
	elif str(it.get("cat", "")) == "pop":
		n += " pops"
	elif str(it.get("cat", "")) == "trail":
		n += " trail"
	return n


## The treasure chest itself (the one dropped in the stages).
func _chest_pic(px: float) -> TextureRect:
	var at := AtlasTexture.new()
	at.atlas = load(CHEST_TEX)
	at.region = Rect2(8, 24, 240, 208)
	var t := TextureRect.new()
	t.texture = at
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## A small outlined button: there when wanted, quiet next to CLAIM.
func _quiet(b: Button) -> void:
	b.add_theme_font_override("font", UiKit.display_font())
	b.add_theme_font_size_override("font_size", UiKit.fs(17))
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	var sb := UiKit._box(Color(1, 1, 1, 0.04), 20, 8)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.25)
	var hi := sb.duplicate()
	hi.bg_color = Color(1, 1, 1, 0.12)
	hi.border_color = Color(1, 1, 1, 0.6)
	for k in ["normal", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, sb)
	b.add_theme_stylebox_override("hover", hi)
	b.add_theme_stylebox_override("pressed", hi)


## A mission's badge: a solid disc in the tier's colour with a bold picture.
class MissionIcon extends Control:
	var key := ""
	var accent := Color.WHITE
	static var _cache := {}  # held: a texture loaded inside _draw is freed before it renders

	static func _tex(path: String) -> Texture2D:
		if not _cache.has(path):
			_cache[path] = load(path)
		return _cache[path]

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c, r, Color(accent, 0.16))
		draw_circle(c, r * 0.86, accent.darkened(0.55))
		draw_arc(c, r * 0.86, 0, TAU, 48, accent, r * 0.07, true)
		if key == "chest":
			var side := r * 1.3
			draw_texture_rect_region(_tex(DailiesScreen.CHEST_TEX), Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side)), Rect2(0, 0, 256, 256))
		elif key == "boss":
			var tex := _tex("res://assets/processed/overhaul/boss_df.png")
			var n := tex.get_width() / 16.0
			var side := r * 1.7
			var at := Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side))
			draw_texture_rect_region(tex, at, Rect2(4 * n, 0, n, n), accent.lightened(0.2))
			draw_texture_rect_region(tex, at, Rect2(4 * n, n, n, n))
		elif key == "skull":  # the thing you're killing
			var tex := _tex("res://assets/processed/overhaul/germs_df.png")
			var n := tex.get_width() / 16.0
			var rows := int(tex.get_height() / n) / 2
			var side := r * 1.75
			var at := Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side))
			draw_texture_rect_region(tex, at, Rect2(4 * n, 0, n, n), accent.lightened(0.2))
			draw_texture_rect_region(tex, at, Rect2(4 * n, rows * n, n, n))
		else:
			IconArt.draw(self, "bare_" + key, c, r * 1.45, accent.lightened(0.45))


func _pulse(c: Control) -> void:
	var start := func() -> void:
		c.pivot_offset = c.size / 2.0
		var tw := c.create_tween().set_loops()
		tw.tween_property(c, "scale", Vector2(1.04, 1.04), 0.55).set_trans(Tween.TRANS_SINE)
		tw.tween_property(c, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE)
	if c.is_inside_tree():
		start.call()
	else:
		c.tree_entered.connect(start, CONNECT_ONE_SHOT)


## The Daily Chest opening: it rattles, the lid flies off over turning rays.
class ChestOpen extends Control:
	var t := 0.0
	var _chest: Texture2D
	var _rays: Texture2D
	var _cracked := false

	func _ready() -> void:
		_chest = load(DailiesScreen.CHEST_TEX)
		_rays = load("res://assets/processed/overhaul/chest_rays.png")
		custom_minimum_size = Vector2(320, 300)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t += delta
		if not _cracked and t > 0.55:
			_cracked = true
			Sfx.play("mega", 0.0)
			Sfx.vibrate(60)
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0 + Vector2(0, 30)
		var w := 240.0
		var open := clampf((t - 0.55) / 0.35, 0.0, 1.0)
		if open <= 0.0:
			var shake := sin(t * 60.0) * 0.09 * (t / 0.55)
			draw_set_transform(c, shake, Vector2.ONE * (1.0 + 0.08 * t))
			draw_texture_rect_region(_chest, Rect2(-w / 2.0, -w / 2.0, w, w), Rect2(0, 0, 256, 256))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			return
		draw_set_transform(c + Vector2(0, -30), t * 0.5, Vector2.ONE)
		var rr := 200.0 * open
		draw_texture_rect(_rays, Rect2(-rr, -rr, rr * 2.0, rr * 2.0), false, Color(1.0, 0.86, 0.45, 0.6))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var pop := 1.0 + 0.18 * sin(PI * open)
		draw_texture_rect_region(_chest, Rect2(c - Vector2(w, w) * pop / 2.0, Vector2(w, w) * pop), Rect2(256, 0, 256, 256))
		var up := 1.0 - (1.0 - open) * (1.0 - open)
		draw_set_transform(c + Vector2(-46.0 * up, -112.0 * up), -0.45 * up, Vector2.ONE)
		draw_texture_rect_region(_chest, Rect2(-w / 2.0, -w / 2.0, w, w), Rect2(0, 256, 256, 256))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
