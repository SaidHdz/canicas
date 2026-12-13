extends Control
class_name OfferPopup
## Ventanita de OFERTA DEL DÍA (dinero real): sale al volver al menú después de jugar, como mucho una
## vez al día, y nunca a jugadores nuevos (menos de 3 partidas) ni en la primera vuelta al menú del día
## si viene otra ventanita encima. Rota entre el paquete OMAKASE (si no lo tiene) y las bolsas al mayoreo.

const MIN_GAMES := 3

var _pid := ""
var _panel: PanelContainer


static func open_if_due(parent: Control) -> OfferPopup:
	if not Ads.can_buy_products() and not OS.is_debug_build():
		return null
	if int(GameConfig.stats.get("games", 0)) < MIN_GAMES or GameConfig.games_this_session < 1:
		return null
	var today := Time.get_date_string_from_system()
	if GameConfig.offer_day == today:
		return null
	if not parent.get_tree().get_nodes_in_group("menu_modal").is_empty():
		return null
	var pool: Array = []
	if not GameConfig.owns_product("paquete_omakase"):
		pool.append("paquete_omakase")
	pool.append("bolsas_12")
	pool.append("bolsas_5")
	var p := OfferPopup.new()
	p._pid = String(pool[int(Time.get_unix_time_from_system() / 86400.0) % pool.size()])
	GameConfig.offer_day = today
	GameConfig.save_economy()
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var info: Dictionary = GameConfig.PRODUCTS[_pid]
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.84)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 18.0))
	_panel.custom_minimum_size = Vector2(580, 0)
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)
	var ribbon := UiKit.tag(tr("¡OFERTA DEL DÍA!"), Color(1.0, 0.42, 0.18), 26)
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ribbon)
	var t := UiKit.label(String(info["name"]), 36, Color.WHITE, 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var art := CenterContainer.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", -8)
	art.add_child(row)
	for st in info.get("styles", []):
		row.add_child(Thumb3D.marble(String(st), UiKit.CORAL, 130))
	if "tentaculos" in info.get("festejos", []):
		row.add_child(Thumb3D.model("res://assets/models/tentaculo.glb", 130))
	if int(info.get("bags", 0)) > 0:
		row.add_child(GameConfig.product_pile(_pid, 360))
		var n := UiKit.label("x%d" % int(info["bags"]), 54, UiKit.YELLOW, 12)
		n.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(n)
	var sub := UiKit.label(_what(info), 22, UiKit.CREAM, 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size.x = 520
	v.add_child(sub)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)
	var no := UiKit.button("AHORITA NO", UiKit.PANEL_SOLID, 22, 76)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.pressed.connect(_close)
	btns.add_child(no)
	var yes := UiKit.button(tr("COMPRAR  %s") % Ads.product_price(_pid), UiKit.GREEN, 24, 76)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes.pressed.connect(func() -> void:
		if Ads.can_buy_products():
			Ads.buy_product(_pid)
		else:
			UiKit.toast(get_parent(), "PAGOS: PRÓXIMAMENTE")
		_close())
	btns.add_child(yes)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			_close())
	await get_tree().process_frame
	_panel.reset_size()
	_panel.position = size * 0.5 - _panel.size * 0.5
	_panel.pivot_offset = _panel.size * 0.5
	_panel.scale = Vector2(0.6, 0.6)
	_panel.create_tween().tween_property(_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _what(info: Dictionary) -> String:
	var parts: Array[String] = []
	for st in info.get("styles", []):
		parts.append(GameConfig.style_name(String(st)))
	for fe in info.get("festejos", []):
		parts.append(tr("FESTEJO %s") % tr(String(GameConfig.FESTEJOS.get(fe, fe))))
	if int(info.get("bags", 0)) > 0:
		parts.append(tr("%d BOLSAS MEDIANAS") % int(info["bags"]))
		parts.append(tr("SE ABREN AL MOMENTO"))
	return "\n".join(parts)


func _close() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)
