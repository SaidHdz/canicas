extends Control
class_name DeckScreen
## Pestaña derecha: editar el mazo de 3 Tazos y la skin de la canica.
## Mazo estilo Clash: toca un Tazo → INFO / USAR. Con USAR, toca cuál de tu mazo reemplaza.

signal deck_changed(deck: Array)
signal skin_changed(slot: int)
signal page_changed(is_skin: bool)

var slot := 0                # jugador que se edita (J1 en VS IA)
var _deck: Array = []
var _sel_deck_slot := 0
var _is_skin := false

var _tab_deck: Button
var _tab_skin: Button
var _deck_page: Control
var _skin_page: Control
var _deck_cards: Array[Button] = []
var _coll_cards := {}
var _info: Label
var _lvl_btn: Button
var _focus_id := ""
var _player_row: HBoxContainer
var _style_name: Label
var _style_desc: Label
var _color_name: Label
var _swatches: Array[Button] = []
var _swap_id := ""            # Tazo esperando a que elijas a quién reemplaza
var _popup: Control = null
var _cancel_btn: Button
var _wiggles: Array[Tween] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var body := VBoxContainer.new()
	body.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	body.grow_vertical = Control.GROW_DIRECTION_BEGIN
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	GameConfig.collection_changed.connect(_refresh_deck)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	body.add_child(tabs)
	_tab_deck = UiKit.button("TAZOS", UiKit.PANEL_SOLID, 26, 72, "mazo")
	_tab_skin = UiKit.button("CANICA", UiKit.PANEL_SOLID, 26, 72, "skin")
	for b in [_tab_deck, _tab_skin]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(b)
	_tab_deck.pressed.connect(func() -> void: _set_page(false))
	_tab_skin.pressed.connect(func() -> void: _set_page(true))

	var pnl := UiKit.panel(UiKit.PANEL, 20, 12)
	pnl.custom_minimum_size = Vector2(0, 660)
	body.add_child(pnl)
	var stack := Control.new()
	pnl.add_child(stack)
	_deck_page = _build_deck_page()
	_skin_page = _build_skin_page()
	stack.add_child(_deck_page)
	stack.add_child(_skin_page)
	_set_page(false)


# ---------------------------------------------------------------- Mazo
func _build_deck_page() -> Control:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 10)
	v.add_child(UiKit.label("TU MAZO", 24, UiKit.YELLOW, 7))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	for i in 3:
		var c := _make_card(Vector2(0, 196))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		c.pressed.connect(func() -> void: _on_deck_card(idx, c))
		row.add_child(c)
		_deck_cards.append(c)
	_info = UiKit.label("", 18, UiKit.CREAM, 5)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(0, 48)
	v.add_child(_info)
	_lvl_btn = UiKit.button("SUBIR NIVEL", UiKit.GREEN, 20, 60)
	_lvl_btn.visible = false
	_lvl_btn.pressed.connect(_on_level_up)
	_cancel_btn = UiKit.button("CANCELAR", UiKit.CORAL, 22, 60)
	_cancel_btn.visible = false
	_cancel_btn.pressed.connect(_end_swap)
	v.add_child(_cancel_btn)
	v.add_child(UiKit.label("COLECCIÓN", 24, UiKit.YELLOW, 7))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	DragScroll.attach(scroll)
	scroll.scroll_deadzone = 14
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	for id in TazoDB.TAZOS.keys():
		var c := _make_card(Vector2(0, 176))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fill_card(c, String(id))
		var tid := String(id)
		c.pressed.connect(func() -> void: _pick(tid, c))
		grid.add_child(c)
		_coll_cards[tid] = c
	return v


func _make_card(min_size: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.clip_contents = true
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # deja deslizar la lista aunque el dedo empiece en la carta
	var v := VBoxContainer.new()
	v.name = "V"
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Dentro del trazo: libre de las rayitas "//" y de la sombra (abajo/derecha)
	v.offset_left = 10; v.offset_top = 22; v.offset_right = -14; v.offset_bottom = -18
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var art := TextureRect.new()
	art.name = "Art"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)
	var tg := UiKit.tag("", UiKit.GREY, 13)
	tg.name = "Tag"
	tg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tg.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tg.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tg.position.y = 6
	b.add_child(tg)
	var n := UiKit.label("", 17, Color.WHITE, 6)
	n.name = "Name"
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var c := UiKit.label("", 15, UiKit.YELLOW, 5)
	c.name = "Cost"
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(c)
	return b


