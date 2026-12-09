extends Control
class_name HomeScreen
## Pestaña central: bolsas por abrir (placeholder), modo, jugadores y JUGAR.
## El centro queda libre para el escenario 3D (canica + bolsa).

signal play_requested
signal config_changed

var _mode_btn: Button
var _type_btn: Button
const MODES := ["billar", "casual", "caos", "rush", "reto"]
const MODE_NAMES := {"billar": "BILLAR 1V1", "casual": "CARRERA", "caos": "CAOS", "rush": "CONTRARRELOJ", "reto": "RETO DIARIO"}
const MODE_DESC := {
	"billar": "1 contra 1: mete tus canicas antes que el rival",
	"casual": "Niveles sin fin: limpia la mesa con pocos tiros y gana estrellas",
	"caos": "Billar loco: mesas raras, hielo, aceite, bombas y Tazos a cada rato",
	"rush": "60 segundos: cada canica que metes te da +3 s y monedas",
	"reto": "Un solo tiro y un Tazo: mete 3 canicas de un golpe",
}
var _mode_tabs := {}
var _mode_desc: Label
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
	var prof := UiKit.button("PERFIL", UiKit.CREAM.darkened(0.05), 20, 56)
	prof.add_theme_color_override("font_color", UiBox.INK)
	prof.add_theme_constant_override("outline_size", 0)
	prof.pressed.connect(func() -> void:
		UiKit.press_pop(prof)
		ProfileModal.open(_overlay_root()))
	arena_row.add_child(prof)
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
		var b := UiKit.button("0:00", UiKit.PANEL_SOLID, 18, 122)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = false
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_BOTTOM
		b.add_theme_constant_override("h_separation", 0)
		b.pressed.connect(_on_bag_slot.bind(i))
		bags.add_child(b)
		_slots.append(b)
	GameConfig.bags_changed.connect(_refresh_bags)
	_refresh_bags()

	# Selector de modo: los 3 a la vista, el elegido grande y amarillo, con su explicación
	var mode_panel := UiKit.panel(UiKit.PANEL, 20, 10)
	bottom.add_child(mode_panel)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	mode_panel.add_child(mv)
	var seg := GridContainer.new()
	seg.columns = 3
	seg.add_theme_constant_override("h_separation", 8)
	seg.add_theme_constant_override("v_separation", 8)
	mv.add_child(seg)
	for mt in MODES:
		var mb := UiKit.button(String(MODE_NAMES[mt]), UiKit.PANEL_SOLID, 20, 56)
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = mt
		mb.pressed.connect(func() -> void:
			UiKit.press_pop(mb)
			GameConfig.set_match_type(key)
			refresh())
		seg.add_child(mb)
		_mode_tabs[mt] = mb
	_mode_desc = UiKit.label("", 19, UiKit.CREAM, 5)
	_mode_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_mode_desc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bottom.add_child(row)
	_type_btn = UiKit.button("", UiKit.GREEN, 24, 76)
	_type_btn.visible = false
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
	for k in _mode_tabs:
		var b: Button = _mode_tabs[k]
		var on: bool = k == mt
		UiKit.style_button(b, UiKit.YELLOW if on else UiKit.PANEL_SOLID)
		b.text = String(MODE_NAMES[k])
		b.modulate = Color.WHITE if on else Color(0.8, 0.78, 0.82)
	var lvl := ""
	if mt == "casual":
		lvl = "  ·  VAS EN EL NIVEL %d" % GameConfig.casual_unlocked
	elif mt == "rush" and GameConfig.rush_best > 0:
		lvl = "  ·  RÉCORD: %d" % GameConfig.rush_best
	elif mt == "reto":
		lvl = "  ·  HOY YA LO GANASTE" if GameConfig.reto_done_day == GameConfig.today_key() else "  ·  PREMIO: 30 MONEDAS + BOLSA"
	_mode_desc.text = String(MODE_DESC.get(mt, "")) + lvl
	var solo := mt in ["casual", "rush", "reto"]
	_count_btn.visible = false
	_mode_btn.visible = not solo
	_mode_btn.get_parent().visible = not solo


func _on_type() -> void:
	var order := MODES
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
			_cap(b, "")
			b.icon = null
			_set_slot_bag(b, "")
			UiKit.style_button(b, UiKit.PANEL_SOLID.lerp(UiKit.BLUE, 0.18))
			continue
		var kind := String(GameConfig.bags[i]["kind"])
		_set_slot_bag(b, kind)
		match GameConfig.bag_state(i):
			"lista":
				_cap(b, "¡ABRIR!")
				UiKit.style_button(b, UiKit.GREEN)
			"abriendo":
				_cap(b, _fmt_time(GameConfig.bag_remaining(i)))
				UiKit.style_button(b, UiKit.YELLOW if _armed_speedup == i else UiKit.BLUE)
			_:
				_cap(b, _fmt_time(int(GameConfig.BAG_KINDS[kind]["secs"])))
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


## Bolsa 3D (miniatura con el sombreador plano) dentro de la ranura; el texto va abajo.
func _set_slot_bag(b: Button, kind: String) -> void:
	var old := b.get_node_or_null("Bag")
	if old and String(old.get_meta("kind", "")) == kind:
		return
	if old:
		old.queue_free()
	if kind == "":
		return
	var th := Thumb3D.bag(kind, 84)
	th.name = "Bag"
	th.set_meta("kind", kind)
	th.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	th.offset_left = -42
	th.offset_right = 42
	th.offset_top = 6
	th.offset_bottom = 84
	b.add_child(th)
	b.add_theme_constant_override("content_margin_top", 0)


## El texto de la ranura va abajo en su propia etiqueta (para no tapar la bolsa).
func _cap(b: Button, text: String) -> void:
	b.text = ""
	var cap := b.get_node_or_null("Cap") as Label
	if cap == null:
		cap = UiKit.label("", 18, Color.WHITE, 6)
		cap.name = "Cap"
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		cap.offset_top = -40
		cap.offset_bottom = -12
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(cap)
	cap.text = text


func _overlay_root() -> Control:
	var n: Node = self
	while n.get_parent() is Control:
		n = n.get_parent()
	return n as Control
