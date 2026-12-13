extends Control
class_name HomeScreen
## Pestaña central: bolsas por abrir (placeholder), modo, jugadores y JUGAR.
## El centro queda libre para el escenario 3D (canica + bolsa).

signal play_requested
signal config_changed

var _mode_btn: Button
var _type_btn: Button
const MODES := GameConfig.MODES_ON   # los demás (caos, rush, reto) están apagados por ahora
const MODE_NAMES := {"billar": "BILLAR 1V1", "casual": "CARRERA", "racha": "RACHA MALDITA", "caos": "CAOS", "rush": "CONTRARRELOJ", "reto": "RETO DIARIO"}
const MODE_DESC := {
	"billar": "1 contra 1: mete tus canicas antes que el rival",
	"casual": "Niveles sin fin: limpia la mesa con pocos tiros y gana estrellas",
	"racha": "2 mesas contra la IA y luego el jefe. Si pierdes una, empiezas de cero",
	"caos": "Billar loco: mesas raras, hielo, aceite, bombas y Tazos a cada rato",
	"rush": "60 segundos: mete seguido para subir la racha (hasta x5) y gana canicas",
	"reto": "Un solo tiro y un Tazo: mete 3 canicas de un golpe",
}
var _mode_tabs := {}
var _mode_desc: Label
var _count_btn: Button
var _slots: Array[Button] = []
var _arena_label: Label
var _aura_tag: PanelContainer
var _mega_btn: Button
var _friend_btn: Button
var _online_btn: Button
var _mega_bang: Control
var _daily_btn: Button
var _daily_bang: PanelContainer
var _pass_btn: Button
## Pase de temporada: la vista previa (SeasonPassPanel) ya está hecha, pero el botón se esconde
## hasta que el pase salga de verdad.
const SHOW_PASS := false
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
	# AURA: tu racha de victorias seguidas
	_aura_tag = UiKit.tag("", Color(0.45, 0.28, 0.7), 20)
	_aura_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arena_row.add_child(_aura_tag)
	GameConfig.aura_changed.connect(func(_n: int) -> void: _refresh_aura())
	_refresh_aura()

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
	seg.columns = MODES.size()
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
	# alto fijo de 2 renglones: al cambiar de modo no se mueve nada de lugar
	_mode_desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_desc.custom_minimum_size.y = 52
	_mode_desc.max_lines_visible = 2
	mv.add_child(_mode_desc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bottom.add_child(row)
	_type_btn = UiKit.button("", UiKit.GREEN, 24, 76)
	_type_btn.visible = false
	# Billar en un solo cel (pasándose el teléfono). Contra la compu ya no hay botón: JUGAR busca
	# rival y, si no hay nadie, te junta con un jugador bot (ver SearchPanel).
	_mode_btn = UiKit.button("MISMO CEL", UiKit.BLUE, 24, 76, "jugadores")
	_mode_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_btn.pressed.connect(_on_same_phone)
	row.add_child(_mode_btn)
	# Billar contra un amigo: por internet con código de sala, o en la misma Wi-Fi (ver Lan.gd)
	_friend_btn = UiKit.button("VS AMIGO", UiKit.PURPLE, 24, 76)
	_friend_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friend_btn.pressed.connect(func() -> void: LanLobby.open(_overlay_parent()))
	row.add_child(_friend_btn)
	# Buscar rival por internet (emparejamiento en el relay; ver SearchPanel y Lan.search_online)
	_online_btn = UiKit.button("EN LÍNEA", UiKit.GREEN, 24, 76)
	_online_btn.visible = false
	_count_btn = UiKit.button("", UiKit.PURPLE, 24, 76, "jugadores")
	_count_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_btn.pressed.connect(_on_count)
	row.add_child(_count_btn)

	_build_megafono()

	var play := UiKit.button("JUGAR", UiKit.YELLOW, 52, 118, "jugar")
	play.add_theme_constant_override("icon_max_width", 64)
	play.pressed.connect(_on_play)
	bottom.add_child(play)
	refresh()


func refresh() -> void:
	_count_btn.text = tr("%d JUG.") % GameConfig.player_count
	var mt := GameConfig.match_type
	for k in _mode_tabs:
		var b: Button = _mode_tabs[k]
		var on: bool = k == mt
		UiKit.style_button(b, UiKit.YELLOW if on else UiKit.PANEL_SOLID)
		b.text = String(MODE_NAMES[k])
		b.modulate = Color.WHITE if on else Color(0.8, 0.78, 0.82)
	var lvl := ""
	if mt == "casual":
		lvl = "  ·  " + tr("VAS EN EL NIVEL %d") % GameConfig.casual_unlocked
	elif mt == "racha":
		lvl = "  ·  " + (tr("TOCA EL JEFE") if GameConfig.racha_stage >= GameConfig.RACHA_STAGES - 1 else tr("MESA %d DE 3") % (GameConfig.racha_stage + 1))
	elif mt == "rush" and GameConfig.rush_best > 0:
		lvl = "  ·  " + tr("RÉCORD: %d") % GameConfig.rush_best
	elif mt == "reto":
		lvl = "  ·  " + (tr("HOY YA LO GANASTE") if GameConfig.reto_done_day == GameConfig.today_key() else tr("PREMIO: 4 MONEDAS, 60 CANICAS Y BOLSA"))
	_mode_desc.text = tr(String(MODE_DESC.get(mt, ""))) + lvl
	var solo := mt in ["casual", "rush", "reto", "racha"]
	_count_btn.visible = false
	_mode_btn.visible = not solo
	_mode_btn.get_parent().visible = not solo
	_friend_btn.visible = mt == "billar"
	_online_btn.visible = false


## JUGAR: en billar busca rival en línea (y si no hay, un jugador bot); los demás modos arrancan ya.
func _on_play() -> void:
	GameConfig.bot_rival = {}
	if GameConfig.match_type != "billar":
		play_requested.emit()
		return
	if GameConfig.game_mode != GameConfig.GameMode.VS_AI:
		GameConfig.set_game_mode(GameConfig.GameMode.VS_AI)
	SearchPanel.open(_overlay_parent(), func() -> void: play_requested.emit())


func _on_same_phone() -> void:
	UiKit.press_pop(_mode_btn)
	GameConfig.bot_rival = {}
	GameConfig.set_game_mode(GameConfig.GameMode.LOCAL_MULTIPLAYER)
	config_changed.emit()
	play_requested.emit()


func _refresh_aura() -> void:
	_aura_tag.visible = GameConfig.aura >= 1
	var l := _aura_tag.find_children("*", "Label", true, false)
	if not l.is_empty():
		(l[0] as Label).text = tr("%d DE AURA") % GameConfig.aura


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
				UiKit.style_button(b, UiKit.BLUE)
			_:
				_cap(b, "EN FILA")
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
			# panel claro: esperar o abrir ya con monedas
			var wp := BagWaitPanel.open(_overlay_parent(), i)
			wp.open_now.connect(func() -> void:
				var res := GameConfig.open_bag_slot(i)
				if not res.is_empty():
					BagOpener.open(_overlay_parent(), res)
				_refresh_bags())
		_:
			UiKit.toast(self, "EN FILA: SE ABRE SOLA CUANDO ACABE LA OTRA")
	_refresh_bags()


## Botón del Megáfono: píldora chica justo debajo del perfil. El "!" sale cuando hay tablero de la
## semana y todavía no votas.
func _build_megafono() -> void:
	_mega_btn = UiKit.button("", UiKit.PANEL_SOLID, 20, 58)
	# sube hasta pegarse a la foto del perfil (la barra de arriba es más alta por las monedas)
	_mega_btn.position = Vector2(6, -70)
	_mega_btn.size = Vector2(206, 58)
	_mega_btn.pressed.connect(func() -> void:
		var p := MegafonoPanel.open(_overlay_parent())
		p.closed.connect(_refresh_megafono))
	add_child(_mega_btn)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -12
	h.offset_bottom = -6
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mega_btn.add_child(h)
	var ico := MegafonoPanel.MegaIcon.new()
	ico.custom_minimum_size = Vector2(46, 46)
	ico.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ico)
	var cap := UiKit.label("MEGÁFONO", 22, Color.WHITE, 7)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cap)
	_mega_bang = UiKit.tag("!", UiKit.CORAL, 20)
	_mega_bang.position = Vector2(192, -80)
	_mega_bang.visible = false
	add_child(_mega_bang)
	_refresh_megafono()
	_build_daily()


