class_name Tomatazo
extends Control
## Tomatazo (burla): un tomate 3D sale de una tarjeta de perfil dando vueltas, vuela en arco (soltando
## gotitas), se aplasta contra la otra tarjeta y revienta: destello de golpe, pedazos y semillas que salen
## volando, gotitas que se quedan pegadas en la pantalla, el tallito que sale girando y el embarrado
## (shader) que escurre despacio. Solo se ve: no cambia nada del juego.

const INK := Color(0.07, 0.04, 0.10)
const RED := Color(0.90, 0.14, 0.10)
const RED_DK := Color(0.55, 0.05, 0.07)
const PULP := Color(1.0, 0.45, 0.32)
const LEAF := Color(0.30, 0.64, 0.22)
const FLY := 0.62           # vuelo
const SQUASH := 0.06        # se aplasta antes de reventar
const STAY := 2.8           # embarrado en pantalla
const OUT := 0.6            # se resbala y se borra
const VIEW := 220.0         # recuadro del tomate 3D
const SPLAT_SH := preload("res://assets/shaders/vfx/tomate_splat.gdshader")
const TOON := preload("res://assets/shaders/toon_object.gdshader")
const OUTLINE := preload("res://assets/shaders/toon_outline.gdshader")
const POOL := "TomatoPool"
const ICON_PX := 128

## Ícono del botón: el mismo tomate 3D retratado una vez (se arma en prewarm).
static var icon_tex: Texture2D = null

var _a := Vector2.ZERO
var _b := Vector2.ZERO
var _t := 0.0
var _target: Control = null
var _view: SubViewportContainer = null
var _model: Node3D = null
var _spin := Vector3.ZERO
var _splat: ColorRect = null
var _splat_mat: ShaderMaterial = null
var _fx: Fx = null
var _hit := false
var _trail: Array = []       # posiciones recientes (estela)


## from/to: centros de las tarjetas (pantalla). target: la tarjeta que recibe (se sacude).
static func throw(parent: Node, from: Vector2, to: Vector2, target: Control = null) -> Tomatazo:
	var t := Tomatazo.new()
	t._a = from
	t._b = to
	t._target = target
	parent.add_child(t)
	return t


## Arma el tomate 3D una vez escondido (compila shaders) para que el primer tomatazo no dé tirón.
static func prewarm(parent: Node) -> void:
	if parent.get_node_or_null(POOL) != null:
		return
	var v := _make_view()
	v.name = POOL
	v.position = Vector2(-2000, -2000)
	parent.add_child(v)
	(v.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	if icon_tex == null:
		_bake_icon(parent)


## Retrata el tomate 3D en un cuadrito y lo guarda como textura (para el botón de TOMATAZO).
static func _bake_icon(parent: Node) -> void:
	var v := _make_view()
	v.position = Vector2(-3000, -2000)
	v.size = Vector2(ICON_PX, ICON_PX)
	var vp := v.get_child(0) as SubViewport
	vp.msaa_3d = Viewport.MSAA_4X
	(vp.get_child(0) as Camera3D).position = Vector3(0, 0.05, 4.6)
	(v.get_meta("model") as Node3D).rotation = Vector3(0.55, 1.3, 0.3)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(v)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp):
		return
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	# viene con alfa premultiplicado: se regresa a normal para dibujarlo como ícono
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0 and c.a < 1.0:
				img.set_pixel(x, y, Color(c.r / c.a, c.g / c.a, c.b / c.a, c.a))
	img.generate_mipmaps()
	icon_tex = ImageTexture.create_from_image(img)
	v.queue_free()


static func _make_view() -> SubViewportContainer:
	var c := SubViewportContainer.new()
	c.stretch = true
	c.size = Vector2(VIEW, VIEW)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cm := CanvasItemMaterial.new()
	cm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	c.material = cm
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.size = Vector2i(int(VIEW), int(VIEW))
	vp.msaa_3d = Viewport.MSAA_2X
	c.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 0, 8.5)
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -40, 0)
	sun.light_energy = 2.6
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.92, 0.85)
	e.ambient_light_energy = 0.3
	env.environment = e
	vp.add_child(env)
	var model := _make_tomato()
	vp.add_child(model)
	c.set_meta("model", model)
	return c


