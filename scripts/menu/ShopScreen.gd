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
	Ads.no_ads_changed.connect(_rebuild)
	Ads.price_changed.connect(func(_p: String) -> void: _rebuild())
	Ads.product_granted.connect(_on_product_granted)
	GameConfig.stash_changed.connect(_rebuild_keep_scroll)
	_rebuild()


var _all_styles := false


# Colores limpios (sin oscurecer: el naranja y el amarillo oscurecidos se ven cafés)
const SEC_GIFT := Color(1.0, 0.78, 0.22)
const SEC_BAGS := Color(0.93, 0.36, 0.60)
const SEC_SKINS := Color(0.27, 0.60, 1.0)
const SEC_ENV := Color(0.62, 0.38, 0.95)
const SEC_COINS := Color(0.20, 0.74, 0.64)
const SEC_FX := Color(1.0, 0.55, 0.2)
const SEC_FEST := Color(0.95, 0.30, 0.42)
const SEC_OFFER := Color(1.0, 0.42, 0.18)
const WINDOW := Color(0.15, 0.10, 0.21)        # ventana del arte: morado oscuro del juego
const TILE_H := 262.0
const RARITY_ORDER := ["BASICO", "NORMAL", "RARO", "EPICO"]


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()

	# Regalo diario: carta destacada
	_list.add_child(_banner(tr("REGALO DEL DÍA"), tr("UNO CADA DÍA"), SEC_GIFT))
	_list.add_child(_featured_gift())
	# Anuncios (solo con anuncios activos): monedas por anuncio y Sin anuncios
	if Ads.rewarded_on():
		_list.add_child(_ad_coins_card())
	if Ads.can_buy_no_ads() or GameConfig.no_ads:
		_list.add_child(_no_ads_card())

	# Ofertas con dinero real: paquete OMAKASE y bolsas al mayoreo
	_list.add_child(_banner(tr("OFERTAS"), tr("PAQUETES CON DESCUENTO"), SEC_OFFER))
	if not GameConfig.bag_stash.is_empty():
		_list.add_child(_stash_card())
	if not GameConfig.owns_product("paquete_omakase"):
		_list.add_child(_bundle_card("paquete_omakase"))
	var of_row := _grid(2)
	for pid in ["bolsas_5", "bolsas_12"]:
		of_row.add_child(_offer_tile(String(pid)))
	_list.add_child(of_row)

	# Bolsas de Botana
	_list.add_child(_banner(tr("BOLSAS DE BOTANA"), tr("SE ABREN AL COMPRARLAS"), SEC_BAGS))
	var bags_row := _grid(3)
	for kind in ["chica", "mediana", "familiar"]:
		var info: Dictionary = GameConfig.BAG_KINDS[kind]
		var k := String(kind)
		bags_row.add_child(_tile(String(info["name"]).replace("BOLSA ", ""), Thumb3D.bag(k, 128),
			tr("%d TAZOS") % int(info["tazos"]), int(info["price"]), String(info["currency"]), false, SEC_BAGS,
			func() -> void: _confirm_bag(k)))
	_list.add_child(bags_row)

	# Canicas (skins): solo 6 y cambian cada 3 días
	var left := GameConfig.shop_rotation_left()
	var when := ("%dD %dH" % [left / 86400, (left % 86400) / 3600]) if left >= 86400 else ("%dH %dM" % [left / 3600, (left % 3600) / 60])
	_list.add_child(_banner(tr("CANICAS"), tr("CAMBIAN EN %s") % when, SEC_SKINS))
	var st_row := _grid(3)
	for sid in GameConfig.shop_rotation():
		var id := String(sid)
		if not GameConfig.SHOP_STYLES.has(id):
			continue
		var offer: Dictionary = GameConfig.SHOP_STYLES[id]
		var badge := "NUEVA" if id in GameConfig.SHOP_NEW and not GameConfig.owns_style(id) else ""
		st_row.add_child(_tile(_style_name(id), Thumb3D.marble(id, UiKit.CORAL, 104), badge,
			int(offer["price"]), String(offer["currency"]), GameConfig.owns_style(id), SEC_SKINS,
			func() -> void: _confirm_style(id)))
	_list.add_child(st_row)

	# Festejos (al meter canica): los sencillos son gratis
	_list.add_child(_banner(tr("FESTEJOS"), tr("AL METER UNA CANICA"), SEC_FEST))
	var fe_row := _grid(2)
	for fid in GameConfig.SHOP_FESTEJOS.keys():
		var id := String(fid)
		var offer: Dictionary = GameConfig.SHOP_FESTEJOS[id]
		fe_row.add_child(_tile(String(GameConfig.FESTEJOS[id]), _clip_art(id, 146), "",
			int(offer["price"]), String(offer["currency"]), GameConfig.owns_festejo(id), SEC_FEST,
			func() -> void: _confirm_festejo(id)))
	_list.add_child(fe_row)

	# Efectos de disparo (estelas y demás)
	_list.add_child(_banner(tr("EFECTOS"), tr("AL SOLTAR TU TIRO"), SEC_FX))
	var fx_row := _grid(3)
	for fid in GameConfig.SHOP_FX.keys():
		var id := String(fid)
		var offer: Dictionary = GameConfig.SHOP_FX[id]
		var owned := GameConfig.owned_shot_fx.has(id)
		fx_row.add_child(_tile(String(GameConfig.SHOT_FX[id]["name"]), Thumb3D.fx(id, 104), "",
			int(offer["price"]), String(offer["currency"]), owned, SEC_FX,
			func() -> void: _confirm_fx(id)))
	_list.add_child(fx_row)

	# Envases: donde se juntan tus canicas en la partida. Si ya lo tienes, tocarlo te lo pone.
	_list.add_child(_banner(tr("ENVASES"), tr("DONDE SE JUNTAN TUS CANICAS"), SEC_ENV))
	var en_row := _grid(2)
	for eid in GameConfig.SHOP_ENVASES:
		var id := String(eid)
		var info: Dictionary = GameConfig.ENVASES[id]
		var have := GameConfig.owned_envases.has(id)
		var badge := "PUESTO" if GameConfig.envase == id else ""
		en_row.add_child(_tile(String(info["name"]), _envase_art(id, 150), badge,
			int(info["price"]), String(info["currency"]), have, SEC_ENV,
			func() -> void: _confirm_envase(id)))
	_list.add_child(en_row)

	# Monedas (dinero real: pendiente)
	_list.add_child(_banner(tr("MONEDAS"), tr("PAGOS PRÓXIMAMENTE"), SEC_COINS))
	var c_row := _grid(3)
	for pack in COIN_PACKS:
		var t := _tile("%d" % int(pack["amount"]), _icon(String(pack["icon"]), 120), "MONEDAS", 0, "", false, SEC_COINS,
			func() -> void: UiKit.toast(_overlay_parent(), "PAGOS: PRÓXIMAMENTE"))
		(t.get_node("Price/H/L") as Label).text = String(pack["price"])
		c_row.add_child(t)
	_list.add_child(c_row)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 16)
	_list.add_child(pad)


