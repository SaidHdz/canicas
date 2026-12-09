extends SceneTree
var f := 0
var m
var b
func _process(_d) -> bool:
	f += 1
	if f == 2:
		m = load("res://scenes/Billiard.tscn").instantiate()
		root.add_child(m)
	if f == 10:
		m.current = 0
		m._ai_pending = false
		var own = null
		for x in m.balls:
			if m.ball_owner[x.get_instance_id()] == 0: own = x; break
		b = own
		var pk: Vector2 = m.pockets[0]
		b.global_position = Vector3(pk.x + 2.2, 0.58, pk.y + 2.2)
		b.linear_velocity = Vector3(-4.0, 0, -4.0)
		m.state = m.State.MOVING
		m._shot_pocketed.clear(); m._shot_elapsed = 0.5
	if f == 150:
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://_tmp_test/r0.png"))
	if f == 420:
		print("scores=", m.scores, " state=", m.state, " cur=", m.current, " spinning=", m._spinning)
		quit()
	return false
