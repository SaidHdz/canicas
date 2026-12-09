extends Control
class_name StarRow
## Fila de 3 estrellas (llenas / vacías) dibujadas en vector, estilo panel del juego.

var stars: int = 0:
	set(v):
		stars = v
		queue_redraw()
var star_size: float = 40.0


func _init(p_size: float = 40.0) -> void:
	star_size = p_size
	custom_minimum_size = Vector2(p_size * 3.3, p_size * 1.05)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func star_points(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(10):
		var a := -PI * 0.5 + PI * float(i) / 5.0
		var rr := r if i % 2 == 0 else r * 0.46
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts


func _draw() -> void:
	var r := star_size * 0.5
	var gap := star_size * 1.1
	var x0 := size.x * 0.5 - gap
	for i in range(3):
		var c := Vector2(x0 + gap * i, size.y * 0.5 + (0.0 if i == 1 else 4.0))
		var big := r * (1.12 if i == 1 else 1.0)
		var outline := star_points(c, big + 3.5)
		draw_colored_polygon(outline, UiBox.INK)
		var fill := UiKit.YELLOW if i < stars else Color(0.22, 0.24, 0.42)
		draw_colored_polygon(star_points(c, big), fill)
		if i < stars:
			draw_colored_polygon(star_points(c + Vector2(-big * 0.12, -big * 0.14), big * 0.42), fill.lightened(0.45))
