extends Node2D
class_name AimVisual

var indicator_points: PackedVector2Array = PackedVector2Array()
var pull_vector: Vector2 = Vector2.ZERO
var max_pull: float = 210.0
var deadzone: float = 25.0
var is_aiming: bool = false
var drag_start_pos: Vector2 = Vector2.ZERO
var drag_current_pos: Vector2 = Vector2.ZERO


func update_aim_short(
	p_screen_points: PackedVector2Array,
	p_pull: Vector2,
	p_max_pull: float,
	p_deadzone: float,
	p_start: Vector2,
	p_current: Vector2
) -> void:
	indicator_points = p_screen_points
	pull_vector = p_pull
	max_pull = p_max_pull
	deadzone = p_deadzone
	drag_start_pos = p_start
	drag_current_pos = p_current
	is_aiming = true
	queue_redraw()


func clear_aim() -> void:
	is_aiming = false
	pull_vector = Vector2.ZERO
	indicator_points.clear()
	queue_redraw()


func _draw() -> void:
	if not is_aiming:
		return
	var pull_len := pull_vector.length()
	if pull_len < deadzone or indicator_points.size() < 2:
		return

	var strength := clampf(pull_len / max_pull, 0.0, 1.0)
	var base_color := Color.WHITE.lerp(Color(1.0, 0.24, 0.16), strength)

	# Short, rapidly-fading power pips near the marble only (no long trajectory guide)
	var count := indicator_points.size()
	for i in range(1, count):
		var t := float(i) / float(count - 1)
		var alpha := lerpf(0.92, 0.22, t)
		var dot_r := lerpf(7.5, 3.6, t)
		var pt := indicator_points[i]
		draw_circle(pt, dot_r + 2.2, Color(0.08, 0.07, 0.12, alpha * 0.75))
		draw_circle(pt, dot_r, Color(base_color.r, base_color.g, base_color.b, alpha))

	# Subtle touch-drag tension ring under the finger
	draw_arc(drag_start_pos, 20.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.34), 3.0, true)
	draw_line(drag_start_pos, drag_current_pos, Color(base_color.r, base_color.g, base_color.b, 0.30), 3.0, true)
