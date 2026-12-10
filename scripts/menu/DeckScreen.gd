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
var _coll_box: VBoxContainer
var _coll_title: Label
var _coll_order := ""
var _coll_scroll: ScrollContainer
var _all_btn: Button
var _full: Control = null          # vista completa (pantalla entera) con todos los Tazos
var _deck_home: Node = null
var _replace_slot := -1            # CAMBIAR: hueco del mazo esperando qué Tazo entra
var _bobs: Array[Tween] = []
const CARD_H := 186.0
## Orden de secciones: de la rareza más alta a la más baja
const RARITY_ORDER := ["peluche", "holografico", "metal", "plastico"]
const RARITY_LABEL := {"BASICO": "BÁSICO", "NORMAL": "NORMAL", "RARO": "RARO", "EPICO": "ÉPICO"}
const ADRENALINA_COL := Color(1.0, 0.55, 0.2)


## Colección por rareza (secciones con encabezado); las que ya puedes mejorar van primero.
## Al final, las que te faltan. Solo se rearma si cambió el orden.
func _rebuild_collection() -> void:
	var groups := {}
	var locked: Array = []
	for id in TazoDB.TAZOS.keys():
		var tid := String(id)
		if not GameConfig.owns_tazo(tid):
			locked.append(tid)
			continue
		if _deck.has(tid):
			continue
		var m := GameConfig.get_tazo_material(tid)
		if not groups.has(m):
			groups[m] = []
		groups[m].append(tid)
	var order_key := ""
	for m in RARITY_ORDER:
		if groups.has(m):
			(groups[m] as Array).sort_custom(func(x: String, y: String) -> bool:
				var ux := GameConfig.can_level_tazo(x)
				var uy := GameConfig.can_level_tazo(y)
				if ux != uy:
					return ux
				var lx := GameConfig.get_tazo_level(x)
				var ly := GameConfig.get_tazo_level(y)
				if lx != ly:
					return lx > ly
				return TazoDB.get_display_name(x) < TazoDB.get_display_name(y))
			order_key += m + ":" + ",".join(groups[m]) + ";"
	order_key += "x:" + ",".join(locked)
	var owned_n := TazoDB.TAZOS.size() - locked.size()
	_coll_title.text = tr("COLECCIÓN  %d/%d") % [owned_n, TazoDB.TAZOS.size()]
	if _all_btn:
		var t := _all_btn.get_node("Tile") as AllTile
		t.owned = owned_n
		t.total = TazoDB.TAZOS.size()
		t.full = _full != null
		var sum := 0
		for d in _deck:
			sum += maxi(10, TazoDB.get_cost(String(d)) - TazoDB.level_cost_discount(GameConfig.get_tazo_level(String(d))))
		t.avg = roundi(float(sum) / maxf(1.0, float(_deck.size())))
		t.queue_redraw()
	if order_key == _coll_order:
		return
	_coll_order = order_key
	for c in _coll_box.get_children():
		c.queue_free()
	_coll_cards.clear()
	for m in RARITY_ORDER:
		if groups.has(m):
			var mat: Dictionary = TazoDB.MATERIALS[m]
			_add_section(tr(String(mat["name"])) + " · " + tr(String(RARITY_LABEL.get(String(mat["rarity"]), ""))),
				UiKit.RARITY_COLORS.get(String(mat["rarity"]), UiKit.GREY), groups[m])
	if not locked.is_empty():
		_add_section(tr("POR CONSEGUIR · SALEN EN BOLSAS"), UiKit.GREY, locked)