## Botón DIARIO (premio de entrar cada día + misiones), debajo del Megáfono, con su contador.
func _build_daily() -> void:
	_daily_btn = UiKit.button("DIARIO", UiKit.PURPLE, 22, 58)
	_daily_btn.position = Vector2(6, -2)
	_daily_btn.size = Vector2(206, 58)
	_daily_btn.pressed.connect(func() -> void:
		UiKit.press_pop(_daily_btn)
		var p := DailyPanel.open(_overlay_parent())
		p.closed.connect(_refresh_daily))
	add_child(_daily_btn)
	_daily_bang = UiKit.tag("1", UiKit.CORAL, 20)
	_daily_bang.position = Vector2(190, -12)
	add_child(_daily_bang)
	GameConfig.daily_changed.connect(_refresh_daily)
	_refresh_daily()
	if SHOW_PASS:
		_build_pass()


## Botón del PASE de temporada (por ahora solo abre la vista previa), debajo de DIARIO.
func _build_pass() -> void:
	_pass_btn = UiKit.button("PASE", SeasonPassPanel.COL_GOLD.darkened(0.1), 22, 58)
	_pass_btn.position = Vector2(6, 66)
	_pass_btn.size = Vector2(206, 58)
	_pass_btn.pressed.connect(func() -> void:
		UiKit.press_pop(_pass_btn)
		SeasonPassPanel.open(_overlay_parent()))
	add_child(_pass_btn)
	var soon := UiKit.tag(tr("PRONTO"), UiKit.CORAL, 15)
	soon.position = Vector2(150, 54)
	soon.rotation_degrees = 8.0
	add_child(soon)


