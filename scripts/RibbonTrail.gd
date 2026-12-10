extends MeshInstance3D
class_name RibbonTrail

## GPU-displaced flat solid-color 3D ribbon that tapers to nothing.
## Zero per-frame mesh/VBO rebuilds or array allocations (mobile tile-GPU safe).

const RIBBON_SHADER := preload("res://assets/shaders/ribbon_trail.gdshader")
const HIST_COUNT := 8

@export var min_speed: float = 9.0
@export var base_width: float = 0.78
@export var ground_y: float = 0.10
## Cada cuánto se guarda un punto del rastro: más grande = estela más larga
@export var sample_interval: float = 0.026

var target: Node3D = null
var trail_color: Color = Color.WHITE:
	set(value):
		trail_color = value
		if _mat:
			_mat.set_shader_parameter("trail_color", value)

var _mat: ShaderMaterial = null
var _boost_time: float = 0.0
var _hist: PackedVector3Array = PackedVector3Array()
var _sample_accum: float = 0.0
## Apagada por una estela de salida (ShotTrail): mientras dure `mute_time`, y con `mute_until_slow` hasta
## que la canica frene (así no salen las dos estelas juntas en el mismo tiro).
var mute_time: float = 0.0
var mute_until_slow := false


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Wide custom AABB ensures the static 1x1 mesh is never frustum-culled while the vertex shader moves it across the court
	custom_aabb = AABB(Vector3(-30.0, -5.0, -35.0), Vector3(60.0, 10.0, 70.0))

	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 1.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 8
	mesh = plane

	_mat = ShaderMaterial.new()
	_mat.shader = RIBBON_SHADER
	_mat.set_shader_parameter("base_width", base_width)
	_mat.set_shader_parameter("trail_color", trail_color)
	material_override = _mat

	_hist.resize(HIST_COUNT)
	visible = false


## Force the ribbon on for a short time (e.g. after a Corcholata bounce).
func boost(duration: float = 0.45) -> void:
	_boost_time = maxf(_boost_time, duration)


func clear_trail() -> void:
	var zero_p := Vector3(0.0, ground_y, 0.0)
	if is_instance_valid(target) and target.is_inside_tree():
		zero_p = Vector3(target.global_position.x, ground_y, target.global_position.z)
	for i in range(HIST_COUNT):
		_hist[i] = zero_p
	visible = false


func _process(delta: float) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree() or not target.visible:
		if visible:
			visible = false
		return

	_boost_time = maxf(0.0, _boost_time - delta)

	var speed := 0.0
	if target is RigidBody3D:
		var lv := (target as RigidBody3D).linear_velocity
		speed = Vector2(lv.x, lv.z).length()

	if mute_time > 0.0 or mute_until_slow:
		mute_time = maxf(0.0, mute_time - delta)
		if mute_until_slow and mute_time <= 0.0 and speed < min_speed:
			mute_until_slow = false
		_boost_time = 0.0
		if visible:
			clear_trail()
		return

	var cur := Vector3(target.global_position.x, ground_y, target.global_position.z)
	var emitting := speed >= min_speed or _boost_time > 0.0

	if emitting:
		if not visible:
			for i in range(HIST_COUNT):
				_hist[i] = cur
			visible = true
		_hist[0] = cur
		_sample_accum += delta
		if _sample_accum >= sample_interval:
			_sample_accum = 0.0
			for i in range(HIST_COUNT - 1, 0, -1):
				_hist[i] = _hist[i - 1]
	else:
		if not visible:
			return
		# Collapse smoothly tail-to-head without rebuilding any mesh buffers
		_hist[0] = cur
		var lerp_k := clampf(delta * 16.0, 0.0, 1.0)
		for i in range(1, HIST_COUNT):
			_hist[i] = _hist[i].lerp(cur, lerp_k)
		if cur.distance_squared_to(_hist[HIST_COUNT - 1]) < 0.004:
			visible = false
			return

	_mat.set_shader_parameter("p0", _hist[0])
	_mat.set_shader_parameter("p1", _hist[2])
	_mat.set_shader_parameter("p2", _hist[5])
	_mat.set_shader_parameter("p3", _hist[HIST_COUNT - 1])
