extends Control
class_name ShopScreen
## Pestaña izquierda: tienda por secciones al estilo Clash Royale.
## Regalo diario · Bolsas de Botana (se abren al comprar) · Canicas (skins) · Monedas (pagos: pendiente).

const COIN_PACKS := [
	{"amount": 80, "price": "$19", "icon": "moneda"},
	{"amount": 500, "price": "$99", "icon": "monedas_pila"},
	{"amount": 1200, "price": "$199", "icon": "monedas_monton"},
]

var _list: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	DragScroll.attach(scroll)
	scroll.scroll_deadzone = 14
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	scroll.add_child(_list)
	GameConfig.styles_changed.connect(_rebuild)
	GameConfig.marbles_bank_changed.connect(_on_money_changed)
	GameConfig.monedas_changed.connect(_on_money_changed)
	_rebuild()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()

	# Regalo diario
	_list.add_child(_section("REGALO DEL DÍA"))
	var gift := UiKit.panel(UiKit.PANEL, 20, 12)
	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 14)
	gift.add_child(gh)
	gh.add_child(_icon("regalo", 96))
	var gi := VBoxContainer.new()
	gi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gi.alignment = BoxContainer.ALIGNMENT_CENTER
	var gt := UiKit.label("25 CANICAS GRATIS", 26, Color.WHITE, 7)
	gt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gt.custom_minimum_size.x = 10
	gi.add_child(gt)
	gi.add_child(UiKit.label("Vuelve mañana", 18, UiKit.CREAM, 5))
	gh.add_child(gi)
	var can := GameConfig.can_claim_gift()
	var gb := UiKit.button("GRATIS" if can else "MAÑANA", UiKit.GREEN if can else UiKit.GREY, 24, 76)
	gb.custom_minimum_size = Vector2(150, 76)
	gb.disabled = not can
	gb.pressed.connect(func() -> void:
		if GameConfig.claim_gift() > 0:
			UiKit.toast(self, "+25 CANICAS"))
	gh.add_child(gb)
	_list.add_child(gift)

	# Bolsas de Botana
	_list.add_child(_section("BOLSAS DE BOTANA"))
	var bags_row := _grid(3)
	for kind in ["chica", "mediana", "familiar"]:
		var info: Dictionary = GameConfig.BAG_KINDS[kind]
		var desc := "%d TAZOS" % int(info["tazos"])
		var bc := _card("", String(info["name"]).replace("BOLSA ", ""), desc,
			int(info["price"]), String(info["currency"]), false, func() -> void: _buy_bag(kind))
		var bth := Thumb3D.bag(kind, 110)
		bth.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bc.get_node("V").add_child(bth)
		bc.get_node("V").move_child(bth, 0)
		bags_row.add_child(bc)
	_list.add_child(bags_row)

	# Canicas (skins)
	_list.add_child(_section("CANICAS"))
	var st_row := _grid(3)
	var pcol: Color = UiKit.CORAL
	for sid in GameConfig.SHOP_STYLES.keys():
		var offer: Dictionary = GameConfig.SHOP_STYLES[sid]
		var name := String(sid).to_upper()
		for s in GameConfig.MARBLE_STYLES:
			if s["id"] == sid:
				name = String(s["name"])
		var owned := GameConfig.owns_style(String(sid))
		var sc := _card("", name, "SKIN", int(offer["price"]), String(offer["currency"]), owned,
			func() -> void: _buy_style(String(sid)))
		var mth := Thumb3D.marble(String(sid), pcol, 84)
		mth.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		sc.get_node("V").add_child(mth)
		sc.get_node("V").move_child(mth, 0)
		st_row.add_child(sc)
	_list.add_child(st_row)

	# Envases (skins del recipiente de canicas)
	_list.add_child(_section("ENVASES"))
	var e_row := _grid(3)
	for eid in GameConfig.ENVASES.keys():
		var info: Dictionary = GameConfig.ENVASES[eid]
		var owned := GameConfig.owned_envases.has(eid)
		var ec := _card("", String(info["name"]), "ENVASE", int(info["price"]), String(info["currency"]), owned,
			func() -> void: _buy_envase(String(eid)))
		var ico := EnvaseIcon.new()
		ico.tint = info["tint"]
		ico.custom_minimum_size = Vector2(84, 96)
		ico.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ec.get_node("V").add_child(ico)
		ec.get_node("V").move_child(ico, 0)
		if owned:
			var b := ec.get_node("V/Buy") as Button
			var on: bool = GameConfig.envase == String(eid)
			b.text = "PUESTO" if on else "USAR"
			b.icon = null
			b.disabled = on
			UiKit.style_button(b, UiKit.GREY if on else UiKit.BLUE)
			if not on:
				b.pressed.connect(func() -> void:
					GameConfig.set_envase(String(eid))
					UiKit.toast(self, "¡%s PUESTO!" % String(info["name"]))
					_rebuild())
		e_row.add_child(ec)
	_list.add_child(e_row)

	# Monedas (dinero real: pendiente)
	_list.add_child(_section("MONEDAS"))
	var c_row := _grid(3)
	for pack in COIN_PACKS:
		var card := _card(String(pack["icon"]), "%d" % int(pack["amount"]), "MONEDAS", 0, "", false,
			func() -> void: UiKit.toast(self, "PAGOS: PRÓXIMAMENTE"))
		var b := card.get_node("V/Buy") as Button
		b.text = String(pack["price"])
		b.icon = null
		c_row.add_child(card)
	_list.add_child(c_row)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 16)
	_list.add_child(pad)