func _refresh_daily() -> void:
	if not is_instance_valid(_daily_bang):
		return
	var n := GameConfig.daily_pending()
	_daily_bang.visible = n > 0
	var l := _daily_bang.find_children("*", "Label", true, false)
	if not l.is_empty():
		(l[0] as Label).text = str(n)


func _refresh_megafono() -> void:
	Api.megafono(func(d: Dictionary) -> void:
		if not is_instance_valid(_mega_bang):
			return
		var pending := not d.has("error") and not (d.get("tablero", []) as Array).is_empty() and d.get("mi_voto") == null
		_mega_bang.visible = pending
		if pending:
			var tw := _mega_bang.create_tween().set_loops(3)
			_mega_bang.pivot_offset = _mega_bang.size * 0.5
			tw.tween_property(_mega_bang, "scale", Vector2.ONE * 1.25, 0.18)
			tw.tween_property(_mega_bang, "scale", Vector2.ONE, 0.22))


func _overlay_parent() -> Control:
	var n: Node = self
	while n.get_parent() is Control:
		n = n.get_parent()
	return n as Control


func _refresh_arena() -> void:
	var nxt := GameConfig.get_next_arena_min()
	var txt := tr("%s · %d PTS") % [tr(GameConfig.get_arena_name()), GameConfig.arena_points]
	if nxt > 0:
		txt += "  " + tr("(SIGUIENTE: %d)") % nxt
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
