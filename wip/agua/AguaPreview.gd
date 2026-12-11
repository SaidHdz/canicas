extends Node3D
## Escena de prueba de la mesa del estanque (NO es del juego): el tapete es agua, las bandas son de
## tierra, los hoyos son remolinos, rocas adentro y canicas flotando con su espuma.
const AGUA := preload("res://wip/agua/agua.gdshader")
const TIERRA := preload("res://wip/agua/tierra.gdshader")
const TOON := preload("res://wip/navidad/toon_simple.gdshader")
const IN_HALF := Vector2(5.5, 9.5)     # agua
const RAIL := 1.2                       # ancho de la banda de tierra
const RAIL_H := 1.0
const WATER_Y := 0.72

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.1, 0.2, 0.3)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0, 0, 0)
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	# pasto alrededor (fondo): los mismos cuadros de dos tonos del juego
	var lawn := ShaderMaterial.new()
	lawn.shader = preload("res://assets/shaders/checker_lawn.gdshader")
	lawn.set_shader_parameter("grid_strength", 0.0)
	_plane(Vector2(80, 80), 0.0, lawn)
	# agua (el tapete)
	var sm := ShaderMaterial.new()
	sm.shader = AGUA
	sm.set_shader_parameter("rect_half", IN_HALF)
	sm.set_shader_parameter("rect_round", 0.8)
	sm.set_shader_parameter("inside_table", true)
	var circ := PackedVector4Array()
	var rocks := []   # sin cosas adentro: solo agua
	for r in rocks:
		circ.append(Vector4(r.x, r.z, 0.85, 0))
	var marbles := []
	for mb in marbles:
		circ.append(Vector4(mb[0].x, mb[0].z, 0.5, 0))
	sm.set_shader_parameter("circles", circ)
	sm.set_shader_parameter("circle_count", circ.size())
	var pk := PackedVector4Array()
	for x in [-1.0, 1.0]:
		for z in [-1.0, 0.0, 1.0]:
			var pos := Vector2(x * (IN_HALF.x - 0.45), z * (IN_HALF.y - 0.45))
			if z == 0.0:
				pos.x = x * (IN_HALF.x - 0.2)
			pk.append(Vector4(pos.x, pos.y, 0.75, 0))
	sm.set_shader_parameter("pockets", pk)
	sm.set_shader_parameter("pocket_count", pk.size())
	var w := _plane(IN_HALF * 2.0 + Vector2(0.4, 0.4), WATER_Y, sm)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# bandas de tierra (4 bloques)
	var tm := ShaderMaterial.new()
	tm.shader = TIERRA
	tm.set_shader_parameter("water_half", IN_HALF)
	tm.set_shader_parameter("outer_half", IN_HALF + Vector2(RAIL, RAIL))
	var ow := IN_HALF.x + RAIL
	var ol := IN_HALF.y + RAIL
	_box(Vector3(ow * 2.0, RAIL_H, RAIL), Vector3(0, RAIL_H * 0.5, -(IN_HALF.y + RAIL * 0.5)), tm)
	_box(Vector3(ow * 2.0, RAIL_H, RAIL), Vector3(0, RAIL_H * 0.5, IN_HALF.y + RAIL * 0.5), tm)
	_box(Vector3(RAIL, RAIL_H, ol * 2.0), Vector3(-(IN_HALF.x + RAIL * 0.5), RAIL_H * 0.5, 0), tm)
	_box(Vector3(RAIL, RAIL_H, ol * 2.0), Vector3(IN_HALF.x + RAIL * 0.5, RAIL_H * 0.5, 0), tm)
	# rocas
	for r in rocks:
		var m := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.85
		s.height = 1.2
		s.radial_segments = 8
		s.rings = 4
		m.mesh = s
		m.position = r + Vector3(0, WATER_Y + 0.1, 0)
		m.material_override = _toon(Color(0.66, 0.62, 0.58))
		add_child(m)
	# canicas flotando (hundidas tantito)
	for mb in marbles:
		var m := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.5
		s.height = 1.0
		m.mesh = s
		m.position = mb[0] + Vector3(0, WATER_Y + 0.32, 0)
		m.material_override = _toon(mb[1])
		add_child(m)

func _toon(c: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = TOON
	mat.set_shader_parameter("color", c)
	return mat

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
