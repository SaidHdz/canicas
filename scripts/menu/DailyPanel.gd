extends Control
class_name DailyPanel
## DIARIO: arriba la racha de días (7 casillas, la de hoy se cobra con un toque; la 7 trae bolsa) y
## abajo las 3 misiones del día con su barra. Completar las 3 da una bolsa extra.
## Todo vive en GameConfig (ensure_daily, mission_add, claim_*).

signal closed

const COL_DONE := Color(0.47, 0.68, 0.30)
const COL_TODAY := Color(0.98, 0.76, 0.30)

var _body: VBoxContainer


static func open(parent: Control) -> DailyPanel:
	var p := DailyPanel.new()
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	GameConfig.ensure_daily()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.84)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close())
	add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(668, 0)
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.15, 0.10, 0.21), 24, 22, 5, UiKit.NAVY))
	add_child(panel)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 14)
	panel.add_child(_body)
	_build()
	GameConfig.daily_changed.connect(_rebuild)
	panel.modulate.a = 0.0
	panel.scale = Vector2.ONE * 0.92
	await get_tree().process_frame
	panel.pivot_offset = panel.size * 0.5
	var tw := panel.create_tween().set_parallel(true)
	tw.tween_property(panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for c in _body.get_children():
		c.queue_free()
	_build()


func _build() -> void:
	var t := UiKit.label("DIARIO", 44, UiKit.YELLOW, 11)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(t)

	# --- racha de días
	_body.add_child(_section("ENTRA CADA DÍA"))
	var days := HBoxContainer.new()
	days.add_theme_constant_override("separation", 6)
	_body.add_child(days)
	var step := GameConfig.login_step % GameConfig.LOGIN_REWARDS.size()
	var claimed_today := GameConfig.login_claimed_today()
	if claimed_today and GameConfig.login_step > 0:
		step = (GameConfig.login_step - 1) % GameConfig.LOGIN_REWARDS.size()
	for i in GameConfig.LOGIN_REWARDS.size():
		var state := "futuro"
		if i < step or (i == step and claimed_today):
			state = "cobrado"
		elif i == step:
			state = "hoy"
		days.add_child(_day_cell(i, GameConfig.LOGIN_REWARDS[i], state))

	# --- misiones
	_body.add_child(_section("MISIONES DE HOY"))
	for i in GameConfig.missions.size():
		_body.add_child(_mission_row(i, GameConfig.missions[i]))
	_body.add_child(_bonus_row())

	var cl := UiKit.button("CERRAR", UiKit.PANEL_SOLID, 24, 72)
	cl.pressed.connect(_close)
	_body.add_child(cl)


func _section(text: String) -> Label:
	var l := UiKit.label(text, 20, UiKit.CREAM, 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.modulate = Color(1, 1, 1, 0.8)
	return l


func _reward_text(r: Dictionary) -> String:
	if r.has("canicas"):
		return "%d" % int(r["canicas"])
	if r.has("monedas"):
		return "%d" % int(r["monedas"])
	return tr("BOLSA")


func _reward_icon(r: Dictionary) -> Control:
	if r.has("bolsa"):
		return Thumb3D.bag(String(r["bolsa"]), 54)
	var tr_ := TextureRect.new()
	tr_.texture = UiKit.icon("canica" if r.has("canicas") else "moneda")
	tr_.custom_minimum_size = Vector2(44, 44)
	tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return tr_


func _day_cell(i: int, r: Dictionary, state: String) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(84, 128)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := Color(0.22, 0.16, 0.3)
	if state == "cobrado":
		bg = COL_DONE.darkened(0.25)
	elif state == "hoy":
		bg = COL_TODAY
	for s in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(s, UiKit.box(bg, 14, 4, 3, UiKit.NAVY))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var d := UiKit.label(tr("DÍA %d") % (i + 1), 15, Color.WHITE, 5)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(d)
	var ic := _reward_icon(r)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var amt := UiKit.label("OK" if state == "cobrado" else _reward_text(r), 18, Color.WHITE, 6)
	amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(amt)
	if state == "hoy":
		b.pressed.connect(func() -> void:
			var got := GameConfig.claim_login()
			if got.has("bolsa"):
				BagOpener.open_chain(_overlay_parent())
			elif not got.is_empty():
				UiKit.toast(self, tr("¡+%s!") % _reward_text(got)))
		b.pivot_offset = Vector2(42, 64)
		var tw := b.create_tween().set_loops()
		tw.tween_property(b, "scale", Vector2.ONE * 1.06, 0.45).set_trans(Tween.TRANS_SINE)
		tw.tween_property(b, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE)
	else:
		b.disabled = true
		if state == "futuro":
			b.modulate = Color(1, 1, 1, 0.75)
	return b


func _mission_row(i: int, m: Dictionary) -> Control:
	var done := int(m["prog"]) >= int(m["goal"])
	var claimed := bool(m["claimed"])
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color(0, 0, 0, 0.28), 16, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	var txt := UiKit.label(GameConfig.mission_text(m), 20, Color.WHITE, 6)
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(txt)
	var bar := _Bar.new()
	bar.custom_minimum_size = Vector2(0, 26)
	bar.ratio = clampf(float(m["prog"]) / maxf(float(m["goal"]), 1.0), 0.0, 1.0)
	bar.text = "%d / %d" % [int(m["prog"]), int(m["goal"])]
	v.add_child(bar)
	var rew := {"canicas": int(m["canicas"])} if int(m["canicas"]) > 0 else {"monedas": int(m["monedas"])}
	var btn := UiKit.button("", UiKit.GREEN if (done and not claimed) else UiKit.PANEL_SOLID, 22, 72)
	btn.custom_minimum_size.x = 150
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.icon = UiKit.icon("canica" if rew.has("canicas") else "moneda")
	btn.text = "OK" if claimed else ("+" + _reward_text(rew))
	btn.disabled = claimed or not done
	if claimed:
		p.modulate = Color(1, 1, 1, 0.55)
	btn.pressed.connect(func() -> void:
		UiKit.press_pop(btn)
		GameConfig.claim_mission(i))
	h.add_child(btn)
	return p


func _bonus_row() -> Control:
	var all := GameConfig.missions_all_claimed()
	var got := GameConfig.missions_bonus_claimed
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(Thumb3D.bag(GameConfig.MISSIONS_BONUS_BAG, 70))
	var l := UiKit.label("¡BOLSA DE PREMIO RECLAMADA!" if got else "COMPLETA LAS 3 Y GANA UNA BOLSA", 20, UiKit.YELLOW if all else UiKit.CREAM, 6)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	if all and not got:
		var b := UiKit.button("ABRIR", UiKit.GREEN, 22, 66)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func() -> void:
			if GameConfig.claim_missions_bonus():
				BagOpener.open_chain(_overlay_parent()))
		h.add_child(b)
	return h


func _overlay_parent() -> Control:
	return get_parent() as Control if get_parent() is Control else self


func _close() -> void:
	if GameConfig.daily_changed.is_connected(_rebuild):
		GameConfig.daily_changed.disconnect(_rebuild)
	closed.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)


## Barra de avance con el número encima.
class _Bar extends Control:
	var ratio := 0.0
	var text := ""

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UiKit.box(Color(0.08, 0.05, 0.1), 10, 0), r)
		if ratio > 0.0:
			var fr := Rect2(Vector2(3, 3), Vector2(maxf((size.x - 6.0) * ratio, 14.0), size.y - 6.0))
			draw_style_box(UiKit.box(COL_DONE if ratio >= 1.0 else UiKit.BLUE.lightened(0.15), 8, 0), fr)
		var f := UiKit.FONT
		var fs := 17
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := Vector2((size.x - w) * 0.5, size.y * 0.5 + fs * 0.36)
		draw_string_outline(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, UiKit.NAVY)
		draw_string(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
