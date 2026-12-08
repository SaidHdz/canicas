extends Control
class_name HomeScreen
## Pestaña central: modo de juego, jugadores, bolsas por abrir (placeholder) y JUGAR.
## El centro de la pantalla queda libre para el escenario 3D (canica + bolsa).

signal play_requested
signal config_changed

var _mode_btn: Button
var _count_btn: Button
var _bank_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var title := UiKit.label("CANICAS", 30, UiKit.CREAM, 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(title)
	var sub := UiKit.label("EL HOYITO  -  LA MATONA", 11, UiKit.YELLOW, 5)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(sub)

	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 12)
	add_child(bottom)

	# Bolsas por abrir (P2: cofres con temporizador) — placeholder
	var bags := HBoxContainer.new()
	bags.add_theme_constant_override("separation", 10)
	bottom.add_child(bags)
	for i in 4:
		var b := UiKit.button("BOLSA" if i == 0 else "VACIO", UiKit.CORAL if i == 0 else UiKit.PANEL, 10, 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			UiKit.press_pop(b)
			UiKit.toast(self, "PROXIMAMENTE"))
		bags.add_child(b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	bottom.add_child(row)
	_mode_btn = UiKit.button("", UiKit.BLUE, 13)
	_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_btn.pressed.connect(_on_mode)
	row.add_child(_mode_btn)
	_count_btn = UiKit.button("", Color(0.56, 0.28, 0.88), 13)
	_count_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_btn.pressed.connect(_on_count)
	row.add_child(_count_btn)

	var play := UiKit.button("JUGAR", UiKit.GREEN, 26, 96)
	play.pressed.connect(func() -> void:
		UiKit.press_pop(play)
		play_requested.emit())
	bottom.add_child(play)

	_bank_label = UiKit.label("", 13, UiKit.YELLOW, 6)
	_bank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_bank_label)
	if not GameConfig.marbles_bank_changed.is_connected(_on_bank):
		GameConfig.marbles_bank_changed.connect(_on_bank)
	refresh()


func refresh() -> void:
	_mode_btn.text = "VS IA" if GameConfig.game_mode == GameConfig.GameMode.VS_AI else "LOCAL"
	_count_btn.text = "%d JUGADORES" % GameConfig.player_count
	_bank_label.text = "CANICAS GANADAS: %d" % GameConfig.marbles_bank


func _on_bank(_v: int) -> void:
	refresh()


func _on_mode() -> void:
	UiKit.press_pop(_mode_btn)
	GameConfig.set_game_mode(GameConfig.GameMode.LOCAL_MULTIPLAYER if GameConfig.game_mode == GameConfig.GameMode.VS_AI else GameConfig.GameMode.VS_AI)
	refresh()
	config_changed.emit()


func _on_count() -> void:
	UiKit.press_pop(_count_btn)
	GameConfig.set_player_count(2 if GameConfig.player_count >= 4 else GameConfig.player_count + 1)
	refresh()
	config_changed.emit()
