extends SceneTree
var f := 0
var m
func _initialize():
	root.size = Vector2i(720, 1280)
	m = load("res://scenes/menu/Menu.tscn").instantiate()
	root.add_child(m)
func _process(_d) -> bool:
	f += 1
	if f == 30: m._go_to(2)
	if f == 60:
		var ds = m._screens[2]
		ds._deck_cards[0].pressed.emit()
	if f == 110:
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_tmp_test/deck.png")); quit()
	return false