func _section(text: String) -> Control:
	var l := UiKit.label(text, 30, UiKit.YELLOW, 9)
	return l


## Rejilla fija: nada se sale de la pantalla (antes las filas empujaban el inicio).
func _grid(cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	return g


func _row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	return h


func _icon(name: String, px: float) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = UiKit.icon(name)
	ic.custom_minimum_size = Vector2(px, px) if ic.texture else Vector2(0, 8)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


## Tarjeta vertical: ícono, nombre, detalle y botón de precio (verde si alcanza, gris si no).
func _card(icon: String, title: String, sub: String, price: int, currency: String, owned: bool, on_buy: Callable) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 2.0))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var v := VBoxContainer.new()
	v.name = "V"
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	if icon != "":
		v.add_child(_icon(icon, 104))
	var t := UiKit.label(title, 22, Color.WHITE, 7)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.clip_text = true
	t.custom_minimum_size.x = 10
	v.add_child(t)
	var s := UiKit.label(sub, 16, UiKit.CREAM, 5)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	var afford := currency == "" or GameConfig.get_currency(currency) >= price
	var b: Button
	if owned:
		b = UiKit.button("TIENES", UiKit.GREY, 20, 60, "check")
		b.disabled = true
	else:
		b = UiKit.button(str(price), UiKit.GREEN if afford else UiKit.GREY, 22, 60,
			"moneda" if currency == "monedas" else ("canica" if currency == "canicas" else ""))
		b.pressed.connect(on_buy)
	b.name = "Buy"
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # deja deslizar la lista aunque el dedo empiece en la carta
	v.add_child(b)
	return p


func _buy_bag(kind: String) -> void:
	var info: Dictionary = GameConfig.BAG_KINDS[kind]
	var cur := String(info["currency"])
	var price := int(info["price"])
	if not GameConfig.spend(cur, price):
		UiKit.toast(self, "FALTAN %d %s" % [price - GameConfig.get_currency(cur), cur.to_upper()])
		return
	var result := GameConfig.open_bag(kind)
	BagOpener.open(_overlay_parent(), result)


func _buy_envase(eid: String) -> void:
	var info: Dictionary = GameConfig.ENVASES[eid]
	if GameConfig.buy_envase(eid):
		UiKit.toast(self, "¡%s! YA ES TU ENVASE" % String(info["name"]))
		_rebuild()
	else:
		var cur := String(info["currency"])
		UiKit.toast(self, "FALTAN %d %s" % [int(info["price"]) - GameConfig.get_currency(cur), cur.to_upper()])


## Botellita dibujada para la tienda (silueta con el color del envase).
class EnvaseIcon extends Control:
	var tint := Color.WHITE
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var ink := Color(0.07, 0.04, 0.1)
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var pts := PackedVector2Array([
			Vector2(cx - 7, 4), Vector2(cx + 7, 4), Vector2(cx + 7, h * 0.22), Vector2(cx + 20, h * 0.42),
			Vector2(cx + 20, h - 6), Vector2(cx - 20, h - 6), Vector2(cx - 20, h * 0.42), Vector2(cx - 7, h * 0.22)])
		var o := PackedVector2Array()
		for p in pts:
			o.append(Vector2(cx, h * 0.5) + (p - Vector2(cx, h * 0.5)) * 1.1)
		draw_colored_polygon(o, ink)
		draw_colored_polygon(pts, Color(tint, 0.9))
		draw_rect(Rect2(cx - 20, h * 0.55, 40, h * 0.18), Color(1, 1, 1, 0.55))
		draw_line(Vector2(cx - 12, h * 0.45), Vector2(cx - 12, h - 14), Color(1, 1, 1, 0.7), 4.0)


func _buy_style(sid: String) -> void:
	var offer: Dictionary = GameConfig.SHOP_STYLES[sid]
	var cur := String(offer["currency"])
	if GameConfig.buy_style(sid):
		UiKit.toast(self, "¡CANICA NUEVA! PÓNTELA EN MAZO")
	else:
		UiKit.toast(self, "FALTAN %d %s" % [int(offer["price"]) - GameConfig.get_currency(cur), cur.to_upper()])


## La capa de UI completa del menú (para que la pantalla de abrir bolsa tape todo).
func _overlay_parent() -> Control:
	var n: Node = self
	while n.get_parent() is Control:
		n = n.get_parent()
	return n as Control


func _exit_tree() -> void:
	UiKit.disconnect_from_config(self)


func _on_money_changed(_v: int) -> void:
	_rebuild()