func _fill_card(b: Button, id: String) -> void:
	var owned := GameConfig.owns_tazo(id)
	var art := b.get_node("V/Art") as TextureRect
	art.texture = TazoIcons.get_texture(id)
	art.modulate = Color.WHITE if owned else Color(0.15, 0.15, 0.25)
	(b.get_node("V/Name") as Label).text = TazoDB.get_display_name(id)
	var mat: Dictionary = TazoDB.MATERIALS[GameConfig.get_tazo_material(id)]
	var lv := GameConfig.get_tazo_level(id)
	var cost := TazoDB.get_cost(id) - TazoDB.level_cost_discount(lv)
	(b.get_node("V/Cost") as Label).text = ("NV%d · %d" % [lv, maxi(10, cost)]) if owned else "BLOQUEADO"
	var tg := b.get_node("Tag") as PanelContainer
	(tg.get_child(0) as Label).text = String(mat["name"]) if owned else "???"
	var sb := tg.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	var rc: Color = UiKit.RARITY_COLORS.get(String(mat["rarity"]), UiKit.GREY)
	sb.bg_color = rc
	tg.add_theme_stylebox_override("panel", sb)


func _style_card(b: Button, id: String, highlight: bool, dim: bool) -> void:
	var col := TazoDB.get_color(id).darkened(0.25)
	if highlight:
		col = col.lerp(UiKit.YELLOW, 0.5)
	var sb := UiKit.skin_box(col, 0.0)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	var sp := UiKit.skin_box(col.darkened(0.15), 0.0)
	sp.content_margin_top += 3.0
	sp.content_margin_bottom -= 3.0
	b.add_theme_stylebox_override("pressed", sp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# Atenuado opaco (la transparencia dejaba ver la sombra negra y se veía borroso)
	b.modulate = Color(0.6, 0.62, 0.7) if dim else Color.WHITE


func _pick(id: String, card: Button) -> void:
	UiKit.press_pop(card)
	if _swap_id != "":
		_end_swap()
	if not GameConfig.owns_tazo(id):
		UiKit.toast(self, "CONSÍGUELO EN LAS BOLSAS DE BOTANA")
		return
	_focus_id = id
	_info.text = _short(id)
	var opts: Array = [["INFO", UiKit.BLUE, func() -> void: _open_info(id)]]
	if not _deck.has(id):
		opts.append(["USAR", UiKit.GREEN, func() -> void: _begin_swap(id)])
	_show_popup(card, opts)


func _on_deck_card(idx: int, c: Button) -> void:
	UiKit.press_pop(c)
	if _swap_id != "":
		_deck[idx] = _swap_id
		GameConfig.set_player_deck(slot, _deck)
		deck_changed.emit(_deck.duplicate())
		_focus_id = _swap_id
		_end_swap()
		var tw := c.create_tween()
		c.pivot_offset = c.size * 0.5
		tw.tween_property(c, "scale", Vector2(1.15, 1.15), 0.08)
		tw.tween_property(c, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_info.text = _short(_focus_id)
		return
	var id := String(_deck[idx])
	_focus_id = id
	_info.text = _short(id)
	_show_popup(c, [["INFO", UiKit.BLUE, func() -> void: _open_info(id)]])


## Modo "elige cuál cambiar": tu mazo tiembla y la colección se apaga.
func _begin_swap(id: String) -> void:
	_swap_id = id
	_close_popup()
	_info.text = "TOCA EL TAZO DE TU MAZO QUE QUIERES CAMBIAR POR %s" % TazoDB.get_display_name(id)
	_cancel_btn.visible = true
	for c in _deck_cards:
		c.pivot_offset = c.size * 0.5
		var tw := c.create_tween().set_loops()
		tw.tween_property(c, "rotation", 0.05, 0.08)
		tw.tween_property(c, "rotation", -0.05, 0.08)
		_wiggles.append(tw)
	_refresh_deck()


func _end_swap() -> void:
	_swap_id = ""
	_cancel_btn.visible = false
	for tw in _wiggles:
		if tw and tw.is_valid():
			tw.kill()
	_wiggles.clear()
	for c in _deck_cards:
		c.rotation = 0.0
	_refresh_deck()


func _show_popup(card: Button, opts: Array) -> void:
	_close_popup()
	var catcher := Control.new()
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and (e as InputEventMouseButton).pressed) or (e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed):
			_close_popup())
	add_child(catcher)
	_popup = catcher
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	catcher.add_child(box)
	for o in opts:
		var b := UiKit.button(String(o[0]), o[1], 22, 62)
		b.custom_minimum_size.x = maxf(card.size.x, 150.0)
		var cb: Callable = o[2]
		b.pressed.connect(func() -> void:
			_close_popup()
			cb.call())
		box.add_child(b)
	var r := card.get_global_rect()
	var origin := get_global_rect().position
	box.reset_size()
	var h := 68.0 * opts.size()
	var y := r.position.y + r.size.y * 0.5 - h * 0.5
	box.position = Vector2(r.position.x + r.size.x * 0.5 - maxf(card.size.x, 150.0) * 0.5, y) - origin
	box.position.x = clampf(box.position.x, 8.0, size.x - maxf(card.size.x, 150.0) - 8.0)
	box.pivot_offset = Vector2(maxf(card.size.x, 150.0) * 0.5, h * 0.5)
	box.scale = Vector2(0.6, 0.6)
	var tw := box.create_tween()
	tw.tween_property(box, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_popup() -> void:
	if _popup and is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


## Ficha completa del Tazo: arte grande, qué hace, material, stats, nivel y botones.
func _open_info(id: String) -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.85)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.skin_box(TazoDB.get_color(id).darkened(0.35), 16.0))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(580, 0)
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var art := TextureRect.new()
	art.texture = TazoIcons.get_texture(id)
	art.custom_minimum_size = Vector2(0, 240)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v.add_child(art)
	var n := UiKit.label(TazoDB.get_display_name(id), 40, Color.WHITE, 10)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var mat: Dictionary = TazoDB.MATERIALS[GameConfig.get_tazo_material(id)]
	var lv := GameConfig.get_tazo_level(id)
	var tg := UiKit.tag("%s · NIVEL %d · %d ADRENALINA" % [String(mat["name"]), lv, maxi(10, TazoDB.get_cost(id) - TazoDB.level_cost_discount(lv))], UiKit.RARITY_COLORS.get(String(mat["rarity"]), UiKit.GREY), 18)
	tg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(tg)
	var d := UiKit.label(String(TazoDB.get_info(id).get("desc", "")), 24, UiKit.CREAM, 6)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.custom_minimum_size.x = 520
	v.add_child(d)
	for st in GameConfig.get_tazo_stats(id):
		var sl := UiKit.label(TazoDB.stat_text(st, lv), 22, UiKit.GREEN.lightened(0.35), 6)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var close := func() -> void: root.queue_free()
	if lv < TazoDB.MAX_LEVEL:
		var up := UiKit.button("SUBIR NV%d\n%d MON · %d/%d REP" % [lv + 1, TazoDB.level_cost_monedas(lv), GameConfig.get_tazo_copies(id), TazoDB.level_cost_copies(lv)], UiKit.YELLOW, 18, 76)
		up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		up.disabled = not GameConfig.can_level_tazo(id)
		up.pressed.connect(func() -> void:
			_focus_id = id
			_on_level_up()
			root.queue_free()
			_open_info(id))
		row.add_child(up)
	if not _deck.has(id):
		var use := UiKit.button("USAR", UiKit.GREEN, 24, 76)
		use.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		use.pressed.connect(func() -> void:
			root.queue_free()
			_begin_swap(id))
		row.add_child(use)
	var cl := UiKit.button("CERRAR", UiKit.PANEL_SOLID, 24, 76)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cl.pressed.connect(close)
	row.add_child(cl)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			root.queue_free())
	_overlay_parent().add_child(root)
	await get_tree().process_frame
	p.reset_size()
	p.position = root.size * 0.5 - p.size * 0.5
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(0.7, 0.7)
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _overlay_parent() -> Control:
	var n: Node = self
	while n.get_parent() is Control:
		n = n.get_parent()
	return n as Control


