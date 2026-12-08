extends Node3D
class_name Main

enum GameState { AIMING, MOVING, RESOLVE_TURN, GAME_OVER }

const MARBLE_SCENE := preload("res://scenes/Marble.tscn")
const MENU_SCENE_PATH := "res://scenes/MainMenu.tscn"

@export var max_pull: float = 210.0
@export var deadzone: float = 25.0
@export var force_multiplier: float = 0.185
@export var stop_speed_threshold: float = 0.45
@export var ai_enabled: bool = true

var state: GameState = GameState.AIMING
var is_opening_phase: bool = true
var marbles: Array[Marble] = []
var _has_thrown_in: Array[bool] = []
var _shared_launch_spot: Vector2 = Vector2.ZERO
var current_player_index: int = 0
var active_marble: Marble = null

var is_dragging: bool = false
var _active_touch_index: int = -1
var drag_start: Vector2 = Vector2.ZERO
var drag_current: Vector2 = Vector2.ZERO
var pull_vector: Vector2 = Vector2.ZERO
var shot_cancelled: bool = true

var _ai_thinking: bool = false
var _ai_timer: float = 0.0
var _ai_windup_duration: float = 0.72
var _ai_planned_vel: Vector3 = Vector3.ZERO

var captured_hole_this_turn: bool = false
var eliminated_this_turn: Array[Marble] = []
var _rivals_hit_this_shot: Array[Marble] = []
var _used_carambola_bonus: bool = false
var _shot_grace_frames: int = 0
var _handled_pair_impacts: Dictionary = {}
var _handled_obs_impacts: Dictionary = {}
var _pending_bounces: Array[Dictionary] = []
var _pending_obstacle_impulses: Array[Dictionary] = []
var _max_pull_buzzed: bool = false
var _near_miss_state: Dictionary = {}
var _prev_speeds: Dictionary = {}
var _dust_cooldown_usec: Dictionary = {}
var _active_ko_flights: int = 0
var _round_won_marbles: int = 0
var _turns_until_powerup: int = 2
var _tazo_used_this_turn: bool = false
var _used_tazo_id: String = ""

@onready var camera_rig: CameraRig = $CameraRig
@onready var camera: Camera3D = $CameraRig/PitchPivot/Camera3D
@onready var juice: JuiceManager = $JuiceManager
@onready var arena: Arena = $Arena
@onready var hole: Hole = $Hole
@onready var marbles_container: Node3D = $MarblesContainer
@onready var hud: CanvasLayer = $HUD
@onready var aim_visual: AimVisual = $HUD/AimVisual

@onready var floating_hud: FloatingHud = $HUD/SafeTopMargin
@onready var pause_modal: Control = $HUD/PauseModal
@onready var resume_button: Button = $HUD/PauseModal/Center/Panel/Margin/VBox/ResumeButton
@onready var pause_restart_button: Button = $HUD/PauseModal/Center/Panel/Margin/VBox/PauseRestartButton
@onready var pause_menu_button: Button = $HUD/PauseModal/Center/Panel/Margin/VBox/PauseMenuButton
@onready var game_over_modal: Control = $HUD/GameOverModal
@onready var winner_label: Label = $HUD/GameOverModal/Center/ModalPanel/Margin/VBox/WinnerLabel
@onready var economy_label: Label = $HUD/GameOverModal/Center/ModalPanel/Margin/VBox/EconomyLabel
@onready var modal_restart_button: Button = $HUD/GameOverModal/Center/ModalPanel/Margin/VBox/ModalButtons/PlayAgainButton
@onready var modal_menu_button: Button = $HUD/GameOverModal/Center/ModalPanel/Margin/VBox/ModalButtons/ModalMenuButton


const TEX_PLAY := preload("res://assets/ui/icons/icon_play.png")
const TEX_RESTART := preload("res://assets/ui/icons/icon_restart.png")
const TEX_HOME := preload("res://assets/ui/icons/icon_home.png")


func _ready() -> void:
	hole.marble_captured.connect(_on_hole_marble_captured)
	hole.matona_drowned.connect(_on_hole_matona_drowned)
	modal_restart_button.pressed.connect(_on_restart_pressed)
	if modal_menu_button:
		modal_menu_button.pressed.connect(_on_menu_pressed)
	if floating_hud:
		floating_hud.pause_pressed.connect(_on_pause_pressed)
		floating_hud.tazo_pressed.connect(_on_tazo_pressed)
	if resume_button:
		resume_button.pressed.connect(_on_resume_pressed)
	if pause_restart_button:
		pause_restart_button.pressed.connect(_on_restart_pressed)
	if pause_menu_button:
		pause_menu_button.pressed.connect(_on_menu_pressed)

	GameConfig.style_comic_button(resume_button, Color(0.14, 0.78, 0.36), TEX_PLAY, 48)
	GameConfig.style_comic_button(pause_restart_button, Color(0.95, 0.48, 0.14), TEX_RESTART, 48)
	GameConfig.style_comic_button(pause_menu_button, Color(0.18, 0.66, 0.94), TEX_HOME, 48)
	GameConfig.style_comic_button(modal_restart_button, Color(0.95, 0.48, 0.14), TEX_RESTART, 48)
	GameConfig.style_comic_button(modal_menu_button, Color(0.18, 0.66, 0.94), TEX_HOME, 48)

	start_round(false, true)


func _exit_tree() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0


func _on_pause_pressed() -> void:
	if state == GameState.GAME_OVER or not pause_modal:
		return
	pause_modal.visible = true
	get_tree().paused = true


func _on_resume_pressed() -> void:
	if pause_modal:
		pause_modal.visible = false
	get_tree().paused = false


func _on_restart_pressed() -> void:
	get_tree().paused = false
	if pause_modal:
		pause_modal.visible = false
	start_round(false, true)


func _on_menu_pressed() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if juice:
		juice.reset_state()
	if ResourceLoader.exists(MENU_SCENE_PATH):
		get_tree().change_scene_to_file(MENU_SCENE_PATH)


