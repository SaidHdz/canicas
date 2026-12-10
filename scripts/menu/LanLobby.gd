extends Control
class_name LanLobby
## Sala para jugar contra un amigo (datos y conexión en Lan.gd).
## Pantalla inicio: CREAR SALA (en línea, código de 5 letras), SIN INTERNET (sala en la Wi-Fi),
## las salas que hay cerca y ENTRAR CON CÓDIGO (sirve para los dos tipos de código).
## Pantalla sala: el código, tu tarjeta contra la del amigo y EMPEZAR (solo el host).

const ERRORS := {
	"no_conecta": "NO SE PUDO CONECTAR",
	"version": "ACTUALICEN LOS DOS EL JUEGO",
	"llena": "ESA SALA YA ESTÁ LLENA",
	"puerto": "NO SE PUDO ABRIR LA SALA",
	"no_existe": "ESA SALA NO EXISTE",
	"ocupado": "EL SERVIDOR ESTÁ LLENO, INTENTA EN UN RATO",
	"espera": "ESPERA UN MINUTO Y VUELVE A INTENTAR",
}
const CARD_BG := Color(0.24, 0.17, 0.31)
const CARD_LINE := Color(0.36, 0.27, 0.45)

var _panel: PanelContainer
var _body: VBoxContainer
var _view := ""
var _list: VBoxContainer
var _searching: Label
var _code_row: HBoxContainer
var _code_in: LineEdit
var _dots := 0.0
var _wait_l: Label


static func open(parent: Control) -> LanLobby:
	var p := LanLobby.new()
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.84)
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
	v.add_theme_constant_override("separation", 14)
	_panel.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", -4)
	head.add_child(tv)
	tv.add_child(UiKit.label("VS AMIGO", 40, UiKit.YELLOW, 10))
	tv.add_child(UiKit.label("Por internet desde donde sea, o en la misma Wi-Fi sin internet", 18, UiKit.CREAM, 5))
	(tv.get_child(1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var x := UiKit.button("X", UiKit.CORAL, 30, 60)
	x.custom_minimum_size.x = 60
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	x.pressed.connect(_close)
	head.add_child(x)

	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 14)
	v.add_child(_body)

	Lan.hosts_changed.connect(_on_hosts)
	Lan.lobby_changed.connect(_on_lobby)
	Lan.failed.connect(_on_failed)
	Lan.start_requested.connect(_on_start)
	_show_start()

	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.9
	await get_tree().process_frame
	_panel.pivot_offset = _panel.size * 0.5
	var tw := _panel.create_tween().set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _exit_tree() -> void:
	Lan.stop_discovery()


func _process(delta: float) -> void:
	_keyboard_lift(delta)
	_dots += delta
	var n := int(_dots * 2.5) % 4
	if _searching and is_instance_valid(_searching):
		_searching.text = tr("BUSCANDO SALAS") + ".".repeat(n)
	if _wait_l and is_instance_valid(_wait_l) and _wait_l.has_meta("base"):
		_wait_l.text = String(_wait_l.get_meta("base")) + ".".repeat(n)


var _lift := 0.0


## En el teléfono el teclado tapaba el campo del código: el panel se sube lo justo para que
## el campo quede arriba del teclado (y baja solo al cerrarlo).
func _keyboard_lift(delta: float) -> void:
	var want := 0.0
	var kb := DisplayServer.virtual_keyboard_get_height()
	if kb > 0 and _code_in and is_instance_valid(_code_in) and _code_in.is_visible_in_tree() and _code_in.has_focus():
		var vh := get_viewport_rect().size.y
		var wh := float(DisplayServer.window_get_size().y)
		var kb_top := vh - float(kb) * vh / maxf(wh, 1.0)
		var bottom := _code_in.get_global_rect().end.y + _lift + 28.0
		want = maxf(0.0, bottom - kb_top)
	if absf(want - _lift) < 0.5 and want == _lift:
		return
	_lift = lerpf(_lift, want, minf(1.0, delta * 14.0))
	if absf(want - _lift) < 0.5:
		_lift = want
	_panel.offset_top = 70.0 - _lift
	_panel.offset_bottom = -40.0 - _lift


func _clear() -> void:
	for c in _body.get_children():
		c.queue_free()
	_searching = null
	_wait_l = null
	_list = null


# ---------------------------------------------------------------- inicio

func _show_start() -> void:
	_view = "inicio"
	_clear()
	var create := UiKit.button("CREAR SALA", UiKit.GREEN, 34, 96)
	create.pressed.connect(_on_create_online)
	_body.add_child(create)
	_body.add_child(_note("Te sale un código de 5 letras: pásaselo a tu amigo y entra desde donde esté."))
	var lan := UiKit.button("SIN INTERNET: SALA EN LA WI-FI", UiKit.PURPLE, 20, 60)
	lan.pressed.connect(_on_create)
	_body.add_child(lan)

	var sec := UiKit.label("SALAS CERCA (MISMA WI-FI)", 22, Color.WHITE, 7)
	_body.add_child(sec)
	var box := PanelContainer.new()
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.08, 0.16), 16, 12))
	_body.add_child(box)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	DragScroll.attach(sc)
	box.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	sc.add_child(_list)

	var code_btn := UiKit.button("ENTRAR CON CÓDIGO", UiKit.BLUE, 24, 68)
	code_btn.pressed.connect(func() -> void:
		_code_row.visible = not _code_row.visible
		if _code_row.visible:
			_code_in.grab_focus())
	_body.add_child(code_btn)
	_code_row = HBoxContainer.new()
	_code_row.visible = false
	_code_row.add_theme_constant_override("separation", 10)
	_body.add_child(_code_row)
	_code_in = LineEdit.new()
	_code_in.placeholder_text = tr("CÓDIGO")
	_code_in.max_length = 9
	_code_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_in.custom_minimum_size.y = 68
	_code_in.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_field(_code_in)
	_code_in.text_submitted.connect(func(_t: String) -> void: _on_code())
	_code_row.add_child(_code_in)
	var go := UiKit.button("ENTRAR", UiKit.GREEN, 26, 68)
	go.custom_minimum_size.x = 170
	go.pressed.connect(_on_code)
	_code_row.add_child(go)

	if Lan.start_discovery():
		_render_hosts(Lan.found_hosts())
	else:
		_list.add_child(_note("No se pueden buscar salas en este teléfono. Entra con el código que le sale a tu amigo."))


