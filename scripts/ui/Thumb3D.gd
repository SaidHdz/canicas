extends TextureRect
class_name Thumb3D
## Miniatura 3D con el sombreador plano. Bolsa: se dibuja una vez y se guarda en caché.
## Canica: SIEMPRE en vivo, girando (y las animadas se mueven); solo se dibuja mientras se ve.

static var _cache: Dictionary = {}

var _key := ""
var _kind := ""            # "bag" o "marble"
var _arg := ""             # tipo de bolsa o id de estilo
var _color := Color.WHITE
var _color2 := Color(0, 0, 0, 0)   # sin alfa: se usa el primario aclarado
var _live := false         # en vivo (todas las canicas): gira y no se congela en foto
var _px := 256.0
var _ball: Node3D = null

const ANIMATED_LOOKS := [23, 24, 25, 26, 27, 28]   # jarabe, fresas, mango, lumbre, pecera, fuego fatuo


static func bag(kind: String, px: float) -> Thumb3D:
	var t := Thumb3D.new()
	t._kind = "bag"
	t._arg = kind
	t._key = "bag:" + kind
	t._init_rect(px)
	return t


static func marble(style_id: String, col: Color, px: float, col2 := Color(0, 0, 0, 0)) -> Thumb3D:
	var t := Thumb3D.new()
	t._kind = "marble"
	t._arg = style_id
	t._color = col
	t._color2 = col2
	t._key = "marble:%s:%s:%s" % [style_id, col.to_html(), col2.to_html()]
	t._live = true
	t._init_rect(px)
	return t


## Efecto de disparo (tienda): canica vista desde arriba con su estela / su efecto, en vivo.
static func fx(fx_id: String, px: float) -> Thumb3D:
	var t := Thumb3D.new()
	t._kind = "fx"
	t._arg = fx_id
	t._color = Color(1.0, 0.45, 0.4)
	t._key = "fx:" + fx_id
	t._live = true
	t._init_rect(px)
	return t


## Un modelo .glb (p. ej. el tentáculo del paquete OMAKASE), quieto y en caché.
static func model(path: String, px: float) -> Thumb3D:
	var t := Thumb3D.new()
	t._kind = "model"
	t._arg = path
	t._key = "model:" + path
	t._init_rect(px)
	return t


## Igual que marble() (ya todas van en vivo); se queda por los que la llaman.
static func marble_live(style_id: String, col: Color, px: float) -> Thumb3D:
	return marble(style_id, col, px)


func _init_rect(px: float) -> void:
	_px = px
	custom_minimum_size = Vector2(px, px)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if _live:
		_render()
		return
	if _cache.has(_key):
		texture = _cache[_key]
		return
	_render()


func _render() -> void:
	var vp := SubViewport.new()
	# en vivo: del tamaño en que se ve (las chiquitas cuestan poco)
	var res := clampi(int(_px * 1.25), 96, 256) if _live else 256
	vp.size = Vector2i(res, res)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	if _kind == "bag":
		var b := BotanaBag.for_kind(_arg)
		b.rotation_degrees = Vector3(0, -18, 6)
		vp.add_child(b)
		cam.position = Vector3(0, 0.05, 3.0)
	elif _kind == "fx":
		_build_fx(vp, cam)
	elif _kind == "model":
		var ps := load(_arg) as PackedScene
		if ps:
			var n: Node3D = ps.instantiate()
			vp.add_child(n)
			var box := AABB()
			var first := true
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var bb: AABB = (mi as MeshInstance3D).get_aabb()
				box = bb if first else box.merge(bb)
				first = false
			n.rotation_degrees = Vector3(0, -25, 0)
			n.position = -box.get_center()
			cam.position = Vector3(0, 0, box.get_longest_axis_size() * 2.2)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, 30, 0)
		vp.add_child(sun)
	else:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		mi.mesh = sm
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://assets/shaders/marble_flat.gdshader")
		mat.set_shader_parameter("look", GameConfig.style_look(_arg))
		mat.set_shader_parameter("primary_color", _color)
		mat.set_shader_parameter("secondary_color", _color2 if _color2.a > 0.0 else _color.lightened(0.45))
		var ol := ShaderMaterial.new()
		ol.shader = preload("res://assets/shaders/toon_outline.gdshader")
		ol.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.10))
		ol.set_shader_parameter("outline_width", 0.06)
		mat.next_pass = ol
		mi.material_override = mat
		mi.rotation_degrees = Vector3(20, -30, 0)
		var deco := GameConfig.style_deco(_arg)
		mat.set_shader_parameter("eyes_3d", deco == "ojotes")
		if deco != "":
			mi.add_child(MarbleDeco.build(deco, 1.0, _color, _color2 if _color2.a > 0.0 else _color.lightened(0.45)))
			mi.rotation_degrees = Vector3(12, -18, 0)
			mi.scale = Vector3.ONE * 0.78   # con las púas no se sale del cuadrito
		vp.add_child(mi)
		cam.position = Vector3(0, 0, 4.6)
		if _live:
			if GameConfig.style_look(_arg) in ANIMATED_LOOKS:
				# un poco desde arriba (se ve el agua de la Pecera y la lumbre subiendo)
				cam.transform = Transform3D(Basis.looking_at(Vector3(0, -1.5, -4.2)), Vector3(0, 1.5, 4.2))
			_ball = mi
	if _live:
		# solo se dibuja mientras la miniatura está visible
		vp.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
		texture = vp.get_texture()
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp):
		return
	var img := vp.get_texture().get_image()
	var tex := ImageTexture.create_from_image(img)
	_cache[_key] = tex
	texture = tex
	vp.queue_free()


