extends Node2D
class_name AimStick
## Joystick virtual (semitransparente) que aparece donde presionas para apuntar.
## La palanca sigue tu dedo; el aro marca la fuerza; regresar al centro = cancelar.

var base := Vector2.ZERO
var knob := Vector2.ZERO
var max_pull := 210.0
var deadzone := 25.0
var _a := 0.0          # opacidad animada (aparece/desaparece)
var _on := false
const INK := Color(0.07, 0.04, 0.1)


func _init() -> void:
	visible = false
	set_process(false)


func start(p: Vector2, p_max: float, p_dead: float) -> void:
	base = p
	knob = p
	max_pull = p_max
	deadzone = p_dead
	_on = true
	visible = true
	set_process(true)
	queue_redraw()


func move(p: Vector2) -> void:
	var d := p - base
	knob = base + d.limit_length(max_pull)
	queue_redraw()


func stop() -> void:
	_on = false


func _process(delta: float) -> void:
	_a = move_toward(_a, 1.0 if _on else 0.0, delta * (10.0 if _on else 6.0))
	if not _on and _a <= 0.0:
		visible = false
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var a := _a
	var pull := (base - knob)          # el tiro va al revés de la palanca (resortera)
	var k := clampf(pull.length() / max_pull, 0.0, 1.0)
	var cancel := pull.length() < deadzone
	# base
	draw_circle(base, max_pull, Color(1, 1, 1, 0.07 * a))
	draw_arc(base, max_pull, 0.0, TAU, 56, Color(INK, 0.35 * a), 6.0, true)
	draw_arc(base, max_pull, 0.0, TAU, 56, Color(1, 1, 1, 0.3 * a), 3.0, true)
	# zona de cancelar
	draw_circle(base, deadzone, Color(1, 0.35, 0.3, (0.28 if cancel else 0.12) * a))
	if cancel:
		var s := deadzone * 0.45
		draw_line(base + Vector2(-s, -s), base + Vector2(s, s), Color(1, 1, 1, 0.8 * a), 4.0, true)
		draw_line(base + Vector2(-s, s), base + Vector2(s, -s), Color(1, 1, 1, 0.8 * a), 4.0, true)
	else:
		# aro de fuerza (verde -> amarillo -> rojo)
		var col := Color(0.45, 1.0, 0.45).lerp(Color(1.0, 0.85, 0.2), minf(k * 2.0, 1.0))
		if k > 0.5:
			col = Color(1.0, 0.85, 0.2).lerp(Color(1.0, 0.3, 0.25), (k - 0.5) * 2.0)
		var start_a := pull.angle() - PI * k
		draw_arc(base, max_pull + 10.0, start_a, start_a + TAU * k, 48, Color(INK, 0.5 * a), 11.0, true)
		draw_arc(base, max_pull + 10.0, start_a, start_a + TAU * k, 48, Color(col, 0.85 * a), 7.0, true)
		# flecha hacia donde sale el tiro
		var dir := pull.normalized()
		var tip := base + dir * (max_pull * 0.55 + 40.0 * k)
		var sd := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([tip + dir * 22.0, tip + sd * 16.0, tip - sd * 16.0]), Color(col, 0.75 * a))
	# palanca
	draw_line(base, knob, Color(1, 1, 1, 0.25 * a), 10.0, true)
	draw_circle(knob, 34.0, Color(INK, 0.4 * a))
	draw_circle(knob, 30.0, Color(1, 1, 1, 0.45 * a))
	draw_circle(knob + Vector2(-9, -9), 9.0, Color(1, 1, 1, 0.5 * a))