func _add_section(title: String, col: Color, ids: Array) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	_coll_box.add_child(head)
	var chip := Panel.new()
	chip.custom_minimum_size = Vector2(18, 18)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", UiKit.box(col, 9, 0, 2, UiKit.NAVY))
	head.add_child(chip)
	var l := UiKit.label("%s  (%d)" % [title, ids.size()], 20, col.lightened(0.35), 6)
	head.add_child(l)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_coll_box.add_child(grid)
	for id in ids:
		var tid := String(id)
		var c := _make_card(Vector2(0, CARD_H))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.pressed.connect(func() -> void: _pick(tid, c))
		grid.add_child(c)
		_coll_cards[tid] = c
		_fill_card(c, tid)
		_style_card(c, tid, tid == _swap_id, (_swap_id != "" and tid != _swap_id) or not GameConfig.owns_tazo(tid))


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
	var row := GridContainer.new()
	row.columns = 4
	row.add_theme_constant_override("h_separation", 8)
	v.add_child(row)
	for i in 3:
		var c := _make_card(Vector2(0, CARD_H))
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		c.pressed.connect(func() -> void: _on_deck_card(idx, c))
		row.add_child(c)
		_deck_cards.append(c)
	_all_btn = Button.new()
	_all_btn.custom_minimum_size = Vector2(0, CARD_H)
	_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_all_btn.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		_all_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var tile := AllTile.new()
	tile.name = "Tile"
	tile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_all_btn.add_child(tile)
	_all_btn.button_down.connect(func() -> void:
		if _full == null:
			UiKit.press_pop(_all_btn))
	_all_btn.pressed.connect(func() -> void:
		if _full == null:
			_open_full())
	row.add_child(_all_btn)
	_info = UiKit.label("", 18, UiKit.CREAM, 5)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(0, 48)
	v.add_child(_info)
	_lvl_btn = UiKit.button("SUBIR NIVEL", UiKit.GREEN, 20, 60)
	_lvl_btn.visible = false
	_lvl_btn.pressed.connect(_on_level_up)
	_cancel_btn = UiKit.button("CANCELAR", UiKit.CORAL, 22, 60)
	_cancel_btn.visible = false
	_cancel_btn.pressed.connect(_cancel_modes)
	v.add_child(_cancel_btn)
	_coll_title = UiKit.label("COLECCIÓN", 24, UiKit.YELLOW, 7)
	v.add_child(_coll_title)
	var scroll := ScrollContainer.new()
	_coll_scroll = scroll
	for st in ["panel", "focus"]:
		scroll.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	DragScroll.attach(scroll)
	scroll.scroll_deadzone = 14
	v.add_child(scroll)
	_coll_box = VBoxContainer.new()
	_coll_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coll_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_coll_box)
	_rebuild_collection()
	return v


const CARD_FX := preload("res://assets/shaders/card_fx.gdshader")
const FX_MODE := {"plastico": 0, "metal": 1, "holografico": 2, "peluche": 3}
const NAME_H := 26.0
const BAR_H := 24.0


## Carta de colección (no un botón): marco del color de la rareza con contorno de tinta,
## ventana oscura para el arte con su efecto según rareza, franja con el nombre y barra de mejora.
func _make_card(min_size: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # deja deslizar la lista aunque el dedo empiece en la carta
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.button_down.connect(func() -> void: UiKit.press_pop(b))
	var shadow := CardShadow.new()
	shadow.name = "Shadow"
	shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(shadow)
	var body := Control.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(body)
	var face := CardFace.new()
	face.name = "Face"
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(face)
	var art := TextureRect.new()
	art.name = "Art"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_left = 14; art.offset_top = 14; art.offset_right = -14; art.offset_bottom = -(CardFace.BOTTOM + 6)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(art)
	var fx := ColorRect.new()
	fx.name = "Fx"
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.offset_left = CardFace.PAD; fx.offset_top = CardFace.PAD; fx.offset_right = -CardFace.PAD; fx.offset_bottom = -CardFace.BOTTOM
	var fm := ShaderMaterial.new()
	fm.shader = CARD_FX
	fm.set_shader_parameter("seed", randf())
	fx.material = fm
	fx.resized.connect(func() -> void: fm.set_shader_parameter("px_size", fx.size))
	body.add_child(fx)
	var n := UiKit.label("", 16, Color.WHITE, 6)
	n.name = "Name"
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.clip_text = true
	n.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	n.offset_left = 8; n.offset_right = -8; n.offset_top = -(CardFace.BOTTOM - 2); n.offset_bottom = -(CardFace.BOTTOM - 2 - NAME_H)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(n)
	var bar := LvlBar.new()
	bar.name = "Bar"
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 10; bar.offset_right = -10; bar.offset_top = -(BAR_H + 9); bar.offset_bottom = -9
	body.add_child(bar)
	var cost := CostBadge.new()
	cost.name = "Cost"
	cost.position = Vector2(4, 4)
	cost.size = Vector2(36, 36)
	body.add_child(cost)
	var cnt := CountPill.new()
	cnt.name = "Count"
	cnt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	cnt.offset_left = -50; cnt.offset_right = -12; cnt.offset_top = -(CardFace.BOTTOM + 26); cnt.offset_bottom = -(CardFace.BOTTOM + 4)
	body.add_child(cnt)
	var bang := Bang.new()
	bang.name = "Bang"
	bang.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	bang.offset_left = -40; bang.offset_right = -2; bang.offset_top = 2; bang.offset_bottom = 40
	body.add_child(bang)
	return b


func _fill_card(b: Button, id: String) -> void:
	var owned := GameConfig.owns_tazo(id)
	var mat_id := GameConfig.get_tazo_material(id)
	var mat: Dictionary = TazoDB.MATERIALS[mat_id]
	var face := b.get_node("Body/Face") as CardFace
	face.col = (UiKit.RARITY_COLORS.get(String(mat["rarity"]), UiKit.GREY) as Color) if owned else Color(0.32, 0.3, 0.38)
	face.owned = owned
	face.queue_redraw()
	var fm := (b.get_node("Body/Fx") as ColorRect).material as ShaderMaterial
	fm.set_shader_parameter("mode", int(FX_MODE.get(mat_id, 0)) if owned else 0)
	var art := b.get_node("Body/Art") as TextureRect
	art.texture = TazoIcons.get_texture(id)
	art.modulate = Color.WHITE if owned else Color(0.1, 0.1, 0.18)
	(b.get_node("Body/Name") as Label).text = TazoDB.get_display_name(id) if owned else "???"
	var lv := GameConfig.get_tazo_level(id)
	var cost := b.get_node("Body/Cost") as CostBadge
	cost.visible = owned
	cost.value = maxi(10, TazoDB.get_cost(id) - TazoDB.level_cost_discount(lv))
	cost.queue_redraw()
	var bar := b.get_node("Body/Bar") as LvlBar
	bar.visible = owned
	bar.lv = lv
	bar.copies = GameConfig.get_tazo_copies(id)
	bar.need = TazoDB.level_cost_copies(lv)
	bar.maxed = lv >= TazoDB.MAX_LEVEL
	bar.can_up = GameConfig.can_level_tazo(id)
	bar.queue_redraw()
	var cnt := b.get_node("Body/Count") as CountPill
	cnt.visible = owned
	cnt.n = 1 + GameConfig.get_tazo_copies(id)
	cnt.queue_redraw()
	(b.get_node("Body/Bang") as Bang).visible = owned and bar.can_up


## Sombra en el piso: crece y se aclara cuando la carta se levanta.
class CardShadow extends Control:
	var lift := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2(1, 1), size - Vector2(2, 5))
		var k := lift / 12.0
		var grow := 4.0 * k
		draw_style_box(UiKit.box(Color(0, 0, 0, 0.35 - 0.12 * k), 14, 0),
			Rect2(r.position + Vector2(-grow, 4.0 + 2.0 * k), r.size + Vector2(grow * 2.0, 0.0)))


