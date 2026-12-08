extends Control
class_name TazoBar
## Barra inferior de Tazos + medidor de Adrenalina (arte placeholder dibujado por código).
##
## Reglas móviles aplicadas (ui-ux-pro-max):
## - Chips de 100 px de canvas (~50 dp en un teléfono de 360 dp) y 14 px de separación.
## - Zona del pulgar: centrado abajo, dentro del margen seguro del FloatingHud.
## - El estado no depende solo del color: LISTO tiene aro dorado + rebote, cargando muestra
##   aro de progreso + costo, usado muestra la etiqueta "USADO".
## - Feedback al tocar: escala al presionar y vibración; tocar uno sin carga explica cuánto falta.

signal tazo_pressed(slot_idx: int)
signal tazo_denied(slot_idx: int, reason: String)

const PIXEL_FONT := preload("res://assets/fonts/PressStart2P-Regular.ttf")
const INK := Color(0.05, 0.04, 0.08, 1.0)
const GOLD := Color(1.0, 0.86, 0.22, 1.0)
const CHIP_SIZE := 100.0
const CHIP_GAP := 14.0
const METER_H := 22.0
const METER_GAP := 12.0
const BAR_W := CHIP_SIZE * 3.0 + CHIP_GAP * 2.0
const BAR_H := METER_H + METER_GAP + CHIP_SIZE + 6.0


