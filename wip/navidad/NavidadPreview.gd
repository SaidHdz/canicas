extends Node3D
## Escena de prueba del mapa de Navidad (NO es del juego): suelo nevado, pino al centro, regalos
## alrededor y nieve cayendo. La usa una grabación para mandar capturas.

const SNOW_GROUND := preload("res://wip/navidad/nieve_suelo.gdshader")
const COPO := preload("res://assets/shaders/navidad/copo.gdshader")


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.12, 0.22)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0, 0, 0)
	e.ambient_light_energy = 0.0
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.0
	add_child(sun)
	# suelo
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	pm.subdivide_width = 1
	g.mesh = pm
	var gm := ShaderMaterial.new()
	gm.shader = SNOW_GROUND
	g.material_override = gm
	add_child(g)
	# pino
	var pino: Node3D = load("res://scripts/billiard/Pino.gd").new()
	add_child(pino)
	# regalos
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var cols := [[Color(0.92, 0.22, 0.25), Color(1.0, 0.86, 0.35)], [Color(0.25, 0.55, 0.95), Color(0.97, 0.97, 1.0)],
		[Color(1.0, 0.78, 0.25), Color(0.85, 0.2, 0.3)], [Color(0.55, 0.30, 0.85), Color(0.45, 0.95, 0.55)],
		[Color(0.2, 0.75, 0.55), Color(1.0, 0.45, 0.6)]]
	var spots := [Vector3(-2.3, 0, 1.9), Vector3(2.4, 0, 1.4), Vector3(1.6, 0, -2.4), Vector3(-2.0, 0, -2.0), Vector3(0.2, 0, 2.9)]
	for k in spots.size():
		var sz := Vector3(rng.randf_range(0.9, 1.4), rng.randf_range(0.7, 1.2), rng.randf_range(0.9, 1.3))
		add_child(_gift(spots[k], sz, rng.randf() * TAU, cols[k][0], cols[k][1]))
	# nieve cayendo
	var p := CPUParticles3D.new()
	p.amount = 260
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(16, 0.5, 16)
	p.position = Vector3(0, 13, 0)
	p.direction = Vector3(0.25, -1, 0.15)
	p.spread = 12.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, -0.4, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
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
	m.shader = preload("res://wip/navidad/toon_simple.gdshader")
	m.set_shader_parameter("color", c)
	return m


func _gift(pos: Vector3, sz: Vector3, rot: float, box_c: Color, rib_c: Color) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = rot
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	b.mesh = bm
	b.material_override = _toon(box_c)
	b.position.y = sz.y * 0.5
	n.add_child(b)
	var rm := _toon(rib_c)
	for k in 2:
		var r := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(sz.x + 0.04, sz.y + 0.04, 0.16) if k == 0 else Vector3(0.16, sz.y + 0.04, sz.z + 0.04)
		r.mesh = rb
		r.material_override = rm
		r.position.y = sz.y * 0.5
		n.add_child(r)
	# moño: dos lacitos aplastados y un nudo
	for k in 2:
		var o := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.2
		sp.height = 0.4
		o.mesh = sp
		o.material_override = rm
		o.scale = Vector3(1.0, 0.45, 0.6)
		o.position = Vector3(0.17 if k == 0 else -0.17, sz.y + 0.07, 0)
		o.rotation = Vector3(0, deg_to_rad(25.0 if k == 0 else -25.0), 0)
		n.add_child(o)
	var knot := MeshInstance3D.new()
	var ks := SphereMesh.new()
	ks.radius = 0.09
	ks.height = 0.18
	knot.mesh = ks
	knot.material_override = rm
	knot.position = Vector3(0, sz.y + 0.08, 0)
	n.add_child(knot)
	# nieve encima
	var s := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(sz.x * 0.8, 0.07, sz.z * 0.75)
	s.mesh = sb
	s.material_override = _toon(Color(0.97, 0.98, 1.0))
	s.position = Vector3(-0.05, sz.y + 0.035, 0.04)
	s.visible = false
	n.add_child(s)
	return n
