extends Node3D
class_name JuiceManager

## Velocidad de fondo (cámara rápida del tiro). Hitstop/smash/slow-mo la pisan.
var base_time_scale: float = 1.0

const HITSTOP_TIME_SCALE := 0.022
const SMASH_TIME_SCALE := 0.05
const HITSTOP_COOLDOWN_USEC := 75000
const MARBLE_HIT_SFX_PATH := "res://assets/sfx/marble_hit.wav"
const ROCK_HIT_SFX_PATH := "res://assets/sfx/rock_hit.mp3"
const BUMPER_SFX_PATH := "res://assets/sfx/bumper_ping.wav"
const PIXEL_FONT_PATH := "res://assets/fonts/PressStart2P-Regular.ttf"
const SMASH_SHADER_PATH := "res://assets/shaders/smash_killscreen.gdshader"

const RING_POOL_SIZE := 10
const SPARK_POOL_SIZE := 8
const DUST_POOL_SIZE := 8
const CALLOUT_POOL_SIZE := 6
const ONO_POOL_SIZE := 8
const AUDIO_POOL_SIZE := 14
const BAG_MARBLE_POOL_SIZE := 4

var hitstop_enabled: bool = true
var haptics_enabled: bool = true
var _is_in_hitstop: bool = false
var _hitstop_end_usec: int = 0
var _last_hitstop_usec: int = 0
var _smash_freeze_end_usec: int = 0
var _smash_freeze_dur_usec: int = 480000
var _slowmo_end_usec: int = 0
var _slowmo_scale: float = 1.0
var _last_proc_usec: int = 0

var _hit_stream: AudioStream = null
var _rock_stream: AudioStream = null
var _bumper_stream: AudioStream = null
var _pixel_font: Font = null
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0

# Pre-allocated fixed VFX pools (zero runtime Mesh/Shader/Particles/Tween churn!)
var _rings: Array[MeshInstance3D] = []
var _ring_mats: Array[StandardMaterial3D] = []
var _ring_timers: PackedFloat32Array = PackedFloat32Array()
var _ring_durations: PackedFloat32Array = PackedFloat32Array()
var _ring_target_scales: PackedFloat32Array = PackedFloat32Array()
var _ring_idx: int = 0

var _sparks: Array[CPUParticles3D] = []
var _spark_mats: Array[StandardMaterial3D] = []
var _spark_idx: int = 0

var _dusts: Array[CPUParticles3D] = []
var _dust_idx: int = 0

var _callout_layer: CanvasLayer = null
var _callouts: Array[Label] = []
var _callout_timers: PackedFloat32Array = PackedFloat32Array()
var _callout_start_y: PackedFloat32Array = PackedFloat32Array()
var _callout_idx: int = 0

var _onos: Array[Label] = []
var _ono_timers: PackedFloat32Array = PackedFloat32Array()
var _ono_start_y: PackedFloat32Array = PackedFloat32Array()
var _ono_rot: PackedFloat32Array = PackedFloat32Array()
var _ono_idx: int = 0

var _killscreen_rect: ColorRect = null
var _killscreen_mat: ShaderMaterial = null
var _bag_marbles: Array[Dictionary] = []
var _bag_marble_idx: int = 0