## Cara de la carta dibujada (marco de rareza, ventana del arte, franja del nombre).
class CardFace extends Control:
	const PAD := 9.0
	const BOTTOM := 64.0       # alto de la franja de abajo (nombre + barra)
	var col := Color.GRAY
	var owned := true
	var glow := false          # resaltada (elegir a quién cambiar)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2(1, 1), size - Vector2(2, 5))
		var frame := UiKit.box(col, 14, 0, 3, UiKit.NAVY)
		draw_style_box(frame, r)
		# brillo arriba del marco
		draw_style_box(UiKit.box(Color(1, 1, 1, 0.22), 10, 0), Rect2(r.position + Vector2(5, 4), Vector2(r.size.x - 10, 6)))
		# ventana del arte
		var win := Rect2(Vector2(PAD, PAD), Vector2(size.x - PAD * 2.0, size.y - PAD - BOTTOM))
		draw_style_box(UiKit.box(col.darkened(0.55) if owned else Color(0.1, 0.09, 0.14), 10, 0, 2, col.darkened(0.75)), win)
		# rayos sutiles dentro de la ventana
		var c := win.get_center()
		for i in range(8):
			var a := TAU * float(i) / 8.0
			var d1 := Vector2.from_angle(a)
			var d2 := Vector2.from_angle(a + 0.18)
			var L := win.size.length()
			var pts := PackedVector2Array([c, c + d1 * L, c + d2 * L])
			var clipped := Geometry2D.intersect_polygons(pts, PackedVector2Array([win.position, Vector2(win.end.x, win.position.y), win.end, Vector2(win.position.x, win.end.y)]))
			for poly in clipped:
				draw_colored_polygon(poly, Color(1, 1, 1, 0.05))
		# franja del nombre
		draw_style_box(UiKit.box(col.darkened(0.3), 8, 0), Rect2(Vector2(6, size.y - BOTTOM + 4), Vector2(size.x - 12, 24)))


