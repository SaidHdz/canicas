extends Control
class_name SettingsModal
## Ajustes: sonido, idioma (por ahora solo español) y "Salir", que manda el juego a segundo
## plano en vez de cerrarlo (en Android: moveTaskToBack; en PC: minimiza la ventana).

var _sound_btn: Button


static func open(parent: Control) -> SettingsModal:
	var m := SettingsModal.new()
	parent.add_child(m)
	return m


func _ready() -> void:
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

	v.add_child(_row_label("IDIOMA"))
	var langs := HBoxContainer.new()
	langs.add_theme_constant_override("separation", 10)
	v.add_child(langs)
	var es := UiKit.button("ESPAÑOL", UiKit.YELLOW, 24, 68)
	es.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	es.add_theme_color_override("font_color", UiBox.INK)
	es.add_theme_constant_override("outline_size", 0)
	langs.add_child(es)
	var en := UiKit.button("ENGLISH (PRONTO)", UiKit.GREY, 20, 68)
	en.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	en.pressed.connect(func() -> void: UiKit.toast(self, "LA TRADUCCIÓN LLEGA PRONTO"))
	langs.add_child(en)

	var sep := Control.new()
	sep.custom_minimum_size.y = 10
	v.add_child(sep)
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


func _refresh() -> void:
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
