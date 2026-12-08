extends Node3D
## Visor de objetos 3D para revisar modelos y shaders: Tazos (4 materiales) y bolsas BotoanaZ.
## Arrastra para girar el objeto, rueda/pellizco para acercar. Misma luz que la partida.

const ITEMS := [
	{"label": "PLASTICO", "kind": "tazo", "mat": "plastico"},
	{"label": "METAL", "kind": "tazo", "mat": "metal"},
	{"label": "HOLO", "kind": "tazo", "mat": "holografico"},
	{"label": "PELUCHE", "kind": "tazo", "mat": "peluche"},
	{"label": "CHILE", "kind": "bolsa", "flavor": "chile"},
	{"label": "QUESO", "kind": "bolsa", "flavor": "queso"},
]
const ROT_SPEED := 0.012
const ZOOM_MIN := 2.6
const ZOOM_MAX := 9.0

var _pivot: Node3D
var _object: Node3D
var _cam: Camera3D
var _index := 0
var _auto_spin := true
var _dist := 5.0
var _dragging := false
var _touches := {}
var _pinch_start := 0.0
var _name_label: Label
var _spin_btn: Button
var _item_btns: Array[Button] = []
var _ui_root: Control


func _ready() -> void:
	_build_world()
	_build_ui()
	_show_item(0)


func _build_world() -> void:
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.88, 0.86)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Misma luz que Main.tscn
	var sun := DirectionalLight3D.new()
	sun.transform = Transform3D(Basis(Vector3(0.866025, 0, -0.5), Vector3(-0.383022, 0.642788, -0.663414), Vector3(0.321394, 0.766044, 0.55667)), Vector3(0, 26, 0))
	sun.light_color = Color(1, 0.97, 0.92)
	sun.light_energy = 0.98
	add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	add_child(_cam)
	UiKit.add_gradient_background(_cam)
	_pivot = Node3D.new()
	_pivot.position = Vector3(0, 0.3, 0)
	add_child(_pivot)
	_update_camera()


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	layer.add_child(_ui_root)
	var m := GameConfig.get_safe_margins(get_viewport(), 16.0, 40.0, 16.0, 24.0)

	_name_label = UiKit.label("", 40, Color.WHITE, 10)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_name_label.offset_top = float(m["top"]) + 10.0
	_ui_root.add_child(_name_label)
	var hint := UiKit.label("Arrastra para girar", 20, UiKit.CREAM, 6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hint.offset_top = float(m["top"]) + 60.0
	_ui_root.add_child(hint)

	var bottom := VBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = float(m["left"])
	bottom.offset_right = -float(m["right"])
	bottom.offset_bottom = -float(m["bottom"])
	bottom.offset_top = -float(m["bottom"]) - 240.0
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ui_root.add_child(bottom)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	bottom.add_child(grid)
	for i in ITEMS.size():
		var b := UiKit.button(String(ITEMS[i]["label"]), UiKit.PANEL_SOLID, 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func() -> void: _show_item(idx))
		grid.add_child(b)
		_item_btns.append(b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	bottom.add_child(row)
	_spin_btn = UiKit.button("", UiKit.BLUE, 22)
	_spin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spin_btn.pressed.connect(func() -> void:
		_auto_spin = not _auto_spin
		_refresh_buttons())
	row.add_child(_spin_btn)
	var flip := UiKit.button("VOLTEAR", UiKit.CORAL, 22)
	flip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flip.pressed.connect(_flip)
	row.add_child(flip)
	var reset := UiKit.button("CENTRAR", UiKit.PANEL_SOLID, 22)
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.pressed.connect(func() -> void: _reset_view())
	row.add_child(reset)


func _show_item(i: int) -> void:
	_index = i
	if _object:
		_object.queue_free()
	var it: Dictionary = ITEMS[i]
	if it["kind"] == "tazo":
		var t := Tazo3D.new()
		t.setup("bombocha", String(it["mat"]))
		_object = t
		_name_label.text = "TAZO %s" % TazoDB.MATERIALS[it["mat"]]["name"]
	else:
		var bag := BotanaBag.new()
		bag.flavor = String(it["flavor"])
		bag.scale = Vector3.ONE * 1.6
		_object = bag
		_name_label.text = "BOLSA %s" % String(it["label"])
	_pivot.add_child(_object)
	_reset_view()
	_refresh_buttons()


func _reset_view() -> void:
	var is_tazo: bool = ITEMS[_index]["kind"] == "tazo"
	# Tazo de frente a la cámara (su cara mira a +Y en el modelo)
	_pivot.rotation = Vector3(deg_to_rad(70.0), 0.0, 0.0) if is_tazo else Vector3.ZERO
	_dist = 5.6 if is_tazo else 5.2
	_update_camera()


func _flip() -> void:
	var tw := create_tween()
	tw.tween_property(_pivot, "rotation:y", _pivot.rotation.y + PI, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _refresh_buttons() -> void:
	for i in _item_btns.size():
		UiKit.style_button(_item_btns[i], UiKit.YELLOW if i == _index else UiKit.PANEL_SOLID)
	_spin_btn.text = "GIRO: SI" if _auto_spin else "GIRO: NO"


func _update_camera() -> void:
	_cam.position = Vector3(0, 0.9, _dist)
	_cam.look_at(Vector3(0, 0.25, 0))


func _process(delta: float) -> void:
	if _auto_spin and not _dragging:
		_pivot.rotate_y(delta * 0.6)


func _is_on_ui(pos: Vector2) -> bool:
	for c in _item_btns + [_spin_btn]:
		if c.get_global_rect().grow(8).has_point(pos):
			return true
	var vp_h := get_viewport().get_visible_rect().size.y
	return pos.y > vp_h - 270.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touches[t.index] = t.position
			_dragging = _touches.size() == 1 and not _is_on_ui(t.position)
			if _touches.size() == 2:
				_pinch_start = _touch_spread()
		else:
			_touches.erase(t.index)
			if _touches.is_empty():
				_dragging = false
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touches[d.index] = d.position
		if _touches.size() == 2:
			var spread := _touch_spread()
			if _pinch_start > 1.0:
				_dist = clampf(_dist * _pinch_start / spread, ZOOM_MIN, ZOOM_MAX)
				_update_camera()
			_pinch_start = spread
		elif _dragging:
			# Girar sobre ejes de la cámara: horizontal = Y global, vertical = X de la cámara
			_pivot.rotate(Vector3.UP, d.relative.x * ROT_SPEED)
			_pivot.rotate(_cam.global_transform.basis.x, d.relative.y * ROT_SPEED)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = clampf(_dist * 0.9, ZOOM_MIN, ZOOM_MAX)
			_update_camera()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = clampf(_dist * 1.1, ZOOM_MIN, ZOOM_MAX)
			_update_camera()


func _touch_spread() -> float:
	var p: Array = _touches.values()
	return (p[0] as Vector2).distance_to(p[1] as Vector2) if p.size() >= 2 else 0.0
