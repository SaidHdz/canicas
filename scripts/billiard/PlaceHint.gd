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
	# dedito que toca (bota hacia el anillo)
	var bob := absf(sin(_t * 4.0)) * 18.0
	var tip := target + Vector2(radius * 0.9, radius * 0.9 + bob)
	var body := PackedVector2Array([tip, tip + Vector2(-10, 22), tip + Vector2(-6, 52), tip + Vector2(22, 52), tip + Vector2(24, 22), tip + Vector2(10, 4)])
	var outline := PackedVector2Array()
	for p in body:
		outline.append(tip + (p - tip) * 1.15 + Vector2(-1.5, -1))
	draw_colored_polygon(outline, INK)
	draw_colored_polygon(body, Color(1.0, 0.92, 0.82))
	draw_circle(tip + Vector2(0, 8), 7.0, Color(1.0, 0.8, 0.7))
	if bob < 3.0:
		draw_arc(tip, 14.0, 0.0, TAU, 20, Color(1, 1, 1, 0.8), 3.0, true)