func start_round(skip_opening: bool = false, randomize_map: bool = false) -> void:
	get_tree().paused = false
	if pause_modal:
		pause_modal.visible = false
	if juice:
		juice.reset_state()
	if camera_rig:
		camera_rig.reset_hybrid_state()
	is_dragging = false
	_active_touch_index = -1
	_ai_thinking = false
	shot_cancelled = true
	aim_visual.clear_aim()
	game_over_modal.visible = false
	_handled_pair_impacts.clear()
	_handled_obs_impacts.clear()
	_pending_bounces.clear()
	_pending_obstacle_impulses.clear()
	_rivals_hit_this_shot.clear()
	_used_carambola_bonus = false
	_active_ko_flights = 0
	_round_won_marbles = 0
	_turns_until_powerup = 2
	_tazo_used_this_turn = false
	_used_tazo_id = ""
	if floating_hud:
		floating_hud.update_bank_display(GameConfig.marbles_bank)

	for child in marbles_container.get_children():
		if child is Marble:
			var old_m := child as Marble
			old_m.is_eliminated = true
			old_m.set_physics_process(false)
			old_m.set_process(false)
			old_m.collision_layer = 0
			old_m.collision_mask = 0
			if old_m.marble_collided.is_connected(_on_marble_collided):
				old_m.marble_collided.disconnect(_on_marble_collided)
			if old_m.marble_impact.is_connected(_on_marble_impact):
				old_m.marble_impact.disconnect(_on_marble_impact)
			if old_m.marble_landed.is_connected(_on_marble_landed):
				old_m.marble_landed.disconnect(_on_marble_landed)
		marbles_container.remove_child(child)
		child.queue_free()
	marbles.clear()
	_has_thrown_in.clear()

	# Generate new randomized pit position & obstacles (Corcholatas, Rocks, Brake Bag, Mud)
	var should_randomize := randomize_map or (not skip_opening)
	var new_pit_center := arena.generate_round_layout(should_randomize)
	hole.position = Vector3(new_pit_center.x, 0.0, new_pit_center.y)
	hole.reset_for_round()

	var hw := arena.half_width
	var hl := arena.half_length
	var count := clampi(GameConfig.player_count, 2, 4)

	# ALL marbles launch from the exact same shared starting spot ("La Raya") at South center!
	_shared_launch_spot = Vector2(0.0, hl + 0.95)

	var skip_zones := [
		Vector2(-4.5, hl - 2.2),
		Vector2(-1.5, hl - 2.2),
		Vector2(1.5, hl - 2.2),
		Vector2(4.5, hl - 2.2),
	]

	for i in range(count):
		var cfg := GameConfig.get_player_config(i)
		var marble := MARBLE_SCENE.instantiate() as Marble
		marbles_container.add_child(marble)
		marble.setup(
			i,
			String(cfg.get("name", "J%d" % (i + 1))),
			cfg.get("primary_color", Color.RED),
			cfg.get("secondary_color", Color.ORANGE),
			String(cfg.get("style_id", "trebol"))
		)
		marble.configure_arena_bounds(
			hw,
			hl,
			arena.pit_radius,
			arena.pit_depth,
			arena.pit_center,
			arena.mud_center,
			arena.mud_radius
		)
		marble.marble_collided.connect(_on_marble_collided)
		marble.marble_impact.connect(_on_marble_impact)
		marble.marble_landed.connect(_on_marble_landed)
		# Humanos usan su mazo guardado; los bots reciben un mazo al azar cada partida
		marble.deck = TazoDB.random_deck() if GameConfig.is_slot_ai(i) else GameConfig.get_player_deck(i)
		marbles.append(marble)

		if skip_opening:
			var lz: Vector2 = skip_zones[i]
			var gy := Arena.sample_ground_height(lz, arena.pit_radius, arena.pit_depth, arena.pit_center)
			marble.position = Vector3(lz.x, gy + Marble.MARBLE_RADIUS, lz.y)
			_has_thrown_in.append(true)
		else:
			marble.place_for_opening_throw(_shared_launch_spot, 1.45)
			marble.visible = false
			_has_thrown_in.append(false)

	is_opening_phase = not skip_opening
	current_player_index = 0
	active_marble = marbles[0]
	captured_hole_this_turn = false
	eliminated_this_turn.clear()

	_begin_aiming_for_current_player()


func _begin_aiming_for_current_player() -> void:
	state = GameState.AIMING
	is_dragging = false
	_active_touch_index = -1
	shot_cancelled = true
	aim_visual.clear_aim()
	if camera_rig:
		camera_rig.set_aim_tension(0.0)

	if not is_instance_valid(active_marble) or active_marble.is_eliminated:
		return

	if is_opening_phase and not _has_thrown_in[current_player_index]:
		active_marble.place_for_opening_throw(_shared_launch_spot, 1.45)
		active_marble.visible = true

	active_marble.is_active_turn = true
	if camera_rig:
		camera_rig.set_follow_target(active_marble.global_position)

	_update_hud()

	if ai_enabled and GameConfig.is_slot_ai(current_player_index):
		_start_ai_turn()
	else:
		_ai_thinking = false


func _start_ai_turn() -> void:
	_ai_maybe_use_tazo()
	_ai_thinking = true
	_ai_timer = 0.0
	_ai_windup_duration = 0.68
	var opening_now := is_opening_phase and not _has_thrown_in[current_player_index]
	_ai_planned_vel = MarbleAI.compute_shot_velocity(
		active_marble,
		marbles,
		arena,
		opening_now
	)


func _is_current_turn_human() -> bool:
	if not ai_enabled:
		return true
	return not GameConfig.is_slot_ai(current_player_index)


func _unhandled_input(event: InputEvent) -> void:
	# Freno de Mano: tocar la pantalla mientras tu canica rueda la clava en seco
	if state == GameState.MOVING and event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		if _is_current_turn_human() and is_instance_valid(active_marble) and active_marble.brake_armed:
			_trigger_hand_brake()
		return
	if state != GameState.AIMING:
		return
	if not _is_current_turn_human():
		return
	if not is_instance_valid(active_marble) or active_marble.is_eliminated:
		return
	if game_over_modal.visible:
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			# Los toques sobre botones del HUD (Tazos, pausa) no inician un tiro
			if not is_dragging and floating_hud and floating_hud.is_screen_point_on_controls(touch.position):
				return
			if not is_dragging:
				is_dragging = true
				_active_touch_index = touch.index
				drag_start = touch.position
				drag_current = touch.position
				pull_vector = Vector2.ZERO
				shot_cancelled = true
		elif touch.index == _active_touch_index:
			if is_dragging:
				is_dragging = false
				_active_touch_index = -1
				aim_visual.clear_aim()
				if camera_rig:
					camera_rig.set_aim_tension(0.0)
				if not shot_cancelled:
					_shoot_active_marble()
				else:
					active_marble.clear_aim_charge()
	elif event is InputEventScreenDrag and is_dragging:
		var drag := event as InputEventScreenDrag
		if drag.index == _active_touch_index:
			drag_current = drag.position
			pull_vector = (drag_start - drag_current).limit_length(max_pull)
			shot_cancelled = pull_vector.length() < deadzone
			# Haptic tick (15 ms) the moment you reach maximum pull force
			var pull_len := pull_vector.length()
			if pull_len >= max_pull - 0.5:
				if not _max_pull_buzzed:
					_max_pull_buzzed = true
					if juice:
						juice.haptic(15)
			elif pull_len < max_pull * 0.92:
				_max_pull_buzzed = false
			_refresh_aim_visual()


func _process(delta: float) -> void:
	if camera_rig:
		if (state == GameState.AIMING or state == GameState.MOVING) and is_instance_valid(active_marble) and not active_marble.is_eliminated:
			camera_rig.set_follow_target(active_marble.global_position)
		else:
			camera_rig.set_follow_target(Vector3.ZERO)

	if state == GameState.AIMING and is_instance_valid(active_marble) and not active_marble.is_eliminated:
		if _ai_thinking:
			_process_ai_windup(delta)
		elif is_dragging:
			_refresh_aim_visual()


