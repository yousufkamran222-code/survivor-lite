class_name ArsenalScreen
extends VBoxContainer
## ARSENAL as a loadout (crazygamesv3 W4; first version crazygamesv2 V3).
## Top: the deck as `slots` big slots; slot 1 is the START weapon. Below: every
## weapon as a tile (owned, BUY price, or locked with its challenge). Beside
## it (desktop) or under it (phone): the picked weapon's details, its
## evolution path and its actions.
## - Click an owned weapon: it goes into the first free slot; with a full deck
##   it is "held" and the next slot you click swaps it in.
## - Drag a tile onto a slot, or a slot onto another slot (slot 1 = START).
## - The x on a slot takes that weapon out (one always stays).
## Rules live in Arsenal; main.gd only creates this node.

var data: Dictionary
var pal: Dictionary
var on_back: Callable
var on_gold: Callable  # refreshes the menu gold after a purchase
var slots := 4
var _sel := ""  # weapon shown in the detail panel
var _held := ""  # weapon waiting for a slot (full deck)
var _slot_row: HBoxContainer
var _grid: GridContainer
var _detail: VBoxContainer
var _count: Label
var _hint: Label


func setup(game_data: Dictionary, palette: Dictionary, back: Callable, gold_changed: Callable = Callable()) -> void:
	data = game_data
	pal = palette
	on_back = back
	on_gold = gold_changed
	slots = int(data.balance.upgrades.max_weapons)
	var wide := UiKit.wide
	custom_minimum_size = Vector2(1240 if wide else 640, 0)
	add_theme_constant_override("separation", 12)
	var top := HBoxContainer.new()
	var title := UiKit.label("ARSENAL", 50, pal.ui_accent)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_count = UiKit.label("", 26, Color.WHITE)
	_count.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(_count)
	add_child(top)
	_slot_row = HBoxContainer.new()
	_slot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_slot_row.add_theme_constant_override("separation", 14)
	add_child(_slot_row)
	_hint = UiKit.label("", 20, Color(pal.text, 0.65))
	add_child(_hint)
	var body: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	body.add_theme_constant_override("separation", 24 if wide else 12)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(body)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(_grid)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560 if wide else 640, 0 if wide else 250)
	var sb := UiKit._box(MetaShop.PANEL_BG, 26, 20)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.12)
	panel.add_theme_stylebox_override("panel", sb)
	body.add_child(panel)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 10)
	panel.add_child(_detail)
	add_child(UiKit.button("BACK", func() -> void: on_back.call(), 84))
	_sel = _deck()[0]
	_build(true)


func _start() -> String:
	return str(data.balance.start_weapon)


func _deck() -> Array:
	return Arsenal.deck(data.upgrades, Save.profile, _start(), slots)


func _evolution(id: String) -> Dictionary:
	for ev in data.evolutions:
		if ev.weapon == id:
			return ev
	return {}


func _build(animate: bool) -> void:
	var deck := _deck()
	if _held != "" and deck.has(_held):
		_held = ""
	_count.text = "%d/%d equipped" % [deck.size(), slots]
	UiKit.clear(_slot_row)
	for i in slots:
		var s := _slot(i, deck)
		_slot_row.add_child(s)
		if animate:
			UiKit.fade_in(s, 0.04 * i)
	UiKit.clear(_grid)
	var k := 0
	for u in Arsenal.weapons(data.upgrades):
		var t := _tile(u, deck)
		_grid.add_child(t)
		if animate:
			UiKit.fade_in(t, 0.15 + 0.03 * k)
		k += 1
	if _held != "":
		_hint.text = "Click a slot to swap in %s" % str(Arsenal.def_of(data.upgrades, _held).name)
		_hint.add_theme_color_override("font_color", pal.ui_accent)
	else:
		_hint.text = "%s a weapon to equip it, or drag it onto a slot. Slot 1 is the one you start with." % ("Click" if UiKit.hover else "Tap")
		_hint.add_theme_color_override("font_color", Color(pal.text, 0.65))
	_fill_detail(deck)


# ------------------------------------------------------------------ slots

