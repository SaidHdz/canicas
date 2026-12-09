extends Control
class_name BagOpener
## Pantalla de abrir Bolsa de Botana: la bolsa tiembla, se toca para abrir y salen los Tazos
## uno por uno (Tazo real con su material, NUEVO / MEJORA / REPETIDO y sus stats).
## Al final, resumen de canicas y monedas.

signal closed

var _result: Dictionary = {}
var _step: int = -1            # -1 = bolsa cerrada; 0..n-1 = Tazo; n = resumen
var _bag_icon: TextureRect
var _stage: Control
var _hint: Label
var _busy: bool = false


static func open(parent: Control, result: Dictionary) -> BagOpener:
	var o := BagOpener.new()
	o._result = result
	parent.add_child(o)
	return o


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.92)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var info: Dictionary = GameConfig.BAG_KINDS.get(String(_result.get("kind", "chica")), {})
	var title := UiKit.label(String(info.get("name", "BOLSA")), 46, UiKit.YELLOW, 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 120
	title.offset_bottom = 180
	add_child(title)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	_bag_icon = TextureRect.new()
	_bag_icon.texture = UiKit.icon(String(info.get("icon", "bolsa")))
	_bag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bag_icon.set_anchors_preset(Control.PRESET_CENTER)
	_bag_icon.offset_left = -180
	_bag_icon.offset_right = 180
	_bag_icon.offset_top = -220
	_bag_icon.offset_bottom = 140
	_bag_icon.pivot_offset = Vector2(180, 180)
	_bag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_bag_icon)
	var thumb := Thumb3D.bag(String(_result.get("kind", "chica")), 360)
	thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bag_icon.add_child(thumb)
	if false:
		# Sin ícono cartoon: bolsa provisional como caja de color con su nombre
		var ph := PanelContainer.new()
		ph.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.CORAL, 10.0))
		ph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ph.offset_left = 50
		ph.offset_right = -50
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pl := UiKit.label("BOTANAZ", 54, UiKit.YELLOW, 10)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph.add_child(pl)
		_bag_icon.add_child(ph)

	_hint = UiKit.label("TOCA PARA ABRIR", 30, Color.WHITE, 8)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -220
	_hint.offset_bottom = -170
	add_child(_hint)

	# Tiembla mientras espera
	var tw := create_tween().set_loops()
	tw.tween_property(_bag_icon, "rotation", 0.08, 0.09)
	tw.tween_property(_bag_icon, "rotation", -0.08, 0.09)
	tw.tween_property(_bag_icon, "rotation", 0.0, 0.09)
	tw.tween_interval(0.5)


func _gui_input(event: InputEvent) -> void:
	var tapped := (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
	if tapped and not _busy:
		accept_event()
		_advance()


func _advance() -> void:
	var tazos: Array = _result.get("tazos", [])
	if _step == -1:
		_busy = true
		var tw := create_tween()
		tw.tween_property(_bag_icon, "scale", Vector2(1.35, 0.7), 0.12)
		tw.tween_property(_bag_icon, "scale", Vector2(1.6, 1.6), 0.14)
		tw.parallel().tween_property(_bag_icon, "modulate:a", 0.0, 0.14)
		tw.finished.connect(func() -> void:
			_bag_icon.visible = false
			_busy = false
			_step = 0
			_show_step())
		return
	_step += 1
	if _step > tazos.size() + _extra():
		closed.emit()
		queue_free()
		return
	_show_step()


func _show_step() -> void:
	for c in _stage.get_children():
		if c != _bag_icon:
			c.queue_free()
	var tazos: Array = _result.get("tazos", [])
	var card: Control
	if _step < tazos.size():
		card = _tazo_card(tazos[_step])
		_hint.text = "TOCA PARA SEGUIR  (%d/%d)" % [_step + 1, tazos.size() + _extra()]
	elif _extra() > 0 and _step == tazos.size():
		card = _skin_card(String(_result["skin"]))
		_hint.text = "TOCA PARA SEGUIR"
	else:
		card = _summary_card()
		_hint.text = "TOCA PARA TERMINAR"
	_stage.add_child(card)
	card.position = size * 0.5 - card.custom_minimum_size * 0.5 - Vector2(0, 30)
	card.size = card.custom_minimum_size
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.2, 0.2)
	var tw := create_tween()
	tw.tween_property(card, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _tazo_card(t: Dictionary) -> Control:
	var id := String(t["id"])
	var mat := String(t["material"])
	var mat_info: Dictionary = TazoDB.MATERIALS[mat]
	var rc: Color = UiKit.RARITY_COLORS.get(String(mat_info["rarity"]), UiKit.GREY)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(540, 760)
	p.add_theme_stylebox_override("panel", UiKit.skin_box(rc.darkened(0.15), 14.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)

	var res := String(t["result"])
	var res_txt := "¡NUEVO!" if res == "nuevo" else ("¡MEJORA!" if res == "mejora" else "REPETIDO  +%d CANICAS" % int(t["canicas"]))
	var res_l := UiKit.label(res_txt, 34 if res != "repetido" else 26, UiKit.YELLOW if res != "repetido" else Color.WHITE, 9)
	res_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(res_l)

	var art := TextureRect.new()
	art.texture = TazoIcons.get_texture(id, mat)
	art.custom_minimum_size = Vector2(380, 380)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)

	var name_l := UiKit.label(TazoDB.get_display_name(id), 44, Color.WHITE, 10)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	var tg := UiKit.tag(String(mat_info["name"]), rc, 20)
	tg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(tg)
	var stats: Array = t.get("stats", [])
	if stats.is_empty():
		var none := UiKit.label("SIN STATS EXTRA", 20, UiKit.CREAM, 5)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(none)
	for st in stats:
		var sl := UiKit.label(TazoDB.stat_text(st), 24, UiKit.GREEN.lightened(0.35), 7)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sl)
	return p


func _summary_card() -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(520, 380)
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 16.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var t := UiKit.label("¡LISTO!", 44, UiKit.YELLOW, 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(_reward_row("canica", "+%d CANICAS" % int(_result.get("canicas", 0))))
	if int(_result.get("monedas", 0)) > 0:
		v.add_child(_reward_row("moneda", "+%d MONEDAS" % int(_result.get("monedas", 0))))
	return p


func _reward_row(icon: String, text: String) -> Control:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	var ic := TextureRect.new()
	ic.texture = UiKit.icon(icon)
	ic.custom_minimum_size = Vector2(64, 64) if ic.texture else Vector2.ZERO
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(ic)
	h.add_child(UiKit.label(text, 34, Color.WHITE, 8))
	return h


func _extra() -> int:
	return 1 if _result.has("skin") else 0


## Carta de skin nueva: la canica girando con su sombreador plano.
func _skin_card(sid: String) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(460, 520)
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PURPLE, 16.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var t := UiKit.label("¡SKIN NUEVA!", 42, UiKit.YELLOW, 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var th := Thumb3D.marble(sid, UiKit.CORAL, 250)
	th.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(th)
	var n := UiKit.label(GameConfig.style_name(sid), 36, Color.WHITE, 9)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var h := UiKit.label("Póntela en MAZO", 22, UiKit.CREAM, 6)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	juice_pop(p)
	return p


func juice_pop(c: Control) -> void:
	var tw := c.create_tween().set_loops(3)
	tw.tween_property(c, "rotation", 0.04, 0.06)
	tw.tween_property(c, "rotation", -0.04, 0.06)
	tw.tween_property(c, "rotation", 0.0, 0.06)