class TazoChip extends Control:
	signal tapped(chip: TazoChip)

	var slot_idx: int = 0
	var tazo_id: String = ""
	var accent: Color = Color.WHITE
	var progress: float = 0.0 # 0..1 Adrenalina / costo
	var is_ready: bool = false
	var used: bool = false
	var interactive: bool = false

	var _name_label: Label = null
	var _cost_label: Label = null
	var _time: float = 0.0
	var _press_tween: Tween = null

	func _init(p_slot: int) -> void:
		slot_idx = p_slot
		custom_minimum_size = Vector2(CHIP_SIZE, CHIP_SIZE)
		size = Vector2(CHIP_SIZE, CHIP_SIZE)
		pivot_offset = size * 0.5
		mouse_filter = Control.MOUSE_FILTER_STOP
		_name_label = _make_label(10, Vector2(0.0, 34.0))
		_cost_label = _make_label(14, Vector2(0.0, 58.0))

	func _make_label(font_size: int, pos: Vector2) -> Label:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font", PIXEL_FONT)
		l.add_theme_font_size_override("font_size", font_size)
		l.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
		l.add_theme_color_override("font_outline_color", INK)
		l.add_theme_constant_override("outline_size", 6)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = pos
		l.size = Vector2(CHIP_SIZE, 20.0)
		add_child(l)
		return l

	func set_state(p_id: String, p_progress: float, p_ready: bool, p_used: bool, p_interactive: bool) -> void:
		var became_ready := p_ready and not is_ready and p_interactive
		tazo_id = p_id
		accent = TazoDB.get_color(p_id)
		progress = clampf(p_progress, 0.0, 1.0)
		is_ready = p_ready
		used = p_used
		interactive = p_interactive
		_name_label.text = TazoDB.get_display_name(p_id)
		# Nombres largos (BARRICADA, TERREMOTO) bajan a 8 px para caber en el chip
		_name_label.add_theme_font_size_override("font_size", 10 if _name_label.text.length() <= 8 else 8)
		# Palabras en 10 px (la fuente pixel es ancha); el costo numérico más grande
		if used:
			_set_cost_text("USADO", 10)
		elif is_ready:
			_set_cost_text("LISTO", 10)
		else:
			_set_cost_text(str(TazoDB.get_cost(p_id)), 14)
		# Brillo completo solo si de verdad lo puedes tocar ahora
		modulate.a = 1.0 if interactive and not used else 0.62
		if became_ready:
			_pop(1.18)
		queue_redraw()

	func _set_cost_text(txt: String, font_size: int) -> void:
		_cost_label.text = txt
		_cost_label.add_theme_font_size_override("font_size", font_size)

	func _process(delta: float) -> void:
		_time += delta
		if is_ready and interactive and not used:
			queue_redraw()

	func _pop(amount: float) -> void:
		if _press_tween and _press_tween.is_valid():
			_press_tween.kill()
		scale = Vector2.ONE * amount
		_press_tween = create_tween()
		_press_tween.tween_property(self, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func shake() -> void:
		if _press_tween and _press_tween.is_valid():
			_press_tween.kill()
		var base_x := position.x
		_press_tween = create_tween()
		for off in [8.0, -7.0, 5.0, -3.0, 0.0]:
			_press_tween.tween_property(self, "position:x", base_x + off, 0.04)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				scale = Vector2.ONE * 0.9
			else:
				scale = Vector2.ONE
				if Rect2(Vector2.ZERO, size).has_point(mb.position):
					tapped.emit(self)
			accept_event()

	func _draw() -> void:
		var c := size * 0.5
		var r := CHIP_SIZE * 0.5 - 6.0
		# Sombra dura estilo cómic
		draw_circle(c + Vector2(3.0, 5.0), r + 2.0, INK)
		# Aro dorado pulsante cuando está listo (forma + movimiento, no solo color)
		if is_ready and interactive and not used:
			var glow := 4.0 + 2.0 * sin(_time * 7.0)
			draw_circle(c, r + 2.0 + glow, GOLD)
		var fill := accent if (is_ready and not used) else accent.lerp(Color(0.30, 0.29, 0.36), 0.62)
		draw_circle(c, r, fill)
		# Disco interior (look de tazo)
		draw_circle(c, r * 0.62, fill.darkened(0.18))
		# Aro de progreso de Adrenalina
		if not is_ready and not used and progress > 0.0:
			draw_arc(c, r - 4.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 40, accent.lightened(0.25), 6.0, true)
		draw_arc(c, r, 0.0, TAU, 48, INK, 4.0, true)


var _chips: Array[TazoChip] = []
var _adrenaline: int = 0
var _shown_adrenaline: float = 0.0
var _costs: Array[int] = []
var _meter_label: Label = null
var _meter_pulse: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(BAR_W, BAR_H)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(3):
		var chip := TazoChip.new(i)
		chip.position = Vector2(i * (CHIP_SIZE + CHIP_GAP), METER_H + METER_GAP)
		chip.tapped.connect(_on_chip_tapped)
		add_child(chip)
		_chips.append(chip)

	_meter_label = Label.new()
	_meter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_label.add_theme_font_override("font", PIXEL_FONT)
	_meter_label.add_theme_font_size_override("font_size", 11)
	_meter_label.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
	_meter_label.add_theme_color_override("font_outline_color", INK)
	_meter_label.add_theme_constant_override("outline_size", 6)
	_meter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_meter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_meter_label.position = Vector2(0.0, 0.0)
	_meter_label.size = Vector2(BAR_W, METER_H)
	add_child(_meter_label)


## viewer == null oculta la barra.
## used_tazo_id: el Tazo que ya se activó este turno ("" si ninguno).
func refresh(viewer: Marble, interactive: bool, used_tazo_id: String) -> void:
	if viewer == null or viewer.deck.is_empty():
		visible = false
		return
	visible = true
	_adrenaline = viewer.adrenaline
	_costs.clear()
	for i in range(_chips.size()):
		var chip := _chips[i]
		if i >= viewer.deck.size():
			chip.visible = false
			continue
		chip.visible = true
		var id := String(viewer.deck[i])
		var cost := TazoDB.get_cost(id)
		_costs.append(cost)
		var can_use := viewer.can_afford_tazo(id) and viewer.is_tazo_usable(id) and not viewer.is_eliminated
		chip.set_state(id, float(_adrenaline) / float(cost), can_use, id == used_tazo_id, interactive)
	_meter_label.text = "ADRENALINA %d" % _adrenaline
	queue_redraw()


func pulse() -> void:
	_meter_pulse = 1.0


func is_point_on_chip(screen_pos: Vector2) -> bool:
	if not visible:
		return false
	for chip in _chips:
		if chip.visible and chip.get_global_rect().grow(6.0).has_point(screen_pos):
			return true
	return false


func _on_chip_tapped(chip: TazoChip) -> void:
	if chip.used:
		chip.shake()
		tazo_denied.emit(chip.slot_idx, "YA USASTE UN TAZO")
	elif not chip.interactive:
		chip.shake()
		tazo_denied.emit(chip.slot_idx, "ESPERA TU TURNO")
	elif not chip.is_ready:
		chip.shake()
		var falta := TazoDB.get_cost(chip.tazo_id) - _adrenaline
		tazo_denied.emit(chip.slot_idx, "FALTAN %d" % falta if falta > 0 else "NO DISPONIBLE")
	else:
		chip._pop(1.12)
		tazo_pressed.emit(chip.slot_idx)


func _process(delta: float) -> void:
	var target := float(_adrenaline)
	if absf(_shown_adrenaline - target) > 0.2 or _meter_pulse > 0.0:
		_shown_adrenaline = lerpf(_shown_adrenaline, target, clampf(delta * 8.0, 0.0, 1.0))
		_meter_pulse = maxf(0.0, _meter_pulse - delta * 3.0)
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, Vector2(BAR_W, METER_H))
	draw_rect(Rect2(rect.position + Vector2(3.0, 4.0), rect.size), INK)
	draw_rect(rect, Color(0.16, 0.14, 0.22))
	var frac := clampf(_shown_adrenaline / float(TazoDB.ADRENALINE_MAX), 0.0, 1.0)
	var fill_col := Color(1.0, 0.36, 0.20).lerp(GOLD, frac).lightened(0.35 * _meter_pulse)
	draw_rect(Rect2(rect.position, Vector2(BAR_W * frac, METER_H)), fill_col)
	# Marcas de costo de cada Tazo sobre el medidor
	for cost in _costs:
		var x := BAR_W * float(cost) / float(TazoDB.ADRENALINE_MAX)
		draw_line(Vector2(x, 2.0), Vector2(x, METER_H - 2.0), INK, 3.0)
	draw_rect(rect, INK, false, 4.0)
