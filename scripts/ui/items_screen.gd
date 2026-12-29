class_name ItemsScreen
extends VBoxContainer
## The shop's ITEMS page: a card per item (picture, one line, how many you
## have, BRING, a price). Two pockets go into a run; Items decides what is in
## them. Main only creates this node.

const GREEN := Color("#3ddc84")

var data: Dictionary
var pal: Dictionary
var wallet: Control  # Main's gold pill, counted down when you buy
var _grid: GridContainer


## An item's picture as a control, gently bobbing.
class Pic extends Control:
	var id := ""
	var t := 0.0
	var dim := false

	static func make(item_id: String, px: float) -> Pic:
		var p := Pic.new()
		p.id = item_id
		p.custom_minimum_size = Vector2(px, px)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.t = absf(item_id.hash() % 100) * 0.06
		return p

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var w := minf(size.x, size.y)
		var c := size / 2.0
		draw_set_transform(c + Vector2(0, sin(t * 2.2) * w * 0.03), 0.07 * sin(t * 1.7), Vector2.ONE)
		ItemArt.draw(self, id, Vector2.ZERO, w * 0.94, Color(1, 1, 1, 0.5) if dim else Color.WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func setup(game_data: Dictionary, palette: Dictionary, gold_pill: Control, back: Callable) -> void:
	data = game_data
	pal = palette
	wallet = gold_pill
	custom_minimum_size = Vector2(1180 if UiKit.wide else 640, 0)
	add_theme_constant_override("separation", 14)
	add_child(UiKit.header("ITEMS", pal.ui_accent, back, [wallet]))
	var hint := UiKit.label("Bring two kinds into a stage, up to %d of each. Using one uses it up." % int(data.items.max_uses), 22, Color(pal.text, 0.75))
	add_child(hint)
	_grid = GridContainer.new()
	_grid.columns = 3 if UiKit.wide else 1
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 14)
	add_child(_grid)
	_build()


func _build() -> void:
	UiKit.clear(_grid)
	var bring := Items.slots(Save.profile, data)
	for it in Items.list(data):
		_grid.add_child(_card(it, bring))


func _card(it: Dictionary, bring: Array) -> Control:
	var id := str(it.id)
	var have := Items.count(Save.profile, id)
	var col := GameData.color(str(it.color))
	var in_pocket := bring.has(id)
	var p := UiKit.panel(Color("#2a1f4a"), Color(col, 0.95) if in_pocket else Color(col, 0.35), 22, 16)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: BoxContainer = VBoxContainer.new() if UiKit.wide else HBoxContainer.new()
	box.add_theme_constant_override("separation", 10 if UiKit.wide else 16)
	p.add_child(box)
	var pic := Pic.make(id, 170.0 if UiKit.wide else 150.0)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	var nm := UiKit.display(UiKit.label(str(it.name), 32, Color.WHITE), 7)
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(nm)
	top.add_child(UiKit.chip("x%d" % have, col if have > 0 else Color("#4a4462"), Color(0.1, 0.06, 0.15) if have > 0 else Color(1, 1, 1, 0.6), 24))
	v.add_child(top)
	var txt := UiKit.label(str(it.text), 21, Color(pal.text, 0.9))
	txt.custom_minimum_size = Vector2(300 if UiKit.wide else 380, 66)
	txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(txt)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var br: Control
	if in_pocket:  # not a greyed-out button: it is coming with you
		br = UiKit.panel(Color(col.darkened(0.72), 0.95), Color(col, 0.85), 18, 6)
		var pl := UiKit.display(UiKit.label("IN POCKET %d" % (bring.find(id) + 1), 23, col), 5)
		pl.autowrap_mode = TextServer.AUTOWRAP_OFF
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		br.add_child(pl)
	else:
		var bb := UiKit.button("BRING", func() -> void:
			if Items.bring(Save.profile, data, id):
				Save.write()
				Sfx.play("upgrade", 0.0, 1.2)
				_build(), 66, "secondary")
		bb.disabled = have == 0
		bb.set_meta("nav_id", "bring_" + id)
		bb.add_theme_font_size_override("font_size", UiKit.fs(23))
		br = bb
	var price := int(it.price)
	var buy := UiKit.button("%d GOLD" % price, _buy.bind(id), 66, "positive")
	buy.disabled = Save.gold < price or have >= int(data.items.max_owned)
	buy.set_meta("nav_id", "buy_" + id)
	buy.add_theme_font_size_override("font_size", UiKit.fs(23))
	for b: Control in [br, buy]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 10
		row.add_child(b)
	return p


func _buy(id: String) -> void:
	if not Items.buy(Save.profile, data, id, Save.now()):
		Sfx.play("deny", 0.0)
		return
	Save.write()
	Sfx.play("chest", 0.0, 1.2)
	Sfx.vibrate(30)
	Analytics.event("item_buy", {"id": id})
	var l: Label = wallet.find_children("*", "Label", true, false)[0]
	l.text = str(Save.gold)
	_build()
