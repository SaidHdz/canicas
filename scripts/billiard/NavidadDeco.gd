extends RefCounted
## Adornos de la mesa "navidad": regalos (se ven sobre los bloques que estorban), serie de foquitos
## sobre la banda y nieve cayendo. El pino lo pone _spawn_center_plug (scripts/billiard/Pino.gd).

const TOON_OBJECT := preload("res://assets/shaders/toon_object.gdshader")
const HALO_SH := preload("res://assets/shaders/navidad/luz_halo.gdshader")
const FOCO_SH := preload("res://assets/shaders/navidad/foco.gdshader")
const COPO := preload("res://assets/shaders/navidad/copo.gdshader")
const BOX_OUTLINE := preload("res://assets/shaders/box_outline.gdshader")
const OUTLINE := preload("res://assets/shaders/toon_outline.gdshader")
const INK := Color(0.07, 0.06, 0.11)
const BULBS := [Color(1.0, 0.32, 0.32), Color(1.0, 0.85, 0.3), Color(0.35, 0.65, 1.0), Color(1.0, 0.5, 0.85), Color(1.0, 0.62, 0.25)]
## [caja, listón] de cada regalo
const GIFT_COLORS := [[Color(0.92, 0.22, 0.25), Color(1.0, 0.86, 0.35)], [Color(0.25, 0.55, 0.95), Color(0.97, 0.97, 1.0)],
	[Color(1.0, 0.78, 0.25), Color(0.85, 0.2, 0.3)], [Color(0.55, 0.30, 0.85), Color(0.45, 0.95, 0.55)],
	[Color(0.2, 0.75, 0.55), Color(1.0, 0.45, 0.6)]]
## Colores de la mesa: tapete de nieve, ladrillos de galleta de jengibre y pasto a cuadros nevado
const FELT := Color(0.62, 0.71, 0.86)
const RAIL := Color(0.74, 0.46, 0.30)
const BG_A := Color(0.84, 0.90, 0.99)
const BG_B := Color(0.74, 0.82, 0.96)


## Material de las cosas del juego (igual que Arena._make_box_toon_material) con su borde negro.
## outline: "box" para cajas, "round" para cosas redondas, "" sin borde.
static func prop(c: Color, outline := "box") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON_OBJECT
	m.set_shader_parameter("specular_size", 0.0)
	m.set_shader_parameter("rim_strength", 0.14)
	m.set_shader_parameter("ink_rim_darkness", 0.22)
	m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("shadow_tint", 0.66)
	m.set_shader_parameter("tint_color", c)
	_add_outline(m, outline)
	return m


static func _add_outline(m: ShaderMaterial, outline: String) -> void:
	if outline != "":
		var o := ShaderMaterial.new()
		o.shader = BOX_OUTLINE if outline == "box" else OUTLINE
		o.set_shader_parameter("outline_color", INK)
		o.set_shader_parameter("outline_width", 0.06 if outline == "box" else 0.04)
		m.next_pass = o


## Regalo de caja (sz) con dos listones y moño. El origen va en el piso, al centro.
static func gift(sz: Vector3, k: int) -> Node3D:
	var box_c: Color = GIFT_COLORS[k % GIFT_COLORS.size()][0]
	var rib_c: Color = GIFT_COLORS[k % GIFT_COLORS.size()][1]
	var n := Node3D.new()
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	b.mesh = bm
	b.material_override = prop(box_c, "box")
	b.position.y = sz.y * 0.5
	n.add_child(b)
	var rm := prop(rib_c, "box")
	var rm_round := prop(rib_c, "round")
	for i in 2:
		var r := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(sz.x + 0.04, sz.y + 0.04, 0.2) if i == 0 else Vector3(0.2, sz.y + 0.04, sz.z + 0.04)
		r.mesh = rb
		r.material_override = rm
		r.position.y = sz.y * 0.5
		n.add_child(r)
	# moño: dos lacitos aplastados y un nudo
	for i in 2:
		var o := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.28
		sp.height = 0.56
		o.mesh = sp
		o.material_override = rm_round
		o.scale = Vector3(1.0, 0.45, 0.6)
		o.position = Vector3(0.24 if i == 0 else -0.24, sz.y + 0.09, 0)
		o.rotation = Vector3(0, deg_to_rad(25.0 if i == 0 else -25.0), 0)
		n.add_child(o)
	var knot := MeshInstance3D.new()
	var ks := SphereMesh.new()
	ks.radius = 0.13
	ks.height = 0.26
	knot.mesh = ks
	knot.material_override = rm_round
	knot.position = Vector3(0, sz.y + 0.1, 0)
	n.add_child(knot)
	for c in n.get_children():
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## Serie de foquitos encima de la banda de una mesa rectangular (W, H = medio ancho/largo del tapete).
static func rail_lights(W: float, H: float) -> Node3D:
	var root := Node3D.new()
	root.name = "SerieNavidad"
	var ow := W + 0.75
	var ol := H + 0.75
	var path := [Vector2(-ow, -ol), Vector2(ow, -ol), Vector2(ow, ol), Vector2(-ow, ol)]
	var pts: Array = []
	var cols: Array = []
	var cable := prop(Color(0.12, 0.30, 0.22), "")
	var i := 0
	for s in 4:
		var a: Vector2 = path[s]
		var b: Vector2 = path[(s + 1) % 4]
		var n := int(a.distance_to(b) / 2.2)
		for k in n:
			var p := a.lerp(b, float(k) / float(n))
			pts.append(Vector3(p.x, 1.42, p.y))
			cols.append(BULBS[i % BULBS.size()])
			i += 1
		var cm := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(maxf(absf(b.x - a.x), 0.06), 0.06, maxf(absf(b.y - a.y), 0.06))
		cm.mesh = bx
		cm.position = Vector3((a.x + b.x) * 0.5, 1.2, (a.y + b.y) * 0.5)
		cm.material_override = cable
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cm)
	var sp := SphereMesh.new()
	sp.radius = 0.2
	sp.height = 0.4
	sp.radial_segments = 8
	sp.rings = 4
	root.add_child(_multimesh(pts, cols, sp, FOCO_SH))
	var q := QuadMesh.new()
	q.size = Vector2(1.3, 1.3)
	var halo := _multimesh(pts, cols, q, HALO_SH)
	(halo.material_override as ShaderMaterial).set_shader_parameter("intensity", 0.6)
	root.add_child(halo)
	return root


## Nieve que cae despacio sobre la mesa.
static func snowfall(W: float, H: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Nieve"
	p.amount = 220
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(W + 6.0, 0.5, H + 6.0)
	p.position = Vector3(0, 16, 0)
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
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _multimesh(pts: Array, cols: Array, mesh: Mesh, sh: Shader) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = pts.size()
	for k in pts.size():
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, pts[k]))
		mm.set_instance_color(k, cols[k])
		mm.set_instance_custom_data(k, Color(float(k) * 0.37, 0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var sm := ShaderMaterial.new()
	sm.shader = sh
	mmi.material_override = sm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