func _process_ai_windup(delta: float) -> void:
	_ai_timer += delta
	var dir_3d := _ai_planned_vel.normalized()
	var planned_speed := _ai_planned_vel.length()
	var target_strength := clampf(planned_speed / (max_pull * force_multiplier), 0.25, 1.0)

	if _ai_timer >= 0.22 and _ai_timer < _ai_windup_duration:
		var t := clampf((_ai_timer - 0.22) / (_ai_windup_duration - 0.22), 0.0, 1.0)
		var cur_str := target_strength * t
		active_marble.set_aim_charge(dir_3d, cur_str)
		var stub_dist := lerpf(1.4, 3.4, cur_str)
		var start_3d := active_marble.global_position + dir_3d * (Marble.MARBLE_RADIUS * 0.85)
		var end_3d := start_3d + dir_3d * stub_dist
		var pts := PackedVector2Array()
		for i in range(6):
			var p3 := start_3d.lerp(end_3d, float(i) / 5.0)
			if not camera.is_position_behind(p3):
				pts.append(camera.unproject_position(p3))
		var m_scr := camera.unproject_position(active_marble.global_position) if not camera.is_position_behind(active_marble.global_position) else Vector2(360.0, 640.0)
		aim_visual.update_aim_short(pts, Vector2(0.0, -cur_str * max_pull), max_pull, deadzone, m_scr, m_scr)

	if _ai_timer >= _ai_windup_duration:
		_ai_thinking = false
		aim_visual.clear_aim()
		_execute_launch_velocity(_ai_planned_vel)


func _constrain_opening_world_dir(raw_dir: Vector3) -> Vector3:
	if not is_opening_phase or _has_thrown_in[current_player_index]:
		return raw_dir
	# Everyone launches from South "La Raya" into the arena (-Z North hemisphere)
	var inward := Vector3(0.0, 0.0, -1.0)
	if raw_dir.dot(inward) >= 0.28:
		return raw_dir
	var side_amt := clampf(raw_dir.x, -0.88, 0.88)
	return Vector3(side_amt, 0.0, -0.52).normalized()


func _refresh_aim_visual() -> void:
	if shot_cancelled or pull_vector.length() < deadzone:
		aim_visual.clear_aim()
		active_marble.clear_aim_charge()
		if camera_rig:
			camera_rig.set_aim_tension(0.0)
		return

	var world_dir := _constrain_opening_world_dir(camera_rig.screen_pull_to_world_dir(pull_vector))
	var strength := clampf(pull_vector.length() / max_pull, 0.0, 1.0)
	active_marble.set_aim_charge(world_dir, strength)
	if camera_rig:
		camera_rig.set_aim_pull(strength, world_dir, active_marble.global_position)

	var stub_dist := lerpf(1.4, 3.4, strength)
	var start_3d := active_marble.global_position + world_dir * (Marble.MARBLE_RADIUS * 0.85)
	var end_3d := start_3d + world_dir * stub_dist

	var pts := PackedVector2Array()
	var steps := 5
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p3 := start_3d.lerp(end_3d, t)
		if not camera.is_position_behind(p3):
			pts.append(camera.unproject_position(p3))

	aim_visual.update_aim_short(pts, pull_vector, max_pull, deadzone, drag_start, drag_current)


func _shoot_active_marble() -> void:
	var world_dir := _constrain_opening_world_dir(camera_rig.screen_pull_to_world_dir(pull_vector))
	var launch_speed := pull_vector.length() * force_multiplier
	_execute_launch_velocity(world_dir * launch_speed)


func _execute_launch_velocity(vel_3d: Vector3) -> void:
	captured_hole_this_turn = false
	hole.reset_shot_lock()
	eliminated_this_turn.clear()
	_rivals_hit_this_shot.clear()
	_near_miss_state.clear()
	_prev_speeds.clear()
	_max_pull_buzzed = false
	active_marble.is_active_turn = false

	var world_dir := vel_3d.normalized() if vel_3d.length_squared() > 0.001 else Vector3.FORWARD
	var speed := vel_3d.length()
	var strength := clampf(speed / (max_pull * force_multiplier), 0.15, 1.0)

	if is_opening_phase and not _has_thrown_in[current_player_index]:
		_has_thrown_in[current_player_index] = true
		var throw_speed := clampf(speed * 0.78, 9.5, 24.5)
		active_marble.launch_opening_throw(world_dir * throw_speed, lerpf(2.2, 3.6, strength))
	else:
		var impulse := world_dir * (speed * active_marble.mass)
		active_marble.apply_central_impulse(impulse)
		if juice:
			juice.spawn_launch_burst(active_marble.global_position, world_dir, strength)

	active_marble.play_launch_squash(world_dir, strength)
	if strength >= 0.7:
		# Hard shot: cartoon squash that springs back elastically + guaranteed speed ribbon
		active_marble.play_elastic_squash(clampf((strength - 0.55) / 0.45, 0.4, 1.0))
		active_marble.boost_trail(0.35)
	if camera_rig:
		camera_rig.release_aim_snap(strength)
		camera_rig.add_trauma(0.18 * strength, 0.0, -world_dir)

	_shot_grace_frames = 3
	state = GameState.MOVING
	_update_hud()


func _physics_process(_delta: float) -> void:
	# Apply queued marble-to-marble & obstacle velocity impulses safely outside Jolt's callback flush!
	if not _pending_bounces.is_empty():
		for b in _pending_bounces:
			var m1: Marble = b["m1"]
			var m2: Marble = b["m2"]
			if is_instance_valid(m1) and not m1.is_eliminated:
				m1.linear_velocity = b["v1"]
				m1.prev_velocity = b["v1"]
			if m2 != null and is_instance_valid(m2) and not m2.is_eliminated:
				m2.linear_velocity = b["v2"]
				m2.prev_velocity = b["v2"]
				var hop: float = b["hop2"]
				if hop > 0.0:
					m2.add_vertical_hop(hop)
		_pending_bounces.clear()

	if not _pending_obstacle_impulses.is_empty():
		for ob in _pending_obstacle_impulses:
			var m: Marble = ob["m"]
			if is_instance_valid(m) and not m.is_eliminated:
				m.linear_velocity = ob["vel"]
				m.prev_velocity = ob["vel"]
				var hop_y: float = ob["hop"]
				if hop_y > 0.0:
					m.add_vertical_hop(hop_y)
		_pending_obstacle_impulses.clear()

	_handled_pair_impacts.clear()
	_handled_obs_impacts.clear()

	if state != GameState.MOVING:
		return

	if _shot_grace_frames > 0:
		_shot_grace_frames -= 1
		return

	var any_moving := false
	if (juice and juice.is_in_smash_freeze()) or _active_ko_flights > 0:
		any_moving = true
	for idx in range(marbles.size()):
		if is_opening_phase and not _has_thrown_in[idx]:
			continue
		var m := marbles[idx]
		if not is_instance_valid(m) or m.is_eliminated:
			continue
		_track_shot_feel(m)
		if m.is_airborne():
			any_moving = true
			continue
		if m.linear_velocity.length() < stop_speed_threshold:
			m.linear_velocity = Vector3.ZERO
		else:
			any_moving = true

	if not any_moving:
		state = GameState.RESOLVE_TURN
		_resolve_turn()


