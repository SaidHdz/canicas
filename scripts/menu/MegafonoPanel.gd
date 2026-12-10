extends Control
class_name MegafonoPanel
## Megáfono: los jugadores mandan ideas (festejo, sonido, skin o evento) y votan en el tablero de
## la semana. Una idea y un voto por semana; votar da canicas y una moneda. Las ideas llegan al
## panel web (canicas.ravynstudio.mx/panel/) y de ahí se publican al tablero. Datos: Api.gd.

signal closed

const CAT_NAME := {"festejo": "FESTEJO", "sonido": "SONIDO", "skin": "SKIN", "evento": "EVENTO"}
const CAT_COL := {
	"festejo": Color(0.98, 0.62, 0.22),
	"sonido": Color(0.30, 0.62, 0.98),
	"skin": Color(0.93, 0.40, 0.62),
	"evento": Color(0.40, 0.74, 0.36),
}
const MAX_TEXT := 120
const MAX_CREDIT := 24
const FIELD_BG := Color(0.12, 0.08, 0.15)

var _panel: PanelContainer
var _tab_btns := {}
var _pages := {}
var _status: VBoxContainer
var _status_l: Label
var _retry: Button
var _data: Dictionary = {}
var _busy := false
# formulario
var _cat := ""
var _cat_btns := {}
var _text: TextEdit
var _count_l: Label
var _credit: LineEdit
var _send: Button
var _hint: Label
var _lift := 0.0


static func open(parent: Control) -> MegafonoPanel:
	var p := MegafonoPanel.new()
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 18
	_panel.offset_right = -18
	_panel.offset_top = 70
	_panel.offset_bottom = -40
	_panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.15, 0.10, 0.21), 22, 18, 4, UiKit.NAVY))
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_panel.add_child(v)

	# encabezado: megáfono, título y cerrar
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var ico := MegaIcon.new()
	ico.custom_minimum_size = Vector2(64, 64)
	head.add_child(ico)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", -4)
	head.add_child(tv)
	tv.add_child(UiKit.label("MEGÁFONO", 40, UiKit.YELLOW, 10))
	tv.add_child(UiKit.label("Tus ideas pueden salir en el juego", 19, UiKit.CREAM, 5))
	var x := UiKit.button("X", UiKit.CORAL, 30, 60)
	x.custom_minimum_size.x = 60
	x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	x.pressed.connect(_close)
	head.add_child(x)

	# pestañas
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	v.add_child(tabs)
	for t: String in ["tablero", "idea"]:
		var b := UiKit.button("TABLERO" if t == "tablero" else "TU IDEA", UiKit.PANEL_SOLID, 24, 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_show_tab.bind(t))
		tabs.add_child(b)
		_tab_btns[t] = b

	# contenido: las dos páginas y el aviso de cargando / sin conexión, una encima de otra
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(stack)
	for t: String in ["tablero", "idea"]:
		var sc := ScrollContainer.new()
		sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		sc.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		DragScroll.attach(sc)
		stack.add_child(sc)
		var pv := VBoxContainer.new()
		pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_theme_constant_override("separation", 12)
		sc.add_child(pv)
		_pages[t] = pv
	_status = VBoxContainer.new()
	_status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status.alignment = BoxContainer.ALIGNMENT_CENTER
	_status.add_theme_constant_override("separation", 16)
	stack.add_child(_status)
	_status_l = UiKit.label("", 30, UiKit.CREAM, 8)
	_status_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_child(_status_l)
	_retry = UiKit.button("REINTENTAR", UiKit.BLUE, 26, 76)
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_retry.custom_minimum_size.x = 300
	_retry.pressed.connect(_load)
	_status.add_child(_retry)

	_show_tab("tablero")
	_load()
	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.9
	await get_tree().process_frame
	_panel.pivot_offset = _panel.size * 0.5
	var tw := _panel.create_tween().set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Con el teclado del teléfono abierto, sube la ventana para que el campo activo no quede tapado.
