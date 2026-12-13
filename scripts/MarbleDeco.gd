extends RefCounted
class_name MarbleDeco
## Piezas 3D de adorno para las skins "con relieve" (cactus, erizo, diablo). Son SOLO de vista: se
## cuelgan de la esfera que rueda y no tienen colisión, así que la canica choca igual que todas.
## Cada adorno es una sola malla (todas las púas juntas) con sombreado de caricatura y contorno.

const FLAT := preload("res://assets/shaders/deco_flat.gdshader")
const OUTLINE := preload("res://assets/shaders/toon_outline.gdshader")
const EYE := preload("res://assets/shaders/deco_eye.gdshader")

const KINDS := {"cactus": true, "erizo": true, "diablo": true, "ojotes": true}


static func has(kind: String) -> bool:
	return KINDS.has(kind)


## Arma el adorno para una esfera de radio r. Devuelve null si la skin no lleva.
static func build(kind: String, r: float, c1: Color, c2: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Deco"
	match kind:
		"cactus":
			# espinitas cortas en las costillas y una flor arriba
			var pts: Array = []
			for i in 8:
				var a := TAU * (float(i) + 0.5) / 8.0
				for j in 6:
					var y := lerpf(-0.78, 0.78, float(j) / 5.0)
					var rr := sqrt(1.0 - y * y)
					pts.append(Vector3(sin(a) * rr, y, cos(a) * rr))
			root.add_child(_mesh(_spikes(pts, r * 0.96, r * 0.42, r * 0.06), Color(0.98, 0.95, 0.82), 0.012))
			var flower := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = r * 0.2
			fm.height = r * 0.22
			flower.mesh = fm
			flower.position = Vector3(0, r * 1.0, 0)
			flower.material_override = _mat(Color(1.0, 0.45, 0.62), 0.02)
			root.add_child(flower)
			for k in 5:
				var pet := MeshInstance3D.new()
				var pm := SphereMesh.new()
				pm.radius = r * 0.13
				pm.height = r * 0.12
				pet.mesh = pm
				var a := TAU * float(k) / 5.0
				pet.position = Vector3(sin(a) * r * 0.18, r * 0.98, cos(a) * r * 0.18)
				pet.material_override = _mat(Color(1.0, 0.62, 0.75), 0.02)
				root.add_child(pet)
		"ojotes":
			# ojos de bulto justo donde la skin pinta las cuencas (esquinas de un cubo); el iris se
			# mueve y parpadea en su shader (deco_eye). La canica ya no pinta el ojo (eyes_3d).
			var k := 0
			for sx in [1.0, -1.0]:
				for sy in [1.0, -1.0]:
					for sz in [1.0, -1.0]:
						var n := Vector3(sx, sy, sz).normalized()
						var er := r * 0.34
						var eye := MeshInstance3D.new()
						var em := SphereMesh.new()
						em.radius = er
						em.height = er * 2.0
						em.radial_segments = 24
						em.rings = 12
						eye.mesh = em
						eye.position = n * (r * 0.86)
						# +Z del ojo hacia afuera, y "arriba" lo más parecido al arriba de la canica
						var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.FORWARD
						var xa := up.cross(n).normalized()
						eye.basis = Basis(xa, n.cross(xa), n)
						var m := ShaderMaterial.new()
						m.shader = EYE
						m.set_shader_parameter("iris_color", c2)
						m.set_shader_parameter("lid_color", c1.lerp(Color.WHITE, 0.35))
						m.set_shader_parameter("seed", float(k))
						var ol := ShaderMaterial.new()
						ol.shader = OUTLINE
						ol.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.10))
						ol.set_shader_parameter("outline_width", 0.018)
						m.next_pass = ol
						eye.material_override = m
						root.add_child(eye)
						k += 1
		"erizo":
			# púas largas por todos lados, oscuras con la punta clara
			var pts := _fib(70)
			root.add_child(_mesh(_spikes(pts, r * 0.95, r * 0.62, r * 0.065), c1.darkened(0.35), 0.014, c2.lightened(0.3)))
		"diablo":
			# la mascota de las bolsas: dos cuernos-tenaza, pelo crema alrededor y tenazas a los lados
			var red := Color(0.98, 0.4, 0.4)
			for sx in [-1.0, 1.0]:
				root.add_child(_mesh(_horn(Vector3(sx * 0.34, 0.86, 0.36).normalized() * r * 0.9, sx, r), red, 0.02))
				var claw := MeshInstance3D.new()
				var cm := SphereMesh.new()
				cm.radius = r * 0.34
				cm.height = r * 0.62
				claw.mesh = cm
				claw.position = Vector3(sx * r * 0.92, -r * 0.18, r * 0.18)
				claw.scale = Vector3(0.75, 1.0, 0.9)
				claw.material_override = _mat(red, 0.03)
				root.add_child(claw)
			var hair: Array = []
			for p: Vector3 in _fib(60):
				# alrededor de la cara: arriba y a los lados, nunca encima de ojos y boca
				if p.z > 0.55 and p.y < 0.62:
					continue
				if p.y < -0.45:
					continue
				hair.append(p)
			# mechones gruesos que caen (doblados hacia abajo) + el copetito de arriba
			var cream := Color(0.96, 0.91, 0.84)
			root.add_child(_mesh(_spikes(hair, r * 0.86, r * 0.5, r * 0.24, Vector3(0, -0.75, 0)), cream, 0.02))
			root.add_child(_mesh(_spikes([Vector3(0.08, 1, 0.25).normalized()], r * 0.9, r * 0.38, r * 0.09, Vector3(0, 0.2, 0.3)), cream, 0.02))
	return root


