extends Node3D
class_name CameraRig

@export var vertical_pan_bias: float = -1.25
@export var yaw_degrees: float = 0.0
@export var pitch_degrees: float = -81.0
@export var camera_distance: float = 48.2
@export var base_fov: float = 29.0
@export var follow_strength: float = 0.04
@export var max_follow_offset: float = 0.85

var _trauma: float = 0.0
var _fov_punch: float = 0.0
var _aim_fov_offset: float = 0.0
var _dir_kick: Vector3 = Vector3.ZERO
var _shake_seed: float = 0.0
var _last_usec: int = 0
var _target_world_pos: Vector3 = Vector3.ZERO

var _live_pitch: float = -81.0
var _live_yaw: float = 0.0
var _live_dist: float = 48.2
var _is_aiming: bool = false
var _aim_strength: float = 0.0
var _aim_world_dir: Vector3 = Vector3.ZERO
var _aim_shooter_pos: Vector3 = Vector3.ZERO
var _ko_zoom_end_usec: int = 0
var _ko_world_pos: Vector3 = Vector3.ZERO

@onready var pitch_pivot: Node3D = $PitchPivot
@onready var camera: Camera3D = $PitchPivot/Camera3D


func _ready() -> void:
	_last_usec = Time.get_ticks_usec()
	_live_pitch = pitch_degrees
	_live_yaw = yaw_degrees
	_is_aiming = false
	_apply_rig_setup()
	_live_dist = _compute_adaptive_distance()


## Medio ancho / medio largo de lo que hay que encuadrar (la mesa con su banda).
var frame_half: Vector2 = Vector2(11.15, 20.85)


## Encuadra una mesa más chica o más grande y se acomoda al instante.
func set_frame(half: Vector2) -> void:
	frame_half = half
	_live_dist = _compute_adaptive_distance()


func _compute_adaptive_distance(outer_half_w: float = -1.0, outer_half_l: float = -1.0) -> float:
	if outer_half_w < 0.0:
		outer_half_w = frame_half.x
	if outer_half_l < 0.0:
		outer_half_l = frame_half.y
	var vp := get_viewport()
	if not vp:
		return camera_distance
	var sz := vp.get_visible_rect().size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return camera_distance
	var h_over_w := sz.y / sz.x
	var tan_h := tan(deg_to_rad(base_fov * 0.5))
	var sin_p := sin(deg_to_rad(absf(pitch_degrees)))
	var cos_p := cos(deg_to_rad(absf(pitch_degrees)))
	# Width fit: keep side crate edges hugging left & right screen borders on mobile
	var d_width := (outer_half_w / (tan_h * 0.975)) + 1.33 * sin_p + (outer_half_l - absf(vertical_pan_bias)) * cos_p
	# Height fit: keep full 41.7m Z span inside 75% of screen height (~12% top safe area + ~13% bottom thumb space)
	var tan_v := tan_h * h_over_w
	var d_height := (outer_half_l * 2.0 * sin_p) / (2.0 * tan_v * 0.750)
	return maxf(d_width, d_height)


func _apply_rig_setup() -> void:
	rotation_degrees = Vector3(0.0, yaw_degrees, 0.0)
	var back_xz := global_transform.basis.z
	back_xz.y = 0.0
	global_position = -back_xz.normalized() * vertical_pan_bias
	if pitch_pivot:
		pitch_pivot.rotation_degrees = Vector3(pitch_degrees, 0.0, 0.0)
	if camera:
		camera.position = Vector3(0.0, 0.0, _compute_adaptive_distance())
		camera.fov = base_fov
		camera.keep_aspect = Camera3D.KEEP_WIDTH


func set_follow_target(world_pos: Vector3) -> void:
	_target_world_pos = Vector3(world_pos.x, 0.0, world_pos.z)


enum ShakeTier { NONE, SMALL, MEDIUM, STRONG }

const AIM_MAX_FOV_DROP := 2.6

var _aim_fov_current: float = 0.0


