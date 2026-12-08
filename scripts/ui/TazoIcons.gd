extends RefCounted
class_name TazoIcons
## Imagen del Tazo REAL (modelo 3D con su material) para la UI: tarjetas del mazo y chips de partida.
## Cada combinación (tazo, material) se dibuja una sola vez en un SubViewport propio
## (mundo aislado, fondo transparente) que vive en la raíz y sobrevive a los cambios de escena.

const SIZE := 256

static var _cache: Dictionary = {}


static func get_texture(tazo_id: String, material_id: String = "") -> Texture2D:
	var mat := material_id if material_id != "" else GameConfig.get_tazo_material(tazo_id)
	var key := tazo_id + "|" + mat
	if _cache.has(key):
		return _cache[key]
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var vp := SubViewport.new()
	vp.name = "TazoIcon_" + key.replace("|", "_")
	vp.size = Vector2i(SIZE, SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.96, 0.92)
	e.ambient_light_energy = 0.6
	env.environment = e
	vp.add_child(env)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	light.light_energy = 1.05
	vp.add_child(light)

	var tazo := Tazo3D.new()
	tazo.setup(tazo_id, mat)
	# Un poco inclinado para que se note que es una ficha 3D (canto y brillo)
	tazo.rotation_degrees = Vector3(62.0, 0.0, -8.0)
	vp.add_child(tazo)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.5
	cam.position = Vector3(0.0, 0.0, 5.0)
	vp.add_child(cam)

	tree.root.add_child.call_deferred(vp)
	var tex := vp.get_texture()
	_cache[key] = tex
	return tex
