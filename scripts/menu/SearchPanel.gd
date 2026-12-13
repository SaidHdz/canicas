extends Control
class_name SearchPanel
## BUSCAR RIVAL (lo abre JUGAR en billar): entra a la fila del relay (Lan.search_online) y enseña
## tu tarjeta contra una ruleta de fotos. Si junta a alguien real, la ruleta para en su foto y los dos
## entran solos a la mesa en red. Si en unos segundos no hay nadie (o no hay internet), la ruleta para
## en un jugador bot con nombre (GameConfig.new_bot_rival) y arranca la partida contra él: para el
## jugador se ve igual que uno real.

const BOT_MIN := 6.0              # segundos buscando antes de caer con un bot
const BOT_MAX := 12.0
const ROULETTE_STEP := 0.09
const LINES := ["CALENTANDO LA MESA...", "SOPLÁNDOLE A LAS CANICAS...", "BUSCANDO A ALGUIEN DE TU NIVEL...",
	"ACOMODANDO LAS BOLAS...", "ENCERANDO EL TACO..."]

static var no_net := false        # pruebas: no toca el servidor y cae directo con el bot

var on_play_ai: Callable          # lo pone Inicio: arranca la partida (contra el bot)
var _panel: PanelContainer
var _title: Label
var _time_l: Label
var _count_l: Label
var _line_l: Label
var _cancel: Button
var _rival_card: _Card
var _sub: Label
var _t := 0.0
var _bot_at := 0.0
var _roll_t := 0.0
var _line_i := 0
var _state := "buscando"          # buscando | encontrado


static func open(parent: Control, play_ai: Callable) -> SearchPanel:
	var p := SearchPanel.new()
	p.on_play_ai = play_ai
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(660, 0)
	_panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.15, 0.10, 0.21), 24, 22, 5, UiKit.NAVY))
	add_child(_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	_panel.add_child(body)

	_title = UiKit.label("BUSCANDO RIVAL", 40, UiKit.YELLOW, 10)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_title)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var me := _Card.new()
	me.setup(GameConfig.display_name(), GameConfig.avatar_id, GameConfig.arena_points, UiKit.BLUE)
	row.add_child(me)
	var vs := _Vs.new()
	vs.custom_minimum_size = Vector2(84, 84)
	vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(vs)
	_rival_card = _Card.new()
	_rival_card.setup("", "", -1, UiKit.CORAL)
	_rival_card.rolling = true
	row.add_child(_rival_card)

	_time_l = UiKit.label("0:00", 34, Color.WHITE, 8)
	_time_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_time_l)
	_count_l = _note("Conectando...", 20, Color(UiKit.CREAM, 0.9))
	body.add_child(_count_l)
	_line_l = _note(LINES[0], 18, Color(UiKit.CREAM, 0.6))
	body.add_child(_line_l)
	_sub = UiKit.label("ENTRANDO A LA MESA...", 24, UiKit.CREAM, 6)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.visible = false
	body.add_child(_sub)
	_cancel = UiKit.button("CANCELAR", UiKit.CORAL, 26, 76)
	_cancel.pressed.connect(_close)
	body.add_child(_cancel)

	_start_search()

	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.9
	await get_tree().process_frame
	_panel.pivot_offset = _panel.size * 0.5
	var tw := _panel.create_tween().set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _start_search() -> void:
	_state = "buscando"
	_t = 0.0
	_bot_at = randf_range(BOT_MIN, BOT_MAX)
	_rival_card.setup("", "", -1, UiKit.CORAL)
	_rival_card.rolling = true
	_title.text = tr("BUSCANDO RIVAL")
	_count_l.text = tr("Conectando...")
	for n in [_time_l, _count_l, _line_l, _cancel]:
		n.visible = true
	_sub.visible = false
	if no_net:
		_bot_at = minf(_bot_at, 2.0)
		return
	if not Lan.search_changed.is_connected(_on_count):
		Lan.search_changed.connect(_on_count)
		Lan.lobby_changed.connect(_on_lobby)
		Lan.failed.connect(_on_failed)
		Lan.start_requested.connect(_on_start)
	Lan.search_online()


func _unhook() -> void:
	if Lan.search_changed.is_connected(_on_count):
		Lan.search_changed.disconnect(_on_count)
		Lan.lobby_changed.disconnect(_on_lobby)
		Lan.failed.disconnect(_on_failed)
		Lan.start_requested.disconnect(_on_start)


func _process(delta: float) -> void:
	if _state != "buscando":
		return
	_t += delta
	_time_l.text = "%d:%02d" % [int(_t) / 60, int(_t) % 60]
	_title.text = tr("BUSCANDO RIVAL") + ".".repeat(int(_t * 2.5) % 4)
	_roll_t += delta
	if _roll_t >= ROULETTE_STEP:
		_roll_t = 0.0
		_rival_card.roll()
	var li := int(_t / 3.2) % LINES.size()
	if li != _line_i:
		_line_i = li
		_line_l.text = tr(LINES[li])
	if _t >= _bot_at:
		_found_bot()


## Nadie real a la vista: sale de la fila y la ruleta para en un bot con nombre.
func _found_bot() -> void:
	_unhook()
	if Lan.searching:
		Lan.cancel_search()
	var b := GameConfig.new_bot_rival()
	_show_found(String(b["name"]), String(b["avatar"]), int(b["points"]))
	get_tree().create_timer(1.9).timeout.connect(func() -> void:
		if not is_inside_tree() or _state != "encontrado":
			return
		var cb := on_play_ai
		queue_free()
		if cb.is_valid():
			cb.call())