func _style_name(id: String) -> String:
	for s in GameConfig.MARBLE_STYLES:
		if s["id"] == id:
			return String(s["name"])
	return id.to_upper()


func _style_desc(id: String) -> String:
	for s in GameConfig.MARBLE_STYLES:
		if s["id"] == id:
			return String(s.get("desc", ""))
	return ""


## Listón de sección: banda de color con puntas dobladas, título y subtítulo.
func _banner(title: String, sub: String, col: Color) -> Control:
	var r := Ribbon.new()
	r.col = col
	r.title = title
	r.sub = sub
	r.custom_minimum_size = Vector2(0, 76)
	return r


class Ribbon extends Control:
	var col := Color.WHITE
	var title := ""
	var sub := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var y0 := 10.0
		var h := 44.0
		# puntas dobladas (más oscuras, detrás de la banda)
		for sgn: float in [-1.0, 1.0]:
			var x := w * 0.5 + sgn * (w * 0.5 - 6.0)
			var tail := PackedVector2Array([Vector2(x, y0 + 8), Vector2(x - sgn * 40.0, y0 + 8),
				Vector2(x - sgn * 40.0, y0 + h + 8), Vector2(x, y0 + h + 8), Vector2(x - sgn * 12.0, y0 + h * 0.5 + 8)])
			draw_colored_polygon(tail, col.darkened(0.3).lerp(Color(0.35, 0.2, 0.45), 0.35))
			var outline := tail.duplicate()
			outline.append(tail[0])
			draw_polyline(outline, UiKit.NAVY, 3.0)
		var band := Rect2(Vector2(26, y0), Vector2(w - 52, h))
		draw_style_box(UiKit.box(col, 8, 0, 3, UiKit.NAVY), band)
		draw_style_box(UiKit.box(Color(1, 1, 1, 0.25), 6, 0), Rect2(band.position + Vector2(6, 4), Vector2(band.size.x - 12, 8)))
		var f := UiKit.FONT
		var fs := 26
		var ts := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var p := Vector2((w - ts.x) * 0.5, y0 + h * 0.5 + fs * 0.36)
		draw_string_outline(f, p, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, UiKit.NAVY)
		draw_string(f, p, title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if sub != "":
			var ss := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
			var sp := Vector2((w - ss.x) * 0.5, y0 + h + 20)
			draw_string_outline(f, sp, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, UiKit.NAVY)
			draw_string(f, sp, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.CREAM)


## Regalo del día: carta grande; toda la carta se toca.
func _featured_gift() -> Control:
	var can := GameConfig.can_claim_gift()
	var b := _bare_button(Vector2(0, 170))
	var face := TileFace.new()
	face.col = SEC_GIFT if can else UiKit.PANEL_SOLID
	face.window_top = 12.0
	face.window_bottom = 12.0
	face.glow_center = Vector2(0.13, 0.5)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 26; h.offset_right = -26; h.offset_top = 14; h.offset_bottom = -18
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(_icon("canica", 120))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(UiKit.label(tr("%d CANICAS + %d MONEDAS") % [GameConfig.DAILY_GIFT, GameConfig.DAILY_GIFT_MONEDAS], 26, Color.WHITE, 8))
	var sub := UiKit.label("¡TÓMALAS!" if can else "VUELVE MAÑANA", 18, UiKit.CREAM, 5)
	v.add_child(sub)
	var pill := _price_pill("GRATIS" if can else "MAÑANA", "", UiKit.GREEN if can else UiKit.GREY)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.custom_minimum_size = Vector2(150, 58)
	h.add_child(pill)
	b.pressed.connect(func() -> void:
		if GameConfig.claim_gift() > 0:
			UiKit.toast(_overlay_parent(), tr("+%d CANICAS  +%d MONEDAS") % [GameConfig.DAILY_GIFT, GameConfig.DAILY_GIFT_MONEDAS])
		else:
			UiKit.toast(_overlay_parent(), "VUELVE MAÑANA POR OTRO REGALO"))
	return b


## Monedas por ver un anuncio: COIN_ADS_PER_DAY al día.
func _ad_coins_card() -> Control:
	var left := Ads.coin_ads_left()
	var b := _bare_button(Vector2(0, 130))
	var face := TileFace.new()
	face.col = SEC_COINS if left > 0 else UiKit.PANEL_SOLID
	face.window_top = 12.0
	face.window_bottom = 12.0
	face.glow_center = Vector2(0.13, 0.5)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 26; h.offset_right = -26; h.offset_top = 14; h.offset_bottom = -18
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(_icon("moneda", 90))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(UiKit.label(tr("+%d MONEDA") % Ads.COINS_PER_AD, 26, Color.WHITE, 8))
	v.add_child(UiKit.label((tr("TE QUEDAN %d HOY") % left) if left > 0 else "VUELVE MAÑANA", 18, UiKit.CREAM, 5))
	var pill := _price_pill(("GRATIS" if GameConfig.no_ads else "VER ANUNCIO") if left > 0 else "MAÑANA", "", UiKit.PURPLE if left > 0 else UiKit.GREY)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.custom_minimum_size = Vector2(170, 58)
	h.add_child(pill)
	b.pressed.connect(func() -> void:
		if Ads.coin_ads_left() <= 0:
			UiKit.toast(_overlay_parent(), "VUELVE MAÑANA POR MÁS")
			return
		Ads.watch_for_coins(func() -> void:
			UiKit.toast(_overlay_parent(), tr("+%d MONEDA") % Ads.COINS_PER_AD)
			_rebuild(),
			func() -> void: UiKit.toast(_overlay_parent(), "NO HAY ANUNCIO AHORITA, INTENTA EN UN RATO")))
	return b


## Compra Sin anuncios (Google Play). Si ya la tiene, solo lo dice.
func _no_ads_card() -> Control:
	var have := GameConfig.no_ads
	var b := _bare_button(Vector2(0, 130))
	var face := TileFace.new()
	face.col = UiKit.GREEN if not have else UiKit.PANEL_SOLID
	face.window_top = 12.0
	face.window_bottom = 12.0
	face.glow_center = Vector2(0.13, 0.5)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 26; h.offset_right = -26; h.offset_top = 14; h.offset_bottom = -18
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(UiKit.label("SIN ANUNCIOS", 28, Color.WHITE, 8))
	var sub := UiKit.label("YA NO VES ANUNCIOS. ¡GRACIAS!" if have else "Y LOS PREMIOS DE ANUNCIO TE SALEN GRATIS", 17, UiKit.CREAM, 5)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub)
	var pill := _price_pill("TIENES" if have else Ads.price_text(), "", UiKit.GREY if have else UiKit.GREEN)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.custom_minimum_size = Vector2(150, 58)
	h.add_child(pill)
	b.pressed.connect(func() -> void:
		if not GameConfig.no_ads:
			Ads.buy_no_ads())
	return b


