extends Node3D
## Pino de Navidad de caricatura (mesa "navidad": va al centro como tapón). Se arma por código:
## 3 pisos de conos con facetas, orillas colgadas con piquitos, punta, tronco con raíces, nieve
## (en el shader), serie de foquitos que parpadean con brillo de semitono y estrella arriba.
## Uso: var p = load("res://scripts/billiard/Pino.gd").new(); add_child(p)

const PINO_SH := preload("res://assets/shaders/navidad/pino.gdshader")
const HALO_SH := preload("res://assets/shaders/navidad/luz_halo.gdshader")
const FOCO_SH := preload("res://assets/shaders/navidad/foco.gdshader")
const OUTLINE_SH := preload("res://assets/shaders/navidad/pino_outline.gdshader")

const SIDES := 10          # facetas de cada piso (low poly como la referencia)
const RINGS := 6
# pisos de abajo hacia arriba: [y abajo, y arriba, radio abajo, radio arriba]
const TIERS := [
	[1.05, 3.05, 2.65, 0.95],
	[2.35, 4.25, 2.05, 0.72],
	[3.60, 5.30, 1.50, 0.45],
	[4.75, 6.70, 0.92, 0.0],
]
const BULB_COLORS := [Color(1.0, 0.25, 0.25), Color(1.0, 0.82, 0.25), Color(0.30, 0.72, 1.0), Color(1.0, 0.45, 0.80), Color(1.0, 0.55, 0.15)]

var seed_val := 7


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var mi := MeshInstance3D.new()
	mi.mesh = _build_mesh(rng)
	var sm := ShaderMaterial.new()
	sm.shader = PINO_SH
	# borde negro como el resto de las cosas del juego (empuja desde el eje: la malla es de caras planas)
	var ol := ShaderMaterial.new()
	ol.shader = OUTLINE_SH
	ol.set_shader_parameter("outline_color", Color(0.07, 0.06, 0.11))
	ol.set_shader_parameter("outline_width", 0.09)
	ol.set_shader_parameter("radial", true)
	ol.set_shader_parameter("radial_center_y", 3.6)
	sm.next_pass = ol
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	_add_lights(rng)
	_add_star()


func _build_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # caras planas: se ven las facetas
	for ti in TIERS.size():
		var tr: Array = TIERS[ti]
		_tier(st, rng, ti, float(tr[0]), float(tr[1]), float(tr[2]), float(tr[3]))
	_trunk(st)
	st.generate_normals()
	return st.commit()


## Un piso: cono con la falda abierta hacia afuera y la orilla con piquitos colgando.
func _tier(st: SurfaceTool, rng: RandomNumberGenerator, ti: int, y0: float, y1: float, rb: float, rt: float) -> void:
	var twist := rng.randf() * TAU
	var lean := Vector2(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05))
	var grid: Array = []   # [ring][side] -> Vector3
	for r in RINGS + 1:
		var t := float(r) / float(RINGS)
		var row: Array = []
		for k in SIDES:
			var a := twist + TAU * float(k) / float(SIDES)
			var rad := rt + (rb - rt) * pow(1.0 - t, 1.35)
			var y := lerpf(y0, y1, t)
			if r == 0:
				# piquitos: cada otra esquina cuelga más
				y -= 0.22 if k % 2 == 0 else 0.02
				rad *= 1.04 if k % 2 == 0 else 0.97
			var p := Vector3(cos(a) * rad, y, sin(a) * rad)
			p.x += lean.x * (y - y0)
			p.z += lean.y * (y - y0)
			if rt <= 0.0 and r == RINGS:
				p = Vector3(lean.x * (y1 - y0), y1, lean.y * (y1 - y0))
			row.append(p)
		grid.append(row)
	var tier_a := float(ti) / 4.0
	for r in RINGS:
		var t0 := float(r) / float(RINGS)
		var t1 := float(r + 1) / float(RINGS)
		for k in SIDES:
			var k2 := (k + 1) % SIDES
			var g0 := float(k) / float(SIDES)
			var g1 := float(k + 1) / float(SIDES)
			var a: Vector3 = grid[r][k]
			var b: Vector3 = grid[r][k2]
			var c: Vector3 = grid[r + 1][k2]
			var d: Vector3 = grid[r + 1][k]
			_tri(st, a, c, b, [Color(t0, g0, 0, tier_a), Color(t1, g1, 0, tier_a), Color(t0, g1, 0, tier_a)])
			_tri(st, a, d, c, [Color(t0, g0, 0, tier_a), Color(t1, g0, 0, tier_a), Color(t1, g1, 0, tier_a)])
	# parte de abajo del piso (verde oscuro), de la orilla al tronco
	var inner_y := y0 + 0.35
	for k in SIDES:
		var k2 := (k + 1) % SIDES
		var a: Vector3 = grid[0][k]
		var b: Vector3 = grid[0][k2]
		var cen := Vector3(lean.x * 0.35, inner_y, lean.y * 0.35)
		_tri(st, a, b, cen, [Color(0, 0, 0.5, tier_a), Color(0, 0, 0.5, tier_a), Color(0, 0, 0.5, tier_a)])


