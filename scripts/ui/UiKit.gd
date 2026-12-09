extends RefCounted
class_name UiKit
## Kit de UI del menú: estilo "juego móvil" (fondo azul, botones gruesos con canto 3D,
## paneles azul marino, fuente Lilita One, íconos planos con contorno).
## Reglas mobile: toques >= 56 px, separación >= 8 px, feedback al presionar.

const FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf")
const ICON_DIR := "res://assets/ui/game_icons/"

## Paleta "rancia": colores empolvados como las mesas (fieltro gastado, banda de madera, cuadros oscuros).
const NAVY := Color(0.11, 0.07, 0.13)
const PANEL := Color(0.20, 0.13, 0.24, 0.80)
const PANEL_SOLID := Color(0.33, 0.23, 0.40)
const BG_TOP := Color(0.25, 0.17, 0.30)
const BG_BOTTOM := Color(0.18, 0.12, 0.22)
const YELLOW := Color(0.98, 0.76, 0.30)
const GREEN := Color(0.47, 0.68, 0.30)
const BLUE := Color(0.29, 0.55, 0.60)
const CORAL := Color(0.88, 0.40, 0.35)
const PURPLE := Color(0.58, 0.40, 0.74)
const CREAM := Color(0.94, 0.86, 0.74)
const GREY := Color(0.45, 0.39, 0.48)
const MIN_TOUCH := 56.0
## Color de etiqueta por rareza (Básico, Normal, Raro, Épico)
const RARITY_COLORS := {
	"BASICO": Color(0.55, 0.62, 0.78), "NORMAL": Color(0.36, 0.78, 0.22),
	"RARO": Color(0.25, 0.60, 1.0), "EPICO": Color(0.70, 0.36, 1.0),
}
# Compatibilidad con código viejo
const INK := NAVY
const BG := Color(0.17, 0.14, 0.20)


## Íconos cartoon apagados a pedido del usuario (2026-12-09): se rediseñan después.
## Con esto en false, icon() devuelve null y los botones quedan solo con texto.
const ICONS_ENABLED := false
## Flechas y palomita que sí hacen falta para entender un botón sin ícono.
const ICON_TEXT := {"flecha_izq": "<", "flecha_der": ">", "check": "OK"}


static func icon(name: String) -> Texture2D:
	if Icon3D.handles(name):
		return Icon3D.get_texture(name)   # moneda y canica: modelos 3D reales
	if not ICONS_ENABLED:
		return null
	var svg := ICON_DIR + name + ".svg"
	if ResourceLoader.exists(svg):
		return load(svg) as Texture2D
	return load(ICON_DIR + name + ".png") as Texture2D


