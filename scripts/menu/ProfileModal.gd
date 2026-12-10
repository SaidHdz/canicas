extends Control
class_name ProfileModal
## Perfil: tu nombre, tus puntos y tus 4 frases rancias para usar en partida.
## Toca uno de tus 4 huecos y luego una frase para ponerla ahí. Las bloqueadas se compran con canicas.

var _sel := 0
var _slots: Array[Button] = []
var _grid: GridContainer
var _pics := {}
var _name_edit: LineEdit
var _name_note: Label


static func open(parent: Control) -> ProfileModal:
	var m := ProfileModal.new()
	parent.add_child(m)
	return m


func _ready() -> void:
	add_to_group("menu_modal")   # el botón de regresar del teléfono lo cierra
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.9)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 12.0))
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 24; p.offset_right = -24; p.offset_top = 110; p.offset_bottom = -110
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := UiKit.label("PERFIL", 44, UiKit.YELLOW, 10)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := UiKit.button("X", UiKit.CORAL, 30, 64)
	close.pressed.connect(queue_free)
	head.add_child(close)
	# Nombre de usuario (se ve en el menú y en la partida)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	v.add_child(name_row)
	_name_edit = LineEdit.new()
	_name_edit.text = GameConfig.user_name
	_name_edit.placeholder_text = "ESCRIBE TU NOMBRE"
	_name_edit.max_length = 12
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.custom_minimum_size.y = 60
	_name_edit.add_theme_font_override("font", UiKit.FONT)
	_name_edit.add_theme_font_size_override("font_size", 28)
	_name_edit.add_theme_color_override("font_color", UiBox.INK)
	_name_edit.add_theme_color_override("font_placeholder_color", Color(UiBox.INK, 0.4))
	var eb := UiKit.box(UiKit.CREAM, 14, 10)
	_name_edit.add_theme_stylebox_override("normal", eb)
	_name_edit.add_theme_stylebox_override("focus", eb)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _save_name())
	_name_edit.focus_exited.connect(_save_name)
	name_row.add_child(_name_edit)
	var ok := UiKit.button("LISTO", UiKit.GREEN, 22, 60)
	ok.pressed.connect(func() -> void:
		_save_name()
		_name_edit.release_focus()
		UiKit.toast(self, "¡NOMBRE GUARDADO!"))
	name_row.add_child(ok)
	# nombre único en el servidor: así te encuentran (y te pueden mandar regalos)
	_name_note = UiKit.label("", 18, UiKit.CREAM, 5)
	_name_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_name_note)
	_show_name_status(Api.name_status)
	Api.name_status_changed.connect(_show_name_status)
	Api.sync_name()
	v.add_child(UiKit.label("%d PTS  ·  %d GANADAS  ·  %d JUGADAS" % [GameConfig.arena_points, int(GameConfig.stats.get("wins", 0)), int(GameConfig.stats.get("games", 0))], 20, Color.WHITE, 6))

	v.add_child(UiKit.label("TU FOTO", 28, UiKit.YELLOW, 8))
	var pics := GridContainer.new()
	pics.columns = 5
	pics.add_theme_constant_override("h_separation", 10)
	pics.add_theme_constant_override("v_separation", 10)
	v.add_child(pics)
	for aid in GameConfig.AVATARS:
		var id := String(aid)
		var pic := FloatingHud.AvatarPic.new()
		pic.tex = GameConfig.avatar_tex(id)
		pic.round_pic = true
		pic.custom_minimum_size = Vector2(96, 96)
		pic.pivot_offset = Vector2(48, 48)
		pic.mouse_filter = Control.MOUSE_FILTER_STOP
		pic.gui_input.connect(func(ev: InputEvent) -> void:
			if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
				UiKit.press_pop(pic)
				if GameConfig.avatar_unlocked(id):
					GameConfig.set_avatar(id)
					_refresh_pics()
				else:
					var req: Array = GameConfig.AVATAR_UNLOCKS[id]
					UiKit.toast(self, "%s (%d/%d)" % [String(req[2]).to_upper(), GameConfig.avatar_progress(id), int(req[1])]))
		pics.add_child(pic)
		_pics[id] = pic
	_refresh_pics()

	v.add_child(UiKit.label("TUS FRASES", 28, UiKit.YELLOW, 8))
	var hint := UiKit.label("Toca un hueco y luego la frase que quieres ahí", 18, UiKit.CREAM, 5)
	v.add_child(hint)
	var row := GridContainer.new()
	row.columns = 2
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	v.add_child(row)
	for i in 4:
		var b := UiKit.button("", UiKit.CREAM, 22, 70)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		var idx := i
		b.pressed.connect(func() -> void:
			_sel = idx
			UiKit.press_pop(b)
			_refresh())
		row.add_child(b)
		_slots.append(b)

	# Festejo al meter canica
	v.add_child(UiKit.label("TU FESTEJO", 28, UiKit.YELLOW, 8))
	var frow := GridContainer.new()
	frow.columns = 4
	frow.add_theme_constant_override("h_separation", 6)
	v.add_child(frow)
	for fid in GameConfig.FESTEJOS.keys():
		var fb := UiKit.button(String(GameConfig.FESTEJOS[fid]), UiKit.CREAM, 17, 60)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.clip_text = true
		fb.set_meta("fid", String(fid))
		fb.pressed.connect(func() -> void:
			GameConfig.set_festejo(String(fid))
			UiKit.press_pop(fb)
			_refresh_festejos(frow))
		frow.add_child(fb)
	_refresh_festejos(frow)

	v.add_child(UiKit.label("TODAS LAS FRASES", 28, UiKit.YELLOW, 8))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	DragScroll.attach(sc)
	v.add_child(sc)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 12)
	sc.add_child(_grid)
	GameConfig.emotes_changed.connect(_refresh)
	_refresh()