func _slot(i: int, deck: Array) -> Button:
	var id: String = deck[i] if i < deck.size() else ""
	var b := Slot.new()
	b.screen = self
	b.index = i
	b.weapon = id
	var sw := 170.0 if UiKit.wide else 148.0  # phone: 4 slots fit 720 px
	b.custom_minimum_size = Vector2(sw, 150)
	b.set_meta("nav_id", "slot_%d" % i)
	var col := IconArt.color_for(Arsenal.def_of(data.upgrades, id)) if id != "" else Color(1, 1, 1, 0.3)
	var chosen := id != "" and id == _sel
	var sb := UiKit.card(Color("#2c2052") if id != "" else Color("#191230"), col if id != "" else Color(1, 1, 1, 0.12), 22, 10)
	sb.set_border_width_all(5 if chosen else (3 if id != "" else 2))
	if _held != "":
		sb.border_color = pal.ui_accent  # waiting for a slot: every slot lights up
	var sbh := sb.duplicate()
	sbh.bg_color = sb.bg_color.lightened(0.08)
	for st in ["normal", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	UiKit.press_feedback(b)
	b.pressed.connect(func() -> void: _on_slot(i, id))
	if i == 0:
		KeyNav.first(b)  # keyboard: the ring starts on the START slot
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	if id == "":
		var e := UiKit.label("+", 54, Color(1, 1, 1, 0.3))
		e.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(e)
		var el := UiKit.label("EMPTY", 18, Color(1, 1, 1, 0.35))
		el.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(el)
	else:
		var ic := UpgradeIcon.make(id, col, 72)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(ic)
		var nm := UiKit.label(str(Arsenal.def_of(data.upgrades, id).name), 20, Color.WHITE)
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.add_theme_font_override("font", UiKit.display_font())
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(nm)
		if deck.size() > 1:  # the x takes it out (one weapon always stays)
			var x := Button.new()
			x.text = "x"
			x.custom_minimum_size = Vector2(36, 36)
			x.position = Vector2(sw - 42, 6)
			x.add_theme_font_size_override("font_size", 20)
			x.set_meta("nav_id", "slot_x_%d" % i)
			UiKit.style_button(x, "danger")
			x.pressed.connect(func() -> void:
				if Arsenal.toggle(data.upgrades, Save.profile, id, _start(), slots):
					_saved("arsenal_equip", id))
			b.add_child(x)
	if i == 0:
		var start := UiKit.chip("START", pal.ui_accent, Color(0.1, 0.06, 0.15), 15)
		start.mouse_filter = Control.MOUSE_FILTER_IGNORE
		start.position = Vector2(8, 8)
		b.add_child(start)
	return b


func _on_slot(i: int, id: String) -> void:
	if _held != "":
		var w := _held
		_held = ""
		if Arsenal.place(data.upgrades, Save.profile, w, i, _start(), slots):
			_sel = w
			_saved("arsenal_equip", w)
			return
	if id != "":
		_sel = id
		Sfx.play("click", 0.0)
	else:
		Sfx.play("deny", 0.0)
	_build(false)


## A drop on slot `i` (from a tile or another slot).
func dropped(id: String, i: int) -> void:
	_held = ""
	if Arsenal.place(data.upgrades, Save.profile, id, i, _start(), slots):
		_sel = id
		_saved("arsenal_equip", id)
	else:
		_build(false)


# ------------------------------------------------------------------ tiles

func _tile(u: Dictionary, deck: Array) -> Button:
	var id: String = u.id
	var st := Arsenal.status(data.upgrades, Save.profile, id)
	var owned := st == "owned"
	var on := deck.has(id)
	var col := IconArt.color_for(u)
	var b := Tile.new()
	b.weapon = id if owned else ""
	b.custom_minimum_size = Vector2(150, 156)
	b.set_meta("nav_id", "tile_" + id)
	var bg := Color("#2c2052") if owned else Color("#1d1636")
	var border := col if (on or id == _sel) else Color(col, 0.3 if owned else 0.12)
	if id == _held:
		border = pal.ui_accent
	var sb := UiKit.card(bg, border, 20, 8)
	sb.set_border_width_all(5 if id == _sel else (3 if on else 2))
	var sbh := sb.duplicate()
	sbh.bg_color = bg.lightened(0.08)
	for s in ["normal", "focus"]:
		b.add_theme_stylebox_override(s, sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	UiKit.press_feedback(b)
	if UiKit.hover:
		UiKit.hover_feedback(b)
	b.pressed.connect(func() -> void: _on_tile(id))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic := UpgradeIcon.make(id if st != "locked" else "lock", col if owned else Color(0.55, 0.5, 0.7), 64)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var nm := UiKit.label(str(u.name), 18, Color.WHITE if owned else Color(1, 1, 1, 0.55))
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.add_theme_font_override("font", UiKit.display_font())
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(nm)
	var line := ""
	var lc := Color(1, 1, 1, 0.5)
	match st:
		"owned":
			line = "EQUIPPED" if on else "OWNED"
			lc = col if on else Color(1, 1, 1, 0.5)
		"buyable":
			line = "BUY  %d" % Arsenal.price(data.upgrades, id)
			lc = pal.ui_accent if Save.gold >= Arsenal.price(data.upgrades, id) else Color("#ff9a9a")
		"locked":
			var pr := Arsenal.progress(data.upgrades, Save.profile, id)
			line = "LOCKED  %d/%d" % [mini(pr[0], pr[1]), pr[1]]
			lc = Color("#ff9a9a")
	var sl := UiKit.label(line, 15, lc)
	sl.add_theme_font_override("font", UiKit.display_font())
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sl)
	return b


func _on_tile(id: String) -> void:
	_sel = id
	var deck := _deck()
	if Arsenal.status(data.upgrades, Save.profile, id) == "owned" and not deck.has(id):
		if deck.size() < slots:
			if Arsenal.toggle(data.upgrades, Save.profile, id, _start(), slots):
				_saved("arsenal_equip", id)
				return
		else:
			_held = "" if _held == id else id  # full: pick it up, the next slot click swaps it in
			Sfx.play("click", 0.0, 1.3)
			_build(false)
			return
	_held = ""
	Sfx.play("click", 0.0)
	_build(false)


# ------------------------------------------------------------------ detail

func _fill_detail(deck: Array) -> void:
	UiKit.clear(_detail)
	var id := _sel
	var u := Arsenal.def_of(data.upgrades, id)
	if u.is_empty():
		return
	var st := Arsenal.status(data.upgrades, Save.profile, id)
	var col := IconArt.color_for(u)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var ic := UpgradeIcon.make(id, col if st == "owned" else Color(0.55, 0.5, 0.7), 88)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ic)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	var nm := UiKit.display(UiKit.label(str(u.name).to_upper(), 38, Color.WHITE), 8)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hv.add_child(nm)
	var desc := UiKit.label(str(u.desc[0]), 19, Color(1, 1, 1, 0.8))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hv.add_child(desc)
	head.add_child(hv)
	_detail.add_child(head)
	var ev := _evolution(id)
	if not ev.is_empty():
		_detail.add_child(_evo_path(id, col, ev))
	_detail.add_child(_actions(id, st, deck))
	var tip := UiKit.label(_tip(deck), 17, Color(pal.text, 0.55))
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_detail.add_child(tip)


