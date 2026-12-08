extends Control
class_name HomeScreen
## Pestaña central: bolsas por abrir (placeholder), modo, jugadores y JUGAR.
## El centro queda libre para el escenario 3D (canica + bolsa).

signal play_requested
signal config_changed

var _mode_btn: Button
var _count_btn: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 14)
	add_child(bottom)

	# Bolsas por abrir (P2: cofres con temporizador) — placeholder
	var bag_panel := UiKit.panel(UiKit.PANEL, 20, 10)
	bottom.add_child(bag_panel)
	var bags := HBoxContainer.new()
	bags.add_theme_constant_override("separation", 10)
	bag_panel.add_child(bags)
	for i in 4:
		var full := i == 0
		var b := UiKit.button("LISTA" if full else "", UiKit.CORAL if full else UiKit.PANEL_SOLID, 18, 96, "bolsa" if full else "")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if not full:
			b.modulate = Color(1, 1, 1, 0.55)
		b.pressed.connect(func() -> void: UiKit.toast(self, "¡PRÓXIMAMENTE!"))
		bags.add_child(b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bottom.add_child(row)
	_mode_btn = UiKit.button("", UiKit.BLUE, 24, 76)
	_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_btn.pressed.connect(_on_mode)
	row.add_child(_mode_btn)
	_count_btn = UiKit.button("", UiKit.PURPLE, 24, 76, "jugadores")
	_count_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_btn.pressed.connect(_on_count)
	row.add_child(_count_btn)

	var play := UiKit.button("JUGAR", UiKit.YELLOW, 52, 118, "jugar")
	play.add_theme_constant_override("icon_max_width", 64)
	play.pressed.connect(func() -> void: play_requested.emit())
	bottom.add_child(play)
	refresh()


func refresh() -> void:
	var vs_ai := GameConfig.game_mode == GameConfig.GameMode.VS_AI
	_mode_btn.text = "VS IA" if vs_ai else "LOCAL"
	_mode_btn.icon = UiKit.icon("vs_ia" if vs_ai else "jugadores")
	_count_btn.text = "%d JUG." % GameConfig.player_count


func _on_mode() -> void:
	GameConfig.set_game_mode(GameConfig.GameMode.LOCAL_MULTIPLAYER if GameConfig.game_mode == GameConfig.GameMode.VS_AI else GameConfig.GameMode.VS_AI)
	refresh()
	config_changed.emit()


func _on_count() -> void:
	GameConfig.set_player_count(2 if GameConfig.player_count >= 4 else GameConfig.player_count + 1)
	refresh()
	config_changed.emit()