func _build_fx(vp: SubViewport, cam: Camera3D) -> void:
	# vista desde arriba; la canica va "hacia arriba" y la cola queda abajo (+Z)
	cam.transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), Vector3(0, 9.0, 0.6))
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.85
	sm.height = 1.7
	mi.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/marble_flat.gdshader")
	mat.set_shader_parameter("look", 0)
	mat.set_shader_parameter("primary_color", _color)
	mat.set_shader_parameter("secondary_color", _color.lightened(0.45))
	var ol := ShaderMaterial.new()
	ol.shader = preload("res://assets/shaders/toon_outline.gdshader")
	ol.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.10))
	ol.set_shader_parameter("outline_width", 0.06)
	mat.next_pass = ol
	mi.material_override = mat
	mi.position = Vector3(0, 0, -1.0)
	vp.add_child(mi)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60, -30, 0)
	vp.add_child(light)
	if ShotTrail.is_trail(_arg):
		var tr := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(2.9, 3.6)   # +Z local = hacia la cola (UV.y crece hacia atrás)
		tr.mesh = pm
		var tm := ShaderMaterial.new()
		tm.shader = ShotTrail.SHADER
		tm.set_shader_parameter("style", int(ShotTrail.STYLES[_arg]))
		tm.set_shader_parameter("seed", 4.0)
		tm.set_shader_parameter("tint", _color)
		tm.set_shader_parameter("life", 1.0)
		tr.material_override = tm
		tr.position = Vector3(0, -0.4, -1.0 + 1.8 - 0.25)
		vp.add_child(tr)
		var hd := ShotTrail.make_head(_arg, _color, 0.85)
		hd.position = mi.position
		vp.add_child(hd)
		(hd.material_override as ShaderMaterial).set_shader_parameter("life", 1.0)
	else:
		var lb := Label3D.new()
		lb.text = {"carga": "¡ZAS!", "comic": "¡PAM!"}.get(_arg, "¡ZAS!")
		lb.font = UiKit.FONT
		lb.font_size = 150
		lb.outline_size = 36
		lb.modulate = Color(1.0, 0.86, 0.2)
		lb.outline_modulate = Color(0.1, 0.05, 0.12)
		lb.rotation_degrees = Vector3(-90, 0, 0)
		lb.position = Vector3(0, 1.0, 1.3)
		lb.pixel_size = 0.01
		vp.add_child(lb)
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 1.15
		tor.outer_radius = 1.32
		ring.mesh = tor
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color(0.45, 0.95, 1.0) if _arg == "carga" else Color(1.0, 0.86, 0.2)
		ring.material_override = rm
		ring.position = mi.position
		vp.add_child(ring)
		_ring = ring


var _ring: Node3D = null


func _process(delta: float) -> void:
	if _ring:
		var k := fposmod(Time.get_ticks_msec() / 700.0, 1.0)
		_ring.scale = Vector3.ONE * lerpf(1.5, 0.75, k)
	if _ball:
		_ball.rotate_y(delta * 0.6)   # rueda despacito
