class_name HandbookScreen
extends VBoxContainer
## HANDBOOK (crazygamesv3 W5): the tips wiki. Categories, the entries of the
## chosen one, and the chosen entry's page. Desktop: three columns side by
## side; phone: category chips, the list, then the page under it.
## Content and unlock rules: Handbook + data/guide.json. Opening an entry
## marks it seen (NEW markers); the first open counts everything unlocked so
## far as seen.

const ROW_BG := Color("#2a1f4a")

var data: Dictionary
var pal: Dictionary
var on_back: Callable
var overhaul := false
var cats: Array = []
var _cat := 0
var _sel := ""  # entry id on the page
var _cats_box: Container
var _list: VBoxContainer
var _scroll: DragScroll
var _page: VBoxContainer
var _found: Label
var _opts := {}


func setup(game_data: Dictionary, palette: Dictionary, back: Callable, overhaul_on: bool) -> void:
	data = game_data
	pal = palette
	on_back = back
	overhaul = overhaul_on
	cats = Handbook.categories(data, Save.profile, overhaul)
	Handbook.open_book(Save.profile, cats)
	for c in cats:  # what you've found comes first: a list must not open on rows of ???
		var open_first: Array = c.entries.filter(func(e: Dictionary) -> bool: return not e.locked)
		open_first.append_array(c.entries.filter(func(e: Dictionary) -> bool: return e.locked))
		c.entries = open_first
	_opts = {"tap": "Click" if UiKit.hover else "Tap", "dash": "Press SPACE" if UiKit.hover else "Tap DASH",
		"outbreak": str(data.balance.get("overhaul", {}).get("text", {}).get("Outbreak", "Outbreak")) if overhaul else "Outbreak",
		"move": UiKit.key_text("Use WASD or the arrow keys (or drag with the mouse)") if UiKit.hover else "Drag anywhere",
		"slots": int(data.balance.upgrades.max_weapons)}
	var wide := UiKit.wide
	custom_minimum_size = Vector2(1240 if wide else 640, 0)
	add_theme_constant_override("separation", 12)
	var pill := UiKit.pill("", Color(1, 1, 1, 0.2), 20)
	_found = pill.get_child(0)
	add_child(UiKit.header("HANDBOOK", pal.ui_accent, func() -> void:
		Save.write()
		on_back.call(), [pill]))
	var body: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	body.add_theme_constant_override("separation", 18 if wide else 12)
	add_child(body)
	if wide:
		var cb := VBoxContainer.new()
		cb.custom_minimum_size = Vector2(250, 0)
		cb.add_theme_constant_override("separation", 8)
		_cats_box = cb
	else:
		var g := GridContainer.new()
		g.columns = 4
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		_cats_box = g
	body.add_child(_cats_box)
	_scroll = DragScroll.new()
	_scroll.custom_minimum_size = Vector2(390, 720) if wide else Vector2(640, UiKit.tall(380, 0.3))
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)
	body.add_child(_scroll)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 720) if wide else Vector2(640, 380)
	var sb := UiKit._box(MetaShop.PANEL_BG, 26, 22)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.12)
	panel.add_theme_stylebox_override("panel", sb)
	_page = VBoxContainer.new()
	_page.add_theme_constant_override("separation", 12)
	panel.add_child(_page)
	body.add_child(panel)
	# Start on the first category with something new, else the first one.
	for i in cats.size():
		if _cat_new(i) > 0:
			_cat = i
			break
	_pick_first()
	_build_cats()
	_build_list()
	_build_page()


func _pick_first() -> void:
	_sel = ""
	for e in cats[_cat].entries:
		if Handbook.is_new(Save.profile, e):
			_sel = e.id
			break
	if _sel == "":
		for e in cats[_cat].entries:
			if not e.locked:
				_sel = e.id
				break
	if _sel == "" and not cats[_cat].entries.is_empty():
		_sel = cats[_cat].entries[0].id
	if _sel != "":
		Handbook.mark_seen(Save.profile, _sel)


func _cat_new(i: int) -> int:
	var n := 0
	for e in cats[i].entries:
		if Handbook.is_new(Save.profile, e):
			n += 1
	return n


# ------------------------------------------------------------------ categories

