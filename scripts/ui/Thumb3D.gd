extends TextureRect
class_name Thumb3D
## Miniatura 3D (bolsa o canica) dibujada una vez con el sombreador plano y guardada en caché.

static var _cache: Dictionary = {}

var _key := ""
var _kind := ""            # "bag" o "marble"
var _arg := ""             # tipo de bolsa o id de estilo
var _color := Color.WHITE
var _color2 := Color(0, 0, 0, 0)   # sin alfa: se usa el primario aclarado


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
	t._init_rect(px)
	return t


func _init_rect(px: float) -> void:
	custom_minimum_size = Vector2(px, px)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if _cache.has(_key):
		texture = _cache[_key]
		return
	_render()


func _render() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 256)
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
		vp.add_child(mi)
		cam.position = Vector3(0, 0, 4.6)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp):
		return
	var img := vp.get_texture().get_image()
	var tex := ImageTexture.create_from_image(img)
	_cache[_key] = tex
	texture = tex
	vp.queue_free()
