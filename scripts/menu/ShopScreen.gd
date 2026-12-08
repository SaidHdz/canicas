extends Control
class_name ShopScreen
## Pestaña izquierda: tienda (placeholder). Arriba se ven las bolsas BotoanaZ en 3D.

const OFFERS := [
	{"name": "BOLSA CHILE Y LIMON", "desc": "1 Tazo al azar", "price": "100", "color": Color(0.55, 0.80, 0.30)},
	{"name": "BOLSA QUESO NACHO", "desc": "3 Tazos, 1 Metal o mejor", "price": "250", "color": Color(1.0, 0.72, 0.15)},
	{"name": "OFERTA DEL DIA", "desc": "Skin de canica", "price": "400", "color": UiKit.CORAL},
]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := UiKit.label("TIENDA", 26, UiKit.CREAM, 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(title)

	var list := VBoxContainer.new()
	list.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	list.grow_vertical = Control.GROW_DIRECTION_BEGIN
	list.add_theme_constant_override("separation", 12)
	add_child(list)
	for o in OFFERS:
		list.add_child(_offer_row(o))


func _offer_row(o: Dictionary) -> Control:
	var p := UiKit.panel(UiKit.PANEL, 14, 12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	var sw := PanelContainer.new()
	sw.custom_minimum_size = Vector2(64, 64)
	sw.add_theme_stylebox_override("panel", UiKit.box(o["color"], 10, 0))
	row.add_child(sw)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	info.add_child(UiKit.label(String(o["name"]), 12, Color.WHITE, 5))
	info.add_child(UiKit.label(String(o["desc"]), 10, UiKit.CREAM, 4))
	var buy := UiKit.button(String(o["price"]), UiKit.GREEN, 14)
	buy.custom_minimum_size = Vector2(130, 64)
	buy.pressed.connect(func() -> void:
		UiKit.press_pop(buy)
		UiKit.toast(self, "PROXIMAMENTE"))
	row.add_child(buy)
	return p
