extends Control
class_name ResultFx
## Jugo de la pantalla de fin (todo 2D, sin sonidos: al usuario no le gustaron).
##   GANAR: destello, rayos girando detrás del panel, "¡GANASTE!" se estampa y tiembla todo,
##          y papel picado que sale de las esquinas.
##   PERDER: se apaga la pantalla, el letrero cae, rebota y se queda chueco columpiándose.
## Uso: ResultFx.play(game_over_modal, panel, winner_label, won, juice, camera_rig)

const CONFETTI_COLS := [Color(0.96, 0.78, 0.25), Color(0.92, 0.36, 0.34), Color(0.36, 0.72, 0.68),
	Color(0.62, 0.42, 0.76), Color(0.98, 0.93, 0.82), Color(0.55, 0.78, 0.36)]


var won := true
var _t := 0.0
var _rays_a := 0.0          # opacidad de los rayos
var _ray_center := Vector2.ZERO
var _bits: Array = []       # papel picado: {p, v, rot, w, col, size, life}


static func play(modal: Control, panel: Control, title: Label, p_won: bool, juice: Node, cam: Node) -> ResultFx:
	for c in modal.get_children():
		if c is ResultFx:
			c.queue_free()
	var fx := ResultFx.new()
	fx.won = p_won
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(fx)
	modal.move_child(fx, 0)   # detrás del panel (los rayos); el papel picado va en su propia capa arriba
	fx._start(modal, panel, title, juice, cam)
	return fx


func _start(modal: Control, panel: Control, title: Label, juice: Node, cam: Node) -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_ray_center = title.get_global_rect().get_center() - get_global_rect().position
	if won:
		_win(modal, panel, title, juice, cam)
	else:
		_lose(modal, panel, title, juice, cam)


# ---------------------------------------------------------------- ganar