## Puntos repartidos parejo en la esfera (espiral de Fibonacci).
static func _fib(n: int) -> Array:
	var out: Array = []
	var ga := PI * (3.0 - sqrt(5.0))
	for i in n:
		var y := 1.0 - 2.0 * (float(i) + 0.5) / float(n)
		var rr := sqrt(maxf(1.0 - y * y, 0.0))
		out.append(Vector3(cos(ga * i) * rr, y, sin(ga * i) * rr))
	return out


## Conos (6 lados) que salen de la esfera en cada dirección; todos en una sola malla.
## tip_col: si se da, la punta va de ese color (con COLOR de vértice).
static func _spikes(dirs: Array, base_r: float, length: float, width: float, bend := Vector3.ZERO) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d: Vector3 in dirs:
		var n := d.normalized()
		var t := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
		var b := n.cross(t)
		var base := n * base_r
		var tip := base + (n + bend).normalized() * length
		var ring: Array = []
		for k in 6:
			var a := TAU * float(k) / 6.0
			ring.append(base + (t * cos(a) + b * sin(a)) * width)
		for k in 6:
			var p0: Vector3 = ring[k]
			var p1: Vector3 = ring[(k + 1) % 6]
			var fn := (p1 - p0).cross(tip - p0).normalized()
			if fn.dot(n) < 0.0 and fn.dot((p0 + p1) * 0.5 - base) < 0.0:
				fn = -fn
			st.set_color(Color(0, 0, 0, 0))
			st.set_normal(((p0 - base).normalized() + n * 0.3).normalized())
			st.add_vertex(p0)
			st.set_color(Color(1, 1, 1, 1))
			st.set_normal(n)
			st.add_vertex(tip)
			st.set_color(Color(0, 0, 0, 0))
			st.set_normal(((p1 - base).normalized() + n * 0.3).normalized())
			st.add_vertex(p1)
	return st.commit()


## Cuerno curvo: tubo que se adelgaza y se dobla hacia afuera y arriba.
static func _horn(start: Vector3, side: float, r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	var sides := 8
	var up := start.normalized()
	var ctrl := start + up * r * 0.55 + Vector3(side * r * 0.18, 0, 0)
	var end := start + up * r * 0.85 + Vector3(-side * r * 0.12, r * 0.1, r * 0.05)
	var rings: Array = []
	var centers: Array = []
	for i in segs + 1:
		var tt := float(i) / float(segs)
		var c := start.lerp(ctrl, tt).lerp(ctrl.lerp(end, tt), tt)
		centers.append(c)
	for i in segs + 1:
		var c: Vector3 = centers[i]
		var dir: Vector3 = (centers[mini(i + 1, segs)] - centers[maxi(i - 1, 0)]).normalized()
		var t := dir.cross(Vector3.FORWARD).normalized()
		if t.length_squared() < 0.01:
			t = dir.cross(Vector3.RIGHT).normalized()
		var b := dir.cross(t)
		var rad := lerpf(r * 0.17, r * 0.015, pow(float(i) / float(segs), 0.9))
		var ring: Array = []
		for k in sides:
			var a := TAU * float(k) / float(sides)
			var off := (t * cos(a) + b * sin(a))
			ring.append([c + off * rad, off])
		rings.append(ring)
	for i in segs:
		for k in sides:
			var a0: Array = rings[i][k]
			var a1: Array = rings[i][(k + 1) % sides]
			var b0: Array = rings[i + 1][k]
			var b1: Array = rings[i + 1][(k + 1) % sides]
			for v: Array in [a0, b0, a1, a1, b0, b1]:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	return st.commit()


static func _mesh(m: Mesh, col: Color, outline: float, tip := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _mat(col, outline, tip)
	return mi


static func _mat(col: Color, outline: float, tip := Color(0, 0, 0, 0)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FLAT
	m.set_shader_parameter("tint_color", col)
	var ol := ShaderMaterial.new()
	ol.shader = OUTLINE
	ol.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.10))
	ol.set_shader_parameter("outline_width", outline)
	m.next_pass = ol
	if tip.a > 0.0:
		m.set_shader_parameter("tip_color", tip)
		m.set_shader_parameter("tip_mix", 1.0)
	return m