## Casilla junto al mazo: abre la vista completa (abanico de cartas + "VER TODOS" + n/27).
class AllTile extends Control:
	var full := false
	var owned := 0
	var total := 0
	var avg := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2(1, 1), size - Vector2(2, 5))
		draw_style_box(UiKit.box(Color(0, 0, 0, 0.35), 14, 0), Rect2(r.position + Vector2(0, 4), r.size))
		draw_style_box(UiKit.box(UiKit.PANEL_SOLID.darkened(0.25) if full else UiKit.PANEL_SOLID, 14, 0, 3, UiKit.NAVY), r)
		draw_style_box(UiKit.box(Color(1, 1, 1, 0.18), 10, 0), Rect2(r.position + Vector2(5, 4), Vector2(r.size.x - 10, 6)))
		var c := Vector2(size.x * 0.5, size.y * 0.36)
		var f := UiKit.FONT
		if full:
			# adrenalina promedio del mazo (bolita naranja grande)
			var rr := minf(size.x * 0.3, 36.0)
			draw_circle(c + Vector2(0, 3), rr, UiKit.NAVY)
			draw_circle(c, rr, UiKit.NAVY)
			draw_circle(c, rr - 4.0, Color(1.0, 0.55, 0.2))
			draw_circle(c + Vector2(-rr * 0.3, -rr * 0.34), rr * 0.2, Color(1, 1, 1, 0.45))
			var avs := str(avg)
			var ats := f.get_string_size(avs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
			var ap := Vector2(c.x - ats.x * 0.5, c.y + 24 * 0.36)
			draw_string_outline(f, ap, avs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, UiKit.NAVY)
			draw_string(f, ap, avs, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
		else:
			var cw := minf(size.x * 0.34, 46.0)
			var ch := cw * 1.3
			var cols := [UiKit.RARITY_COLORS["BASICO"], UiKit.RARITY_COLORS["RARO"], UiKit.RARITY_COLORS["EPICO"]]
			for i in 3:
				draw_set_transform(c + Vector2((i - 1) * cw * 0.42, absf(i - 1) * 4.0), (i - 1) * 0.28)
				draw_style_box(UiKit.box(cols[i], 6, 0, 3, UiKit.NAVY), Rect2(-cw * 0.5, -ch * 0.5, cw, ch))
				draw_style_box(UiKit.box(Color(0, 0, 0, 0.25), 4, 0), Rect2(-cw * 0.5 + 5, -ch * 0.5 + 5, cw - 10, ch * 0.55))
			draw_set_transform(Vector2.ZERO, 0.0)
		var lines := ["ADRENALINA", "PROMEDIO"] if full else ["VER", "TODOS"]
		var fs := 14 if full else 18
		var y := size.y * 0.64
		for ln in lines:
			var lt := tr(ln)
			var ts := f.get_string_size(lt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var pp := Vector2((size.x - ts.x) * 0.5, y)
			draw_string_outline(f, pp, lt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, UiKit.NAVY)
			draw_string(f, pp, lt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
			y += fs + 2
		var cnt := "%d/%d" % [owned, total]
		var ts2 := f.get_string_size(cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		var pr := Rect2(Vector2((size.x - ts2.x) * 0.5 - 8, size.y - 34), Vector2(ts2.x + 16, 22))
		draw_style_box(UiKit.box(UiKit.NAVY, 10, 0), pr)
		draw_string(f, Vector2(pr.position.x + 8, pr.position.y + 16), cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiKit.YELLOW)


## "x3": cuántos tienes de ese Tazo.
class CountPill extends Control:
	var n := 1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(UiKit.box(UiKit.NAVY, 10, 0, 2, Color(1, 1, 1, 0.5)), Rect2(Vector2.ZERO, size))
		var txt := "x%d" % n
		var fs := 15
		var f := UiKit.FONT
		var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(f, Vector2((size.x - ts.x) * 0.5, size.y * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## "!" rojo que rebota: ya puedes mejorar este Tazo.
class Bang extends Control:
	var _t := randf() * 3.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var hop := absf(sin(_t * 4.0)) * 4.0 if fposmod(_t, 2.0) < 0.8 else 0.0
		var c := size * 0.5 - Vector2(0, hop)
		var rr := minf(size.x, size.y) * 0.5 - 2.0
		draw_circle(c + Vector2(0, 3), rr, UiKit.NAVY)
		draw_circle(c, rr, UiKit.NAVY)
		draw_circle(c, rr - 3.0, UiKit.CORAL.lightened(0.1))
		draw_circle(c + Vector2(-rr * 0.3, -rr * 0.35), rr * 0.2, Color(1, 1, 1, 0.5))
		var fs := 24
		var f := UiKit.FONT
		var ts := f.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var p := Vector2(c.x - ts.x * 0.5, c.y + fs * 0.36)
		draw_string_outline(f, p, "!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, UiKit.NAVY)
		draw_string(f, p, "!", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Barra de mejora: "NV2 · 1/2" (repetidos que tienes / que pide). Verde con ▲ si ya se puede.
class LvlBar extends Control:
	var lv := 1
	var copies := 0
	var need := 1
	var maxed := false
	var can_up := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UiKit.box(UiKit.NAVY, 8, 0), r)
		var k := 1.0 if (maxed or can_up) else clampf(float(copies) / float(maxi(1, need)), 0.0, 1.0)
		var col := UiKit.YELLOW if maxed else (UiKit.GREEN.lightened(0.15) if can_up else UiKit.BLUE.lightened(0.1))
		if k > 0.0:
			draw_style_box(UiKit.box(col, 8, 0), Rect2(r.position + Vector2(2, 2), Vector2((r.size.x - 4) * k, r.size.y - 4)))
		var txt := tr("NV MÁX") if maxed else (tr("▲ NV%d") % (lv + 1) if can_up else tr("NV%d · %d/%d") % [lv, copies, need])
		var fs := 15
		var f := UiKit.FONT
		var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var p := Vector2((size.x - ts.x) * 0.5, size.y * 0.5 + fs * 0.36)
		draw_string_outline(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, UiKit.NAVY)
		draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Costo de adrenalina: bolita naranja con el número.
class CostBadge extends Control:
	var value := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var rr := minf(size.x, size.y) * 0.5
		draw_circle(c + Vector2(0, 2), rr, UiKit.NAVY)
		draw_circle(c, rr, UiKit.NAVY)
		draw_circle(c, rr - 3.0, Color(1.0, 0.55, 0.2))
		draw_circle(c + Vector2(-rr * 0.3, -rr * 0.32), rr * 0.2, Color(1, 1, 1, 0.45))
		var txt := str(value)
		var fs := 17
		var f := UiKit.FONT
		var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var p := Vector2(c.x - ts.x * 0.5, c.y + fs * 0.36)
		draw_string_outline(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, UiKit.NAVY)
		draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _style_card(b: Button, _id: String, highlight: bool, dim: bool) -> void:
	var body := b.get_node("Body") as Control
	var sh := b.get_node("Shadow") as CardShadow
	var target := -12.0 if highlight else 0.0
	if not is_equal_approx(body.offset_top, target):
		var tw := b.create_tween().set_parallel()
		var up := func(v: float) -> void:
			body.offset_top = v
			body.offset_bottom = v
			sh.lift = -v
			sh.queue_redraw()
		tw.tween_method(up, body.offset_top, target, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# atenuado opaco (la transparencia dejaba ver la sombra y se veía borroso)
	b.modulate = Color(0.6, 0.62, 0.7) if dim else Color.WHITE


func _pick(id: String, card: Button) -> void:
	UiKit.press_pop(card)
	if _swap_id != "":
		_end_swap()
	if not GameConfig.owns_tazo(id):
		UiKit.toast(_overlay_parent(), "CONSÍGUELO EN LAS BOLSAS DE BOTANA")
		return
	if _replace_slot >= 0:
		var si := _replace_slot
		_end_replace()
		_put_in_deck(si, id)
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
		var nid := _swap_id
		_end_swap()
		_put_in_deck(idx, nid)
		return
	if _replace_slot >= 0:
		var same := _replace_slot == idx
		_end_replace()
		if same:
			return
		_begin_replace(idx)
		return
	var id := String(_deck[idx])
	_focus_id = id
	_info.text = _short(id)
	_show_popup(c, [["INFO", UiKit.BLUE, func() -> void: _open_info(id)],
		["CAMBIAR", UiKit.GREEN, func() -> void: _begin_replace(idx)]])


## Mete el Tazo en el hueco del mazo, con brinquito de la carta.
func _put_in_deck(idx: int, id: String) -> void:
	_deck[idx] = id
	GameConfig.set_player_deck(slot, _deck)
	deck_changed.emit(_deck.duplicate())
	_focus_id = id
	_refresh_deck()
	var c := _deck_cards[idx]
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(1.15, 1.15), 0.08)
	tw.tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_info.text = _short(id)


## CAMBIAR (desde una carta del mazo): se abre la vista completa y las cartas que pueden
## entrar laten; tocas una y entra en ese hueco.
func _begin_replace(idx: int) -> void:
	_close_popup()
	if _swap_id != "":
		_end_swap()
	_open_full()
	_replace_slot = idx
	_info.text = tr("ELIGE QUÉ TAZO ENTRA EN LUGAR DE %s") % tr(TazoDB.get_display_name(String(_deck[idx])))
	_cancel_btn.visible = true
	_refresh_deck()
	if _coll_scroll:
		_coll_scroll.scroll_vertical = 0
	for id in _coll_cards:
		if GameConfig.owns_tazo(id):
			var c: Button = _coll_cards[id]
			c.pivot_offset = c.size * 0.5
			var tw := c.create_tween().set_loops()
			tw.tween_property(c, "scale", Vector2(1.04, 1.04), 0.35).set_trans(Tween.TRANS_SINE)
			tw.tween_property(c, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_SINE)
			_bobs.append(tw)


func _end_replace() -> void:
	_replace_slot = -1
	_info.text = "Toca un Tazo para ver qué hace o usarlo"
	_cancel_btn.visible = false
	for tw in _bobs:
		if tw and tw.is_valid():
			tw.kill()
	_bobs.clear()
	for id in _coll_cards:
		(_coll_cards[id] as Button).scale = Vector2.ONE
	_refresh_deck()


func _cancel_modes() -> void:
	if _swap_id != "":
		_end_swap()
	if _replace_slot >= 0:
		_end_replace()


## Vista completa: la misma página del mazo se pasa a pantalla entera (más espacio para la
## colección) y al cerrar regresa a su lugar.
func _open_full() -> void:
	if _full:
		return
	_close_popup()
	var root := Control.new()
	root.add_to_group("menu_modal")
	root.set_meta("on_back", _close_full)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UiKit.NAVY
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var pnl := PanelContainer.new()
	pnl.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL_SOLID.darkened(0.35), 18, 16, 3, Color(0, 0, 0, 0.4)))
	pnl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pnl.offset_left = 14; pnl.offset_right = -14; pnl.offset_top = 40; pnl.offset_bottom = -24
	root.add_child(pnl)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pnl.add_child(vb)
	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(holder)
	var done := UiKit.button("LISTO", UiKit.YELLOW, 26, 72)
	done.pressed.connect(_close_full)
	vb.add_child(done)
	_overlay_parent().add_child(root)
	_deck_home = _deck_page.get_parent()
	_deck_page.reparent(holder, false)
	_deck_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_full = root
	_coll_order = ""
	_refresh_deck()
	root.modulate.a = 0.0
	var tw := root.create_tween()
	tw.tween_property(root, "modulate:a", 1.0, 0.14)


func _close_full() -> void:
	if _full == null:
		return
	_cancel_modes()
	_deck_page.reparent(_deck_home, false)
	_deck_home.move_child(_deck_page, 0)
	_deck_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deck_page.visible = not _is_skin
	_full.queue_free()
	_full = null
	_coll_order = ""
	_refresh_deck()


## Modo "elige cuál cambiar": tu mazo tiembla y la colección se apaga.
func _begin_swap(id: String) -> void:
	_swap_id = id
	_close_popup()
	_info.text = tr("TOCA EL TAZO DE TU MAZO QUE QUIERES CAMBIAR POR %s") % tr(TazoDB.get_display_name(id))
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
	_info.text = "Toca un Tazo para ver qué hace o usarlo"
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
	catcher.add_to_group("menu_modal")
	catcher.set_meta("on_back", _close_popup)
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and (e as InputEventMouseButton).pressed) or (e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed):
			_close_popup())
	var host := _overlay_parent()
	host.add_child(catcher)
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
	var origin := host.get_global_rect().position
	box.reset_size()
	var h := 68.0 * opts.size()
	var y := r.position.y + r.size.y * 0.5 - h * 0.5
	box.position = Vector2(r.position.x + r.size.x * 0.5 - maxf(card.size.x, 150.0) * 0.5, y) - origin
	box.position.x = clampf(box.position.x, 8.0, host.size.x - maxf(card.size.x, 150.0) - 8.0)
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
	root.add_to_group("menu_modal")
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.85)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var p := PanelContainer.new()
	var prc: Color = UiKit.RARITY_COLORS.get(String(TazoDB.MATERIALS[GameConfig.get_tazo_material(id)]["rarity"]), UiKit.GREY)
	p.add_theme_stylebox_override("panel", UiKit.skin_box(prc.darkened(0.55), 16.0))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(580, 0)
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	# arriba: el tazo y, si hay, el video del tazo en acción (grabado de una partida)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	var clip := _tazo_clip(id)
	var art := TextureRect.new()
	art.texture = TazoIcons.get_texture(id)
	art.custom_minimum_size = Vector2(260 if clip else 0, 240)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top.add_child(art)
	if clip:
		top.add_child(clip)
	var insp := UiKit.button("VER EN 3D", UiKit.BLUE, 18, 52)
	insp.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	insp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	insp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	insp.offset_right = -4; insp.offset_bottom = -4
	insp.pressed.connect(func() -> void: TazoViewer.open(_overlay_parent(), id))
	art.add_child(insp)
	var n := UiKit.label(TazoDB.get_display_name(id), 40, Color.WHITE, 10)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var mat: Dictionary = TazoDB.MATERIALS[GameConfig.get_tazo_material(id)]
	var lv := GameConfig.get_tazo_level(id)
	var rc: Color = UiKit.RARITY_COLORS.get(String(mat["rarity"]), UiKit.GREY)
	var tags := HBoxContainer.new()
	tags.alignment = BoxContainer.ALIGNMENT_CENTER
	tags.add_theme_constant_override("separation", 8)
	v.add_child(tags)
	tags.add_child(UiKit.tag("%s · %s" % [tr(String(mat["name"])), tr(String(RARITY_LABEL.get(String(mat["rarity"]), "")))], rc, 18))
	tags.add_child(UiKit.tag(tr("NIVEL %d") % lv, UiKit.BLUE, 18))
	tags.add_child(UiKit.tag(tr("%d ADRENALINA") % maxi(10, TazoDB.get_cost(id) - TazoDB.level_cost_discount(lv)), ADRENALINA_COL, 18))
	var d := UiKit.label(String(TazoDB.get_info(id).get("desc", "")), 24, UiKit.CREAM, 6)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.custom_minimum_size.x = 520
	v.add_child(d)
	var n_sub := int(mat["substats"])
	var sh := UiKit.label(tr("EXTRAS POR SER %s: %d") % [tr(String(mat["name"])), n_sub] if n_sub > 0 else "PLÁSTICO: SIN EXTRAS (LAS RAREZAS ALTAS TRAEN MÁS)", 18, rc.lightened(0.35), 5)
	sh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sh)
	for st in GameConfig.get_tazo_stats(id):
		var sl := UiKit.label("+ " + TazoDB.stat_text(st, lv), 22, UiKit.GREEN.lightened(0.35), 6)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sl)
	# mejora: barra de repetidos + costo, claro
	if lv < TazoDB.MAX_LEVEL:
		var up_l := UiKit.label(tr("MEJORAR A NIVEL %d: -2 DE COSTO Y +8%% A SUS EXTRAS") % (lv + 1), 18, UiKit.CREAM, 5)
		up_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(up_l)
		var bar := LvlBar.new()
		bar.custom_minimum_size = Vector2(0, 34)
		bar.lv = lv
		bar.copies = GameConfig.get_tazo_copies(id)
		bar.need = TazoDB.level_cost_copies(lv)
		bar.can_up = GameConfig.can_level_tazo(id)
		v.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var close := func() -> void: root.queue_free()
	if lv < TazoDB.MAX_LEVEL:
		var can := GameConfig.can_level_tazo(id)
		var up := UiKit.button(tr("MEJORAR  %d") % TazoDB.level_cost_canicas(lv), UiKit.GREEN if can else UiKit.GREY, 24, 76, "canica")
		up.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		up.disabled = not can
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


const TAZO_CLIPS := "res://assets/tazo_clips/%s.ogv"

## Video corto del tazo en acción (se repite, sin sonido). null si ese tazo todavía no tiene video.
func _tazo_clip(id: String) -> Control:
	var path := TAZO_CLIPS % id
	if not ResourceLoader.exists(path):
		return null
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.box(UiBox.INK, 12, 4))
	var vp := VideoStreamPlayer.new()
	vp.stream = load(path)
	vp.custom_minimum_size = Vector2(240, 360)
	vp.expand = true
	vp.loop = true
	vp.autoplay = true
	vp.volume_db = -80.0
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(vp)
	return frame