## Una línea: nombre, nivel y qué hace.
func _short(id: String) -> String:
	return "%s NV%d: %s" % [TazoDB.get_display_name(id), GameConfig.get_tazo_level(id), String(TazoDB.get_info(id).get("desc", ""))]


func _refresh_deck() -> void:
	_deck = GameConfig.get_player_deck(slot) if _deck.is_empty() else _deck
	for i in 3:
		_fill_card(_deck_cards[i], String(_deck[i]))
		_style_card(_deck_cards[i], String(_deck[i]), _swap_id != "", false)
	for id in _coll_cards:
		_fill_card(_coll_cards[id], id)
		_style_card(_coll_cards[id], id, id == _swap_id, (_swap_id != "" and id != _swap_id) or not GameConfig.owns_tazo(id))
	if _info.text == "":
		_info.text = "Toca un Tazo para ver qué hace o usarlo"
	_refresh_level_btn()


func _refresh_level_btn() -> void:
	if _lvl_btn == null:
		return
	if _focus_id == "" or not GameConfig.owns_tazo(_focus_id):
		_lvl_btn.visible = false
		return
	_lvl_btn.visible = true
	var lv := GameConfig.get_tazo_level(_focus_id)
	if lv >= TazoDB.MAX_LEVEL:
		_lvl_btn.text = "NIVEL MÁXIMO"
		_lvl_btn.disabled = true
		return
	_lvl_btn.text = "SUBIR A NV%d · %d MONEDAS · %d/%d REPETIDOS" % [lv + 1, TazoDB.level_cost_monedas(lv), GameConfig.get_tazo_copies(_focus_id), TazoDB.level_cost_copies(lv)]
	_lvl_btn.disabled = not GameConfig.can_level_tazo(_focus_id)


