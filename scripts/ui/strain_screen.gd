class_name StrainScreen
extends VBoxContainer
## The Daily page's first tab: Today's Strain. The power of the day big, the
## shared cell's weapons, today's two rules, the reward ladder with what you
## have had, your best, and PLAY. Rules live in Daily; Main starts the match.

const DONE := Color("#7cff9b")
const RULE := Color("#ff8aa0")

var data := {}
var plan := {}
var st := {}
var pal := {}
var best_ever := 0
var lab_open := false
var on_play: Callable
var _clock: Label
var _tick := 0.0


func build(p_data: Dictionary, p_plan: Dictionary, p_st: Dictionary, p_pal: Dictionary) -> void:
	data = p_data
	plan = p_plan
	st = p_st
	pal = p_pal
	add_theme_constant_override("separation", 14)
	if UiKit.wide:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		add_child(row)
		var l := _column(640)
		row.add_child(l)
		l.add_child(_power_card())
		l.add_child(_rules_card())
		var r := _column(740)
		row.add_child(r)
		r.add_child(_ladder_card())
		r.add_child(_play_card())
	else:
		add_child(_power_card())
		add_child(_rules_card())
		add_child(_ladder_card())
		add_child(_play_card())


func _process(delta: float) -> void:
	_tick -= delta
	if _tick <= 0.0 and is_instance_valid(_clock):
		_tick = 1.0
		_clock.text = clock_text()


static func clock_text() -> String:
	var s := Daily.seconds_left()
	return "NEW ONE IN %dh %02dm" % [s / 3600, (s % 3600) / 60]


func _column(w: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = w
	v.add_theme_constant_override("separation", 14)
	return v


func _card(accent: Color, bg: Color = Color("#231a45")) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.card(bg, Color(accent, 0.55), 26, 18))
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	return [p, v]


func _text(txt: String, px: int, col: Color, wrap: bool = false) -> Label:
	var l := UiKit.label(txt, px, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	return l


## The power no other match has, and the weapons everyone starts with.
func _power_card() -> Control:
	var pw: Dictionary = plan.power
	var col := GameData.color(str(pw.color))
	var c := _card(col, Color("#231a45").lerp(col, 0.1))
	var v: VBoxContainer = c[1]
	var top := HBoxContainer.new()
	top.add_child(UiKit.chip("DAILY #%d" % int(plan.number), col, Color("#140a24"), 19))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	_clock = _text(clock_text(), 18, Color(pal.text, 0.65))
	top.add_child(_clock)
	v.add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.add_child(UiKit.glow_icon(str(pw.icon), col, 128 if UiKit.wide else 100))
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.add_theme_constant_override("separation", 0)
	t.add_child(_text("TODAY'S POWER", 18, Color(pal.text, 0.7)))
	t.add_child(UiKit.display(_text(str(pw.name), 44 if UiKit.wide else 38, col), 9))
	var say := _text(str(pw.text), 23 if UiKit.wide else 21, Color.WHITE, true)
	say.custom_minimum_size.x = 420
	t.add_child(say)
	row.add_child(t)
	v.add_child(row)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	v.add_child(line)
	for k in 2:
		var id := str([plan.weapon, plan.second][k])
		var evo := k == 0 or bool(pw.get("both_evolved", false))
		line.add_child(_weapon(id, evo))
	return c[0]


func _weapon(id: String, evo: bool) -> Control:
	var def := Arsenal.def_of(data.upgrades, id)
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 10)
	h.add_child(UiKit.glow_icon(id, IconArt.color_for(def), 62, evo))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var name := str(def.get("name", id))
	if evo:
		for e in data.evolutions:
			if str(e.weapon) == id:
				name = str(e.name)
	var nm := UiKit.display(_text(name, 21, Color.WHITE, true), 4)
	nm.custom_minimum_size.x = 200
	v.add_child(nm)
	v.add_child(_text("EVOLVED" if evo else "LEVEL %d" % int(data.daily.cell.second_level), 16, Color("#ffd166") if evo else Color(pal.text, 0.6)))
	h.add_child(v)
	return h


