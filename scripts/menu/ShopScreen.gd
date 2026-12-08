extends Control
class_name ShopScreen
## Pestaña izquierda: tienda (placeholder). Arriba se ven las bolsas BotoanaZ en 3D.

const OFFERS := [
	{"name": "Bolsa Chile y Limón", "desc": "1 Tazo al azar", "price": 100, "icon": "bolsa", "tag": "BÁSICA", "tag_col": "BASICO"},
	{"name": "Bolsa Queso Nacho", "desc": "3 Tazos, 1 Metal o mejor", "price": 250, "icon": "bolsa", "tag": "RARA", "tag_col": "RARO"},
	{"name": "Oferta del día", "desc": "Skin de canica", "price": 400, "icon": "skin", "tag": "ÉPICA", "tag_col": "EPICO"},
]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var list := VBoxContainer.new()
	list.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	list.grow_vertical = Control.GROW_DIRECTION_BEGIN
	list.add_theme_constant_override("separation", 12)
	add_child(list)
	list.add_child(UiKit.label("OFERTAS", 30, Color.WHITE, 8))
	for o in OFFERS:
		list.add_child(_offer_row(o))


func _offer_row(o: Dictionary) -> Control:
	var p := UiKit.panel(UiKit.PANEL, 20, 12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	p.add_child(row)
	var ic := TextureRect.new()
	ic.texture = UiKit.icon(String(o["icon"]))
	ic.custom_minimum_size = Vector2(84, 84)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(ic)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(UiKit.tag(String(o["tag"]), UiKit.RARITY_COLORS[o["tag_col"]], 16))
	info.add_child(head)
	info.add_child(UiKit.label(String(o["name"]), 26, Color.WHITE, 7))
	info.add_child(UiKit.label(String(o["desc"]), 18, UiKit.CREAM, 5))
	var buy := UiKit.button(str(o["price"]), UiKit.GREEN, 28, 76, "canica")
	buy.custom_minimum_size = Vector2(150, 76)
	buy.pressed.connect(func() -> void: UiKit.toast(self, "¡PRÓXIMAMENTE!"))
	row.add_child(buy)
	return p