func _show_found(rname: String, avatar: String, pts: int) -> void:
	_state = "encontrado"
	_title.text = tr("¡RIVAL ENCONTRADO!")
	_rival_card.rolling = false
	_rival_card.setup(rname, avatar, pts, UiKit.CORAL)
	_rival_card.pop()
	for n in [_time_l, _count_l, _line_l, _cancel]:
		n.visible = false
	_sub.visible = true
	_sub.modulate.a = 0.0
	_sub.create_tween().tween_property(_sub, "modulate:a", 1.0, 0.25).set_delay(0.3)


func _on_count(n: int) -> void:
	if _state == "buscando":
		_count_l.text = tr("Solo tú buscando ahorita") if n <= 1 else tr("%d buscando partida") % n


func _on_lobby() -> void:
	if _state == "buscando" and Lan.quick and not Lan.friend.is_empty():
		var f: Dictionary = Lan.friend
		_show_found(String(f.get("name", "?")), String(f.get("avatar", "")), int(f.get("pts", -1)))


func _on_failed(reason: String) -> void:
	if not is_inside_tree():
		return
	if _state == "encontrado" and reason == "salio":
		# el rival real se fue antes de empezar: a la fila otra vez
		UiKit.toast(self, "TU RIVAL SE FUE, BUSCANDO OTRO")
		_start_search()
		return
	if _state == "buscando":
		# sin servidor (sin internet, otra versión, lleno...): igual hay partida, contra un bot
		_bot_at = minf(_bot_at, _t + randf_range(1.5, 3.0))


func _on_start(_setup: Dictionary) -> void:
	_unhook()
	GameConfig.bot_rival = {}
	Lan.match_on = true
	Transition.go_to("res://scenes/NetBilliard.tscn")


func _note(text: String, sz: int, col: Color) -> Label:
	var l := UiKit.label(text, sz, col, 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _close() -> void:
	_state = "cerrando"
	_unhook()
	if Lan.searching:
		Lan.cancel_search()
	elif not Lan.match_on:
		Lan.stop()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)


func _exit_tree() -> void:
	_unhook()


## Tarjeta de jugador: foto, nombre y puntos. La del rival gira fotos (ruleta) mientras busca.
class _Card extends PanelContainer:
	var rolling := false
	var _photo: TextureRect
	var _q: Label
	var _name_l: Label
	var _pts_l: Label
	var _col := UiKit.CORAL
	var _last := ""

	func _init() -> void:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		add_child(v)
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", UiKit.box(UiKit.NAVY, 14, 3))
		frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		v.add_child(frame)
		_photo = TextureRect.new()
		_photo.custom_minimum_size = Vector2(150, 150)
		_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		frame.add_child(_photo)
		_q = UiKit.label("?", 96, Color.WHITE, 14)
		_q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(_q)
		_name_l = UiKit.label("", 24, Color.WHITE, 6)
		_name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name_l.custom_minimum_size.x = 210
		_name_l.clip_text = true
		_name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # nombres de jugador: no se traducen
		v.add_child(_name_l)
		_pts_l = UiKit.label("", 18, UiKit.YELLOW, 5)
		_pts_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(_pts_l)

	func setup(n: String, avatar: String, pts: int, col: Color) -> void:
		_col = col
		add_theme_stylebox_override("panel", UiKit.box(Color(0.12, 0.08, 0.16), 18, 12, 4, col))
		var shown := n
		if n == "TÚ":
			shown = tr(n)
		_name_l.text = shown if n != "" else "???"
		var fs := 24
		while fs > 14 and UiKit.FONT.get_string_size(_name_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0 > _name_l.custom_minimum_size.x:
			fs -= 1
		_name_l.add_theme_font_size_override("font_size", fs)
		_pts_l.text = (tr("%d PTS") % pts) if pts >= 0 else " "
		_q.visible = avatar == "" and n == ""
		_photo.modulate = Color(0.55, 0.5, 0.6) if _q.visible else Color.WHITE
		if avatar != "" and GameConfig.AVATARS.has(avatar):
			_photo.texture = GameConfig.avatar_tex(avatar)
		elif n != "":
			_photo.texture = null

	## Siguiente foto de la ruleta (nunca la misma dos veces seguidas).
	func roll() -> void:
		if not rolling or GameConfig.AVATARS.is_empty():
			return
		var id := String(GameConfig.AVATARS.pick_random())
		if id == _last and GameConfig.AVATARS.size() > 1:
			id = String(GameConfig.AVATARS[(GameConfig.AVATARS.find(id) + 1) % GameConfig.AVATARS.size()])
		_last = id
		_photo.texture = GameConfig.avatar_tex(id)

	func pop() -> void:
		pivot_offset = size * 0.5
		scale = Vector2.ONE * 1.18
		create_tween().tween_property(self, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## El "VS" con un destello que late.
class _Vs extends Control:
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var pts := PackedVector2Array()
		var k := 1.0 + 0.06 * sin(_t * 6.0)
		for i in 16:
			var a := TAU * float(i) / 16.0 + _t * 0.6
			pts.append(c + Vector2(cos(a), sin(a)) * r * k * (1.0 if i % 2 == 0 else 0.68))
		draw_colored_polygon(pts, UiKit.CORAL)
		pts.append(pts[0])
		draw_polyline(pts, UiKit.NAVY, 4.0, true)
		var f := UiKit.FONT
		var fs := 34
		var w := f.get_string_size("VS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := c + Vector2(-w * 0.5, fs * 0.36)
		draw_string_outline(f, base, "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, UiKit.NAVY)
		draw_string(f, base, "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
