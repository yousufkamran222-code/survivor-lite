class_name StyleScreen
extends VBoxContainer
## Cosmetics (data/cosmetics.json): a live preview on top, the selected
## item's name, how to get it and an action (EQUIP / BUY / challenge
## progress), category tabs, and a grid of every item. Tapping any item, even
## a locked one, previews it. main.gd only creates this node.

const COLUMNS := 3
const PINK := Color("#ff7ac8")

## Looks this build can't earn (hidden unless already unlocked).
static var hidden_ids: Array = []
var _free_label: Label  # "pick one for FREE", until the pick is used
var cfg: Dictionary
var pal: Dictionary
var on_back: Callable
var _cat := "shape"
var _sel := ""  # selected (previewed) item id
var _preview: CosmeticPreview
var _tile_sb := {}  # item id -> [its tile stylebox, equipped] (keyboard preview restyles in place)
var _info: VBoxContainer
var _tabs: HBoxContainer
var _grid: GridContainer
var _scroll: DragScroll
var _gold: Label
var _flat := {}
## Set by Main: the overhaul's dark-field art is on (preview + swatches use it),
## and the run's enemy defs (the overhaul recolours the germs).
static var darkfield := false
## WD D3: the weapons with a tab under WEAPONS (Main: all eight in the
## overhaul, the original four otherwise).
static var weapons: Array = Cosmetics.WEAPONS
static var weapon_names := {}  # weapon id -> display name (tab tooltips, the info line)
var _wsel := "bolt"  # the weapon tab open under WEAPONS
var _wtabs: HBoxContainer
static var enemy_defs: Array = []
static var intro_info := {}  # {boss, stage_name, stage_label, accent}: what the INTRO preview shows
var _intro: RoundIntro  # the INTRO tab's looping preview, over the dish


func setup(cosmetics_cfg: Dictionary, palette: Dictionary, back: Callable) -> void:
	cfg = cosmetics_cfg
	pal = palette
	on_back = back
	var wide := UiKit.wide
	custom_minimum_size = Vector2(1460 if wide else 660, 0)
	add_theme_constant_override("separation", 12)
	add_child(UiKit.header("STYLE", PINK, func() -> void:
		Save.write()
		on_back.call(), [_gold_pill()]))
	if Onboarding.free_pick(Save.profile):
		var fp := UiKit.label("Pick any item up to %s gold for FREE!" % Cosmetics._thousands(_free_cap()), 22, Color("#7cff9b"))
		_free_label = fp
		add_child(fp)
	# Desktop: the preview and what it is on the left, the shelves on the right.
	var cols: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	cols.add_theme_constant_override("separation", 20 if wide else 12)
	add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var frame := PanelContainer.new()
	var fsb := UiKit._box(Color(0.06, 0.09, 0.16, 0.95), 28, 6)
	fsb.set_border_width_all(3)
	fsb.border_color = Color(PINK, 0.55)
	frame.add_theme_stylebox_override("panel", fsb)
	left.add_child(frame)
	_preview = CosmeticPreview.new()
	_preview.pal = pal
	_preview.darkfield = darkfield
	_preview.clip_contents = true
	var defs: Array = enemy_defs if not enemy_defs.is_empty() else GameData.load_json("res://data/enemies.json")
	_preview.germ_row_count = defs.size()
	for i in defs.size():
		var e: Dictionary = defs[i]
		if str(e.get("id", "")) != "boss":
			_preview.germ_colors.append(GameData.color(e.color))
			_preview.germ_rows.append(i)
	_preview.custom_minimum_size = Vector2(560, 430) if wide else Vector2(648, UiKit.tall(250, 0.3))
	frame.add_child(_preview)
	if darkfield:
		_intro = RoundIntro.new()
		_intro.loop = true
		_intro.boss = intro_info.get("boss", {})
		_intro.stage_name = str(intro_info.get("stage_name", ""))
		_intro.stage_label = str(intro_info.get("stage_label", ""))
		_intro.custom_minimum_size = _preview.custom_minimum_size
		_intro.visible = false
		frame.add_child(_intro)
	var info_card := PanelContainer.new()
	info_card.add_theme_stylebox_override("panel", UiKit.card(Color(0.14, 0.1, 0.27, 0.95), Color(1, 1, 1, 0.1), 24, 18))
	left.add_child(info_card)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 8)
	_info.custom_minimum_size = Vector2(540 if wide else 620, 180 if wide else 160)
	info_card.add_child(_info)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	right.add_child(_tabs)
	_wtabs = HBoxContainer.new()
	_wtabs.add_theme_constant_override("separation", 6)
	right.add_child(_wtabs)
	_scroll = DragScroll.new()
	_scroll.custom_minimum_size = Vector2(860 if wide else 660, _scroll_h())
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid = GridContainer.new()
	_grid.columns = 4 if wide else COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)
	right.add_child(_scroll)
	_select_cat("shape" if darkfield else "skin", true)


