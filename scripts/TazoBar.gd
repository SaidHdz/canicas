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

const INK := Color(0.05, 0.04, 0.08, 1.0)
const GOLD := Color(1.0, 0.86, 0.22, 1.0)
const CHIP_SIZE := 100.0
const CHIP_GAP := 14.0
const METER_H := 30.0
const METER_GAP := 12.0
const BAR_W := CHIP_SIZE * 3.0 + CHIP_GAP * 2.0
const BAR_H := METER_H + METER_GAP + CHIP_SIZE + 6.0


class TazoChip extends Control:
	signal tapped(chip: TazoChip)
	signal held(chip: TazoChip, on: bool)
	var _down_t := -1.0
	var _held := false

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
	var _art: Texture2D = null
	var _cost: int = 0
	var _material: String = ""

	func _init(p_slot: int) -> void:
		slot_idx = p_slot
		custom_minimum_size = Vector2(CHIP_SIZE, CHIP_SIZE)
		size = Vector2(CHIP_SIZE, CHIP_SIZE)
		pivot_offset = size * 0.5
		mouse_filter = Control.MOUSE_FILTER_STOP
		_name_label = _make_label(15, Vector2(0.0, CHIP_SIZE - 24.0))
		_cost_label = _make_label(18, Vector2(CHIP_SIZE * 0.5 - 6.0, -6.0))
		_cost_label.size = Vector2(CHIP_SIZE * 0.5 + 10.0, 24.0)

	func _make_label(font_size: int, pos: Vector2) -> Label:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font", UiKit.FONT)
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
		_name_label.text = tr(TazoDB.get_display_name(p_id))
		# Nombres largos (BARRICADA, TERREMOTO) bajan a 8 px para caber en el chip
		_name_label.add_theme_font_size_override("font_size", 15 if _name_label.text.length() <= 8 else 12)
		# Palabras en 10 px (la fuente pixel es ancha); el costo numérico más grande
		if used:
			_set_cost_text("USADO", 14)
		elif is_ready:
			_set_cost_text("LISTO", 15)
		else:
			_set_cost_text(str(_cost), 18)
		_art = TazoIcons.get_texture(p_id, _material)
		# Brillo completo solo si de verdad lo puedes tocar ahora
		modulate.a = 1.0 if interactive and not used else 0.62
		if became_ready:
			_pop(1.18)
		queue_redraw()

	func _set_cost_text(txt: String, font_size: int) -> void:
		_cost_label.text = txt
		_cost_label.add_theme_font_size_override("font_size", font_size)

	func _process(delta: float) -> void:
		# Dejar presionado = ver qué hace (sin usarlo)
		if _down_t >= 0.0:
			_down_t += delta / maxf(Engine.time_scale, 0.05)
			if _down_t > 0.35 and not _held:
				_held = true
				held.emit(self, true)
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
				_down_t = 0.0
			else:
				scale = Vector2.ONE
				var was_held := _held
				_down_t = -1.0
				if _held:
					_held = false
					held.emit(self, false)
				if not was_held and Rect2(Vector2.ZERO, size).has_point(mb.position):
					tapped.emit(self)
			accept_event()

	func _draw() -> void:
		var c := size * 0.5 - Vector2(0.0, 6.0)
		var r := CHIP_SIZE * 0.5 - 10.0
		# Aro dorado pulsante cuando está listo (forma + movimiento, no solo color)
		if is_ready and interactive and not used:
			var glow := 4.0 + 2.0 * sin(_time * 7.0)
			draw_circle(c, r + 4.0 + glow, GOLD)
			draw_arc(c, r + 4.0 + glow, 0.0, TAU, 48, INK, 3.0, true)
		# El Tazo real (modelo 3D con su material)
		if _art:
			var side := r * 2.9
			var tint := Color.WHITE if (is_ready and not used) else Color(0.55, 0.55, 0.62)
			draw_texture_rect(_art, Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side)), false, tint)
		else:
			draw_circle(c, r, accent)
		# Aro de progreso de Adrenalina
		if not is_ready and not used and progress > 0.0:
			draw_arc(c, r + 3.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 40, INK, 9.0, true)
			draw_arc(c, r + 3.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 40, GOLD, 5.0, true)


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
		chip.held.connect(_on_chip_held)
		add_child(chip)
		_chips.append(chip)

	_meter_label = Label.new()
	_meter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter_label.add_theme_font_override("font", UiKit.FONT)
	_meter_label.add_theme_font_size_override("font_size", 19)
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
		var cost := viewer.tazo_cost(id)
		chip._cost = cost
		chip._material = "" if viewer.is_bot else GameConfig.get_tazo_material(id)
		_costs.append(cost)
		var can_use := viewer.can_afford_tazo(id) and viewer.is_tazo_usable(id) and not viewer.is_eliminated
		chip.set_state(id, float(_adrenaline) / float(cost), can_use, id == used_tazo_id, interactive)
	_meter_label.text = tr("ADRENALINA %d") % _adrenaline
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


