extends Control
class_name SearchPanel
## BUSCAR RIVAL: entra a la fila del relay (Lan.search_online) y espera a que lo junten con alguien
## de nivel parecido. Muestra cuánto lleva y cuántos buscan; si tarda, ofrece jugar vs IA mientras.
## Al encontrar rival enseña la tarjeta TÚ VS ÉL y los dos entran solos a la mesa en red.

const OFFER_AI_AFTER := 25.0

var on_play_ai: Callable          # lo pone Inicio: arranca una partida vs IA
var _panel: PanelContainer
var _body: VBoxContainer
var _radar: _Radar
var _title: Label
var _time_l: Label
var _count_l: Label
var _ai_box: Control
var _t := 0.0
var _dots := 0.0
var _state := "buscando"          # buscando | encontrado | error


static func open(parent: Control, play_ai: Callable) -> SearchPanel:
	var p := SearchPanel.new()
	p.on_play_ai = play_ai
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.84)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(640, 0)
	_panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.15, 0.10, 0.21), 22, 22, 4, UiKit.NAVY))
	add_child(_panel)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 16)
	_panel.add_child(_body)

	Lan.search_changed.connect(_on_count)
	Lan.lobby_changed.connect(_on_lobby)
	Lan.failed.connect(_on_failed)
	Lan.start_requested.connect(_on_start)
	_show_searching()
	Lan.search_online()

	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.9
	await get_tree().process_frame
	_panel.pivot_offset = _panel.size * 0.5
	var tw := _panel.create_tween().set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _clear() -> void:
	for c in _body.get_children():
		c.queue_free()
	_time_l = null
	_count_l = null
	_ai_box = null
	_radar = null


func _show_searching() -> void:
	_state = "buscando"
	_t = 0.0
	_clear()
	_title = UiKit.label("BUSCANDO RIVAL", 40, UiKit.YELLOW, 10)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(_title)
	_radar = _Radar.new()
	_radar.custom_minimum_size = Vector2(0, 260)
	_radar.avatar = GameConfig.avatar_tex(GameConfig.avatar_id) if GameConfig.AVATARS.has(GameConfig.avatar_id) else null
	_body.add_child(_radar)
	_time_l = UiKit.label("0:00", 34, Color.WHITE, 8)
	_time_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(_time_l)
	_count_l = _note("Conectando...")
	_body.add_child(_count_l)
	_ai_box = VBoxContainer.new()
	_ai_box.visible = false
	(_ai_box as VBoxContainer).add_theme_constant_override("separation", 8)
	_ai_box.add_child(_note("Hay poca gente buscando ahorita. Puedes seguir esperando o jugar contra la IA."))
	var ai := UiKit.button("MEJOR VS IA", UiKit.BLUE, 24, 68)
	ai.pressed.connect(_on_play_ai)
	_ai_box.add_child(ai)
	_body.add_child(_ai_box)
	var cancel := UiKit.button("CANCELAR", UiKit.CORAL, 26, 72)
	cancel.pressed.connect(_close)
	_body.add_child(cancel)


func _show_found() -> void:
	_state = "encontrado"
	_clear()
	var t := UiKit.label("¡RIVAL ENCONTRADO!", 40, UiKit.YELLOW, 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(t)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	_body.add_child(row)
	row.add_child(_card(Lan.me, UiKit.BLUE))
	var vs := UiKit.label("VS", 44, UiKit.CORAL, 10)
	vs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(vs)
	row.add_child(_card(Lan.friend, UiKit.CORAL))
	var go := UiKit.label("ENTRANDO A LA MESA...", 22, UiKit.CREAM, 6)
	go.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(go)
	# la tarjeta entra con brinco y el VS late
	vs.pivot_offset = Vector2(30, 30)
	vs.scale = Vector2.ONE * 2.4
	var tv := vs.create_tween()
	tv.tween_property(vs, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in [0, 2]:
		var c := row.get_child(i) as Control
		c.modulate.a = 0.0
		var tc := c.create_tween()
		tc.tween_interval(0.1 * i)
		tc.tween_property(c, "modulate:a", 1.0, 0.18)


func _card(p: Dictionary, col: Color) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.08, 0.16), 16, 12, 3, col))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(v)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.box(UiKit.NAVY, 12, 3))
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(120, 120)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var id := String(p.get("avatar", ""))
	if GameConfig.AVATARS.has(id):
		tr.texture = GameConfig.avatar_tex(id)
	frame.add_child(tr)
	v.add_child(frame)
	var n := UiKit.label(String(p.get("name", "?")).left(12), 24, Color.WHITE, 6)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.custom_minimum_size.x = 200
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # nombre del jugador: no se traduce
	v.add_child(n)
	return box