## Per-marble feel tracking while a shot is rolling: "¡CASI!" near-misses + hard-brake dust.
func _track_shot_feel(m: Marble) -> void:
	var id := m.get_instance_id()
	var xz := Vector2(m.global_position.x, m.global_position.z)
	var spd := Vector2(m.linear_velocity.x, m.linear_velocity.z).length()

	# 1) Hard brake dust: sudden big speed drop in one physics frame (mud, sandbag, heavy hit)
	var prev_spd: float = _prev_speeds.get(id, spd)
	_prev_speeds[id] = spd
	if not m.is_airborne() and prev_spd - spd >= 4.5 and prev_spd >= 6.0:
		var now := Time.get_ticks_usec()
		var last: int = _dust_cooldown_usec.get(id, 0)
		if now - last >= 250000:
			_dust_cooldown_usec[id] = now
			if juice:
				juice.spawn_dust_puff(m.global_position, m.linear_velocity, clampf((prev_spd - spd) / 12.0, 0.4, 1.0))

	# 2) "¡CASI!": a non-Matona marble skims the Pozo lip and escapes without being crowned
	if m.is_matona:
		_near_miss_state.erase(id)
		return
	var r := xz.distance_to(arena.pit_center)
	var pr := arena.pit_radius
	var st: Dictionary = _near_miss_state.get(id, {"entered": false, "shown": false})
	if bool(st["shown"]):
		return
	if r < pr * 1.25:
		st["entered"] = true
	elif bool(st["entered"]) and r > pr * 2.0 and spd > 0.8:
		st["shown"] = true
		if juice and camera:
			var sp := camera.unproject_position(Vector3(arena.pit_center.x, 1.0, arena.pit_center.y))
			juice.spawn_onomatopoeia(sp, "¡CASI!", Color(1.0, 0.86, 0.36))
	_near_miss_state[id] = st


func _on_marble_landed(_marble: Marble, land_pos: Vector3, impact_vy: float) -> void:
	var intensity := clampf(impact_vy / 14.0, 0.18, 0.90)
	if juice:
		juice.spawn_impact_vfx(land_pos, intensity * 0.6, Color(0.82, 0.68, 0.50), false)
	if camera_rig:
		camera_rig.add_trauma(0.16 * intensity, 0.3)


func _on_hole_marble_captured(captured: Marble) -> void:
	if state != GameState.MOVING and state != GameState.AIMING:
		return
	for m in marbles:
		if is_instance_valid(m) and m != captured:
			m.is_matona = false
	captured.is_matona = true
	if state == GameState.MOVING and captured == active_marble:
		captured_hole_this_turn = true
		_award_adrenaline(captured, TazoDB.ADR_HOLE)

	if juice:
		juice.spawn_impact_vfx(hole.global_position, 0.90, Color(1.0, 0.78, 0.18), false)
		juice.trigger_hitstop(0.055)
		juice.spawn_callout(hud, camera.unproject_position(hole.global_position + Vector3(0, 1.2, 0)), "¡MATONA!", Color(1.0, 0.82, 0.22))
	if camera_rig:
		camera_rig.add_trauma(0.38, 1.1)
	_update_hud()


func _on_hole_matona_drowned(drowned: Marble) -> void:
	if drowned.is_eliminated:
		return
	drowned.is_matona = false
	if drowned not in eliminated_this_turn:
		eliminated_this_turn.append(drowned)
	drowned.eliminate(true)

	if juice:
		juice.play_marble_hit(0.95)
		juice.spawn_impact_vfx(hole.global_position, 1.0, Color(1.0, 0.28, 0.12), true)
		juice.trigger_hitstop(0.095, true)
		juice.spawn_callout(hud, camera.unproject_position(hole.global_position + Vector3(0, 1.3, 0)), "¡AHOGADA!", Color(1.0, 0.32, 0.22))
	if camera_rig:
		camera_rig.add_trauma(0.76, 1.65)
	_update_hud()


func _resolve_juicy_marble_bounce(m_a: Marble, m_b: Marble, skip_receiver: Marble = null) -> bool:
	var va := Vector3(m_a.prev_velocity.x, 0.0, m_a.prev_velocity.z)
	var vb := Vector3(m_b.prev_velocity.x, 0.0, m_b.prev_velocity.z)

	var aggressor := m_a
	var receiver := m_b
	var v1 := va
	var v2 := vb
	if vb.length_squared() > va.length_squared():
		aggressor = m_b
		receiver = m_a
		v1 = vb
		v2 = va

	var speed1 := v1.length()
	if speed1 < 1.2:
		return false

	var delta_p := Vector3(
		receiver.global_position.x - aggressor.global_position.x,
		0.0,
		receiver.global_position.z - aggressor.global_position.z
	)
	if delta_p.length_squared() < 0.0001:
		return false

	var n := delta_p.normalized()
	var v_rel := v1 - v2
	var approach := v_rel.dot(n)
	if approach <= 0.15:
		return false

	var m1 := aggressor.mass
	var m2 := receiver.mass
	var align := clampf(v1.normalized().dot(n), 0.0, 1.0)
	var v1_n_mag := v1.dot(n)
	var v1_t := v1 - n * v1_n_mag

	var is_precision_smash := (align >= 0.92 and speed1 >= 6.5)
	var new_v1 := Vector3.ZERO
	var new_v2 := Vector3.ZERO
	var hop2 := 0.0

	if is_precision_smash:
		var smash_transfer := approach * (2.0 * m1 / (m1 + m2)) * 1.25
		new_v2 = v2 + n * smash_transfer
		hop2 = clampf(speed1 * 0.11, 1.2, 2.6)
		if m1 < m2 * 0.9:
			new_v1 = v1_t * 0.55 - n * (approach * 0.34)
		else:
			new_v1 = v1_t * 0.55 + n * (speed1 * 0.08)
	elif align >= 0.36:
		var transfer := approach * (2.0 * m1 / (m1 + m2)) * 1.06
		new_v2 = v2 + n * transfer
		var rebound_n := ((m1 - 0.86 * m2) / (m1 + m2)) * v1_n_mag
		new_v1 = v1_t * 1.08 + n * rebound_n
	else:
		var nudge := approach * (1.85 * m1 / (m1 + m2))
		new_v2 = v2 + n * nudge
		new_v1 = (v1_t * 1.12 - n * (speed1 * 0.16)).limit_length(speed1 * 1.05)

	_pending_bounces.append({
		"m1": aggressor,
		"v1": new_v1,
		"m2": null if receiver == skip_receiver else receiver,
		"v2": new_v2,
		"hop2": hop2,
	})
	return is_precision_smash