func _scroll_h() -> float:
	return 680.0 if UiKit.wide else UiKit.tall(560, 0.3)


func _prof() -> Profile:
	return Save.profile


func _select_cat(cat: String, animate: bool = false) -> void:
	_cat = cat
	_sel = Cosmetics.equipped_weapon(cfg, _prof(), _wsel) if cat == "weapon" else Cosmetics.equipped(cfg, _prof(), cat)
	_preview.focus = _wsel if cat == "weapon" else ""
	_scroll.custom_minimum_size.y = _scroll_h() - (64 if cat == "weapon" else 0)  # room for the weapon tab row
	_flat = _prof().flat()
	_build_tabs()
	_build_grid(animate)
	_show_selected()


func _build_tabs() -> void:
	UiKit.clear(_tabs)
	for c in cfg.categories:
		if str(c.id) in ["shape", "intro"] and not darkfield:
			continue  # the overhaul's cell (HeroArt) and pre-round screens
		var b := Button.new()
		b.text = str(c.name).to_upper()
		b.custom_minimum_size = Vector2(0, 66)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		UiKit.style_button(b, "primary" if c.id == _cat else "secondary", 18 if darkfield and not UiKit.wide else 24)
		if darkfield and not UiKit.wide:  # six tabs on a phone
			for st in ["normal", "hover", "pressed", "focus", "disabled"]:
				var sb: StyleBox = b.get_theme_stylebox(st).duplicate()
				sb.content_margin_left = 6.0
				sb.content_margin_right = 6.0
				b.add_theme_stylebox_override(st, sb)
		UiKit.press_feedback(b)
		var id: String = c.id
		b.pressed.connect(func() -> void:
			Sfx.play("click", 0.0)
			_select_cat(id))
		_tabs.add_child(b)
	_build_weapon_tabs()


## WD D3: one small icon tab per weapon (only under WEAPONS).
func _build_weapon_tabs() -> void:
	UiKit.clear(_wtabs)
	_wtabs.visible = _cat == "weapon"
	if not _wtabs.visible:
		return
	for wid in weapons:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		UiKit.style_button(b, "primary" if wid == _wsel else "secondary", 20)
		UiKit.press_feedback(b)
		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := UpgradeIcon.make(str(wid), IconArt.COLORS.get(wid, Color.WHITE), 40)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cc.add_child(ic)
		b.add_child(cc)
		var w := str(wid)
		UiKit.tip(b, _weapon_name(w))
		b.pressed.connect(func() -> void:
			Sfx.play("click", 0.0)
			_wsel = w
			_select_cat("weapon"))
		_wtabs.add_child(b)


func _weapon_name(w: String) -> String:
	return str(weapon_names.get(w, w.capitalize()))


## The items in the open tab (a weapon tab lists that weapon's styles).
func _tab_items() -> Array:
	var list: Array = Cosmetics.weapon_items(cfg, _wsel) if _cat == "weapon" else Cosmetics.items(cfg, _cat)
	return list.filter(func(it: Dictionary) -> bool: return not hidden_ids.has(str(it.id)) or Cosmetics.earned(it, Save.profile))