class FlyingBagMarble extends Control:
	var fill_color: Color = Color(0.95, 0.28, 0.22)

	func _init() -> void:
		custom_minimum_size = Vector2(30.0, 30.0)
		size = Vector2(30.0, 30.0)
		pivot_offset = Vector2(15.0, 15.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func _draw() -> void:
		var c := Vector2(15.0, 15.0)
		draw_circle(c + Vector2(0.0, 3.0), 12.5, Color(0.06, 0.05, 0.10, 0.50))
		draw_circle(c, 13.0, Color(0.07, 0.06, 0.11, 1.0))
		draw_circle(c, 10.2, fill_color)
		draw_circle(c + Vector2(-3.2, -3.5), 3.6, Color(1.0, 1.0, 1.0, 0.88))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(MARBLE_HIT_SFX_PATH):
		_hit_stream = load(MARBLE_HIT_SFX_PATH)
	if ResourceLoader.exists(ROCK_HIT_SFX_PATH):
		_rock_stream = load(ROCK_HIT_SFX_PATH)
	if ResourceLoader.exists(BUMPER_SFX_PATH):
		_bumper_stream = load(BUMPER_SFX_PATH)
	if ResourceLoader.exists(PIXEL_FONT_PATH):
		_pixel_font = load(PIXEL_FONT_PATH)

	for i in range(AUDIO_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.bus = &"Master"
		if _hit_stream != null:
			p.stream = _hit_stream
		add_child(p)
		_sfx_players.append(p)

	_init_vfx_pools()


func _init_vfx_pools() -> void:
	# 1. Shared TorusMesh + Ring Pool
	var shared_torus := TorusMesh.new()
	shared_torus.inner_radius = 0.22
	shared_torus.outer_radius = 0.32
	shared_torus.rings = 24
	shared_torus.ring_segments = 8

	_ring_timers.resize(RING_POOL_SIZE)
	_ring_durations.resize(RING_POOL_SIZE)
	_ring_target_scales.resize(RING_POOL_SIZE)
	for i in range(RING_POOL_SIZE):
		var inst := MeshInstance3D.new()
		inst.mesh = shared_torus
		inst.visible = false
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		inst.material_override = mat
		add_child(inst)
		_rings.append(inst)
		_ring_mats.append(mat)
		_ring_timers[i] = -1.0
		_ring_durations[i] = 0.25
		_ring_target_scales[i] = 4.0

	# 2. Shared BoxMesh + Sparks Pool
	var shared_spark_box := BoxMesh.new()
	shared_spark_box.size = Vector3(0.17, 0.17, 0.17)
	for i in range(SPARK_POOL_SIZE):
		var sp := CPUParticles3D.new()
		sp.emitting = false
		sp.one_shot = true
		sp.explosiveness = 0.95
		sp.amount = 16
		sp.lifetime = 0.30
		sp.mesh = shared_spark_box
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sp.material_override = smat
		sp.direction = Vector3(0.0, 1.0, 0.0)
		sp.spread = 80.0
		sp.gravity = Vector3(0.0, -18.0, 0.0)
		sp.scale_amount_min = 0.65
		sp.scale_amount_max = 1.35
		add_child(sp)
		_sparks.append(sp)
		_spark_mats.append(smat)

	# 3. Cel-shaded solid dust puffs: opaque earth-colored balls that shrink to nothing (no alpha!)
	var shared_puff := SphereMesh.new()
	shared_puff.radius = 0.16
	shared_puff.height = 0.32
	shared_puff.radial_segments = 8
	shared_puff.rings = 4
	var shared_dust_mat := StandardMaterial3D.new()
	shared_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shared_dust_mat.albedo_color = Color(0.78, 0.62, 0.44, 1.0)
	var shrink_curve := Curve.new()
	shrink_curve.add_point(Vector2(0.0, 1.0))
	shrink_curve.add_point(Vector2(0.55, 0.75))
	shrink_curve.add_point(Vector2(1.0, 0.0))

	for i in range(DUST_POOL_SIZE):
		var d := CPUParticles3D.new()
		d.emitting = false
		d.one_shot = true
		d.explosiveness = 0.95
		d.amount = 4
		d.lifetime = 0.34
		d.mesh = shared_puff
		d.material_override = shared_dust_mat
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.spread = 55.0
		d.gravity = Vector3(0.0, -6.0, 0.0)
		d.damping_min = 6.0
		d.damping_max = 9.0
		d.scale_amount_min = 0.75
		d.scale_amount_max = 1.35
		d.scale_amount_curve = shrink_curve
		add_child(d)
		_dusts.append(d)

	# 4. Callout Label Pool on dedicated overlay CanvasLayer
	_callout_layer = CanvasLayer.new()
	_callout_layer.layer = 3
	add_child(_callout_layer)

	# 4b. Smash Bros Ultimate Kill-Screen Overlay (behind callouts)
	_killscreen_rect = ColorRect.new()
	_killscreen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_killscreen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_killscreen_rect.visible = false
	if ResourceLoader.exists(SMASH_SHADER_PATH):
		_killscreen_mat = ShaderMaterial.new()
		_killscreen_mat.shader = load(SMASH_SHADER_PATH)
		_killscreen_rect.material = _killscreen_mat
	else:
		_killscreen_rect.color = Color(0.9, 0.1, 0.14, 0.55)
	_callout_layer.add_child(_killscreen_rect)

	_callout_timers.resize(CALLOUT_POOL_SIZE)
	_callout_start_y.resize(CALLOUT_POOL_SIZE)

	for i in range(CALLOUT_POOL_SIZE):
		var lbl := Label.new()
		lbl.visible = false
		if _pixel_font:
			lbl.add_theme_font_override("font", _pixel_font)
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.12, 1.0))
		lbl.add_theme_constant_override("outline_size", 8)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.custom_minimum_size = Vector2(280.0, 40.0)
		lbl.pivot_offset = Vector2(140.0, 20.0)
		_callout_layer.add_child(lbl)
		_callouts.append(lbl)
		_callout_timers[i] = -1.0
		_callout_start_y[i] = 0.0

	# 5. Small fast comic onomatopoeia pool (¡CLINK! ¡CRACK! ¡CASI!)
	_ono_timers.resize(ONO_POOL_SIZE)
	_ono_start_y.resize(ONO_POOL_SIZE)
	_ono_rot.resize(ONO_POOL_SIZE)
	for i in range(ONO_POOL_SIZE):
		var ol := Label.new()
		ol.visible = false
		if _pixel_font:
			ol.add_theme_font_override("font", _pixel_font)
		ol.add_theme_font_size_override("font_size", 13)
		ol.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.12, 1.0))
		ol.add_theme_constant_override("outline_size", 7)
		ol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ol.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ol.custom_minimum_size = Vector2(160.0, 24.0)
		ol.pivot_offset = Vector2(80.0, 12.0)
		_callout_layer.add_child(ol)
		_onos.append(ol)
		_ono_timers[i] = -1.0

	# 6. Pooled flying 2D marble icons that arc into the corner bag after Smash KO explosion
	for i in range(BAG_MARBLE_POOL_SIZE):
		var icon := FlyingBagMarble.new()
		_callout_layer.add_child(icon)
		_bag_marbles.append({
			"node": icon,
			"t": -1.0,
			"dur": 0.42,
			"p0": Vector2.ZERO,
			"p1": Vector2.ZERO,
			"p2": Vector2.ZERO,
			"cb": Callable(),
		})


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func reset_state() -> void:
	_is_in_hitstop = false
	_hitstop_end_usec = 0
	_smash_freeze_end_usec = 0
	_slowmo_end_usec = 0
	base_time_scale = 1.0
	Engine.time_scale = 1.0
	if _killscreen_rect:
		_killscreen_rect.visible = false
	if _killscreen_mat:
		_killscreen_mat.set_shader_parameter("intensity", 0.0)
	for entry in _bag_marbles:
		entry["t"] = -1.0
		entry["cb"] = Callable()
		var node := entry["node"] as Control
		if is_instance_valid(node):
			node.visible = false
	for i in range(ONO_POOL_SIZE):
		if i < _ono_timers.size():
			_ono_timers[i] = -1.0
		if i < _onos.size():
			_onos[i].visible = false
	for i in range(RING_POOL_SIZE):
		_ring_timers[i] = -1.0
		if i < _rings.size():
			_rings[i].visible = false
	for i in range(CALLOUT_POOL_SIZE):
		_callout_timers[i] = -1.0
		if i < _callouts.size():
			_callouts[i].visible = false


