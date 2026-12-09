extends SubViewportContainer
class_name BottleView
## Botella de refresco acostada (vidrio con sombreador cómic) donde se juntan tus canicas.
## Tiene su propio mundo con física: las canicas que metes entran por la boca y ruedan adentro;
## al empezar la partida salen de aquí.

const BOTTLE_MESH := preload("res://assets/models/botella.obj")
const GLASS := preload("res://assets/shaders/glass_bottle.gdshader")
const MARBLE_SH := preload("res://assets/shaders/marble_flat.gdshader")
const OUTLINE := preload("res://assets/shaders/toon_outline.gdshader")
const MR := 0.8             # radio de canica dentro de la botella
const MOUTH_X := 10.7       # boca de la botella sobre el eje X (antes de voltearla)

var mouth_right := true:    # hacia dónde apunta la boca en pantalla
	set(v):
		mouth_right = v
		_orient()
## Parada (vertical en pantalla). mouth_down: la boca apunta hacia abajo.
var vertical := false:
	set(v):
		vertical = v
		_orient()
var mouth_down := true:
	set(v):
		mouth_down = v
		_orient()
var _cam: Camera3D
var tint := Color(0.66, 0.97, 0.82)   # color del vidrio (ENVASES)
var _front_mat: ShaderMaterial
var _back_mat: ShaderMaterial


func set_tint(c: Color) -> void:
	tint = c
	if _front_mat:
		_front_mat.set_shader_parameter("tint", c)
	if _back_mat:
		_back_mat.set_shader_parameter("tint", c)
var _bottle: Node3D
var color := Color.WHITE
var _vp: SubViewport
var _root: Node3D
var _marbles: Array[RigidBody3D] = []
var max_count := 5            # para el contador "3/5"
var _count_lbl: Label




func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.physics_object_picking = false
	add_child(_vp)
	_count_lbl = UiKit.label("0/5", 26, Color.WHITE, 8)
	_count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_count_lbl)
	_root = Node3D.new()
	_vp.add_child(_root)
	var cam := Camera3D.new()
	_cam = cam
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = 23.0
	cam.position = Vector3(0, 16, 12)
	_root.add_child(cam)
	cam.look_at(Vector3.ZERO)
	# botella acostada: su eje Y (cuello) pasa a ±X
	var bottle := Node3D.new()
	_bottle = bottle
	_root.add_child(bottle)
	_orient()
	var back := MeshInstance3D.new()
	back.mesh = BOTTLE_MESH
	var mb := ShaderMaterial.new()
	mb.shader = GLASS
	mb.set_shader_parameter("inner", true)
	mb.render_priority = -1
	back.material_override = mb
	# caras de atrás: misma malla volteada
	var mb_shader_cull := ShaderMaterial.new()
	bottle.add_child(back)
	_back_mat = _cull_front(mb)
	_back_mat.set_shader_parameter("tint", tint)
	back.material_override = _back_mat
	var front := MeshInstance3D.new()
	front.mesh = BOTTLE_MESH
	var mf := ShaderMaterial.new()
	mf.shader = GLASS
	mf.render_priority = 1
	mf.set_shader_parameter("body_alpha", 0.22)
	mf.set_shader_parameter("tint", tint)
	_front_mat = mf
	front.material_override = mf
	bottle.add_child(front)
	# colisión con la forma real (por dentro)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BOTTLE_MESH.create_trimesh_shape() as ConcavePolygonShape3D
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35
	pm.friction = 0.6
	body.physics_material_override = pm
	bottle.add_child(body)
	# suelo invisible por si algo se escapa
	var floor_b := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var wb := WorldBoundaryShape3D.new()
	wb.plane = Plane(Vector3.UP, -4.0)
	fs.shape = wb
	floor_b.add_child(fs)
	_root.add_child(floor_b)


## La pasada de atrás usa el mismo vidrio pero dibuja las caras interiores.
func _cull_front(m: ShaderMaterial) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GLASS.code.replace("cull_back", "cull_front")
	var out := ShaderMaterial.new()
	out.shader = sh
	out.set_shader_parameter("inner", true)
	out.render_priority = -1
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_count()


func _layout_count() -> void:
	if _count_lbl == null:
		return
	# contador en la base de la botella (lado contrario a la boca), sobre el fondo
	if vertical:
		# en la base (lado contrario a la boca), centrado
		_count_lbl.size = Vector2(size.x, 40)
		_count_lbl.position = Vector2(0, -34.0 if mouth_down else size.y - 6.0)
		_count_lbl.add_theme_font_size_override("font_size", 26)
		return
	_count_lbl.size = Vector2(size.y * 0.9, size.y * 0.5)
	var x := size.x * 0.04 if mouth_right else size.x * 0.96 - _count_lbl.size.x
	_count_lbl.position = Vector2(x, size.y - _count_lbl.size.y * 0.85)
	_count_lbl.add_theme_font_size_override("font_size", int(clampf(size.y * 0.3, 18, 30)))