func _equipped_id() -> String:
	return Cosmetics.equipped_weapon(cfg, _prof(), _wsel) if _cat == "weapon" else Cosmetics.equipped(cfg, _prof(), _cat)


func _build_grid(animate: bool) -> void:
	UiKit.clear(_grid)
	_tile_sb.clear()
	var k := 0
	for it in _tab_items():
		var t := _tile(it)
		_grid.add_child(t)
		if animate:
			UiKit.fade_in(t, 0.03 * k)
		k += 1


func _tile(it: Dictionary) -> Button:
	var id := str(it.id)
	var unlocked := Cosmetics.is_unlocked(it, _prof(), _flat)
	var equipped := _equipped_id() == id
	var selected := id == _sel
	var b := Button.new()
	b.custom_minimum_size = Vector2(204, 186)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS  # drags on a tile scroll the list
	var sb := UiKit._box(MetaShop.TILE_BG if unlocked else Color("#1f1738"), 20, 8)
	sb.set_border_width_all(4 if selected else 2)
	sb.border_color = Color.WHITE if selected else (PINK if equipped else Color(1, 1, 1, 0.12))
	if equipped:
		sb.shadow_color = Color(PINK, 0.4)
		sb.shadow_size = 10
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	_tile_sb[id] = [sb, equipped]
	b.set_meta("nav_on_focus", func() -> void:  # keyboard: the ring previews the tile it lands on
		if _sel != id:
			_mark_selected(id)
			_show_selected())
	b.pressed.connect(func() -> void:
		if _scroll.was_dragged():
			return
		Sfx.play("click", 0.0)
		_sel = id
		_build_grid(false)
		_show_selected())
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	var sw := Swatch.new()
	sw.item = it
	sw.weapon = _wsel
	sw.pal = pal
	# A shape tile wears your colour, a colour tile your shape.
	var worn := Cosmetics.look(cfg, _prof(), {_cat: id} if _cat in ["shape", "skin"] else {})
	sw.worn_shape = HeroArt.shape_of(worn.get("shape", {}))
	sw.worn_skin = worn.get("skin", {})
	sw.locked = not unlocked
	sw.custom_minimum_size = Vector2(0, 100)
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sw)
	var name := UiKit.label(str(it.name), 21, Color.WHITE if unlocked else Color(1, 1, 1, 0.55))
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name)
	var status := ""
	var sc := Color(1, 1, 1, 0.6)
	if equipped:
		status = "EQUIPPED"
		sc = PINK
	elif unlocked:
		status = "Owned"
	elif Cosmetics.unlock_type(it) == "gold" and Onboarding.free_pick(_prof()) and Cosmetics.cost(it) <= _free_cap():
		status = "FREE PICK"
		sc = Color("#7cff9b")
	elif Cosmetics.unlock_type(it) == "gold":
		status = "%s gold" % Cosmetics._thousands(Cosmetics.cost(it))
		sc = pal.ui_accent
	elif str(it.get("unlock", {}).get("stat", "")) == "virulence_classic":
		status = "STAGE %d" % int(it.unlock.goal)
		sc = Color("#ff9a9a")
	else:
		var pr := roundi(Cosmetics.progress(it, _prof(), _flat) * 100.0)
		status = "%d%%" % pr if pr > 0 else "LOCKED"
		sc = Color("#ff9a9a") if Cosmetics.unlock_type(it) == "challenge" else Color("#ff5a7a")
	var sl := UiKit.label(status, 17, sc)
	sl.autowrap_mode = TextServer.AUTOWRAP_OFF
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sl)
	b.add_child(v)
	return b


## Moves the white "selected" border to `id` without rebuilding the grid (so
## the keyboard ring keeps its tile).
func _mark_selected(id: String) -> void:
	for k in [_sel, id]:
		if _tile_sb.has(k):
			var sb: StyleBoxFlat = _tile_sb[k][0]
			var sel: bool = k == id
			sb.set_border_width_all(4 if sel else 2)
			sb.border_color = Color.WHITE if sel else (PINK if _tile_sb[k][1] else Color(1, 1, 1, 0.12))
	_sel = id


