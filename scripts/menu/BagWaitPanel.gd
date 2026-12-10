extends Control
class_name BagWaitPanel
## Panel chico al tocar una bolsa que se está abriendo: cuánto falta y abrirla ya con monedas.
## Tocar fuera o ESPERAR lo cierra. Si pagas (o el tiempo se acaba), emite `open_now`.

signal open_now

var slot := 0
var _time_l: Label
var _buy: Button
var _ad: Button
var _note: Label
var _panel: PanelContainer
var _tick := 0.0


static func open(parent: Control, i: int) -> BagWaitPanel:
	var p := BagWaitPanel.new()
	p.slot = i
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventScreenTouch and not (e as InputEventScreenTouch).pressed) \
				or (e is InputEventMouseButton and not (e as InputEventMouseButton).pressed):
			_close())
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(520, 0)
	_panel.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 18.0))
	cc.add_child(_panel)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	var kind := String(GameConfig.bags[slot]["kind"])
	var t := UiKit.label(String(GameConfig.BAG_KINDS[kind]["name"]), 36, UiKit.YELLOW, 9)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var th := Thumb3D.bag(kind, 170)
	th.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(th)
	var f := UiKit.label("FALTAN", 22, UiKit.CREAM, 6)
	f.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(f)
	_time_l = UiKit.label("", 60, Color.WHITE, 10)
	_time_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_time_l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var wait := UiKit.button("ESPERAR", UiKit.BLUE, 26, 84)
	wait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wait.pressed.connect(_close)
	row.add_child(wait)
	_buy = UiKit.button("", UiKit.GREEN, 26, 84, "moneda")
	_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buy.pressed.connect(_on_buy)
	row.add_child(_buy)
	# ver anuncio: le quita 30 min (hasta 3 por bolsa); solo con anuncios activos
	if Ads.rewarded_on():
		_ad = UiKit.button("", UiKit.PURPLE, 24, 76)
		_ad.pressed.connect(_on_ad)
		v.add_child(_ad)
	_note = UiKit.label("", 20, UiKit.CORAL, 6)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_note)
	_refresh()
	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.6
	await get_tree().process_frame
	_panel.pivot_offset = _panel.size * 0.5
	var tw := _panel.create_tween().set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_tick += delta
	if _tick >= 0.25:
		_tick = 0.0
		_refresh()


func _refresh() -> void:
	if slot >= GameConfig.bags.size():
		_close()
		return
	if _ad:
		var left := GameConfig.bag_ads_left(slot)
		var opening := GameConfig.bag_state(slot) == "abriendo"
		_ad.visible = opening
		_ad.disabled = left <= 0
		_ad.text = (tr("-30 MIN GRATIS (%d)") if GameConfig.no_ads else tr("VER ANUNCIO: -30 MIN (%d)")) % left if left > 0 else "YA NO HAY MÁS ANUNCIOS PARA ESTA"
		UiKit.style_button(_ad, UiKit.PURPLE if left > 0 else UiKit.GREY)
	if GameConfig.bag_state(slot) == "lista":
		_time_l.text = "¡LISTA!"
		_buy.text = "¡ABRIR!"
		_buy.icon = null
		UiKit.style_button(_buy, UiKit.GREEN)
		_note.text = ""
		return
	_time_l.text = HomeScreen._fmt_time(GameConfig.bag_remaining(slot))
	var cost := GameConfig.bag_speedup_cost(slot)
	var afford := GameConfig.monedas >= cost
	_buy.text = tr("ABRIR YA  %d") % cost
	UiKit.style_button(_buy, UiKit.GREEN if afford else UiKit.GREY)
	_note.text = "" if afford else tr("TIENES %d MONEDAS") % GameConfig.monedas


func _on_buy() -> void:
	if GameConfig.bag_state(slot) == "lista" or GameConfig.speed_up_bag(slot):
		open_now.emit()
		queue_free()
		return
	UiKit.toast(self, tr("TE FALTAN %d MONEDAS") % (GameConfig.bag_speedup_cost(slot) - GameConfig.monedas))


func _on_ad() -> void:
	if GameConfig.bag_ads_left(slot) <= 0:
		return
	var i := slot
	Ads.show_rewarded("bolsa", func() -> void:
		GameConfig.bag_skip(i, Ads.BAG_AD_SECS)
		if is_instance_valid(self):
			UiKit.toast(self, "¡-30 MINUTOS!")
			_refresh(),
		func() -> void:
			if is_instance_valid(self):
				UiKit.toast(self, "NO HAY ANUNCIO AHORITA, INTENTA EN UN RATO"))


func _close() -> void:
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)