func _refresh() -> void:
	if _count_lbl:
		_count_lbl.text = "%d/%d" % [_marbles.size(), max_count]
		_layout_count()


func _dir() -> float:
	return 1.0 if mouth_right else -1.0


## Eje (en el mundo de la botella) hacia donde apunta la boca. +Z = abajo en pantalla.
func _axis() -> Vector3:
	if vertical:
		return Vector3(0, 0, 1.0 if mouth_down else -1.0)
	return Vector3(_dir(), 0, 0)


## Eje horizontal perpendicular (para repartir las canicas a lo ancho).
func _side() -> Vector3:
	return Vector3(1, 0, 0) if vertical else Vector3(0, 0, 1)


func _orient() -> void:
	if _bottle:
		if vertical:
			_bottle.rotation_degrees = Vector3(90 if mouth_down else -90, 0, 0)
		else:
			_bottle.rotation_degrees = Vector3(0, 0, -90 if mouth_right else 90)
	if _cam:
		_cam.keep_aspect = Camera3D.KEEP_HEIGHT if vertical else Camera3D.KEEP_WIDTH
		_cam.size = 21.0 if vertical else 23.0
	_refresh()


## Llena la botella al instante con n canicas ya acomodadas.
func fill(n: int, col: Color) -> void:
	color = col
	for i in range(n):
		var along := -_axis() * (7.5 - float(i % 6) * 1.75)
		var y := -1.6 + float(i / 6) * 1.65
		_spawn(along + Vector3(0, y, 0) + _side() * randf_range(-0.6, 0.6), Vector3.ZERO)
	_refresh()


## Una canica entra por la boca y rueda hasta el fondo.
func add_marble(col: Color) -> void:
	color = col
	var p := _axis() * (MOUTH_X - 0.6)
	_spawn(p, -_axis() * 16.0 + _side() * randf_range(-0.5, 0.5))
	_refresh()
	if _count_lbl:
		_count_lbl.pivot_offset = _count_lbl.size * 0.5
		var tc := _count_lbl.create_tween()
		tc.tween_property(_count_lbl, "scale", Vector2(1.5, 1.5), 0.08).set_delay(0.15)
		tc.tween_property(_count_lbl, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw := create_tween()
	pivot_offset = size * 0.5
	tw.tween_property(self, "scale", Vector2(1.12, 0.9), 0.06).set_delay(0.12)
	tw.tween_property(self, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Saca la canica más cercana a la boca (sale disparada y desaparece). false si está vacía.
func take_marble() -> bool:
	if _marbles.is_empty():
		return false
	var ax := _axis()
	_marbles.sort_custom(func(a: RigidBody3D, b: RigidBody3D) -> bool: return a.position.dot(ax) > b.position.dot(ax))
	var m: RigidBody3D = _marbles.pop_front()
	m.freeze = true
	m.collision_layer = 0
	var tw := m.create_tween()
	tw.tween_property(m, "position", _axis() * (MOUTH_X + 3.0) + Vector3(0, 1.0, 0), 0.16).set_ease(Tween.EASE_IN)
	tw.tween_callback(m.queue_free)
	_refresh()
	return true


func clear() -> void:
	for m in _marbles:
		if is_instance_valid(m):
			m.queue_free()
	_marbles.clear()
	_refresh()


func count() -> int:
	return _marbles.size()


## Punto de la boca en pantalla (coordenadas globales del HUD).
func mouth_screen_pos() -> Vector2:
	var r := get_global_rect()
	if vertical:
		return Vector2(r.get_center().x, r.end.y - r.size.y * 0.08 if mouth_down else r.position.y + r.size.y * 0.08)
	return Vector2(r.end.x - r.size.x * 0.08 if mouth_right else r.position.x + r.size.x * 0.08, r.get_center().y)


func _spawn(p: Vector3, v: Vector3) -> void:
	var rb := RigidBody3D.new()
	rb.mass = 1.0
	rb.linear_damp = 0.6
	rb.angular_damp = 0.8
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.3
	pm.friction = 0.5
	rb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = MR
	cs.shape = sp
	rb.add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = MR
	sm.height = MR * 2.0
	mi.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = MARBLE_SH
	mat.set_shader_parameter("look", 0)
	mat.set_shader_parameter("primary_color", color)
	mat.set_shader_parameter("secondary_color", color.lightened(0.4))
	var ol := ShaderMaterial.new()
	ol.shader = OUTLINE
	ol.set_shader_parameter("outline_color", Color(0.09, 0.05, 0.11))
	ol.set_shader_parameter("outline_width", 0.08)
	mat.next_pass = ol
	mi.material_override = mat
	rb.add_child(mi)
	rb.position = p
	rb.linear_velocity = v
	_root.add_child(rb)
	_marbles.append(rb)
