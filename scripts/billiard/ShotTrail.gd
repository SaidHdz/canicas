class_name ShotTrail
extends MeshInstance3D
## Estela de salida (efecto de disparo con estela): cinta plana en la mesa que va dejando el CAMINO
## de la tiradora (al rebotar dobla en la esquina, no gira toda de golpe) y se apaga cuando frena.
## La lanza `BilliardMatch._launch`.

const SHADER := preload("res://assets/shaders/vfx/vfx_estela.gdshader")
const STYLES := {"cometa": 0, "plasma": 1, "chispa": 2, "nube": 3, "lava": 4, "estrella": 5, "toxico": 6}
const HEAD_SHADER := preload("res://assets/shaders/vfx/vfx_estela_cabeza.gdshader")
const HEAD_R := 2.6   # el cuadro de la cabeza mide 2*HEAD_R radios de canica
const SECS := 2.6   # dura mientras la tiradora va rápido (se apaga antes si frena)

var m: Marble
var _busy := false   # en uso (si no, está escondida esperando el siguiente tiro)
var _sm: ShaderMaterial
var _t := 0.0
var _dir := Vector3.FORWARD
var _len := 0.0
var _path: Array[Vector3] = []   # camino que dejó la canica (el más nuevo primero)
var _im: ImmediateMesh
var _head: MeshInstance3D      # lo que envuelve a la canica (encima de ella)
var _head_sm: ShaderMaterial

const MAX_LEN := 9.0             # largo máximo de la cola (sigue el camino, así que puede ser larga)
const STEP := 0.12               # cada cuánto se guarda un punto del camino


static func is_trail(fx_id: String) -> bool:
	return STYLES.has(fx_id)


## Pool: las estelas que ya se apagaron se quedan escondidas en `parent` y se reusan en el siguiente tiro
## (no se crean ni se borran nodos en cada tiro).
static func spawn(parent: Node, marble: Marble, fx_id: String, dir: Vector3) -> void:
	if not STYLES.has(fx_id) or not is_instance_valid(marble) or not is_instance_valid(parent):
		return
	var s: ShotTrail = null
	for c in parent.get_children():
		if c is ShotTrail and not (c as ShotTrail)._busy:
			s = c
			break
	if s == null:
		s = ShotTrail.new()
		s._im = ImmediateMesh.new()
		s.mesh = s._im
		s.top_level = true
		s._sm = ShaderMaterial.new()
		s._sm.shader = SHADER
		s.material_override = s._sm
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.extra_cull_margin = 6.0
		parent.add_child(s)
		s._head = make_head(fx_id, marble.marble_color)
		s._head_sm = s._head.material_override
		s._head.top_level = true
		s.add_child(s._head)
	s.m = marble
	s._busy = true
	s._t = 0.0
	s._len = 0.0
	s._path.clear()
	s._dir = Vector3(dir.x, 0, dir.z).normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var st := int(STYLES[fx_id])
	for sm: ShaderMaterial in [s._sm, s._head_sm]:
		sm.set_shader_parameter("style", st)
		sm.set_shader_parameter("seed", randf() * 30.0)
		sm.set_shader_parameter("tint", marble.marble_color)
		sm.set_shader_parameter("life", 0.0)
	s.visible = true
	s.set_process(true)
	s._mute_ribbon()
	s._place()


## Se apaga y queda lista para el siguiente tiro (en vez de borrarse).
func _retire() -> void:
	_busy = false
	m = null
	_path.clear()
	_im.clear_surfaces()
	visible = false
	set_process(false)


## Cuadro acostado que envuelve a la canica (se dibuja encima de ella, el centro queda libre).
static func make_head(fx_id: String, col: Color, radius := Marble.MARBLE_RADIUS) -> MeshInstance3D:
	var h := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * radius * HEAD_R * 2.0
	h.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = HEAD_SHADER
	sm.set_shader_parameter("style", int(STYLES.get(fx_id, 0)))
	sm.set_shader_parameter("seed", randf() * 30.0)
	sm.set_shader_parameter("tint", col)
	sm.set_shader_parameter("quad_r", HEAD_R)
	sm.render_priority = 2
	h.material_override = sm
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return h


