extends Node3D
class_name CoinFlip
## Volado con una moneda rancia: abollada, mordida, doblada y percudida. En cada cara va la
## foto de perfil de un jugador. Brinca girando, cae, tambalea y enseña quién rompe.
## Uso: var c := CoinFlip.new(); add_child(c); await c.flip(resultado, tex_a, tex_b, base, pico)

const SHADER := preload("res://assets/shaders/coin_rancia.gdshader")
const RADIUS := 3.6
const THICK := 0.72          # moneda gorda: se ve el canto al girar (no parece papel)
const LIP := 0.11            # aro levantado de cada cara
const SEGS := 56

signal landed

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


## Perfil de cada cara: [radio relativo, altura extra]. Centro hundido, escalón, aro levantado
## y bisel hacia el canto: así se ve como moneda acuñada y no como disco plano.
const PROFILE := [[0.0, 0.0], [0.80, 0.0], [0.84, 1.0], [0.95, 1.0], [1.0, 0.45]]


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
		for ring in range(PROFILE.size() - 1):
			var f0: float = PROFILE[ring][0]
			var f1: float = PROFILE[ring + 1][0]
			var y0: float = h + LIP * float(PROFILE[ring][1])
			var y1: float = h + LIP * float(PROFILE[ring + 1][1])
			for i in range(SEGS):
				var q0 := pts[i]
				var q1 := pts[(i + 1) % SEGS]
				var A := [q0 * f0, y0]
				var B := [q1 * f0, y0]
				var C := [q1 * f1, y1]
				var D := [q0 * f1, y1]
				# normal del anillo: inclinada según la pendiente (escalón/bisel)
				var mid := (q0 + q1) * 0.5
				var radial := Vector3(mid.x, 0, mid.y).normalized()
				var dr := maxf((f1 - f0) * mid.length(), 0.001)
				var slope := (y1 - y0) / dr
				var nrm := (Vector3(0, 1, 0) - radial * slope).normalized()
				nrm.y *= sy
				var tris := [A, B, C, A, C, D] if face == 0 else [A, C, B, A, D, C]
				if ring == 0:
					tris = [A, C, D] if face == 0 else [A, D, C]
				for v in tris:
					var vv: Vector2 = v[0]
					var yy: float = v[1]
					st.set_color(tag)
					st.set_normal(nrm)
					var u := vv.x / (2.0 * RADIUS) + 0.5
					var w := vv.y / (2.0 * RADIUS) + 0.5
					st.set_uv(Vector2(u, w if face == 0 else 1.0 - w))
					st.add_vertex(Vector3(vv.x, sy * yy + _bend(vv.x, vv.y), vv.y))
	var he := h + LIP * float(PROFILE[PROFILE.size() - 1][1])
	for i in range(SEGS):
		var p0 := pts[i]
		var p1 := pts[(i + 1) % SEGS]
		var n0 := Vector3(p0.x, 0, p0.y).normalized()
		var n1 := Vector3(p1.x, 0, p1.y).normalized()
		var u0 := float(i) / float(SEGS)
		var u1 := float(i + 1) / float(SEGS)
		var a := Vector3(p0.x, he + _bend(p0.x, p0.y), p0.y)
		var b := Vector3(p1.x, he + _bend(p1.x, p1.y), p1.y)
		var c := Vector3(p1.x, -he + _bend(p1.x, p1.y), p1.y)
		var d := Vector3(p0.x, -he + _bend(p0.x, p0.y), p0.y)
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
	# cada volado gira distinto: vueltas, ladeo, bamboleo y duración al azar
	var turns := randi_range(4, 8)
	var final_rx := TAU * turns + (0.0 if result == 0 else PI)
	var tilt := randf_range(0.35, 0.8) * (1.0 if randf() < 0.5 else -1.0)
	var prec := randf_range(3.0, 7.0)
	var wob_amp := randf_range(0.2, 0.45)
	var yaw0 := randf() * TAU
	var dur := randf_range(1.05, 1.4)
	position.y = base_y
	scale = Vector3.ONE * 0.2
	var pose := func(t: float) -> void:
		position.y = base_y + (peak_y - base_y) * 4.0 * t * (1.0 - t)
		_mesh_root.rotation.x = final_rx * (1.0 - pow(1.0 - t, 1.6))
		# eje ladeado y bamboleando: al ponerse de canto se ve el grosor, no una línea
		_mesh_root.rotation.y = yaw0 * (1.0 - t) + tilt * (1.0 - t) + sin(t * prec) * 0.25 * (1.0 - t)
		_mesh_root.rotation.z = wob_amp * sin(t * prec * 1.4) * (1.0 - t * 0.7)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# casi todo el vuelo normal...
	tw.tween_method(pose, 0.0, 0.8, dur * 0.62)
	# ...y en cámara lenta justo antes de caer (suspenso de quién rompe)
	tw.tween_method(pose, 0.8, 0.93, dur * 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(pose, 0.93, 1.0, dur * 0.12)
	await tw.finished
	# tambaleo al caer (como moneda que da vueltas en la mesa)
	var wob := create_tween()
	wob.tween_method(func(t: float) -> void:
		var amp := 0.32 * (1.0 - t) * (1.0 - t)
		_mesh_root.rotation.x = final_rx + sin(t * 26.0) * amp
		_mesh_root.rotation.z = cos(t * 26.0) * amp, 0.0, 1.0, 0.55)
	await wob.finished
	_mesh_root.rotation = Vector3(final_rx, 0, 0)
	landed.emit()