## The info area for the selected item, and the preview showing it.
func _show_selected() -> void:
	var it := Cosmetics.find(cfg, _sel)
	var shown := Cosmetics.look(cfg, _prof(), {("weapon_" + _wsel) if _cat == "weapon" else _cat: _sel})
	_preview.set_look(shown)
	if _intro != null:  # the INTRO tab plays the screen itself instead of the dish
		var on := _cat == "intro"
		_intro.visible = on
		_preview.visible = not on
		_preview.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT  # (its pops make noise)
		if on:
			_intro.style = str(shown.get("intro", {}).get("intro", "versus"))
			_intro.look = shown
			_intro.restart()
	UiKit.clear(_info)
	if it.is_empty():
		return
	var unlocked := Cosmetics.is_unlocked(it, _prof(), _flat)
	var equipped := _equipped_id() == _sel
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var name := UiKit.display(UiKit.label(str(it.name), 34, Color.WHITE))
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(name)
	var kind := Cosmetics.unlock_type(it)
	if kind == "prestige":
		top.add_child(UiKit.chip("PRESTIGE", Color("#ff5a7a")))
	elif bool(it.get("mastery", false)):
		top.add_child(UiKit.chip("MASTERY", Color("#ffd166")))
	elif kind == "challenge":
		top.add_child(UiKit.chip("CHALLENGE", Color("#ff9a9a")))
	_info.add_child(top)
	var desc := UiKit.label(str(it.desc), 20, Color(1, 1, 1, 0.75))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_info.add_child(desc)
	if equipped:
		var on := UiKit.amount("check", "EQUIPPED", Color("#7cff9b"), 28)
		on.custom_minimum_size.y = 72
		on.alignment = BoxContainer.ALIGNMENT_CENTER
		_info.add_child(on)
	elif unlocked:
		_info.add_child(UiKit.button("EQUIP", _equip, 72, "primary"))
	elif kind == "gold" and Onboarding.free_pick(_prof()) and Cosmetics.cost(it) <= _free_cap():
		var fb := UiKit.button("TAKE IT FREE", _take_free, 72, "positive")
		_info.add_child(fb)
	elif kind == "gold":
		var c := Cosmetics.cost(it)
		var b := UiKit.button("BUY  %s gold" % Cosmetics._thousands(c), _buy, 72, "positive" if Save.gold >= c else "secondary")
		_info.add_child(b)
	else:
		var how := UiKit.label("To unlock: %s" % Cosmetics.unlock_text(it), 21, Color("#ff9a9a"))
		how.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_info.add_child(how)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.value = Cosmetics.progress(it, _prof(), _flat)
		bar.custom_minimum_size = Vector2(0, 22)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bg := UiKit._box(Color(1, 1, 1, 0.12), 11, 0)
		var fill := UiKit._box(Color("#ff9a9a"), 11, 0)
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		row.add_child(bar)
		var pt := UiKit.label(Cosmetics.progress_text(it, _prof(), _flat), 19, Color(1, 1, 1, 0.7))
		pt.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(pt)
		_info.add_child(row)


func _equip() -> void:
	if Cosmetics.equip(cfg, _prof(), _sel, _wsel if _cat == "weapon" else ""):
		Save.write()
		Sfx.play("upgrade", 0.0)
		Sfx.vibrate(35)
		Analytics.event("cosmetic_equip", {"id": _sel})
		_build_grid(false)
		_show_selected()


func _free_cap() -> int:
	return int(GameData.load_json("res://data/onboarding.json").get("free_pick_max_cost", 0))


## The Style unlock's free item (Onboarding.free_pick).
func _take_free() -> void:
	if not Cosmetics.take_free(cfg, _prof(), _sel, _free_cap(), Save.now()):
		Sfx.play("deny", 0.0)
		return
	Cosmetics.equip(cfg, _prof(), _sel, _wsel if _cat == "weapon" else "")
	Save.write()
	Sfx.play("upgrade", 0.0)
	Sfx.vibrate(60)
	Analytics.event("cosmetic_free_pick", {"id": _sel})
	if is_instance_valid(_free_label):
		_free_label.visible = false
	_build_grid(false)
	_show_selected()