## weapon (max) [+ partner] -> evolved weapon, as icons.
func _evo_path(id: String, col: Color, ev: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var ecol := GameData.color(ev.color)
	row.add_child(_path_step(UpgradeIcon.make(id, col, 52), "MAX"))
	if str(ev.requires) != "":
		row.add_child(_arrow("+"))
		var partner := Arsenal.def_of(data.upgrades, str(ev.requires))
		var pname := str(ev.requires)
		for x in data.upgrades:
			if x.id == ev.requires:
				pname = str(x.name)
				partner = x
		row.add_child(_path_step(UpgradeIcon.make(str(ev.requires), IconArt.color_for(partner), 52), pname.to_upper()))
	row.add_child(_arrow(">"))
	row.add_child(_path_step(UpgradeIcon.make(id, ecol, 64, true), str(ev.name).to_upper(), ecol))
	return row


func _path_step(ic: Control, text: String, c: Color = Color(1, 1, 1, 0.6)) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var l := UiKit.label(text, 14, c)
	l.add_theme_font_override("font", UiKit.display_font())
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(l)
	return v


func _arrow(t: String) -> Label:
	var l := UiKit.label(t, 34, Color(1, 1, 1, 0.5))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _actions(id: String, st: String, deck: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	match st:
		"owned":
			if deck.has(id):
				if deck[0] != id:
					row.add_child(_btn("MAKE START", "primary", func() -> void:
						if Arsenal.place(data.upgrades, Save.profile, id, 0, _start(), slots):
							_saved("arsenal_start", id)))
				if deck.size() > 1:
					row.add_child(_btn("REMOVE", "secondary", func() -> void:
						if Arsenal.toggle(data.upgrades, Save.profile, id, _start(), slots):
							_saved("arsenal_equip", id)))
				if row.get_child_count() == 0:
					row.add_child(_note("Your starting weapon. Equip more below.", Color(pal.text, 0.6)))
			elif deck.size() < slots:
				row.add_child(_btn("EQUIP", "positive", func() -> void: _on_tile(id)))
			else:
				row.add_child(_btn("SWAP IN", "positive", func() -> void:
					_held = id
					_build(false)))
		"buyable":
			var price := Arsenal.price(data.upgrades, id)
			var b := _btn("BUY  %d gold" % price, "primary", func() -> void:
				if Arsenal.buy(data.upgrades, Save.profile, id, slots, Save.now()):
					Sfx.play("upgrade", 0.0)
					Sfx.vibrate(60)
					if on_gold.is_valid():
						on_gold.call()
					_saved("arsenal_buy", id)
				else:
					Sfx.play("deny", 0.0))
			b.disabled = Save.gold < price
			row.add_child(b)
			if Save.gold < price:
				row.add_child(_note("Need %d more gold" % (price - Save.gold), Color("#ff9a9a")))
		"locked":
			var pr := Arsenal.progress(data.upgrades, Save.profile, id)
			var a: Dictionary = Arsenal.def_of(data.upgrades, id).get("arsenal", {})
			row.add_child(_note("%s  (%d/%d), then %d gold" % [str(a.get("text", "Locked")), mini(pr[0], pr[1]), pr[1], Arsenal.price(data.upgrades, id)], Color("#ff9a9a")))
	return row


func _tip(deck: Array) -> String:
	var n := deck.size()
	if n < slots:
		return "%d weapon%s in your deck: each level-up is more likely to offer one of them, so you evolve sooner." % [n, "" if n == 1 else "s"]
	return "Tip: fewer weapons in the deck means faster evolutions."


func _btn(text: String, kind: String, f: Callable) -> Button:
	var b := UiKit.button(text, f, 64, kind)
	b.add_theme_font_size_override("font_size", 24)
	b.custom_minimum_size.x = 190
	b.set_meta("nav_id", "ars_" + text.to_lower())
	return b


func _note(text: String, c: Color) -> Label:
	var l := UiKit.label(text, 19, c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _saved(event: String, id: String) -> void:
	Save.write()
	Sfx.play("upgrade", 0.0)
	Sfx.vibrate(35)
	Analytics.event(event, {"id": id, "deck": ",".join(_deck())})
	_build(false)


# ------------------------------------------------------------- drag & drop

## A weapon tile: drag it onto a slot (owned weapons only).
class Tile:
	extends Button
	var weapon := ""

	func _get_drag_data(_at: Vector2) -> Variant:
		if weapon == "":
			return null
		var ic := UpgradeIcon.make(weapon, Color.WHITE, 64)
		set_drag_preview(ic)
		return {"arsenal_weapon": weapon}


## A deck slot: takes a dropped weapon, and can itself be dragged to another slot.
class Slot:
	extends Button
	var screen: ArsenalScreen
	var index := 0
	var weapon := ""

	func _get_drag_data(_at: Vector2) -> Variant:
		if weapon == "":
			return null
		set_drag_preview(UpgradeIcon.make(weapon, Color.WHITE, 64))
		return {"arsenal_weapon": weapon}

	func _can_drop_data(_at: Vector2, d: Variant) -> bool:
		return d is Dictionary and d.has("arsenal_weapon")

	func _drop_data(_at: Vector2, d: Variant) -> void:
		screen.dropped(str(d.arsenal_weapon), index)
