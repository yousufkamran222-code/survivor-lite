class_name ArsenalScreen
extends VBoxContainer
## ARSENAL (crazygamesv2 V3): every weapon as a card (icon, name, what it does,
## its evolution) with EQUIP / UNEQUIP, SET START, and BUY for weapons that
## cost gold (after their challenge). Up to `slots` equipped; a run offers only
## equipped weapons and starts with the START one. Rules live in Arsenal;
## main.gd only creates this node.

var data: Dictionary
var pal: Dictionary
var on_back: Callable
var on_gold: Callable  # refreshes the menu gold after a purchase
var slots := 4
var _list: VBoxContainer
var _scroll: DragScroll
var _count: Label


func setup(game_data: Dictionary, palette: Dictionary, back: Callable, gold_changed: Callable = Callable()) -> void:
	data = game_data
	pal = palette
	on_back = back
	on_gold = gold_changed
	slots = int(data.balance.upgrades.max_weapons)
	custom_minimum_size = Vector2(640, 0)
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
	var hint := UiKit.label("Equip up to %d. Only equipped weapons show up in a run, and you start with the START one. Fewer weapons = faster evolutions." % slots, 20, Color(pal.text, 0.6))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	_scroll = DragScroll.new()
	_scroll.custom_minimum_size = Vector2(640, UiKit.tall(860))
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 14)
	_scroll.add_child(_list)
	add_child(_scroll)
	add_child(UiKit.button("BACK", func() -> void: on_back.call(), 90))
	_build(true)


func _start() -> String:
	return str(data.balance.start_weapon)


func _deck() -> Array:
	return Arsenal.deck(data.upgrades, Save.profile, _start(), slots)


func _build(animate: bool) -> void:
	UiKit.clear(_list)
	var deck := _deck()
	_count.text = "%d/%d equipped" % [deck.size(), slots]
	var k := 0
	for u in Arsenal.weapons(data.upgrades):
		var c := _card(u, deck)
		_list.add_child(c)
		if animate:
			UiKit.fade_in(c, 0.05 * k)
		k += 1


func _evolution(id: String) -> Dictionary:
	for ev in data.evolutions:
		if ev.weapon == id:
			return ev
	return {}


func _card(u: Dictionary, deck: Array) -> Control:
	var id: String = u.id
	var st := Arsenal.status(data.upgrades, Save.profile, id)
	var owned := st == "owned"
	var on := deck.has(id)
	var col := IconArt.color_for(u)
	var p := PanelContainer.new()
	var sb := UiKit._box(MetaShop.TILE_BG, 22, 16)
	sb.set_border_width_all(4 if on else 2)
	sb.border_color = col if on else Color(col, 0.35 if owned else 0.15)
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	var ic := UpgradeIcon.make(id, col if owned else Color(0.45, 0.42, 0.55), 104)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var name := UiKit.label(str(u.name), 30, Color.WHITE if owned else Color(1, 1, 1, 0.5))
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(name)
	if on and deck[0] == id:
		top.add_child(UiKit.chip("START", pal.ui_accent))
	elif on:
		top.add_child(UiKit.chip("EQUIPPED", Color.WHITE))
	v.add_child(top)
	var desc := UiKit.label(str(u.desc[0]), 19, Color(1, 1, 1, 0.8 if owned else 0.5))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	var ev := _evolution(id)
	if not ev.is_empty():
		var partner := str(Arsenal.def_of(data.upgrades, id).get("name", ""))
		for x in data.upgrades:
			if x.id == ev.requires:
				partner = str(x.name)
		var how := "max it" if str(ev.requires) == "" else "max it + %s" % partner
		var evl := UiKit.label("Evolves into %s (%s)" % [str(ev.name), how], 18, GameData.color(ev.color))
		evl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		evl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(evl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	match st:
		"owned":
			if on:
				if deck.size() > 1:
					row.add_child(_btn("UNEQUIP", "secondary", func() -> void: _toggle(id)))
				if deck[0] != id:
					row.add_child(_btn("SET START", "secondary", func() -> void:
						if Arsenal.set_start(data.upgrades, Save.profile, id, _start(), slots):
							_saved("arsenal_start", id)))
			elif deck.size() < slots:
				row.add_child(_btn("EQUIP", "positive", func() -> void: _toggle(id)))
			else:
				var full := UiKit.label("Deck full: unequip one first", 18, Color(pal.text, 0.55))
				full.autowrap_mode = TextServer.AUTOWRAP_OFF  # in a row it has no width of its own: wrapping made one letter per line
				full.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
				row.add_child(full)
		"buyable":
			var price := Arsenal.price(data.upgrades, id)
			var b := _btn("BUY  %d" % price, "primary", func() -> void:
				if Arsenal.buy(data.upgrades, Save.profile, id, slots, Save.now()):
					Sfx.play("upgrade", 0.0)
					Sfx.vibrate(60)
					if on_gold.is_valid():
						on_gold.call()
					_saved("arsenal_buy", id)
				else:
					Sfx.play("deny", 0.0))
			b.disabled = Save.profile.gold < price
			row.add_child(b)
		"locked":
			var pr := Arsenal.progress(data.upgrades, Save.profile, id)
			var a: Dictionary = u.get("arsenal", {})
			var lock := UiKit.label("%s  (%d/%d)" % [str(a.get("text", "Locked")), mini(pr[0], pr[1]), pr[1]], 19, Color("#ff9a9a"))
			lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			lock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(lock)
	return p


func _btn(text: String, kind: String, f: Callable) -> Button:
	var b := UiKit.button(text, func() -> void:
		if _scroll.was_dragged():
			return
		f.call(), 64, kind)
	b.add_theme_font_size_override("font_size", 24)
	b.custom_minimum_size.x = 180
	b.mouse_filter = Control.MOUSE_FILTER_PASS  # let drags on the button scroll the list
	return b


func _toggle(id: String) -> void:
	if Arsenal.toggle(data.upgrades, Save.profile, id, _start(), slots):
		_saved("arsenal_equip", id)
	else:
		Sfx.play("deny", 0.0)


func _saved(event: String, id: String) -> void:
	Save.write()
	Sfx.play("upgrade", 0.0)
	Sfx.vibrate(35)
	Analytics.event(event, {"id": id, "deck": ",".join(_deck())})
	_build(false)
