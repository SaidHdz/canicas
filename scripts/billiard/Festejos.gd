extends Node2D
class_name Festejos
## Festejos meme al meter canica (todo 2D, barato):
##   "ovni"   — llega el OVNI del gato alien (modelo 3D), abduce la canica y la mete en tu botella
##   "kaboom" — bola de fuego realista (shader) saliendo del hoyo, del tamaño del hoyo
##   "faahhh" — letrero gigante "FAAAHHH" con su sonido (assets/festejos/faahhh.*)
##   "nuclear" — hongo nuclear visto desde arriba (como la cámara): destello, onda con polvo y sombrero que se enrolla
##   "tentaculos" — (lo arma BilliardMatch._festejo_tentacle con el tentáculo 3D; aquí solo está en la lista)

const KINDS := ["kaboom", "faahhh", "nuclear", "ovni", "scuba", "aplauso", "tentaculos"]
## Los que llevan ellos mismos la canica al envase (llaman on_done al llegar; reemplazan el vuelo normal)
const CARRIERS := ["ovni"]
## Gatito scuba: tira de 36 cuadros (15 por segundo) recortada del video de pantalla verde, con borde de tinta
const SCUBA_TEX := preload("res://assets/festejos/scuba_cat.png")
const SCUBA_CELL := Vector2(138, 200)
const SCUBA_N := 36
const SCUBA_COLS := 8
const SCUBA_FPS := 15.0
const SCUBA_SECS := 2.2
## Gato aplaudiendo: aplaude dos veces (31 cuadros) y luego saluda con la pata a la cámara (27 cuadros); se brinca
## la parte donde se lame la pata. Sonido de los aplausos. Todo a x1.3 (26 fps), una sola vez, ~2.2 s.
const CLAP_TEX := preload("res://assets/festejos/aplauso_cat.png")
const CLAP_SFX := preload("res://assets/festejos/aplauso.wav")
const CLAP_CELL := Vector2(245, 260)
const CLAP_N := 58
const CLAP_COLS := 8
const CLAP_FPS := 26.0
const CLAP_FEET := 215.0 / 260.0   # renglón de los pies dentro del cuadro (la pata del saludo baja más)
const CLAP_BODY := 206.0 / 260.0   # alto del gato parado (cabeza a pies) dentro del cuadro
const UFO_MODEL := "res://assets/models/ovni_gato.glb"
const UFO_BOX := Vector2(300, 560)   # recuadro del ovni 3D (alto: el rayo baja hasta la canica dentro de la misma vista)
const UFO_REF_H := 240.0             # alto con el que se ajustó el tamaño del gato (la cámara abre más para no cambiarlo)
const UFO_LIFT := 28.8               # el centro del ovni queda así de arriba del punto _ufo
const BEAM_DEPTH := 3.0              # qué tan abajo del ovni (en su mundo 3D) queda el piso del rayo
const BEAM_SH := preload("res://assets/shaders/vfx/ovni_rayo.gdshader")
const SPOT_SH := preload("res://assets/shaders/vfx/ovni_piso.gdshader")
const INK := Color(0.07, 0.04, 0.1)
const DIR := "res://assets/festejos/"
const FIRE := preload("res://assets/shaders/explosion_fire.gdshader")
const BOOM_SFX := preload("res://assets/festejos/explosion.wav")
const NUKE := preload("res://assets/shaders/nuclear_top.gdshader")


var kind := ""
var hole_px := 60.0     # diámetro del hoyo en pantalla
var _t := 0.0
var _a := Vector2.ZERO        # punto del hoyo (pantalla)
var _b := Vector2.ZERO        # boca de la botella
var _col := Color.WHITE
var _done: Callable
var _ufo := Vector2.ZERO
var _beam := 0.0
var _dot := Vector2.ZERO
var _dot_on := false
var _seed := 0
var _flash := 0.0          # nuclear: destello blanco
var _ufo_view: SubViewportContainer = null
var _ufo_model: Node3D = null
var _ufo_prev := Vector2.ZERO
var _ufo_cam: Camera3D = null
var _beam3d: MeshInstance3D = null
var _spot3d: MeshInstance3D = null
var _manual := false       # ovni manejado desde fuera (Tazo Abducción): sin la animación del festejo
var _dot_r := 12.0
var _pop := 0.0            # gatito scuba: qué tanto ha salido (0 a 1)


