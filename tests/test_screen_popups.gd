extends TestCase
## A menu screen's popup lives on the menu layer, outside the screen: it must
## go when the screen goes (QA Q2 found a Lab/shop popup floating over the
## home menu after the cheat menu closed, whose X then called a freed screen).


func _pal(d: Dictionary) -> Dictionary:
	var pal := {}
	for k in d.balance.palette:
		pal[k] = GameData.color(d.balance.palette[k])
	return pal


func _drop(layer: Control, screen: Control) -> void:
	layer.remove_child(screen)
	screen.free()


func test_lab_popup_goes_with_the_lab() -> void:
	var d := data()
	var layer := Control.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(layer)
	var lab := LabScreen.new()
	lab.setup(d.lab, _pal(d), layer, func() -> void: pass)
	layer.add_child(lab)
	var b: Dictionary = d.lab.branches[0]
	lab._open(b.nodes[0], b)
	var p: Control = lab._popup
	check(p != null and p.get_parent() == layer, "the popup is on the layer")
	_drop(layer, lab)
	check(not is_instance_valid(p) or p.is_queued_for_deletion(), "the popup goes with the Lab")
	layer.free()


func test_shop_popup_goes_with_the_shop() -> void:
	var d := data()
	var layer := Control.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(layer)
	var shop := MetaShop.new()
	var items: Array = d.meta
	shop.setup(items, _pal(d), layer, func() -> void: pass)
	layer.add_child(shop)
	shop._open(items[0])
	var p: Control = shop._popup
	check(p != null and p.get_parent() == layer, "the popup is on the layer")
	_drop(layer, shop)
	check(not is_instance_valid(p) or p.is_queued_for_deletion(), "the popup goes with the shop")
	layer.free()
