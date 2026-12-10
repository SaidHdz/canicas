extends Control
class_name TazoViewer
## Visor 3D del Tazo a pantalla completa: lo giras con el dedo (con inercia), doble toque lo
## endereza y, si lo sueltas un rato, da vueltas solito despacio.

const DRAG_K := 0.011
const BG_SHADER := preload("res://assets/shaders/viewer_bg.gdshader")
const BASE := Basis(Vector3.RIGHT, PI * 0.5)    # la cara (+Y local) viendo a la cámara

var _id := ""
var _tazo: Tazo3D
var _yaw := 0.0
var _pitch := 0.0
var _vel := Vector2.ZERO
var _dragging := false
var _idle := 0.0
var _s := 0.3
var _last_press := -10.0
var _col := Color.WHITE


static func open(parent: Control, id: String) -> TazoViewer:
	var v := TazoViewer.new()
	v._id = id
	parent.add_child(v)
	return v


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var mat_id := GameConfig.get_tazo_material(_id)
	var mat: Dictionary = TazoDB.MATERIALS[mat_id]
	_col = UiKit.RARITY_COLORS.get(String(mat["rarity"]), UiKit.GREY)

	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bm := ShaderMaterial.new()
	bm.shader = BG_SHADER
	bm.set_shader_parameter("tint", Color(_col.darkened(0.85), 0.72))
	bm.set_shader_parameter("glow_col", _col.lightened(0.2))
	bg.material = bm
	bg.resized.connect(func() -> void: bm.set_shader_parameter("aspect", bg.size.x / maxf(1.0, bg.size.y)))
	add_child(bg)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.96, 0.92)
	e.ambient_light_energy = 0.6
	env.environment = e
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
	key.light_energy = 1.05
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20.0, 160.0, 0.0)
	rim.light_energy = 0.6
	rim.light_color = _col.lightened(0.4)
	vp.add_child(rim)
	_tazo = Tazo3D.new()
	_tazo.setup(_id, mat_id)
	vp.add_child(_tazo)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.position = Vector3(0.0, 0.0, 6.6)
	vp.add_child(cam)

	# arriba: nombre y rareza
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 150
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var n := UiKit.label(TazoDB.get_display_name(_id), 48, Color.WHITE, 12)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(n)
	var tags := HBoxContainer.new()
	tags.alignment = BoxContainer.ALIGNMENT_CENTER
	tags.add_theme_constant_override("separation", 8)
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(tags)
	tags.add_child(UiKit.tag("%s · %s" % [tr(String(mat["name"])), tr(String(DeckScreen.RARITY_LABEL.get(String(mat["rarity"]), "")))], _col, 20))
	tags.add_child(UiKit.tag(tr("NIVEL %d") % GameConfig.get_tazo_level(_id), UiKit.BLUE, 20))

	# abajo: pista y cerrar
	var bot := VBoxContainer.new()
	bot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bot.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bot.offset_left = 60; bot.offset_right = -60; bot.offset_bottom = -60
	bot.add_theme_constant_override("separation", 14)
	add_child(bot)
	var hint := UiKit.label("DESLIZA PARA GIRARLO · DOBLE TOQUE LO ENDEREZA", 18, UiKit.CREAM, 5)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bot.add_child(hint)
	var cl := UiKit.button("CERRAR", UiKit.PANEL_SOLID, 26, 76)
	cl.pressed.connect(close)
	bot.add_child(cl)

	_apply()
	modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, 0.15)
	tw.tween_property(self, "_s", 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_yaw = -1.2
	tw.tween_property(self, "_yaw", 0.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func close() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)


# Solo eventos de ratón: el toque llega emulado como ratón (y viceversa), así no se cuenta doble.
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		_dragging = mb.pressed
		if mb.pressed:
			_vel = Vector2.ZERO
			var now := Time.get_ticks_msec() / 1000.0
			if now - _last_press < 0.3:
				_straighten()
			_last_press = now
		_idle = 0.0
	elif e is InputEventMouseMotion and _dragging:
		var rel := (e as InputEventMouseMotion).relative * DRAG_K
		_yaw += rel.x
		_pitch += rel.y
		_vel = _vel.lerp(rel, 0.5)
		_idle = 0.0


func _straighten() -> void:
	var tw := create_tween().set_parallel()
	var target := roundf(_yaw / TAU) * TAU
	tw.tween_property(self, "_yaw", target, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "_pitch", 0.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _tazo == null:
		return
	if not _dragging:
		_yaw += _vel.x
		_pitch += _vel.y
		_vel *= pow(0.03, delta)
		_idle += delta
		if _idle > 1.5 and _vel.length() < 0.003:
			_yaw += delta * 0.7
			_pitch = lerpf(_pitch, 0.0, delta * 1.5)
	_pitch = clampf(_pitch, -1.35, 1.35)
	_apply()


func _apply() -> void:
	_tazo.basis = (Basis.from_euler(Vector3(_pitch, _yaw, 0.0)) * BASE).scaled(Vector3.ONE * _s)
