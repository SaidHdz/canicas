extends Node3D
## Mapa nevado completo (PRUEBA, NO es del juego): mesa de tamaño real con tapete de nieve, bandas de
## tronco nevadas con una serie de foquitos, hoyos, pino al centro con regalos, canicas para ver la
## escala, pinitos alrededor sobre pasto a cuadros nevado y nieve cayendo.
const SNOW_FELT := preload("res://wip/navidad/nieve_tapete.gdshader")
const COPO := preload("res://assets/shaders/navidad/copo.gdshader")
const TOON := preload("res://wip/navidad/toon_simple.gdshader")
const HALO_SH := preload("res://assets/shaders/navidad/luz_halo.gdshader")
const FOCO_SH := preload("res://assets/shaders/navidad/foco.gdshader")
const LAWN := preload("res://assets/shaders/checker_lawn.gdshader")
const HW := 9.6     # medio ancho de la mesa (igual que el juego)
const HL := 19.4    # medio largo
const RAIL := 1.4
const RAIL_H := 1.0
const BULBS := [Color(1.0, 0.32, 0.32), Color(1.0, 0.85, 0.3), Color(0.35, 0.65, 1.0), Color(1.0, 0.5, 0.85), Color(1.0, 0.62, 0.25)]


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.12, 0.22)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0, 0, 0)
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	# afuera: pasto a cuadros pero nevado
	var lawn := ShaderMaterial.new()
	lawn.shader = LAWN
	lawn.set_shader_parameter("color_a", Color(0.84, 0.90, 0.99))
	lawn.set_shader_parameter("color_b", Color(0.74, 0.82, 0.96))
	lawn.set_shader_parameter("grid_strength", 0.0)
	_plane(Vector2(160, 160), -0.01, lawn)
	# la mesa real del juego (bandas de ladrillos, hoyos con su aro), pintada de nieve
	var arena := StaticBody3D.new()
	var fm := MeshInstance3D.new()
	fm.name = "FloorMesh"
	arena.add_child(fm)
	var rm := MeshInstance3D.new()
	rm.name = "RimMesh"
	arena.add_child(rm)
	arena.set_script(load("res://scripts/Arena.gd"))
	add_child(arena)
	var pk: Array[Vector2] = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			pk.append(Vector2(sx * (HW - 1.4), sz * (HL - 1.4)))
	pk.append(Vector2(-(HW - 1.15), 0.0))
	pk.append(Vector2(HW - 1.15, 0.0))
	arena.setup_billiard_table(pk, 1.1)
	arena.build_rail_blocks([])
	arena.set_pockets(pk, 1.1)
	arena.set("_felt_color", Color(0.80, 0.86, 0.98))
	arena.set_rail_color(Color(0.74, 0.46, 0.30))     # ladrillos de galleta de jengibre
	var skin: Node = arena.get_node("TableSkin")
	var snow_felt := ShaderMaterial.new()
	snow_felt.shader = SNOW_FELT
	(skin.get_child(0) as MeshInstance3D).material_override = snow_felt
	# aquí el sol es más bajito que en el juego: aclaro el aro de los hoyos para que se vea igual
	for pm in [arena.get("_skin_pocket_mat"), arena.get("_skin_cap_mat"), arena.get("_skin_cap_mat_hi")]:
		(pm as ShaderMaterial).set_shader_parameter("lip_color", Color(0.80, 0.86, 0.98) * 0.7 * 3.0)
	var snow := _toon(Color(0.97, 0.98, 1.0))
	var ow := HW + 0.75
	var ol := HL + 0.75
	# serie de foquitos por toda la orilla
	var pts: Array = []
	var cols: Array = []
	var step := 2.2
	var path := [Vector2(-ow, -ol), Vector2(ow, -ol), Vector2(ow, ol), Vector2(-ow, ol)]
	var i := 0
	for s in 4:
		var a: Vector2 = path[s]
		var b: Vector2 = path[(s + 1) % 4]
		var n := int(a.distance_to(b) / step)
		for k in n:
			var p := a.lerp(b, float(k) / float(n))
			pts.append(Vector3(p.x, 1.42, p.y))
			cols.append(BULBS[i % BULBS.size()])
			i += 1
		_box(Vector3(maxf(absf(b.x - a.x), 0.05), 0.05, maxf(absf(b.y - a.y), 0.05)), Vector3((a.x + b.x) * 0.5, 1.2, (a.y + b.y) * 0.5), _toon(Color(0.12, 0.30, 0.22)))
	_multimesh(pts, cols, _sphere(0.2), FOCO_SH, 1.0)
	var halo := _multimesh(pts, cols, _quad(1.3), HALO_SH, 1.0)
	(halo.material_override as ShaderMaterial).set_shader_parameter("intensity", 0.6)
	# pino al centro con regalos
	var pino: Node3D = load("res://scripts/billiard/Pino.gd").new()
	pino.scale = Vector3.ONE * 1.35
	add_child(pino)
	var helper: Node3D = load("res://wip/navidad/NavidadPreview.gd").new()
	var gcols := [[Color(0.92, 0.22, 0.25), Color(1.0, 0.86, 0.35)], [Color(0.25, 0.55, 0.95), Color(0.97, 0.97, 1.0)],
		[Color(1.0, 0.78, 0.25), Color(0.85, 0.2, 0.3)], [Color(0.55, 0.30, 0.85), Color(0.45, 0.95, 0.55)],
		[Color(0.2, 0.75, 0.55), Color(1.0, 0.45, 0.6)]]
	var spots := [Vector3(-3.4, 0, 2.6), Vector3(3.3, 0, 2.0), Vector3(2.4, 0, -3.4), Vector3(-2.9, 0, -2.8), Vector3(0.3, 0, 4.2)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for k in spots.size():
		var g: Node3D = helper._gift(spots[k], Vector3(rng.randf_range(0.9, 1.4), rng.randf_range(0.7, 1.2), rng.randf_range(0.9, 1.3)), rng.randf() * TAU, gcols[k][0], gcols[k][1])
		g.scale = Vector3.ONE * 1.3
		add_child(g)
	helper.free()
	# canicas (para ver la escala): tiradoras abajo y canicas regadas
	var marbles := [[Vector3(-2.0, 0, 16.5), Color(1.0, 0.45, 0.2)], [Vector3(2.0, 0, 16.5), Color(0.3, 0.6, 1.0)],
		[Vector3(-5.0, 0, -12.0), Color(0.95, 0.3, 0.3)], [Vector3(4.6, 0, -9.0), Color(0.3, 0.8, 0.5)],
		[Vector3(-6.2, 0, 8.0), Color(1.0, 0.85, 0.3)], [Vector3(5.8, 0, 10.5), Color(0.75, 0.4, 0.95)],
		[Vector3(0.8, 0, -14.5), Color(0.3, 0.6, 1.0)], [Vector3(-1.5, 0, 11.0), Color(0.95, 0.3, 0.3)]]
	for mb in marbles:
		var m := MeshInstance3D.new()
		m.mesh = _sphere(0.58)
		m.position = mb[0] + Vector3(0, 0.58, 0)
		m.material_override = _toon(mb[1])
		add_child(m)
	# pinitos alrededor de la mesa
	for pp in [Vector3(-16, 0, -22), Vector3(16.5, 0, -15), Vector3(-17, 0, 12), Vector3(15.5, 0, 24), Vector3(-14, 0, 27)]:
		var sp: Node3D = load("res://scripts/billiard/Pino.gd").new()
		sp.position = pp
		sp.scale = Vector3.ONE * 0.75
		sp.rotation.y = pp.x * 0.3
		add_child(sp)
	# nieve cayendo
	var p := CPUParticles3D.new()
	p.amount = 600
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22, 0.5, 30)
	p.position = Vector3(0, 18, 0)
	p.direction = Vector3(0.25, -1, 0.15)
	p.spread = 12.0
	p.initial_velocity_min = 1.4
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, -0.4, 0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	var cm := ShaderMaterial.new()
	cm.shader = COPO
	q.material = cm
	p.mesh = q
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0))
	grad.add_point(0.1, Color(1, 1, 1, 1))
	grad.add_point(0.85, Color(1, 1, 1, 1))
	grad.set_color(grad.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = grad
	add_child(p)


func _toon(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("color", c)
	return m


func _plane(sz: Vector2, y: float, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = sz
	m.mesh = pm
	m.position.y = y
	m.material_override = mat
	add_child(m)
	return m


func _box(sz: Vector3, pos: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	m.mesh = b
	m.position = pos
	m.material_override = mat
	add_child(m)


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 12
	s.rings = 8
	return s


func _quad(sz: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	return q


func _multimesh(pts: Array, cols: Array, mesh: Mesh, sh: Shader, phase_step: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = pts.size()
	for k in pts.size():
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, pts[k]))
		mm.set_instance_color(k, cols[k])
		mm.set_instance_custom_data(k, Color(float(k) * 0.37 * phase_step, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var sm := ShaderMaterial.new()
	sm.shader = sh
	mmi.material_override = sm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi
