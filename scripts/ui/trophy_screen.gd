class_name TrophyScreen
extends VBoxContainer
## The Trophy Room (overhaul builds): a wall of medals (Trophies), each with
## its bronze / silver / gold tiers, the gold a tier pays when claimed and the
## cosmetic it unlocks. Tap a medal for its page; claim one there, or all at
## once from the top.

signal gold_changed

const CARD_BG := Color("#2a1f52")
const READY_BG := Color("#3d2f16")

var pal: Dictionary
var data: Dictionary
var medals: Array = []
var popup_layer: Control
var on_back: Callable
var on_stats: Callable

var _wallet_label: Label
var _scroll: DragScroll
var _grid: GridContainer
var _summary: VBoxContainer
var _cards := {}  # trophy id -> Button
var _popup: Array = []  # UiKit.overlay [root, col]
var _popup_id := ""
var _burst: MetaShop.Burst  # over the popup
var _wall_burst: MetaShop.Burst  # over the wall (CLAIM ALL)


func setup(palette: Dictionary, game_data: Dictionary, layer: Control, back: Callable, stats: Callable) -> void:
	pal = palette
	data = game_data
	popup_layer = layer
	on_back = back
	on_stats = stats
	medals = Trophies.list(data.online)
	var wide := UiKit.wide
	custom_minimum_size = Vector2(1400 if wide else 660, 0)
	add_theme_constant_override("separation", 12)
	add_child(UiKit.header("TROPHIES", pal.ui_accent, func() -> void:
		close_popup()
		on_back.call(), [_wallet()]))
	_summary = VBoxContainer.new()
	add_child(_summary)
	_scroll = DragScroll.new()
	_scroll.custom_minimum_size = Vector2(1400, 640) if wide else Vector2(660, UiKit.tall(960, 0.75))
	_grid = GridContainer.new()
	_grid.columns = 6 if wide else 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_scroll.add_child(_grid)
	add_child(_scroll)
	tree_exiting.connect(_free_popup)
	_fill()


# ------------------------------------------------------------ the wall

func _fill() -> void:
	UiKit.clear(_summary)
	_fill_summary()
	UiKit.clear(_grid)
	_cards = {}
	for t in medals:
		var card := _card(t)
		_cards[t.id] = card
		_grid.add_child(card)


func _wallet() -> Control:
	var p := PanelContainer.new()
	var sb := UiKit._box(Color(0.08, 0.05, 0.14, 0.85), 26, 14)
	sb.set_border_width_all(2)
	sb.border_color = Color(pal.ui_accent, 0.7)
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(UpgradeIcon.make("gold", pal.ui_accent, 36))
	_wallet_label = UiKit.display(UiKit.label(str(Save.gold), 28, pal.ui_accent))
	_wallet_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(_wallet_label)
	p.add_child(h)
	return p


func _fill_summary() -> void:
	var counts := Trophies.counts(Save.profile, medals)
	var panel := UiKit.panel(Color(0.08, 0.05, 0.14, 0.75), Color(pal.ui_accent, 0.35), 22, 16)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 6)
	var n := _line("%d of %d earned" % [counts[0], counts[1]], 26, Color.WHITE)
	v.add_child(n)
	var bar := ProfileScreen.Bar.new()
	bar.value = float(counts[0]) / maxf(float(counts[1]), 1.0)
	bar.color = pal.ui_accent
	bar.custom_minimum_size = Vector2(0, 16)
	v.add_child(bar)
	row.add_child(v)
	var ready := Trophies.ready_tiers(Save.profile, medals)
	if not ready.is_empty():
		var all := UiKit.button("CLAIM ALL  +%d" % Trophies.ready_gold(Save.profile, medals), _claim_all, 80, "positive")
		all.custom_minimum_size = Vector2(250, 80)
		all.add_theme_font_size_override("font_size", UiKit.fs(26))
		all.set_meta("nav_id", "claim_all")
		KeyNav.first(all)
		row.add_child(all)
	var stats := UiKit.button("STATS", func() -> void:
		close_popup()
		on_stats.call(), 80)
	stats.custom_minimum_size = Vector2(130, 80)
	stats.add_theme_font_size_override("font_size", UiKit.fs(24))
	stats.set_meta("nav_id", "stats")
	row.add_child(stats)
	panel.add_child(row)
	_summary.add_child(panel)