func _process(delta: float) -> void:
	var want := 0.0
	var kh := DisplayServer.virtual_keyboard_get_height() if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	var f := get_viewport().gui_get_focus_owner()
	if kh > 0 and f != null and is_ancestor_of(f):
		var vp := get_viewport_rect().size
		var kb := float(kh) * vp.y / maxf(1.0, float(DisplayServer.window_get_size().y))
		var bottom := f.get_global_rect().end.y + _lift
		want = maxf(0.0, bottom + 24.0 - (vp.y - kb))
	_lift = lerpf(_lift, want, clampf(delta * 14.0, 0.0, 1.0))
	_panel.position.y = 70.0 - _lift


func _show_tab(t: String) -> void:
	for k: String in _tab_btns:
		UiKit.style_button(_tab_btns[k], UiKit.YELLOW if k == t else UiKit.PANEL_SOLID)
		(_pages[k].get_parent() as Control).visible = k == t
	get_viewport().gui_release_focus()


func _set_status(text: String, retry: bool) -> void:
	_status.visible = text != ""
	_status_l.text = text
	_retry.visible = retry
	for k: String in _pages:
		(_pages[k] as Control).modulate.a = 0.0 if text != "" else 1.0


func _load() -> void:
	_set_status("CARGANDO...", false)
	Api.megafono(func(d: Dictionary) -> void:
		if not is_inside_tree():
			return
		if d.has("error"):
			_set_status("SIN CONEXIÓN\nRevisa tu internet", true)
			return
		_data = d
		_set_status("", false)
		_build_board()
		_build_idea())


# ---------------------------------------------------------------- tablero

func _build_board() -> void:
	var pv: VBoxContainer = _pages["tablero"]
	for c in pv.get_children():
		c.queue_free()
	var ideas: Array = _data.get("tablero", [])
	var voted: Variant = _data.get("mi_voto")
	var has_vote := voted != null

	# premio por votar (o aviso de que ya votó)
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", UiKit.box(Color(0.24, 0.17, 0.31), 14, 12))
	pv.add_child(info)
	var ih := HBoxContainer.new()
	ih.alignment = BoxContainer.ALIGNMENT_CENTER
	ih.add_theme_constant_override("separation", 8)
	info.add_child(ih)
	if has_vote:
		ih.add_child(UiKit.label("¡YA VOTASTE ESTA SEMANA! GRACIAS", 22, UiKit.CREAM, 6))
	elif ideas.is_empty():
		ih.add_child(UiKit.label("AÚN NO HAY TABLERO", 22, UiKit.CREAM, 6))
	else:
		ih.add_child(UiKit.label("VOTA TU FAVORITA Y GANA", 22, UiKit.CREAM, 6))
		ih.add_child(_reward_pill("canica", Api.VOTE_CANICAS))
		ih.add_child(_reward_pill("moneda", Api.VOTE_MONEDAS))

	if ideas.is_empty():
		var e := UiKit.label("Cada semana publicamos aquí las mejores ideas que nos mandan.\n¡Manda la tuya en TU IDEA!", 22, UiKit.CREAM, 5)
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.custom_minimum_size.y = 160
		e.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pv.add_child(e)
		var go := UiKit.button("MANDAR MI IDEA", UiKit.GREEN, 26, 76)
		go.pressed.connect(_show_tab.bind("idea"))
		pv.add_child(go)
		return
	for i in ideas.size():
		pv.add_child(_idea_card(ideas[i], i + 1, has_vote, voted))


func _reward_pill(icon_name: String, n: int) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	var tr := TextureRect.new()
	tr.texture = UiKit.icon(icon_name)
	tr.custom_minimum_size = Vector2(34, 34)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(tr)
	h.add_child(UiKit.label("+%d" % n, 24, Color.WHITE, 7))
	return h


