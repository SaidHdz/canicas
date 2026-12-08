extends RefCounted
class_name UiKit
## Piezas de UI reutilizables (placeholder con estilo cómic: tinta gruesa, colores planos).
## Reglas mobile: toques >= 56 px, separación >= 8 px, texto de cuerpo >= 12 px.

const FONT := preload("res://assets/fonts/PressStart2P-Regular.ttf")
const INK := Color(0.05, 0.04, 0.08, 1.0)
const CREAM := Color(0.95, 0.89, 0.85)
const CORAL := Color(1.0, 0.39, 0.38)
const BG := Color(0.17, 0.14, 0.20)
const PANEL := Color(0.25, 0.21, 0.30)
const GREEN := Color(0.20, 0.74, 0.36)
const YELLOW := Color(1.0, 0.80, 0.22)
const BLUE := Color(0.20, 0.56, 0.95)
const MIN_TOUCH := 56.0


static func label(text: String, size: int = 14, color: Color = Color.WHITE, outline: int = 6) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, bg: Color, size: int = 14, min_h: float = MIN_TOUCH) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(MIN_TOUCH, min_h)
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", INK)
	b.add_theme_constant_override("outline_size", 6)
	b.focus_mode = Control.FOCUS_NONE
	GameConfig.style_comic_button(b, bg)
	return b


static func panel(bg: Color = PANEL, radius: int = 14, pad: float = 14.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, radius, pad))
	return p


static func box(bg: Color, radius: int = 14, pad: float = 14.0, border: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(border)
	sb.border_color = INK
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0.03, 0.02, 0.05, 0.85)
	sb.shadow_offset = Vector2(3, 5)
	sb.shadow_size = 1
	return sb


## Toast breve para avisos ("PRÓXIMAMENTE", "FALTAN 30", etc.)
static func toast(parent: Control, text: String, y: float = 0.62) -> void:
	var l := label(text, 16, YELLOW, 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.z_index = 50
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 40.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.5)
	tw.tween_callback(l.queue_free)


## Pequeño "pop" al tocar (feedback inmediato)
static func press_pop(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	c.scale = Vector2.ONE * 0.92
	tw.tween_property(c, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