## La foto elegida se ve grande y derecha; las demás, chiquitas y apagadas.
func _refresh_pics() -> void:
	for id in _pics:
		var pic: Control = _pics[id]
		var on := String(id) == GameConfig.avatar_id
		pic.modulate = Color.WHITE
		pic.set("selected", on)
		pic.set("locked", not GameConfig.avatar_unlocked(String(id)))
		pic.queue_redraw()
		pic.scale = Vector2.ONE * (1.0 if on else 0.9)


func _save_name() -> void:
	if _name_edit and _name_edit.text.strip_edges().to_upper() != GameConfig.user_name:
		GameConfig.set_user_name(_name_edit.text)
		_show_name_status("revisando")
	Api.sync_name()


func _show_name_status(st: String) -> void:
	if not is_instance_valid(_name_note):
		return
	var txt := ""
	var col := UiKit.CREAM
	if GameConfig.user_name.strip_edges() == "":
		txt = "PONTE UN NOMBRE: ASÍ TE ENCUENTRAN TUS AMIGOS"
	else:
		match st:
			"ok":
				txt = "NOMBRE REGISTRADO: NADIE MÁS PUEDE USARLO"
				col = UiKit.GREEN.lightened(0.4)
			"ocupado":
				txt = "ESE NOMBRE YA LO TIENE OTRO JUGADOR: ELIGE OTRO"
				col = UiKit.CORAL.lightened(0.25)
			"invalido":
				txt = "EL NOMBRE NECESITA AL MENOS 2 LETRAS"
				col = UiKit.CORAL.lightened(0.25)
			"sin_conexion":
				txt = "SIN INTERNET: TU NOMBRE SE REGISTRA AL CONECTARTE"
			_:
				txt = "REVISANDO TU NOMBRE..."
	_name_note.text = txt
	_name_note.add_theme_color_override("font_color", col)


func _refresh_festejos(row: Container) -> void:
	for b in row.get_children():
		var on: bool = String(b.get_meta("fid")) == GameConfig.festejo
		UiKit.style_button(b, UiKit.YELLOW if on else UiKit.CREAM)
		b.add_theme_color_override("font_color", UiBox.INK)
		b.add_theme_constant_override("outline_size", 0)


func _refresh() -> void:
	for i in 4:
		var id := String(GameConfig.equipped_emotes[i])
		_slots[i].text = GameConfig.emote_text(id)
		UiKit.style_button(_slots[i], UiKit.YELLOW if i == _sel else UiKit.CREAM.darkened(0.1))
		_slots[i].add_theme_color_override("font_color", UiBox.INK)
		_slots[i].add_theme_constant_override("outline_size", 0)
	for c in _grid.get_children():
		c.queue_free()
	for id in GameConfig.EMOTES:
		var eid := String(id)
		var owned := GameConfig.owns_emote(eid)
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		var bub := EmoteBubble.make(GameConfig.emote_text(eid), 20)
		bub.tail = false
		bub.fill = Color(0.98, 0.95, 0.88) if owned else Color(0.55, 0.5, 0.56)
		bub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(bub)
		var btn: Button
		if owned:
			var on := GameConfig.equipped_emotes.has(eid)
			btn = UiKit.button("PUESTA" if on else "PONER", UiKit.GREY if on else UiKit.GREEN, 18, 52)
			btn.disabled = on
			btn.pressed.connect(func() -> void: GameConfig.equip_emote(_sel, eid))
		else:
			var price := int(GameConfig.EMOTES[eid].get("price", 50))
			btn = UiKit.button("%d CANICAS" % price, UiKit.BLUE if GameConfig.marbles_bank >= price else UiKit.GREY, 18, 52)
			btn.pressed.connect(func() -> void:
				if GameConfig.buy_emote(eid):
					UiKit.toast(self, "¡FRASE NUEVA!")
				else:
					UiKit.toast(self, "TE FALTAN CANICAS"))
		cell.add_child(btn)
		_grid.add_child(cell)


func _exit_tree() -> void:
	UiKit.disconnect_from_config(self)