func _render_hosts(hosts: Array) -> void:
	if _list == null or not is_instance_valid(_list):
		return
	for c in _list.get_children():
		c.queue_free()
	if hosts.is_empty():
		_searching = UiKit.label("BUSCANDO SALAS", 24, UiKit.CREAM, 6)
		_searching.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_searching.custom_minimum_size.y = 90
		_searching.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_list.add_child(_searching)
		return
	_searching = null
	for h: Dictionary in hosts:
		_list.add_child(_host_row(h))


func _host_row(h: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.box(CARD_BG, 14, 12, 3, CARD_LINE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	row.add_child(_avatar(String(h.get("avatar", "")), 64))
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(mid)
	mid.add_child(UiKit.label(tr("SALA DE %s") % String(h.get("name", "")), 24, Color.WHITE, 7))
	var sub := "Ocupada" if h.get("busy", false) else ("Tiene otra versión del juego" if h.get("old", false) else "Esperando rival")
	mid.add_child(UiKit.label(sub, 17, UiKit.CREAM, 4))
	var ok: bool = not h.get("busy", false) and not h.get("old", false)
	var b := UiKit.button("ENTRAR", UiKit.GREEN if ok else UiKit.GREY, 22, 60)
	b.custom_minimum_size.x = 140
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = not ok
	var ip := String(h.get("ip", ""))
	b.pressed.connect(func() -> void: _connect_to(ip, String(h.get("name", ""))))
	row.add_child(b)
	return card


func _on_hosts(hosts: Array) -> void:
	if _view == "inicio":
		_render_hosts(hosts)


func _on_create() -> void:
	Lan.stop_discovery()
	if Lan.host():
		_show_room()
	else:
		_show_start()


func _on_create_online() -> void:
	Lan.stop_discovery()
	Lan.host_online()
	_show_room()   # dice "CREANDO SALA" hasta que el servidor da el código


func _on_code() -> void:
	var code := _code_in.text.strip_edges()
	# 5 letras = sala en línea; 7 (ABCD-EFG) = sala en la misma Wi-Fi
	if code.replace("-", "").replace(" ", "").length() == Lan.ONLINE_CODE_LEN:
		get_viewport().gui_release_focus()
		Lan.stop_discovery()
		if not Lan.join_online(code):
			UiKit.toast(self, "ESE CÓDIGO NO EXISTE", 0.4)
			_show_start()
			return
		_show_connecting("")
		return
	var ip := Lan.code_to_ip(code)
	if ip == "":
		UiKit.toast(self, "ESE CÓDIGO NO EXISTE", 0.4)
		return
	_connect_to(ip, "")


func _connect_to(ip: String, host_name: String) -> void:
	get_viewport().gui_release_focus()
	Lan.stop_discovery()
	Lan.join(ip)
	_show_connecting(host_name)


func _show_connecting(host_name: String) -> void:
	_view = "conectando"
	_clear()
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(gap)
	_wait_l = UiKit.label("", 30, UiKit.CREAM, 8)
	_wait_l.set_meta("base", tr("ENTRANDO A LA SALA DE %s") % host_name if host_name != "" else tr("ENTRANDO A LA SALA"))
	_wait_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(_wait_l)
	var gap2 := Control.new()
	gap2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(gap2)
	var cancel := UiKit.button("CANCELAR", UiKit.PANEL_SOLID, 26, 76)
	cancel.pressed.connect(func() -> void:
		Lan.stop()
		_show_start())
	_body.add_child(cancel)


# ---------------------------------------------------------------- sala

func _show_room() -> void:
	_view = "sala"
	_clear()
	if Lan.is_host():
		var code_box := PanelContainer.new()
		code_box.add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.08, 0.16), 16, 12, 3, CARD_LINE))
		_body.add_child(code_box)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 0)
		code_box.add_child(cv)
		var t := UiKit.label("CÓDIGO DE TU SALA", 18, UiKit.CREAM, 5)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(t)
		var online := Lan.is_online()
		var code := Lan.room_code if online else Lan.my_code()
		var shown := code
		if code == "":
			shown = "CREANDO SALA..." if online else "SIN WI-FI"
		var cl := UiKit.label(shown, 54 if online and code != "" else 40, UiKit.YELLOW, 10)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(cl)
		var n := UiKit.label("Pásale este código a tu amigo: lo escribe en ENTRAR CON CÓDIGO, desde donde esté." if online
			else "Tu amigo verá tu sala en su lista. Si no le sale, que escriba este código.", 17, UiKit.CREAM, 4)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(n)
		if online and code != "":
			var copy := UiKit.button("COPIAR CÓDIGO", UiKit.BLUE, 20, 56)
			copy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			copy.custom_minimum_size.x = 260
			copy.pressed.connect(func() -> void:
				DisplayServer.clipboard_set(code)
				UiKit.toast(self, "CÓDIGO COPIADO", 0.4))
			cv.add_child(copy)

	var vs := HBoxContainer.new()
	vs.add_theme_constant_override("separation", 8)
	vs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(vs)
	vs.add_child(_profile_card(Lan.me, "TÚ"))
	var vl := UiKit.label("VS", 40, UiKit.CORAL, 10)
	vl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vs.add_child(vl)
	vs.add_child(_profile_card(Lan.friend, "RIVAL"))

	if Lan.is_host():
		var ready: bool = not Lan.friend.is_empty()
		var start := UiKit.button("EMPEZAR", UiKit.YELLOW if ready else UiKit.GREY, 40, 100)
		start.disabled = not ready
		start.pressed.connect(func() -> void: Lan.request_start({}))
		_body.add_child(start)
		if not ready:
			_wait_l = UiKit.label("", 22, UiKit.CREAM, 6)
			_wait_l.set_meta("base", tr("ESPERANDO A TU AMIGO"))
			_wait_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_body.add_child(_wait_l)
	else:
		_wait_l = UiKit.label("", 24, UiKit.CREAM, 6)
		_wait_l.set_meta("base", tr("ESPERANDO A QUE %s EMPIECE") % String(Lan.friend.get("name", tr("TU AMIGO"))))
		_wait_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_wait_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_wait_l.custom_minimum_size.y = 70
		_body.add_child(_wait_l)
	var leave := UiKit.button("SALIR DE LA SALA", UiKit.PANEL_SOLID, 22, 64)
	leave.pressed.connect(func() -> void:
		Lan.stop()
		_show_start())
	_body.add_child(leave)


