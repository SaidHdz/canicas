extends SubViewport
class_name EffectWarmup
## Precalienta los efectos al empezar la partida. En el teléfono (GL Compatibility) cada efecto
## compila su shader la PRIMERA vez que se dibuja, y eso da un tirón justo al primer choque, al
## primer tiro o al primer callout. Aquí se dibujan todos una vez en una pantallita escondida de 64x64
## con su propio mundo (no se ve nada y no toca la mesa), y luego se borra sola.

const FRAMES := 4


static func run(parent: Node) -> void:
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
	for i in FRAMES:
		await get_tree().process_frame
	queue_free()