func _handle_obstacle_impact(marble: Marble, obs: Node3D, contact_pos: Vector3, impact_speed: float) -> void:
	var key := "%d_%d" % [marble.get_instance_id(), obs.get_instance_id()]
	if _handled_obs_impacts.has(key):
		return
	_handled_obs_impacts[key] = true

	var obs_type := String(obs.get_meta("obstacle_type", "rock"))
	var screen_pt := camera.unproject_position(contact_pos + Vector3(0, 1.0, 0))

	if obs_type == "bumper":
		# Corcholata Pinball Bumper: amplifies bounce speed & pops visual!
		var diff := Vector3(marble.global_position.x - obs.global_position.x, 0.0, marble.global_position.z - obs.global_position.z)
		var out_n := diff.normalized() if diff.length_squared() > 0.0001 else Vector3.BACK
		var in_v := Vector3(marble.prev_velocity.x, 0.0, marble.prev_velocity.z)
		var refl := in_v.bounce(out_n)
		if refl.dot(out_n) < 0.2:
			refl = out_n
		var boosted_speed := clampf(maxf(in_v.length() * 1.38, 14.0), 14.0, 31.0)
		var bounce_vel := refl.normalized() * boosted_speed
		_pending_obstacle_impulses.append({"m": marble, "vel": bounce_vel, "hop": 1.15})

		var vis := obs.get_node_or_null("BumperVisual") as Node3D
		if vis:
			if vis.has_meta("active_tween"):
				var prev_tw = vis.get_meta("active_tween")
				if prev_tw is Tween and (prev_tw as Tween).is_valid():
					(prev_tw as Tween).kill()
			var tw := vis.create_tween()
			vis.set_meta("active_tween", tw)
			vis.scale = Vector3(1.32, 0.78, 1.32)
			tw.tween_property(vis, "scale", Vector3.ONE, 0.20).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

		_award_adrenaline(marble, TazoDB.ADR_CORCHOLATA)
		if juice:
			juice.play_bumper_sfx(0.95)
			juice.spawn_impact_vfx(contact_pos, 0.88, Color(1.0, 0.78, 0.18), false)
			juice.trigger_hitstop(0.036)
			juice.haptic(20)
			juice.spawn_onomatopoeia(screen_pt + Vector2(0, 22), "¡CLINK!", Color(1.0, 0.92, 0.40))
			if boosted_speed >= 16.0:
				juice.spawn_callout(hud, screen_pt, "¡CORCHOLATA!", Color(1.0, 0.84, 0.24))
		marble.play_elastic_squash(1.0)
		marble.boost_trail(0.5)
		if camera_rig:
			camera_rig.shake_tier(CameraRig.ShakeTier.SMALL, out_n)

	elif obs_type == "brake":
		# Heavy Sandbag / Brake Block: kills 68% of incoming speed!
		var cur_v := Vector3(marble.prev_velocity.x, 0.0, marble.prev_velocity.z)
		var diff_b := Vector3(marble.global_position.x - obs.global_position.x, 0.0, marble.global_position.z - obs.global_position.z)
		var out_b := diff_b.normalized() if diff_b.length_squared() > 0.0001 else Vector3.BACK
		var damped_vel := out_b * clampf(cur_v.length() * 0.28, 0.8, 5.5)
		_pending_obstacle_impulses.append({"m": marble, "vel": damped_vel, "hop": 0.0})

		if juice:
			juice.play_bounce_sfx(clampf(impact_speed / 20.0, 0.2, 0.85), 0.62, -3.5)
			juice.spawn_impact_vfx(contact_pos, 0.55, Color(0.68, 0.58, 0.42), false)
			if impact_speed >= 6.0:
				juice.spawn_dust_puff(contact_pos, out_b, clampf(impact_speed / 16.0, 0.4, 1.0))
			if impact_speed >= 8.0:
				juice.spawn_callout(hud, screen_pt, "¡FRENO!", Color(0.85, 0.76, 0.58))
		if camera_rig and impact_speed >= 8.0:
			camera_rig.shake_tier(CameraRig.ShakeTier.SMALL)

	else:
		# Solid Rock deflection
		var r_int := clampf(impact_speed / 22.0, 0.0, 1.0)
		if juice:
			juice.play_rock_sfx(maxf(r_int, 0.25))
			if impact_speed >= 4.5:
				juice.spawn_impact_vfx(contact_pos, r_int * 0.75, Color(0.82, 0.80, 0.78), false)
			if impact_speed >= 11.0:
				juice.trigger_hitstop(0.028)
				juice.spawn_onomatopoeia(screen_pt + Vector2(0, 22), "¡TOC!", Color(0.90, 0.88, 0.84))
		if camera_rig and impact_speed >= 9.0:
			camera_rig.shake_tier(CameraRig.ShakeTier.SMALL)