func _overlay_parent() -> Control:
	var n: Node = self
	while n.get_parent() is Control:
		n = n.get_parent()
	return n as Control


## Una línea: nombre, nivel y qué hace.
func _short(id: String) -> String:
	return tr("%s NV%d: %s") % [tr(TazoDB.get_display_name(id)), GameConfig.get_tazo_level(id), tr(String(TazoDB.get_info(id).get("desc", "")))]


func _refresh_deck() -> void:
	_deck = GameConfig.get_player_deck(slot) if _deck.is_empty() else _deck
	for i in 3:
		_fill_card(_deck_cards[i], String(_deck[i]))
		_style_card(_deck_cards[i], String(_deck[i]), _swap_id != "" or i == _replace_slot, _replace_slot >= 0 and i != _replace_slot)
	_rebuild_collection()
	for id in _coll_cards:
		var own := GameConfig.owns_tazo(id)
		_fill_card(_coll_cards[id], id)
		_style_card(_coll_cards[id], id, id == _swap_id,
			(_swap_id != "" and id != _swap_id) or not own)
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
	_lvl_btn.text = tr("SUBIR A NV%d · %d CANICAS · %d/%d REPETIDOS") % [lv + 1, TazoDB.level_cost_canicas(lv), GameConfig.get_tazo_copies(_focus_id), TazoDB.level_cost_copies(lv)]
	_lvl_btn.disabled = not GameConfig.can_level_tazo(_focus_id)