## Paquete (skins + festejo) en carta ancha: lo que trae a la izquierda y el precio en pesos.
func _bundle_card(pid: String) -> Control:
	var info: Dictionary = GameConfig.PRODUCTS[pid]
	var b := _bare_button(Vector2(0, 230))
	var face := TileFace.new()
	face.col = SEC_OFFER
	face.window_top = 12.0
	face.window_bottom = 12.0
	face.glow_center = Vector2(0.3, 0.5)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 20; h.offset_right = -20; h.offset_top = 14; h.offset_bottom = -18
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(_bundle_art(info, 96))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(UiKit.label(String(info["name"]), 26, Color.WHITE, 8))
	var sub := UiKit.label(_bundle_text(info), 16, UiKit.CREAM, 5)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub)
	var pill := _price_pill(Ads.product_price(pid), "", UiKit.GREEN)
	pill.custom_minimum_size = Vector2(140, 54)
	v.add_child(pill)
	b.pressed.connect(func() -> void: _confirm_product(pid))
	return b


func _bundle_art(info: Dictionary, px: float) -> Control:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", -10)
	for st in info.get("styles", []):
		row.add_child(Thumb3D.marble(String(st), UiKit.CORAL, px))
	if "tentaculos" in info.get("festejos", []):
		row.add_child(Thumb3D.model("res://assets/models/tentaculo.glb", px))
	for i in mini(int(info.get("bags", 0)), 3):
		row.add_child(Thumb3D.bag(String(info.get("bag_kind", "mediana")), px * 0.9))
	return row