func _on_marble_impact(marble: Marble, other: Node, contact_pos: Vector3, impact_speed: float) -> void:
	if other is Marble:
		var other_m := other as Marble
		var id_a := marble.get_instance_id()
		var id_b := other_m.get_instance_id()
		var pair_key := "%d_%d" % [mini(id_a, id_b), maxi(id_a, id_b)]
		if _handled_pair_impacts.has(pair_key):
			return
		_handled_pair_impacts[pair_key] = true

		var screen_pt := camera.unproject_position(contact_pos + Vector3(0, 1.1, 0))
		var hit_dir := (other_m.global_position - marble.global_position).normalized()

		# Track distinct rivals hit by active_marble in regular play for Carambola (+1 extra shot!)
		# RULE: each rival can only be "hit" ONCE per shot. Re-contacts after a rebound don't count.
		var just_triggered_carambola := false
		var is_first_contact_with_rival := false
		if not is_opening_phase and state == GameState.MOVING and is_instance_valid(active_marble):
			if marble == active_marble or other_m == active_marble:
				var rival := other_m if marble == active_marble else marble
				if not rival.is_eliminated and rival not in _rivals_hit_this_shot:
					is_first_contact_with_rival = true
					_rivals_hit_this_shot.append(rival)
					_award_adrenaline(active_marble, TazoDB.ADR_RIVAL_HIT)
					if _rivals_hit_this_shot.size() == 2 and not _used_carambola_bonus:
						just_triggered_carambola = true
						_award_adrenaline(active_marble, TazoDB.ADR_CARAMBOLA)

		# Check 2-Life Matona Attack (1st hit breaks Shield, 2nd hit = KO!) – only on FIRST contact this shot
		var matona_attack := (
			is_first_contact_with_rival
			and active_marble.is_matona
		)

		var did_shield_break := false
		var did_lethal_ko := false
		var did_lightning_stun := false
		var ko_victim: Marble = null
		var blast_dir := hit_dir

		if matona_attack:
			var victim := other_m if marble == active_marble else marble
			if victim.can_take_matona_hit():
				victim.hit_flash_white(0.06)
				if victim.has_shield:
					victim.break_shield()
					did_shield_break = true
					_award_adrenaline(active_marble, TazoDB.ADR_SHIELD_BREAK)
				else:
					did_lethal_ko = true
					ko_victim = victim
					_award_adrenaline(active_marble, TazoDB.ADR_KO)
					if victim not in eliminated_this_turn:
						eliminated_this_turn.append(victim)
					blast_dir = (victim.global_position - active_marble.global_position)
					blast_dir.y = 0.0
					if blast_dir.length_squared() < 0.001:
						blast_dir = Vector3(0.3, 0.0, -1.0)
					_trigger_smash_ko_sequence(victim, blast_dir, contact_pos, screen_pt, just_triggered_carambola)

		if is_first_contact_with_rival and is_instance_valid(active_marble) and active_marble.has_lightning:
			var stun_victim := other_m if marble == active_marble else marble
			if is_instance_valid(stun_victim) and not stun_victim.is_eliminated and stun_victim != ko_victim:
				active_marble.has_lightning = false
				active_marble.lightning_turns_left = 0
				active_marble._update_visual_state(false)
				stun_victim.apply_stun(1)
				did_lightning_stun = true

		# Always compute realistic deflection (even on KO, active_marble ricochets so Carambolas feel real!)
		var precision_smash := _resolve_juicy_marble_bounce(marble, other_m, ko_victim)
		var intensity := clampf(impact_speed / 21.0, 0.0, 1.0)
		if precision_smash or did_shield_break or did_lethal_ko or did_lightning_stun:
			intensity = maxf(intensity, 0.94)

		if did_lightning_stun and not did_lethal_ko and juice:
			juice.spawn_impact_vfx(contact_pos, 0.85, Color(1.0, 0.92, 0.14), false)
			juice.spawn_onomatopoeia(screen_pt + Vector2(0, -24), "¡ATURDIDO!", Color(1.0, 0.94, 0.24))
			juice.haptic(25)

		if did_lethal_ko:
			pass # Smash KO sequence handles freeze, killscreen, sky launch, zoom, explosion & bag reward!
		elif did_shield_break:
			var sh_txt := "¡CARAMBOLA!" if just_triggered_carambola else "¡ESCUDO ROTO!"
			if juice:
				juice.play_marble_hit(1.0)
				juice.spawn_impact_vfx(contact_pos, 1.0, Color(0.28, 0.92, 1.0), true)
				juice.trigger_hitstop(0.06, true)
				juice.haptic(60)
				juice.spawn_onomatopoeia(screen_pt + Vector2(0, 26), "¡CRACK!", Color(0.62, 0.98, 1.0))
				juice.spawn_callout(hud, screen_pt, sh_txt, Color(0.38, 0.95, 1.0))
			if camera_rig:
				camera_rig.shake_tier(CameraRig.ShakeTier.MEDIUM, hit_dir)
		elif just_triggered_carambola:
			if juice:
				juice.play_marble_hit(1.0)
				juice.spawn_impact_vfx(contact_pos, 0.95, Color(0.45, 1.0, 0.55), true)
				juice.trigger_hitstop(0.082, true)
				juice.spawn_callout(hud, screen_pt, "¡CARAMBOLA! +1", Color(0.48, 1.0, 0.58))
			if camera_rig:
				camera_rig.add_trauma(0.68, 1.5, hit_dir)
		elif precision_smash:
			if juice:
				juice.play_marble_hit(1.0)
				juice.spawn_impact_vfx(contact_pos, 1.0, Color(1.0, 0.92, 0.38), true)
				juice.trigger_hitstop(0.088, true)
				juice.spawn_callout(hud, screen_pt, "¡PLENO!", Color(1.0, 0.95, 0.42))
			if camera_rig:
				camera_rig.add_trauma(0.72, 1.65, hit_dir)
		else:
			if juice:
				juice.play_marble_hit(intensity)
				juice.spawn_impact_vfx(contact_pos, intensity, Color(1.0, 0.94, 0.76), false)
				if impact_speed >= 4.0:
					juice.trigger_hitstop(lerpf(0.038, 0.078, intensity))
			if camera_rig:
				camera_rig.add_trauma(lerpf(0.22, 0.62, intensity), lerpf(0.30, 1.30, intensity), hit_dir)

	elif other is Node3D and other.has_meta("obstacle_type"):
		_handle_obstacle_impact(marble, other as Node3D, contact_pos, impact_speed)

	else:
		var wall_int := clampf(impact_speed / 24.0, 0.0, 1.0)
		var bounce_dir := marble.linear_velocity.normalized()
		if juice:
			juice.play_bounce_sfx(wall_int, 0.78, -1.8)
			if impact_speed >= 5.0:
				juice.spawn_impact_vfx(contact_pos, wall_int * 0.75, Color(0.88, 0.78, 0.62), false)
			if impact_speed >= 14.0:
				juice.trigger_hitstop(lerpf(0.024, 0.045, wall_int))
		# Soft wall hits = NO shake; only really hard slams get a small one
		if camera_rig and impact_speed >= 14.0:
			camera_rig.shake_tier(CameraRig.ShakeTier.SMALL, bounce_dir)


func _trigger_smash_ko_sequence(victim: Marble, blast_dir: Vector3, contact_pos: Vector3, screen_pt: Vector2, is_carambola: bool) -> void:
	var label_txt := "¡CARAMBOLA KO!" if is_carambola else "¡KO!"
	var vp_size := get_viewport().get_visible_rect().size if get_viewport() else Vector2(720.0, 1280.0)
	# Solo las canicas que gana J1 (dueño del teléfono) van al banco, igual que la recompensa de victoria
	var attacker_is_human := is_instance_valid(active_marble) and active_marble.player_id == 0

	if juice:
		juice.play_marble_hit(1.0)
		juice.spawn_impact_vfx(contact_pos, 1.0, Color(1.0, 0.32, 0.14), true)
		juice.trigger_smash_ko(screen_pt, vp_size, 0.48)
		juice.haptic(60)
		juice.spawn_onomatopoeia(screen_pt + Vector2(0, 26), "¡CRACK!", Color(1.0, 1.0, 1.0))
		juice.spawn_callout(hud, screen_pt, label_txt, Color(1.0, 0.36, 0.18))

	if camera_rig:
		camera_rig.trigger_ko_zoom(contact_pos, 0.48)
		camera_rig.shake_tier(CameraRig.ShakeTier.STRONG, blast_dir)

	_active_ko_flights += 1
	victim.launch_smash_ko(blast_dir, func(explode_pos: Vector3, v_color: Color) -> void:
		if not is_inside_tree():
			return
		_active_ko_flights = maxi(0, _active_ko_flights - 1)
		if juice:
			juice.spawn_ko_sky_explosion(explode_pos, v_color)
			var raw_scr := camera.unproject_position(explode_pos) if camera else (vp_size * 0.5)
			var from_scr := Vector2(clampf(raw_scr.x, 32.0, vp_size.x - 32.0), clampf(raw_scr.y, 32.0, vp_size.y - 32.0))
			var bag_scr := floating_hud.get_bag_screen_center() if floating_hud else Vector2(46.0, 84.0)
			if camera:
				juice.spawn_onomatopoeia(from_scr, "¡PUM!", Color(1.0, 0.90, 0.32))
			juice.spawn_marble_to_bag_anim(from_scr, bag_scr, v_color, func() -> void:
				if not is_inside_tree():
					return
				if attacker_is_human:
					_round_won_marbles += 1
					GameConfig.add_won_marbles(1)
				if floating_hud:
					floating_hud.pulse_bag()
			)
	)
	_update_hud()


func _on_marble_collided(_marble: Marble, _other: Node) -> void:
	# Shield-break & KO are handled cleanly with bounce physics inside _on_marble_impact
	pass


