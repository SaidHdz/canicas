extends Node3D
class_name ImpactFX

## Impacto entre canicas tipo "fogonazo": chispas delgadas y alargadas que salen disparadas,
## un destello en cruz de 2 cuadros y un resplandor tenue en la mesa (shader aditivo).
## Todo en un pool: sin crear nodos por choque.

const GLOW_SHADER := preload("res://assets/shaders/impact_glow.gdshader")
const POOL := 4

var _slots: Array = []   # {sparks, glow, flash, tw}
var _i := 0
static var _streak_tex: Texture2D = null


## Textura de chispa: línea con centro brillante que se desvanece hacia las puntas.
static func _streak() -> Texture2D:
	if _streak_tex:
		return _streak_tex
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 16
	t.height = 64
	_streak_tex = t
	return t


## Malla de dos quads cruzados a lo largo de Y: se ve como rayita desde cualquier ángulo.
static func _cross_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		var a: Vector3 = axis * w * 0.5
		var y := Vector3(0, h * 0.5, 0)
		var v := [-a - y, a - y, a + y, -a + y]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[k])
			st.add_vertex(v[k])
	return st.commit()


func _ready() -> void:
	for k in range(POOL):
		_slots.append(_make_slot())


func _make_slot() -> Dictionary:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = _streak()
	var mesh := _cross_mesh(0.09, 0.75)
	mesh.surface_set_material(0, m)

	var sp := CPUParticles3D.new()
	sp.emitting = false
	sp.one_shot = true
	sp.explosiveness = 1.0
	sp.amount = 12
	sp.lifetime = 0.2
	sp.mesh = mesh
	sp.particle_flag_align_y = true      # la rayita apunta hacia donde vuela
	sp.direction = Vector3(1, 0, 0)
	sp.spread = 180.0
	sp.flatness = 1.0                    # en el plano de la mesa
	sp.initial_velocity_min = 14.0
	sp.initial_velocity_max = 24.0
	sp.damping_min = 55.0
	sp.damping_max = 75.0
	sp.scale_amount_min = 0.6
	sp.scale_amount_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(1, 0.1))
	sp.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 0.92, 1))
	g.set_color(1, Color(1, 0.35, 0.05, 0))
	g.add_point(0.35, Color(1, 0.8, 0.3, 1))
	sp.color_ramp = g
	add_child(sp)

	var gm := ShaderMaterial.new()
	gm.shader = GLOW_SHADER
	gm.set_shader_parameter("rays", 0.0)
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
	fm.set_shader_parameter("rays", 4.0)
	var flash := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(1, 1)
	flash.mesh = fq
	flash.material_override = fm
	flash.visible = false
	add_child(flash)
	return {"sparks": sp, "glow": glow, "flash": flash, "tw": null}


## Dispara una vez fuera de cámara para compilar shaders al empezar (sin tirón en el 1er choque).
func prewarm() -> void:
	burst(Vector3(0, -50, 0), 0.3, Color.WHITE)


func burst(pos: Vector3, power: float, col: Color) -> void:
	var s: Dictionary = _slots[_i]
	_i = (_i + 1) % POOL
	power = clampf(power, 0.0, 1.0)
	var sp: CPUParticles3D = s["sparks"]
	sp.global_position = Vector3(pos.x, 0.55, pos.z)
	var g: Gradient = sp.color_ramp
	g.set_color(1, col.lerp(Color(1, 0.85, 0.4), 0.5))
	sp.scale_amount_max = 0.7 + 0.5 * power
	sp.restart()
	sp.emitting = true

	var glow: MeshInstance3D = s["glow"]
	var flash: MeshInstance3D = s["flash"]
	var gmat: ShaderMaterial = glow.material_override
	var fmat: ShaderMaterial = flash.material_override
	gmat.set_shader_parameter("glow_color", col)
	fmat.set_shader_parameter("glow_color", col.lerp(Color.WHITE, 0.5))
	glow.global_position = Vector3(pos.x, 0.04, pos.z)
	flash.global_position = Vector3(pos.x, 0.8, pos.z)
	var cam := get_viewport().get_camera_3d()
	if cam:
		flash.look_at(cam.global_position, Vector3.UP)
		flash.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	var gsz := 1.8 + 1.0 * power
	glow.scale = Vector3.ONE * gsz
	flash.scale = Vector3.ONE * (0.9 + 0.6 * power)
	glow.visible = true
	flash.visible = true
	var ge := 0.14 + 0.12 * power
	gmat.set_shader_parameter("energy", ge)
	fmat.set_shader_parameter("energy", 0.55)
	var old: Tween = s["tw"]
	if old and old.is_valid():
		old.kill()
	# Tiempo real (ignora el hit-stop): el fogonazo dura ~2 cuadros, el resplandor un poquito más
	var tw := create_tween().set_parallel(true).set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void: fmat.set_shader_parameter("energy", v), 0.55, 0.0, 0.05)
	tw.tween_method(func(v: float) -> void: gmat.set_shader_parameter("energy", v), ge, 0.0, 0.18).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		glow.visible = false
		flash.visible = false)
	s["tw"] = tw
