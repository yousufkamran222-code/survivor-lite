class_name LabScreen
extends VBoxContainer
## The Lab (data/lab.json). Redesigned 2026-12-23: every node is a card
## (icon, name, pips, cost). Desktop: one row per branch, tiers left to right,
## the whole tree on screen. Phones: an overview with one card per branch
## (progress + next node); tapping one opens its list of wide cards, and BACK
## returns to the overview.
## Tier 5 is a fork (two cards; the one not taken greys out), tier 6 the
## keystone (gold), tier 7 the ability. Tapping a card opens a shop-style popup
## (now -> next, cost in Genes, big button). RESPEC is paid in gold.
## Buying goes through Profile.buy_lab(); main.gd only creates this node.

const GENE := Color("#5cf0a8")
const GENE_DARK := Color("#239a63")
const GOLD := Color("#ffd166")
const TIER_NAMES := ["TIER 1", "TIER 2", "TIER 3", "TIER 4", "FORK", "KEYSTONE", "ABILITY"]

static var stage_genes := false  # the campaign says where Genes come from in its own words
static var tab := -1  # the branch a phone is looking at (-1: the overview)
var cfg: Dictionary
var pal: Dictionary
var popup_layer: Control
var on_back: Callable

var _tree: VBoxContainer
var _scroll: DragScroll
var _genes_labels: Array[Label] = []
var _popup: Control
var _popup_body: VBoxContainer
var _node: Dictionary
var _burst: MetaShop.Burst
var _respec_armed := false
var _first: Control
var _title: Label
var _foot: Array[Control] = []  # hint + RESPEC/ABILITIES (a phone shows them on the overview)


var on_abilities: Callable


func setup(lab_cfg: Dictionary, palette: Dictionary, layer: Control, back: Callable, abilities: Callable = Callable()) -> void:
	on_abilities = abilities
	cfg = lab_cfg
	pal = palette
	popup_layer = layer
	on_back = back
	var wide := UiKit.wide
	custom_minimum_size = Vector2(1500 if wide else 660, 0)
	add_theme_constant_override("separation", 12)
	tab = -1
	var head := UiKit.header("THE LAB", GENE, func() -> void:
		if go_up():
			return
		_close_popup()
		on_back.call(), [_genes_pill()])
	_title = head.get_child(1)
	add_child(head)
	_tree = VBoxContainer.new()
	_tree.add_theme_constant_override("separation", 10)
	if wide:
		add_child(_tree)
	else:
		_scroll = DragScroll.new()
		_scroll.custom_minimum_size = Vector2(660, UiKit.tall(900))
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL  # the buttons sit at the page's foot
		_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.add_child(_tree)
		add_child(_scroll)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	var hint := UiKit.label(_genes_hint(), 18, Color(pal.text, 0.65))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if wide:  # beside the buttons; phones have it above them
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hint.custom_minimum_size.x = 260
		bottom.add_child(hint)
	else:
		hint.custom_minimum_size.x = 640
		add_child(hint)
		_foot.append(hint)
		bottom.alignment = BoxContainer.ALIGNMENT_CENTER
		_foot.append(bottom)
	var respec := UiKit.button(_respec_text(), func() -> void: pass, 70)
	respec.add_theme_font_size_override("font_size", UiKit.fs(20))
	respec.custom_minimum_size.x = 260 if wide else 190
	respec.pressed.connect(_respec.bind(respec))
	bottom.add_child(respec)
	if on_abilities.is_valid():
		var abl := UiKit.button("ABILITIES", func() -> void:
			_close_popup()
			on_abilities.call(), 70, "primary")
		abl.add_theme_font_size_override("font_size", UiKit.fs(24))
		abl.custom_minimum_size.x = 240 if wide else 180
		bottom.add_child(abl)
	add_child(bottom)
	_build(true)


# ------------------------------------------------------------------ tree

func _build(animate: bool) -> void:
	UiKit.clear(_tree)
	_first = null
	if UiKit.wide:
		_tree.add_child(_tier_head())
		var k := 0
		for b in cfg.branches:
			var row := _branch_row(b)
			_tree.add_child(row)
			if animate:
				UiKit.fade_in(row, 0.05 * k)
			k += 1
	else:
		var overview := tab < 0
		for c in _foot:
			c.visible = overview
		_scroll.custom_minimum_size.y = UiKit.tall(900 if overview else 1040)
		var b: Dictionary = {} if overview else cfg.branches[clampi(tab, 0, cfg.branches.size() - 1)]
		_title.text = "THE LAB" if overview else str(b.name).to_upper()
		_title.add_theme_color_override("font_color", GENE if overview else GameData.color(b.color).lightened(0.15))
		if overview:
			for i in cfg.branches.size():
				var card := _overview_card(i)
				_tree.add_child(card)
				if animate:
					UiKit.fade_in(card, 0.05 * i)
		else:
			var list := _branch_list(b)
			_tree.add_child(list)
			if animate:
				UiKit.fade_in(list)
	if _first != null:
		KeyNav.first(_first)


