extends Control
class_name HomeScreen
## Pestaña central: bolsas por abrir (placeholder), modo, jugadores y JUGAR.
## El centro queda libre para el escenario 3D (canica + bolsa).

signal play_requested
signal config_changed

var _mode_btn: Button
var _type_btn: Button
var _count_btn: Button
var _slots: Array[Button] = []
var _arena_label: Label
var _armed_speedup: int = -1
var _armed_until: int = 0
var _tick: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 14)
	add_child(bottom)

	# Arena actual y puntos (ganar suma, perder resta)
	var arena_row := HBoxContainer.new()
	arena_row.alignment = BoxContainer.ALIGNMENT_CENTER
	arena_row.add_theme_constant_override("separation", 10)
	bottom.add_child(arena_row)
	var trophy := TextureRect.new()
	trophy.texture = UiKit.icon("trofeo")
	trophy.visible = trophy.texture != null
	trophy.custom_minimum_size = Vector2(56, 56)
	trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	arena_row.add_child(trophy)
	_arena_label = UiKit.label("", 26, Color.WHITE, 8)
	arena_row.add_child(_arena_label)
	GameConfig.points_changed.connect(_on_points_changed)
	_refresh_arena()

	# Bolsas por abrir (con temporizador)
	var bag_panel := UiKit.panel(UiKit.PANEL, 20, 10)
	bottom.add_child(bag_panel)
	var bags := HBoxContainer.new()
	bags.add_theme_constant_override("separation", 10)
	bag_panel.add_child(bags)
	for i in GameConfig.MAX_BAGS:
		var b := UiKit.button_vertical("0:00", UiKit.PANEL_SOLID, 18, 122, "bolsa")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = false
		b.pressed.connect(_on_bag_slot.bind(i))
		bags.add_child(b)
		_slots.append(b)
	GameConfig.bags_changed.connect(_refresh_bags)
	_refresh_bags()

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bottom.add_child(row)
	_type_btn = UiKit.button("", UiKit.GREEN, 24, 76)
	_type_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_type_btn.pressed.connect(_on_type)
	row.add_child(_type_btn)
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
	var mt := GameConfig.match_type
	_type_btn.text = {"billar": "BILLAR 1V1", "casual": "CASUAL", "caos": "CAOS"}.get(mt, "CAOS")
	_count_btn.visible = mt == "caos"
	_mode_btn.visible = mt != "casual"


func _on_type() -> void:
	var order := ["billar", "casual", "caos"]
	GameConfig.set_match_type(order[(order.find(GameConfig.match_type) + 1) % order.size()])
	refresh()
	config_changed.emit()


func _on_mode() -> void:
	GameConfig.set_game_mode(GameConfig.GameMode.LOCAL_MULTIPLAYER if GameConfig.game_mode == GameConfig.GameMode.VS_AI else GameConfig.GameMode.VS_AI)
	refresh()
	config_changed.emit()


func _on_count() -> void:
	GameConfig.set_player_count(2 if GameConfig.player_count >= 4 else GameConfig.player_count + 1)
	refresh()
	config_changed.emit()


# ---------------------------------------------------------------- Bolsas por abrir

func _process(delta: float) -> void:
	_tick += delta
	if _tick >= 1.0:
		_tick = 0.0
		if GameConfig.is_any_bag_unlocking():
			_refresh_bags()


static func _fmt_time(secs: int) -> String:
	if secs >= 3600:
		return "%dh %02dm" % [secs / 3600, (secs % 3600) / 60]
	return "%d:%02d" % [secs / 60, secs % 60]


func _refresh_bags() -> void:
	for i in _slots.size():
		var b := _slots[i]
		if i >= GameConfig.bags.size():
			b.text = ""
			b.icon = null
			UiKit.style_button(b, UiKit.PANEL_SOLID.lerp(UiKit.BLUE, 0.18))
			continue
		var kind := String(GameConfig.bags[i]["kind"])
		b.icon = UiKit.icon(String(GameConfig.BAG_KINDS[kind]["icon"]))
		match GameConfig.bag_state(i):
			"lista":
				b.text = "¡ABRIR!"
				UiKit.style_button(b, UiKit.GREEN)
			"abriendo":
				b.text = _fmt_time(GameConfig.bag_remaining(i))
				UiKit.style_button(b, UiKit.YELLOW if _armed_speedup == i else UiKit.BLUE)
			_:
				b.text = _fmt_time(int(GameConfig.BAG_KINDS[kind]["secs"]))
				UiKit.style_button(b, UiKit.PURPLE)


func _on_bag_slot(i: int) -> void:
	if i >= GameConfig.bags.size():
		UiKit.toast(self, "GANA PARTIDAS PARA CONSEGUIR BOLSAS")
		return
	match GameConfig.bag_state(i):
		"lista":
			var result := GameConfig.open_bag_slot(i)
			if not result.is_empty():
				BagOpener.open(_overlay_parent(), result)
		"abriendo":
			# Dos toques para gastar monedas (evita compras por accidente)
			var cost := GameConfig.bag_speedup_cost(i)
			if _armed_speedup == i and Time.get_ticks_msec() < _armed_until:
				_armed_speedup = -1
				if GameConfig.speed_up_bag(i):
					_refresh_bags()
				else:
					UiKit.toast(self, "FALTAN %d MONEDAS" % (cost - GameConfig.monedas))
			else:
				_armed_speedup = i
				_armed_until = Time.get_ticks_msec() + 3000
				UiKit.toast(self, "TOCA OTRA VEZ: ABRIR YA POR %d MONEDAS" % cost)
				_refresh_bags()
		_:
			if GameConfig.start_bag_timer(i):
				UiKit.toast(self, "¡SE ESTÁ ABRIENDO!")
			else:
				UiKit.toast(self, "YA SE ESTÁ ABRIENDO OTRA BOLSA")
	_refresh_bags()


func _overlay_parent() -> Control:
	var n: Node = self
	while n.get_parent() is Control:
		n = n.get_parent()
	return n as Control


func _refresh_arena() -> void:
	var nxt := GameConfig.get_next_arena_min()
	var txt := "%s · %d PTS" % [GameConfig.get_arena_name(), GameConfig.arena_points]
	if nxt > 0:
		txt += "  (SIGUIENTE: %d)" % nxt
	_arena_label.text = txt


func _exit_tree() -> void:
	UiKit.disconnect_from_config(self)


func _on_points_changed(_v: int) -> void:
	_refresh_arena()