func _show_error(text: String) -> void:
	_state = "error"
	_clear()
	var t := UiKit.label("NO SE PUDO BUSCAR", 34, UiKit.CORAL, 9)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(t)
	_body.add_child(_note(text))
	var retry := UiKit.button("REINTENTAR", UiKit.GREEN, 26, 72)
	retry.pressed.connect(func() -> void:
		_show_searching()
		Lan.search_online())
	_body.add_child(retry)
	var back := UiKit.button("SALIR", UiKit.CORAL, 24, 64)
	back.pressed.connect(_close)
	_body.add_child(back)


func _process(delta: float) -> void:
	if _state != "buscando":
		return
	_t += delta
	_dots += delta
	if _time_l and is_instance_valid(_time_l):
		_time_l.text = "%d:%02d" % [int(_t) / 60, int(_t) % 60]
	if _title and is_instance_valid(_title):
		_title.text = tr("BUSCANDO RIVAL") + ".".repeat(int(_dots * 2.5) % 4)
	if _ai_box and is_instance_valid(_ai_box) and not _ai_box.visible and _t >= OFFER_AI_AFTER and on_play_ai.is_valid():
		_ai_box.visible = true


func _on_count(n: int) -> void:
	if _count_l and is_instance_valid(_count_l):
		_count_l.text = "Solo tú buscando ahorita" if n <= 1 else tr("%d buscando partida") % n


func _on_lobby() -> void:
	if _state == "buscando" and Lan.quick and not Lan.friend.is_empty():
		_show_found()


func _on_failed(reason: String) -> void:
	if not is_inside_tree():
		return
	if _state == "encontrado" and reason == "salio":
		# el rival se fue antes de empezar: a la fila otra vez
		UiKit.toast(self, "TU RIVAL SE FUE, BUSCANDO OTRO")
		_show_searching()
		Lan.search_online()
		return
	var txt := {
		"no_conecta": "No hay conexión con el servidor. Revisa tu internet.",
		"version": "Tu juego es de otra versión. Actualízalo para jugar en línea.",
		"ocupado": "El servidor está lleno, intenta en un rato.",
		"espera": "Espera un minuto y vuelve a intentar.",
	}
	_show_error(String(txt.get(reason, "Algo falló. Vuelve a intentar.")))


func _on_start(_setup: Dictionary) -> void:
	Lan.match_on = true
	get_tree().change_scene_to_file("res://scenes/NetBilliard.tscn")


func _on_play_ai() -> void:
	var cb := on_play_ai
	_close()
	if cb.is_valid():
		cb.call()


func _note(text: String) -> Label:
	var l := UiKit.label(text, 20, Color(UiKit.CREAM, 0.85), 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _close() -> void:
	if Lan.searching:
		Lan.cancel_search()
	elif not Lan.match_on:
		Lan.stop()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)


## Radar: tu foto al centro, aros que salen y una barra que barre buscando.
class _Radar extends Control:
	var avatar: Texture2D
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		draw_circle(c, r, Color(0.10, 0.07, 0.14))
		for k in 3:
			var f := fmod(_t * 0.5 + float(k) / 3.0, 1.0)
			draw_arc(c, lerpf(r * 0.32, r, f), 0.0, TAU, 64, Color(UiKit.YELLOW, 0.5 * (1.0 - f)), 3.0, true)
		var a := _t * 2.4
		var pts := PackedVector2Array([c])
		for i in 13:
			var aa := a - 0.7 * float(i) / 12.0
			pts.append(c + Vector2(cos(aa), sin(aa)) * r)
		draw_colored_polygon(pts, Color(UiKit.YELLOW, 0.16))
		draw_line(c, c + Vector2(cos(a), sin(a)) * r, Color(UiKit.YELLOW, 0.8), 3.0, true)
		draw_arc(c, r, 0.0, TAU, 72, UiKit.NAVY, 5.0, true)
		var ar := r * 0.3
		draw_circle(c, ar + 5.0, UiKit.NAVY)
		if avatar:
			draw_texture_rect(avatar, Rect2(c - Vector2(ar, ar), Vector2(ar, ar) * 2.0), false)
		else:
			draw_circle(c, ar, UiKit.BLUE)