func _nodes_by_tier(b: Dictionary) -> Dictionary:
	var tiers := {}
	for n in b.nodes:
		if not tiers.has(int(n.tier)):
			tiers[int(n.tier)] = []
		tiers[int(n.tier)].append(n)
	return tiers


func _tier_head() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var sp := Control.new()
	sp.custom_minimum_size.x = 180
	h.add_child(sp)
	for t in TIER_NAMES.size():
		var l := UiKit.display(UiKit.label(TIER_NAMES[t], 16, GOLD if t == 5 else Color(pal.text, 0.55)), 3)
		l.custom_minimum_size.x = 174
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
	return h


func _branch_row(b: Dictionary) -> Control:
	var color := GameData.color(b.color)
	var row := Rail.new()
	row.color = color
	row.add_theme_constant_override("separation", 14)
	var head := PanelContainer.new()
	var sb := UiKit._box(Color(color.darkened(0.7), 0.92), 18, 12)
	sb.border_width_left = 8
	sb.border_color = color
	head.add_theme_stylebox_override("panel", sb)
	head.custom_minimum_size = Vector2(180, 150)
	var hv := VBoxContainer.new()
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(hv)
	var name := UiKit.display(UiKit.label(str(b.name).to_upper(), 26, color.lightened(0.15)), 6)
	hv.add_child(name)
	hv.add_child(UiKit.label(str(b.role), 17, Color(pal.text, 0.7)))
	var owned_n := 0
	for n in b.nodes:
		owned_n += 1 if Lab.level(Save.profile.lab, n.id) > 0 else 0
	hv.add_child(UiKit.label("%d / %d" % [owned_n, b.nodes.size() - 1], 16, Color(pal.text, 0.5)))  # one of the fork
	row.add_child(head)
	row.lit.append(true)
	var tiers := _nodes_by_tier(b)
	for t in range(1, TIER_NAMES.size() + 1):
		var nodes: Array = tiers.get(t, [])
		var cell := VBoxContainer.new()
		cell.custom_minimum_size.x = 174
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 6)
		for n in nodes:
			cell.add_child(_card_wide(n, b, nodes.size() > 1))
		row.add_child(cell)
		row.lit.append(not nodes.is_empty() and Lab.tier_open(cfg, nodes[0], Save.profile.lab))
	return row


## Phones: up from a branch to the overview. False when there is nothing to
## go up from (Back then leaves the Lab).
func go_up() -> bool:
	if UiKit.wide or tab < 0:
		return false
	_close_popup()
	_show_tab(-1)
	return true


func _show_tab(i: int) -> void:
	tab = i
	_scroll.scroll_vertical = 0
	_build(true)


## The cheapest node of a branch you could buy next ({} once nothing is left).
func _next_node(b: Dictionary) -> Dictionary:
	var best := {}
	for n in b.nodes:
		var s := _state_of(n)
		if not bool(s.open) or bool(s.blocked) or bool(s.maxed):
			continue
		if best.is_empty() or int(s.cost) < int(_state_of(best).cost):
			best = n
	return best


