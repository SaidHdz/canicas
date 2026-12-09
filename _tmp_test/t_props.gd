extends SceneTree
var f := 0
var m
var k := 0
func _process(_d) -> bool:
	f += 1
	if f == 2:
		seed(7)
		m = load("res://scenes/Billiard.tscn").instantiate()
		root.add_child(m)
	if f > 2 and f % 40 == 0:
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_tmp_test/p%d.png" % k))
		k += 1
		if k >= 4:
			quit()
		else:
			m._ai_pending = false
			m.start_round()
			m._ai_pending = false
	return false
