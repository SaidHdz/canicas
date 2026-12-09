extends RefCounted
class_name RailBuilder
## Banda "fusión": base + cojín continuos que siguen el contorno (esquinas redondeadas) y encima
## una fila de ladrillos rancios que doblan con la curva (alturas y tonos disparejos, ranuras).
## Todo sale en UNA malla (+ otra para el contorno de tinta con normales suaves).
## Atributos por vértice para el sombreador (rail_bricks.gdshader):
##   UV.x = tono (0..2), UV.y = parte (0 ladrillo, 1 base, 2 cojín)
##   UV2.x = índice del ladrillo, UV2.y = fase de "respiración"
##   COLOR.rg = dirección hacia afuera (x, z) * 0.5 + 0.5

const BRICK_LEN := 1.7
const BRICK_GAP := 0.1
const FILLET_R := 0.7
const BRICK_Y0 := 0.3     # donde arranca el ladrillo (se aplasta desde aquí)

# Perfiles (x = hacia afuera desde la cara interior, y = alto)
const PROF_CUSHION := [Vector2(0.0, -0.15), Vector2(0.0, 0.42), Vector2(0.06, 0.55), Vector2(0.18, 0.62),
	Vector2(0.3, 0.62), Vector2(0.3, -0.15)]
const PROF_BASE := [Vector2(0.3, -0.15), Vector2(0.3, 0.4), Vector2(0.36, 0.48), Vector2(1.12, 0.48),
	Vector2(1.2, 0.4), Vector2(1.2, -0.15)]
const PROF_BRICK := [Vector2(0.34, 0.3), Vector2(0.34, 0.98), Vector2(0.42, 1.1), Vector2(1.08, 1.1),
	Vector2(1.16, 0.98), Vector2(1.16, 0.3)]


## Redondea las esquinas que doblan más de ~15°. El radio se limita por el largo de los lados.
static func fillet(pts: Array, r: float = FILLET_R, segs: int = 4) -> Array:
	var out: Array = []
	var n := pts.size()
	for i in range(n):
		var p0: Vector2 = pts[(i - 1 + n) % n]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[(i + 1) % n]
		var a := (p0 - p1)
		var b := (p2 - p1)
		var la := a.length()
		var lb := b.length()
		if la < 0.01 or lb < 0.01:
			continue
		a /= la
		b /= lb
		var ang := acos(clampf(a.dot(b), -1.0, 1.0))
		if ang > deg_to_rad(165.0):
			out.append(p1)
			continue
		var d := r / tan(ang * 0.5)
		var lim := minf(la, lb) * 0.45
		var rr := r
		if d > lim:
			rr = lim * tan(ang * 0.5)
			d = lim
		var s := p1 + a * d
		var e := p1 + b * d
		var c := p1 + (a + b).normalized() * (rr / sin(ang * 0.5))
		var a0 := atan2(s.y - c.y, s.x - c.x)
		var a1 := atan2(e.y - c.y, e.x - c.x)
		var da := wrapf(a1 - a0, -PI, PI)
		for k in range(segs + 1):
			var t := a0 + da * float(k) / float(segs)
			out.append(c + Vector2(cos(t), sin(t)) * rr)
	return out


static func _signed_area(pts: Array) -> float:
	var s := 0.0
	for i in range(pts.size()):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


## Normal hacia afuera de un segmento (según el sentido del polígono).
static func _out(t: Vector2, ccw: bool) -> Vector2:
	return Vector2(t.y, -t.x) if ccw else Vector2(-t.y, t.x)


## Normales "a inglete" en cada punto de una polilínea (abierta o cerrada).
static func _normals(path: Array, closed: bool, ccw: bool) -> Array:
	var n := path.size()
	var out: Array = []
	for i in range(n):
		var segs: Array = []
		if closed or i > 0:
			var p: Vector2 = path[(i - 1 + n) % n]
			var t1: Vector2 = (path[i] - p)
			if t1.length() > 0.0001:
				segs.append(_out(t1.normalized(), ccw))
		if closed or i < n - 1:
			var q: Vector2 = path[(i + 1) % n]
			var t2: Vector2 = (q - path[i])
			if t2.length() > 0.0001:
				segs.append(_out(t2.normalized(), ccw))
		if segs.is_empty():
			out.append(Vector2.UP)
		elif segs.size() == 1:
			out.append(segs[0])
		else:
			var m: Vector2 = segs[0] + segs[1]
			var dd := 1.0 + (segs[0] as Vector2).dot(segs[1])
			out.append(m / maxf(dd, 0.5))   # inglete con tope
	return out