func _bundle_text(info: Dictionary) -> String:
	var parts: Array[String] = []
	for st in info.get("styles", []):
		parts.append(_style_name(String(st)))
	for fe in info.get("festejos", []):
		parts.append(tr("FESTEJO %s") % tr(String(GameConfig.FESTEJOS.get(fe, fe))))
	if int(info.get("bags", 0)) > 0:
		parts.append(tr("%d BOLSAS MEDIANAS") % int(info["bags"]))
	return " + ".join(parts)


## Oferta de bolsas al mayoreo (dinero real): carta normal con el precio en pesos.
func _offer_tile(pid: String) -> Control:
	var info: Dictionary = GameConfig.PRODUCTS[pid]
	var art := GameConfig.product_pile(pid, 210)
	var t := _tile(tr("%d BOLSAS") % int(info["bags"]), art, "x%d" % int(info["bags"]), 0, "", false, SEC_OFFER,
		func() -> void: _confirm_product(pid))
	(t.get_node("Price/H/L") as Label).text = Ads.product_price(pid)
	return t


## Bolsas compradas que faltan por abrir: se abren aquí, una por toque.
func _stash_card() -> Control:
	var n := GameConfig.bag_stash.size()
	var b := _bare_button(Vector2(0, 120))
	var face := TileFace.new()
	face.col = SEC_BAGS
	face.window_top = 12.0
	face.window_bottom = 12.0
	face.glow_center = Vector2(0.13, 0.5)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 26; h.offset_right = -26; h.offset_top = 12; h.offset_bottom = -16
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	h.add_child(Thumb3D.bag(String(GameConfig.bag_stash[0]), 90))
	var l := UiKit.label(tr("TIENES %d BOLSAS POR ABRIR") % n, 22, Color.WHITE, 7)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(l)
	var pill := _price_pill(tr("ABRIR"), "", UiKit.GREEN)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.custom_minimum_size = Vector2(130, 56)
	h.add_child(pill)
	b.pressed.connect(func() -> void:
		BagOpener.open_chain(_overlay_parent())
		_rebuild_keep_scroll())
	return b