func _build_cats() -> void:
	UiKit.clear(_cats_box)
	var f := Handbook.found(cats)
	_found.text = "%d / %d found" % [f[0], f[1]]
	for i in cats.size():
		var c: Dictionary = cats[i]
		var col := Color(c.color)
		var on := i == _cat
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 66) if UiKit.wide else Vector2(154, 92)
		b.set_meta("nav_id", "hb_cat_" + str(c.id))
		var s := UiKit.card(Color("#33265c") if on else ROW_BG, col if on else Color(col, 0.25), 18, 8)
		s.set_border_width_all(4 if on else 2)
		var sh := s.duplicate()
		sh.bg_color = s.bg_color.lightened(0.08)
		for st in ["normal", "focus"]:
			b.add_theme_stylebox_override(st, s)
		b.add_theme_stylebox_override("hover", sh)
		b.add_theme_stylebox_override("pressed", sh)
		UiKit.press_feedback(b)
		if UiKit.hover:
			UiKit.hover_feedback(b)
		b.pressed.connect(func() -> void:
			Sfx.play("click", 0.0)
			_cat = i
			_pick_first()
			_build_cats()
			_build_list(false)
			_build_page())
		# Phones: icon over the name, so long names don't break mid-word.
		var h: BoxContainer = HBoxContainer.new() if UiKit.wide else VBoxContainer.new()
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 12.0 if UiKit.wide else 4.0
		h.offset_right = -8.0 if UiKit.wide else -4.0
		h.alignment = BoxContainer.ALIGNMENT_BEGIN if UiKit.wide else BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 10 if UiKit.wide else 2)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := UpgradeIcon.make(str(c.icon), col, 40 if UiKit.wide else 34)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.size_flags_horizontal = Control.SIZE_FILL if UiKit.wide else Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var l := UiKit.label(str(c.name).to_upper(), 22 if UiKit.wide else 14, Color.WHITE if on else Color(1, 1, 1, 0.75))
		l.add_theme_font_override("font", UiKit.display_font())
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if UiKit.wide else HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_OFF if UiKit.wide else TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
		b.add_child(h)
		var n := _cat_new(i)
		if n > 0:
			_dot(b, str(n))
		if on:
			KeyNav.first(b)
		_cats_box.add_child(b)


## A small red count in a control's top-right corner.
func _dot(t: Control, text: String) -> void:
	var d := UiKit.chip(text, Color("#ff5a7a"), Color.WHITE, 14)
	d.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	d.position = Vector2(-6, -8)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(d)


# ------------------------------------------------------------------ list

func _build_list(keep_place: bool = true) -> void:
	var keep := _scroll.scroll_vertical if keep_place else 0
	UiKit.clear(_list)
	var c: Dictionary = cats[_cat]
	for e in c.entries:
		_list.add_child(_row(e, Color(c.color)))
	_scroll.set_deferred("scroll_vertical", keep)


func _row(e: Dictionary, ccol: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 62)
	b.mouse_filter = Control.MOUSE_FILTER_PASS  # the list scrolls by dragging
	b.set_meta("nav_id", "hb_" + str(e.id))
	var on := str(e.id) == _sel
	var col := _color(e, ccol)
	var s := UiKit.card(Color("#33265c") if on else ROW_BG, col if on else Color(1, 1, 1, 0.08), 16, 8)
	s.set_border_width_all(3 if on else 1)
	var sh := s.duplicate()
	sh.bg_color = s.bg_color.lightened(0.08)
	for st in ["normal", "focus"]:
		b.add_theme_stylebox_override(st, s)
	b.add_theme_stylebox_override("hover", sh)
	b.add_theme_stylebox_override("pressed", sh)
	if UiKit.hover:
		UiKit.hover_feedback(b, true)
	b.pressed.connect(func() -> void:
		if _scroll.was_dragged():
			return
		Sfx.play("click", 0.0, 1.1)
		_sel = str(e.id)
		Handbook.mark_seen(Save.profile, _sel)
		_build_cats()
		_build_list()
		_build_page())
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12.0
	h.offset_right = -10.0
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := _icon(e, col, 40)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var l := UiKit.label("???" if e.locked else str(e.title), 20, Color(1, 1, 1, 0.4) if e.locked else Color.WHITE)
	l.add_theme_font_override("font", UiKit.display_font())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	if Handbook.is_new(Save.profile, e):
		var n := UiKit.chip("NEW", Color("#ff5a7a"), Color.WHITE, 14)
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(n)
	b.add_child(h)
	return b