## True 360-degree behind-the-marble aiming camera: swings directly behind active marble
## facing the exact launch direction while keeping aerial view when idle/in motion.
func set_aim_pull(strength: float, aim_world_dir: Vector3, shooter_pos: Vector3) -> void:
	var flat := Vector3(aim_world_dir.x, 0.0, aim_world_dir.z)
	if strength > 0.01 and flat.length_squared() > 0.0001:
		_is_aiming = true
		_aim_strength = clampf(strength, 0.0, 1.0)
		_aim_fov_offset = -_aim_strength * AIM_MAX_FOV_DROP
		_aim_world_dir = flat.normalized()
		_aim_shooter_pos = shooter_pos
	else:
		clear_aim_pull()


func clear_aim_pull() -> void:
	_is_aiming = false
	_aim_strength = 0.0
	_aim_fov_offset = 0.0


## Backwards-compatible wrapper for resets/calls without directional vector.
func set_aim_tension(strength: float) -> void:
	if strength <= 0.01:
		clear_aim_pull()
	else:
		set_aim_pull(strength, _aim_world_dir, _aim_shooter_pos)


## On release: FOV snaps back instantly and zoom/pitch/yaw glide smoothly back to aerial view.
func release_aim_snap(strength: float) -> void:
	clear_aim_pull()
	_aim_fov_current = 0.0
	_fov_punch = clampf(_fov_punch - 0.9 * clampf(strength, 0.0, 1.0), -4.0, 4.0)


## Aggressive Smash-style KO close-up zoom tracked in real time.
func trigger_ko_zoom(world_pos: Vector3, real_duration: float = 0.48) -> void:
	_ko_world_pos = Vector3(world_pos.x, 0.0, world_pos.z)
	var end_usec := Time.get_ticks_usec() + int(maxf(real_duration, 0.05) * 1000000.0)
	_ko_zoom_end_usec = maxi(_ko_zoom_end_usec, end_usec)


func reset_hybrid_state() -> void:
	clear_aim_pull()
	_aim_fov_current = 0.0
	_ko_zoom_end_usec = 0
	_live_dist = _compute_adaptive_distance()
	_live_pitch = pitch_degrees
	_live_yaw = yaw_degrees
	_dir_kick = Vector3.ZERO
	_trauma = 0.0
	_fov_punch = 0.0
	rotation_degrees = Vector3(0.0, yaw_degrees, 0.0)


## Tiered screen shake: NONE (soft wall), SMALL (corcholata), MEDIUM (shield break), STRONG (KO).
func shake_tier(tier: int, world_kick_dir: Vector3 = Vector3.ZERO) -> void:
	match tier:
		ShakeTier.SMALL:
			add_trauma(0.30, 0.45, world_kick_dir)
		ShakeTier.MEDIUM:
			add_trauma(0.62, 1.30, world_kick_dir)
		ShakeTier.STRONG:
			add_trauma(0.95, 2.30, world_kick_dir)
		_:
			pass


func add_trauma(amount: float, fov_kick: float = 0.0, world_kick_dir: Vector3 = Vector3.ZERO) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)
	_fov_punch = clampf(_fov_punch + fov_kick, -4.0, 4.0)
	if world_kick_dir.length_squared() > 0.001:
		var flat := Vector3(world_kick_dir.x, 0.0, world_kick_dir.z).normalized()
		_dir_kick = (_dir_kick + flat * (amount * 0.85)).limit_length(1.1)