func _confirm_product(pid: String) -> void:
	var info: Dictionary = GameConfig.PRODUCTS[pid]
	var art := _bundle_art(info, 120) if not bool(info.get("consumable", false)) else GameConfig.product_pile(pid, 420)
	var lines := [_bundle_text(info)]
	if bool(info.get("consumable", false)):
		lines.append(tr("SE ABREN UNA TRAS OTRA"))
	else:
		lines.append(tr("EL FESTEJO SOLO SALE EN ESTE PAQUETE"))
	_open_buy(String(info["name"]), art, lines, null, 0, "dinero", SEC_OFFER, func() -> void:
		if not Ads.can_buy_products():
			UiKit.toast(_overlay_parent(), "PAGOS: PRÓXIMAMENTE")
			return
		Ads.buy_product(pid), GameConfig.owns_product(pid), Ads.product_price(pid))


func _bare_button(min_size: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # deja deslizar la lista aunque el dedo empiece aquí
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.button_down.connect(func() -> void: UiKit.press_pop(b))
	return b


## Pastilla de precio (no es botón: toda la carta se toca).
func _price_pill(text: String, currency: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "Price"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiKit.box(col, 12, 0, 3, UiKit.NAVY)
	sb.border_width_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.name = "H"
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var icn := "moneda" if currency == "monedas" else ("canica" if currency == "canicas" else "")
	if icn != "":
		h.add_child(_icon(icn, 30))
	var l := UiKit.label(text, 22, Color.WHITE, 6)
	l.name = "L"
	h.add_child(l)
	return p


## Carta de producto: nombre arriba, arte en su ventana, etiqueta y precio abajo.
## Al tocarla sale la ventanita para confirmar (no se compra de un toque).
func _tile(title: String, art: Control, badge: String, price: int, currency: String, owned: bool, col: Color, on_tap: Callable) -> Button:
	var b := _bare_button(Vector2(0, TILE_H))
	var face := TileFace.new()
	face.col = col
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)
	var t := UiKit.label(title, 20, Color.WHITE, 7)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.clip_text = true
	t.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	t.offset_left = 8; t.offset_right = -8; t.offset_top = 6; t.offset_bottom = 36
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(t)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_top = TileFace.TOP; holder.offset_bottom = -TileFace.BOTTOM
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(holder)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(art)
	if badge != "":
		var bd := UiKit.tag(badge, UiKit.CORAL if badge == "NUEVA" else UiKit.NAVY, 15)
		bd.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		bd.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		bd.grow_vertical = Control.GROW_DIRECTION_BEGIN
		bd.offset_right = -14; bd.offset_bottom = -(TileFace.BOTTOM + 4)
		b.add_child(bd)
	var afford := currency == "" or GameConfig.get_currency(currency) >= price
	var pill := _price_pill("TIENES" if owned else ("GRATIS" if price == 0 else str(price)), "" if owned or price == 0 else currency,
		UiKit.GREY if owned else (UiKit.GREEN if afford else UiKit.GREY))
	pill.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	pill.offset_left = 12; pill.offset_right = -12; pill.offset_top = -(TileFace.BOTTOM - 4); pill.offset_bottom = -12
	b.add_child(pill)
	b.pressed.connect(on_tap)
	return b


## Fondo de la carta de producto: marco del color de la sección y ventana oscura con rayitos.
const GLOW_SHADER := preload("res://assets/shaders/soft_glow.gdshader")


class TileFace extends Control:
	const TOP := 40.0
	const BOTTOM := 66.0
	var col := Color.WHITE
	var window_top := TOP
	var window_bottom := BOTTOM
	var glow_center := Vector2(0.5, 0.5)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## Brillo suave (sombreador) dentro de la ventana, detrás del objeto.
	func _ready() -> void:
		var g := ColorRect.new()
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		g.offset_left = 9; g.offset_right = -9; g.offset_top = window_top; g.offset_bottom = -window_bottom
		var m := ShaderMaterial.new()
		m.shader = GLOW_SHADER
		m.set_shader_parameter("col", col.lightened(0.25))
		m.set_shader_parameter("center", glow_center)
		g.material = m
		g.resized.connect(func() -> void: m.set_shader_parameter("px_size", g.size))
		add_child(g)

	func _draw() -> void:
		var r := Rect2(Vector2(1, 1), size - Vector2(2, 5))
		draw_style_box(UiKit.box(Color(0, 0, 0, 0.35), 16, 0), Rect2(r.position + Vector2(0, 4), r.size))
		draw_style_box(UiKit.box(col, 16, 0, 3, UiKit.NAVY), r)
		draw_style_box(UiKit.box(Color(1, 1, 1, 0.25), 10, 0), Rect2(r.position + Vector2(6, 4), Vector2(r.size.x - 12, 7)))
		var win := Rect2(Vector2(9, window_top), Vector2(size.x - 18, size.y - window_top - window_bottom))
		draw_style_box(UiKit.box(WINDOW, 12, 0, 2, UiKit.NAVY), win)


# ---------------------------------------------------------------- confirmar compra
## Ventanita de compra: arte grande, qué trae y COMPRAR (o cuánto te falta).
func _open_buy(title: String, art: Control, lines: Array, extra: Control, price: int, currency: String, col: Color, on_buy: Callable, owned := false, money_text := "") -> void:
	var root := Control.new()
	root.add_to_group("menu_modal")
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 18.0))
	p.custom_minimum_size = Vector2(560, 0)
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var n := UiKit.label(title, 36, col.lightened(0.35), 10)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var ac := CenterContainer.new()
	ac.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ac)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ac.add_child(art)
	for ln in lines:
		var l := UiKit.label(String(ln), 22, UiKit.CREAM, 6)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 500
		v.add_child(l)
	if extra:
		v.add_child(extra)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var close := func() -> void:
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tw := root.create_tween()
		tw.tween_property(root, "modulate:a", 0.0, 0.1)
		tw.tween_callback(root.queue_free)
	var cl := UiKit.button("CERRAR", UiKit.PANEL_SOLID, 24, 76)
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cl.pressed.connect(close)
	row.add_child(cl)
	var afford := currency == "dinero" or GameConfig.get_currency(currency) >= price
	var icn := "moneda" if currency == "monedas" else "canica"
	var buy: Button
	if owned:
		buy = UiKit.button("YA LA TIENES", UiKit.GREY, 22, 76, "check")
		buy.disabled = true
	elif currency == "dinero":
		buy = UiKit.button(tr("COMPRAR  %s") % money_text, UiKit.GREEN, 24, 76)
	elif afford:
		buy = UiKit.button(tr("COMPRAR  %d") % price, UiKit.GREEN, 24, 76, icn)
	else:
		buy = UiKit.button(tr("FALTAN %d") % (price - GameConfig.get_currency(currency)), UiKit.GREY, 22, 76, icn)
	buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy.pressed.connect(func() -> void:
		if not afford:
			UiKit.toast(_overlay_parent(), "JUEGA PARTIDAS PARA GANAR MÁS")
			return
		root.queue_free()
		on_buy.call())
	row.add_child(buy)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
			close.call())
	_overlay_parent().add_child(root)
	await get_tree().process_frame
	p.reset_size()
	p.position = root.size * 0.5 - p.size * 0.5
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(0.7, 0.7)
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _confirm_bag(kind: String) -> void:
	var info: Dictionary = GameConfig.BAG_KINDS[kind]
	var c: Array = info["canicas"]
	var m: Array = info["monedas"]
	var lines := [tr("TRAE %d TAZOS") % int(info["tazos"]),
		tr("%d A %d CANICAS  ·  %d A %d MONEDAS") % [int(c[0]), int(c[1]), int(m[0]), int(m[1])]]
	_open_buy(String(info["name"]), Thumb3D.bag(kind, 220), lines, _odds_row(info["weights"]),
		int(info["price"]), String(info["currency"]), SEC_BAGS, func() -> void: _buy_bag(kind))