## Phone overview: one branch as a card: its name, a dot per tier (what you
## own, what you can buy) and the next node.
func _overview_card(i: int) -> Button:
	var b: Dictionary = cfg.branches[i]
	var color := GameData.color(b.color)
	var next := _next_node(b)
	var can := not next.is_empty() and bool(_state_of(next).can)
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.custom_minimum_size = Vector2(0, 224)
	var sb := UiKit.card(Color(color.darkened(0.74), 0.97), Color(GENE if can else color, 1.0 if can else 0.6), 24, 6)
	sb.set_border_width_all(4)
	var hov: StyleBoxFlat = sb.duplicate()
	hov.bg_color = sb.bg_color.lightened(0.08)
	for st in ["normal", "pressed", "focus"]:
		btn.add_theme_stylebox_override(st, sb)
	btn.add_theme_stylebox_override("hover", hov)
	btn.set_meta("nav_id", "labbranch_%s" % str(b.id))
	btn.pressed.connect(func() -> void:
		if _scroll.was_dragged():
			return
		Sfx.play("click", 0.0)
		_show_tab(i))
	UiKit.press_feedback(btn)
	if _first == null and can:
		_first = btn

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	_fill(btn, h)
	h.offset_left = 18.0
	h.offset_right = -14.0
	var ic := NodeIcon.new()
	ic.key = str(b.get("icon", "lab"))
	ic.color = color
	ic.state = 2
	ic.custom_minimum_size = Vector2(92, 92)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	top.add_child(UiKit.display(_fixed_label(str(b.name).to_upper(), 36, color.lightened(0.2)), 6))
	var role := _fixed_label(str(b.role), 18, Color(pal.text, 0.65))
	role.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(role)

	var track := Track.new()
	track.color = color
	var tiers := _nodes_by_tier(b)
	for t in range(1, TIER_NAMES.size() + 1):
		var dot := 0  # 0 locked, 1 open, 2 can buy, 3 owned
		for n in tiers.get(t, []):
			var s := _state_of(n)
			if int(s.lv) > 0:
				dot = 3
			elif dot < 2 and bool(s.open) and not bool(s.blocked):
				dot = 2 if bool(s.can) else 1
		track.dots.append(dot)
	track.custom_minimum_size = Vector2(0, 30)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(track)

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	if next.is_empty():
		line.add_child(UiKit.amount("check", "Branch complete", GOLD, 21))
	else:
		var nm := _fixed_label("Next: %s" % str(next.name), 21, Color.WHITE if can else Color(pal.text, 0.7))
		line.add_child(nm)
		line.add_child(UiKit.amount("gene", str(int(_state_of(next).cost)), GENE if can else Color(1, 1, 1, 0.5), 21))

	var arrow := MetaShop.Chevron.new()
	arrow.color = color.lightened(0.2)
	arrow.custom_minimum_size = Vector2(26, 40)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(arrow)
	return btn


func _branch_list(b: Dictionary) -> Control:
	var color := GameData.color(b.color)
	var list := Rail.new()
	list.vertical = true
	list.color = color
	list.add_theme_constant_override("separation", 12)
	var tiers := _nodes_by_tier(b)
	for t in range(1, TIER_NAMES.size() + 1):
		var nodes: Array = tiers.get(t, [])
		if nodes.is_empty():
			continue
		if nodes.size() > 1:
			var pair := HBoxContainer.new()
			pair.add_theme_constant_override("separation", 12)
			for n in nodes:
				var c := _card_tall(n, b)
				c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pair.add_child(c)
			list.add_child(pair)
		else:
			list.add_child(_card_list(nodes[0], b, t))
		list.lit.append(Lab.tier_open(cfg, nodes[0], Save.profile.lab))
	return list


# ------------------------------------------------------------------ cards

## Everything a card shows about a node.
func _state_of(n: Dictionary) -> Dictionary:
	var owned: Dictionary = Save.profile.lab
	var lv := Lab.level(owned, n.id)
	var total := Lab.max_level(n)
	var open := Lab.tier_open(cfg, n, owned)
	var blocked := Lab.fork_blocked(cfg, n, owned)
	return {"lv": lv, "total": total, "open": open, "blocked": blocked, "maxed": lv >= total,
		"cost": Lab.next_cost(n, owned), "can": Lab.can_buy(cfg, n, owned, Save.profile.genes)}


## The card button: frame by state, tap opens the popup.
func _card_button(n: Dictionary, b: Dictionary, s: Dictionary, h: float) -> Button:
	var keystone := bool(n.get("keystone", false))
	var color: Color = GOLD if keystone else GameData.color(b.color)
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.custom_minimum_size = Vector2(0, h)
	var bg := Color(color.darkened(0.82), 0.96)  # locked: dim, still its branch
	var border := Color(color, 0.28)
	if int(s.lv) > 0:
		bg = Color(color.darkened(0.62), 0.97)
		border = color
	elif bool(s.open) and not bool(s.blocked):
		bg = Color(0.22, 0.17, 0.4, 0.98)
		border = Color(GENE if bool(s.can) else color, 1.0 if bool(s.can) else 0.85)
	elif keystone:
		border = Color(GOLD, 0.55)
	var sb := UiKit.card(bg, border, 18, 6)
	if keystone or bool(s.maxed) or (bool(s.open) and not bool(s.blocked)):
		sb.set_border_width_all(4)
	var hov: StyleBoxFlat = sb.duplicate()
	hov.bg_color = bg.lightened(0.08)
	hov.border_color = Color(border, 1.0).lightened(0.25)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("focus", sb)
	btn.add_theme_stylebox_override("hover", hov)
	btn.set_meta("nav_id", "lab_%s" % str(n.id))
	UiKit.tip(btn, "%s: %s" % [str(n.name), str(n.get("label", n.get("desc", "")))] + ("" if bool(s.open) else "\nLocked: own something in every lower tier of this branch first."))
	btn.pressed.connect(func() -> void:
		if _scroll != null and _scroll.was_dragged():
			return  # it was a scroll, not a tap
		Sfx.play("click", 0.0)
		_open(n, b))
	UiKit.press_feedback(btn)
	if _first == null and bool(s.can):
		_first = btn
	return btn