func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf(float(now_usec - _last_usec) / 1000000.0, 0.0, 0.05)
	_last_usec = now_usec

	var yaw_rad := deg_to_rad(yaw_degrees)
	var static_back := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	var base_focus := -static_back * vertical_pan_bias

	var in_ko_zoom := _ko_zoom_end_usec > 0 and now_usec < _ko_zoom_end_usec
	if _ko_zoom_end_usec > 0 and not in_ko_zoom:
		_ko_zoom_end_usec = 0

	var aerial_dist := _compute_adaptive_distance()
	var target_dist := aerial_dist
	var target_pitch := pitch_degrees
	var target_yaw := yaw_degrees
	var target_focus := base_focus + (_target_world_pos * follow_strength).limit_length(max_follow_offset)
	var dist_rate := 6.5
	var pitch_rate := 6.5
	var yaw_rate := 6.5
	var pos_rate := 6.5

	if in_ko_zoom:
		target_dist = aerial_dist * 0.58
		target_pitch = -72.0
		target_yaw = yaw_degrees
		var clamped_ko := Vector3(clampf(_ko_world_pos.x, -6.5, 6.5), 0.0, clampf(_ko_world_pos.z, -12.0, 12.0))
		target_focus = base_focus + (clamped_ko - base_focus) * 0.65
		dist_rate = 18.0
		pitch_rate = 14.0
		yaw_rate = 12.0
		pos_rate = 18.0
	elif _is_aiming:
		# Al apuntar la cámara NO gira detrás de la canica: se queda arriba (misma vista que
		# el dedo) y solo se acerca un poco. Así la flecha siempre apunta justo al lado
		# contrario del jalón y el tiro sale a donde se ve.
		target_dist = aerial_dist * lerpf(0.97, 0.90, _aim_strength)
		dist_rate = 4.0

	_live_dist = lerpf(_live_dist, target_dist, clampf(real_dt * dist_rate, 0.0, 1.0))
	_live_pitch = lerpf(_live_pitch, target_pitch, clampf(real_dt * pitch_rate, 0.0, 1.0))
	_live_yaw = rad_to_deg(lerp_angle(deg_to_rad(_live_yaw), deg_to_rad(target_yaw), clampf(real_dt * yaw_rate, 0.0, 1.0)))
	_dir_kick = _dir_kick.lerp(Vector3.ZERO, clampf(real_dt * 14.0, 0.0, 1.0))
	global_position = global_position.lerp(target_focus + _dir_kick, clampf(real_dt * pos_rate, 0.0, 1.0))
	rotation_degrees = Vector3(0.0, _live_yaw, 0.0)

	if pitch_pivot:
		pitch_pivot.rotation_degrees = Vector3(_live_pitch, 0.0, 0.0)
	if camera:
		camera.position.z = _live_dist
		camera.keep_aspect = Camera3D.KEEP_WIDTH

	if _trauma > 0.001:
		_trauma = maxf(0.0, _trauma - real_dt * 2.5)
		_shake_seed += real_dt * 72.0
		var shake := _trauma * _trauma
		var ox := sin(_shake_seed * 1.1) * cos(_shake_seed * 0.7) * 0.65 * shake
		var oy := cos(_shake_seed * 1.35) * 0.52 * shake
		var rot_z := sin(_shake_seed * 1.8) * 1.85 * shake
		if camera:
			camera.h_offset = ox
			camera.v_offset = oy
			camera.rotation_degrees.z = rot_z
	elif camera:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		camera.rotation_degrees.z = 0.0

	if camera:
		_fov_punch = lerpf(_fov_punch, 0.0, clampf(real_dt * 13.0, 0.0, 1.0))
		_aim_fov_current = lerpf(_aim_fov_current, _aim_fov_offset, clampf(real_dt * 5.0, 0.0, 1.0))
		camera.fov = base_fov + _aim_fov_current - _fov_punch


func screen_pull_to_world_dir(screen_vec: Vector2) -> Vector3:
	if screen_vec.length_squared() < 0.0001:
		return Vector3.FORWARD
	# Fixed world-aligned axes + constant reference pitch so dynamic 3rd-person aim yaw/pitch never rotates touch input mid-drag!
	var yaw_rad := deg_to_rad(yaw_degrees)
	var right_3d := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
	var back_3d := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	var sin_pitch := maxf(0.35, sin(deg_to_rad(absf(pitch_degrees))))
	var raw_3d := right_3d * screen_vec.x + back_3d * (screen_vec.y / sin_pitch)
	return raw_3d.normalized()
