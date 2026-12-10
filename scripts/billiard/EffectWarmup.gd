extends SubViewport
class_name EffectWarmup
## Precalienta los efectos al empezar la partida. En el teléfono (GL Compatibility) cada efecto
## compila su shader la PRIMERA vez que se dibuja, y eso da un tirón justo al primer choque, al
## primer tiro o al primer callout. Aquí se dibujan todos una vez en una pantallita escondida de 64x64
## con su propio mundo (no se ve nada y no toca la mesa), y luego se borra sola.

const FRAMES := 4
# lo nuevo: estelas, festejos, rayo y los modelos de eventos (la primera vez daban tirón en el teléfono)
const WARM_SPATIAL := [
	preload("res://assets/shaders/vfx/vfx_estela.gdshader"),
	preload("res://assets/shaders/vfx/vfx_estela_cabeza.gdshader"),
	preload("res://assets/shaders/vfx/ovni_rayo.gdshader"),
	preload("res://assets/shaders/vfx/ovni_piso.gdshader"),
	preload("res://assets/shaders/vfx/vfx_kaboom_3d.gdshader"),
]
const WARM_CANVAS := [
	preload("res://assets/shaders/explosion_fire.gdshader"),
	preload("res://assets/shaders/nuclear_top.gdshader"),
	preload("res://assets/shaders/vfx/vfx_rayo_cae.gdshader"),
]
const WARM_MODELS := [
	"res://assets/models/ovni_gato.glb",
	"res://assets/models/diablero.glb",
	"res://assets/models/tentaculo.glb",
]
const MODEL_WAIT := 240   # cuadros máximos esperando a que carguen los modelos (en otro hilo)
static var _keep: Array = []   # los modelos cargados se quedan en caché: después load() sale al instante


static func run(parent: Node) -> void:
	# los modelos se cargan en otro hilo desde ya (sin trabar la partida)
	for path in WARM_MODELS:
		if ResourceLoader.exists(path) and not ResourceLoader.has_cached(path):
			ResourceLoader.load_threaded_request(path, "", false)
	var w := EffectWarmup.new()
	parent.add_child(w)


func _ready() -> void:
	own_world_3d = true
	transparent_bg = true
	size = Vector2i(64, 64)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 7, 7)
	cam.look_at(Vector3.ZERO)
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var juice := JuiceManager.new()
	add_child(juice)
	var fx := ImpactFX.new()
	add_child(fx)
	await get_tree().process_frame
	if not is_instance_valid(juice):
		return
	var p := Vector3.ZERO
	juice.spawn_impact_vfx(p, 1.0, Color.WHITE, true)
	juice.spawn_impact_vfx(p, 0.4, Color(1.0, 0.92, 0.72))
	juice.spawn_launch_burst(p, Vector3.FORWARD, 1.0)
	juice.spawn_dust_puff(p, Vector3.FORWARD, 1.0)
	juice.spawn_callout(self, Vector2(32, 32), "¡+0123456789 ROMPES TÚ!", UiKit.YELLOW)
	juice.spawn_onomatopoeia(Vector2(32, 32), "¡PAF! ¡CLACK!", Color.WHITE)
	fx.burst(p, 1.0, Color.WHITE)
	var tmp: Array[Node] = []
	for sh in WARM_SPATIAL:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		mi.mesh = qm
		var sm := ShaderMaterial.new()
		sm.shader = sh
		mi.material_override = sm
		add_child(mi)
		tmp.append(mi)
	for sh in WARM_CANVAS:
		var cr := ColorRect.new()
		cr.size = Vector2(16, 16)
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("progress", 0.5)
		cr.material = sm
		add_child(cr)
		tmp.append(cr)
	for i in FRAMES:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for n in tmp:
		n.queue_free()
	# modelos de eventos y del ovni: cuando acaben de cargar, se dibujan una vez para compilar sus materiales
	var pending: Array = WARM_MODELS.filter(func(pth: String) -> bool: return ResourceLoader.exists(pth))
	var waited := 0
	while not pending.is_empty() and waited < MODEL_WAIT:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		waited += 1
		for pth in pending.duplicate():
			var res: Resource = null
			if ResourceLoader.has_cached(pth):
				res = ResourceLoader.load(pth)
			else:
				var stt := ResourceLoader.load_threaded_get_status(pth)
				if stt == ResourceLoader.THREAD_LOAD_LOADED:
					res = ResourceLoader.load_threaded_get(pth)
				elif stt != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					pending.erase(pth)   # falló o no se pidió: que lo cargue el juego cuando lo use
					continue
			if res == null:
				continue
			pending.erase(pth)
			if not _keep.has(res):
				_keep.append(res)
			if res is PackedScene:
				var inst: Node = (res as PackedScene).instantiate()
				add_child(inst)
				await get_tree().process_frame
				if not is_inside_tree():
					return
				await get_tree().process_frame
				if not is_inside_tree():
					return
				if is_instance_valid(inst):
					inst.queue_free()
	queue_free()