## Where it is and today's two rules.
func _rules_card() -> Control:
	var c := _card(RULE)
	var v: VBoxContainer = c[1]
	var stage := GameData.stage_def(data, int(plan.organ))
	v.add_child(UiKit.display(_text("TODAY IN %s" % str(stage.get("name", "")).to_upper(), 24, Color.WHITE), 5))
	for r in plan.rules:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.add_child(UpgradeIcon.make(str(r.icon), RULE, 40))
		var l := _text(str(r.text), 21, Color(pal.text, 0.95), true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.custom_minimum_size.x = 400
		h.add_child(l)
		v.add_child(h)
	var it := Items.find(data, str(plan.get("item", "")))
	if not it.is_empty():  # today's own item, on the house
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.add_child(ItemsScreen.Pic.make(str(it.id), 40.0))
		var l := _text("%d free %ss, +1 for every boss" % [int(data.items.max_uses), str(it.name)], 21, GameData.color(str(it.color)), true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.custom_minimum_size.x = 400
		h.add_child(l)
		v.add_child(h)
	return c[0]


## The reward ladder: a stop per time, ticked once you've had it today.
func _ladder_card() -> Control:
	var c := _card(DONE)
	var v: VBoxContainer = c[1]
	v.add_child(UiKit.display(_text("LAST LONGER, WIN MORE", 24, Color.WHITE), 5))
	v.add_child(ladder(data, st, pal, lab_open, 700.0 if UiKit.wide else 600.0))
	var next := Daily.next_reward(data.daily, st)
	var say := "You've had every reward today. Beat your time!"
	if not next.is_empty():
		say = "Next: %s at %s" % [reward_name(data, st, next, lab_open), UiKit.fmt_time(float(next.t))]
	var l := _text(say, 21, DONE if not next.is_empty() else Color(pal.text, 0.8), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	return c[0]


static func reward_name(d: Dictionary, state: Dictionary, rw: Dictionary, lab: bool) -> String:
	match str(rw.kind):
		"genes":
			return "%d Genes" % int(rw.genes) if lab else "%d gold" % int(rw.get("gold_if_locked", 0))
		"style":
			var id := str(state.get("style", ""))
			if id == "":
				return "%d gold" % int(rw.gold_if_none)
			return "%s style" % str(Cosmetics.find(d.cosmetics, id).get("name", "a new"))
		"chest":
			var g := int(rw.gold) + (0 if lab else int(rw.genes) * 60)
			return "Big chest: %d gold" % g + (" + %d Genes" % int(rw.genes) if lab else "")
		"item":
			return "a %s to keep" % str(Items.find(d, Daily.item_of(d, str(state.get("date", "")))).get("name", "new item"))
		"badge":
			return "10-minute badge + %d gold" % int(rw.gold)
	return "%d gold" % int(rw.gold)


static func ladder(d: Dictionary, state: Dictionary, p: Dictionary, lab: bool, width: float, fresh: Array = []) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var list: Array = d.daily.rewards
	var next := Daily.next_reward(d.daily, state)
	for rw in list:
		var got: bool = state.claimed.has(str(rw.id))
		var is_next: bool = not next.is_empty() and str(next.id) == str(rw.id)
		var v := VBoxContainer.new()
		v.custom_minimum_size.x = width / list.size()
		v.add_theme_constant_override("separation", 2)
		var px := 66.0
		var disc := PanelContainer.new()
		var sb := UiKit._box(Color("#1c3b2c") if got else (Color("#4a3a86") if is_next else Color(0.06, 0.04, 0.12, 0.6)), int(px / 2.0), 0)
		sb.set_border_width_all(4 if is_next or got else 3)
		sb.border_color = DONE if got else (Color("#ffd166") if is_next else Color(1, 1, 1, 0.2))
		disc.add_theme_stylebox_override("panel", sb)
		disc.custom_minimum_size = Vector2(px, px)
		disc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var mid := CenterContainer.new()
		disc.add_child(mid)
		if got and not fresh.has(str(rw.id)):
			mid.add_child(UpgradeIcon.make("bare_check", DONE, px * 0.6))
		else:
			var kind := str(rw.kind)
			var icon: String = {"genes": "gene" if lab else "gold", "style": "style" if str(state.get("style", "")) != "" else "gold", "chest": "chest", "badge": "trophy"}.get(kind, "gold")
			var col: Color = {"gene": Color("#7cffc4"), "style": Color("#ff9ef0"), "trophy": Color("#ffd166")}.get(icon, p.ui_accent)
			mid.add_child(UpgradeIcon.make(icon, col, px * 0.62) if kind != "item" else ItemsScreen.Pic.make(Daily.item_of(d, str(state.get("date", ""))), px * 0.72))
			if not got and not is_next:
				mid.modulate.a = 0.75
		UiKit.tip(disc, reward_name(d, state, rw, lab))
		v.add_child(disc)
		var tl := UiKit.display(UiKit.label(UiKit.fmt_time(float(rw.t)), 19, DONE if got else (Color("#ffd166") if is_next else Color(1, 1, 1, 0.6))), 4)
		tl.autowrap_mode = TextServer.AUTOWRAP_OFF
		v.add_child(tl)
		row.add_child(v)
	return row


func _play_card() -> Control:
	var c := _card(pal.ui_accent, Color("#2b1f55"))
	var v: VBoxContainer = c[1]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 34)
	v.add_child(row)
	var today := int(st.best.get("time", 0))
	for f in [["BEST TODAY", UiKit.fmt_time(today) if today > 0 else "-"], ["BEST EVER", UiKit.fmt_time(best_ever) if best_ever > 0 else "-"], ["TRIES TODAY", str(int(st.tries))]]:
		var b := VBoxContainer.new()
		b.add_theme_constant_override("separation", -4)
		var n := UiKit.display(UiKit.label(f[1], 36, Color.WHITE), 6)
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.add_child(n)
		var cap := UiKit.label(f[0], 16, Color(pal.text, 0.65))
		cap.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.add_child(cap)
		row.add_child(b)
	var play := KeyNav.first(UiKit.button("PLAY" if int(st.tries) == 0 else "TRY AGAIN", func() -> void: on_play.call(), 104, "primary"))
	play.add_theme_font_size_override("font_size", UiKit.fs(42))
	play.set_meta("nav_id", "strain_play")
	v.add_child(play)
	var l := UiKit.label("Everyone plays the same match with the same cell. Your own upgrades are not used here.", 17, Color(pal.text, 0.65))
	v.add_child(l)
	return c[0]