static func _toon(col: Color, spec: float, outline_w: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("tint_color", col)
	m.set_shader_parameter("specular_size", spec)
	m.set_shader_parameter("rim_strength", 0.35)
	m.set_shader_parameter("ink_rim_darkness", 0.3)
	m.set_shader_parameter("shadow_tint", 0.42)
	if outline_w > 0.0:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("outline_color", INK)
		o.set_shader_parameter("outline_width", outline_w)
		m.next_pass = o
	return m


## Tomate de caricatura: esfera aplastada con gajos marcados y hundidito arriba, cáliz de 5 hojitas y tallo.
static func _make_tomato() -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 18
	var segs := 30
	var pts: Array = []
	for i in rings + 1:
		var th := PI * float(i) / float(rings)          # 0 arriba
		var row: Array = []
		for j in segs + 1:
			var ph := TAU * float(j) / float(segs)
			var lobe := 1.0 + 0.1 * pow(absf(cos(ph * 2.5)), 0.6) * pow(sin(th), 2.0) - 0.05
			var r := lobe
			var y := cos(th) * 0.8
			y -= 0.16 * exp(-th * th / 0.12)                # hundidito donde va el tallo
			row.append(Vector3(sin(th) * cos(ph) * r, y, sin(th) * sin(ph) * r))
		pts.append(row)
	for i in rings:
		for j in segs:
			var p00: Vector3 = pts[i][j]
			var p01: Vector3 = pts[i][j + 1]
			var p10: Vector3 = pts[i + 1][j]
			var p11: Vector3 = pts[i + 1][j + 1]
			for v in [p00, p10, p11, p00, p11, p01]:
				st.add_vertex(v)
	st.generate_normals()
	var body := MeshInstance3D.new()
	body.mesh = st.commit()
	body.material_override = _toon(RED, 0.07, 0.05)
	root.add_child(body)
	# cáliz: hojitas que salen del centro de arriba y caen hacia los lados
	var leaf_mat := _toon(LEAF, 0.0, 0.035)
	for k in 5:
		var ang := TAU * float(k) / 5.0 + 0.3
		var lf := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sm.radial_segments = 10
		sm.rings = 6
		lf.mesh = sm
		lf.material_override = leaf_mat
		lf.scale = Vector3(0.22, 0.07, 0.72)
		var piv := Node3D.new()
		piv.rotation = Vector3(0, -ang, 0)
		piv.position = Vector3(0, 0.66, 0)
		lf.position = Vector3(0, 0.02, 0.3)
		lf.rotation = Vector3(0.35, 0, 0)
		piv.add_child(lf)
		root.add_child(piv)
	var stem := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.08
	cm.height = 0.42
	cm.radial_segments = 8
	stem.mesh = cm
	stem.material_override = _toon(LEAF.darkened(0.15), 0.0, 0.03)
	stem.position = Vector3(0.03, 0.8, 0)
	stem.rotation = Vector3(0, 0, -0.35)
	root.add_child(stem)
	return root


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var pool := get_parent().get_node_or_null(POOL) as SubViewportContainer
	if pool:
		pool.reparent(self, false)
		pool.name = "Vista"
		_view = pool
	else:
		_view = _make_view()
		add_child(_view)
	(_view.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.pivot_offset = Vector2(VIEW, VIEW) * 0.5
	_model = _view.get_meta("model")
	_model.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	_spin = Vector3(randf_range(9.0, 13.0), randf_range(4.0, 7.0), randf_range(-6.0, 6.0))
	_fx = Fx.new()
	_fx.owner_t = self
	add_child(_fx)
	_place_view(0.0)


## Estela del vuelo (debajo del tomate): rastro rojo que se adelgaza.
func _draw() -> void:
	for i in range(1, _trail.size()):
		var a: Vector2 = _trail[i - 1]
		var b: Vector2 = _trail[i]
		var k := 1.0 - float(i) / float(_trail.size())
		draw_line(a, b, Color(INK, 0.8 * k), 16.0 * k + 3.0)
		draw_line(a, b, Color(RED, 0.9 * k), 16.0 * k)


func _path(k: float) -> Vector2:
	# arco: sube rápido y cae acelerando hacia la tarjeta
	var e := k * k * (3.0 - 2.0 * k) * 0.35 + k * 0.65
	return _a.lerp(_b, e) + Vector2(0, -sin(k * PI) * 210.0)


func _place_view(k: float) -> void:
	var p := _path(k)
	# sale de la tarjeta creciendo, se ve más grande en lo alto (más cerca)
	var s := (0.55 + 0.55 * sin(k * PI)) * clampf(k / 0.12, 0.2, 1.0)
	_view.scale = Vector2(s, s)
	_view.position = p - Vector2(VIEW, VIEW) * 0.5


func _process(delta: float) -> void:
	_t += delta
	if _t < FLY:
		var k := _t / FLY
		_model.rotation += _spin * delta
		_place_view(k)
		var p := _path(k)
		_trail.push_front(p)
		if _trail.size() > 4:
			_trail.pop_back()
		queue_redraw()
		# suelta gotitas en el vuelo
		if randf() < 0.35:
			_fx.drop(p + Vector2(randf_range(-10, 10), randf_range(-10, 10)), Vector2(randf_range(-60, 60), randf_range(-40, 80)), randf_range(2.5, 4.5), false)
	elif _t < FLY + SQUASH:
		# se aplasta contra la tarjeta
		var q := (_t - FLY) / SQUASH
		_view.scale = Vector2(1.05 + 0.6 * q, 1.05 - 0.6 * q)
		_view.position = _b - Vector2(VIEW, VIEW) * 0.5 * _view.scale
		if not _trail.is_empty():
			_trail.clear()
			queue_redraw()
	elif not _hit:
		_impact()
	if _hit and _splat_mat:
		var st := _t - FLY - SQUASH
		_splat_mat.set_shader_parameter("t", st)
		var out := clampf((st - STAY) / OUT, 0.0, 1.0)
		_splat_mat.set_shader_parameter("fade", 1.0 - out)
		_splat.position.y = _b.y - 170.0 + out * out * 40.0
		_fx.fade = 1.0 - out
		if out >= 1.0:
			_back_to_pool()
			queue_free()


## El tomate 3D se guarda para el siguiente (así no se vuelve a armar).
func _back_to_pool() -> void:
	var par := get_parent()
	if _view == null or not is_instance_valid(_view) or par == null or par.get_node_or_null(POOL) != null:
		return
	_view.reparent(par, false)
	_view.name = POOL
	_view.visible = true
	_view.scale = Vector2.ONE
	_view.position = Vector2(-2000, -2000)
	(_view.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED


func _impact() -> void:
	_hit = true
	_view.visible = false
	(_view.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	# el embarrado
	_splat = ColorRect.new()
	_splat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_splat.size = Vector2(340, 460)
	_splat.position = _b - Vector2(170, 170)
	_splat_mat = ShaderMaterial.new()
	_splat_mat.shader = SPLAT_SH
	_splat_mat.set_shader_parameter("seed", randf() * 10.0)
	var blobs := PackedVector4Array()
	blobs.append(Vector4(0, 0, 50, 0))
	for i in 3:
		var a := randf() * TAU
		var d := randf_range(26, 40)
		blobs.append(Vector4(cos(a) * d, sin(a) * d * 0.85, randf_range(22, 30), 0.02))
	for i in 7:
		var a := TAU * float(i) / 7.0 + randf_range(-0.3, 0.3)
		var d := randf_range(72, 125)
		blobs.append(Vector4(cos(a) * d, sin(a) * d * 0.85, randf_range(6, 15), 0.03 + d / 2600.0))
	_splat_mat.set_shader_parameter("blobs", blobs)
	_splat_mat.set_shader_parameter("n_blobs", blobs.size())
	var drips := PackedVector4Array()
	for i in 5:
		var x := randf_range(-48, 48)
		drips.append(Vector4(x, 30.0 + 18.0 * (1.0 - absf(x) / 48.0), randf_range(6, 11), randf_range(60, 150)))
	_splat_mat.set_shader_parameter("drips", drips)
	_splat_mat.set_shader_parameter("n_drips", drips.size())
	_splat.material = _splat_mat
	add_child(_splat)
	move_child(_fx, -1)
	_fx.burst(_b)
	# la tarjeta se sacude y se pone roja un instante
	if _target and is_instance_valid(_target):
		var base := _target.position
		var tw := _target.create_tween()
		tw.tween_property(_target, "position", base + Vector2(14, 6), 0.04)
		tw.tween_property(_target, "position", base + Vector2(-10, -3), 0.05)
		tw.tween_property(_target, "position", base + Vector2(5, 1), 0.05)
		tw.tween_property(_target, "position", base, 0.06)
		var m0 := _target.modulate
		var tc := _target.create_tween()
		tc.tween_property(_target, "modulate", Color(1.0, 0.55, 0.5), 0.05)
		tc.tween_property(_target, "modulate", m0, 0.35)


## Lo que va encima del embarrado: estela, destello del golpe, pedazos, gotitas, semillas y tallito.
class Fx extends Control:
	var owner_t: Tomatazo
	var trail: Array = []
	var fade := 1.0
	var _at := Vector2.ZERO
	var _parts: Array = []     # {kind, p, v, r, rot, w, life, stuck, poly}

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func drop(p: Vector2, v: Vector2, r: float, sticks: bool) -> void:
		_parts.append({"kind": "drop", "p": p, "v": v, "r": r, "life": 0.0, "stick_at": randf_range(0.18, 0.42) if sticks else 99.0, "stuck": false})

	func burst(at: Vector2) -> void:
		_at = at
		# pedazos de tomate (polígonos chuecos, unos con semilla)
		for i in 11:
			var a := randf() * TAU
			var sp := randf_range(320, 720)
			var poly := PackedVector2Array()
			var n := randi_range(5, 7)
			var rr := randf_range(7, 14)
			for k in n:
				var aa := TAU * float(k) / float(n)
				poly.append(Vector2(cos(aa), sin(aa)) * rr * randf_range(0.6, 1.1))
			_parts.append({"kind": "chunk", "p": at, "v": Vector2(cos(a), sin(a) * 0.8 - 0.35) * sp, "rot": randf() * TAU,
				"w": randf_range(-14, 14), "life": 0.0, "poly": poly, "seed": randf() < 0.5})
		# gotitas: unas se quedan pegadas en la pantalla
		for i in 26:
			var a := randf() * TAU
			var sp := randf_range(240, 820)
			drop(at, Vector2(cos(a), sin(a) * 0.85 - 0.2) * sp, randf_range(3.0, 7.5), randf() < 0.55)
		# semillas sueltas
		for i in 8:
			var a := randf() * TAU
			_parts.append({"kind": "seed", "p": at, "v": Vector2(cos(a), sin(a)) * randf_range(200, 460), "rot": randf() * TAU,
				"w": randf_range(-20, 20), "life": 0.0})
		# el tallito con sus hojas sale girando para arriba
		_parts.append({"kind": "calyx", "p": at + Vector2(0, -20), "v": Vector2(randf_range(-160, 160), -560), "rot": 0.0,
			"w": randf_range(12, 18) * (1 if randf() < 0.5 else -1), "life": 0.0})
		# pedacitos de cáscara
		for i in 3:
			var a := randf() * TAU
			_parts.append({"kind": "skin", "p": at, "v": Vector2(cos(a), sin(a)) * randf_range(260, 480), "rot": randf() * TAU,
				"w": randf_range(-16, 16), "life": 0.0})

	func _process(delta: float) -> void:
		for pt in _parts:
			pt["life"] = float(pt["life"]) + delta
			if pt.get("stuck", false):
				continue
			if float(pt["life"]) >= float(pt.get("stick_at", 99.0)):
				pt["stuck"] = true
				pt["r"] = float(pt["r"]) * 1.5   # se aplasta al pegarse
				continue
			var v: Vector2 = pt["v"]
			v.y += 1500.0 * delta
			v *= 1.0 - 1.2 * delta
			pt["v"] = v
			pt["p"] = (pt["p"] as Vector2) + v * delta
			if pt.has("rot"):
				pt["rot"] = float(pt["rot"]) + float(pt["w"]) * delta
		queue_redraw()

	func _draw() -> void:
		for pt in _parts:
			var life := float(pt["life"])
			var p: Vector2 = pt["p"]
			match String(pt["kind"]):
				"drop":
					var a := fade if pt["stuck"] else clampf(1.0 - (life - 0.7) / 0.3, 0.0, 1.0) * fade
					if a <= 0.0:
						continue
					var r := float(pt["r"])
					if pt["stuck"]:
						draw_circle(p, r + 2.5, Color(INK, a))
						draw_circle(p, r, Color(RED, a))
						draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.3, Color(1, 1, 1, 0.7 * a))
					else:
						var v: Vector2 = pt["v"]
						var tail := -v.normalized() * minf(v.length() * 0.025, r * 2.5)
						draw_line(p, p + tail, Color(INK, a), r * 2.0 + 4.0)
						draw_circle(p, r + 2.0, Color(INK, a))
						draw_line(p, p + tail, Color(RED, a), r * 2.0)
						draw_circle(p, r, Color(RED, a))
				"chunk":
					var a := clampf(1.0 - (life - 0.6) / 0.35, 0.0, 1.0)
					if a <= 0.0:
						continue
					var tr := Transform2D(float(pt["rot"]), p)
					var poly: PackedVector2Array = pt["poly"]
					var o := PackedVector2Array()
					var inn := PackedVector2Array()
					for v in poly:
						o.append(tr * (v * 1.35))
						inn.append(tr * v)
					draw_colored_polygon(o, Color(INK, a))
					draw_colored_polygon(inn, Color(RED, a))
					draw_circle(tr * Vector2(2, 2), 3.5, Color(PULP, a))
					if pt["seed"]:
						draw_circle(tr * Vector2(-2, -1), 2.2, Color(1.0, 0.86, 0.46, a))
				"seed":
					var a := clampf(1.0 - (life - 0.5) / 0.3, 0.0, 1.0)
					if a <= 0.0:
						continue
					draw_set_transform(p, float(pt["rot"]), Vector2(1.0, 0.6))
					draw_circle(Vector2.ZERO, 5.0, Color(INK, a))
					draw_circle(Vector2.ZERO, 3.5, Color(1.0, 0.88, 0.5, a))
					draw_set_transform(Vector2.ZERO)
				"skin":
					var a := clampf(1.0 - (life - 0.55) / 0.3, 0.0, 1.0)
					if a <= 0.0:
						continue
					var rot := float(pt["rot"])
					draw_arc(p, 14.0, rot, rot + 2.0, 10, Color(INK, a), 11.0)
					draw_arc(p, 14.0, rot + 0.08, rot + 1.92, 10, Color(RED, a), 6.0)
				"calyx":
					var a := clampf(1.0 - (life - 0.75) / 0.3, 0.0, 1.0)
					if a <= 0.0:
						continue
					var rot := float(pt["rot"])
					var pts := PackedVector2Array()
					for i in 10:
						var ang := TAU * float(i) / 10.0 + rot
						pts.append(p + Vector2(cos(ang), sin(ang)) * (18.0 if i % 2 == 0 else 6.0))
					var o := PackedVector2Array()
					for v in pts:
						o.append(p + (v - p) * 1.3)
					draw_colored_polygon(o, Color(INK, a))
					draw_colored_polygon(pts, Color(LEAF, a))
					draw_circle(p, 4.0, Color(LEAF.darkened(0.3), a))