func _win(modal: Control, panel: Control, title: Label, juice: Node, cam: Node) -> void:
	# destello blanco
	var flash := ColorRect.new()
	flash.color = Color(1, 0.97, 0.88, 0.75)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(flash)
	var tf := flash.create_tween().set_ignore_time_scale(true)
	tf.tween_property(flash, "color:a", 0.0, 0.35)
	tf.tween_callback(flash.queue_free)
	# capa de papel picado encima de todo
	var top := _Confetti.new()
	top.fx = self
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(top)
	if juice and juice.has_method("haptic"):
		juice.haptic(30)
	# rayos
	var tr := create_tween().set_ignore_time_scale(true)
	tr.tween_interval(0.35)
	tr.tween_property(self, "_rays_a", 1.0, 0.4)
	# el título se estampa: entra gigante y ladeado, pega, tiembla el panel
	title.pivot_offset = title.size * 0.5
	title.scale = Vector2.ONE * 3.2
	title.rotation = deg_to_rad(-14.0)
	var tt := title.create_tween().set_ignore_time_scale(true)
	tt.tween_interval(0.42)
	tt.tween_property(title, "scale", Vector2.ONE * 0.92, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tt.parallel().tween_property(title, "rotation", deg_to_rad(-4.0), 0.16)
	tt.tween_callback(func() -> void:
		_burst_confetti()
		_shake(panel, 14.0)
		if juice and juice.has_method("haptic"):
			juice.haptic(45)
		if cam and cam.has_method("add_trauma"):
			cam.add_trauma(0.45, 0.0, Vector3.ZERO))
	tt.tween_property(title, "scale", Vector2.ONE * 1.08, 0.1)
	tt.tween_property(title, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# después sigue latiendo suavecito
	var beat := title.create_tween().set_loops().set_ignore_time_scale(true)
	beat.tween_interval(1.4)
	beat.tween_property(title, "scale", Vector2.ONE * 1.07, 0.12).set_trans(Tween.TRANS_SINE)
	beat.tween_property(title, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_SINE)
	# lluvia de papel picado que sigue un rato
	var rain := create_tween().set_ignore_time_scale(true)
	rain.tween_interval(0.9)
	rain.tween_callback(_rain).set_delay(0.0)


func _burst_confetti() -> void:
	var sz := size
	for side in [0, 1]:
		var origin := Vector2(-10.0 if side == 0 else sz.x + 10.0, sz.y * 0.78)
		for i in 55:
			var ang := deg_to_rad(randf_range(-80.0, -40.0)) if side == 0 else deg_to_rad(randf_range(-140.0, -100.0))
			var sp := randf_range(900.0, 1700.0)
			_add_bit(origin, Vector2(cos(ang), sin(ang)) * sp)


func _rain() -> void:
	for i in 60:
		_add_bit(Vector2(randf() * size.x, randf_range(-400.0, -20.0)), Vector2(randf_range(-60.0, 60.0), randf_range(80.0, 220.0)))


func _add_bit(p: Vector2, v: Vector2) -> void:
	_bits.append({"p": p, "v": v, "rot": randf() * TAU, "w": randf_range(-9.0, 9.0),
		"col": CONFETTI_COLS.pick_random(), "s": Vector2(randf_range(10.0, 18.0), randf_range(6.0, 11.0)),
		"ph": randf() * TAU, "life": 0.0})


# ---------------------------------------------------------------- perder

func _lose(modal: Control, panel: Control, title: Label, juice: Node, cam: Node) -> void:
	# se apaga un poco más la pantalla (frío)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.07, 0.16, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var td := dim.create_tween().set_ignore_time_scale(true)
	td.tween_property(dim, "color:a", 0.35, 0.6)
	# el letrero cae desde arriba, rebota y se queda chueco columpiándose
	title.pivot_offset = Vector2(title.size.x * 0.5, 0.0)
	var base_y := title.position.y
	title.position.y = base_y - 420.0
	title.rotation = deg_to_rad(0.0)
	var tt := title.create_tween().set_ignore_time_scale(true)
	tt.tween_interval(0.4)
	tt.tween_property(title, "position:y", base_y, 0.55).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tt.tween_callback(func() -> void:
		_shake(panel, 6.0)
		if juice and juice.has_method("haptic"):
			juice.haptic(60))
	# columpio que se va apagando hasta quedar ladeado
	tt.tween_method(func(k: float) -> void:
		title.rotation = deg_to_rad(6.0 + 10.0 * sin(k * 9.0) * exp(-k * 2.2)), 0.0, 2.2, 2.2)
	# el panel también "se desinfla" un poquito
	var tp := panel.create_tween().set_ignore_time_scale(true)
	tp.tween_interval(1.0)
	tp.tween_property(panel, "scale", Vector2(1.0, 0.97), 0.25).set_trans(Tween.TRANS_SINE)
	tp.tween_property(panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_SINE)


# ---------------------------------------------------------------- común

func _shake(c: Control, amount: float) -> void:
	var base := c.position
	var tw := c.create_tween().set_ignore_time_scale(true)
	for i in 7:
		var k := 1.0 - float(i) / 7.0
		tw.tween_property(c, "position", base + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * amount * k, 0.035)
	tw.tween_property(c, "position", base, 0.05)


func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.05), 0.05)
	_t += dt
	for b in _bits:
		var v: Vector2 = b["v"]
		v.y += 1500.0 * dt
		v *= pow(0.12, dt) if v.y > 0.0 else pow(0.35, dt)   # el papel frena con el aire
		v.y = minf(v.y, 260.0)
		b["v"] = v
		b["p"] += (v + Vector2(sin(_t * 3.0 + b["ph"]) * 90.0, 0.0)) * dt
		b["rot"] += b["w"] * dt
		b["life"] += dt
	_bits = _bits.filter(func(b) -> bool: return b["p"].y < size.y + 40.0 and b["life"] < 7.0)
	queue_redraw()


func _draw() -> void:
	if _rays_a <= 0.01 or not won:
		return
	var n := 14
	var r := size.length()
	for i in n:
		var a0 := _t * 0.35 + TAU * float(i) / float(n)
		var a1 := a0 + TAU / float(n) * 0.5
		var pts := PackedVector2Array([_ray_center, _ray_center + Vector2(cos(a0), sin(a0)) * r, _ray_center + Vector2(cos(a1), sin(a1)) * r])
		draw_colored_polygon(pts, Color(0.98, 0.82, 0.30, 0.16 * _rays_a))
	draw_circle(_ray_center, 170.0, Color(1.0, 0.88, 0.45, 0.10 * _rays_a))


func _draw_confetti(ci: CanvasItem) -> void:
	for b in _bits:
		var s: Vector2 = b["s"]
		var flip := absf(sin(_t * 6.0 + b["ph"]))   # se voltea al caer: se ve más delgado
		ci.draw_set_transform(b["p"], b["rot"], Vector2(1.0, maxf(flip, 0.15)))
		ci.draw_rect(Rect2(-s * 0.5, s), b["col"])
		ci.draw_rect(Rect2(-s * 0.5, s), Color(0.10, 0.06, 0.12, 0.6), false, 1.5)
	ci.draw_set_transform(Vector2.ZERO)


class _Confetti extends Control:
	var fx: ResultFx
	func _process(_d: float) -> void:
		if not is_instance_valid(fx):
			queue_free()
			return
		queue_redraw()
	func _draw() -> void:
		if is_instance_valid(fx):
			fx._draw_confetti(self)