func _idea_card(idea: Dictionary, rank: int, has_vote: bool, voted: Variant) -> Control:
	var id := int(idea.get("id", 0))
	var mine := has_vote and int(voted) == id
	var cat := String(idea.get("categoria", "evento"))
	var col: Color = CAT_COL.get(cat, UiKit.PURPLE)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box(Color(0.24, 0.17, 0.31), 16, 14, 4 if mine else 3,
		UiKit.YELLOW if mine else Color(0.36, 0.27, 0.45)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	card.add_child(h)
	var r := UiKit.label("#%d" % rank, 30 if rank <= 3 else 26, UiKit.YELLOW if rank <= 3 else UiKit.CREAM, 8)
	r.custom_minimum_size.x = 58
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(r)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 4)
	h.add_child(mid)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	mid.add_child(top)
	top.add_child(UiKit.tag(String(CAT_NAME.get(cat, cat.to_upper())), col, 16))
	var by := UiKit.label(tr("de %s") % String(idea.get("credito", "")), 17, UiKit.CREAM, 4)
	by.clip_text = true
	by.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	by.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(by)
	var tx := UiKit.label(String(idea.get("texto", "")), 22, Color.WHITE, 6)
	tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(tx)

	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 2)
	right.custom_minimum_size.x = 118
	h.add_child(right)
	var vn := UiKit.label(str(int(idea.get("votos", 0))), 32, Color.WHITE, 8)
	vn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(vn)
	var vl := UiKit.label("VOTOS", 15, UiKit.CREAM, 4)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(vl)
	if mine:
		var t := UiKit.tag("TU VOTO", UiKit.YELLOW.darkened(0.1), 17)
		t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		right.add_child(t)
	elif not has_vote:
		var b := UiKit.button("VOTAR", UiKit.GREEN, 22, 56)
		b.pressed.connect(_vote.bind(id, b))
		right.add_child(b)
	return card


func _vote(id: int, b: Button) -> void:
	if _busy:
		return
	_busy = true
	b.text = "..."
	Api.megafono_vote(id, func(d: Dictionary) -> void:
		_busy = false
		if not is_inside_tree():
			return
		if d.get("ok", false):
			UiKit.toast(self, tr("¡GRACIAS!  +%d CANICAS  +%d MONEDA") % [Api.VOTE_CANICAS, Api.VOTE_MONEDAS], 0.42)
		elif String(d.get("error", "")) == "ya_votaste":
			UiKit.toast(self, "YA VOTASTE ESTA SEMANA", 0.42)
		elif String(d.get("error", "")) == "sin_conexion":
			b.text = "VOTAR"
			UiKit.toast(self, "SIN CONEXIÓN, INTENTA OTRA VEZ", 0.42)
			return
		else:
			UiKit.toast(self, "ESE TABLERO YA CAMBIÓ", 0.42)
		_load())


# ---------------------------------------------------------------- tu idea