## Barre un perfil a lo largo de la polilínea. hscale escala la altura desde BRICK_Y0 (ladrillos).
static func _sweep(st: SurfaceTool, path: Array, nrm: Array, closed: bool, prof: Array,
		tone: float, part: float, brick_id: float, phase: float, hscale: float, caps: bool) -> void:
	var n := path.size()
	var rows: Array = []
	for i in range(n):
		var p: Vector2 = path[i]
		var o: Vector2 = nrm[i]
		var row: Array = []
		for q in prof:
			var v: Vector2 = q
			var y := v.y
			if hscale != 1.0:
				y = BRICK_Y0 + (y - BRICK_Y0) * hscale
			var w := p + o * v.x
			row.append(Vector3(w.x, y, w.y))
		rows.append(row)
	var dir_col := func(o: Vector2) -> Color:
		var on := o.normalized()
		return Color(on.x * 0.5 + 0.5, on.y * 0.5 + 0.5, 0.0, 1.0)
	var m := prof.size()
	var last := n if closed else n - 1
	for i in range(last):
		var j := (i + 1) % n
		var ci: Color = dir_col.call(nrm[i])
		var cj: Color = dir_col.call(nrm[j])
		for k in range(m - 1):
			var a: Vector3 = rows[i][k]
			var b: Vector3 = rows[i][k + 1]
			var c: Vector3 = rows[j][k + 1]
			var d: Vector3 = rows[j][k]
			for v in [[a, ci], [b, ci], [c, cj], [a, ci], [c, cj], [d, cj]]:
				st.set_color(v[1])
				st.set_uv(Vector2(tone, part))
				st.set_uv2(Vector2(brick_id, phase))
				st.add_vertex(v[0])
	if caps and not closed:
		for e in [0, n - 1]:
			var col: Color = dir_col.call(nrm[e])
			var r: Array = rows[e]
			for k in range(1, m - 1):
				var tri := [r[0], r[k], r[k + 1]] if e == n - 1 else [r[0], r[k + 1], r[k]]
				for v in tri:
					st.set_color(col)
					st.set_uv(Vector2(tone, part))
					st.set_uv2(Vector2(brick_id, phase))
					st.add_vertex(v)


## Construye la malla. Devuelve {mesh, outline, bricks: [{i, c: Vector2 (centro), out: Vector2}]}
static func build(poly: Array, rng_seed: int = 7) -> Dictionary:
	var path := fillet(poly)
	if _signed_area(path) < 0.0:
		path.reverse()      # siempre antihorario: el sentido de las caras queda igual en todas las mesas
	var ccw := true
	# el recorrido debe tener la cara interior hacia el centro; con el orden del polígono basta
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var results := {}
	var bricks: Array = []
	# largo acumulado
	var closed_pts: Array = path.duplicate()
	closed_pts.append(path[0])
	var acc: Array = [0.0]
	for i in range(1, closed_pts.size()):
		acc.append(float(acc[i - 1]) + (closed_pts[i] - closed_pts[i - 1]).length())
	var total: float = acc[acc.size() - 1]
	var at := func(sv: float) -> Vector2:
		for i in range(1, acc.size()):
			if float(acc[i]) >= sv:
				var t := (sv - float(acc[i - 1])) / maxf(0.000001, float(acc[i]) - float(acc[i - 1]))
				return (closed_pts[i - 1] as Vector2).lerp(closed_pts[i], t)
		return closed_pts[closed_pts.size() - 1]
	var nb := maxi(3, int(round(total / BRICK_LEN)))
	var step := total / float(nb)
	var plans: Array = []
	for k in range(nb):
		var s0 := float(k) * step + BRICK_GAP * 0.5
		var s1 := float(k + 1) * step - BRICK_GAP * 0.5
		var sub: Array = [at.call(s0)]
		for i in range(acc.size()):
			if float(acc[i]) > s0 and float(acc[i]) < s1:
				sub.append(closed_pts[i])
		sub.append(at.call(s1))
		var hs := rng.randf_range(0.86, 1.16) if k % 2 == 1 else rng.randf_range(0.95, 1.05)
		plans.append({"sub": sub, "hs": hs, "tone": float(rng.randi_range(0, 2)), "phase": rng.randf()})
	for outline in [false, true]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(0 if outline else 0xFFFFFFFF)
		var nrm_full := _normals(path, true, ccw)
		_sweep(st, path, nrm_full, true, PROF_CUSHION, 0.0, 2.0, -1.0, 0.0, 1.0, false)
		_sweep(st, path, nrm_full, true, PROF_BASE, 0.0, 1.0, -1.0, 0.0, 1.0, false)
		for k in range(plans.size()):
			var pl: Dictionary = plans[k]
			var sub: Array = pl["sub"]
			var nrm := _normals(sub, false, ccw)
			_sweep(st, sub, nrm, false, PROF_BRICK, float(pl["tone"]), 0.0, float(k), float(pl["phase"]), float(pl["hs"]), true)
			if not outline:
				var mid: Vector2 = sub[sub.size() / 2] if sub.size() > 2 else ((sub[0] as Vector2) + (sub[1] as Vector2)) * 0.5
				var mo: Vector2 = nrm[sub.size() / 2] if sub.size() > 2 else nrm[0]
				bricks.append({"i": k, "c": mid + mo.normalized() * 0.75, "out": mo.normalized()})
		if outline:
			st.index()
		st.generate_normals()
		results["outline" if outline else "mesh"] = st.commit()
	results["bricks"] = bricks
	return results