func _profile_card(p: Dictionary, tag: String) -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UiKit.box(CARD_BG, 18, 12, 3,
		UiKit.YELLOW if tag == "TÚ" else CARD_LINE))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var tl := UiKit.label(tag, 18, UiKit.YELLOW if tag == "TÚ" else UiKit.CORAL, 5)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tl)
	if p.is_empty():
		var q := UiKit.label("?", 90, Color(UiKit.CREAM, 0.35), 8)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.custom_minimum_size.y = 260
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.add_child(q)
		var pulse := q.create_tween().set_loops()
		pulse.tween_property(q, "modulate:a", 0.4, 0.6)
		pulse.tween_property(q, "modulate:a", 1.0, 0.6)
		return card
	var av := _avatar(String(p.get("avatar", "")), 96)
	av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(av)
	var nl := UiKit.label(String(p.get("name", "")), 26, Color.WHITE, 8)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.clip_text = true
	v.add_child(nl)
	var al := UiKit.label(tr("%s · %d PTS") % [tr(String(p.get("arena", ""))), int(p.get("pts", 0))], 15, UiKit.CREAM, 4)
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(al)
	var col := Color.html(String(p.get("c1", "ff0000")))
	var th := Thumb3D.marble(String(p.get("style", "trebol")), col, 86, Color.html(String(p.get("c2", "ffa500"))))
	th.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(th)
	var deck: Array = p.get("deck", [])
	var levels: Dictionary = p.get("levels", {})
	for id: String in deck:
		var info := TazoDB.get_info(id)
		var t := UiKit.tag(tr("%s  NV.%d") % [tr(String(info.get("name", id))).to_upper(), int(levels.get(id, 1))], TazoDB.get_color(id).darkened(0.15), 14)
		t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(t)
	return card