## kind "ovni" llama on_done al dejar la canica en la botella (reemplaza el vuelo normal).
static func play(parent: Node, p_kind: String, at: Vector2, bottle: Vector2, col: Color, on_done: Callable = Callable(), p_hole_px: float = 60.0) -> Festejos:
	var f := Festejos.new()
	f.hole_px = p_hole_px
	f.kind = p_kind
	f._a = at
	f._b = bottle
	f._col = col
	f._done = on_done
	f._seed = randi() % 1000
	parent.add_child(f)
	f._start()
	return f


## El mismo ovni del festejo, pero quieto: quien lo crea lo mueve (`_ufo`), prende el rayo (`_beam`, que
## baja hasta `_a`) y la bolita (`_dot`, `_dot_on`, `_col`). Lo usa el Tazo Abducción (misma vista que el festejo).
static func ufo_rig(parent: Node, p_hole_px: float = 60.0) -> Festejos:
	var f := Festejos.new()
	f.hole_px = p_hole_px
	f.kind = "ovni"
	f._manual = true
	parent.add_child(f)
	f._make_ufo_view()
	f._ufo = Vector2(-260, -200)
	f._ufo_prev = f._ufo
	return f


static func _find(base: String, exts: Array) -> String:
	for e in exts:
		if ResourceLoader.exists(DIR + base + "." + e):
			return DIR + base + "." + e
	return ""


