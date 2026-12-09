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


## Se dibuja chiquito (VIS px de radio) aunque el jalón real llegue a max_pull: no tapa la mesa.
const VIS := 62.0


func _draw() -> void:
	var a := _a * 0.8
	var pull := (base - knob)          # el tiro va al revés de la palanca (resortera)
	var k := clampf(pull.length() / max_pull, 0.0, 1.0)
	var cancel := pull.length() < deadzone
	var sk := VIS / max_pull
	var kn := base - pull * sk          # palanca en escala chica
	# base
	draw_circle(base, VIS, Color(1, 1, 1, 0.06 * a))
	draw_arc(base, VIS, 0.0, TAU, 40, Color(INK, 0.3 * a), 4.0, true)
	draw_arc(base, VIS, 0.0, TAU, 40, Color(1, 1, 1, 0.28 * a), 2.0, true)
	var dz := maxf(deadzone * sk, 9.0)
	if cancel:
		draw_circle(base, dz + 4.0, Color(1, 0.35, 0.3, 0.3 * a))
		var s := dz * 0.5
		draw_line(base + Vector2(-s, -s), base + Vector2(s, s), Color(1, 1, 1, 0.8 * a), 3.0, true)
		draw_line(base + Vector2(-s, s), base + Vector2(s, -s), Color(1, 1, 1, 0.8 * a), 3.0, true)
	else:
		var col := Color(0.45, 1.0, 0.45).lerp(Color(1.0, 0.85, 0.2), minf(k * 2.0, 1.0))
		if k > 0.5:
			col = Color(1.0, 0.85, 0.2).lerp(Color(1.0, 0.3, 0.25), (k - 0.5) * 2.0)
		var start_a := pull.angle() - PI * k
		draw_arc(base, VIS + 6.0, start_a, start_a + TAU * k, 36, Color(INK, 0.45 * a), 7.0, true)
		draw_arc(base, VIS + 6.0, start_a, start_a + TAU * k, 36, Color(col, 0.85 * a), 4.0, true)
	# palanca
	draw_line(base, kn, Color(1, 1, 1, 0.2 * a), 5.0, true)
	draw_circle(kn, 19.0, Color(INK, 0.35 * a))
	draw_circle(kn, 16.0, Color(1, 1, 1, 0.4 * a))
	draw_circle(kn + Vector2(-5, -5), 5.0, Color(1, 1, 1, 0.45 * a))
