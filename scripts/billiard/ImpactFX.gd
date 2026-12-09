extends Node3D
class_name ImpactFX

## Impacto entre canicas con partículas (no dibujado a mano):
## chispas aditivas que salen disparadas, brasas que caen y un resplandor en la mesa (shader)
## que "ilumina" un instante alrededor del choque. Todo en un pool: sin crear nodos por choque.

const GLOW_SHADER := preload("res://assets/shaders/impact_glow.gdshader")
const POOL := 4

var _slots: Array = []   # {sparks, embers, glow, flash, tw}
var _i := 0
static var _dot_tex: Texture2D = null


static func _dot() -> Texture2D:
	if _dot_tex:
		return _dot_tex
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.9))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_dot_tex = t
	return t


func _ready() -> void:
	for k in range(POOL):
		_slots.append(_make_slot())


func _add_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _dot()
	m.no_depth_test = false
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


func _ramp(hot: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 0.95, 1))
	g.set_color(1, Color(hot.r * 0.8, hot.g * 0.35, hot.b * 0.2, 0))
	g.add_point(0.3, hot)
	return g


func _make_slot() -> Dictionary:
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.material = _add_mat()

	# Chispas: rápidas, pequeñas, con frenado fuerte (salen en abanico sobre la mesa)
	var sp := CPUParticles3D.new()
	sp.emitting = false
	sp.one_shot = true
	sp.explosiveness = 1.0
	sp.amount = 14
	sp.lifetime = 0.42
	sp.mesh = quad
	sp.direction = Vector3(0, 0.35, 0)
	sp.spread = 180.0
	sp.flatness = 0.7
	sp.initial_velocity_min = 7.0
	sp.initial_velocity_max = 15.0
	sp.damping_min = 22.0
	sp.damping_max = 30.0
	sp.gravity = Vector3(0, -12, 0)
	sp.scale_amount_min = 0.18
	sp.scale_amount_max = 0.42
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(1, 0))
	sp.scale_amount_curve = sc
	add_child(sp)

	# Brasas: más grandes y lentas, flotan un poco y se apagan (le dan "cuerpo" al golpe)
	var em := CPUParticles3D.new()
	em.emitting = false
	em.one_shot = true
	em.explosiveness = 0.9
	em.amount = 4
	em.lifetime = 0.6
	em.mesh = quad
	em.direction = Vector3(0, 1, 0)
	em.spread = 70.0
	em.initial_velocity_min = 2.0
	em.initial_velocity_max = 5.0
	em.damping_min = 6.0
	em.damping_max = 9.0
	em.gravity = Vector3(0, -3, 0)
	em.scale_amount_min = 0.45
	em.scale_amount_max = 0.8
	em.scale_amount_curve = sc
	add_child(em)

	# Resplandor en la mesa (shader aditivo) y destello de un cuadro encima del choque
	var gm := ShaderMaterial.new()
	gm.shader = GLOW_SHADER
	var glow := MeshInstance3D.new()
	var pm := QuadMesh.new()
	pm.size = Vector2(1, 1)
	pm.orientation = PlaneMesh.FACE_Y
	glow.mesh = pm
	glow.material_override = gm
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visible = false
	add_child(glow)

	var fm := ShaderMaterial.new()
	fm.shader = GLOW_SHADER
	fm.set_shader_parameter("rays", 6.0)
	var flash := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(1, 1)
	flash.mesh = fq
	flash.material_override = fm
	flash.visible = false
	add_child(flash)
	sp.color_ramp = _ramp(Color(1, 0.8, 0.3))
	em.color_ramp = _ramp(Color(1, 0.6, 0.2))
	return {"sparks": sp, "embers": em, "glow": glow, "flash": flash, "tw": null}


func _recolor(g: Gradient, hot: Color) -> void:
	g.set_color(1, hot)   # puntos ordenados: 0 blanco, 0.3 color, 1 apagado
	g.set_color(2, Color(hot.r * 0.8, hot.g * 0.35, hot.b * 0.2, 0))


## Dispara una vez fuera de cámara para compilar shaders/materiales al empezar (sin tirón en el 1er choque).
func prewarm() -> void:
	for s in _slots:
		var g: MeshInstance3D = s["glow"]
		var fl: MeshInstance3D = s["flash"]
		g.global_position = Vector3(0, -50, 0)
		fl.global_position = Vector3(0, -50, 0)
		g.visible = true
		fl.visible = true
	burst(Vector3(0, -50, 0), 0.3, Color.WHITE)
	await get_tree().process_frame
	await get_tree().process_frame
	for s in _slots:
		(s["glow"] as MeshInstance3D).visible = false
		(s["flash"] as MeshInstance3D).visible = false


func burst(pos: Vector3, power: float, col: Color) -> void:
	var s: Dictionary = _slots[_i]
	_i = (_i + 1) % POOL
	power = clampf(power, 0.0, 1.0)
	var at := Vector3(pos.x, 0.5, pos.z)
	var sp: CPUParticles3D = s["sparks"]
	sp.global_position = at
	_recolor(sp.color_ramp, col)
	sp.initial_velocity_max = 9.0 + 9.0 * power
	sp.restart()
	sp.emitting = true
	var em: CPUParticles3D = s["embers"]
	em.global_position = at
	_recolor(em.color_ramp, col.lerp(Color(1, 0.5, 0.1), 0.4))
	em.restart()
	em.emitting = true

	var glow: MeshInstance3D = s["glow"]
	var flash: MeshInstance3D = s["flash"]
	var gmat: ShaderMaterial = glow.material_override
	var fmat: ShaderMaterial = flash.material_override
	gmat.set_shader_parameter("glow_color", col)
	fmat.set_shader_parameter("glow_color", col.lerp(Color.WHITE, 0.4))
	glow.global_position = Vector3(pos.x, 0.04, pos.z)
	flash.global_position = Vector3(pos.x, 0.9, pos.z)
	var cam := get_viewport().get_camera_3d()
	if cam:
		flash.look_at(cam.global_position, Vector3.UP)
		flash.rotate_object_local(Vector3.UP, PI)
	var gsz := 2.2 + 1.8 * power
	glow.scale = Vector3.ONE * gsz * 0.6
	flash.scale = Vector3.ONE * (1.0 + 0.9 * power)
	glow.visible = true
	flash.visible = true
	var ge := 0.32 + 0.3 * power
	gmat.set_shader_parameter("energy", ge)
	fmat.set_shader_parameter("energy", 0.6)
	var old: Tween = s["tw"]
	if old and old.is_valid():
		old.kill()
	# Tiempo real (ignora el hit-stop) para que el destello sí se vea
	var tw := create_tween().set_parallel(true).set_ignore_time_scale(true)
	tw.tween_property(glow, "scale", Vector3.ONE * gsz, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(v: float) -> void: gmat.set_shader_parameter("energy", v), ge, 0.0, 0.3).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float) -> void: fmat.set_shader_parameter("energy", v), 0.6, 0.0, 0.08)
	tw.chain().tween_callback(func() -> void:
		glow.visible = false
		flash.visible = false)
	s["tw"] = tw