func _node_icon(n: Dictionary, b: Dictionary, s: Dictionary, px: float) -> NodeIcon:
	var keystone := bool(n.get("keystone", false))
	var ic := NodeIcon.new()
	ic.key = _icon_key(n, b)
	ic.color = GOLD if keystone else GameData.color(b.color)
	ic.state = 3 if bool(s.maxed) else (2 if int(s.lv) > 0 else (1 if bool(s.open) and not bool(s.blocked) else 0))
	ic.custom_minimum_size = Vector2(px, px)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


func _name_label(n: Dictionary, s: Dictionary, size_px: int) -> Label:
	var dim := not (bool(s.open) or int(s.lv) > 0) or bool(s.blocked)
	var l := UiKit.display(UiKit.label(str(n.name), size_px, Color(1, 1, 1, 0.68) if dim else Color.WHITE), 4)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", -4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Level pips and what it costs next (or MAX / locked).
func _status_row(s: Dictionary, size_px: int) -> Control:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if int(s.total) > 1:
		var pips := Pips.new()
		pips.have = int(s.lv)
		pips.total = int(s.total)
		pips.custom_minimum_size = Vector2(int(s.total) * (size_px * 0.85), size_px * 0.6)
		pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(pips)
	if bool(s.blocked):
		h.add_child(_fixed_label("OTHER PICKED", size_px - 3, Color(1, 1, 1, 0.35)))
	elif bool(s.maxed):
		h.add_child(UiKit.amount("check", "MAX" if int(s.total) > 1 else "OWNED", GOLD, size_px))
	elif not bool(s.open):
		h.add_child(UiKit.amount("lock", str(int(s.cost)), Color(1, 1, 1, 0.35), size_px))
	else:
		h.add_child(UiKit.amount("gene", str(int(s.cost)), GENE if bool(s.can) else Color(1, 1, 1, 0.5), size_px))
	return h


func _fill(btn: Button, box: BoxContainer) -> void:
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 8.0
	box.offset_right = -8.0
	box.offset_top = 4.0
	box.offset_bottom = -4.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(box)
	# A Button doesn't grow with its children: follow the content (wrapped text).
	var base := btn.custom_minimum_size.y
	box.minimum_size_changed.connect(func() -> void:
		var want := maxf(base, box.get_combined_minimum_size().y + 14.0)
		if not is_equal_approx(want, btn.custom_minimum_size.y):
			btn.custom_minimum_size.y = want)


## Desktop card: stacked (a fork's two halves: side by side, smaller).
func _card_wide(n: Dictionary, b: Dictionary, half: bool) -> Button:
	var s := _state_of(n)
	var btn := _card_button(n, b, s, 72.0 if half else 150.0)
	if half:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 3)
		_fill(btn, h)
		h.offset_left = 6.0
		h.offset_right = -4.0
		h.add_child(_node_icon(n, b, s, 32.0))
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(v)
		var nl := _name_label(n, s, 15)
		nl.autowrap_mode = TextServer.AUTOWRAP_OFF
		v.add_child(nl)
		v.add_child(_status_row(s, 16))
	else:
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 4)
		_fill(btn, v)
		v.add_child(_node_icon(n, b, s, 62.0))
		v.add_child(_name_label(n, s, 18))
		v.add_child(_status_row(s, 17))
	return btn


