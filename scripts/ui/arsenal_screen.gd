class_name ArsenalScreen
extends VBoxContainer
## ARSENAL as a loadout (crazygamesv3 W4; first version crazygamesv2 V3).
## Top: the deck as `slots` big slots; slot 1 is the START weapon. Below: every
## weapon as a tile (owned, BUY price, or locked with its challenge). Beside
## it (desktop) or under it (phone): the picked weapon's details, its
## evolution path and its actions.
## - Click an owned weapon: it goes into the first free slot; with a full deck
##   it is "held" (a banner with CANCEL, the tile lifts, every slot pulses
##   with SWAP HERE, the slot under the mouse previews the swap) and the next
##   slot you click swaps it in. Right-click, Esc/Backspace or CANCEL drops it.
## - Drag a tile onto a slot, or a slot onto another slot (slot 1 = START);
##   drag a slot onto the weapons below to take it out. While dragging, a
##   card follows the pointer and the slots show what a drop would do.
## - The x on a slot takes that weapon out (one always stays).
## Rules live in Arsenal; main.gd only creates this node.

var data: Dictionary
var pal: Dictionary
var on_back: Callable
var on_gold: Callable  # refreshes the menu gold after a purchase
var slots := 4
var _sel := ""  # weapon shown in the detail panel
var _held := ""  # weapon waiting for a slot (full deck)
var _drag := ""  # weapon being dragged
var _drag_from := -1  # slot it was dragged from, -1 = a tile
var _hover := -1  # slot under the pointer while holding or dragging
var _msg := ""  # what the last change did ("Lash in, Mines out")
var _msg_t := 0.0
var _t := 0.0
var _slot_row: HBoxContainer
var _grid: GridContainer
var _detail: VBoxContainer
var _count: Label
var _hint: HBoxContainer
var _bonus: VBoxContainer  # the deck bonus: a line + one chip per tier, the current one lit
var _bonus_n := -1  # weapons the strip was last drawn for (a change pops the new tier)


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
	_bonus = VBoxContainer.new()
	_bonus.add_theme_constant_override("separation", 6)
	add_child(_bonus)
	_hint = HBoxContainer.new()
	_hint.alignment = BoxContainer.ALIGNMENT_CENTER
	_hint.add_theme_constant_override("separation", 12)
	_hint.custom_minimum_size = Vector2(0, 60)  # same height in every state: nothing jumps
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
	panel.custom_minimum_size = Vector2(560 if wide else 640, 326 if wide else 372)  # fixed height: the page never jumps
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
	var bt := Arsenal.bonus_text(data.balance, Arsenal.bonus_stats(data.balance, deck.size()))
	if bt != "":
		_count.text += "  ·  %s" % bt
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
	_fill_bonus(deck.size())
	_fill_hint()
	_fill_detail(deck)


