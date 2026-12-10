extends Node3D
class_name ImpactFX

## Impacto entre canicas tipo "fogonazo": chispas delgadas y alargadas que salen disparadas,
## un destello en cruz de 2 cuadros y un resplandor tenue en la mesa (shader aditivo).
## Todo en un pool: sin crear nodos por choque.

const GLOW_SHADER := preload("res://assets/shaders/impact_glow.gdshader")
const DUST_SHADER := preload("res://assets/shaders/vfx/vfx_golpe_polvo_3d.gdshader")
const KABOOM_SHADER := preload("res://assets/shaders/vfx/vfx_kaboom_3d.gdshader")
const POOL := 4
const DUST_POOL := 8
const DUST_SECS := 0.6
const DUST_SPAN := 16.0   # el cuadro mide 16 radios de canica (el shader mide todo en radios)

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
	for k in range(DUST_POOL):
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		mi.mesh = q
		var sm := ShaderMaterial.new()
		sm.shader = DUST_SHADER
		mi.material_override = sm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0     # el billboard se sale de la caja del quad
		mi.visible = false
		add_child(mi)
		_dust.append({"mi": mi, "tw": null})


var _dust: Array = []
var _di := 0
var _recent: Array = []   # [pos, ms] de las últimas coronas


## Golpe entre canicas: cuñas blancas que salen hacia `spray` (contrario al golpe) y una corona de
## polvo que sube alrededor y se deshace en bolitas. Se dibuja detrás de las canicas.
func dust_hit(pos: Vector3, power: float, spray: Vector3) -> void:
	if _dust.is_empty():
		return
	var d: Dictionary = _dust[_di]
	_di = (_di + 1) % DUST_POOL
	power = clampf(power, 0.0, 1.0)
	var mi: MeshInstance3D = d["mi"]
	var sm: ShaderMaterial = mi.material_override
	var R := Marble.MARBLE_RADIUS
	mi.global_position = Vector3(pos.x, R * 1.1, pos.z)
	# el tamaño depende de la fuerza del golpe: un toquecito levanta poquito, un trancazo una nube grande
	mi.scale = Vector3.ONE * R * DUST_SPAN * lerpf(0.5, 1.5, power)
	# en un montón de choques juntos (el saque) solo sale UNA corona; las demás, nada más cuñas
	var now := Time.get_ticks_msec()
	var crowd := false
	for c in _recent:
		if now - int(c[1]) < 220 and (c[0] as Vector3).distance_to(pos) < R * 5.0:
			crowd = true
			break
	var sdir := Vector2(-1, 0)
	var cam := get_viewport().get_camera_3d()
	if cam and spray.length() > 0.01:
		var a := cam.unproject_position(pos)
		var b := cam.unproject_position(pos + spray.normalized())
		if a.distance_to(b) > 0.5:
			sdir = (b - a).normalized()
	sm.set_shader_parameter("dir", sdir)
	sm.set_shader_parameter("power", power)
	sm.set_shader_parameter("ball_r", 2.0 / DUST_SPAN)
	sm.set_shader_parameter("seed", randf() * 40.0)
	sm.set_shader_parameter("shards", 3.0 if power < 0.4 else (4.0 if power < 0.8 else 6.0))
	var crown := power >= 0.22 and not crowd
	sm.set_shader_parameter("crown", 1.0 if crown else 0.0)
	if crown:
		_recent.append([pos, now])
		if _recent.size() > 8:
			_recent.pop_front()
	sm.set_shader_parameter("progress", 0.0)
	mi.visible = true
	var old: Tween = d["tw"]
	if old and old.is_valid():
		old.kill()
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void: sm.set_shader_parameter("progress", v), 0.0, 1.0, DUST_SECS * lerpf(0.75, 1.0, power))
	tw.tween_callback(func() -> void: mi.visible = false)
	d["tw"] = tw


## KABOOM de caricatura (Bomba de Tiempo, la moneda que revienta el triángulo): chispazo, nube de
## bolas con contorno, se calienta y queda un aro de humo. `radius` = radio de la nube en la mesa.
var _booms: Array[MeshInstance3D] = []   # pool de KABOOMs (se esconden y se reusan)


func kaboom(pos: Vector3, radius: float, secs := 0.95) -> void:
	var mi: MeshInstance3D = null
	for b in _booms:
		if not b.visible:
			mi = b
			break
	if mi == null:
		mi = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(2.0, 2.0)
		mi.mesh = q
		var nsm := ShaderMaterial.new()
		nsm.shader = KABOOM_SHADER
		mi.material_override = nsm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 8.0
		add_child(mi)
		_booms.append(mi)
	var sm: ShaderMaterial = mi.material_override
	sm.set_shader_parameter("seed", randf() * 40.0)
	sm.set_shader_parameter("progress", 0.0)
	mi.visible = true
	# el cuadro mide 2 y la nube llega a ~0.75 de la mitad: escala para que la nube mida `radius`
	mi.global_position = Vector3(pos.x, Marble.MARBLE_RADIUS * 2.0, pos.z)
	mi.scale = Vector3.ONE * radius / 0.75
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void: sm.set_shader_parameter("progress", v), 0.0, 1.0, secs)
	tw.tween_callback(func() -> void: mi.visible = false)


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
	dust_hit(Vector3(0, -50, 0), 0.5, Vector3.RIGHT)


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