func _resolve_turn() -> void:
	# Contra la IA: si tu canica ya cayó, la partida termina (no tienes que ver a los bots jugar solos)
	if _is_human_out_vs_ai():
		_finish_round(_get_alive_marbles(), true)
		return

	if is_opening_phase:
		var next_unthrown := -1
		for i in range(marbles.size()):
			if not _has_thrown_in[i] and is_instance_valid(marbles[i]) and not marbles[i].is_eliminated:
				next_unthrown = i
				break

		if next_unthrown != -1:
			current_player_index = next_unthrown
			active_marble = marbles[current_player_index]
			_begin_aiming_for_current_player()
			return
		else:
			is_opening_phase = false
			var post_open_alive := _get_alive_marbles()
			if post_open_alive.size() <= 1:
				_finish_round(post_open_alive)
				return
			current_player_index = -1
			_advance_to_next_alive_player()
			_used_carambola_bonus = false
			_tick_and_spawn_powerups()
			_begin_aiming_for_current_player()
			return

	var alive := _get_alive_marbles()
	if alive.size() <= 1:
		_finish_round(alive)
		return

	if is_instance_valid(active_marble):
		if active_marble.ghost_active:
			_end_ghost(active_marble)
		active_marble.on_owner_turn_finished()

	# Always 1 shot per turn; ONLY grant +1 extra shot if landing a CARAMBOLA (2+ distinct rivals hit)
	var keep_turn := false
	if is_instance_valid(active_marble) and not active_marble.is_eliminated:
		if _rivals_hit_this_shot.size() >= 2 and not _used_carambola_bonus:
			keep_turn = true
			_used_carambola_bonus = true

	if not keep_turn:
		_used_carambola_bonus = false
		_tazo_used_this_turn = false
		_used_tazo_id = ""
		_advance_to_next_alive_player()

	_tick_and_spawn_powerups()
	_begin_aiming_for_current_player()


func _is_human_out_vs_ai() -> bool:
	if not ai_enabled or GameConfig.game_mode != GameConfig.GameMode.VS_AI:
		return false
	if marbles.is_empty():
		return false
	var human := marbles[0]
	return not is_instance_valid(human) or human.is_eliminated


func _finish_round(alive: Array[Marble], human_eliminated: bool = false) -> void:
	state = GameState.GAME_OVER
	hole.capture_enabled = false
	var winner_text := "¡EMPATE!"
	if human_eliminated:
		winner_text = "¡TE ELIMINARON!"
	elif alive.size() == 1:
		var win_m := alive[0]
		winner_text = "¡GANA %s!" % win_m.player_name
		# El banco de canicas pertenece al dueño del teléfono (J1), también en modo local
		if win_m.player_id == 0:
			_round_won_marbles += 3
			GameConfig.add_won_marbles(3)
	winner_label.text = winner_text
	if economy_label:
		economy_label.text = "+%d CANICAS (TOTAL: %d)" % [_round_won_marbles, GameConfig.marbles_bank]
	game_over_modal.visible = true
	_update_hud()


func _advance_to_next_alive_player() -> void:
	var total := marbles.size()
	var fallback: Marble = null
	var fallback_idx := -1
	for offset in range(1, total + 1):
		var idx := posmod(current_player_index + offset, total)
		var candidate := marbles[idx]
		if not is_instance_valid(candidate) or candidate.is_eliminated:
			continue
		if fallback == null:
			fallback = candidate
			fallback_idx = idx
		if candidate.stun_turns > 0:
			candidate.consume_stun_turn()
			if juice and camera:
				var sp := camera.unproject_position(candidate.global_position + Vector3(0.0, 1.2, 0.0))
				juice.spawn_callout(hud, sp, "¡PIERDE TURNO!", Color(1.0, 0.92, 0.22))
			continue
		current_player_index = idx
		active_marble = candidate
		return
	if fallback != null:
		current_player_index = fallback_idx
		active_marble = fallback


func _tick_and_spawn_powerups() -> void:
	if not arena:
		return
	for i in range(arena.active_powerups.size() - 1, -1, -1):
		var pu_obj = arena.active_powerups[i]
		if not is_instance_valid(pu_obj):
			arena.active_powerups.remove_at(i)
			continue
		var pu := pu_obj as PowerUp
		if pu.is_consumed():
			arena.active_powerups.remove_at(i)
			continue
		if pu.advance_turn():
			arena.active_powerups.remove_at(i)
			pu.set_deferred("monitoring", false)
			pu.queue_free()

	_turns_until_powerup -= 1
	if _turns_until_powerup <= 0:
		_turns_until_powerup = randi_range(2, 3)
		if arena.active_powerups.size() < 2:
			_spawn_random_powerup()


func _spawn_random_powerup(forced_type: int = -1, forced_spot: Vector2 = Vector2(999.0, 999.0)) -> PowerUp:
	if not arena or not arena.powerups_container:
		return null
	var spot := forced_spot
	if spot.x >= 900.0:
		var existing: Array[Vector2] = []
		for m in marbles:
			if is_instance_valid(m) and not m.is_eliminated and m.visible:
				existing.append(Vector2(m.global_position.x, m.global_position.z))
		for pu_obj in arena.active_powerups:
			if is_instance_valid(pu_obj):
				var p3 := (pu_obj as Node3D).position
				existing.append(Vector2(p3.x, p3.z))
		spot = arena.pick_powerup_spot(existing)
	if spot.x >= 900.0:
		return null

	# Diseño: en la arena solo aparecen Flama y Escudo. Rayo y Bombocha serán habilidades de Tazo.
	var types := [PowerUp.Type.FLAMA, PowerUp.Type.ESCUDO]
	var chosen: int = forced_type if forced_type >= 0 else int(types.pick_random())
	var pu := PowerUp.new()
	pu.setup(chosen as PowerUp.Type, spot, randi_range(4, 5))
	pu.picked_up.connect(_on_powerup_picked_up)
	arena.powerups_container.add_child(pu)
	arena.active_powerups.append(pu)
	return pu