func _on_level_up() -> void:
	if GameConfig.level_up_tazo(_focus_id):
		UiKit.press_pop(_lvl_btn)
		UiKit.toast(_overlay_parent(), tr("¡%s SUBIÓ A NIVEL %d!") % [tr(TazoDB.get_display_name(_focus_id)), GameConfig.get_tazo_level(_focus_id)])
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
		var b := UiKit.button(tr("J%d") % (i + 1), UiKit.PANEL_SOLID, 24, 64)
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

	# Efecto de disparo (todos traen Resortera; los demás salen en bolsas)
	var fx_title := UiKit.label("EFECTO DE DISPARO", 24, UiKit.YELLOW, 7)
	v.add_child(fx_title)
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 10)
	v.add_child(frow)
	var fprev := UiKit.button("", UiKit.BLUE, 24, 72, "flecha_izq")
	fprev.custom_minimum_size = Vector2(88, 72)
	fprev.add_theme_constant_override("icon_max_width", 32)
	fprev.pressed.connect(func() -> void: _cycle_fx(-1))
	frow.add_child(fprev)
	var finfo := VBoxContainer.new()
	finfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	finfo.alignment = BoxContainer.ALIGNMENT_CENTER
	frow.add_child(finfo)
	_fx_name = UiKit.label("", 28, Color.WHITE, 8)
	_fx_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	finfo.add_child(_fx_name)
	_fx_desc = UiKit.label("", 17, UiKit.CREAM, 5)
	_fx_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	finfo.add_child(_fx_desc)
	var fnext := UiKit.button("", UiKit.BLUE, 24, 72, "flecha_der")
	fnext.custom_minimum_size = Vector2(88, 72)
	fnext.add_theme_constant_override("icon_max_width", 32)
	fnext.pressed.connect(func() -> void: _cycle_fx(1))
	frow.add_child(fnext)
	return v


