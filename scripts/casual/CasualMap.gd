extends Control
class_name CasualMap
## Mapa vertical de niveles del modo Casual (el 1 abajo, sube hacia arriba), con estrellas.

const VISIBLE_AHEAD := 12
const NODE_SIZE := 118.0
const ROW_H := 190.0

var _scroll: ScrollContainer
var _path: Control


func _ready() -> void:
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
	var tot := UiKit.label("%d ESTRELLAS" % total, 22, Color.WHITE, 7)
	tot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(tot)

	_scroll = ScrollContainer.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.offset_top = 136
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)

	var count := GameConfig.casual_unlocked + VISIBLE_AHEAD
	_path = PathCanvas.new()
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
		var lvl := n
		b.pressed.connect(func() -> void: _play(lvl, b))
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