func _build_idea() -> void:
	var pv: VBoxContainer = _pages["idea"]
	for c in pv.get_children():
		c.queue_free()
	_cat_btns.clear()
	if not bool(_data.get("puede_enviar", false)):
		_build_sent(pv)
		return

	pv.add_child(_step("1", "¿DE QUÉ ES TU IDEA?"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	pv.add_child(grid)
	for c: String in Api.CATEGORIES:
		var b := UiKit.button(String(CAT_NAME[c]), UiKit.PANEL_SOLID, 24, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_pick_cat.bind(c))
		grid.add_child(b)
		_cat_btns[c] = b

	pv.add_child(_step("2", "CUÉNTANOS TU IDEA"))
	_text = TextEdit.new()
	_text.custom_minimum_size.y = 150
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.placeholder_text = tr("Ej: que salga un pollo gritando cuando metes 3 seguidas")
	_style_field(_text)
	_text.text_changed.connect(_on_text)
	pv.add_child(_text)
	_count_l = UiKit.label("0/%d" % MAX_TEXT, 18, UiKit.CREAM, 4)
	_count_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pv.add_child(_count_l)

	pv.add_child(_step("3", "TU NOMBRE O APODO (SALE EN LOS CRÉDITOS)"))
	_credit = LineEdit.new()
	_credit.max_length = MAX_CREDIT
	_credit.custom_minimum_size.y = 64
	_credit.placeholder_text = tr("Tu apodo")
	var dn := GameConfig.user_name.strip_edges()
	_credit.text = dn
	_style_field(_credit)
	_credit.text_changed.connect(func(_t: String) -> void: _validate())
	_credit.text_submitted.connect(func(_t: String) -> void: get_viewport().gui_release_focus())
	pv.add_child(_credit)

	_send = UiKit.button("ENVIAR IDEA", UiKit.GREEN, 30, 84)
	_send.pressed.connect(_on_send)
	pv.add_child(_send)
	_hint = UiKit.label("", 19, UiKit.CREAM, 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_hint)
	var note := UiKit.label("Una idea por semana. Las mejores salen en el TABLERO para que todos voten.", 17, Color(UiKit.CREAM, 0.75), 4)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(note)
	_validate()


func _step(n: String, text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var badge := UiKit.tag(n, UiKit.YELLOW.darkened(0.15), 18)
	h.add_child(badge)
	var l := UiKit.label(text, 21, Color.WHITE, 6)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


func _style_field(f: Control) -> void:
	f.add_theme_font_override("font", UiKit.FONT)
	f.add_theme_font_size_override("font_size", 24)
	f.add_theme_color_override("font_color", Color.WHITE)
	f.add_theme_color_override("font_placeholder_color", Color(UiKit.CREAM, 0.45))
	f.add_theme_color_override("caret_color", UiKit.YELLOW)
	f.add_theme_color_override("selection_color", Color(UiKit.YELLOW, 0.35))
	f.add_theme_constant_override("caret_width", 3)
	var n := UiKit.box(FIELD_BG, 14, 14, 3, Color(0.36, 0.27, 0.45))
	var fo := UiKit.box(FIELD_BG, 14, 14, 3, UiKit.YELLOW)
	f.add_theme_stylebox_override("normal", n)
	f.add_theme_stylebox_override("read_only", n)
	f.add_theme_stylebox_override("focus", fo)


func _pick_cat(c: String) -> void:
	_cat = c
	for k: String in _cat_btns:
		UiKit.style_button(_cat_btns[k], CAT_COL[k] if k == c else UiKit.PANEL_SOLID)
	_validate()


func _on_text() -> void:
	# sin saltos de línea y con tope de letras (TextEdit no tiene max_length)
	var t := _text.text.replace("\n", " ")
	if t.length() > MAX_TEXT:
		t = t.left(MAX_TEXT)
	if t != _text.text:
		var col := mini(_text.get_caret_column(), t.length())
		_text.text = t
		_text.set_caret_column(col)
	_count_l.text = "%d/%d" % [t.length(), MAX_TEXT]
	_count_l.add_theme_color_override("font_color", UiKit.CORAL if t.length() >= MAX_TEXT else UiKit.CREAM)
	_validate()


func _missing() -> String:
	if _cat == "":
		return tr("Elige de qué es tu idea")
	if _text.text.strip_edges().length() < 3:
		return tr("Escribe tu idea")
	if _credit.text.strip_edges() == "":
		return tr("Pon tu nombre o apodo")
	return ""


func _validate() -> void:
	if _send == null:
		return
	var m := _missing()
	UiKit.style_button(_send, UiKit.GREEN if m == "" else UiKit.GREY)
	_hint.text = m


func _on_send() -> void:
	var m := _missing()
	if m != "":
		UiKit.toast(self, m.to_upper(), 0.42)
		return
	if _busy:
		return
	_busy = true
	_send.text = "ENVIANDO..."
	get_viewport().gui_release_focus()
	Api.megafono_send(_cat, _text.text.strip_edges(), _credit.text.strip_edges(), func(d: Dictionary) -> void:
		_busy = false
		if not is_inside_tree():
			return
		if d.get("ok", false):
			UiKit.toast(self, "¡IDEA ENVIADA!", 0.42)
			_load()
			return
		_send.text = "ENVIAR IDEA"
		var err := String(d.get("error", ""))
		if err == "ya_enviaste":
			UiKit.toast(self, "YA MANDASTE TU IDEA ESTA SEMANA", 0.42)
			_load()
		elif err == "sin_conexion":
			UiKit.toast(self, "SIN CONEXIÓN, INTENTA OTRA VEZ", 0.42)
		else:
			UiKit.toast(self, "REVISA TU IDEA", 0.42))


func _build_sent(pv: VBoxContainer) -> void:
	var idea: Variant = _data.get("mi_idea")
	pv.add_child(_step("✓", "TU IDEA DE ESTA SEMANA"))
	if idea is Dictionary:
		var cat := String(idea.get("categoria", "evento"))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.box(Color(0.24, 0.17, 0.31), 16, 16, 3, Color(0.36, 0.27, 0.45)))
		pv.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		card.add_child(v)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		v.add_child(top)
		top.add_child(UiKit.tag(String(CAT_NAME.get(cat, cat.to_upper())), CAT_COL.get(cat, UiKit.PURPLE), 16))
		var st := String(idea.get("estado", "nueva"))
		var st_txt := "EN REVISIÓN"
		var st_col := UiKit.PURPLE
		if st == "publicada":
			st_txt = "¡ESTÁ EN EL TABLERO!"
			st_col = UiKit.GREEN
		elif st == "descartada":
			st_txt = "NO PASÓ ESTA VEZ"
			st_col = UiKit.GREY
		top.add_child(UiKit.tag(st_txt, st_col, 16))
		var tx := UiKit.label(String(idea.get("texto", "")), 24, Color.WHITE, 6)
		tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(tx)
	var secs := int(_data.get("siguiente", 0)) - int(Time.get_unix_time_from_system())
	var days := ceili(maxf(0.0, float(secs)) / 86400.0)
	var when := tr("mañana") if days <= 1 else tr("en %d días") % days
	var l := UiKit.label(tr("Puedes mandar otra idea %s (el lunes).") % when, 21, UiKit.CREAM, 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(l)
	var go := UiKit.button("VER EL TABLERO", UiKit.BLUE, 26, 76)
	go.pressed.connect(_show_tab.bind("tablero"))
	pv.add_child(go)


func _close() -> void:
	get_viewport().gui_release_focus()
	closed.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)


## Megáfono dibujado (sin imagen), estilo del juego: cuerpo rojo que se abre hacia la derecha,
## aro amarillo en la boca, tapa crema atrás, mango y dos ondas. Contorno de tinta en todo.
class MegaIcon extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s := minf(size.x, size.y) / 100.0
		var o := (size - Vector2(100, 100) * s) * 0.5
		var tf := Transform2D(0.0, Vector2(s, s), 0.0, o)
		draw_set_transform_matrix(tf)
		var ink := UiKit.NAVY
		var red := Color(0.90, 0.30, 0.30)
		var body := PackedVector2Array([Vector2(14, 40), Vector2(30, 40), Vector2(66, 18), Vector2(66, 82), Vector2(30, 60), Vector2(14, 60)])
		var handle := PackedVector2Array([Vector2(32, 58), Vector2(44, 58), Vector2(42, 80), Vector2(30, 80)])
		_outlined(handle, Color(0.33, 0.23, 0.40), ink)
		_outlined(body, red, ink)
		# brillo de arriba y sombra de abajo del cuerpo
		draw_colored_polygon(PackedVector2Array([Vector2(30, 43), Vector2(62, 24), Vector2(62, 32), Vector2(30, 48)]), red.lightened(0.3))
		draw_colored_polygon(PackedVector2Array([Vector2(30, 56), Vector2(62, 72), Vector2(62, 78), Vector2(30, 60)]), red.darkened(0.25))
		# tapa de atrás
		draw_rect(Rect2(6, 36, 12, 28), ink)
		draw_rect(Rect2(9, 39, 6, 22), UiKit.CREAM)
		# boca: aro amarillo (óvalo angosto)
		draw_set_transform_matrix(tf * Transform2D(0.0, Vector2(0.36, 1.0), 0.0, Vector2(68, 50)))
		draw_circle(Vector2.ZERO, 37.0, ink)
		draw_circle(Vector2.ZERO, 31.0, UiKit.YELLOW)
		draw_circle(Vector2(4, 0), 21.0, red.darkened(0.45))
		draw_set_transform_matrix(tf)
		# ondas
		for i in 2:
			var r := 12.0 + i * 11.0
			draw_arc(Vector2(78, 50), r, -0.7, 0.7, 12, ink, 7.5, true)
			draw_arc(Vector2(78, 50), r, -0.7, 0.7, 12, Color.WHITE, 3.5, true)

	func _outlined(poly: PackedVector2Array, fill: Color, ink: Color) -> void:
		var closed := poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, ink, 8.0, true)
		draw_colored_polygon(poly, fill)
