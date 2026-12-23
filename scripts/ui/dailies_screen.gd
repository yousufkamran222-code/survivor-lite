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
	add_child(UiKit.header("DAILY MISSIONS", pal.ui_accent, on_back,
		[UiKit.pill("NEW IN %dh %02dm" % [left_s / 3600, (left_s % 3600) / 60], Color("#5ce1e6"), 22)], 46 if UiKit.wide else 38))
	var cards: BoxContainer = HBoxContainer.new() if UiKit.wide else VBoxContainer.new()
	cards.add_theme_constant_override("separation", 18 if UiKit.wide else 14)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(cards)
	for id in st.ids:
		var c := _card(str(id))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(c)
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


func _card(id: String) -> Control:
	var m := Missions.find(cfg, id)
	var g := Missions.group_of(cfg, id)
	var accent := GameData.color(str(g.get("color", "#5ce1e6")))
	var done := Missions.is_done(st, id)
	var claimed := Missions.is_claimed(st, id)
	var card := PanelContainer.new()
	var sb := UiKit.card(DONE_BG if done else CARD_BG, Color(DONE if done else accent, 0.9 if done and not claimed else 0.55), 28, 20)
	sb.border_width_top = 10
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var wide := UiKit.wide
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12 if wide else 8)
	card.add_child(v)
	# Top row: difficulty chip, then the swap button.
	var top := HBoxContainer.new()
	var chip := UiKit.chip(str(g.get("name", "DAILY")), accent, Color("#140a24"), 20)
	top.add_child(chip)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	if Missions.can_reroll(st, id):
		var sw := Button.new()
		sw.text = "SWAP"
		sw.custom_minimum_size = Vector2(110, 48)
		UiKit.style_button(sw, "secondary", 18)
		sw.set_meta("nav_id", "swap_%s" % str(g.get("id", "")))
		sw.mouse_filter = Control.MOUSE_FILTER_PASS
		sw.pressed.connect(func() -> void:
			Sfx.play("click", 0.0)
			on_reroll.call(id))
		UiKit.tip(sw, "Swap this mission for another (once a day)")
		top.add_child(sw)
	elif claimed:
		top.add_child(UiKit.amount("check", "DONE", DONE, 20))
	v.add_child(top)
	# Icon and goal: stacked on desktop cards, side by side on phones.
	var mid: BoxContainer = VBoxContainer.new() if wide else HBoxContainer.new()
	mid.add_theme_constant_override("separation", 12)
	var icon_key := str(m.get("icon", "mode_classic"))
	if icon_key == "weapon":
		icon_key = str(m.get("param", "bolt"))
	var ic := UiKit.glow_icon(icon_key, accent, 112 if wide else 84)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_child(ic)
	var title := UiKit.display(UiKit.label(Missions.title(st, cfg, id), 30 if wide else 26, Color.WHITE), 6)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wide:
		title.custom_minimum_size = Vector2(300, 80)
	else:
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title.custom_minimum_size.x = 300
	mid.add_child(title)
	v.add_child(mid)
	v.add_child(UiKit.bar(float(Missions.progress(st, m)), float(m.n), DONE if done else accent, 34.0,
		"COMPLETE!" if done else progress_text(st, m)))
	# Rewards, and the claim button when it's ready.
	var rw := HBoxContainer.new()
	rw.alignment = BoxContainer.ALIGNMENT_CENTER
	rw.add_theme_constant_override("separation", 18)
	rw.add_child(UiKit.amount("gold", "+%d" % int(m.get("reward", 0)), pal.ui_accent, 28))
	if int(m.get("genes", 0)) > 0:
		rw.add_child(UiKit.amount("gene", "+%d" % int(m.genes), GENE, 28))
	if done and not claimed:
		var cb := UiKit.button("CLAIM", func() -> void: on_claim.call(id), 72, "positive")
		cb.add_theme_font_size_override("font_size", UiKit.fs(30))
		cb.mouse_filter = Control.MOUSE_FILTER_PASS
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.set_meta("nav_id", "claim_%s" % str(g.get("id", "")))
		KeyNav.first(cb)
		_pulse(cb)
		v.add_child(rw)
		v.add_child(cb)
	else:
		if claimed:
			rw.modulate = Color(1, 1, 1, 0.55)
		var holder := CenterContainer.new()
		holder.custom_minimum_size.y = 72 if wide else 44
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
	row.add_theme_constant_override("separation", 22)
	v.add_child(row)
	var chest := UpgradeIcon.make("chest", pal.ui_accent, 120 if UiKit.wide else 96)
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
	if int(b.get("genes", 0)) > 0:
		rw.add_child(UiKit.amount("gene", "+%d" % int(b.genes), GENE, 26))
	var cos := str(st.get("cosmetics", {}).get("all", ""))
	if cos != "":
		var it := Cosmetics.find(data_cos, cos)
		rw.add_child(UiKit.amount("style", "STYLE: %s" % str(it.get("name", cos)).to_upper(), STYLE_PINK, 24))
	info.add_child(rw)
	if ready:
		var open := UiKit.button("OPEN", func() -> void: on_claim.call("all"), 96, "primary")
		open.custom_minimum_size.x = 220
		open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		open.add_theme_font_size_override("font_size", UiKit.fs(36))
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
	line.add_theme_constant_override("separation", 10 if UiKit.wide else 6)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in n:
		var cell := PanelContainer.new()
		var last := i == n - 1
		var got := i < filled
		var sb := UiKit._box(Color("#ffd166") if got else Color(0.06, 0.04, 0.12, 0.7), 16, 6)
		sb.set_border_width_all(3)
		sb.border_color = Color(pal.ui_accent, 0.9 if got or last else 0.3)
		cell.add_theme_stylebox_override("panel", sb)
		cell.custom_minimum_size = Vector2((118 if last else 92) if UiKit.wide else (104 if last else 76), 64 if UiKit.wide else 60)
		var inner := CenterContainer.new()
		cell.add_child(inner)
		if got:
			inner.add_child(UpgradeIcon.make("bare_check", Color("#2a1f52"), 44))
		elif last:
			inner.add_child(UpgradeIcon.make("chest", pal.ui_accent, 46))
		else:
			var d := UiKit.display(UiKit.label(str(i + 1), 26, Color(pal.text, 0.5)), 4)
			d.autowrap_mode = TextServer.AUTOWRAP_OFF
			inner.add_child(d)
		line.add_child(cell)
	v.add_child(line)
	var prize := "7th chest: +%s gold  +%d Genes" % [Cosmetics._thousands(int(week.get("gold", 0))), int(week.get("genes", 0))]
	v.add_child(UiKit.label(prize + "  ·  missed days don't reset it", 18, Color(pal.text, 0.6)))
	return v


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
