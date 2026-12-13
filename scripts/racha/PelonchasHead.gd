extends Node3D
class_name PelonchasHead
## La cabeza de PELONCHAS (jefe de la Racha Maldita). No rueda: sigue la posición de su canica y
## siempre voltea la cara a la cámara. Gestos: normal, enojado (fase 2+), le pegan (ojos en X) y
## parpadeo. Se aplasta y estira al chocar o embestir.

const SHADER := preload("res://assets/shaders/pelonchas.gdshader")
const OUTLINE := preload("res://assets/shaders/toon_outline.gdshader")
const FACE := preload("res://assets/racha/pelonchas_cara.png")

var radius := 0.9
var target: Node3D = null
var cam: Camera3D = null
var _mat: ShaderMaterial
var _ear_mat: ShaderMaterial
var _pivot: Node3D
var _hurt_t := 0.0
var _flash := 0.0
var _blink_t := 2.0
var _squash := Vector3.ONE
var _squash_v := Vector3.ZERO
var angry := 0.0
var stretch_dir := Vector2.ZERO   # mientras embiste se estira hacia donde va


func build(r: float) -> void:
	radius = r
	_pivot = Node3D.new()
	add_child(_pivot)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("face_tex", FACE)
	var ol := ShaderMaterial.new()
	ol.shader = OUTLINE
	ol.set_shader_parameter("outline_color", Color(0.06, 0.05, 0.12))
	ol.set_shader_parameter("outline_width", 0.05)
	_mat.next_pass = ol
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 40
	sm.rings = 20
	head.mesh = sm
	head.material_override = _mat
	_pivot.add_child(head)
	# orejas a los lados con su puntada en X (y el arete en la derecha, como la refe)
	_ear_mat = _mat.duplicate() as ShaderMaterial
	_ear_mat.set_shader_parameter("is_ear", true)
	_ear_mat.next_pass = ol
	for s in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = r * 0.4
		em.height = r * 0.8
		ear.mesh = em
		ear.material_override = _ear_mat
		ear.position = Vector3(s * r * 1.02, -r * 0.05, -r * 0.08)
		ear.scale = Vector3(0.5, 1.0, 0.85)
		_pivot.add_child(ear)
		if s > 0.0:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = r * 0.07
			tm.outer_radius = r * 0.11
			ring.mesh = tm
			var rm := StandardMaterial3D.new()
			rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.albedo_color = Color(0.98, 0.82, 0.3)
			ring.material_override = rm
			ring.position = Vector3(s * r * 1.1, -r * 0.42, r * 0.06)
			ring.rotation_degrees = Vector3(0, 0, 90)
			_pivot.add_child(ring)


func hurt() -> void:
	_hurt_t = 0.6
	_flash = 1.0
	punch(Vector3(1.35, 0.7, 1.35))


## Aplastón elástico (x, y, z) que regresa con resorte.
func punch(s: Vector3) -> void:
	_squash = s
	_squash_v = Vector3.ZERO


func _process(delta: float) -> void:
	# (la canica del jefe puede salir del árbol un cuadro antes que la cabeza al cambiar de mesa)
	if target and is_instance_valid(target) and target.is_inside_tree():
		global_position = target.global_position
		visible = target.visible
	if cam == null:
		cam = get_viewport().get_camera_3d()
	# la cara mira a la cámara
	if cam:
		var to := cam.global_position - global_position
		if to.length() > 0.01:
			var z := to.normalized()
			var up := Vector3.FORWARD if absf(z.dot(Vector3.UP)) > 0.95 else Vector3.UP
			var x := up.cross(z).normalized()
			_pivot.global_basis = Basis(x, z.cross(x), z)
	# resorte del aplastón
	var f := (Vector3.ONE - _squash) * 260.0
	_squash_v = (_squash_v + f * delta) * 0.72
	_squash += _squash_v * delta
	var st := Vector3.ONE
	if stretch_dir.length() > 0.01:
		st = Vector3(1.0 + stretch_dir.length() * 0.25, 1.0 - stretch_dir.length() * 0.12, 1.0)
	_pivot.scale = _squash * st
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_flash = maxf(0.0, _flash - 6.0 * delta)
	_blink_t -= delta
	var bl := 0.0
	if _blink_t < 0.12:
		bl = 1.0
		if _blink_t < 0.0:
			_blink_t = randf_range(1.8, 4.0)
	_mat.set_shader_parameter("hurt", 1.0 if _hurt_t > 0.0 else 0.0)
	_mat.set_shader_parameter("flash", _flash)
	_mat.set_shader_parameter("blink", bl if _hurt_t <= 0.0 else 0.0)
	_mat.set_shader_parameter("angry", angry)
	_ear_mat.set_shader_parameter("flash", _flash)
	# mira hacia tu canica
	_mat.set_shader_parameter("look", Vector2(sin(Time.get_ticks_msec() * 0.0013) * 0.6, 0.0))