func _trunk(st: SurfaceTool) -> void:
	var n := 8
	var r0 := 0.42
	var r1 := 0.32
	var h := 1.6
	for k in n:
		var a0 := TAU * float(k) / float(n)
		var a1 := TAU * float(k + 1) / float(n)
		var p0 := Vector3(cos(a0) * r0, 0.0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, 0.0, sin(a1) * r0)
		var q0 := Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var q1 := Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var g0 := float(k) / float(n)
		var g1 := float(k + 1) / float(n)
		_tri(st, p0, q1, p1, [Color(0, g0, 1, 0), Color(1, g1, 1, 0), Color(0, g1, 1, 0)])
		_tri(st, p0, q0, q1, [Color(0, g0, 1, 0), Color(1, g0, 1, 0), Color(1, g1, 1, 0)])
	# raíces: 4 cuñitas que salen del tronco
	for k in 4:
		var a := TAU * (float(k) + 0.3) / 4.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var base := dir * 0.3
		var tip := dir * 0.95 + Vector3(0, 0.02, 0)
		var top := dir * 0.32 + Vector3(0, 0.55, 0)
		var l := base + side * 0.2
		var rr := base - side * 0.2
		var cc := [Color(0, 0.1, 1, 0), Color(0.5, 0.3, 1, 0), Color(0, 0.6, 1, 0)]
		_tri(st, l, top, tip, cc)
		_tri(st, rr, tip, top, cc)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, cols: Array) -> void:
	st.set_color(cols[0]); st.add_vertex(a)
	st.set_color(cols[1]); st.add_vertex(b)
	st.set_color(cols[2]); st.add_vertex(c)


## Serie de foquitos: van en espiral por la orilla de cada piso; brillo de semitono encima.
func _add_lights(rng: RandomNumberGenerator) -> void:
	var pts: Array = []
	var cols: Array = []
	var i := 0
	for ti in 3:
		var tr: Array = TIERS[ti]
		var y0 := float(tr[0])
		var y1 := float(tr[1])
		var rb := float(tr[2])
		var rt := float(tr[3])
		var cnt := 9 - ti * 2
		for k in cnt:
			var a := TAU * (float(k) + rng.randf() * 0.3) / float(cnt) + float(ti) * 0.6
			var t := 0.12 + 0.30 * float(k) / float(cnt)   # va subiendo: espiral
			var rad := (rt + (rb - rt) * pow(1.0 - t, 1.35)) + 0.06
			pts.append(Vector3(cos(a) * rad, lerpf(y0, y1, t) + 0.05, sin(a) * rad))
			cols.append(BULB_COLORS[i % BULB_COLORS.size()])
			i += 1
	_multimesh(pts, cols, _sphere(0.13), FOCO_SH, 1.0)
	var halo := _multimesh(pts, cols, _quad(0.8), HALO_SH, 1.0)
	(halo.material_override as ShaderMaterial).set_shader_parameter("intensity", 0.75)


func _add_star() -> void:
	var y := float(TIERS[3][1]) + 0.25
	_multimesh([Vector3(0, y, 0)], [Color(1.0, 0.85, 0.3)], _star_mesh(), FOCO_SH, 0.0)
	_multimesh([Vector3(0, y, 0)], [Color(1.0, 0.8, 0.35)], _quad(2.2), HALO_SH, 0.0)
	# charco de luz cálida en el piso, alrededor del pino (también en semitono)
	var mm := _multimesh([Vector3(0, 0.03, 0)], [Color(1.0, 0.7, 0.35) * 0.3], _ground_quad(8.0), HALO_SH, 0.0)
	(mm.material_override as ShaderMaterial).set_shader_parameter("billboard", false)
	(mm.material_override as ShaderMaterial).set_shader_parameter("blink_speed", 0.8)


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


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	return s


func _quad(sz: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	return q


func _ground_quad(sz: float) -> PlaneMesh:
	var q := PlaneMesh.new()
	q.size = Vector2(sz, sz)
	return q


func _star_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = []
	for k in 10:
		var a := -PI * 0.5 + TAU * float(k) / 10.0
		var r := 0.55 if k % 2 == 0 else 0.24
		# un poco acostada para que se vea desde arriba (la cámara del juego ve casi de arriba)
		pts.append(Basis(Vector3.RIGHT, deg_to_rad(-55.0)) * Vector3(cos(a) * r, -sin(a) * r, 0.0))
	for k in 10:
		for z in [0.12, -0.12]:
			st.add_vertex(Basis(Vector3.RIGHT, deg_to_rad(-55.0)) * Vector3(0, 0, z))
			st.add_vertex(pts[k])
			st.add_vertex(pts[(k + 1) % 10])
	st.generate_normals()
	return st.commit()