func _start() -> void:
	match kind:
		"ovni":
			_dot_r = clampf(hole_px * 0.22, 9.0, 16.0)
			_make_ufo_view()
			_ufo = Vector2(_a.x + 260.0, -120.0)
			_dot = _a
			_dot_on = true
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(self, "_ufo", _a + Vector2(0, -170), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "_beam", 1.0, 0.12)
			tw.tween_property(self, "_dot", _a + Vector2(0, -150), 0.45).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(func() -> void: _dot_on = false)
			tw.tween_property(self, "_beam", 0.0, 0.1)
			tw.tween_property(self, "_ufo", _b + Vector2(0, -40), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			tw.tween_callback(func() -> void:
				_dot = _b + Vector2(0, -20)
				_dot_on = true)
			tw.tween_property(self, "_dot", _b, 0.14)
			tw.tween_callback(func() -> void:
				_dot_on = false
				if _done.is_valid():
					_done.call())
			tw.tween_property(self, "_ufo", Vector2(-200, -200), 0.35).set_ease(Tween.EASE_IN)
			tw.tween_callback(_finish_ufo)
		"tentaculos":
			queue_free()   # este lo arma BilliardMatch en 3D
		"kaboom":
			# bola de fuego con shader (como el video de pantalla verde)
			var cr := ColorRect.new()
			cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			# el fuego llega a ~1.2x el hoyo; el quad es un poco mayor por los bordes turbulentos
			var q := hole_px * 1.6 * 1.15
			cr.size = Vector2(q, q)
			cr.position = _a - cr.size * 0.5
			var sm := ShaderMaterial.new()
			sm.shader = FIRE
			sm.set_shader_parameter("seed", randf() * 50.0)
			cr.material = sm
			add_child(cr)
			var boom := AudioStreamPlayer.new()
			boom.bus = "Master"
			boom.stream = BOOM_SFX
			add_child(boom)
			boom.play()
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_method(func(v: float) -> void:
				sm.set_shader_parameter("progress", v)
				_t = v, 0.0, 1.0, 1.25)
			tw.tween_callback(func() -> void:
				cr.visible = false
				if boom.playing:
					await boom.finished
				queue_free())
		"nuclear":
			_flash = 1.0
			_sfx(BOOM_SFX, 0.55, 2.0)
			_start_shader(NUKE, Vector2(5.6, 5.6), 0.62, 1.8, 0.27)   # chico y corto: que no tape la mesa
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(self, "_flash", 0.0, 0.3)
		"scuba":
			# sale brincando junto al hoyo, baila un ratito y se mete
			_t = randf() * 2.0
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(self, "_pop", 1.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_interval(SCUBA_SECS)
			tw.tween_property(self, "_pop", 0.0, 0.16).set_ease(Tween.EASE_IN)
			tw.tween_callback(queue_free)
		"aplauso":
			# sale de golpe, aplaude, saluda con la pata (una sola vez) y se va
			_t = 0.0
			_sfx(CLAP_SFX, 1.0, 0.0)
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(self, "_pop", 1.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_interval(CLAP_N / CLAP_FPS - 0.24)
			tw.tween_property(self, "_pop", 0.0, 0.12).set_ease(Tween.EASE_IN)
			tw.tween_callback(queue_free)
		"faahhh":
			var snd := _find("faahhh", ["ogg", "wav", "mp3"])
			var p := AudioStreamPlayer.new()
			p.bus = "Master"
			if snd != "":
				p.stream = load(snd)
			else:
				p.stream = load("res://assets/sfx/bumper_ping.wav")
				p.pitch_scale = 0.45
			add_child(p)
			p.play()
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(self, "_t", 1.0, 1.2)
			tw.tween_callback(func() -> void:
				kind = ""   # deja de dibujar; se borra cuando acabe el audio
				if p.playing:
					await p.finished
				queue_free())


func _process(delta: float) -> void:
	if kind == "scuba" or kind == "aplauso":
		_t += delta
	if kind == "ovni":
		_t += delta
		if _ufo_view:
			var u := _ufo + Vector2(0, sin(_t * 9.0) * 4.0)
			_ufo_view.position = u - Vector2(0, UFO_LIFT) - UFO_BOX * 0.5
			if _ufo_model:
				_ufo_model.rotation.y = sin(_t * 3.0) * 0.35   # se mece; el gato siempre ve a la cámara
				# se ladea hacia donde va
				_ufo_model.rotation.z = clampf((_ufo.x - _ufo_prev.x) * -0.012, -0.35, 0.35)
			_ufo_prev = _ufo
			_place_beam3d()
	queue_redraw()


## El rayo en 3D: del fondo del platillo hasta el punto del piso que en pantalla cae en _a.
func _place_beam3d() -> void:
	if not _beam3d or not _ufo_cam:
		return
	var on := _beam > 0.01
	_beam3d.visible = on
	_spot3d.visible = on
	if not on:
		return
	(_beam3d.material_override as ShaderMaterial).set_shader_parameter("k", _beam)
	(_spot3d.material_override as ShaderMaterial).set_shader_parameter("k", _beam)
	var px := _a + Vector2(0, 6) - _ufo_view.position
	var o := _ufo_cam.project_ray_origin(px)
	var n := _ufo_cam.project_ray_normal(px)
	if absf(n.y) < 0.001:
		return
	var ground := o + n * ((-BEAM_DEPTH - o.y) / n.y)
	var top := Vector3(0, -0.2, 0)
	var axis := top - ground
	var x := axis.cross(Vector3.FORWARD)
	if x.length_squared() < 0.0001:
		x = axis.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(axis).normalized()
	_beam3d.transform = Transform3D(Basis(x, axis, z), (top + ground) * 0.5)
	_spot3d.position = ground + Vector3(0, 0.01, 0)


func _sfx(stream: AudioStream, pitch: float, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.bus = "Master"
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = db
	add_child(p)
	p.play()


## Un quad con shader parado sobre el hoyo (size en "hoyos"; bottom = dónde queda el hoyo en UV.y).
func _start_shader(sh: Shader, size: Vector2, bottom: float, secs: float, keep_r := 0.0) -> ShaderMaterial:
	var cr := ColorRect.new()
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cr.size = size * hole_px
	var at := _a
	if keep_r > 0.0:
		# que la nube (radio keep_r del cuadro) no se salga de la pantalla en los hoyos de las esquinas
		var vr := get_viewport_rect().size
		var r := keep_r * cr.size.x
		at.x = clampf(at.x, r, vr.x - r)
		at.y = clampf(at.y, r + cr.size.y * 0.17, vr.y)
	cr.position = at - Vector2(cr.size.x * 0.5, cr.size.y * bottom)
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("seed", randf() * 50.0)
	cr.material = sm
	add_child(cr)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void:
		sm.set_shader_parameter("progress", v)
		_t = v, 0.0, 1.0, secs)
	tw.tween_callback(queue_free)
	return sm


func _draw() -> void:
	match kind:
		"ovni":
			_draw_ovni()
		"kaboom":
			_draw_kaboom()
		"faahhh":
			_draw_faahhh()
		"nuclear":
			_draw_nuclear()
		"scuba":
			_draw_scuba()
		"aplauso":
			_draw_aplauso()


func _draw_scuba() -> void:
	if _pop <= 0.01:
		return
	var fr := int(_t * SCUBA_FPS) % SCUBA_N
	var src := Rect2(Vector2(fr % SCUBA_COLS, fr / SCUBA_COLS) * SCUBA_CELL, SCUBA_CELL)
	var h := clampf(hole_px * 2.7, 140.0, 200.0) * _pop
	var w := h * SCUBA_CELL.x / SCUBA_CELL.y
	var feet := _a + Vector2(0, -hole_px * 0.1)
	# sombrita en el piso
	_ellipse(feet + Vector2(0, -h * 0.03), Vector2(w * 0.34, h * 0.06), Color(INK, 0.35 * _pop))
	draw_texture_rect_region(SCUBA_TEX, Rect2(feet - Vector2(w * 0.5, h * 0.97), Vector2(w, h)), src)


func _draw_aplauso() -> void:
	if _pop <= 0.01:
		return
	var fr := mini(int(_t * CLAP_FPS), CLAP_N - 1)
	var src := Rect2(Vector2(fr % CLAP_COLS, fr / CLAP_COLS) * CLAP_CELL, CLAP_CELL)
	var body := clampf(hole_px * 2.6, 135.0, 190.0) * _pop
	var h := body / CLAP_BODY
	var w := h * CLAP_CELL.x / CLAP_CELL.y
	var feet := _a + Vector2(0, -hole_px * 0.1)
	_ellipse(feet + Vector2(0, -body * 0.03), Vector2(body * 0.26, body * 0.06), Color(INK, 0.35 * _pop))
	draw_texture_rect_region(CLAP_TEX, Rect2(feet - Vector2(w * 0.5, h * CLAP_FEET), Vector2(w, h)), src)


func _draw_nuclear() -> void:
	if _flash > 0.0:
		# destello solo alrededor del hoyo (antes era toda la pantalla)
		var r := hole_px * (2.2 + 1.6 * (1.0 - _flash))
		draw_circle(_a, r, Color(1, 0.98, 0.9, _flash * 0.35))
		draw_circle(_a, r * 0.6, Color(1, 0.98, 0.9, _flash * 0.6))


func _draw_ovni() -> void:
	if _beam > 0.01 and not _beam3d:
		_draw_beam(_ufo + Vector2(0, 16), _a + Vector2(0, 6), _beam)   # sin modelo: rayo plano
	if _dot_on:
		draw_circle(_dot, _dot_r + 3.0, INK)
		draw_circle(_dot, _dot_r, _col)
		draw_circle(_dot + Vector2(-0.33, -0.33) * _dot_r, _dot_r * 0.33, Color(1, 1, 1, 0.7))
	if _ufo_view:
		return
	var u := _ufo + Vector2(0, sin(_t * 9.0) * 4.0)
	# cúpula
	draw_circle(u + Vector2(0, -10), 30.0, INK)
	draw_circle(u + Vector2(0, -10), 26.0, Color(0.6, 0.95, 1.0, 0.9))
	draw_circle(u + Vector2(-9, -20), 8.0, Color(1, 1, 1, 0.7))
	# alien
	draw_circle(u + Vector2(0, -8), 11.0, Color(0.45, 0.9, 0.4))
	draw_circle(u + Vector2(-4, -10), 3.5, INK)
	draw_circle(u + Vector2(4, -10), 3.5, INK)
	# plato
	_ellipse(u + Vector2(0, 6), Vector2(66, 20), INK)
	_ellipse(u + Vector2(0, 4), Vector2(60, 15), Color(0.72, 0.74, 0.8))
	_ellipse(u + Vector2(0, 0), Vector2(60, 9), Color(0.85, 0.87, 0.92))
	for i in range(5):
		var on := int(_t * 10.0 + i) % 2 == 0
		draw_circle(u + Vector2(-40 + i * 20, 8), 4.5, Color(1, 0.85, 0.2) if on else Color(1, 0.35, 0.4))


## Pool del ovni: al acabar, su vista (mundo 3D con el gato) se esconde en un nodo "UfoPool" del padre y
## el siguiente festejo la reusa (no se arma otro mundo 3D ni se instancia el modelo cada vez).
func _ufo_pool(create: bool) -> Control:
	var par := get_parent()
	if par == null:
		return null
	var pool := par.get_node_or_null("UfoPool") as Control
	if pool == null and create:
		pool = Control.new()
		pool.name = "UfoPool"
		pool.visible = false
		pool.mouse_filter = Control.MOUSE_FILTER_IGNORE
		par.add_child(pool)
	return pool


func _finish_ufo() -> void:
	var pool := _ufo_pool(true)
	if pool and _ufo_view and is_instance_valid(_ufo_view):
		_beam3d.visible = false
		_spot3d.visible = false
		(_ufo_view.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
		_ufo_view.reparent(pool, false)
		_ufo_view = null
	queue_free()


## El ovni de verdad (modelo 3D del gato alien) en su propio mundo, dibujado en un recuadro transparente.
func _make_ufo_view() -> void:
	if not ResourceLoader.exists(UFO_MODEL):
		return
	var pool := _ufo_pool(false)
	if pool and pool.get_child_count() > 0:
		var spare := pool.get_child(0) as SubViewportContainer
		spare.reparent(self, false)
		(spare.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_ufo_view = spare
		_ufo_model = spare.get_meta("model")
		_ufo_cam = spare.get_meta("cam")
		_beam3d = spare.get_meta("beam")
		_spot3d = spare.get_meta("spot")
		return
	var c := SubViewportContainer.new()
	c.stretch = true
	c.size = UFO_BOX
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# la luz semitransparente del rayo sale premultiplicada del fondo transparente: sin esto se ve gris
	var cm := CanvasItemMaterial.new()
	cm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	c.material = cm
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.size = Vector2i(UFO_BOX)
	vp.msaa_3d = Viewport.MSAA_2X
	c.add_child(vp)
	var model: Node3D = (load(UFO_MODEL) as PackedScene).instantiate()
	vp.add_child(model)
	# el rayo lo dibuja el festejo en 2D (llega hasta la canica); el del modelo se queda escondido
	var hz := model.find_child("ovni_haz", true, false)
	if hz:
		hz.visible = false
	var cam := Camera3D.new()
	# misma escala que antes (30° en 240 px de alto): el recuadro más alto solo deja ver más abajo
	cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(15.0)) * UFO_BOX.y / UFO_REF_H))
	# misma inclinación que la cámara del juego (~65°)
	var eye := Vector3(0, 6.2, 2.9)
	cam.transform = Transform3D(Basis.looking_at(-eye.normalized(), Vector3.UP), eye)
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 1.1
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1, 1, 1)
	e.ambient_light_energy = 0.7
	env.environment = e
	vp.add_child(env)
	# rayo y mancha de luz en 3D (mismo ángulo que el gato)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 1.05
	cyl.height = 1.0
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.radial_segments = 32
	_beam3d = MeshInstance3D.new()
	_beam3d.mesh = cyl
	var bm := ShaderMaterial.new()
	bm.shader = BEAM_SH
	_beam3d.material_override = bm
	_beam3d.visible = false
	vp.add_child(_beam3d)
	var pl := PlaneMesh.new()
	pl.size = Vector2(2.3, 2.3)
	_spot3d = MeshInstance3D.new()
	_spot3d.mesh = pl
	var sm := ShaderMaterial.new()
	sm.shader = SPOT_SH
	_spot3d.material_override = sm
	_spot3d.visible = false
	vp.add_child(_spot3d)
	add_child(c)
	c.set_meta("model", model)
	c.set_meta("cam", cam)
	c.set_meta("beam", _beam3d)
	c.set_meta("spot", _spot3d)
	_ufo_view = c
	_ufo_model = model
	_ufo_cam = cam


## Rayo del ovni: cono de luz que se desvanece hacia abajo (no termina en raya), mancha de luz en el
## piso y aros que suben jalando la canica.
func _draw_beam(top: Vector2, ground: Vector2, k: float) -> void:
	var glow := Color(0.55, 1.0, 0.75)
	var core := Color(0.9, 1.0, 0.9)
	var wt := 24.0
	var wb := 66.0
	# halo ancho y suave
	draw_polygon(PackedVector2Array([top + Vector2(-wt - 10, 0), top + Vector2(wt + 10, 0), ground + Vector2(wb + 16, 0), ground + Vector2(-wb - 16, 0)]),
		PackedColorArray([Color(glow, 0.16 * k), Color(glow, 0.16 * k), Color(glow, 0.04 * k), Color(glow, 0.04 * k)]))
	# cono principal
	draw_polygon(PackedVector2Array([top + Vector2(-wt, 0), top + Vector2(wt, 0), ground + Vector2(wb, 0), ground + Vector2(-wb, 0)]),
		PackedColorArray([Color(glow, 0.5 * k), Color(glow, 0.5 * k), Color(glow, 0.16 * k), Color(glow, 0.16 * k)]))
	# centro brillante
	draw_polygon(PackedVector2Array([top + Vector2(-wt * 0.45, 0), top + Vector2(wt * 0.45, 0), ground + Vector2(wb * 0.4, 0), ground + Vector2(-wb * 0.4, 0)]),
		PackedColorArray([Color(core, 0.55 * k), Color(core, 0.55 * k), Color(core, 0.1 * k), Color(core, 0.1 * k)]))
	# mancha de luz en el piso
	_ellipse(ground, Vector2(wb + 6, (wb + 6) * 0.32), Color(glow, 0.28 * k))
	_ellipse_line(ground, Vector2(wb + 6, (wb + 6) * 0.32), Color(core, 0.7 * k), 3.0)


func _ellipse_line(c: Vector2, r: Vector2, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in range(33):
		var a := TAU * i / 32.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_polyline(pts, col, w, true)


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(24):
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)


func _draw_kaboom() -> void:
	if _t < 0.08:
		draw_circle(_a, hole_px * 0.5 * (1.0 - _t / 0.08), Color(1, 1, 0.9, 0.7))


const FAH_FS := 110   # tamaño fijo de letra; se escala con transform (sin regenerar glifos = sin lag)


func _draw_faahhh() -> void:
	# Sale del hoyo chiquito y crece hacia la cámara hasta "atravesar" la pantalla
	var k := _t
	var font := ThemeDB.fallback_font
	var txt := tr("FAAAHHH")
	var sc := 0.05 * exp(k * 4.4)                 # 0.05 → ~4x
	var vs := get_viewport_rect().size
	var c := _a.lerp(vs * 0.5, smoothstep(0.0, 0.8, k))
	var fade := 1.0 - smoothstep(0.72, 1.0, k)
	if k < 0.25:
		draw_circle(_a, hole_px * 0.6 * (1.0 - k / 0.25), Color(1, 0.9, 0.3, 0.5))
	var total := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, FAH_FS).x
	draw_set_transform(c, sin(k * 18.0) * 0.06, Vector2(sc, sc))
	var x := -total * 0.5
	for i in range(txt.length()):
		var ch := txt[i]
		var p := Vector2(x, FAH_FS * 0.35 + sin(k * 24.0 + i * 0.9) * 8.0)
		draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FAH_FS, 18, Color(INK, fade))
		draw_string(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FAH_FS, Color(1.0, 0.85 - i * 0.06, 0.2 + i * 0.05, fade))
		x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FAH_FS).x
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

