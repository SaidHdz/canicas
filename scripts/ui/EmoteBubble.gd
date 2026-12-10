extends Control
class_name EmoteBubble
## Globo de diálogo cómic con una frase rancia. Sirve en el perfil y en la partida
## (en partida sigue a una canica en pantalla y se va solo).

var text := ""
var fill := Color(0.98, 0.95, 0.88)
var tail := true
var font_px := 24
var follow: Node3D = null
var cam: Camera3D = null
var life := 0.0          # >0: desaparece después de estos segundos

var _lbl: Label
var _t := 0.0


static func make(p_text: String, px: int = 24) -> EmoteBubble:
	var b := EmoteBubble.new()
	b.text = p_text
	b.font_px = px
	return b


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	text = tr(text)   # se mide abajo: traducir antes de medir
	_lbl = Label.new()
	_lbl.text = text
	_lbl.add_theme_font_override("font", UiKit.FONT)
	_lbl.add_theme_font_size_override("font_size", font_px)
	_lbl.add_theme_color_override("font_color", UiBox.INK)
	_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lbl)
	# Una sola línea; si no cabe, se achica la letra
	var px := font_px
	while px > 14 and UiKit.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 300.0:
		px -= 2
	_lbl.add_theme_font_size_override("font_size", px)
	var tw_px := UiKit.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var w := tw_px + 36.0
	var h := float(px) * 1.3 + 18.0
	_lbl.position = Vector2(0, 2)
	_lbl.size = Vector2(w, h - 8.0)
	custom_minimum_size = Vector2(w, h + (16.0 if tail else 0.0))
	size = custom_minimum_size
	pivot_offset = Vector2(size.x * 0.5, size.y)
	if follow:
		scale = Vector2(0.3, 0.3)
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(self, "scale", Vector2.ONE * 1.08, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector2.ONE, 0.08)


func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.05)
	_t += dt
	if follow and cam:
		if not is_instance_valid(follow):
			queue_free()
			return
		var p := cam.unproject_position(follow.global_position + Vector3(0, 1.0, 0))
		var vs := get_viewport_rect().size
		position = Vector2(clampf(p.x - size.x * 0.5, 8.0, vs.x - size.x - 8.0), maxf(p.y - size.y - 18.0, 150.0))
		rotation = sin(_t * 9.0) * 0.03 * maxf(0.0, 1.0 - _t)
	if life > 0.0 and _t > life:
		modulate.a = maxf(0.0, 1.0 - (_t - life) * 5.0)
		if _t > life + 0.2:
			queue_free()


func _draw() -> void:
	var body := Rect2(Vector2.ZERO, Vector2(size.x, size.y - (16.0 if tail else 0.0)))
	if tail:
		var bx := size.x * 0.5
		var tri := PackedVector2Array([Vector2(bx - 14, body.end.y - 4), Vector2(bx + 10, body.end.y - 4), Vector2(bx - 6, size.y)])
		draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(-4, 0), tri[1] + Vector2(4, 0), tri[2] + Vector2(-1, 5)]), UiBox.INK)
	draw_style_box(UiBox.make(fill, 16, 4, 3), body)
	if tail:
		var bx2 := size.x * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(bx2 - 13, body.end.y - 8), Vector2(bx2 + 9, body.end.y - 8), Vector2(bx2 - 6, size.y - 2)]), fill)