## An entry's picture: the germ itself where there is one, else its icon.
func _icon(e: Dictionary, col: Color, px: float) -> Control:
	if not e.locked and e.has("art") and overhaul:
		var g := GermArt.new()
		var art: Dictionary = e.art
		var boss := art.has("boss")
		var spr := str(art.get("boss", ""))
		g.tex = load("res://assets/processed/overhaul/boss_df%s.png" % ("_" + spr if spr != "" else "")) if boss else load("res://assets/processed/overhaul/germs_df.png")
		g.row = 0 if boss else int(art.row)
		g.tint = col
		g.custom_minimum_size = Vector2(px, px)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return g
	return UpgradeIcon.make("lock" if e.locked else str(e.icon), Color(0.55, 0.5, 0.7) if e.locked else col, px)


## One germ from an atlas: its body tinted, then its eyes, facing you.
class GermArt extends Control:
	var tex: Texture2D
	var row := 0
	var tint := Color.WHITE

	func _draw() -> void:
		var n := tex.get_width() / 16.0
		var rows := int(tex.get_height() / n) / 2  # body rows, then as many detail rows
		var side := minf(size.x, size.y) * 1.25
		var r := Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side))
		draw_texture_rect_region(tex, r, Rect2(4 * n, row * n, n, n), tint)
		draw_texture_rect_region(tex, r, Rect2(4 * n, (rows + row) * n, n, n))


func _color(e: Dictionary, fallback: Color) -> Color:
	if e.has("weapon"):
		return IconArt.color_for(Arsenal.def_of(data.upgrades, str(e.weapon)))
	if e.has("color"):
		return Color(str(e.color))
	return fallback


# ------------------------------------------------------------------ page

func _entry() -> Dictionary:
	for e in cats[_cat].entries:
		if e.id == _sel:
			return e
	return {}


func _build_page() -> void:
	UiKit.clear(_page)
	var e := _entry()
	if e.is_empty():
		return
	var col := _color(e, Color(cats[_cat].color))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var ic := _icon(e, col, 120 if e.has("art") and not e.locked else 84)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(ic)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	var nm := UiKit.display(UiKit.label("???" if e.locked else str(e.title).to_upper(), 34, Color.WHITE), 8)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hv.add_child(nm)
	var cl := UiKit.label(str(cats[_cat].name).to_upper(), 16, Color(cats[_cat].color))
	cl.add_theme_font_override("font", UiKit.display_font())
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hv.add_child(cl)
	head.add_child(hv)
	_page.add_child(head)
	if e.locked:
		_page.add_child(_text(str(e.locked_text), 22, Color("#ff9a9a")))
		return
	_page.add_child(_text(Handbook.fill(str(e.body), _opts), 22, Color(1, 1, 1, 0.88)))
	if e.has("evo"):
		_page.add_child(_evo(e, col))
	if e.has("status") and str(e.status) != "":
		_page.add_child(_text(str(e.status), 19, pal.ui_accent if str(e.status) == "Owned" else Color(pal.text, 0.7)))


func _text(t: String, size: int, c: Color) -> Label:
	var l := UiKit.label(t, size, c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


## The evolution path (weapon MAX [+ partner] > evolution) and what it does.
func _evo(e: Dictionary, col: Color) -> Control:
	var ev: Dictionary = e.evo
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var sec := UiKit.label("EVOLUTION", 18, Color(pal.text, 0.55))
	sec.add_theme_font_override("font", UiKit.display_font())
	sec.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(sec)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var ecol := Color(str(ev.color))
	row.add_child(_step(UpgradeIcon.make(str(e.weapon), col, 52), "MAX"))
	if str(ev.partner) != "":
		row.add_child(_arrow("+"))
		row.add_child(_step(UpgradeIcon.make(str(ev.partner_id), IconArt.color_for(Arsenal.def_of(data.upgrades, str(ev.partner_id))), 52), str(ev.partner).to_upper()))
	row.add_child(_arrow(">"))
	row.add_child(_step(UpgradeIcon.make(str(e.weapon), ecol, 64, true), str(ev.name).to_upper(), ecol))
	v.add_child(row)
	var how := "Level it to MAX%s, then open a chest." % ((" with %s" % str(ev.partner)) if str(ev.partner) != "" else "")
	v.add_child(_text("%s: %s %s" % [str(ev.name), str(ev.desc), how], 19, Color(1, 1, 1, 0.75)))
	if bool(ev.done):
		v.add_child(_text("You've evolved it before.", 17, Color("#8ef0a8")))
	return v


func _step(ic: Control, text: String, c: Color = Color(1, 1, 1, 0.6)) -> Control:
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