## Phone: one wide card per tier with what the next level does.
func _card_list(n: Dictionary, b: Dictionary, tier: int) -> Button:
	var s := _state_of(n)
	var btn := _card_button(n, b, s, 96.0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	_fill(btn, h)
	h.add_child(_node_icon(n, b, s, 62.0))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var name := _name_label(n, s, 22)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(name)
	var lv := int(s.lv)
	var effect := _fx_text(n, lv if bool(s.maxed) else lv + 1)
	if n.has("ability"):
		effect = str(cfg.abilities[n.ability].name) + " ability. " + effect
	elif tier == 6:
		effect = "Keystone. " + effect
	var e := UiKit.label(effect, 16, Color(pal.text, 0.75 if (bool(s.open) or lv > 0) else 0.4))
	e.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	e.custom_minimum_size.x = 370
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(e)
	var st := _status_row(s, 20)
	st.custom_minimum_size.x = 120
	h.add_child(st)
	return btn


## Phone fork: two cards side by side.
func _card_tall(n: Dictionary, b: Dictionary) -> Button:
	var s := _state_of(n)
	var btn := _card_button(n, b, s, 186.0)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	_fill(btn, v)
	v.add_child(_node_icon(n, b, s, 48.0))
	v.add_child(_name_label(n, s, 21))
	var e := UiKit.label(_fx_text(n, maxi(int(s.lv), 1)), 16, Color(pal.text, 0.75 if bool(s.open) and not bool(s.blocked) else 0.4))
	e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	e.custom_minimum_size.x = 290
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(e)
	v.add_child(_status_row(s, 20))
	return btn


# ------------------------------------------------------------------ popup

func _open(n: Dictionary, b: Dictionary) -> void:
	_close_popup()
	_node = n
	_popup = Control.new()
	_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	popup_layer.add_child(_popup)
	KeyNav.register(_popup, func() -> void: _close_popup(true))  # keys stay in the popup; Back closes it
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			_close_popup(true))
	_popup.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(center)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size = Vector2(600, 0)
	var sb := UiKit._box(MetaShop.PANEL_BG, 30, 28)
	sb.set_border_width_all(4)
	sb.border_color = Color(pal.ui_accent if n.get("keystone", false) else GameData.color(b.color), 0.85)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 18
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	_popup_body = VBoxContainer.new()
	_popup_body.add_theme_constant_override("separation", 14)
	panel.add_child(_popup_body)
	_burst = MetaShop.Burst.new()
	_burst.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(_burst)
	_fill_popup(-1)
	dim.modulate.a = 0.0
	dim.create_tween().tween_property(dim, "modulate:a", 1.0, 0.15)
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.85, 0.85)
	panel.resized.connect(func() -> void: panel.pivot_offset = panel.size / 2.0)
	var tw := panel.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.15)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.28)


func _fill_popup(flash: int) -> void:
	var n := _node
	var b := Lab.branch_of(cfg, n.id)
	var owned: Dictionary = Save.profile.lab
	var body := _popup_body
	UiKit.clear(body)
	var lv := Lab.level(owned, n.id)
	var total := Lab.max_level(n)
	var cost := Lab.next_cost(n, owned)
	var maxed := cost < 0
	var keystone := bool(n.get("keystone", false))
	var col: Color = pal.ui_accent if keystone else GameData.color(b.color)
	var top := HBoxContainer.new()
	top.add_child(_genes_pill())
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	var x := UiKit.button("X", func() -> void: _close_popup(true), 64)
	x.custom_minimum_size = Vector2(64, 64)
	x.focus_mode = Control.FOCUS_NONE
	top.add_child(x)
	body.add_child(top)
	var halo := MetaShop.Halo.new()
	halo.name = "Halo"
	halo.color = col
	var low := UiKit.wide and n.has("ability")  # its long text made the popup taller than a desktop screen
	halo.custom_minimum_size = Vector2(0, 118 if low else 190)
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var px := 96.0 if low else 132.0
	var ic := UpgradeIcon.make(_icon_key(n, b), col, int(px))
	ic.name = "Icon"
	ic.set_anchors_preset(Control.PRESET_CENTER)
	ic.position = Vector2(-px, -px) / 2.0
	ic.size = Vector2(px, px)
	ic.pivot_offset = ic.size / 2.0
	halo.add_child(ic)
	body.add_child(halo)
	var kind := "KEYSTONE" if keystone else ("FORK: PICK ONE" if n.has("fork") else ("ABILITY" if n.has("ability") else str(b.name).to_upper()))
	var chip := UiKit.chip(kind, col, Color(0.1, 0.06, 0.15), 18)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(chip)
	body.add_child(UiKit.label(n.name, 42, Color.WHITE))
	if n.has("ability"):
		body.add_child(UiKit.label(str(cfg.abilities[n.ability].desc), 21, Color(pal.text, 0.75)))
	if total > 1:
		var bar := MetaShop.TierBar.new()
		bar.have = lv
		bar.total = total
		bar.color = col
		bar.flash_index = flash
		bar.custom_minimum_size = Vector2(0, 24)
		body.add_child(bar)
		var fx := HBoxContainer.new()
		fx.name = "Effect"
		fx.add_theme_constant_override("separation", 10)
		if maxed:
			fx.add_child(_effect_box("YOUR BONUS", _fx_text(n, lv), pal.ui_accent, true))
		else:
			fx.add_child(_effect_box("NOW", _fx_text(n, lv), Color.WHITE if lv > 0 or int(AbilitiesScreen.free_levels.get(str(n.get("ability", "")), 0)) > 0 else Color(1, 1, 1, 0.45), false))
			var arrow := MetaShop.Chevron.new()
			arrow.color = GENE
			arrow.custom_minimum_size = Vector2(28, 0)
			fx.add_child(arrow)
			fx.add_child(_effect_box("NEXT", _fx_text(n, lv + 1), GENE, true))
		body.add_child(fx)
	else:
		var fx := _effect_box("TAKEN" if lv > 0 else "EFFECT", Lab.effect_text(n, 1), pal.ui_accent if lv > 0 else Color.WHITE, lv > 0)
		fx.name = "Effect"
		body.add_child(fx)
	# Why it can't be bought, or the big button.
	if maxed:
		var done := UiKit.label("TAKEN" if total == 1 else "MAXED", 44, pal.ui_accent)
		done.custom_minimum_size = Vector2(0, 110)
		done.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		body.add_child(done)
	elif Lab.fork_blocked(cfg, n, owned):
		body.add_child(_reason("You took the other side of this fork. RESPEC to switch."))
	elif not Lab.tier_open(cfg, n, owned):
		body.add_child(_reason("Locked: buy a node in every row above it first."))
	else:
		body.add_child(_buy_button(cost, Save.profile.genes >= cost))