func _on_level_up() -> void:
	if GameConfig.level_up_tazo(_focus_id):
		UiKit.press_pop(_lvl_btn)
		UiKit.toast(self, "¡%s SUBIÓ A NIVEL %d!" % [TazoDB.get_display_name(_focus_id), GameConfig.get_tazo_level(_focus_id)])
		_info.text = _describe(_focus_id)
		_refresh_deck()


# ---------------------------------------------------------------- Skin
func _build_skin_page() -> Control:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 12)
	_player_row = HBoxContainer.new()
	_player_row.add_theme_constant_override("separation", 8)
	v.add_child(_player_row)
	for i in 4:
		var b := UiKit.button("J%d" % (i + 1), UiKit.PANEL_SOLID, 24, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func() -> void:
			slot = idx
			_deck.clear()
			_refresh_all()
			skin_changed.emit(slot)
			deck_changed.emit(GameConfig.get_player_deck(slot)))
		_player_row.add_child(b)

	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	v.add_child(srow)
	var prev := UiKit.button("", UiKit.BLUE, 24, 80, "flecha_izq")
	prev.custom_minimum_size = Vector2(96, 80)
	prev.add_theme_constant_override("icon_max_width", 36)
	prev.pressed.connect(func() -> void: _cycle_style(-1))
	srow.add_child(prev)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.add_child(info)
	_style_name = UiKit.label("", 34, Color.WHITE, 9)
	_style_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_child(_style_name)
	_style_desc = UiKit.label("", 18, UiKit.CREAM, 5)
	_style_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_child(_style_desc)
	var nxt := UiKit.button("", UiKit.BLUE, 24, 80, "flecha_der")
	nxt.custom_minimum_size = Vector2(96, 80)
	nxt.add_theme_constant_override("icon_max_width", 36)
	nxt.pressed.connect(func() -> void: _cycle_style(1))
	srow.add_child(nxt)

	_color_name = UiKit.label("", 24, UiKit.YELLOW, 7)
	v.add_child(_color_name)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for i in GameConfig.COLOR_PRESETS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 76)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		var idx := i
		b.pressed.connect(func() -> void:
			UiKit.press_pop(b)
			GameConfig.set_player_color_preset(slot, idx)
			_refresh_skin()
			skin_changed.emit(slot))
		grid.add_child(b)
		_swatches.append(b)
	return v


