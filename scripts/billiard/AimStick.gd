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
## Estilo de la UI: contorno de tinta grueso, caras planas y "labio" oscuro abajo como los botones.
const VIS := 64.0
const KNOB := 24.0


func _power_col(k: float) -> Color:
	if k < 0.5:
		return UiKit.GREEN.lerp(UiKit.YELLOW, k * 2.0)
	return UiKit.YELLOW.lerp(UiKit.CORAL, (k - 0.5) * 2.0)


func _draw() -> void:
	var a := _a * 0.55   # transparente: que no tape la mesa
	var pull := (base - knob)          # el tiro va al revés de la palanca (resortera)
	var k := clampf(pull.length() / max_pull, 0.0, 1.0)
	var cancel := pull.length() < deadzone
	var sk := VIS / max_pull
	var kn := base - pull * sk          # palanca en escala chica
	# --- base: plato hundido (tinta + navy translúcido + aro crema) ---
	draw_circle(base + Vector2(0, 5), VIS + 5.0, Color(INK, 0.35 * a))           # sombra
	draw_circle(base, VIS + 5.0, Color(INK, 0.6 * a))                            # contorno
	draw_circle(base, VIS, Color(UiKit.NAVY, 0.4 * a))                          # cara
	draw_arc(base, VIS - 4.0, 0.0, TAU, 48, Color(UiKit.CREAM, 0.35 * a), 3.0, true)  # aro interior
	# marcas de fuerza (4 muescas)
	for i in range(8):
		var d := Vector2.from_angle(i * TAU / 8.0)
		draw_line(base + d * (VIS - 12.0), base + d * (VIS - 5.0), Color(UiKit.CREAM, 0.3 * a), 3.0, true)
	# --- arco de fuerza alrededor (grueso, con tinta) ---
	if not cancel:
		var col := _power_col(k)
		var start_a := pull.angle() - PI * k
		var end_a := start_a + TAU * k
		draw_arc(base, VIS + 13.0, start_a, end_a, 40, Color(INK, 0.9 * a), 13.0, true)
		draw_arc(base, VIS + 13.0, start_a, end_a, 40, Color(col, a), 7.0, true)
		# flecha de tiro: chevron fuera del plato
		var dir := pull.normalized()
		var sd := Vector2(-dir.y, dir.x)
		var tip := base + dir * (VIS + 34.0 + 8.0 * k)
		var tri := PackedVector2Array([tip + dir * 14.0, tip - dir * 6.0 + sd * 13.0, tip - dir * 6.0 - sd * 13.0])
		var tri_o := PackedVector2Array([tip + dir * 20.0, tip - dir * 10.0 + sd * 18.0, tip - dir * 10.0 - sd * 18.0])
		draw_colored_polygon(tri_o, Color(INK, 0.9 * a))
		draw_colored_polygon(tri, Color(col, a))
	# --- palanca: botón redondo con labio ---
	var face := UiKit.CORAL if cancel else _power_col(k)
	draw_circle(kn + Vector2(0, 6), KNOB + 4.0, Color(INK, 0.9 * a))           # contorno + labio
	draw_circle(kn, KNOB + 4.0, Color(INK, 0.9 * a))
	draw_circle(kn + Vector2(0, 4), KNOB, Color(face.darkened(0.35), a))       # labio
	draw_circle(kn, KNOB, Color(face, a))                                      # cara
	draw_arc(kn + Vector2(-3, -4), KNOB * 0.62, deg_to_rad(200), deg_to_rad(260), 10, Color(1, 1, 1, 0.75 * a), 4.0, true)
	if cancel:
		var s := KNOB * 0.42
		draw_line(kn + Vector2(-s, -s), kn + Vector2(s, s), Color(INK, a), 6.0, true)
		draw_line(kn + Vector2(-s, s), kn + Vector2(s, -s), Color(INK, a), 6.0, true)
		draw_line(kn + Vector2(-s, -s), kn + Vector2(s, s), Color(1, 1, 1, a), 3.0, true)
		draw_line(kn + Vector2(-s, s), kn + Vector2(s, -s), Color(1, 1, 1, a), 3.0, true)