func _reason(text: String) -> Control:
	var l := UiKit.label(text, 24, Color("#ff9a9a"))
	l.custom_minimum_size = Vector2(0, 110)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _effect_box(caption: String, value: String, value_col: Color, highlight: bool) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit._box(Color(1, 1, 1, 0.06), 16, 12)
	if highlight:
		sb.set_border_width_all(2)
		sb.border_color = Color(value_col, 0.6)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(UiKit.label(caption, 18, Color(pal.text, 0.55)))
	v.add_child(UiKit.label(value, 26, value_col))
	p.add_child(v)
	return p


func _buy_button(cost: int, can_buy: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 128)
	b.focus_mode = Control.FOCUS_NONE
	var face := GENE if can_buy else MetaShop.GREY
	var edge := GENE_DARK if can_buy else MetaShop.GREY_DARK
	UiKit.style_button(b, "positive", 0, face)
	b.add_theme_stylebox_override("disabled", UiKit.gloss(face))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_bottom = -10
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := _fixed_label("EVOLVE", 44, Color.WHITE if can_buy else Color(1, 1, 1, 0.55))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_constant_override("outline_size", 8 if can_buy else 0)
	t.add_theme_color_override("font_outline_color", GENE_DARK.darkened(0.3))
	v.add_child(t)
	var price := HBoxContainer.new()
	price.alignment = BoxContainer.ALIGNMENT_CENTER
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.add_theme_constant_override("separation", 6)
	if can_buy:
		price.add_child(UpgradeIcon.make("gene", Color.WHITE, 32))
		price.add_child(_fixed_label("%d Gene%s" % [cost, "" if cost == 1 else "s"], 26, Color.WHITE))
	else:
		price.add_child(_fixed_label("Need %d more Genes" % (cost - Save.profile.genes), 24, Color("#ff9a9a")))
	v.add_child(price)
	b.add_child(v)
	b.pressed.connect(_try_buy.bind(b))
	return b


