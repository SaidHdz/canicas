extends RefCounted
class_name Icon3D
## Iconos de la UI hechos con modelos 3D reales (moneda de oro con el diablo en relieve y la
## canica base). Cada uno se dibuja una vez en un SubViewport y se congela (como TazoIcons).

const COIN_SCENE := preload("res://assets/models/moneda/moneda.glb")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")
const MARBLE_SHADER := preload("res://assets/shaders/marble_flat.gdshader")
const NAMES := ["canica", "moneda", "monedas_pila", "monedas_monton"]
const SIZE := 512
const GOLD := Color(1.0, 0.74, 0.24)
const MARBLE_COL := Color(0.35, 0.62, 1.0)

static var _cache: Dictionary = {}


static func handles(icon_name: String) -> bool:
	return icon_name in NAMES


## Moneda 3D lista para usar (también sirve en escenas, no solo en iconos).
static func make_coin() -> Node3D:
	var c := COIN_SCENE.instantiate() as Node3D
	for mi in c.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(m.mesh.get_surface_count()):
			var mat := StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true
			mat.albedo_color = GOLD
			mat.metallic = 0.35
			mat.metallic_specular = 0.9
			mat.roughness = 0.28
			mat.rim_enabled = true
			mat.rim = 0.4
			mat.rim_tint = 0.8
			var ol := ShaderMaterial.new()
			ol.shader = OUTLINE_SHADER
			ol.set_shader_parameter("outline_color", Color(0.12, 0.06, 0.02, 1.0))
			ol.set_shader_parameter("outline_width", 0.02)
			mat.next_pass = ol
			m.set_surface_override_material(s, mat)
	return c


static func make_marble(col: Color = MARBLE_COL) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	mi.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = MARBLE_SHADER
	mat.set_shader_parameter("look", GameConfig.style_look("trebol"))
	mat.set_shader_parameter("primary_color", col)
	mat.set_shader_parameter("secondary_color", col.lightened(0.45))
	var ol := ShaderMaterial.new()
	ol.shader = OUTLINE_SHADER
	ol.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.10))
	ol.set_shader_parameter("outline_width", 0.06)
	mat.next_pass = ol
	mi.material_override = mat
	mi.rotation_degrees = Vector3(20, -30, 0)
	return mi


static func get_texture(icon_name: String) -> Texture2D:
	if _cache.has(icon_name):
		return _cache[icon_name]
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var vp := SubViewport.new()
	vp.name = "Icon3D_" + icon_name
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(1.0, 0.9, 0.7)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.95, 0.88)
	e.ambient_light_energy = 0.55
	env.environment = e
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40.0, -35.0, 0.0)
	key.light_energy = 1.25
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10.0, 140.0, 0.0)
	fill.light_energy = 0.35
	vp.add_child(fill)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.6
	cam.position = Vector3(0.0, 0.0, 5.0)
	vp.add_child(cam)
	match icon_name:
		"canica":
			var m := make_marble()
			m.scale = Vector3.ONE * 1.05
			vp.add_child(m)
		"moneda":
			var c := make_coin()
			c.rotation_degrees = Vector3(68.0, 0.0, -8.0)
			c.scale = Vector3.ONE * 1.0
			vp.add_child(c)
		"monedas_pila", "monedas_monton":
			# monedas acostadas en pilas de verdad (espaciadas por su grosor: no se atraviesan)
			var R := 0.6
			var T := 0.4 * R                     # grosor de la moneda escalada
			var stacks: Array = [[Vector3(0, 0, 0), 4]] if icon_name == "monedas_pila" else 				[[Vector3(-0.58, 0, -0.2), 3], [Vector3(0.68, 0, -0.1), 2], [Vector3(0.06, 0, 0.98), 1]]
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			for st in stacks:
				var base: Vector3 = st[0]
				for i in range(int(st[1])):
					var c := make_coin()
					c.scale = Vector3.ONE * R
					c.rotation.y = rng.randf() * TAU
					c.position = base + Vector3(rng.randf_range(-0.04, 0.04), T * 0.5 + T * float(i), rng.randf_range(-0.04, 0.04))
					vp.add_child(c)
			var center := Vector3(0.05, 0.35, 0.25) if icon_name == "monedas_monton" else Vector3(0, 0.45, 0)
			var eye := center + Vector3(0, 2.0, 3.0)
			cam.transform = Transform3D(Basis.looking_at(center - eye, Vector3.UP), eye)
			cam.size = 2.75 if icon_name == "monedas_monton" else 1.95
	tree.root.add_child.call_deferred(vp)
	var tex := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	_cache[icon_name] = tex
	var st := {"left": 4, "cb": Callable()}
	st["cb"] = func() -> void:
		if not is_instance_valid(vp) or not vp.is_inside_tree():
			return
		st["left"] = int(st["left"]) - 1
		if int(st["left"]) > 0:
			return
		RenderingServer.frame_post_draw.disconnect(st["cb"])
		var img := vp.get_texture().get_image()
		img.generate_mipmaps()
		tex.set_image(img)
		vp.queue_free()
	RenderingServer.frame_post_draw.connect(st["cb"])
	return tex