var _fx_name: Label
var _fx_desc: Label


func _cycle_fx(dir: int) -> void:
	var ids: Array = GameConfig.SHOT_FX.keys()
	var idx := maxi(ids.find(GameConfig.shot_fx), 0)
	for step in range(1, ids.size() + 1):
		var cand := String(ids[posmod(idx + dir * step, ids.size())])
		if GameConfig.owned_shot_fx.has(cand):
			GameConfig.set_shot_fx(cand)
			break
	_refresh_skin()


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
	if _fx_name:
		var fxd: Dictionary = GameConfig.SHOT_FX.get(GameConfig.shot_fx, GameConfig.SHOT_FX["resortera"])
		var have := GameConfig.owned_shot_fx.size()
		_fx_name.text = String(fxd["name"])
		_fx_desc.text = tr(String(fxd["desc"])) + ("  ·  %d/%d" % [have, GameConfig.SHOT_FX.size()])
	var ci := int(cfg.get("color_index", 0))
	_color_name.text = tr("COLOR: %s") % tr(String(GameConfig.COLOR_PRESETS[ci]["name"]))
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
	var txt := tr("%s NV%d: %s") % [tr(TazoDB.get_display_name(id)), lv, tr(String(TazoDB.get_info(id).get("desc", "")))]
	if id in TazoDB.BILLIARD_ONLY:
		txt += " " + tr("(solo billar)")
	var parts: Array[String] = []
	for st in GameConfig.get_tazo_stats(id):
		parts.append(TazoDB.stat_text(st, lv))
	if not parts.is_empty():
		txt += "  ·  " + "  ·  ".join(parts)
	return txt


func _exit_tree() -> void:
	UiKit.disconnect_from_config(self)
