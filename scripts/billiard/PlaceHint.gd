extends Node2D
class_name PlaceHint
## Indicador de "bola en mano": anillo que late sobre tu tiradora + dedito que toca;
## al arrastrar, un círculo verde (sí cabe) o rojo (no cabe) sigue tu dedo.

var target := Vector2.ZERO      # dónde está la tiradora (pantalla)
var radius := 34.0
var dragging := false
var finger := Vector2.ZERO
var ok := true
var _t := 0.0
const INK := Color(0.07, 0.04, 0.1)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if dragging:
		var col := Color(0.4, 1.0, 0.5) if ok else Color(1.0, 0.35, 0.3)
		draw_circle(finger, radius, Color(col, 0.25))
		draw_arc(finger, radius, 0.0, TAU, 40, INK, 7.0, true)
		draw_arc(finger, radius, 0.0, TAU, 40, col, 4.0, true)
		# mira
		for a in range(4):
			var d := Vector2.from_angle(a * PI * 0.5 + _t * 2.0)
			draw_line(finger + d * (radius + 6), finger + d * (radius + 18), col, 4.0, true)
		return
	# anillos que laten hacia afuera
	for k in range(2):
		var ph := fposmod(_t * 1.1 + k * 0.5, 1.0)
		var r := radius * (1.0 + ph * 1.6)
		var a := (1.0 - ph) * 0.9
		draw_arc(target, r, 0.0, TAU, 40, Color(INK, a), 7.0, true)
		draw_arc(target, r, 0.0, TAU, 40, Color(1.0, 0.86, 0.2, a), 4.0, true)
	# insignia "mover" estilo botón de la UI (amarillo, tinta, labio), late tantito
	var pulse := 1.0 + 0.08 * sin(_t * 5.0)
	var R := 21.0 * pulse
	var c := target + Vector2(radius + 14.0, radius + 10.0)
	draw_circle(c + Vector2(0, 5), R + 4.0, INK)
	draw_circle(c, R + 4.0, INK)
	draw_circle(c + Vector2(0, 3.5), R, Color(0.78, 0.52, 0.14))
	draw_circle(c, R - 1.0, Color(0.98, 0.76, 0.30))
	draw_arc(c, R - 6.0, PI * 1.15, PI * 1.6, 12, Color(1, 1, 1, 0.55), 3.0, true)
	# cuatro flechas (mover)
	var L := R * 0.62
	draw_line(c + Vector2(-L + 3, 0), c + Vector2(L - 3, 0), INK, 3.5, true)
	draw_line(c + Vector2(0, -L + 3), c + Vector2(0, L - 3), INK, 3.5, true)
	for k in range(4):
		var d := Vector2.from_angle(k * PI * 0.5)
		var sd := Vector2(-d.y, d.x)
		var tip := c + d * L
		draw_colored_polygon(PackedVector2Array([tip, tip - d * 6.5 + sd * 5.5, tip - d * 6.5 - sd * 5.5]), INK)
