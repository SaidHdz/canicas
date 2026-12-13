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
## Envase CALCETÍN: tela afelpada acostada; las canicas van adentro (una capa) y se notan como bultos.
const SOCK_MESH := preload("res://assets/models/calcetin.obj")
const SOCK_WALLS := preload("res://assets/models/calcetin_muros.tres")   # silueta encogida + piso y techo
const SOCK_SH := preload("res://assets/shaders/calcetin.gdshader")
const SOCK_FUZZ := preload("res://assets/shaders/calcetin_pelusa.gdshader")
const SOCK_INK := preload("res://assets/shaders/calcetin_tinta.gdshader")
const SOCK_MR := 1.35                           # radio de canica en el calcetín (unidades del modelo)
const SOCK_MOUTH := Vector3(6.3, 8.6, 0.55)      # boca, un poquito adentro (modelo)
const SOCK_IN := Vector3(-0.316, -0.949, 0.0)   # de la boca hacia el fondo de la pierna
const SOCK_VIEW := 23.5                         # ancho que ve la cámara
const SOCK_HALF := 10.6                         # medio largo del calcetín sobre su eje
const SOCK_TILT := 28.0   # grados (en partida) para que la punta no tape la mesa
# Bote de papas BotoanaZ: cartón opaco con ventanita abajo (se ve lo de adentro) y tapa abierta
const CAN_MESH := preload("res://assets/models/bote_papas.obj")
const CAN_LID := preload("res://assets/models/bote_papas_tapa.obj")
const CAN_SH := preload("res://assets/shaders/bote_papas.gdshader")
const CAN_WIN := preload("res://assets/shaders/bote_ventana.gdshader")
const CAN_INK := preload("res://assets/shaders/bote_tinta.gdshader")
const CAN_LABEL := preload("res://assets/textures/bote_etiqueta.png")
const CAN_SCALE := 0.8
const BAG_MESH := preload("res://assets/models/bolsa_ziploc.obj")
const BAG_SH := preload("res://assets/shaders/bolsa_ziploc.gdshader")
const BAG_INK := preload("res://assets/shaders/bolsa_tinta.gdshader")
const BAG_LABEL := preload("res://assets/textures/bolsa_etiqueta.png")
const BAG_SCALE := 0.64
const BAG_TOP := 13.3     # boca de la bolsa sobre su eje (modelo)
const SOCK_FILL := [Vector3(-6.5, -6.6, 0.55), Vector3(-3.4, -6.9, 0.55), Vector3(-0.3, -6.6, 0.55),
	Vector3(3.0, -5.4, 0.55), Vector3(4.4, -2.2, 0.55), Vector3(5.2, 1.0, 0.55), Vector3(-8.2, -3.8, 0.55),
	Vector3(1.6, -3.4, 0.55)]

## "calcetin" arma el calcetín en lugar de la botella (ponlo antes de agregarlo al árbol).
var envase := "refresco"
var _mouth := MOUTH_X       # boca sobre el eje (cambia con el envase)
var _lid: Node3D = null     # bisagra de la tapa del bote de papas
var _can_floor: CollisionShape3D = null
var _lid_tw: Tween
var _bag: Node3D = null     # la bolsa ziploc (para que se aguade al entrar/salir canicas)
var _bag_tw: Tween
var _bag_mats: Array[ShaderMaterial] = []
var _sock: Node3D = null
var _sock_mats: Array[ShaderMaterial] = []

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
	for m in _sock_mats:
		m.set_shader_parameter("main_color", c)
	for rb in _marbles:
		if is_instance_valid(rb) and rb.has_meta("lump"):
			var lm := rb.get_meta("lump") as ShaderMaterial
			while lm:
				lm.set_shader_parameter("main_color", c)
				lm = lm.next_pass as ShaderMaterial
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
	if envase == "calcetin":
		_build_sock()
		return
	if envase == "papas":
		_build_can()
		return
	if envase == "ziploc":
		_build_bag()
		return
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