func _line(text: String, size: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := UiKit.display(UiKit.label(text, size, col), 4)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The tier a medal shows: the highest one earned, else the first.
func _shown_tier(t: Dictionary) -> Dictionary:
	var shown: Dictionary = t.tiers[0]
	for tier in t.tiers:
		if Save.profile.achievements.has(tier.id):
			shown = tier
	return shown


func _metal(t: Dictionary) -> String:
	return str(_shown_tier(t).metal) if Trophies.level(Save.profile, t) > 0 else ""


## 0..1 toward the next tier (-1 when there is no next).
func _ring(t: Dictionary) -> float:
	var next := Trophies.next_tier(Save.profile, t)
	return -1.0 if next.is_empty() else Save.profile.achievement_progress(next.def)


func _ready_in(t: Dictionary) -> Array:
	return (t.tiers as Array).filter(func(tier: Dictionary) -> bool: return Trophies.state(Save.profile, tier.id) == "ready")


func _card(t: Dictionary) -> Button:
	var col := GameData.color(t.color)
	var ready := _ready_in(t)
	var next := Trophies.next_tier(Save.profile, t)
	var b := Button.new()
	b.custom_minimum_size = Vector2(222 if UiKit.wide else 212, 304)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	var border := Color(pal.ui_accent, 0.95) if not ready.is_empty() else Color(col, 0.55 if Trophies.level(Save.profile, t) > 0 else 0.2)
	for s in ["normal", "hover", "pressed"]:
		var sb := UiKit.card(READY_BG if not ready.is_empty() else CARD_BG, border, 20, 0)
		sb.set_border_width_all(3)
		if s == "hover":
			sb.bg_color = sb.bg_color.lightened(0.08)
		b.add_theme_stylebox_override(s, sb)
	b.set_meta("nav_id", "trophy_%s" % t.id)
	UiKit.press_feedback(b)
	b.pressed.connect(func() -> void:
		if not _scroll.was_dragged():
			Sfx.play("click", 0.0)
			open(t.id))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 10
	v.offset_bottom = -10
	v.offset_left = 8
	v.offset_right = -8
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var medal := MedalArt.Medal.make(t.emblem, col, _metal(t), 136.0, _ring(t))
	medal.glowing = not ready.is_empty()
	medal.name = "Medal"
	medal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(medal)
	v.add_child(_line(str(t.name), 22, Color.WHITE if Trophies.level(Save.profile, t) > 0 else Color(pal.text, 0.75), HORIZONTAL_ALIGNMENT_CENTER))
	var pips := Pips.new()
	for tier in t.tiers:
		pips.colors.append(MedalArt.metal_color(tier.metal) if Save.profile.achievements.has(tier.id) else Color(1, 1, 1, 0.14))
	pips.custom_minimum_size = Vector2(0, 22)
	v.add_child(pips)
	if not ready.is_empty():
		var sum := 0
		for tier in ready:
			sum += int(tier.gold)
		var chip := UiKit.chip("CLAIM  +%d" % sum, pal.ui_accent, Color(0.15, 0.08, 0.02), 20)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(chip)
	elif next.is_empty():
		v.add_child(_line("COMPLETE", 20, pal.ui_accent, HORIZONTAL_ALIGNMENT_CENTER))
	else:
		v.add_child(_line(_progress_text(next), 18, Color(pal.text, 0.7), HORIZONTAL_ALIGNMENT_CENTER))
	# The prize peeks from the corner: the next one to win (the last, when all are).
	var prize := _prize_of(t, next if ready.is_empty() else ready[0])
	if not prize.is_empty():
		var sw := _swatch(prize[0], 0.52)
		sw.position = Vector2(b.custom_minimum_size.x - sw.custom_minimum_size.x - 2.0, 2.0)
		b.add_child(sw)
	return b


func _prize_of(t: Dictionary, tier: Dictionary) -> Array:
	if not tier.is_empty():
		return Trophies.prizes(data.cosmetics, tier.def)
	for i in range(t.tiers.size() - 1, -1, -1):
		var p := Trophies.prizes(data.cosmetics, t.tiers[i].def)
		if not p.is_empty():
			return p
	return []


## A cosmetic's picture (the Style screen's thumbnail), scaled to `k`.
func _swatch(it: Dictionary, k: float) -> Control:
	return swatch(it, k, Cosmetics.look(data.cosmetics, Save.profile), pal)


static func swatch(it: Dictionary, k: float, look: Dictionary, palette: Dictionary) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(150, 100) * k
	box.size = box.custom_minimum_size
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.clip_contents = true
	var sw := StyleScreen.Swatch.new()
	sw.item = it
	sw.worn_skin = look.get("skin", {})
	sw.worn_shape = HeroArt.shape_of(look.get("shape", {}))
	sw.weapon = str(it.get("weapon", "bolt"))
	sw.pal = palette
	sw.size = Vector2(150, 100)
	sw.scale = Vector2(k, k)
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(sw)
	return box


func _prize_name(list: Array) -> String:
	var it: Dictionary = list[0]
	var kind: String = {"skin": "colour", "weapon": "weapon style", "pop": "pop style", "trail": "dash trail", "shape": "cell"}.get(str(it.cat), "style")
	if str(it.cat) == "weapon" and list.size() > 1:
		kind = "weapon styles"
	return "%s %s" % [str(it.name), kind]


func _progress_text(tier: Dictionary) -> String:
	var goal := int(tier.def.goal)
	if goal <= 1:
		return "Not yet"
	var have := mini(int(Save.profile.flat().get(tier.def.stat, 0)), goal)
	return "%s / %s" % [_num(have), _num(goal)]


static func _num(n: int) -> String:
	var s := str(n)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return s


## The earned / empty tier dots under a medal.
class Pips extends Control:
	var colors: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var n := colors.size()
		var x := size.x / 2.0 - (n - 1) * 13.0
		for i in n:
			var c := Vector2(x + i * 26.0, size.y / 2.0)
			draw_circle(c, 9.0, MedalArt.INK)
			draw_circle(c, 6.5, colors[i])


# ------------------------------------------------------------ one medal

func popup_open() -> bool:
	return not _popup.is_empty() and is_instance_valid(_popup[0]) and _popup[0].visible


func close_popup() -> void:
	if popup_open():
		_popup[0].visible = false


func _free_popup() -> void:
	if not _popup.is_empty() and is_instance_valid(_popup[0]):
		_popup[0].queue_free()
	_popup = []
	if is_instance_valid(_wall_burst):
		_wall_burst.queue_free()


func _new_burst(on: Control) -> MetaShop.Burst:
	var b := MetaShop.Burst.new()
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on.add_child(b)
	return b


func open(id: String) -> void:
	if _trophy(id).is_empty():
		return
	if _popup.is_empty() or not is_instance_valid(_popup[0]):
		_popup = UiKit.overlay(popup_layer, 0.82)
		_burst = _new_burst(_popup[0])
	_popup_id = id
	_fill_popup()
	UiKit.reveal(_popup)


func _trophy(id: String) -> Dictionary:
	for t in medals:
		if t.id == id:
			return t
	return {}


func _fill_popup() -> void:
	var t := _trophy(_popup_id)
	var col: VBoxContainer = _popup[1]
	UiKit.clear(col)
	var accent := GameData.color(t.color)
	var wide := UiKit.wide
	var body := UiKit.modal(col, str(t.name).to_upper(), pal.ui_accent, 1080.0 if wide else 640.0)
	var medal := MedalArt.Medal.make(t.emblem, accent, _metal(t), 270.0 if wide else 210.0, _ring(t))
	medal.name = "Medal"
	medal.glowing = not _ready_in(t).is_empty()
	medal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rows := body
	if wide:  # desktop: the medal stands beside its tiers (stacked, they ran off the screen)
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 30)
		body.add_child(pair)
		pair.add_child(medal)
		rows = VBoxContainer.new()
		rows.add_theme_constant_override("separation", 12)
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pair.add_child(rows)
	else:
		body.add_child(medal)
	var focused := false
	for tier in t.tiers:
		var row := _tier_row(t, tier)
		rows.add_child(row)
		var claim := row.find_child("Claim", true, false) as Button
		if claim != null and not focused:
			KeyNav.first(claim)
			focused = true
	var close := UiKit.button("CLOSE", close_popup, 76)
	close.set_meta("nav_id", "close")
	if not focused:
		KeyNav.first(close)
	body.add_child(close)