func _buy() -> void:
	var spent := Cosmetics.buy(cfg, _prof(), _sel, Save.now())
	if spent <= 0:
		Sfx.play("deny", 0.0)
		return
	Cosmetics.equip(cfg, _prof(), _sel, _wsel if _cat == "weapon" else "")  # bought = put it on straight away
	Save.write()
	Sfx.play("upgrade", 0.0)
	Sfx.vibrate(60)
	Analytics.event("cosmetic_buy", {"id": _sel, "cost": spent})
	UiKit.roll_to(_gold, Save.gold, true)
	_build_grid(false)
	_show_selected()


func _gold_pill() -> Control:
	var pill := PanelContainer.new()
	var sb := UiKit._box(Color(0.08, 0.05, 0.14, 0.9), 26, 14)
	sb.set_border_width_all(2)
	sb.border_color = Color(pal.ui_accent, 0.7)
	pill.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(UpgradeIcon.make("gold", pal.ui_accent, 36))
	_gold = UiKit.display(UiKit.label(Cosmetics._thousands(Save.gold), 28, pal.ui_accent))
	_gold.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(_gold)
	pill.add_child(h)
	return pill


## A still thumbnail of one item: a mini cell for skins, the four weapon
## colours in the style's shape, or a burst of the pop's particles.
class Swatch extends Control:
	var item := {}
	var worn_shape := HeroArt.DEFAULT_SHAPE
	var worn_skin := {}
	var weapon := "bolt"  # WD D3: the weapon tab this swatch sits in
	var pal := {}
	var locked := false
	static var _cell: Texture2D
	static var _disc: Texture2D
	static var _glow: Texture2D
	static var _cell_df := false

	func _draw() -> void:
		if _cell == null or _cell_df != StyleScreen.darkfield:
			_cell_df = StyleScreen.darkfield
			_cell = load("res://assets/processed/overhaul/player_df.png") if _cell_df else ShapeTextures.player_cell()
			_disc = ShapeTextures.disc()
			_glow = ShapeTextures.glow(64)
		var c := size / 2.0
		var lk: Dictionary = item.get("look", {})
		match str(item.get("cat", "")):
			"intro":
				_draw_intro(c, str(lk.get("intro", "versus")))
			"shape", "skin":
				CosmeticArt.draw_cell(self, c, 30.0, worn_skin, 0.8, pal, _cell, _disc, _glow, -0.4, _cell_df, worn_shape)
			"weapon":  # WD D3: this weapon doing its thing in the style's colour and shape
				_draw_weapon(c, lk)
			"pop":
				var tx := CosmeticArt.tex(str(lk.get("shape", "disc")))
				var cols: Array = lk.get("colors", ["germ"])
				for k in 9:
					var ck := str(cols[k % cols.size()])
					var col := Color("#ff5d73") if ck == "germ" else GameData.color(ck)
					var at := c + Vector2.from_angle(k * 2.4) * (12.0 + 4.0 * k)
					var s := 20.0 - k
					draw_texture_rect(tx, Rect2(at - Vector2(s, s) / 2.0, Vector2(s, s)), false, col)
			"trail":
				# A streak of the trail's particles behind a small cell.
				var tx := CosmeticArt.tex(str(lk.get("shape", "disc")))
				var cols: Array = lk.get("colors", ["body"])
				var head := c + Vector2(42, -14)
				for k in 8:
					var at := head - Vector2(12.0 + 11.0 * k, -4.0 * k + 3.0 * sin(k * 1.7))
					var col: Color = Color.from_hsv(k / 8.0, 0.75, 1.0) if lk.get("rainbow", false) else (pal.get("player", Color.WHITE) if str(cols[k % cols.size()]) == "body" else GameData.color(str(cols[k % cols.size()])))
					var s := (18.0 - k * 1.5) if lk.has("per_frame") else 0.0
					col.a = 1.0 - k * 0.1
					if lk.get("afterimage", false) and k < 4:
						draw_texture_rect(_disc, Rect2(at - Vector2(13, 13), Vector2(26, 26)), false, Color(pal.get("player", Color.WHITE), 0.35 - k * 0.08))
					if s > 0.0:
						draw_texture_rect(tx, Rect2(at - Vector2(s, s) / 2.0, Vector2(s, s)), false, col)
				draw_texture_rect(_disc, Rect2(head - Vector2(14, 14), Vector2(28, 28)), false, pal.get("player", Color.WHITE))
		if locked:
			# Cells stay bright: a locked one should still look worth getting.
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.05, 0.14, 0.18 if str(item.get("cat", "")) in ["shape", "skin"] else 0.45))
			# Padlock.
			var p := c + Vector2(size.x * 0.32, size.y * 0.28)
			draw_arc(p + Vector2(0, -6), 7.0, PI, TAU, 10, Color.WHITE, 3.0)
			draw_rect(Rect2(p + Vector2(-10, -6), Vector2(20, 16)), Color.WHITE)


	## A postcard of the intro style.
	func _draw_intro(c: Vector2, style: String) -> void:
		var card := Rect2(c - Vector2(68, 40), Vector2(136, 80))
		match style:
			"versus":
				draw_rect(card, Color("#ff2f50"))
				draw_colored_polygon(PackedVector2Array([card.position, card.position + Vector2(84, 0), card.position + Vector2(52, 80), card.position + Vector2(0, 80)]), Color("#17a2a8"))
				draw_line(card.position + Vector2(84, 2), card.position + Vector2(52, 78), Color.WHITE, 6.0)
				draw_string_outline(UiKit.display_font(), c + Vector2(-30, 13), "VS", HORIZONTAL_ALIGNMENT_CENTER, 60, 34, 8, UiKit.OUTLINE)
				draw_string(UiKit.display_font(), c + Vector2(-30, 13), "VS", HORIZONTAL_ALIGNMENT_CENTER, 60, 34, Color("#ffd166"))
			"dive":
				draw_rect(card, Color("#4a0c1e"))
				for i in 3:
					draw_arc(c, 34.0 - i * 11.0, 0, TAU, 24, Color("#ff5a74").darkened(0.45 - i * 0.2), 7.0)
				draw_circle(c, 8.0, Color("#ffb59a"))
			"monitor":
				draw_rect(card, Color("#06180f"))
				var pts := PackedVector2Array()
				for p in [Vector2(-66, 6), Vector2(-30, 6), Vector2(-20, -4), Vector2(-10, 16), Vector2(2, -32), Vector2(14, 22), Vector2(24, 6), Vector2(66, 6)]:
					pts.append(c + p)
				draw_polyline(pts, Color("#3dffa2"), 4.0)
			"casefile":
				draw_rect(card, Color("#e6c88e"))
				draw_rect(card.grow(-6), Color("#fbf3df"))
				draw_rect(Rect2(c + Vector2(-56, -28), Vector2(46, 50)), Color("#2a1a30"))
				for i in 3:
					draw_rect(Rect2(c + Vector2(0, -24 + i * 13), Vector2(52 - i * 8, 5)), Color("#33200f", 0.7))
				draw_set_transform(c + Vector2(26, 20), -0.2)
				draw_rect(Rect2(-28, -10, 56, 20), Color("#d11429"), false, 4.0)
				draw_set_transform(Vector2.ZERO)


	## A tiny scene: your cell using the swatch's weapon, the base colour on
	## the effect and the evolved colour as its accent.
	func _draw_weapon(c: Vector2, lk: Dictionary) -> void:
		var base: Color = pal.get(weapon, IconArt.COLORS.get(weapon, Color.WHITE))
		var col: Color = GameData.color(str(lk.color)) if lk.has("color") else base
		var ev: Color = GameData.color(str(lk.evo)) if lk.has("evo") else base.lightened(0.45)
		var sh := str(lk.get("shape", "disc"))
		var tx := _disc if sh == "disc" else CosmeticArt.tex(sh)
		var h := c + Vector2(0, -2)
		var centred: bool = weapon in ["orbit", "nova", "mines", "tcells"]
		var hero := h if centred else h + Vector2(-44, 0)
		match weapon:
			"nova":
				for k in 3:
					draw_arc(h, 22.0 + 10.0 * k, 0, TAU, 40, Color(col if k < 2 else ev, 0.95 - 0.28 * k), 4.5 - k)
				for k in 6:
					_bit(tx, h + Vector2.from_angle(TAU * k / 6.0 + 0.3) * 42.0, 6.0, ev)
			"orbit":
				draw_arc(h, 33.0, 0, TAU, 40, Color(col, 0.25), 2.0)
				for k in 3:
					var at := h + Vector2.from_angle(TAU * k / 3.0 - 0.5) * 33.0
					_glowbit(at, 20.0, col)
					_bit(tx, at, 11.0, col)
			"mines":
				for k in 3:
					var at: Vector2 = h + [Vector2(-42, 14), Vector2(40, -16), Vector2(34, 22)][k]
					_glowbit(at, 18.0, col if k < 2 else ev)
					draw_arc(at, 11.0, 0, TAU, 20, col if k < 2 else ev, 3.0)
					_bit(tx, at, 6.0, Color.WHITE.lerp(col, 0.35))
			"tcells":
				for k in 3:
					var at: Vector2 = h + [Vector2(-38, -10), Vector2(34, -18), Vector2(38, 18)][k]
					draw_line(at - (at - h).normalized() * 14.0, at, Color(col, 0.35), 5.0)
					_glowbit(at, 17.0, col if k < 2 else ev)
					_bit(tx, at, 9.0, col if k < 2 else ev)
			"chain":
				var pts := PackedVector2Array([hero + Vector2(14, 0), h + Vector2(-16, -12), h + Vector2(2, 8), h + Vector2(20, -10), h + Vector2(48, 4)])
				draw_polyline(pts, Color(col, 0.35), 9.0)
				draw_polyline(pts, col, 3.5)
				for at in [h + Vector2(2, 8), h + Vector2(48, 4)]:
					_glowbit(at, 17.0, ev)
					_bit(tx, at, 8.0, ev)
			"lash":
				for k in 2:
					draw_arc(hero, 34.0 + 17.0 * k, -0.9, 0.9, 20, Color(col if k == 0 else ev, 0.95 - 0.3 * k), 8.0 - 3.0 * k)
				for a in [-0.6, 0.1, 0.7]:
					_bit(tx, hero + Vector2.from_angle(a) * 72.0, 6.0, ev)
			"ray":
				var to := h + Vector2(62, -10)
				var from := hero + Vector2(12, -2)
				draw_line(from, to, Color(col, 0.35), 16.0)
				draw_line(from, to, col, 8.0)
				draw_line(from, to, Color(1, 1, 1, 0.85), 2.5)
				_glowbit(to, 22.0, ev)
				_bit(tx, to, 11.0, ev)
			_:  # bolt
				for k in 3:
					var at := hero + Vector2(36.0 + 30.0 * k, -12.0 + 12.0 * k if k < 2 else -8.0)
					var cc := col if k < 2 else ev
					draw_line(at - Vector2(18, 0), at, Color(cc, 0.4), 6.0)
					_glowbit(at, 17.0, cc)
					_bit(tx, at, 9.0, cc)
		CosmeticArt.draw_cell(self, hero, 14.0, worn_skin, 0.8, pal, _cell, _disc, _glow, 0.0, _cell_df, worn_shape)

	func _bit(tx: Texture2D, at: Vector2, r: float, col: Color) -> void:
		var h := r if tx == _disc else r * 1.4
		draw_texture_rect(tx, Rect2(at - Vector2(h, h), Vector2(h, h) * 2.0), false, col)

	func _glowbit(at: Vector2, r: float, col: Color) -> void:
		draw_texture_rect(_glow, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, 0.35))
