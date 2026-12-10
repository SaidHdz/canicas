extends Control
class_name SettingsModal
## Ajustes: sonido, idioma (por ahora solo español) y "Salir", que manda el juego a segundo
## plano en vez de cerrarlo (en Android: moveTaskToBack; en PC: minimiza la ventana).

var _sound_btn: Button
var _music_meter: MusicMeter
var _music_lbl: Label


## Barrita de 10 segmentos para el volumen de la música.
class MusicMeter extends Control:
	var value := 0.7
	func _init() -> void:
		custom_minimum_size = Vector2(0, 56)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var n := 10
		var gap := 6.0
		var w := (size.x - gap * (n - 1)) / n
		for i in range(n):
			var h := size.y * (0.45 + 0.55 * float(i + 1) / n)
			var r := Rect2(Vector2(i * (w + gap), size.y - h), Vector2(w, h))
			var on := float(i) < value * n - 0.01
			draw_style_box(UiBox.make(UiKit.YELLOW if on else Color(1, 1, 1, 0.12), 6, 3 if on else 0, 3), r)


static func open(parent: Control) -> SettingsModal:
	var m := SettingsModal.new()
	parent.add_child(m)
	return m


func _ready() -> void:
	add_to_group("menu_modal")   # el botón de regresar del teléfono lo cierra
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.88)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 12.0))
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(560, 0)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	p.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := UiKit.label("AJUSTES", 44, UiKit.YELLOW, 10)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := UiKit.button("X", UiKit.CORAL, 30, 64)
	close.pressed.connect(queue_free)
	head.add_child(close)

	v.add_child(_row_label("SONIDO"))
	_sound_btn = UiKit.button("", UiKit.GREEN, 26, 72)
	_sound_btn.pressed.connect(func() -> void:
		GameConfig.set_sound(not GameConfig.sound_on)
		UiKit.press_pop(_sound_btn)
		_refresh())
	v.add_child(_sound_btn)

	v.add_child(_row_label("MÚSICA"))
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 12)
	v.add_child(mrow)
	var minus := UiKit.button("-", UiKit.CORAL, 34, 72)
	minus.custom_minimum_size.x = 72
	minus.pressed.connect(func() -> void: _step_music(-0.1, minus))
	mrow.add_child(minus)
	_music_meter = MusicMeter.new()
	mrow.add_child(_music_meter)
	var plus := UiKit.button("+", UiKit.GREEN, 34, 72)
	plus.custom_minimum_size.x = 72
	plus.pressed.connect(func() -> void: _step_music(0.1, plus))
	mrow.add_child(plus)
	_music_lbl = UiKit.label("", 22, Color.WHITE, 6)
	_music_lbl.custom_minimum_size.x = 120
	_music_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mrow.add_child(_music_lbl)

	v.add_child(_row_label("IDIOMA"))
	var langs := HBoxContainer.new()
	langs.add_theme_constant_override("separation", 10)
	v.add_child(langs)
	var cur := GameConfig.current_language()
	for l in GameConfig.LANGUAGES:
		var code := String(l["code"])
		var on := code == cur
		var lb := UiKit.button(String(l["name"]), UiKit.YELLOW if on else UiKit.GREY, 24, 68)
		lb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # el nombre de cada idioma va en su idioma
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if on:
			lb.add_theme_color_override("font_color", UiBox.INK)
			lb.add_theme_constant_override("outline_size", 0)
		else:
			lb.pressed.connect(func() -> void:
				GameConfig.set_language(code)
				# rearma el menú para que los textos armados en código salgan en el idioma nuevo
				get_tree().reload_current_scene())
		langs.add_child(lb)

	var sep := Control.new()
	sep.custom_minimum_size.y = 10
	v.add_child(sep)
	var cred := UiKit.button("CRÉDITOS", UiKit.PURPLE, 26, 72)
	cred.pressed.connect(func() -> void: _show_credits())
	v.add_child(cred)
	# Google pide que el jugador pueda cambiar su permiso de anuncios cuando quiera
	if Ads.privacy_on():
		var priv := UiKit.button("PRIVACIDAD DE ANUNCIOS", UiKit.BLUE, 22, 68)
		priv.pressed.connect(Ads.show_privacy_options)
		v.add_child(priv)
	var quit := UiKit.button("SALIR", UiKit.CORAL, 30, 80)
	quit.pressed.connect(func() -> void:
		queue_free()
		send_to_background())
	v.add_child(quit)
	_refresh()
	p.reset_size()
	p.position = get_viewport_rect().size * 0.5 - p.size * 0.5


func _row_label(txt: String) -> Label:
	return UiKit.label(txt, 26, Color.WHITE, 7)


func _step_music(d: float, b: Button) -> void:
	GameConfig.set_music_volume(snappedf(GameConfig.music_volume + d, 0.1))
	UiKit.press_pop(b)
	_refresh()


## Créditos de la música (como pidieron sus autores).
func _show_credits() -> void:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(c)
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.92)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.add_child(dim)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 12.0))
	p.custom_minimum_size = Vector2(600, 0)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(UiKit.label("CRÉDITOS", 44, UiKit.YELLOW, 10))
	for entry in [
		["MÚSICA DEL MENÚ", "\"December Festivity\"
Alex McCulloch"],
		["MÚSICA DE PARTIDA", "\"Busy Day At The Market\"
This project contains music created by David McKee (ViRiX) soundcloud.com/virix"],
	]:
		v.add_child(UiKit.label(entry[0], 24, UiKit.YELLOW, 6))
		var body := UiKit.label(entry[1], 22, Color.WHITE, 6)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size.x = 560
		v.add_child(body)
	var ok := UiKit.button("CERRAR", UiKit.GREEN, 28, 72)
	ok.pressed.connect(c.queue_free)
	v.add_child(ok)
	p.reset_size()
	p.position = get_viewport_rect().size * 0.5 - p.size * 0.5


func _refresh() -> void:
	if _music_meter:
		_music_meter.value = GameConfig.music_volume
		_music_meter.queue_redraw()
		_music_lbl.text = "SIN MÚSICA" if GameConfig.music_volume <= 0.01 else "%d%%" % int(round(GameConfig.music_volume * 100))
	_sound_btn.text = "ENCENDIDO" if GameConfig.sound_on else "APAGADO"
	UiKit.style_button(_sound_btn, UiKit.GREEN if GameConfig.sound_on else UiKit.GREY)


## Manda el juego a segundo plano sin cerrarlo.
static func send_to_background() -> void:
	if OS.get_name() == "Android" and Engine.has_singleton("AndroidRuntime"):
		var rt = Engine.get_singleton("AndroidRuntime")
		var activity = rt.getActivity()
		if activity:
			activity.moveTaskToBack(true)
			return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)


func _exit_tree() -> void:
	UiKit.disconnect_from_config(self)