func _on_powerup_picked_up(pu: PowerUp, picker: Marble) -> void:
	if arena:
		arena.active_powerups.erase(pu)
	if not is_instance_valid(picker) or picker.is_eliminated:
		return

	var pos := pu.global_position
	var screen_pt := camera.unproject_position(pos + Vector3(0.0, 1.1, 0.0)) if camera else Vector2(360.0, 500.0)
	var accent := pu.get_accent_color()

	match pu.powerup_type:
		PowerUp.Type.FLAMA:
			for m in marbles:
				if is_instance_valid(m) and m != picker:
					m.is_matona = false
			picker.is_matona = true
			picker.has_left_pit_since_matona = true
			if juice:
				juice.play_bounce_sfx(0.95, 1.15, 0.0)
				juice.spawn_impact_vfx(pos, 0.92, accent, false)
				juice.spawn_callout(hud, screen_pt, "¡MATONA EXPRESS!", accent)
				juice.haptic(20)
		PowerUp.Type.ESCUDO:
			if not picker.has_shield:
				picker.has_shield = true
				if juice:
					juice.play_bounce_sfx(0.85, 1.25, -0.5)
					juice.spawn_impact_vfx(pos, 0.85, accent, false)
					juice.spawn_callout(hud, screen_pt, "¡ESCUDO!", accent)
					juice.haptic(20)
			else:
				var cur_v := Vector3(picker.linear_velocity.x, 0.0, picker.linear_velocity.z)
				var boost_dir := cur_v.normalized() if cur_v.length_squared() > 0.2 else Vector3(0.0, 0.0, -1.0)
				var boost_spd := clampf(maxf(cur_v.length() * 1.32, 14.0), 14.0, 29.0)
				# Se aplica en el siguiente _physics_process, fuera del callback de colisión (igual que los obstáculos)
				_pending_obstacle_impulses.append({"m": picker, "vel": boost_dir * boost_spd, "hop": 0.0})
				picker.boost_trail(0.45)
				picker.play_elastic_squash(0.8)
				if juice:
					juice.play_bounce_sfx(0.9, 1.38, -0.5)
					juice.spawn_impact_vfx(pos, 0.85, accent, false)
					juice.spawn_callout(hud, screen_pt, "¡TURBO ESCUDO!", accent)
					juice.haptic(20)
		PowerUp.Type.RAYO:
			picker.grant_lightning()
			if juice:
				juice.play_bumper_sfx(0.85)
				juice.spawn_impact_vfx(pos, 0.85, accent, false)
				juice.spawn_callout(hud, screen_pt, "¡RAYO!", accent)
				juice.haptic(20)
		PowerUp.Type.BOMBOCHA:
			picker.grant_bombocha()
			if juice:
				juice.play_rock_sfx(0.9)
				juice.spawn_impact_vfx(pos, 0.95, accent, false)
				juice.spawn_callout(hud, screen_pt, "¡BOMBOCHA!", accent)
				juice.haptic(20)
			if camera_rig:
				camera_rig.shake_tier(CameraRig.ShakeTier.SMALL)

	_update_hud()


func _get_alive_marbles() -> Array[Marble]:
	var alive: Array[Marble] = []
	for m in marbles:
		if is_instance_valid(m) and not m.is_eliminated:
			alive.append(m)
	return alive


func _get_current_matona() -> Marble:
	for m in marbles:
		if is_instance_valid(m) and not m.is_eliminated and m.is_matona:
			return m
	return null


func _update_hud() -> void:
	if floating_hud:
		floating_hud.update_hud_state(active_marble, marbles)
		floating_hud.update_bank_display(GameConfig.marbles_bank)
		var viewer := _get_tazo_viewer()
		floating_hud.update_tazo_bar(viewer, _can_use_tazos_now(viewer), _used_tazo_id if viewer == active_marble else "")


# ---------------------------------------------------------------- Tazos

## De quién se muestran los Tazos: contra la IA siempre J1; en local, el jugador en turno.
func _get_tazo_viewer() -> Marble:
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI or not ai_enabled:
		if not marbles.is_empty() and is_instance_valid(marbles[0]):
			return marbles[0]
		return null
	return active_marble if is_instance_valid(active_marble) else null


func _can_use_tazos_now(viewer: Marble) -> bool:
	return (
		state == GameState.AIMING
		and not is_opening_phase
		and not _tazo_used_this_turn
		and not _ai_thinking
		and _is_current_turn_human()
		and viewer != null
		and viewer == active_marble
		and not viewer.is_eliminated
	)


func _on_tazo_pressed(slot_idx: int) -> void:
	var viewer := _get_tazo_viewer()
	if not _can_use_tazos_now(viewer) or is_dragging:
		return
	if slot_idx < 0 or slot_idx >= viewer.deck.size():
		return
	_activate_tazo(viewer, String(viewer.deck[slot_idx]))


func _activate_tazo(m: Marble, tazo_id: String) -> bool:
	if not m.activate_tazo(tazo_id):
		return false
	_tazo_used_this_turn = true
	_used_tazo_id = tazo_id
	var col := TazoDB.get_color(tazo_id)
	if juice and camera:
		var sp := camera.unproject_position(m.global_position + Vector3(0.0, 1.3, 0.0))
		juice.spawn_callout(hud, sp, "¡%s!" % TazoDB.get_display_name(tazo_id), col)
		juice.spawn_impact_vfx(m.global_position, 0.8, col, false)
		juice.play_bumper_sfx(0.7)
		juice.haptic(20)
	if camera_rig and tazo_id == "bombocha":
		camera_rig.shake_tier(CameraRig.ShakeTier.SMALL)
	_update_hud()
	return true


func _award_adrenaline(m: Marble, amount: int) -> void:
	if is_opening_phase or not is_instance_valid(m) or m != active_marble or m.is_eliminated:
		return
	if m.add_adrenaline(amount) > 0:
		_update_hud()
		if floating_hud and m == _get_tazo_viewer():
			floating_hud.pulse_adrenaline()


func _trigger_hand_brake() -> void:
	if not active_marble.use_hand_brake():
		return
	if juice:
		juice.spawn_dust_puff(active_marble.global_position, Vector3.ZERO, 1.0)
		juice.play_bounce_sfx(0.8, 0.6, -2.0)
		juice.haptic(40)
		if camera:
			var sp := camera.unproject_position(active_marble.global_position + Vector3(0.0, 1.2, 0.0))
			juice.spawn_callout(hud, sp, "¡FRENO DE MANO!", TazoDB.get_color("freno"))
	if camera_rig:
		camera_rig.shake_tier(CameraRig.ShakeTier.SMALL)
	_update_hud()


## Apaga Fantasma y, si la canica quedó encima de una piedra o costal, la empuja fuera
## antes de reactivar la colisión (evita que Jolt la escupa de golpe).
func _end_ghost(m: Marble) -> void:
	var xz := Vector2(m.global_position.x, m.global_position.z)
	var eff_r := m.get_effective_radius()
	for _pass in range(3):
		for obs in arena.obstacle_descriptors:
			var t := String(obs.get("type", ""))
			if t != "rock" and t != "brake":
				continue
			var opos: Vector2 = obs["pos"]
			var min_d := float(obs["radius"]) + eff_r + 0.06
			var d := xz - opos
			if d.length() < min_d:
				var dir := d.normalized() if d.length_squared() > 0.0001 else Vector2(0.0, 1.0)
				xz = opos + dir * min_d
	xz.x = clampf(xz.x, -arena.half_width + eff_r, arena.half_width - eff_r)
	xz.y = clampf(xz.y, -arena.half_length + eff_r, arena.half_length - eff_r)
	m.global_position = Vector3(xz.x, m.global_position.y, xz.y)
	m.set_ghost(false)


## La IA gasta Adrenalina con un criterio simple (Freno no lo usa: requiere reflejos).
func _ai_maybe_use_tazo() -> void:
	if is_opening_phase or _tazo_used_this_turn or not is_instance_valid(active_marble):
		return
	var options: Array = []
	for id in active_marble.deck:
		var tid := String(id)
		if tid == "freno":
			continue
		if active_marble.can_afford_tazo(tid) and active_marble.is_tazo_usable(tid):
			options.append(tid)
	if options.is_empty() or randf() > 0.65:
		return
	var pick := String(options.pick_random())
	if active_marble.is_matona and "bombocha" in options:
		pick = "bombocha" # La Matona aprovecha el tamaño para arrasar
	_activate_tazo(active_marble, pick)
