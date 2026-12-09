extends Control
class_name ProfileModal
## Perfil: tu nombre, tus puntos y tus 4 frases rancias para usar en partida.
## Toca uno de tus 4 huecos y luego una frase para ponerla ahí. Las bloqueadas se compran con canicas.

var _sel := 0
var _slots: Array[Button] = []
var _grid: GridContainer
var _pics := {}


static func open(parent: Control) -> ProfileModal:
	var m := ProfileModal.new()
	parent.add_child(m)
	return m


func _ready() -> void:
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
	var cfg := GameConfig.get_player_config(0)
	v.add_child(UiKit.label("%s  ·  %d PTS" % [String(cfg.get("name", "TÚ")), GameConfig.arena_points], 26, Color.WHITE, 7))

	v.add_child(UiKit.label("TU FOTO", 28, UiKit.YELLOW, 8))
	var pics := HBoxContainer.new()
	pics.add_theme_constant_override("separation", 6)
	pics.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(pics)
	for aid in GameConfig.AVATARS:
		var id := String(aid)
		var pic := FloatingHud.AvatarPic.new()
		pic.tex = GameConfig.avatar_tex(id)
		pic.custom_minimum_size = Vector2(80, 80)
		pic.pivot_offset = Vector2(40, 40)
		pic.mouse_filter = Control.MOUSE_FILTER_STOP
		pic.gui_input.connect(func(ev: InputEvent) -> void:
			if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
				GameConfig.set_avatar(id)
				UiKit.press_pop(pic)
				_refresh_pics())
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

	v.add_child(UiKit.label("TODAS LAS FRASES", 28, UiKit.YELLOW, 8))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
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
		pic.modulate = Color.WHITE if on else Color(0.72, 0.72, 0.78)
		pic.set("selected", on)
		pic.queue_redraw()
		pic.rotation_degrees = 0.0 if on else -3.0
		pic.scale = Vector2.ONE * (1.0 if on else 0.82)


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