## The open popup's overlay, for the game to shrink on a very short window.
func popup() -> Array:
	return _popup if popup_open() else []


func _tier_row(t: Dictionary, tier: Dictionary) -> Control:
	var st := Trophies.state(Save.profile, tier.id)
	var earned := st != "locked"
	var mc := MedalArt.metal_color(tier.metal)
	var panel := UiKit.panel(READY_BG if st == "ready" else Color("#2a1f52"), Color(mc, 0.9 if earned else 0.25), 18, 14)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var dot := Pips.new()
	dot.colors = [mc if earned else Color(mc, 0.35)]
	dot.custom_minimum_size = Vector2(22, 26)
	top.add_child(dot)
	top.add_child(_line(str(tier.def.name), 24, Color.WHITE if earned else Color(pal.text, 0.8)))
	v.add_child(top)
	var desc := UiKit.label(str(tier.def.desc), 19, Color(pal.text, 0.75))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(desc)
	var prize := Trophies.prizes(data.cosmetics, tier.def)
	if not prize.is_empty():
		var pr := HBoxContainer.new()
		pr.add_theme_constant_override("separation", 8)
		pr.add_child(_swatch(prize[0], 0.6))
		var pl := UiKit.label(("Yours: %s" if earned else "Unlocks %s") % _prize_name(prize), 18, Color("#ff9ad6"))
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pr.add_child(pl)
		v.add_child(pr)
	if not earned and int(tier.def.goal) > 1:
		var bar := UiKit.bar(float(mini(int(Save.profile.flat().get(tier.def.stat, 0)), int(tier.def.goal))), float(tier.def.goal), Color("#7cff9b"), 26.0, _progress_text(tier))
		v.add_child(bar)
	h.add_child(v)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(158, 0)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	if st == "ready":
		var b := UiKit.button("CLAIM\n+%d" % int(tier.gold), func() -> void: _claim(str(tier.id)), 100, "positive")
		b.name = "Claim"
		b.add_theme_font_size_override("font_size", UiKit.fs(26))
		b.set_meta("nav_id", "claim_%s" % tier.id)
		right.add_child(b)
	else:
		var amt := UiKit.amount("gold", "+%d" % int(tier.gold), pal.ui_accent if st == "locked" else Color(pal.text, 0.5), 24)
		amt.alignment = BoxContainer.ALIGNMENT_CENTER
		right.add_child(amt)
		if st == "claimed":
			right.add_child(_line("CLAIMED", 20, Color("#7cff9b"), HORIZONTAL_ALIGNMENT_CENTER))
	h.add_child(right)
	panel.add_child(h)
	return panel