## The deck bonus (balance.deck_bonus): "DECK BONUS +40% gold" and a chip per
## tier (1, 2, 3, 4 weapons) with what it gives; the tier for the deck as it is
## now is lit, and pops when equipping/unequipping moves you to another tier.
func _fill_bonus(n: int) -> void:
	UiKit.clear(_bonus)
	var bal: Dictionary = data.balance
	var tiers: Array = bal.get("deck_bonus", {}).get("tiers", [])
	if tiers.is_empty():
		return
	var cur := Arsenal.bonus_tier(bal, n)
	var cur_txt := Arsenal.bonus_text(bal, cur.get("stats", {}))
	var gold := Color("#ffd166")
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 10)
	var h1 := UiKit.label("DECK BONUS", 24, gold)
	h1.add_theme_font_override("font", UiKit.display_font())
	h1.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(h1)
	var h2 := UiKit.label(cur_txt if cur_txt != "" else "none (full deck)", 24, Color.WHITE if cur_txt != "" else Color(1, 1, 1, 0.5))
	h2.add_theme_font_override("font", UiKit.display_font())
	h2.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(h2)
	var h3 := UiKit.label("· fewer weapons, bigger bonus", 18, Color(pal.text, 0.6))
	h3.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(h3)
	_bonus.add_child(head)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_bonus.add_child(row)
	var lit: Control = null
	for t in tiers:
		var on: bool = int(t.weapons) == int(cur.get("weapons", -1))
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(150, 0)
		var sb := UiKit._box(Color(gold, 0.22) if on else Color(1, 1, 1, 0.05), 14, 8)
		sb.set_border_width_all(3 if on else 1)
		sb.border_color = gold if on else Color(1, 1, 1, 0.14)
		chip.add_theme_stylebox_override("panel", sb)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		chip.add_child(v)
		var w := int(t.weapons)
		var top := UiKit.label("%d WEAPON%s" % [w, "" if w == 1 else "S"], 16, Color(1, 1, 1, 0.9 if on else 0.45))
		top.autowrap_mode = TextServer.AUTOWRAP_OFF
		v.add_child(top)
		var txt := Arsenal.bonus_text(bal, t.get("stats", {}), "\n")  # one bonus per line
		var val := UiKit.label(txt if txt != "" else "no bonus", 20, gold if on else Color(1, 1, 1, 0.45))
		val.add_theme_font_override("font", UiKit.display_font())
		val.autowrap_mode = TextServer.AUTOWRAP_OFF
		v.add_child(val)
		row.add_child(chip)
		if on:
			lit = chip
	if lit != null and _bonus_n >= 0 and _bonus_n != n:  # moved to another tier: pop it
		lit.pivot_offset = Vector2(75, 30)
		lit.scale = Vector2(1.18, 1.18)
		lit.create_tween().tween_property(lit, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bonus_n = n


## The line under the slots: what to do now (holding: the held weapon + CANCEL;
## dragging: where to drop; after a change: what it did; else how it works).
func _fill_hint() -> void:
	UiKit.clear(_hint)
	var tap := "Click" if UiKit.hover else "Tap"
	if _held != "" or _drag != "":
		var w := _held if _held != "" else _drag
		var u := Arsenal.def_of(data.upgrades, w)
		var ic := UpgradeIcon.make(w, IconArt.color_for(u), 44)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_hint.add_child(ic)
		var t := ""
		if _held != "":
			t = "%s a slot to put %s there" % [tap, str(u.name).to_upper()]
		elif _drag_from >= 0:
			t = "Drop on a slot to move it, or on the weapons below to take it out"
		else:
			t = "Drop %s on a slot" % str(u.name).to_upper()
		var l := UiKit.label(t, 22, pal.ui_accent)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.add_theme_font_override("font", UiKit.display_font())
		_hint.add_child(l)
		if _held != "":
			var c := UiKit.button("CANCEL", func() -> void: cancel_hold(), 46, "secondary")
			c.add_theme_font_size_override("font_size", UiKit.fs(18))
			c.custom_minimum_size.x = 120
			c.set_meta("nav_id", "ars_cancel")
			_hint.add_child(c)
		return
	var l2: Label
	if _msg != "":
		l2 = UiKit.label(_msg, 22, Color("#8ef0a8"))
		l2.add_theme_font_override("font", UiKit.display_font())
	else:
		l2 = UiKit.label("%s a weapon to equip it, or drag it onto a slot. Slot 1 is the one you start with." % tap, 20, Color(pal.text, 0.65))
	l2.autowrap_mode = TextServer.AUTOWRAP_OFF if UiKit.wide else TextServer.AUTOWRAP_WORD_SMART
	l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.add_child(l2)


## Drops a held weapon. True if one was held (Back/Esc then does nothing else).
func cancel_hold() -> bool:
	if _held == "":
		return false
	_held = ""
	_hover = -1
	Sfx.play("click", 0.0, 0.8)
	_build(false)
	return true


## The weapon being placed (held or dragged), or "".
func payload() -> String:
	return _held if _held != "" else _drag


func _process(delta: float) -> void:
	_t += delta
	if _msg_t > 0.0:
		_msg_t -= delta
		if _msg_t <= 0.0:
			_msg = ""
			if payload() == "":
				_fill_hint()
	var pay := payload()
	var hov := -1
	if pay != "" and UiKit.hover:
		var m := get_global_mouse_position()
		for s in _slot_row.get_children():
			if s is Slot and (s as Control).get_global_rect().has_point(m):
				hov = (s as Slot).index
	if hov != _hover:
		_hover = hov
		if hov >= 0:
			Sfx.play("click", 0.0, 1.5)  # a soft tick as the swap preview appears
	for s in _slot_row.get_children():
		if s is Slot:
			(s as Slot).tick(pay, _hover == (s as Slot).index, _t)
	# Placing something: the rest of the grid steps back, the held tile bobs.
	for c in _grid.get_children():
		if c is Tile:
			var tl := c as Tile
			var a := 1.0
			if pay != "":
				a = 1.0 if tl.id == pay else 0.45
				if _drag != "" and tl.id == _drag:
					a = 0.3  # it's in your hand now
				if _drag_from >= 0 and tl.weapon != "":
					a = 0.8  # dropping a slot here takes it out
			tl.modulate.a = lerpf(tl.modulate.a, a, minf(1.0, delta * 14.0)) if tl.modulate.a > 0.05 else tl.modulate.a
			if _held != "" and tl.id == _held:
				tl.pivot_offset = tl.size / 2.0
				var k := 1.06 + 0.02 * sin(_t * 5.0)
				tl.scale = Vector2(k, k)
				tl.rotation = 0.03 * sin(_t * 2.5)
			elif tl.rotation != 0.0:
				tl.rotation = 0.0
				tl.scale = Vector2.ONE


func _input(e: InputEvent) -> void:
	if _held == "" or not is_visible_in_tree():
		return
	var cancel := false
	if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		cancel = true
	elif e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode in [KEY_ESCAPE, KEY_BACKSPACE]:
		cancel = true
	if cancel:
		get_viewport().set_input_as_handled()
		cancel_hold()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		var d: Variant = get_viewport().gui_get_drag_data()
		if d is Dictionary and d.has("arsenal_weapon"):
			_held = ""
			_drag = str(d.arsenal_weapon)
			_drag_from = int(d.get("from_slot", -1))
			Sfx.play("click", 0.0, 1.25)
			for c in _grid.get_children():  # the pressed tile never got its release: unsquash it
				if c is Control:
					(c as Control).scale = Vector2.ONE
			_fill_hint()
	elif what == NOTIFICATION_DRAG_END:
		if _drag == "":
			return
		var ok := get_viewport().gui_is_drag_successful()
		_drag = ""
		_drag_from = -1
		_hover = -1
		if not ok:
			Sfx.play("click", 0.0, 0.7)
			for s in _slot_row.get_children():
				if s is Control:
					(s as Control).scale = Vector2.ONE
			_build(false)


# ------------------------------------------------------------------ slots

func _slot(i: int, deck: Array) -> Button:
	var id: String = deck[i] if i < deck.size() else ""
	var b := Slot.new()
	b.screen = self
	b.index = i
	b.weapon = id
	b.accent = pal.ui_accent
	var sw := 170.0 if UiKit.wide else 148.0  # phone: 4 slots fit 720 px
	b.custom_minimum_size = Vector2(sw, 150)
	b.set_meta("nav_id", "slot_%d" % i)
	var col := IconArt.color_for(Arsenal.def_of(data.upgrades, id)) if id != "" else Color(1, 1, 1, 0.3)
	var chosen := id != "" and id == _sel
	var sb := UiKit.card(Color("#2c2052") if id != "" else Color("#191230"), col if id != "" else Color(1, 1, 1, 0.12), 22, 10)
	sb.set_border_width_all(5 if chosen else (3 if id != "" else 2))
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
	b.content = v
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
		b.name_label = nm
		if deck.size() > 1:  # the x takes it out (one weapon always stays)
			var x := Button.new()
			x.text = "x"
			x.custom_minimum_size = Vector2(36, 36)
			x.position = Vector2(sw - 42, 6)
			x.add_theme_font_size_override("font_size", UiKit.fs(20))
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
	var fx := SlotFx.new()  # drawn over everything: the swap preview
	fx.slot = b
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(fx)
	b.fx = fx
	return b


func _on_slot(i: int, id: String) -> void:
	if _held != "":
		var w := _held
		_held = ""
		_hover = -1
		if _place(w, i):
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
	_drag = ""
	_drag_from = -1
	_hover = -1
	if not _place(id, i):
		_build(false)


## A slot dragged onto the weapon grid: take it out (one always stays).
func dropped_out(id: String) -> void:
	_drag = ""
	_drag_from = -1
	_hover = -1
	if _deck().size() > 1 and Arsenal.toggle(data.upgrades, Save.profile, id, _start(), slots):
		_sel = id
		_say("%s out" % _name(id))
		_saved("arsenal_equip", id)
	else:
		Sfx.play("deny", 0.0)
		_build(false)


## Puts `w` in slot `i`, says what changed and pops the slot. False if nothing moved.
func _place(w: String, i: int) -> bool:
	var before := _deck()
	if not Arsenal.place(data.upgrades, Save.profile, w, i, _start(), slots):
		return false
	var out: String = before[i] if i < before.size() else ""
	var j := before.find(w)
	if out == "" or out == w:
		_say("%s equipped%s" % [_name(w), " as START" if i == 0 else ""])
	elif j >= 0:
		_say("%s and %s swapped" % [_name(w), _name(out)])
	else:
		_say("%s in, %s out" % [_name(w), _name(out)])
	_sel = w
	_saved("arsenal_equip", w)
	_pop_slot(i)
	if j >= 0 and j != i:
		_pop_slot(j)
	return true


func _name(id: String) -> String:
	return str(Arsenal.def_of(data.upgrades, id).get("name", id))


func _say(t: String) -> void:
	_msg = t
	_msg_t = 3.0


## The slot that just changed springs and flashes.
func _pop_slot(i: int) -> void:
	if i >= _slot_row.get_child_count():
		return
	var s := _slot_row.get_child(i) as Slot
	if s == null:
		return
	s.flash = 1.0
	s.pivot_offset = s.custom_minimum_size / 2.0
	s.scale = Vector2(1.16, 1.16)
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ tiles

func _tile(u: Dictionary, deck: Array) -> Button:
	var id: String = u.id
	var st := Arsenal.status(data.upgrades, Save.profile, id)
	var owned := st == "owned"
	var on := deck.has(id)
	var col := IconArt.color_for(u)
	var b := Tile.new()
	b.screen = self
	b.id = id
	b.weapon = id if owned else ""
	b.custom_minimum_size = Vector2(150, 156)
	b.set_meta("nav_id", "tile_" + id)
	var bg := Color("#2c2052") if owned else Color("#1d1636")
	var border := col if (on or id == _sel) else Color(col, 0.3 if owned else 0.12)
	if id == _held:
		border = pal.ui_accent
		bg = bg.lightened(0.1)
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
	UiKit.tip(b, "%s: %s" % [GameData.text(data.balance, str(u.name)), str(u.desc[0]) if u.get("desc") is Array else str(u.get("desc", ""))])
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
	var nm := UiKit.item_name(UiKit.label(str(u.name), 18, Color.WHITE if owned else Color(1, 1, 1, 0.55)))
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
	if id == _held:
		line = "IN HAND"
		lc = pal.ui_accent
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
			_held = ""
			if _place(id, deck.size()):
				return
		else:
			_held = "" if _held == id else id  # full: pick it up, the next slot click swaps it in
			Sfx.play("click", 0.0, 1.3 if _held != "" else 0.8)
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
			elif _held == id:
				row.add_child(_note("Now %s the slot it should replace (above)." % ("click" if UiKit.hover else "tap"), pal.ui_accent))
			else:
				row.add_child(_note("Deck full: %s this weapon, then the slot to replace. Or drag it onto a slot." % ("click" if UiKit.hover else "tap"), Color(pal.text, 0.7)))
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
	b.add_theme_font_size_override("font_size", UiKit.fs(24))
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

## A weapon tile: drag it onto a slot (owned weapons only); takes a slot
## dragged out of the deck (removes it).
class Tile:
	extends Button
	var screen: ArsenalScreen
	var id := ""
	var weapon := ""  # "" = not owned: can't be dragged

	func _get_drag_data(_at: Vector2) -> Variant:
		if weapon == "":
			return null
		set_drag_preview(DragCard.make(weapon, IconArt.color_for(Arsenal.def_of(screen.data.upgrades, weapon))))
		return {"arsenal_weapon": weapon}

	func _can_drop_data(_at: Vector2, d: Variant) -> bool:
		return d is Dictionary and int(d.get("from_slot", -1)) >= 0

	func _drop_data(_at: Vector2, d: Variant) -> void:
		screen.dropped_out(str(d.arsenal_weapon))


## A deck slot: takes a dropped weapon, and can itself be dragged to another slot.
class Slot:
	extends Button
	var screen: ArsenalScreen
	var index := 0
	var weapon := ""
	var accent := Color("#ffd166")
	var content: Control  # icon + name, dimmed under the swap preview
	var name_label: Control  # hidden under the SWAP band while placing
	var fx: Control
	var pay := ""  # weapon being placed (held/dragged), "" = none
	var hot := false  # under the pointer
	var t := 0.0
	var flash := 0.0  # 1 -> 0 after a change

	func tick(p: String, h: bool, time: float) -> void:
		var active := p != "" or flash > 0.0 or pay != ""
		pay = p
		hot = h
		t = time
		flash = maxf(0.0, flash - get_process_delta_time() * 2.5)
		if content != null:
			var a := 1.0
			if hot and p != "" and p != weapon:
				a = 0.22  # the swap preview is drawn over it
			elif p != "" and p == weapon and screen._drag != "":
				a = 0.3  # the one in your hand
			content.modulate.a = lerpf(content.modulate.a, a, 0.35)
		if name_label != null:
			name_label.modulate.a = 0.0 if (p != "" and p != weapon) else 1.0
		if active and fx != null:
			fx.queue_redraw()

	func _get_drag_data(_at: Vector2) -> Variant:
		if weapon == "":
			return null
		set_drag_preview(DragCard.make(weapon, IconArt.color_for(Arsenal.def_of(screen.data.upgrades, weapon))))
		return {"arsenal_weapon": weapon, "from_slot": index}

	func _can_drop_data(_at: Vector2, d: Variant) -> bool:
		return d is Dictionary and d.has("arsenal_weapon")

	func _drop_data(_at: Vector2, d: Variant) -> void:
		screen.dropped(str(d.arsenal_weapon), index)


## Drawn over a slot: a pulsing outline while something is being placed, and
## on the slot under the pointer a preview of the swap (the incoming weapon
## over the dimmed current one, with REPLACE / SWAP / EQUIP / START).
class SlotFx:
	extends Control
	var slot: Slot
	var _sb := StyleBoxFlat.new()
	var _fill := StyleBoxFlat.new()

	func _init() -> void:
		for b in [_sb, _fill]:
			b.set_corner_radius_all(22)
			b.anti_aliasing = true
		_sb.draw_center = false
		_fill.border_width_bottom = 0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if slot.flash > 0.0:
			_fill.bg_color = Color(1, 1, 1, 0.35 * slot.flash)
			draw_style_box(_fill, r)
		var p := slot.pay
		if p == "" or p == slot.weapon:
			return
		var pulse := 0.5 + 0.5 * sin(slot.t * 6.0)
		var font := UiKit.display_font()
		var act := "EQUIP" if slot.weapon == "" else ("SWAP" if slot.screen._deck().has(p) else "REPLACE")
		if slot.index == 0:
			act = "START"
		if slot.hot:
			_fill.bg_color = Color(slot.accent, 0.16)
			draw_style_box(_fill, r)
			_sb.border_color = slot.accent
			_sb.set_border_width_all(6)
			draw_style_box(_sb, r.grow(4))
			var u := Arsenal.def_of(slot.screen.data.upgrades, p)
			IconArt.draw(self, p, Vector2(size.x / 2.0, size.y * 0.42), 74 + 4 * pulse, IconArt.color_for(u))
			_band(font, act, slot.accent, Color(0.1, 0.06, 0.15), 1.0)
		else:
			_sb.border_color = Color(slot.accent, 0.35 + 0.55 * pulse)
			_sb.set_border_width_all(3 + roundi(2.0 * pulse))
			draw_style_box(_sb, r.grow(2))
			_band(font, act if UiKit.hover else "TAP: " + act, Color(slot.accent, 0.75 + 0.25 * pulse), Color(0.1, 0.06, 0.15), 1.0)

	func _band(font: Font, text: String, bg: Color, fg: Color, a: float) -> void:
		var h := 30.0
		var r := Rect2(10, size.y - h - 8, size.x - 20, h)
		_fill.bg_color = Color(bg, bg.a * a)
		_fill.set_corner_radius_all(12)
		draw_style_box(_fill, r)
		_fill.set_corner_radius_all(22)
		draw_string(font, Vector2(r.position.x, r.position.y + 23), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiKit.fs(19), Color(fg, a))


## What follows the pointer while dragging: the weapon on a lifted card,
## centred on the pointer, popping in with a small tilt.
class DragCard:
	extends Control

	static func make(w: String, col: Color) -> Control:
		var root := DragCard.new()
		var card := PanelContainer.new()
		var sb := UiKit.card(Color("#2c2052"), col, 22, 10)
		sb.set_border_width_all(4)
		sb.shadow_color = Color(0, 0, 0, 0.5)
		sb.shadow_size = 16
		sb.shadow_offset = Vector2(0, 10)
		card.add_theme_stylebox_override("panel", sb)
		card.custom_minimum_size = Vector2(120, 120)
		card.size = Vector2(120, 120)
		var ic := UpgradeIcon.make(w, col, 84)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card.add_child(ic)
		card.position = -card.size / 2.0
		card.pivot_offset = card.size / 2.0
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(card)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return root

	func _ready() -> void:
		var card := get_child(0) as Control
		card.scale = Vector2(0.6, 0.6)
		card.rotation = -0.12
		var tw := create_tween().set_parallel(true)
		tw.tween_property(card, "scale", Vector2(1.08, 1.08), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(card, "rotation", -0.06, 0.22)