## La tapa del bote brinca, se abre y se vuelve a tapar (cuando entra o sale una canica).
func _pop_lid(hold := 0.32) -> void:
	if _lid == null:
		return
	if _lid_tw and _lid_tw.is_valid():
		_lid_tw.kill()
	# la bisagra va del lado que ve la cámara, para que al abrir se vea la cara de la tapa
	var cs := -1.0 if vertical and mouth_down else 1.0
	_lid.position = Vector3(0, 11.48, 3.3 * cs)
	(_lid.get_child(0) as Node3D).position = Vector3(0, 0.3, -3.3 * cs)
	_lid_tw = _lid.create_tween()
	_lid_tw.tween_property(_lid, "rotation_degrees:x", 80.0 * cs, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_lid_tw.parallel().tween_property(_lid, "position:y", 11.48 + 0.8, 0.08)
	_lid_tw.tween_interval(hold)
	_lid_tw.tween_property(_lid, "rotation_degrees:x", 0.0, 0.18).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_lid_tw.parallel().tween_property(_lid, "position:y", 11.48, 0.12)


## Bolsa ziploc acostada igual que la botella: plástico transparente (caras de atrás + de adelante,
## como el vidrio) y contorno solo en la silueta para no tapar lo de adentro.
func _build_bag() -> void:
	_mouth = (BAG_TOP - 1.4) * BAG_SCALE
	var bag := Node3D.new()
	_bottle = bag
	_root.add_child(bag)
	_orient()
	_bag = Node3D.new()
	_bag.scale = Vector3.ONE * BAG_SCALE
	bag.add_child(_bag)
	var back := MeshInstance3D.new()
	back.mesh = BAG_MESH
	var sh := Shader.new()
	sh.code = BAG_SH.code.replace("cull_back", "cull_disabled")
	var mb := ShaderMaterial.new()
	mb.shader = sh
	mb.set_shader_parameter("inner", true)
	mb.render_priority = -1
	back.material_override = mb
	_bag.add_child(back)
	_bag_mats.append(mb)
	var front := MeshInstance3D.new()
	front.mesh = BAG_MESH
	var mf := ShaderMaterial.new()
	mf.shader = BAG_SH
	mf.set_shader_parameter("label", BAG_LABEL)
	mf.render_priority = 1
	var ol := ShaderMaterial.new()
	ol.shader = BAG_INK
	ol.render_priority = 2
	mf.next_pass = ol
	front.material_override = mf
	_bag.add_child(front)
	_bag_mats.append(mf)
	_orient()
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BAG_MESH.create_trimesh_shape() as ConcavePolygonShape3D
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.2
	pm.friction = 0.7
	body.physics_material_override = pm
	_bag.add_child(body)
	var floor_b := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var wb := WorldBoundaryShape3D.new()
	wb.plane = Plane(Vector3.UP, -4.0)
	fs.shape = wb
	floor_b.add_child(fs)
	_root.add_child(floor_b)


## La bolsa se aguada y rebota (como plástico) cuando entra o sale una canica.
func _wobble_bag() -> void:
	if _bag == null:
		return
	if _bag_tw and _bag_tw.is_valid():
		_bag_tw.kill()
	_bag.scale = Vector3.ONE * BAG_SCALE
	_bag_tw = _bag.create_tween()
	_bag_tw.tween_property(_bag, "scale", Vector3(1.1, 0.92, 1.12) * BAG_SCALE, 0.07).set_ease(Tween.EASE_OUT)
	_bag_tw.tween_property(_bag, "scale", Vector3.ONE * BAG_SCALE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Bote de papas acostado igual que la botella (su eje Y pasa a ±X / ±Z con _orient).
func _build_can() -> void:
	_mouth = 11.48 * CAN_SCALE
	var can := Node3D.new()
	_bottle = can
	_root.add_child(can)
	_orient()
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * CAN_SCALE
	can.add_child(holder)
	var mat := ShaderMaterial.new()
	mat.shader = CAN_SH
	mat.set_shader_parameter("label", CAN_LABEL)
	var ol := ShaderMaterial.new()
	ol.shader = CAN_INK
	mat.next_pass = ol
	var mi := MeshInstance3D.new()
	mi.mesh = CAN_MESH
	mi.material_override = mat
	holder.add_child(mi)
	# plástico de la ventanita (encima de las canicas)
	var win := MeshInstance3D.new()
	win.mesh = CAN_MESH
	var wm := ShaderMaterial.new()
	wm.shader = CAN_WIN
	wm.render_priority = 1
	win.material_override = wm
	holder.add_child(win)
	# la tapa va puesta en la boca; se destapa de un brinco cuando entra o sale una canica (_pop_lid)
	var hinge := Node3D.new()
	hinge.position = Vector3(0, 11.48, -3.3)
	holder.add_child(hinge)
	_lid = hinge
	var lid := MeshInstance3D.new()
	lid.mesh = CAN_LID
	lid.position = Vector3(0, 0.3, 3.3)
	var lm := ShaderMaterial.new()
	lm.shader = CAN_SH
	lm.set_shader_parameter("is_lid", true)
	var lol := ShaderMaterial.new()
	lol.shader = OUTLINE
	lol.set_shader_parameter("outline_color", Color(0.09, 0.05, 0.11))
	lol.set_shader_parameter("outline_width", 0.07)
	lm.next_pass = lol
	lid.material_override = lm
	hinge.add_child(lid)
	# colisión con la forma real por dentro
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := CAN_MESH.create_trimesh_shape() as ConcavePolygonShape3D
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.3
	pm.friction = 0.6
	body.physics_material_override = pm
	# fondo falso: con el bote boca arriba la orilla de abajo tapaba las canicas del fondo (la cámara ve
	# de lado), así se juntan donde se ven por la ventanita. Boca abajo no hace falta (_orient lo apaga).
	var fb := CollisionShape3D.new()
	_can_floor = fb
	var bx := BoxShape3D.new()
	bx.size = Vector3(6.0, 4.0, 6.0)
	fb.shape = bx
	fb.position = Vector3(0, -10.54 + 2.0 + 0.4, 0)
	body.add_child(fb)
	holder.add_child(body)
	var floor_b := StaticBody3D.new()
	var fs := CollisionShape3D.new()
	var wb := WorldBoundaryShape3D.new()
	wb.plane = Plane(Vector3.UP, -4.0)
	fs.shape = wb
	floor_b.add_child(fs)
	_root.add_child(floor_b)


func _build_sock() -> void:
	_sock = Node3D.new()
	_root.add_child(_sock)
	var mi := MeshInstance3D.new()
	mi.mesh = SOCK_MESH
	var body := ShaderMaterial.new()
	body.shader = SOCK_SH
	var fuzz := ShaderMaterial.new()
	fuzz.shader = SOCK_FUZZ
	var ink := ShaderMaterial.new()
	ink.shader = SOCK_INK
	body.next_pass = fuzz
	fuzz.next_pass = ink
	_sock_mats = [body, fuzz, ink]
	for m in _sock_mats:
		m.set_shader_parameter("bump_r", SOCK_MR)
		m.set_shader_parameter("main_color", tint)
	mi.material_override = body
	_sock.add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = SOCK_WALLS
	sb.add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.15
	pm.friction = 0.8
	sb.physics_material_override = pm
	_sock.add_child(sb)
	_orient()


## Coloca el calcetín acostado (la tela hacia la cámara) con la boca hacia _axis() y pegado a la base.
func _place_sock() -> void:
	if _sock == null:
		return
	var ax := _axis()
	# eje X del modelo (el pie apunta a -X); con X × Y = arriba la tela queda viendo a la cámara
	var side := Vector3(0, 0, ax.x)
	if vertical:
		side = Vector3(-1, 0, 0) if mouth_down else Vector3(1, 0, 0)
	_sock.transform.basis = Basis(side, ax, Vector3.UP)
	if vertical:
		# girado para que la punta no se meta a la mesa (queda más paradito)
		_sock.transform.basis = _sock.transform.basis * Basis(Vector3(0, 0, 1), deg_to_rad(SOCK_TILT))
	var off := 0.0
	if vertical and size.x > 1.0:
		var z_half := SOCK_VIEW * size.y / size.x * 0.5 / 0.8
		off = maxf(z_half - SOCK_HALF - 1.2, 0.0)
	_sock.position = -ax * off


func _sock_world(p: Vector3) -> Vector3:
	return _sock.transform * p


## Material de bulto: la canica de adentro se pinta con la tela del calcetín (+ pelusa y tinta),
## así lo que sobresale parece la tela estirada encima de la canica.
func _lump_material() -> ShaderMaterial:
	var body := ShaderMaterial.new()
	body.shader = SOCK_SH
	var fuzz := ShaderMaterial.new()
	fuzz.shader = SOCK_FUZZ
	var ink := ShaderMaterial.new()
	ink.shader = SOCK_INK
	ink.set_shader_parameter("outline_width", 0.12)
	body.next_pass = fuzz
	fuzz.next_pass = ink
	for m in [body, fuzz, ink]:
		m.set_shader_parameter("lump", true)
		m.set_shader_parameter("main_color", tint)
		m.set_shader_parameter("sock_inv", Projection(_sock.global_transform.affine_inverse()))
	return body


## Borde de la boca en el modelo (igual que c_top_y del shader).
func _sock_top_y(x: float) -> float:
	return 10.38 + (x - 2.5) * (8.93 - 10.38) / (10.5 - 2.5)


func _process(_delta: float) -> void:
	if _sock == null or _sock_mats.is_empty():
		return
	var inv := _sock.global_transform.affine_inverse()
	var pinv := Projection(inv)
	var b := PackedVector4Array()
	for m in _marbles:
		if not is_instance_valid(m):
			continue
		var lp := inv * m.global_position
		var inside := lp.y < _sock_top_y(lp.x) - 0.6 and not m.freeze
		var mi := m.get_node_or_null("look") as MeshInstance3D
		if mi:
			var want: Material = m.get_meta("lump") if inside else m.get_meta("marble")
			if mi.material_override != want:
				mi.material_override = want
			if inside:
				var lm := want as ShaderMaterial
				while lm:
					lm.set_shader_parameter("sock_inv", pinv)
					lm = lm.next_pass as ShaderMaterial
		if inside and b.size() < 8:
			b.append(Vector4(lp.x, lp.y, lp.z, 1.0))
	while b.size() < 8:
		b.append(Vector4.ZERO)
	# sombra de cada bulto hacia abajo-derecha de la pantalla (contrario a la luz), en ejes del modelo
	var off := Vector3(0.55, 0, 0.75)
	var bs := _sock.global_transform.basis
	var so := Vector2(off.dot(bs.x.normalized()), off.dot(bs.y.normalized()))
	for sm in _sock_mats:
		sm.set_shader_parameter("bumps", b)
		sm.set_shader_parameter("shadow_off", so)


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
		_place_sock()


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
		if _sock:
			_cam.keep_aspect = Camera3D.KEEP_WIDTH
			_cam.size = SOCK_VIEW
			# el calcetín va pegado a la base, lejos del centro: cámara más atrás para que no lo corte
			_cam.position = Vector3(0, 16, 12) * 5.0
			_cam.far = 400.0
		if _bag:
			# la bolsa es ancha: se encuadra por lo ancho (su espacio en partida es más bajito)
			_cam.keep_aspect = Camera3D.KEEP_WIDTH
			_cam.size = 10.8
	if _can_floor:
		_can_floor.disabled = vertical and mouth_down
	for m in _bag_mats:
		m.set_shader_parameter("front_sign", -1.0 if vertical and mouth_down else 1.0)
	_place_sock()
	_refresh()


## Llena la botella al instante con n canicas ya acomodadas.
func fill(n: int, col: Color) -> void:
	color = col
	if _sock:
		for i in range(n):
			_spawn(_sock_world(SOCK_FILL[i % SOCK_FILL.size()]), Vector3.ZERO)
		_refresh()
		return
	if _bag:
		for i in range(n):
			var along := -_axis() * (6.4 - float(i / 3) * 1.6)
			_spawn(along + _side() * (float(i % 3) - 1.0) * 1.7 + Vector3(0, -0.5, 0), Vector3.ZERO)
		_refresh()
		return
	if envase == "papas":
		var base := 4.0 if _can_floor and not _can_floor.disabled else 7.2
		for i in range(n):
			var along := -_axis() * (base - float(i % 3) * 1.7)
			_spawn(along + Vector3(0, -1.0 + float(i / 3) * 1.6, 0) + _side() * randf_range(-0.5, 0.5), Vector3.ZERO)
		_refresh()
		return
	for i in range(n):
		var along := -_axis() * (7.5 - float(i % 6) * 1.75)
		var y := -1.6 + float(i / 6) * 1.65
		_spawn(along + Vector3(0, y, 0) + _side() * randf_range(-0.6, 0.6), Vector3.ZERO)
	_refresh()


## Una canica entra por la boca y rueda hasta el fondo.
func add_marble(col: Color) -> void:
	color = col
	if _sock:
		var vin := _sock.transform.basis * SOCK_IN
		_spawn(_sock_world(SOCK_MOUTH), vin * 24.0 + _sock.transform.basis.x * randf_range(-2.0, 2.0))
	else:
		_pop_lid()
		_wobble_bag()
		var p := _axis() * (_mouth - 0.6)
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
	var out := _axis() * (_mouth + 3.0) + Vector3(0, 1.0, 0)
	if _sock:
		var mouth := _sock_world(SOCK_MOUTH)
		_marbles.sort_custom(func(a: RigidBody3D, b: RigidBody3D) -> bool: return a.position.distance_to(mouth) < b.position.distance_to(mouth))
		out = _sock_world(SOCK_MOUTH - SOCK_IN * 6.0) + Vector3(0, 1.5, 0)
	else:
		_marbles.sort_custom(func(a: RigidBody3D, b: RigidBody3D) -> bool: return a.position.dot(ax) > b.position.dot(ax))
	_pop_lid(0.2)
	_wobble_bag()
	var m: RigidBody3D = _marbles.pop_front()
	m.freeze = true
	m.collision_layer = 0
	var tw := m.create_tween()
	tw.tween_property(m, "position", out, 0.16).set_ease(Tween.EASE_IN)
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
	if _sock and _cam and _vp and _vp.size.x > 0:
		var sp := _cam.unproject_position(_sock_world(SOCK_MOUTH - SOCK_IN * 2.0))
		return r.position + sp * r.size / Vector2(_vp.size)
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
	var mr := SOCK_MR if _sock else MR
	var sp := SphereShape3D.new()
	sp.radius = mr
	cs.shape = sp
	rb.add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = mr
	sm.height = mr * 2.0
	mi.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = MARBLE_SH
	mat.set_shader_parameter("look", 0)
	mat.set_shader_parameter("primary_color", color)
	mat.set_shader_parameter("secondary_color", color.lightened(0.4))
	var ol := ShaderMaterial.new()
	ol.shader = OUTLINE
	ol.set_shader_parameter("outline_color", Color(0.09, 0.05, 0.11))
	ol.set_shader_parameter("outline_width", 0.08 * mr / MR)
	mat.next_pass = ol
	mi.material_override = mat
	mi.name = "look"
	if _sock:
		rb.set_meta("marble", mat)
		rb.set_meta("lump", _lump_material())
	rb.add_child(mi)
	rb.position = p
	rb.linear_velocity = v
	_root.add_child(rb)
	_marbles.append(rb)