# ------------------------------------------------------------ claiming

func _claim(id: String) -> void:
	var before := Save.gold
	var tier := Trophies.claim(Save.profile, medals, id, Save.now())
	if tier.is_empty():
		Sfx.play("deny", 0.0)
		return
	_paid([tier], before)
	_fill_popup()
	_celebrate(_burst, _popup[1].find_child("Medal", true, false), MedalArt.metal_color(tier.metal), int(tier.gold))
	_fill()


func _claim_all() -> void:
	var before := Save.gold
	var got := Trophies.claim_all(Save.profile, medals, Save.now())
	if got.is_empty():
		return
	var ids := []
	for tier in got:
		var t: Dictionary = Trophies.find(medals, str(tier.id)).trophy
		if not ids.has(t.id):
			ids.append(t.id)
	_paid(got, before)
	_fill()
	# Every claimed medal flashes, one after another.
	if not is_instance_valid(_wall_burst):
		_wall_burst = _new_burst(popup_layer)
	var k := 0
	for id in ids:
		var card: Control = _cards.get(id)
		var tw := create_tween()
		tw.tween_interval(0.05 + 0.16 * k)
		tw.tween_callback(func() -> void:
			if is_instance_valid(card):
				_celebrate(_wall_burst, card.find_child("Medal", true, false), pal.ui_accent, 0))
		k += 1


func _paid(got: Array, before: int) -> void:
	Save.write()
	Sfx.play("evolve" if got.any(func(x: Dictionary) -> bool: return x.metal == "gold") else "upgrade", 0.0)
	Sfx.vibrate(50)
	for tier in got:
		Analytics.event("trophy_claim", {"id": str(tier.id), "gold": int(tier.gold)})
	_wallet_label.text = str(before)
	UiKit.roll_to(_wallet_label, Save.gold, false, 0.7)
	gold_changed.emit()


## The medal flips over and bursts.
func _celebrate(burst: MetaShop.Burst, medal: Control, col: Color, gold: int) -> void:
	if medal == null or not is_instance_valid(burst) or not is_inside_tree():
		return  # (the player left the screen mid-show)
	var tree := get_tree()
	await tree.process_frame  # a rebuilt medal needs its place first
	await tree.process_frame
	if not is_instance_valid(medal) or not medal.is_inside_tree() or not is_instance_valid(burst):
		return
	medal.pivot_offset = medal.size / 2.0
	medal.scale = Vector2(0.05, 1.1)
	var tw := medal.create_tween()
	tw.tween_property(medal, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var at := medal.get_global_rect().get_center() - burst.get_global_rect().position
	burst.emit(at, col, 40, 1.1)
	Sfx.play("pickup", 0.0, 1.4)
	if gold > 0:
		var fly := _line("+%d" % gold, 46, pal.ui_accent, HORIZONTAL_ALIGNMENT_CENTER)
		fly.size = Vector2(200, 60)
		fly.position = at - Vector2(100, 30)
		burst.add_child(fly)
		var g := fly.create_tween()
		g.tween_property(fly, "position:y", fly.position.y - 130.0, 1.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		g.parallel().tween_property(fly, "modulate:a", 0.0, 0.35).set_delay(0.75)
		g.tween_callback(fly.queue_free)
