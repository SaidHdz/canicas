@tool
extends StyleBox
class_name UiBox
## Caja del estilo de referencia (botones y tarjetas tipo Brawl/Clash):
## contorno fino de tinta + canto inferior más oscuro + cara de color con brillo arriba.
## Todo vectorial (StyleBoxFlat), así nunca se ve borroso ni con orillas transparentes.

const INK := Color(0.04, 0.05, 0.16)

var face: Color = Color(0.2, 0.55, 1.0)
var radius: float = 14.0
var outline: float = 3.0
var lip: float = 7.0           # alto del canto inferior
var shine: bool = true         # franja clara en la parte de arriba
var pressed: bool = false      # hundido: canto chico y cara más abajo
var ink: Color = INK


static func make(p_face: Color, p_radius: float = 14.0, p_lip: float = 7.0, p_outline: float = 3.0) -> UiBox:
	var b := UiBox.new()
	b.face = p_face
	b.radius = p_radius
	b.lip = p_lip
	b.outline = p_outline
	return b


func _flat(col: Color, r: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(int(maxf(0.0, r)))
	s.anti_aliasing = true
	s.anti_aliasing_size = 0.8
	return s


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var lip_now := lip * (0.35 if pressed else 1.0)
	var drop := lip - lip_now
	var outer := Rect2(rect.position + Vector2(0.0, drop), rect.size - Vector2(0.0, drop))
	# Contorno de tinta (todo el rectángulo)
	if outline > 0.0:
		_flat(ink, radius).draw(to_canvas_item, outer)
	var inner := outer.grow(-outline)
	# Canto inferior (color oscuro de la misma cara)
	if lip_now > 0.0:
		_flat(face.darkened(0.38), radius - outline).draw(to_canvas_item, inner)
	# Cara
	var face_rect := Rect2(inner.position, inner.size - Vector2(0.0, lip_now))
	_flat(face, radius - outline).draw(to_canvas_item, face_rect)
	# Brillo de arriba
	if shine and face_rect.size.y > 16.0:
		var sh := _flat(Color(1, 1, 1, 0.16), radius - outline - 2.0)
		var h := face_rect.size.y * 0.42
		sh.draw(to_canvas_item, Rect2(face_rect.position + Vector2(4.0, 3.0), Vector2(face_rect.size.x - 8.0, h)))
