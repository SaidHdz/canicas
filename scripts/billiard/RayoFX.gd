class_name RayoFX
extends RefCounted
## Tazo Rayo: el rayo que cae sobre una canica (2D, encima de la mesa) y las estrellitas de mareo.

const SHADER := preload("res://assets/shaders/vfx/vfx_rayo_cae.gdshader")
const SECS := 0.32   # rápido, como un rayo


## Cae un rayo desde arriba de la pantalla hasta `at` (pantalla).
static func strike(parent: Node, at: Vector2) -> void:
	var cr := ColorRect.new()
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := maxf(at.y + 40.0, 200.0)
	cr.size = Vector2(260.0, h)
	cr.position = Vector2(at.x - 130.0, at.y - h)
	var sm := ShaderMaterial.new()
	sm.shader = SHADER
	sm.set_shader_parameter("seed", randf() * 40.0)
	sm.set_shader_parameter("size", cr.size)
	cr.material = sm
	parent.add_child(cr)
	var tw := cr.create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void: sm.set_shader_parameter("progress", v), 0.0, 1.0, SECS)
	tw.tween_callback(cr.queue_free)


## Estrellitas de caricatura que giran encima de una canica mientras `alive` diga que sigue mareada.
class Dizzy extends Node2D:
	const INK := Color(0.1, 0.05, 0.12)
	const STAR := Color(1.0, 0.86, 0.2)
	var marble: Marble
	var cam: Camera3D
	var alive: Callable
	var _t := 0.0
	var _r := 14.0
	var _k := 0.0

	func _process(delta: float) -> void:
		_t += delta
		var on := is_instance_valid(marble) and not marble.is_eliminated and alive.is_valid() and bool(alive.call())
		_k = move_toward(_k, 1.0 if on else 0.0, delta * 5.0)
		if not on and _k <= 0.0:
			queue_free()
			return
		if is_instance_valid(marble) and is_instance_valid(cam):
			var p := marble.global_position
			var c := cam.unproject_position(p)
			_r = maxf(c.distance_to(cam.unproject_position(p + Vector3(Marble.MARBLE_RADIUS, 0, 0))), 6.0)
			position = c + Vector2(0, -maxf(_r * 1.8, 22.0))
		queue_redraw()

	func _draw() -> void:
		var n := 4
		var items := []
		for i in range(n):
			var a := _t * 3.2 + TAU * i / n
			var rx := maxf(_r * 1.7, 26.0)
			items.append([sin(a), Vector2(cos(a) * rx, sin(a) * rx * 0.35), i])
		items.sort_custom(func(x, y) -> bool: return x[0] < y[0])   # las de atrás primero
		for it in items:
			var depth: float = it[0]
			var s := maxf(_r * 0.7, 10.0) * lerpf(0.7, 1.05, depth * 0.5 + 0.5) * _k
			var col := STAR.lerp(STAR.darkened(0.35), 0.5 - depth * 0.5)
			_star(it[1], s, _t * 4.0 + int(it[2]) * 1.3, col)

	func _star(c: Vector2, r: float, rot: float, col: Color) -> void:
		if r < 1.0:
			return
		draw_colored_polygon(_star_pts(c, r + 2.5, rot), INK)
		draw_colored_polygon(_star_pts(c, r, rot), col)
		draw_circle(c + Vector2(-0.2, -0.25) * r, r * 0.16, Color(1, 1, 0.85, 0.9))

	func _star_pts(c: Vector2, r: float, rot: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for j in range(10):
			var rr := r if j % 2 == 0 else r * 0.45
			var a := rot + TAU * j / 10.0 - PI * 0.5
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		return pts


static func dizzy(parent: Node, marble: Marble, cam: Camera3D, alive: Callable) -> void:
	var d := Dizzy.new()
	d.marble = marble
	d.cam = cam
	d.alive = alive
	parent.add_child(d)