func _on_lobby() -> void:
	if not is_inside_tree():
		return
	if Lan.in_room():
		# el invitado pasa a la sala en cuanto el host le contesta
		if Lan.is_host() or not Lan.friend.is_empty():
			_show_room()
	elif _view != "inicio":
		_show_start()


func _on_failed(reason: String) -> void:
	if not is_inside_tree():
		return
	var msg := String(ERRORS.get(reason, ""))
	if reason == "salio":
		msg = "TU AMIGO SALIÓ DE LA SALA" if Lan.is_host() else "SE CERRÓ LA SALA"
	if msg != "":
		UiKit.toast(self, msg, 0.4)


func _on_start(_setup: Dictionary) -> void:
	# los dos teléfonos abren la mesa; el host la arma cuando el invitado avisa que ya cargó
	Lan.match_on = true
	Lan.stop_discovery()
	get_tree().change_scene_to_file("res://scenes/NetBilliard.tscn")


# ---------------------------------------------------------------- piezas

func _avatar(id: String, px: float) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.box(UiKit.NAVY, 12, 3))
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if GameConfig.AVATARS.has(id):
		tr.texture = GameConfig.avatar_tex(id)
	frame.add_child(tr)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return frame


func _note(text: String) -> Label:
	var l := UiKit.label(text, 18, Color(UiKit.CREAM, 0.85), 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _style_field(f: LineEdit) -> void:
	f.add_theme_font_override("font", UiKit.FONT)
	f.add_theme_font_size_override("font_size", 32)
	f.add_theme_color_override("font_color", Color.WHITE)
	f.add_theme_color_override("font_placeholder_color", Color(UiKit.CREAM, 0.35))
	f.add_theme_color_override("caret_color", UiKit.YELLOW)
	f.add_theme_constant_override("caret_width", 3)
	f.add_theme_stylebox_override("normal", UiKit.box(Color(0.12, 0.08, 0.15), 14, 14, 3, CARD_LINE))
	f.add_theme_stylebox_override("focus", UiKit.box(Color(0.12, 0.08, 0.15), 14, 14, 3, UiKit.YELLOW))


func _close() -> void:
	Lan.stop()
	Lan.stop_discovery()
	get_viewport().gui_release_focus()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)
