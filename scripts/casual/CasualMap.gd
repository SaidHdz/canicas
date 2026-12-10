extends Control
class_name CasualMap
## Mapa vertical de niveles del modo Casual (el 1 abajo, sube hacia arriba), con estrellas.

const VISIBLE_AHEAD := 12
const NODE_SIZE := 118.0
const ROW_H := 190.0

var _scroll: ScrollContainer
var _path: Control
var _dragging := false
var _drag_dist := 0.0
var _vel := 0.0


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.18, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 20; top.offset_right = -20; top.offset_top = 34; top.offset_bottom = 120
	top.add_theme_constant_override("separation", 16)
	add_child(top)
	var back := UiKit.button("<", UiKit.BLUE, 32, 80)
	back.custom_minimum_size = Vector2(88, 80)
	back.pressed.connect(queue_free)
	top.add_child(back)
	var title := UiKit.label("MODO CARRERA", 40, UiKit.YELLOW, 10)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(title)
	var total := 0
	for k in GameConfig.casual_stars:
		total += int(GameConfig.casual_stars[k])
	var tot := UiKit.label(tr("%d ESTRELLAS") % total, 22, Color.WHITE, 7)
	tot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(tot)

	_scroll = ScrollContainer.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.offset_top = 136
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 100000  # el arrastre lo hace _input (si no, contaría doble)
	add_child(_scroll)

	var count := GameConfig.casual_unlocked + VISIBLE_AHEAD
	_path = PathCanvas.new()
	_path.mouse_filter = Control.MOUSE_FILTER_PASS
	_path.custom_minimum_size = Vector2(0, count * ROW_H + 160)
	_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_path)
	_build_nodes.call_deferred(count)


func _node_pos(n: int, count: int, w: float) -> Vector2:
	# zigzag suave; el nivel 1 hasta abajo
	var x := w * 0.5 + sin(float(n) * 1.15) * w * 0.27
	var y := float(count - n) * ROW_H + 90.0
	return Vector2(x, y)


func _build_nodes(count: int) -> void:
	var w := _path.size.x
	var pts := PackedVector2Array()
	for n in range(1, count + 1):
		var c := _node_pos(n, count, w)
		pts.append(c)
		var unlocked := n <= GameConfig.casual_unlocked
		var st := int(GameConfig.casual_stars.get(n, 0))
		var col := UiKit.GREEN if st > 0 else (UiKit.YELLOW if unlocked else UiKit.GREY)
		var b := UiKit.button(str(n), col, 40, NODE_SIZE)
		b.custom_minimum_size = Vector2(NODE_SIZE, NODE_SIZE)
		b.size = Vector2(NODE_SIZE, NODE_SIZE)
		b.position = c - Vector2(NODE_SIZE, NODE_SIZE) * 0.5
		b.disabled = not unlocked
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		var lvl := n
		b.pressed.connect(func() -> void:
			if _drag_dist < 14.0:
				_play(lvl, b))
		_path.add_child(b)
		if unlocked:
			var sr := StarRow.new(30.0)
			sr.stars = st
			sr.size = sr.custom_minimum_size
			sr.position = c + Vector2(-sr.size.x * 0.5, NODE_SIZE * 0.5 + 2.0)
			_path.add_child(sr)
		if n == GameConfig.casual_unlocked:
			var tag := UiKit.label("¡JUEGA!", 22, UiKit.YELLOW, 7)
			tag.position = c + Vector2(NODE_SIZE * 0.5 + 8.0, -16.0)
			_path.add_child(tag)
	(_path as PathCanvas).points = pts
	_path.queue_redraw()
	# baja al nivel actual
	await get_tree().process_frame
	var cur := _node_pos(GameConfig.casual_unlocked, count, w)
	_scroll.scroll_vertical = int(cur.y - _scroll.size.y * 0.6)


## Deslizar el mapa con el dedo (o el mouse). Los botones dejan pasar el toque; si te moviste
## más de 14 px cuenta como arrastre y no abre el nivel. Sigue resbalando tantito al soltar.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# solo eventos de toque: el mouse ya se convierte en toque (emulate_touch_from_mouse)
	if event is InputEventScreenTouch:
		if event.pressed:
			_dragging = true
			_drag_dist = 0.0
			_vel = 0.0
		else:
			_dragging = false
	elif event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scroll.scroll_vertical -= 90
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll.scroll_vertical += 90
	elif _dragging and event is InputEventScreenDrag:
		var dy: float = event.relative.y
		_drag_dist += absf(dy)
		_scroll.scroll_vertical -= int(dy)
		_vel = -dy * 60.0


func _process(delta: float) -> void:
	if _dragging or absf(_vel) < 5.0:
		return
	_scroll.scroll_vertical += int(_vel * delta)
	_vel = move_toward(_vel, 0.0, 2600.0 * delta)


func _play(n: int, b: Button) -> void:
	UiKit.press_pop(b)
	GameConfig.casual_level = n
	get_tree().change_scene_to_file("res://scenes/Casual.tscn")


class PathCanvas extends Control:
	var points := PackedVector2Array()

	func _draw() -> void:
		# camino de puntitos entre niveles
		for i in range(points.size() - 1):
			var a := points[i]
			var b := points[i + 1]
			var L := a.distance_to(b)
			var k := 70.0
			while k < L - 70.0:
				var p := a.lerp(b, k / L)
				draw_circle(p, 9.0, UiBox.INK)
				draw_circle(p, 6.0, Color(1, 1, 1, 0.75))
				k += 26.0