## Pone la cabeza sobre la canica, con su "atrás" (+Z local) hacia donde queda la cola.
static func orient_head(h: Node3D, at: Vector3, dir: Vector3) -> void:
	var back := -Vector3(dir.x, 0.0, dir.z).normalized()
	if back.length_squared() < 0.5:
		back = Vector3.BACK
	h.global_transform = Transform3D(Basis(Vector3.UP.cross(back), Vector3.UP, back), at)


## La estela normal de la canica se apaga: o sale la estela de salida o la normal, nunca las dos.
func _mute_ribbon() -> void:
	if is_instance_valid(m) and m.ribbon:
		m.ribbon.mute_time = 0.25
		m.ribbon.mute_until_slow = true


func _process(delta: float) -> void:
	_t += delta
	_mute_ribbon()
	var alive := is_instance_valid(m) and not m.is_eliminated
	var speed := 0.0
	if alive:
		var v := m.vis_vel()
		v.y = 0.0
		speed = v.length()
		if speed > 0.6:
			_dir = v / speed
	# largo según la velocidad (y se encoge al apagarse)
	var target := clampf(speed * 0.6, 0.0, MAX_LEN) if alive else 0.0
	_len = lerpf(_len, target, clampf(delta * 14.0, 0.0, 1.0))
	var life := 1.0 - smoothstep(SECS * 0.7, SECS, _t)
	life *= clampf(speed / 2.5, 0.0, 1.0) if alive else 0.0
	_sm.set_shader_parameter("life", life)
	if _head_sm:
		_head_sm.set_shader_parameter("life", life * smoothstep(0.0, 0.12, _t))   # la cabeza aparece rápido, no de golpe
	if (_t > SECS or (_t > 0.15 and life < 0.02)):
		_retire()
		return
	_place()


func _place() -> void:
	if not is_instance_valid(m):
		return
	var R := Marble.MARBLE_RADIUS
	var p := m.global_position
	if _head:
		orient_head(_head, p, _dir)
	var head := Vector3(p.x, p.y - R * 0.75, p.z) + _dir * R * 0.3   # pegada al tapete (aunque la mesa esté chueca)
	# guarda el camino: un punto fijo cada STEP por donde pasó (la cabeza va aparte, pegada a la canica).
	# Antes el último punto se arrastraba con la canica cuando iba lenta y la cola quedaba recta.
	if _path.is_empty() or _path[0].distance_to(head) > STEP:
		_path.push_front(head)
	var L := maxf(_len, 0.05)
	# recorre el camino hacia atrás hasta juntar el largo L; lo que sobra se tira
	var pts: Array[Vector3] = [head]
	var ds: Array[float] = [0.0]
	var acc := 0.0
	for i in range(0, _path.size()):
		var a := pts[pts.size() - 1]
		var b := _path[i]
		var seg := a.distance_to(b)
		if seg < 0.0001:
			continue
		if acc + seg >= L:
			pts.append(a.lerp(b, (L - acc) / seg))
			ds.append(L)
			acc = L
			_path.resize(i + 1)
			break
		acc += seg
		pts.append(b)
		ds.append(acc)
	# la cola nunca es más larga que el camino que de verdad recorrió: nace en el punto de salida y va creciendo
	var Lv := minf(L, acc)
	_im.clear_surfaces()
	if pts.size() < 2 or Lv < 0.05:
		return
	var hw := R * 1.7
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(pts.size()):
		# dirección del camino en este punto (promedio con los vecinos: dobla suave en las esquinas)
		var ahead := pts[maxi(i - 1, 0)]
		var behind := pts[mini(i + 1, pts.size() - 1)]
		var tg := ahead - behind
		tg.y = 0.0
		if tg.length_squared() < 0.000001:
			tg = _dir
		var side := Vector3.UP.cross(tg.normalized())
		var v := ds[i] / Lv
		_im.surface_set_uv(Vector2(0.0, v))
		_im.surface_add_vertex(pts[i] - side * hw)
		_im.surface_set_uv(Vector2(1.0, v))
		_im.surface_add_vertex(pts[i] + side * hw)
	_im.surface_end()