## Lo pone la partida: refresca el estado real antes de decidir un toque (evita botones "apagados" viejos).
var refresher: Callable


func _on_chip_tapped(chip: TazoChip) -> void:
	if refresher.is_valid():
		refresher.call()
	if chip.used:
		chip.shake()
		tazo_denied.emit(chip.slot_idx, "YA USASTE UN TAZO")
	elif not chip.interactive:
		chip.shake()
		tazo_denied.emit(chip.slot_idx, "ESPERA TU TURNO")
	elif not chip.is_ready:
		chip.shake()
		var falta := chip._cost - _adrenaline
		tazo_denied.emit(chip.slot_idx, tr("FALTAN %d") % falta if falta > 0 else "NO DISPONIBLE")
		show_tip(chip, 1.6)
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
	# Medidor al estilo del menú: cápsula azul marino con contorno de tinta y sombra desplazada
	var rect := Rect2(Vector2.ZERO, Vector2(BAR_W, METER_H))
	var r := int(METER_H * 0.5)
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = INK
	shadow.set_corner_radius_all(r)
	draw_style_box(shadow, Rect2(rect.position + Vector2(3.0, 5.0), rect.size))
	var bg := StyleBoxFlat.new()
	bg.bg_color = UiKit.NAVY
	bg.set_corner_radius_all(r)
	draw_style_box(bg, rect)
	var frac := clampf(_shown_adrenaline / float(TazoDB.ADRENALINE_MAX), 0.0, 1.0)
	if frac > 0.0:
		var fill_col := UiKit.CORAL.lerp(GOLD, frac).lightened(0.35 * _meter_pulse)
		var inner := rect.grow(-4.0)
		var w := maxf(inner.size.y, inner.size.x * frac)
		var fill := StyleBoxFlat.new()
		fill.bg_color = fill_col
		fill.set_corner_radius_all(int(inner.size.y * 0.5))
		draw_style_box(fill, Rect2(inner.position, Vector2(w, inner.size.y)))
		# Brillo de arriba
		var shine := StyleBoxFlat.new()
		shine.bg_color = Color(1, 1, 1, 0.28)
		shine.set_corner_radius_all(int(inner.size.y * 0.25))
		draw_style_box(shine, Rect2(inner.position + Vector2(6.0, 3.0), Vector2(maxf(0.0, w - 12.0), inner.size.y * 0.3)))
	# Marcas de costo de cada Tazo sobre el medidor
	for cost in _costs:
		var x := BAR_W * float(cost) / float(TazoDB.ADRENALINE_MAX)
		draw_line(Vector2(x, 5.0), Vector2(x, METER_H - 5.0), Color(INK, 0.85), 3.0)
	var border := StyleBoxFlat.new()
	border.draw_center = false
	border.set_corner_radius_all(r)
	border.set_border_width_all(4)
	border.border_color = INK
	draw_style_box(border, rect)


var _tip: PanelContainer = null


## Globito con lo que hace el Tazo (mientras lo dejas presionado o cuando no alcanza).
func _on_chip_held(chip: TazoChip, on: bool) -> void:
	if on:
		show_tip(chip)
	else:
		hide_tip()


func show_tip(chip: TazoChip, secs: float = 0.0) -> void:
	hide_tip()
	if chip.tazo_id == "":
		return
	_tip = PanelContainer.new()
	_tip.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.NAVY, 4.0))
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	_tip.add_child(v)
	var n := UiKit.label(TazoDB.get_display_name(chip.tazo_id), 24, TazoDB.get_color(chip.tazo_id).lightened(0.2), 7)
	v.add_child(n)
	var d := UiKit.label(String(TazoDB.get_info(chip.tazo_id).get("desc", "")), 19, UiKit.CREAM, 5)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = BAR_W - 40.0
	v.add_child(d)
	add_child(_tip)
	_tip.reset_size()
	_tip.position = Vector2(0, -_tip.size.y - 12.0)
	_tip.pivot_offset = Vector2(_tip.size.x * 0.5, _tip.size.y)
	_tip.scale = Vector2(0.8, 0.8)
	var tw := _tip.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(_tip, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if secs > 0.0:
		var t := _tip
		tw.tween_interval(secs)
		tw.tween_callback(func() -> void:
			if is_instance_valid(t):
				t.queue_free())


func hide_tip() -> void:
	if _tip and is_instance_valid(_tip):
		_tip.queue_free()
	_tip = null