## Probabilidad de cada rareza por Tazo: chips del color de la rareza.
func _odds_row(weights: Array) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var t := UiKit.label("PROBABILIDAD POR TAZO", 16, UiKit.CREAM, 5)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	var total := 0
	for w in weights:
		total += int(w)
	for i in RARITY_ORDER.size():
		var r := String(RARITY_ORDER[i])
		var pct := roundi(100.0 * float(weights[i]) / float(maxi(1, total)))
		h.add_child(UiKit.tag("%s %d%%" % [tr(String(DeckScreen.RARITY_LABEL.get(r, r))), pct], UiKit.RARITY_COLORS[r], 16))
	return v


func _confirm_style(id: String) -> void:
	var offer: Dictionary = GameConfig.SHOP_STYLES[id]
	_open_buy(_style_name(id), Thumb3D.marble_live(id, UiKit.CORAL, 200), [_style_desc(id), "SE PONE EN MAZO › CANICA"], null,
		int(offer["price"]), String(offer["currency"]), SEC_SKINS, func() -> void: _buy_style(id), GameConfig.owns_style(id))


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
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.custom_minimum_size = Vector2(px, px) if ic.texture else Vector2(0, 8)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


func _buy_bag(kind: String) -> void:
	var info: Dictionary = GameConfig.BAG_KINDS[kind]
	var cur := String(info["currency"])
	var price := int(info["price"])
	if not GameConfig.spend(cur, price):
		UiKit.toast(_overlay_parent(), _missing_text(price - GameConfig.get_currency(cur), cur))
		return
	var result := GameConfig.open_bag(kind)
	BagOpener.open(_overlay_parent(), result)


