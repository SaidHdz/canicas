extends Node3D
class_name CoinFlip
## Volado con una moneda rancia: abollada, mordida, doblada y percudida. En cada cara va la
## foto de perfil de un jugador. Brinca girando, cae, tambalea y enseña quién rompe.
## Uso: var c := CoinFlip.new(); add_child(c); await c.flip(resultado, tex_a, tex_b, base, pico)

const SHADER := preload("res://assets/shaders/coin_rancia.gdshader")
const RADIUS := 3.6
const THICK := 0.4
const SEGS := 56

var _mesh_root: Node3D


func _ready() -> void:
	_mesh_root = Node3D.new()
	add_child(_mesh_root)
	var mesh := _build_mesh()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("seed", randf() * 10.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_root.add_child(mi)
	# contorno de tinta (casco invertido)
	var ink := MeshInstance3D.new()
	ink.mesh = mesh
	ink.scale = Vector3(1.05, 1.15, 1.05)
	var im := StandardMaterial3D.new()
	im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	im.albedo_color = Color(0.07, 0.05, 0.04)
	# la malla tiene el giro de caras al revés: con CULL_BACK quedan las de adentro (contorno)
	im.cull_mode = BaseMaterial3D.CULL_BACK
	ink.material_override = im
	ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_root.add_child(ink)
	set_meta("mat", mat)


func _rim_r(a: float, bite_a: float) -> float:
	var r := RADIUS
	# abolladuras suaves
	r *= 1.0 - 0.035 * sin(a * 3.0 + 1.3) - 0.02 * sin(a * 7.0 + 0.4) - 0.012 * sin(a * 13.0)
	# mordida: un pedazo redondo que falta
	var d := absf(wrapf(a - bite_a, -PI, PI))
	if d < 0.32:
		r -= 0.34 * sqrt(1.0 - (d / 0.32) * (d / 0.32))
	return r


func _bend(x: float, z: float) -> float:
	# doblada como si la hubieran pisado
	return 0.025 * x * x - 0.012 * x * z


func _build_mesh() -> ArrayMesh:
	var bite_a := randf() * TAU
	var pts: Array[Vector2] = []
	for i in range(SEGS):
		var a := TAU * float(i) / float(SEGS)
		pts.append(Vector2(cos(a), sin(a)) * _rim_r(a, bite_a))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := THICK * 0.5
	for face in [0, 1]:
		var sy := 1.0 if face == 0 else -1.0
		var tag := Color(0.0 if face == 0 else 1.0, 0, 0)
		for i in range(SEGS):
			var p0 := pts[i]
			var p1 := pts[(i + 1) % SEGS]
			var tri := [Vector2.ZERO, p0, p1] if face == 1 else [Vector2.ZERO, p1, p0]
			for v in tri:
				var vv: Vector2 = v
				st.set_color(tag)
				st.set_normal(Vector3(0, sy, 0))
				# cara de abajo con la imagen al derecho cuando la moneda se voltea sobre X
				var u := vv.x / (2.0 * RADIUS) + 0.5
				var w := vv.y / (2.0 * RADIUS) + 0.5
				st.set_uv(Vector2(u, w if face == 0 else 1.0 - w))
				st.add_vertex(Vector3(vv.x, sy * h + _bend(vv.x, vv.y), vv.y))
	for i in range(SEGS):
		var p0 := pts[i]
		var p1 := pts[(i + 1) % SEGS]
		var n0 := Vector3(p0.x, 0, p0.y).normalized()
		var n1 := Vector3(p1.x, 0, p1.y).normalized()
		var u0 := float(i) / float(SEGS)
		var u1 := float(i + 1) / float(SEGS)
		var a := Vector3(p0.x, h + _bend(p0.x, p0.y), p0.y)
		var b := Vector3(p1.x, h + _bend(p1.x, p1.y), p1.y)
		var c := Vector3(p1.x, -h + _bend(p1.x, p1.y), p1.y)
		var d := Vector3(p0.x, -h + _bend(p0.x, p0.y), p0.y)
		var quad := [[a, n0, Vector2(u0, 0)], [b, n1, Vector2(u1, 0)], [c, n1, Vector2(u1, 1)],
			[a, n0, Vector2(u0, 0)], [c, n1, Vector2(u1, 1)], [d, n0, Vector2(u0, 1)]]
		for qv in quad:
			st.set_color(Color(0.5, 0, 0))
			st.set_normal(qv[1])
			st.set_uv(qv[2])
			st.add_vertex(qv[0])
	return st.commit()


## result 0 = sale la cara de arriba (tex_a), 1 = la de abajo (tex_b).
func flip(result: int, tex_a: Texture2D, tex_b: Texture2D, base_y: float, peak_y: float) -> void:
	var mat: ShaderMaterial = get_meta("mat")
	mat.set_shader_parameter("face_a", tex_a)
	mat.set_shader_parameter("face_b", tex_b)
	var turns := 6
	var final_rx := TAU * turns + (0.0 if result == 0 else PI)
	position.y = base_y
	scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float) -> void:
		position.y = base_y + (peak_y - base_y) * 4.0 * t * (1.0 - t)
		_mesh_root.rotation.x = final_rx * (1.0 - pow(1.0 - t, 1.6))
		_mesh_root.rotation.z = sin(t * 9.0) * 0.12, 0.0, 1.0, 1.25)
	await tw.finished
	# tambaleo al caer (como moneda que da vueltas en la mesa)
	var wob := create_tween()
	wob.tween_method(func(t: float) -> void:
		var amp := 0.32 * (1.0 - t) * (1.0 - t)
		_mesh_root.rotation.x = final_rx + sin(t * 26.0) * amp
		_mesh_root.rotation.z = cos(t * 26.0) * amp, 0.0, 1.0, 0.55)
	await wob.finished
	_mesh_root.rotation = Vector3(final_rx, 0, 0)
