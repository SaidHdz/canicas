extends Control
class_name NewsPanel
## Aviso de novedades: la primera vez que aparece algo nuevo (una canica especial, un truco del
## piso, una foto desbloqueada...) sale este panel explicándolo. Pausa el juego hasta que lo cierras.
## Uso: await NewsPanel.show_new(parent, ["bomba", "zona_hielo"])  (solo enseña lo no visto)

signal closed

## id -> [título, descripción, color]
const CATALOG := {
	"zona_hielo": ["HIELO", "Las canicas patinan: casi no frenan encima.", Color(0.62, 0.86, 1.0)],
	"zona_aceite": ["ACEITE", "Resbaloso: la canica sigue de largo y no se para.", Color(0.55, 0.38, 0.62)],
	"zona_banda": ["BANDA", "Empuja las canicas hacia donde apuntan las flechas.", Color(0.94, 0.86, 0.74)],
	"blink": ["HOYO QUE SE TAPA", "Se cierra unos turnos y luego se abre. Fíjate en el letrero.", Color(0.85, 0.55, 0.3)],
	"portales": ["PORTALES", "Entras por uno y sales por el otro del mismo color.", Color(0.65, 0.45, 1.0)],
	"dona": ["LA DONA", "Isla gigante en medio: hay que rodearla con rebotes.", Color(1.0, 0.55, 0.75)],
	"reloj": ["EL RELOJ", "La manecilla barre la mesa mientras ruedan las canicas y brinca una hora cada turno.", Color(0.95, 0.3, 0.3)],
	"estufa": ["LA ESTUFA", "Cada turno se prenden hornillas: si una canica pasa encima, sale disparada.", Color(1.0, 0.5, 0.1)],
	"ruleta": ["LA RULETA", "Al tirar, arrastra en círculo lo que pasa encima. Si una canica se queda parada en ella, gira: verde = directo a tu botella, roja = +20 de adrenalina, negra = la escupe.", Color(0.85, 0.15, 0.2)],
	"sarten": ["LA SARTÉN", "Solo 2 hoyos y cada 2 turnos brincan a otro lado (los aros amarillos avisan dónde caen). Los huevos frenan tu canica.", Color(1.0, 0.82, 0.3)],
	"navidad": ["NAVIDAD", "Un pino en medio y regalos que estorban: todo rebota. Ojo con dónde dejas tu tiradora.", Color(0.30, 0.62, 0.30)],
	"porteria": ["LA PORTERÍA", "No hay hoyos en las esquinas: mete gol en las porterías de las cabeceras.", Color(0.95, 0.95, 0.92)],
	"paredes": ["PAREDES", "Bloques en medio de la mesa: rebotan como banda.", Color(0.8, 0.7, 0.55)],
	"pinball": ["TRIANGULITOS", "Rebotan las canicas mucho más fuerte, como pinball.", Color(0.94, 0.86, 0.74)],
	"bomba": ["BOMBA", "Pégale 3 veces y explota empujando todo. Si la metes al hoyo: +50 de adrenalina.", Color(0.25, 0.22, 0.3)],
	"chicle": ["CHICLE", "Pegajosa: la canica que la toca se queda pegada en seco.", Color(1.0, 0.56, 0.78)],
	"pinata": ["PIÑATA", "Grandota: cada golpe fuerte te da 1 moneda; a los 3 suelta canicas para los dos.", Color(1.0, 0.8, 0.3)],
	"iman": ["IMÁN", "Jala hacia ella las canicas que pasan cerca.", Color(0.92, 0.3, 0.3)],
	"dorada": ["LA DORADA", "Métela cuando ya no te queden canicas para ganar. Si la metes antes, ¡pierdes!", Color(1.0, 0.82, 0.25)],
}


## Enseña lo que no se ha visto de `ids` (y lo marca como visto). Regresa cuando se cierra.
static func show_new(parent: Node, ids: Array) -> void:
	var items: Array = []
	for id in ids:
		var k := String(id)
		if CATALOG.has(k) and GameConfig.mark_seen(k):
			items.append(CATALOG[k])
	if items.is_empty() or parent == null or not parent.is_inside_tree():
		return
	var p := NewsPanel.new()
	p._items = items
	parent.add_child(p)
	await p.closed


## Enseña tarjetas ya armadas: [[título, descripción, color, textura opcional], ...]
static func show_items(parent: Node, title: String, items: Array) -> void:
	if items.is_empty() or parent == null or not parent.is_inside_tree():
		return
	var p := NewsPanel.new()
	p._items = items
	p._title = title
	parent.add_child(p)
	await p.closed


var _items: Array = []
var _title := "¡NOVEDAD!"
var _was_paused := false


func _ready() -> void:
	add_to_group("menu_modal")   # el botón de regresar del teléfono = ¡VA!
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_was_paused = get_tree().paused
	get_tree().paused = true
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 12.0))
	p.custom_minimum_size = Vector2(600, 0)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var t := UiKit.label(_title if _items.size() == 1 or _title != "¡NOVEDAD!" else "¡NOVEDADES!", 44, UiKit.YELLOW, 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	for it in _items:
		v.add_child(_card(it))
	var ok := UiKit.button("¡VA!", UiKit.GREEN, 30, 80)
	ok.pressed.connect(_close)
	v.add_child(ok)
	p.reset_size()
	p.position = get_viewport_rect().size * 0.5 - p.size * 0.5
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(0.6, 0.6)
	var tw := p.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(p, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _card(it: Array) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiKit.box(Color(0.06, 0.06, 0.2, 0.7), 14, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	row.add_child(h)
	var tex: Texture2D = it[3] if it.size() > 3 else null
	if tex:
		var pic := FloatingHud.AvatarPic.new()
		pic.tex = tex
		pic.round_pic = true
		pic.custom_minimum_size = Vector2(78, 78)
		h.add_child(pic)
	else:
		var sw := Swatch.new()
		sw.col = it[2]
		sw.custom_minimum_size = Vector2(70, 70)
		h.add_child(sw)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	tv.add_child(UiKit.label(String(it[0]), 28, Color(it[2]).lightened(0.25), 7))
	var d := UiKit.label(String(it[1]), 20, Color.WHITE, 5)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 420
	tv.add_child(d)
	return row


func _close() -> void:
	get_tree().paused = _was_paused
	closed.emit()
	queue_free()


## Ficha de color con contorno de tinta y brillito (como una canica vista de arriba).
class Swatch extends Control:
	var col := Color.WHITE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 3.0
		draw_circle(c, r + 3.0, Color(0.05, 0.04, 0.05))
		draw_circle(c, r, col)
		draw_circle(c + Vector2(-r * 0.35, -r * 0.35), r * 0.22, Color(1, 1, 1, 0.7))
