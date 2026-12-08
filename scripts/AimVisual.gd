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

	# Guía clara: puntos que no se pierden en la tierra + punta de flecha al final
	var count := indicator_points.size()
	var ink := Color(0.05, 0.04, 0.08, 0.9)
	for i in range(1, count - 1):
		var t := float(i) / float(count - 1)
		var dot_r := lerpf(8.0, 5.5, t)
		var pt := indicator_points[i]
		draw_circle(pt, dot_r + 3.0, ink)
		draw_circle(pt, dot_r, base_color)
	var tip := indicator_points[count - 1]
	var dir := (tip - indicator_points[count - 2]).normalized()
	if dir.length_squared() > 0.0:
		var side := Vector2(-dir.y, dir.x)
		var head := PackedVector2Array([tip + dir * 16.0, tip - dir * 8.0 + side * 15.0, tip - dir * 8.0 - side * 15.0])
		var head_o := PackedVector2Array([tip + dir * 22.0, tip - dir * 11.0 + side * 20.0, tip - dir * 11.0 - side * 20.0])
		draw_colored_polygon(head_o, ink)
		draw_colored_polygon(head, base_color)

	# Bajo el dedo: aro de fuerza (se llena al jalar) para saber cuánto falta para el máximo
	draw_line(drag_start_pos, drag_current_pos, Color(base_color.r, base_color.g, base_color.b, 0.45), 4.0, true)
	draw_arc(drag_start_pos, 24.0, 0.0, TAU, 32, Color(0.05, 0.04, 0.08, 0.55), 8.0, true)
	draw_arc(drag_start_pos, 24.0, -PI * 0.5, -PI * 0.5 + TAU * strength, 32, base_color, 5.0, true)