func _try_buy(b: Button) -> void:
	if _popup_body == null:
		return  # the popup is fading out: its button must not spend anything (B-031)
	var n := _node
	var before := Save.profile.genes
	if Save.profile.buy_lab(cfg, n, Save.now()) <= 0:
		Sfx.play("deny", 0.0)
		Sfx.vibrate(25)
		if b.has_meta("shaking"):
			return  # (a second shake would start off-centre and leave the button there)
		b.set_meta("shaking", true)
		var x0 := b.position.x
		var tw := b.create_tween()
		for dx in [14.0, -12.0, 8.0, -5.0, 0.0]:
			tw.tween_property(b, "position:x", x0 + dx, 0.05)
		tw.tween_callback(b.remove_meta.bind("shaking"))
		return
	Save.write()
	var lv := Lab.level(Save.profile.lab, n.id)
	var big: bool = n.get("keystone", false) or n.has("fork") or lv >= Lab.max_level(n)
	Analytics.event("lab_buy", {"id": n.id, "level": lv})
	if n.has("ability") and Save.profile.equipped_ability(cfg) == "":
		Save.profile.equip_ability(cfg, str(n.ability))  # the first ability you unlock is equipped
		Save.write()
	Sfx.play("evolve" if big else "upgrade", 0.0, 1.0 + 0.04 * lv)
	Sfx.vibrate(120 if big else 35)
	_fill_popup(lv - 1)
	_set_genes_text(Save.profile.genes)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_popup) or _popup_body == null:
		return
	var halo := _popup_body.get_node_or_null("Halo") as MetaShop.Halo
	if halo == null:
		return
	halo.boost = 1.0
	var ic: Control = halo.get_node("Icon")
	ic.scale = Vector2(1.35, 1.35)
	ic.create_tween().tween_property(ic, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var at := halo.global_position + halo.size / 2.0 - _burst.global_position
	_burst.emit(at, pal.ui_accent if n.get("keystone", false) else GENE, 50 if big else 26, 1.7 if big else 1.0)
	if before != Save.profile.genes and n.get("keystone", false):
		_stamp("KEYSTONE!")


func _stamp(text: String) -> void:
	var l := UiKit.label(text, 76, pal.ui_accent)
	l.add_theme_constant_override("outline_size", 16)
	l.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.02))
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.size = Vector2(600, 120)
	l.position = Vector2(-300, -260)
	l.pivot_offset = l.size / 2.0
	l.rotation = -0.12
	l.scale = Vector2(2.2, 2.2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


## The popup lives on the menu layer, outside this screen: when the screen
## is freed (e.g. the cheat menu returns to the home menu), its popup must go
## too, or it floats over the menu and its buttons call into a freed screen (QA Q2).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_popup):
		_popup.queue_free()


func _close_popup(refresh: bool = false) -> void:
	if _popup == null:
		return
	var p := _popup
	_popup = null
	_popup_body = null
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in p.get_children():
		if c is Control:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 0.0, 0.12)
	tw.tween_callback(p.queue_free)
	if refresh and is_inside_tree():
		_build(false)


# ------------------------------------------------------------------ respec

func _respec_text() -> String:
	return "RESPEC  (%d gold)" % int(cfg.get("respec_gold", 0))


## Two taps: the first arms it ("tap again"), the second refunds every Gene.
func _respec(b: Button) -> void:
	if Lab.spent(cfg, Save.profile.lab) <= 0:
		Sfx.play("deny", 0.0)
		b.text = "Nothing to reset"
		return
	if not _respec_armed:
		_respec_armed = true
		b.text = "%s again to reset" % _tap()
		Sfx.play("click", 0.0)
		return
	_respec_armed = false
	var back := Save.profile.respec_lab(cfg, Save.now())
	if back < 0:
		Sfx.play("deny", 0.0)
		b.text = "Need %d gold" % int(cfg.get("respec_gold", 0))
		return
	Save.write()
	Analytics.event("lab_respec", {"genes": back})
	Sfx.play("upgrade", 0.0)
	b.text = "+%d Genes back" % back
	_set_genes_text(Save.profile.genes)
	_build(true)


# ------------------------------------------------------------------ genes

func _genes_pill() -> Control:
	var pill := PanelContainer.new()
	var sb := UiKit._box(Color(0.04, 0.1, 0.08, 0.9), 26, 14)
	sb.set_border_width_all(2)
	sb.border_color = Color(GENE, 0.7)
	pill.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(UpgradeIcon.make("gene", GENE, 36))
	var amount := UiKit.display(_fixed_label(str(Save.profile.genes), 28, GENE))
	h.add_child(amount)
	pill.add_child(h)
	_genes_labels.append(amount)
	return pill


## W7: says exactly where the next Genes come from (an empty balance says how to fill it).
func _genes_hint() -> String:
	if stage_genes:  # (a phone opens on the branches, not the nodes)
		return "Genes: clear a new stage, kill bosses, win side modes. %s a %s." % [_tap(), "node" if UiKit.wide else "branch"]
	if not UiKit.motion:
		return "Win Virulence levels to earn Genes. %s a node." % _tap()
	var g: Dictionary = cfg.get("genes", {})
	var fc: Array = g.get("first_clear", [])
	var nv := clampi(int(Save.profile.flat().get("best_virulence", 0)) + 1, 1, maxi(fc.size(), 1))
	var how := "Genes: win Virulence %d for the first time (+%d)" % [nv, int(fc[nv - 1]) if nv <= fc.size() else 0]
	how += ", win again (+%d), or on a loss from Virulence %d, +%d per minute survived." % [int(g.get("repeat_win", 0)), int(g.get("per_minute_from_v", 0)), int(g.get("per_minute", 0))]
	if int(g.get("boss_kill", 0)) > 0:  # W9 overhaul Lab
		how += " Mother Cell kill: +%d." % int(g.boss_kill)
	return how + ((" Then %s a node." % _tap().to_lower()) if Save.profile.genes <= 0 else (" %s a node." % _tap()))