func _process(delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	if _is_in_hitstop and now_usec >= _hitstop_end_usec:
		_is_in_hitstop = false
	var smash_active := _smash_freeze_end_usec > 0 and now_usec < _smash_freeze_end_usec
	if _smash_freeze_end_usec > 0 and not smash_active:
		_smash_freeze_end_usec = 0
	var slowmo_active := _slowmo_end_usec > 0 and now_usec < _slowmo_end_usec
	if _slowmo_end_usec > 0 and not slowmo_active:
		_slowmo_end_usec = 0

	# Priority: hitstop freeze > Smash KO 0.05x freeze > epic slow-mo > normal speed
	if _is_in_hitstop:
		Engine.time_scale = HITSTOP_TIME_SCALE
	elif smash_active:
		Engine.time_scale = SMASH_TIME_SCALE
	elif slowmo_active:
		Engine.time_scale = _slowmo_scale
	elif Engine.time_scale != base_time_scale:
		Engine.time_scale = base_time_scale

	if _killscreen_rect:
		if smash_active:
			_killscreen_rect.visible = true
			if _killscreen_mat:
				var rem_sec := float(_smash_freeze_end_usec - now_usec) / 1000000.0
				var fade := clampf(rem_sec / 0.14, 0.0, 1.0)
				_killscreen_mat.set_shader_parameter("intensity", fade)
		elif _killscreen_rect.visible:
			_killscreen_rect.visible = false
			if _killscreen_mat:
				_killscreen_mat.set_shader_parameter("intensity", 0.0)

	# Animate small onomatopoeias & flying bag marbles using real-time delta
	var real_dt := clampf(float(now_usec - _last_proc_usec) / 1000000.0, 0.0, 0.05)
	_last_proc_usec = now_usec
	for entry in _bag_marbles:
		var bt: float = entry["t"]
		if bt >= 0.0:
			bt += real_dt
			var bdur: float = entry["dur"]
			var icon := entry["node"] as Control
			if bt >= bdur:
				entry["t"] = -1.0
				if is_instance_valid(icon):
					icon.visible = false
				var cb: Callable = entry["cb"]
				entry["cb"] = Callable()
				if cb.is_valid():
					cb.call()
			else:
				entry["t"] = bt
				var bp := bt / bdur
				var ease_p := bp * bp * (3.0 - 2.0 * bp)
				var p0: Vector2 = entry["p0"]
				var p1: Vector2 = entry["p1"]
				var p2: Vector2 = entry["p2"]
				var one_m := 1.0 - ease_p
				var pos := one_m * one_m * p0 + 2.0 * one_m * ease_p * p1 + ease_p * ease_p * p2
				if is_instance_valid(icon):
					icon.position = pos - Vector2(15.0, 15.0)
					var sc := lerpf(1.35, 0.72, bp)
					icon.scale = Vector2(sc, sc)
					icon.visible = true
	for i in range(ONO_POOL_SIZE):
		var ot := _ono_timers[i]
		if ot >= 0.0:
			ot += real_dt
			var odur := 0.46
			if ot >= odur:
				_ono_timers[i] = -1.0
				_onos[i].visible = false
			else:
				_ono_timers[i] = ot
				var op := ot / odur
				var pop := lerpf(0.2, 1.25, clampf(ot / 0.07, 0.0, 1.0)) if ot < 0.07 else lerpf(1.25, 1.0, clampf((ot - 0.07) / 0.08, 0.0, 1.0))
				_onos[i].scale = Vector2(pop, pop)
				_onos[i].rotation = _ono_rot[i]
				_onos[i].position.y = _ono_start_y[i] - 26.0 * op
				_onos[i].modulate.a = 1.0 if op < 0.7 else (1.0 - (op - 0.7) / 0.3)

	# Animate pooled shockwave rings (zero Tween allocations!)
	var dt := clampf(delta, 0.0, 0.05)
	for i in range(RING_POOL_SIZE):
		var t := _ring_timers[i]
		if t >= 0.0:
			t += dt
			var dur := _ring_durations[i]
			if t >= dur:
				_ring_timers[i] = -1.0
				_rings[i].visible = false
			else:
				_ring_timers[i] = t
				var p := clampf(t / dur, 0.0, 1.0)
				var eased := 1.0 - pow(1.0 - p, 3.0)
				var sc := lerpf(1.0, _ring_target_scales[i], eased)
				_rings[i].scale = Vector3(sc, 1.0, sc)
				_ring_mats[i].albedo_color.a = (1.0 - p) * 0.92

	# Animate pooled callout labels
	for i in range(CALLOUT_POOL_SIZE):
		var ct := _callout_timers[i]
		if ct >= 0.0:
			ct += dt
			var cdur := 0.72
			if ct >= cdur:
				_callout_timers[i] = -1.0
				_callouts[i].visible = false
			else:
				_callout_timers[i] = ct
				var cp := clampf(ct / cdur, 0.0, 1.0)
				var pop_s := lerpf(0.35, 1.12, clampf(ct / 0.11, 0.0, 1.0)) if ct < 0.11 else 1.0
				_callouts[i].scale = Vector2(pop_s, pop_s)
				_callouts[i].position.y = _callout_start_y[i] - 50.0 * (1.0 - pow(1.0 - cp, 2.0))
				_callouts[i].modulate.a = 1.0 if cp < 0.68 else (1.0 - (cp - 0.68) / 0.32)


func trigger_hitstop(duration_sec: float, force: bool = false) -> void:
	if not hitstop_enabled or duration_sec <= 0.0:
		return
	var now := Time.get_ticks_usec()
	if not force and not _is_in_hitstop and (now - _last_hitstop_usec) < HITSTOP_COOLDOWN_USEC:
		return

	var new_end := now + int(duration_sec * 1000000.0)
	if new_end > _hitstop_end_usec:
		_hitstop_end_usec = new_end
	_last_hitstop_usec = now
	_is_in_hitstop = true
	Engine.time_scale = HITSTOP_TIME_SCALE


func is_in_hitstop() -> bool:
	return _is_in_hitstop


func is_in_smash_freeze() -> bool:
	return _smash_freeze_end_usec > 0 and Time.get_ticks_usec() < _smash_freeze_end_usec


## Smash Bros Ultimate style KO freeze (Engine.time_scale = 0.05) + red/black/white anime kill-screen.
func trigger_smash_ko(impact_screen_pos: Vector2, vp_size: Vector2, freeze_sec: float = 0.48) -> void:
	var now := Time.get_ticks_usec()
	_is_in_hitstop = false
	_hitstop_end_usec = 0
	_smash_freeze_dur_usec = maxi(50000, int(freeze_sec * 1000000.0))
	_smash_freeze_end_usec = maxi(_smash_freeze_end_usec, now + _smash_freeze_dur_usec)
	Engine.time_scale = SMASH_TIME_SCALE

	if _killscreen_rect:
		_killscreen_rect.visible = true
	if _killscreen_mat and vp_size.x > 1.0 and vp_size.y > 1.0:
		var uv := Vector2(
			clampf(impact_screen_pos.x / vp_size.x, 0.08, 0.92),
			clampf(impact_screen_pos.y / vp_size.y, 0.08, 0.92)
		)
		_killscreen_mat.set_shader_parameter("impact_uv", uv)
		_killscreen_mat.set_shader_parameter("aspect", vp_size.x / vp_size.y)
		_killscreen_mat.set_shader_parameter("intensity", 1.0)


## Epic slow motion (e.g. final lethal KO): time_scale for `real_duration` seconds of real time.
func trigger_slowmo(p_scale: float = 0.2, real_duration: float = 0.5) -> void:
	_slowmo_scale = clampf(p_scale, 0.05, 1.0)
	var end_usec := Time.get_ticks_usec() + int(real_duration * 1000000.0)
	# If a hitstop is running, extend slow-mo so it still lasts the full duration after the freeze
	if _is_in_hitstop and _hitstop_end_usec > Time.get_ticks_usec():
		end_usec += _hitstop_end_usec - Time.get_ticks_usec()
	_slowmo_end_usec = maxi(_slowmo_end_usec, end_usec)


## Mobile haptics (Input.vibrate_handheld) – no-op on desktop.
func haptic(ms: int) -> void:
	if not haptics_enabled or ms <= 0:
		return
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func _acquire_audio_player() -> AudioStreamPlayer:
	if _sfx_players.is_empty():
		return null
	# Prefer an idle non-playing AudioStreamPlayer from the pool so active hits are never cut off!
	for offset in range(_sfx_players.size()):
		var idx := (_sfx_idx + offset) % _sfx_players.size()
		var candidate := _sfx_players[idx]
		if not candidate.playing:
			_sfx_idx = (idx + 1) % _sfx_players.size()
			return candidate
	# Fallback round-robin if all 12 voices are active simultaneously
	var fallback := _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	return fallback


## Choque de vidrio que sube de tono con cada choque seguido del mismo tiro (combo musical).
## Escala mayor: do re mi sol la do...
const COMBO_STEPS := [1.0, 1.122, 1.26, 1.498, 1.682, 2.0, 2.245]
func play_combo_clack(intensity: float, combo: int) -> void:
	var step: float = COMBO_STEPS[clampi(combo, 0, COMBO_STEPS.size() - 1)]
	_play_stream(_hit_stream, intensity, step / lerpf(1.07, 0.92, clampf(intensity, 0.0, 1.0)), 0.0)


## Pop grave al caer al hoyo.
func play_pocket_pop() -> void:
	_play_stream(_hit_stream, 1.0, 0.5, 2.0)


func play_marble_hit(intensity: float) -> void:
	play_bounce_sfx(intensity, 1.0, 0.0)


func play_bounce_sfx(intensity: float, pitch_mult: float = 1.0, vol_offset_db: float = 0.0) -> void:
	_play_stream(_hit_stream, intensity, pitch_mult, vol_offset_db)


## Rock impact uses the dedicated stone "thock" sample.
func play_rock_sfx(intensity: float) -> void:
	if _rock_stream == null:
		play_bounce_sfx(intensity, 0.88, -1.0)
		return
	_play_stream(_rock_stream, intensity, 1.0, 0.5)


## Corcholata bumper uses the metallic ping sample.
func play_bumper_sfx(intensity: float) -> void:
	if _bumper_stream == null:
		play_bounce_sfx(intensity, 1.32, 0.5)
		return
	_play_stream(_bumper_stream, intensity, 1.0, -2.0)


func _play_stream(stream: AudioStream, intensity: float, pitch_mult: float, vol_offset_db: float) -> void:
	if stream == null or _sfx_players.is_empty():
		return
	var p := _acquire_audio_player()
	if p == null:
		return
	if p.playing:
		p.stop()
	if p.stream != stream:
		p.stream = stream
	var cl := clampf(intensity, 0.0, 1.0)
	p.volume_db = clampf(lerpf(-8.5, 2.2, cl) + vol_offset_db, -24.0, 4.0)
	p.pitch_scale = clampf((lerpf(1.07, 0.92, cl) + randf_range(-0.03, 0.03)) * pitch_mult, 0.45, 2.2)
	p.play(0.0)


## Small fast comic word right at the impact point.
func spawn_onomatopoeia(screen_pos: Vector2, text: String, color: Color = Color(1.0, 1.0, 1.0)) -> void:
	if _onos.is_empty():
		return
	var idx := _ono_idx
	_ono_idx = (_ono_idx + 1) % ONO_POOL_SIZE
	var lbl := _onos[idx]
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	var jitter := Vector2(randf_range(-18.0, 18.0), randf_range(-8.0, 8.0))
	var start_pos := screen_pos - Vector2(80.0, 12.0) + jitter
	lbl.position = start_pos
	lbl.modulate.a = 1.0
	lbl.scale = Vector2(0.2, 0.2)
	lbl.visible = true
	_ono_start_y[idx] = start_pos.y
	_ono_rot[idx] = deg_to_rad(randf_range(-14.0, 14.0))
	_ono_timers[idx] = 0.0


## 3-4 solid dust balls kicked up at a position (hard launch / hard brake).
func spawn_dust_puff(pos: Vector3, kick_dir: Vector3 = Vector3.ZERO, strength: float = 1.0) -> void:
	if _dusts.is_empty():
		return
	var s := clampf(strength, 0.3, 1.0)
	var d := _dusts[_dust_idx]
	_dust_idx = (_dust_idx + 1) % DUST_POOL_SIZE
	d.position = Vector3(pos.x, 0.18, pos.z)
	var flat := Vector3(kick_dir.x, 0.0, kick_dir.z)
	flat = flat.normalized() if flat.length_squared() > 0.001 else Vector3.ZERO
	d.direction = (flat + Vector3(0.0, 0.8, 0.0)).normalized()
	d.spread = 50.0 if flat != Vector3.ZERO else 85.0
	d.initial_velocity_min = 2.2 * s
	d.initial_velocity_max = 4.6 * s
	d.amount = 3 if s < 0.6 else 4
	# bolitas de polvo más grandes cuanto más fuerte el golpe
	var k := lerpf(0.6, 1.35, (s - 0.3) / 0.7)
	d.scale_amount_min = 0.75 * k
	d.scale_amount_max = 1.35 * k
	d.restart()


func _trigger_ring(pos: Vector3, target_scale: float, dur: float, color: Color, use_exact_y: bool = false) -> void:
	if _rings.is_empty():
		return
	var idx := _ring_idx
	_ring_idx = (_ring_idx + 1) % RING_POOL_SIZE
	var r := _rings[idx]
	r.position = pos if use_exact_y else Vector3(pos.x, 0.11, pos.z)
	r.scale = Vector3.ONE
	r.visible = true
	_ring_mats[idx].albedo_color = Color(color.r, color.g, color.b, 0.92)
	_ring_durations[idx] = dur
	_ring_target_scales[idx] = target_scale
	_ring_timers[idx] = 0.0


## Mid-air burst when a KO'd marble blasts off-screen.
func spawn_ko_sky_explosion(world_pos: Vector3, victim_color: Color) -> void:
	var burst_col := victim_color.lerp(Color.WHITE, 0.35)
	_trigger_ring(world_pos, 9.5, 0.32, burst_col, true)
	play_bounce_sfx(1.0, 1.48, 1.0)
	if not _sparks.is_empty():
		var idx := _spark_idx
		_spark_idx = (_spark_idx + 1) % SPARK_POOL_SIZE
		var sp := _sparks[idx]
		sp.position = world_pos
		_spark_mats[idx].albedo_color = burst_col
		sp.initial_velocity_min = 9.0
		sp.initial_velocity_max = 18.0
		sp.restart()


## Arcing 2D marble sprite from the KO explosion straight into the top-left HUD bag counter.
func spawn_marble_to_bag_anim(from_screen: Vector2, to_screen: Vector2, m_color: Color, on_arrive: Callable) -> void:
	if _bag_marbles.is_empty():
		if on_arrive.is_valid():
			on_arrive.call()
		return
	var entry := _bag_marbles[_bag_marble_idx]
	_bag_marble_idx = (_bag_marble_idx + 1) % BAG_MARBLE_POOL_SIZE
	var icon := entry["node"] as FlyingBagMarble
	icon.fill_color = m_color
	icon.queue_redraw()
	icon.position = from_screen - Vector2(15.0, 15.0)
	icon.scale = Vector2(1.35, 1.35)
	icon.visible = true
	entry["p0"] = from_screen
	entry["p1"] = (from_screen + to_screen) * 0.5 + Vector2(60.0, -140.0)
	entry["p2"] = to_screen
	entry["dur"] = 0.42
	entry["t"] = 0.0
	entry["cb"] = on_arrive


func spawn_launch_burst(pos: Vector3, launch_dir: Vector3, strength: float) -> void:
	var s := clampf(strength, 0.2, 1.0)
	_trigger_ring(pos, 3.2 * s, 0.18, Color(0.95, 0.86, 0.70))
	spawn_dust_puff(pos, -launch_dir, s)


func spawn_impact_vfx(pos: Vector3, intensity: float, accent_color: Color = Color(1.0, 0.92, 0.72), is_ko: bool = false) -> void:
	var cl := clampf(intensity, 0.0, 1.0)
	var target_scale := 7.6 if is_ko else lerpf(2.4, 5.6, cl)
	var dur := 0.34 if is_ko else 0.22
	_trigger_ring(pos, target_scale, dur, accent_color)

	if _sparks.is_empty():
		return
	var idx := _spark_idx
	_spark_idx = (_spark_idx + 1) % SPARK_POOL_SIZE
	var sp := _sparks[idx]
	sp.position = Vector3(pos.x, 0.45, pos.z)
	_spark_mats[idx].albedo_color = accent_color
	sp.initial_velocity_min = 4.5 + 5.5 * cl
	sp.initial_velocity_max = 8.5 + 11.5 * cl
	sp.restart()


func spawn_callout(_hud_parent: Node, screen_pos: Vector2, text: String, color: Color = Color(1.0, 0.90, 0.25)) -> void:
	if _callouts.is_empty():
		return
	var idx := _callout_idx
	_callout_idx = (_callout_idx + 1) % CALLOUT_POOL_SIZE
	var lbl := _callouts[idx]
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	var start_pos := screen_pos - Vector2(140.0, 24.0)
	lbl.position = start_pos
	lbl.modulate.a = 1.0
	lbl.scale = Vector2(0.35, 0.35)
	lbl.visible = true
	_callout_start_y[idx] = start_pos.y
	_callout_timers[idx] = 0.0
