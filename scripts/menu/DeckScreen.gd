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
		var c := _make_card(Vector2(0, 170))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		c.pressed.connect(func() -> void:
			_sel_deck_slot = idx
			UiKit.press_pop(c)
			_refresh_deck())
		row.add_child(c)
		_deck_cards.append(c)
	_info = UiKit.label("", 18, UiKit.CREAM, 5)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(0, 48)
	v.add_child(_info)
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
		var c := _make_card(Vector2(0, 150))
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
	v.offset_left = 6; v.offset_top = 6; v.offset_right = -6; v.offset_bottom = -6
	v.add_theme_constant_override("separation", 2)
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
	v.add_child(tg)
	v.move_child(tg, 0)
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
	(b.get_node("V/Art") as TextureRect).texture = Tazo3D.load_character(id)
	(b.get_node("V/Name") as Label).text = TazoDB.get_display_name(id)
	var mat: Dictionary = TazoDB.MATERIALS[TazoDB.get_default_material(id)]
	(b.get_node("V/Cost") as Label).text = "COSTO %d" % TazoDB.get_cost(id)
	var tg := b.get_node("V/Tag") as PanelContainer
	(tg.get_child(0) as Label).text = String(mat["name"])
	var sb := tg.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	var rc: Color = UiKit.RARITY_COLORS.get(String(mat["rarity"]), UiKit.GREY)
	sb.bg_color = rc
	sb.border_color = rc.darkened(0.35)
	tg.add_theme_stylebox_override("panel", sb)


func _style_card(b: Button, id: String, highlight: bool, dim: bool) -> void:
	var col := TazoDB.get_color(id).darkened(0.35)
	var sb := UiKit.box(col, 16, 0, 6 if highlight else 0, UiKit.YELLOW)
	sb.border_width_bottom = 10 if highlight else 8
	if not highlight:
		sb.border_color = col.darkened(0.4)
		sb.set_border_width_all(3)
		sb.border_width_bottom = 8
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	var sp := sb.duplicate() as StyleBoxFlat
	sp.bg_color = col.darkened(0.2)
	b.add_theme_stylebox_override("pressed", sp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.modulate = Color(1, 1, 1, 0.55) if dim else Color.WHITE


func _pick(id: String, card: Button) -> void:
	UiKit.press_pop(card)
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
	_info.text = "%s: %s" % [TazoDB.get_display_name(id), String(TazoDB.get_info(id).get("desc", ""))]
	_sel_deck_slot = (_sel_deck_slot + 1) % 3 if at < 0 else _sel_deck_slot
	_refresh_deck()
	deck_changed.emit(_deck.duplicate())


func _refresh_deck() -> void:
	_deck = GameConfig.get_player_deck(slot) if _deck.is_empty() else _deck
	for i in 3:
		_fill_card(_deck_cards[i], String(_deck[i]))
		_style_card(_deck_cards[i], String(_deck[i]), i == _sel_deck_slot, false)
	for id in _coll_cards:
		_style_card(_coll_cards[id], id, false, _deck.has(id))
	if _info.text == "":
		_info.text = "Toca un hueco de tu mazo y luego un Tazo para cambiarlo"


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
	prev.custom_minimum_size = Vector2(88, 80)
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
	nxt.custom_minimum_size = Vector2(88, 80)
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
	var nxt: Dictionary = GameConfig.MARBLE_STYLES[posmod(idx + dir, GameConfig.MARBLE_STYLES.size())]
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
		var sb := UiKit.box(p["primary"], 16, 0, 6 if i == ci else 3, UiKit.YELLOW if i == ci else (p["primary"] as Color).darkened(0.4))
		sb.border_width_bottom = 10
		for st in ["normal", "hover", "pressed"]:
			_swatches[i].add_theme_stylebox_override(st, sb)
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