func _cycle_style(dir: int) -> void:
	var cur := String(GameConfig.get_player_config(slot).get("style_id", "trebol"))
	var idx := 0
	for i in GameConfig.MARBLE_STYLES.size():
		if GameConfig.MARBLE_STYLES[i]["id"] == cur:
			idx = i
	# Solo las canicas que tienes (las demás se compran en la tienda)
	var n := GameConfig.MARBLE_STYLES.size()
	var nxt: Dictionary = GameConfig.MARBLE_STYLES[idx]
	for step in range(1, n + 1):
		var cand: Dictionary = GameConfig.MARBLE_STYLES[posmod(idx + dir * step, n)]
		if GameConfig.owns_style(String(cand["id"])):
			nxt = cand
			break
	GameConfig.set_player_style(slot, String(nxt["id"]))
	_refresh_skin()
	skin_changed.emit(slot)


func _refresh_skin() -> void:
	var local := GameConfig.game_mode == GameConfig.GameMode.LOCAL_MULTIPLAYER
	_player_row.visible = local
	if not local:
		slot = 0
	for i in _player_row.get_child_count():
		var b := _player_row.get_child(i) as Button
		b.visible = i < GameConfig.player_count
		UiKit.style_button(b, UiKit.YELLOW if i == slot else UiKit.PANEL_SOLID)
	var cfg := GameConfig.get_player_config(slot)
	var cur := String(cfg.get("style_id", "trebol"))
	for s in GameConfig.MARBLE_STYLES:
		if s["id"] == cur:
			_style_name.text = String(s["name"])
			_style_desc.text = String(s["desc"])
	var ci := int(cfg.get("color_index", 0))
	_color_name.text = "COLOR: %s" % String(GameConfig.COLOR_PRESETS[ci]["name"])
	for i in _swatches.size():
		var p: Dictionary = GameConfig.COLOR_PRESETS[i]
		var sb := UiKit.skin_box(p["primary"], 0.0)
		for st in ["normal", "hover", "pressed"]:
			_swatches[i].add_theme_stylebox_override(st, sb)
		_swatches[i].texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_swatches[i].icon = UiKit.icon("check") if i == ci else null
		_swatches[i].icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_swatches[i].add_theme_constant_override("icon_max_width", 34)
		_swatches[i].add_theme_stylebox_override("focus", StyleBoxEmpty.new())


# ---------------------------------------------------------------- general
func _set_page(skin: bool) -> void:
	_is_skin = skin
	_deck_page.visible = not skin
	_skin_page.visible = skin
	UiKit.style_button(_tab_deck, UiKit.YELLOW if not skin else UiKit.PANEL_SOLID)
	UiKit.style_button(_tab_skin, UiKit.YELLOW if skin else UiKit.PANEL_SOLID)
	_refresh_all()
	page_changed.emit(skin)


func _refresh_all() -> void:
	_refresh_skin()
	_refresh_deck()


func refresh() -> void:
	_deck.clear()
	_refresh_all()


## Descripción + stats de la copia que tienes.
func _describe(id: String) -> String:
	var lv := GameConfig.get_tazo_level(id)
	var txt := "%s NV%d: %s" % [TazoDB.get_display_name(id), lv, String(TazoDB.get_info(id).get("desc", ""))]
	if id in TazoDB.BILLIARD_ONLY:
		txt += " (solo billar)"
	var parts: Array[String] = []
	for st in GameConfig.get_tazo_stats(id):
		parts.append(TazoDB.stat_text(st, lv))
	if not parts.is_empty():
		txt += "  ·  " + "  ·  ".join(parts)
	return txt


func _exit_tree() -> void:
	UiKit.disconnect_from_config(self)