func _buy_envase(eid: String) -> void:
	var info: Dictionary = GameConfig.ENVASES[eid]
	if GameConfig.buy_envase(eid):
		UiKit.toast(_overlay_parent(), tr("¡%s! YA ES TU ENVASE") % tr(String(info["name"])))
		_rebuild()
	else:
		var cur := String(info["currency"])
		UiKit.toast(_overlay_parent(), _missing_text(int(info["price"]) - GameConfig.get_currency(cur), cur))


## Retrato del envase (assets/ui/envases/<id>.png); si no hay, la botellita dibujada.
func _envase_art(id: String, px: float) -> Control:
	var path := "res://assets/ui/envases/%s.png" % id
	if ResourceLoader.exists(path):
		var ic := TextureRect.new()
		ic.texture = load(path)
		ic.custom_minimum_size = Vector2(px, px)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return ic
	var e := EnvaseIcon.new()
	e.tint = GameConfig.envase_tint(id)
	e.custom_minimum_size = Vector2(px * 0.6, px)
	return e


func _confirm_envase(id: String) -> void:
	var info: Dictionary = GameConfig.ENVASES[id]
	if GameConfig.owned_envases.has(id):
		if GameConfig.envase != id:
			GameConfig.set_envase(id)
			UiKit.toast(_overlay_parent(), tr("¡%s! YA ES TU ENVASE") % tr(String(info["name"])))
			_rebuild()
		return
	_open_buy(String(info["name"]), _envase_art(id, 240), ["AHÍ SE JUNTAN TUS CANICAS EN LA PARTIDA", "TU RIVAL TAMBIÉN LO VE"], null,
		int(info["price"]), String(info["currency"]), SEC_ENV, func() -> void: _buy_envase(id), false)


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


## Video del festejo en ciclo (grabado de una partida).
func _clip_art(fid: String, px: float) -> Control:
	var vp := VideoStreamPlayer.new()
	var path := "res://assets/festejo_clips/%s.ogv" % fid
	if ResourceLoader.exists(path):
		vp.stream = load(path)
	vp.custom_minimum_size = Vector2(px * 1.5, px)
	vp.expand = true
	vp.loop = true
	vp.autoplay = true
	vp.volume_db = -80.0
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clips.append(vp)
	return vp


## Los videos solo se decodifican mientras se ven (tienda abierta y en pantalla).
var _clips: Array = []
var _clip_check := 0.0


func _process(delta: float) -> void:
	_clip_check -= delta
	if _clip_check > 0.0:
		return
	_clip_check = 0.25
	var vr := get_viewport_rect()
	for c in _clips.duplicate():
		if not is_instance_valid(c):
			_clips.erase(c)
			continue
		var v := c as VideoStreamPlayer
		v.paused = not (v.is_visible_in_tree() and vr.intersects(v.get_global_rect()))