static func label(text: String, size: int = 22, color: Color = Color.WHITE, outline: int = 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", NAVY)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_shadow_color", Color(NAVY, 0.8))
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Botón grueso: cara de color con canto inferior más oscuro; al presionar se "hunde".
static func button(text: String, bg: Color, size: int = 24, min_h: float = MIN_TOUCH, icon_name: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(MIN_TOUCH, min_h)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", size)
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_color_override("font_outline_color", NAVY)
	b.add_theme_constant_override("outline_size", 8)
	b.add_theme_constant_override("h_separation", 10)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# Siempre limitar el ícono (también si se asigna después): cabe en el alto útil
	b.add_theme_constant_override("icon_max_width", int(clampf(min_h - (40.0 if min_h >= 92.0 else 30.0), 24.0, 56.0)))
	if icon_name != "":
		b.icon = icon(icon_name)
		if b.icon == null and text == "" and ICON_TEXT.has(icon_name):
			b.text = String(ICON_TEXT[icon_name])
	style_button(b, bg)
	b.button_down.connect(func() -> void: press_pop(b))
	return b


## Estilo de referencia (panel de Brawl/Clash que pasó el usuario): botones lisos con contorno
## fino de tinta, canto inferior oscuro y brillo arriba; tarjetas iguales en azul.
## Todo vectorial (UiBox), sin texturas: nunca se ve borroso.


## Tarjetas, paneles y muestras de color.
static func skin_box(tint: Color, pad: float = 10.0) -> StyleBox:
	var sb := UiBox.make(Color(tint, 1.0), 16.0, 6.0, 3.0)
	sb.content_margin_left = 10.0 + pad
	sb.content_margin_right = 10.0 + pad
	sb.content_margin_top = 8.0 + pad
	sb.content_margin_bottom = 14.0 + pad
	return sb


static func _skin_box(b: Button, tint: Color, pressed: bool) -> StyleBox:
	var big := b.custom_minimum_size.y >= 92.0
	var sb := UiBox.make(tint, 16.0 if big else 12.0, 9.0 if big else 6.0, 3.0)
	sb.pressed = pressed
	var press := (sb.lip * 0.65) if pressed else 0.0
	sb.content_margin_left = 18.0 if big else 12.0
	sb.content_margin_right = 18.0 if big else 12.0
	sb.content_margin_top = (10.0 if big else 6.0) + press
	sb.content_margin_bottom = (10.0 if big else 6.0) + sb.lip - press
	return sb


static func style_button(b: Button, bg: Color, _radius: int = 18) -> void:
	b.add_theme_stylebox_override("normal", _skin_box(b, bg, false))
	b.add_theme_stylebox_override("hover", _skin_box(b, bg.lightened(0.08), false))
	b.add_theme_stylebox_override("pressed", _skin_box(b, bg.darkened(0.06), true))
	b.add_theme_stylebox_override("hover_pressed", _skin_box(b, bg.darkened(0.06), true))
	b.add_theme_stylebox_override("disabled", _skin_box(b, GREY, false))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_outline_color", UiBox.INK)


## Botón con ícono arriba y texto abajo (pestañas, ranuras). El ícono se ajusta al alto
## libre que deja el texto para que nada choque con el borde.
static func button_vertical(text: String, bg: Color, size: int, min_h: float, icon_name: String) -> Button:
	var b := button(text, bg, size, min_h, icon_name)
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("h_separation", 2)
	var usable := min_h - (40.0 if min_h >= 92.0 else 30.0)
	var icon_px := usable - (float(size) * 0.95 if text != "" else 0.0) + 4.0
	b.add_theme_constant_override("icon_max_width", int(clampf(icon_px, 20.0, 64.0)))
	return b


static func box(bg: Color, radius: int = 18, pad: float = 14.0, border: int = 0, border_col: Color = NAVY) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.set_content_margin_all(pad)
	return sb


static func panel(bg: Color = PANEL, radius: int = 18, pad: float = 14.0) -> PanelContainer:
	var p := PanelContainer.new()
	if bg.a >= 0.99:
		p.add_theme_stylebox_override("panel", skin_box(bg, pad - 6.0))
	else:
		# Panel de fondo: ciruela oscuro translúcido, liso y redondeado
		var sb := box(Color(0.10, 0.06, 0.12, 0.55), 16, pad)
		p.add_theme_stylebox_override("panel", sb)
	return p


## Píldora de moneda: ícono que sobresale a la izquierda + cantidad sobre fondo oscuro.
static func currency_pill(icon_name: String, text: String) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(170, 58)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", box(Color(0.06, 0.06, 0.20, 0.92), 12, 0))
	pill.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pill.offset_left = 26
	pill.offset_top = 8
	pill.offset_bottom = -8
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pill)
	var l := label(text, 24, Color.WHITE, 6)
	l.name = "Amount"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_right = -14
	root.add_child(l)
	var ic := TextureRect.new()
	ic.texture = icon(icon_name)
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.position = Vector2(0, 0)
	ic.size = Vector2(58, 58)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ic)
	if ic.texture == null:
		# Sin ícono: una ficha geométrica simple del color de la moneda
		var dot := CurrencyDot.new()
		dot.col = YELLOW if icon_name.begins_with("moneda") else Color(0.55, 0.85, 1.0)
		dot.position = Vector2(6, 6)
		dot.size = Vector2(46, 46)
		ic.add_child(dot)
	return root


class CurrencyDot extends Control:
	var col: Color = Color.WHITE

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		draw_circle(c + Vector2(0, 3), r, UiBox.INK)
		draw_circle(c, r, UiBox.INK)
		draw_circle(c, r - 3.0, col)
		draw_circle(c + Vector2(-r * 0.28, -r * 0.3), r * 0.22, Color(1, 1, 1, 0.55))


## Etiqueta chica de color (rareza, "LISTO", etc.)
static func tag(text: String, bg: Color, size: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(bg, 8, 0)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 4
	sb.set_border_width_all(2)
	sb.border_width_bottom = 4
	sb.border_color = bg.darkened(0.4)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(label(text, size, Color.WHITE, 6))
	return p


## Fondo azul degradado para escenas 3D: un plano grande pegado detrás de la cámara.
## (En Compatibility, BG_CANVAS se oscurecía al dibujar ciertos objetos.)
static func add_gradient_background(cam: Camera3D) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(400, 400)
	mi.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/ui_backdrop.gdshader")
	mat.render_priority = -100
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, 0, -150)
	cam.add_child(mi)


static func toast(parent: Control, text: String, y: float = 0.5) -> void:
	var l := label(text, 30, YELLOW, 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.z_index = 50
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 50.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.5)
	tw.tween_callback(l.queue_free)


static func press_pop(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	c.scale = Vector2.ONE * 0.94
	tw.tween_property(c, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Suelta las conexiones (lambdas incluidas) que `obj` hizo a señales de GameConfig.
## Llamar en _exit_tree: si no, al cambiar de escena las lambdas quedan apuntando a nodos liberados.
static func disconnect_from_config(obj: Object) -> void:
	var gc := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameConfig")
	if gc == null:
		return
	for sig in gc.get_signal_list():
		for c in gc.get_signal_connection_list(sig["name"]):
			var cb: Callable = c["callable"]
			if cb.get_object() == obj or not cb.is_valid():
				gc.disconnect(sig["name"], cb)
