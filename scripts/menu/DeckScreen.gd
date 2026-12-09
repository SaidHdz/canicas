extends Control
class_name DeckScreen
## Pestaña derecha: editar el mazo de 3 Tazos y la skin de la canica.
## Mazo: toca un hueco del mazo y luego un Tazo de tu colección para ponerlo ahí.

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
		c.pressed.connect(func() -> void:
			_sel_deck_slot = idx
			UiKit.press_pop(c)
			_focus_id = String(_deck[idx])
			_info.text = _describe(_focus_id)
			_refresh_deck())
		row.add_child(c)
		_deck_cards.append(c)
	_info = UiKit.label("", 18, UiKit.CREAM, 5)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(0, 48)
	v.add_child(_info)
	_lvl_btn = UiKit.button("SUBIR NIVEL", UiKit.GREEN, 20, 60)
	_lvl_btn.visible = false
	_lvl_btn.pressed.connect(_on_level_up)
	v.add_child(_lvl_btn)
	v.add_child(UiKit.label("COLECCIÓN", 24, UiKit.YELLOW, 7))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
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
	if not GameConfig.owns_tazo(id):
		UiKit.toast(self, "CONSÍGUELO EN LAS BOLSAS DE BOTANA")
		return
	var at := _deck.find(id)
	if at == _sel_deck_slot:
		pass
	elif at >= 0:
		# Ya está en el mazo: intercambia posiciones
		_deck[at] = _deck[_sel_deck_slot]
		_deck[_sel_deck_slot] = id
	else:
		_deck[_sel_deck_slot] = id
	GameConfig.set_player_deck(slot, _deck)
	_focus_id = id
	_info.text = _describe(id)
	_sel_deck_slot = (_sel_deck_slot + 1) % 3 if at < 0 else _sel_deck_slot
	_refresh_deck()
	deck_changed.emit(_deck.duplicate())


func _refresh_deck() -> void:
	_deck = GameConfig.get_player_deck(slot) if _deck.is_empty() else _deck
	for i in 3:
		_fill_card(_deck_cards[i], String(_deck[i]))
		_style_card(_deck_cards[i], String(_deck[i]), i == _sel_deck_slot, false)
	for id in _coll_cards:
		_fill_card(_coll_cards[id], id)
		_style_card(_coll_cards[id], id, false, _deck.has(id) or not GameConfig.owns_tazo(id))
	if _info.text == "":
		_info.text = "Toca un hueco de tu mazo y luego un Tazo para cambiarlo"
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