func _confirm_festejo(id: String) -> void:
	var offer: Dictionary = GameConfig.SHOP_FESTEJOS[id]
	var free := int(offer["price"]) == 0
	if free and not GameConfig.owns_festejo(id):
		_buy_festejo(id)
		return
	_open_buy(String(GameConfig.FESTEJOS[id]), _clip_art(id, 220), ["SALE CUANDO METES UNA CANICA", "SE ESCOGE EN TU PERFIL"], null,
		int(offer["price"]), String(offer["currency"]), SEC_FEST, func() -> void: _buy_festejo(id), GameConfig.owns_festejo(id))


func _buy_festejo(id: String) -> void:
	var offer: Dictionary = GameConfig.SHOP_FESTEJOS[id]
	var cur := String(offer["currency"])
	if GameConfig.buy_festejo(id):
		UiKit.toast(_overlay_parent(), "¡FESTEJO NUEVO! YA LO TRAES PUESTO")
	else:
		UiKit.toast(_overlay_parent(), _missing_text(int(offer["price"]) - GameConfig.get_currency(cur), cur))


func _rebuild_keep_scroll() -> void:
	var scr := _list.get_parent() as ScrollContainer
	var keep := scr.scroll_vertical if scr else 0
	_rebuild()
	if scr:
		await get_tree().process_frame
		await get_tree().process_frame
		scr.scroll_vertical = keep


func _confirm_fx(id: String) -> void:
	var offer: Dictionary = GameConfig.SHOP_FX[id]
	_open_buy(String(GameConfig.SHOT_FX[id]["name"]), Thumb3D.fx(id, 200), [String(GameConfig.SHOT_FX[id]["desc"]), "SE PONE EN MAZO › CANICA"], null,
		int(offer["price"]), String(offer["currency"]), SEC_FX, func() -> void: _buy_fx(id), GameConfig.owned_shot_fx.has(id))


func _buy_fx(id: String) -> void:
	var offer: Dictionary = GameConfig.SHOP_FX[id]
	var cur := String(offer["currency"])
	if GameConfig.buy_shot_fx(id):
		GameConfig.set_shot_fx(id)
		UiKit.toast(_overlay_parent(), "¡EFECTO NUEVO! YA LO TRAES PUESTO")
	else:
		UiKit.toast(_overlay_parent(), _missing_text(int(offer["price"]) - GameConfig.get_currency(cur), cur))


func _buy_style(sid: String) -> void:
	var offer: Dictionary = GameConfig.SHOP_STYLES[sid]
	var cur := String(offer["currency"])
	if GameConfig.buy_style(sid):
		UiKit.toast(_overlay_parent(), "¡CANICA NUEVA! PÓNTELA EN MAZO")
	else:
		UiKit.toast(_overlay_parent(), _missing_text(int(offer["price"]) - GameConfig.get_currency(cur), cur))


## "FALTAN 5 CANICAS" / "FALTAN 5 MONEDAS": una plantilla por moneda (así se traduce entera).
func _missing_text(n: int, cur: String) -> String:
	if cur == "canicas":
		return tr("FALTAN %d CANICAS") % n
	if cur == "monedas":
		return tr("FALTAN %d MONEDAS") % n
	return "FALTAN %d %s" % [n, cur.to_upper()]


## La capa de UI completa del menú (para que la pantalla de abrir bolsa tape todo).
func _overlay_parent() -> Control:
	var n: Node = self
	while n.get_parent() is Control:
		n = n.get_parent()
	return n as Control


func _on_product_granted(pid: String) -> void:
	var info: Dictionary = GameConfig.PRODUCTS.get(pid, {})
	_rebuild_keep_scroll()
	if int(info.get("bags", 0)) > 0:
		# las bolsas salen una tras otra enfrente para abrirlas
		BagOpener.open_chain(_overlay_parent())
	else:
		UiKit.toast(_overlay_parent(), tr("¡GRACIAS! YA TIENES %s") % tr(String(info.get("name", ""))))


func _exit_tree() -> void:
	UiKit.disconnect_from_config(self)


func _on_money_changed(_v: int) -> void:
	_rebuild()