func _set_genes_text(v: int) -> void:
	var live: Array[Label] = []
	for l in _genes_labels:
		if is_instance_valid(l):
			UiKit.roll_to(l, v)  # W7: counts to the new balance (sets it outside the overhaul)
			live.append(l)
	_genes_labels = live


# ---------------------------------------------------------------- helpers

## Stat nodes reuse the shop glyph for their stat; forks and keystones use
## their own "icon" or the branch's.
func _icon_key(n: Dictionary, b: Dictionary) -> String:
	if n.has("icon"):
		return str(n.icon)
	if n.has("ability"):
		return str(n.ability)
	if n.get("keystone", false):
		return "keystone"
	var k: String = n.effects.keys()[0]
	if IconArt.META_KEYS.has(k) and not n.has("fork"):
		return IconArt.META_KEYS[k]
	return str(b.get("icon", "lab"))


func _fx_text(n: Dictionary, lv: int) -> String:
	return Lab.ability_text(cfg, str(n.ability), lv + int(AbilitiesScreen.free_levels.get(str(n.ability), 0))) if n.has("ability") else Lab.effect_text(n, lv)


func _fixed_label(text: String, px: int, col: Color) -> Label:
	var l := UiKit.label(text, px, col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------------------------------------------------------- widgets

## The links between a branch's tiers, drawn behind the cards (lit once the
## next tier is open).
class Rail:
	extends BoxContainer
	var color := Color.WHITE
	var lit: Array = []

	func _init() -> void:
		sort_children.connect(queue_redraw)

	func _draw() -> void:
		for i in range(1, get_child_count()):
			var a := (get_child(i - 1) as Control).get_rect()
			var b := (get_child(i) as Control).get_rect()
			var on: bool = i < lit.size() and lit[i]
			var c := Color(color, 0.95) if on else Color(color, 0.4)
			if vertical:
				draw_line(Vector2(size.x / 2.0, a.end.y), Vector2(size.x / 2.0, b.position.y), c, 6.0)
			else:
				draw_line(Vector2(a.end.x, size.y / 2.0), Vector2(b.position.x, size.y / 2.0), c, 6.0)


## A branch's seven tiers as linked dots (the phone overview). dots: 0 locked,
## 1 open, 2 can be bought now, 3 owned. The keystone's dot is gold.
class Track:
	extends Control
	var color := Color.WHITE
	var dots: Array = []

	func _draw() -> void:
		var n := dots.size()
		if n < 2:
			return
		var step := minf((size.x - 28.0) / (n - 1), 52.0)
		var y := size.y / 2.0
		for i in n:
			var at := Vector2(14.0 + i * step, y)
			var key: Color = GOLD if i == n - 2 else color
			if i < n - 1:
				draw_line(at, at + Vector2(step, 0), Color(color, 0.85 if int(dots[i + 1]) == 3 else 0.28), 5.0)
			match int(dots[i]):
				3:
					draw_circle(at, 12.0, key)
				2:
					draw_circle(at, 12.0, Color("#140a24"))
					draw_arc(at, 11.0, 0.0, TAU, 24, GENE, 4.0, true)
					draw_circle(at, 4.0, GENE)
				1:
					draw_circle(at, 11.0, Color("#140a24"))
					draw_arc(at, 10.0, 0.0, TAU, 24, Color(key, 0.9), 3.0, true)
				_:
					draw_circle(at, 9.0, Color(key.darkened(0.55), 1.0))


## Level pips: filled = owned.
class Pips:
	extends Control
	var have := 0
	var total := 3

	func _draw() -> void:
		var w := size.x / total
		for i in total:
			var r := Rect2(i * w + 1.0, 0, w - 4.0, size.y)
			draw_style_box(UiKit._box(GENE if i < have else Color(1, 1, 1, 0.16), int(size.y / 2.0), 0), r)


## A node: icon disc with a state ring. state 0 locked, 1 open, 2 owned, 3 maxed.
class NodeIcon:
	extends Control
	var key := ""
	var color := Color.WHITE
	var state := 0

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		var col := color if state >= 1 else color.lerp(Color(0.55, 0.52, 0.66), 0.45)
		if state >= 2:
			draw_circle(c, r + 2.0, Color(col, 0.3))
		IconArt.draw(self, key, c, r * 2.0, col if state >= 1 else Color(col, 0.85))
		if state == 0:
			draw_circle(c, r, Color(0.05, 0.03, 0.1, 0.22))


static func _tap() -> String:
	return "Click" if UiKit.hover else "Tap"
