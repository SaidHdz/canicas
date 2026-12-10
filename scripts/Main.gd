extends Node3D
class_name Main

enum GameState { AIMING, MOVING, RESOLVE_TURN, GAME_OVER }

const MARBLE_SCENE := preload("res://scenes/Marble.tscn")
const MENU_SCENE_PATH := "res://scenes/menu/Menu.tscn"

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
var _pull_history: Array = []      # [[msec, pull_vector], ...] de los últimos 250 ms
var _near_miss_state: Dictionary = {}
var _prev_speeds: Dictionary = {}
var _dust_cooldown_usec: Dictionary = {}
var _active_ko_flights: int = 0
var _round_won_marbles: int = 0
var _won_bag: String = ""
var _turns_until_powerup: int = 2
var _tazo_used_this_turn: bool = false
var _used_tazo_id: String = ""
var _clones: Array[Marble] = []          # Tiro Dividido (se borran al resolver el turno)
var _barricades: Array[Dictionary] = []  # {node, owner, turns}
var _pending_swaps: Array = []           # Trueque: [a, b] a intercambiar fuera del callback
var _shot_elapsed: float = 0.0           # Tiempo de juego del tiro actual (red de seguridad anti-bucle)
var _bumper_boosts: Dictionary = {}      # instance_id -> corcholatazos con impulso en este tiro
const MAX_BUMPER_BOOSTS_PER_SHOT := 3
const SHOT_SETTLE_AFTER_SEC := 6.0
# Reloj de tiro: segundos para apuntar (solo humanos). Se ve en los últimos SHOT_CLOCK_SHOW_SEC.
const MAP_POWERUPS_ENABLED := false
const SHOT_CLOCK_SEC := 8.0
const SHOT_CLOCK_SHOW_SEC := 5.0
# Cámara rápida: si todo lo que rueda va lento, el tiempo corre más rápido
const FAST_FORWARD_SCALE := 2.0
const FAST_FORWARD_MAX_SPEED := 5.0
const FAST_FORWARD_AFTER_SEC := 1.0
# Muerte súbita: tras N rondas el pozo crece cada turno
const SUDDEN_DEATH_ROUNDS := 4
const SUDDEN_DEATH_GROWTH := 0.10   # fracción del radio base por turno
const SUDDEN_DEATH_MAX := 2.0       # tope: 2x el radio base

var _shot_clock: float = SHOT_CLOCK_SEC
var _shot_clock_label: Label = null
var _shot_clock_last_sec: int = -1
var _turns_played: int = 0
var _pit_scale: float = 1.0
var _sudden_death_announced: bool = false
var _base_arena_pit_r: float = 0.0
var _base_hole_pit_r: float = 0.0
var _base_hole_settle_r: float = 0.0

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

	_restyle_modals()

	_base_arena_pit_r = arena.pit_radius
	_base_hole_pit_r = hole.pit_radius
	_base_hole_settle_r = hole.settle_radius
	_build_shot_clock_label()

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
	_clones.clear()
	_barricades.clear()
	_pending_swaps.clear()
	_turns_played = 0
	_sudden_death_announced = false
	_set_pit_scale(1.0)
	_hide_shot_clock()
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
		marble.is_bot = GameConfig.is_slot_ai(i)
		if not marble.is_bot:
			marble.apply_deck_mods(GameConfig.get_deck_mods(marble.deck))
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

	_shot_clock = SHOT_CLOCK_SEC
	_shot_clock_last_sec = -1
	_hide_shot_clock()
	_update_hud()

	if ai_enabled and GameConfig.is_slot_ai(current_player_index):
		_start_ai_turn()
	else:
		_ai_thinking = false


func _start_ai_turn() -> void:
	_ai_maybe_use_tazo()
	_ai_thinking = true
	_ai_timer = 0.0
	# Unos piensan más que otros: tiempo de preparación variable
	_ai_windup_duration = randf_range(0.6, 1.25)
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
				_pull_history.clear()
		elif touch.index == _active_touch_index:
			_end_drag(touch.canceled)
	elif event is InputEventScreenDrag and is_dragging:
		var drag := event as InputEventScreenDrag
		if drag.index == _active_touch_index:
			drag_current = drag.position
			pull_vector = (drag_start - drag_current).limit_length(max_pull)
			shot_cancelled = pull_vector.length() < deadzone
			_record_pull()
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


## Mientras se arrastra, el soltar/mover también se escucha aquí (antes de la UI), para que
## un dedo que termina encima de un botón del HUD no deje el tiro "colgado".
func _input(event: InputEvent) -> void:
	if not is_dragging or state != GameState.AIMING:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if not t.pressed and t.index == _active_touch_index:
			get_viewport().set_input_as_handled()
			_end_drag(t.canceled)


func _end_drag(canceled: bool) -> void:
	if not is_dragging:
		return
	is_dragging = false
	_active_touch_index = -1
	aim_visual.clear_aim()
	if camera_rig:
		camera_rig.set_aim_tension(0.0)
	if canceled or shot_cancelled:
		active_marble.clear_aim_charge()
		return
	# Al levantar el dedo la yema se "rueda" unos píxeles y movía el tiro: usamos el jalón
	# de hace ~70 ms si el cambio final fue solo ese temblor.
	var stable := _stable_pull()
	if stable.length() >= deadzone:
		pull_vector = stable
	_shoot_active_marble()


func _record_pull() -> void:
	var now := Time.get_ticks_msec()
	_pull_history.append([now, pull_vector])
	while _pull_history.size() > 1 and now - int(_pull_history[0][0]) > 250:
		_pull_history.pop_front()


func _stable_pull() -> Vector2:
	var now := Time.get_ticks_msec()
	for i in range(_pull_history.size() - 1, -1, -1):
		var e: Array = _pull_history[i]
		if now - int(e[0]) >= 70:
			var old: Vector2 = e[1]
			if old.distance_to(pull_vector) <= 18.0:
				return old
			break
	return pull_vector


## Convierte el jalón en pantalla a una dirección en el suelo usando la cámara real:
## la flecha que se dibuja queda exactamente opuesta al dedo, en cualquier parte de la pantalla.
func _pull_to_world_dir(pull: Vector2) -> Vector3:
	if pull.length_squared() < 0.0001 or not camera or not is_instance_valid(active_marble):
		return camera_rig.screen_pull_to_world_dir(pull)
	var mp := active_marble.global_position
	if camera.is_position_behind(mp):
		return camera_rig.screen_pull_to_world_dir(pull)
	var m_scr := camera.unproject_position(mp)
	var t_scr := m_scr + pull.normalized() * 120.0
	var plane := Plane(Vector3.UP, mp.y)
	var hit: Variant = plane.intersects_ray(camera.project_ray_origin(t_scr), camera.project_ray_normal(t_scr))
	if hit == null:
		return camera_rig.screen_pull_to_world_dir(pull)
	var d: Vector3 = (hit as Vector3) - mp
	d.y = 0.0
	if d.length_squared() < 0.0001:
		return camera_rig.screen_pull_to_world_dir(pull)
	return d.normalized()


func _process(delta: float) -> void:
	if camera_rig:
		if (state == GameState.AIMING or state == GameState.MOVING) and is_instance_valid(active_marble) and not active_marble.is_eliminated:
			camera_rig.set_follow_target(active_marble.global_position)
		else:
			camera_rig.set_follow_target(Vector3.ZERO)

	if state == GameState.AIMING and is_instance_valid(active_marble) and not active_marble.is_eliminated:
		if _ai_thinking:
			_process_ai_windup(delta)
		else:
			if is_dragging:
				_refresh_aim_visual()
			_tick_shot_clock(delta)
	elif _shot_clock_label and _shot_clock_label.visible:
		_hide_shot_clock()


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

	var world_dir := _constrain_opening_world_dir(_pull_to_world_dir(pull_vector))
	var strength := clampf(pull_vector.length() / max_pull, 0.0, 1.0)
	active_marble.set_aim_charge(world_dir, strength)
	if camera_rig:
		camera_rig.set_aim_pull(strength, world_dir, active_marble.global_position)

	var stub_dist := lerpf(2.0, 5.2, strength)
	var start_3d := active_marble.global_position + world_dir * (Marble.MARBLE_RADIUS * 0.85)
	var end_3d := start_3d + world_dir * stub_dist

	var pts := PackedVector2Array()
	var steps := 7
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var p3 := start_3d.lerp(end_3d, t)
		if not camera.is_position_behind(p3):
			pts.append(camera.unproject_position(p3))

	aim_visual.update_aim_short(pts, pull_vector, max_pull, deadzone, drag_start, drag_current)


func _shoot_active_marble() -> void:
	var world_dir := _constrain_opening_world_dir(_pull_to_world_dir(pull_vector))
	var launch_speed := pull_vector.length() * force_multiplier * active_marble.shot_power_mult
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
		if active_marble.split_armed:
			_spawn_split_clone(world_dir, speed)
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
	_shot_elapsed = 0.0
	_hide_shot_clock()
	_bumper_boosts.clear()
	state = GameState.MOVING
	_update_hud()


func _physics_process(delta: float) -> void:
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

	if not _pending_swaps.is_empty():
		for pair in _pending_swaps:
			_apply_trueque_swap(pair[0], pair[1])
		_pending_swaps.clear()

	_handled_pair_impacts.clear()
	_handled_obs_impacts.clear()

	if state != GameState.MOVING:
		return

	if _shot_grace_frames > 0:
		_shot_grace_frames -= 1
		return

	# Red de seguridad: si un tiro se alarga (canicas atrapadas rebotando), todo se frena suave
	_shot_elapsed += delta
	if _shot_elapsed > SHOT_SETTLE_AFTER_SEC:
		for sm in marbles + _clones:
			if is_instance_valid(sm) and not sm.is_eliminated:
				sm.linear_velocity *= 0.92
				sm.prev_velocity = sm.linear_velocity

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
	for c in _clones:
		if is_instance_valid(c) and not c.is_eliminated and (c.is_airborne() or c.linear_velocity.length() >= stop_speed_threshold):
			any_moving = true

	_update_fast_forward()

	if not any_moving:
		state = GameState.RESOLVE_TURN
		_set_fast_forward(false)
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
	# Regla: la Matona que cae al pozo no muere, solo pierde la Matona.
	drowned.is_matona = false
	drowned.has_left_pit_since_matona = false

	if juice:
		juice.play_marble_hit(0.7)
		juice.spawn_impact_vfx(hole.global_position, 0.8, Color(0.55, 0.75, 1.0), false)
		juice.trigger_hitstop(0.06)
		juice.spawn_callout(hud, camera.unproject_position(hole.global_position + Vector3(0, 1.3, 0)), "¡SIN MATONA!", Color(0.6, 0.85, 1.0))
	if camera_rig:
		camera_rig.add_trauma(0.4, 1.1)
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
		# Cada canica solo recibe impulso de corcholata unas veces por tiro; después rebota perdiendo
		# velocidad (evita bucles infinitos entre corcholata y pared)
		var boost_count: int = _bumper_boosts.get(marble.get_instance_id(), 0)
		_bumper_boosts[marble.get_instance_id()] = boost_count + 1
		var boosted_speed := clampf(maxf(in_v.length() * 1.38, 14.0), 14.0, 31.0)
		if boost_count >= MAX_BUMPER_BOOSTS_PER_SHOT:
			boosted_speed = in_v.length() * 0.8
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
		var attacker: Marble = null
		var rival: Marble = null
		if not is_opening_phase and state == GameState.MOVING and is_instance_valid(active_marble):
			var a_side := _is_shooter_side(marble)
			var b_side := _is_shooter_side(other_m)
			if a_side != b_side:
				attacker = marble if a_side else other_m
				rival = other_m if a_side else marble
			if attacker and impact_speed >= 5.0 and active_marble.blast_armed:
				_trigger_onda_expansiva(contact_pos)
			if rival != null and not rival.is_clone:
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

		var did_puas := false
		if matona_attack and rival.puas_active and rival.can_take_matona_hit():
			# Escudo de Púas: la Matona rebota fuerte y pierde la flama; tú no recibes daño
			did_puas = true
			matona_attack = false
			_trigger_puas(rival, attacker, contact_pos, screen_pt)

		if matona_attack:
			var victim := rival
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
					blast_dir = (victim.global_position - attacker.global_position)
					blast_dir.y = 0.0
					if blast_dir.length_squared() < 0.001:
						blast_dir = Vector3(0.3, 0.0, -1.0)
					_trigger_smash_ko_sequence(victim, blast_dir, contact_pos, screen_pt, just_triggered_carambola)

		if is_first_contact_with_rival and is_instance_valid(active_marble) and active_marble.has_lightning:
			var stun_victim := rival
			if is_instance_valid(stun_victim) and not stun_victim.is_eliminated and stun_victim != ko_victim:
				active_marble.has_lightning = false
				active_marble.lightning_turns_left = 0
				active_marble._update_visual_state(false)
				stun_victim.apply_stun(1)
				did_lightning_stun = true

		# Trueque: cambias de lugar con la primera canica que golpeas (no con un KO)
		if is_first_contact_with_rival and attacker == active_marble and active_marble.trueque_armed and rival != ko_victim:
			active_marble.trueque_armed = false
			active_marble._refresh_tazo_ring()
			_pending_swaps.append([active_marble, rival])

		# Always compute realistic deflection (even on KO, active_marble ricochets so Carambolas feel real!)
		var precision_smash := _resolve_juicy_marble_bounce(marble, other_m, ko_victim)
		var intensity := clampf(impact_speed / 21.0, 0.0, 1.0)
		if did_puas:
			return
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
		_maybe_onda_on_solid_hit(marble, contact_pos, impact_speed)
		_handle_obstacle_impact(marble, other as Node3D, contact_pos, impact_speed)

	else:
		_maybe_onda_on_solid_hit(marble, contact_pos, impact_speed)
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
					_round_won_marbles += GameConfig.REWARD_KO
					GameConfig.add_won_marbles(GameConfig.REWARD_KO)
				if floating_hud:
					floating_hud.pulse_bag()
			)
	)
	_update_hud()


func _on_marble_collided(_marble: Marble, _other: Node) -> void:
	# Shield-break & KO are handled cleanly with bounce physics inside _on_marble_impact
	pass


func _resolve_turn() -> void:
	_free_clones()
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
		_turns_played += 1
		_maybe_grow_pit()

	_tick_and_spawn_powerups()
	_begin_aiming_for_current_player()


func _is_human_out_vs_ai() -> bool:
	if not ai_enabled or GameConfig.game_mode != GameConfig.GameMode.VS_AI:
		return false
	if marbles.is_empty():
		return false
	var human := marbles[0]
	return not is_instance_valid(human) or human.is_eliminated


func _is_alive_id(alive: Array[Marble], pid: int) -> bool:
	for m in alive:
		if m.player_id == pid:
			return true
	return false


func _finish_round(alive: Array[Marble], human_eliminated: bool = false) -> void:
	state = GameState.GAME_OVER
	_won_bag = ""
	_set_fast_forward(false)
	_hide_shot_clock()
	hole.capture_enabled = false
	var winner_text := "¡EMPATE!"
	if human_eliminated:
		winner_text = "¡TE ELIMINARON!"
	elif alive.size() == 1:
		winner_text = tr("¡GANA %s!") % tr(alive[0].player_name)
	# Lugar del dueño del teléfono (J1): 1 si ganó; si lo eliminaron, detrás de los que siguen vivos
	var place := 2
	if alive.size() == 1 and alive[0].player_id == 0:
		place = 1
	elif human_eliminated or (alive.size() >= 1 and not _is_alive_id(alive, 0)):
		place = alive.size() + 1
	var lines: Array[String] = []
	var reward := GameConfig.match_canicas(place)
	_round_won_marbles += reward
	GameConfig.add_won_marbles(reward)
	lines.append(tr("+%d CANICAS (TOTAL: %d)") % [_round_won_marbles, GameConfig.marbles_bank])
	# Puntos de arena: solo contra la IA
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
		var dp := GameConfig.apply_match_points(place)
		lines.append(tr("%+d PUNTOS · %s (%d)") % [dp, tr(GameConfig.get_arena_name()), GameConfig.arena_points])
	if place == 1:
		_won_bag = GameConfig.grant_win_bag()
		if _won_bag != "":
			lines.append("+1 %s" % tr(String(GameConfig.BAG_KINDS[_won_bag]["name"])))
		elif GameConfig.bags.size() >= GameConfig.MAX_BAGS:
			lines.append(tr("RANURAS DE BOLSA LLENAS"))
	winner_label.text = winner_text
	if economy_label:
		economy_label.text = "\n".join(lines)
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
		_on_turn_started(candidate)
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

	# Diseño: ya no hay power-ups en el mapa; todas las habilidades son Tazos.
	if not MAP_POWERUPS_ENABLED:
		return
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
		floating_hud.update_hud_state(active_marble if is_instance_valid(active_marble) else null, marbles)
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
	if tazo_id in TazoDB.BILLIARD_ONLY:
		if floating_hud and m == _get_tazo_viewer():
			floating_hud._on_tazo_denied(-1, "SOLO EN BILLAR")
		return false
	var barricade_spot := Vector2(999.0, 999.0)
	if tazo_id == "barricada":
		barricade_spot = _find_barricade_spot(m)
		if barricade_spot.x >= 900.0:
			if floating_hud and m == _get_tazo_viewer():
				floating_hud._on_tazo_denied(-1, "NO HAY ESPACIO")
			return false
	if not m.activate_tazo(tazo_id):
		return false
	match tazo_id:
		"barricada":
			var node := arena.spawn_barricade(barricade_spot)
			_barricades.append({"node": node, "owner": m, "turns": 2})
		"terremoto":
			_trigger_terremoto(m)
	_tazo_used_this_turn = true
	_used_tazo_id = tazo_id
	# El Tazo 3D brinca sobre la canica y se mete en ella
	var t3d := Tazo3D.new()
	t3d.setup(tazo_id)
	add_child(t3d)
	t3d.global_position = m.global_position + Vector3(0.0, 1.4, 0.0)
	t3d.play_activation(m, 1.35)
	var col := TazoDB.get_color(tazo_id)
	if juice and camera:
		var sp := camera.unproject_position(m.global_position + Vector3(0.0, 1.3, 0.0))
		juice.spawn_callout(hud, sp, tr("¡%s!") % tr(TazoDB.get_display_name(tazo_id)), col)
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
		if tid == "freno" or tid in TazoDB.BILLIARD_ONLY:
			continue
		var matona := _get_current_matona()
		var threatened := matona != null and matona != active_marble
		if (tid == "puas" or tid == "barricada") and not threatened:
			continue # Defensivos solo tienen sentido si hay una Matona rival
		if active_marble.can_afford_tazo(tid) and active_marble.is_tazo_usable(tid):
			options.append(tid)
	if options.is_empty() or randf() > 0.65:
		return
	var pick := String(options.pick_random())
	if active_marble.is_matona and "bombocha" in options:
		pick = "bombocha" # La Matona aprovecha el tamaño para arrasar
	_activate_tazo(active_marble, pick)


# ---------------------------------------------------------------- Tazos fase 2

func _is_shooter_side(m: Marble) -> bool:
	if not is_instance_valid(active_marble) or not is_instance_valid(m):
		return false
	return m == active_marble or (m.is_clone and m.clone_owner == active_marble)


## Se llama cuando a un jugador le toca turno nuevo (no en tiro extra por Carambola).
func _on_turn_started(m: Marble) -> void:
	# Escudo de Púas dura hasta tu siguiente turno
	if m.puas_active:
		m.puas_active = false
		m._refresh_tazo_ring()
	# Las Barricadas duran 2 turnos de su dueño
	for i in range(_barricades.size() - 1, -1, -1):
		var b: Dictionary = _barricades[i]
		if b["owner"] == m:
			b["turns"] = int(b["turns"]) - 1
			if int(b["turns"]) <= 0:
				arena.remove_obstacle(b["node"])
				_barricades.remove_at(i)


# --- Onda Expansiva
func _maybe_onda_on_solid_hit(marble: Marble, contact_pos: Vector3, impact_speed: float) -> void:
	if state == GameState.MOVING and impact_speed >= 5.0 and _is_shooter_side(marble) and active_marble.blast_armed:
		_trigger_onda_expansiva(contact_pos)


func _trigger_onda_expansiva(center: Vector3) -> void:
	active_marble.blast_armed = false
	active_marble._refresh_tazo_ring()
	const RADIUS := 5.0
	var c2 := Vector2(center.x, center.z)
	for m in marbles:
		if not is_instance_valid(m) or m.is_eliminated or _is_shooter_side(m):
			continue
		var p2 := Vector2(m.global_position.x, m.global_position.z)
		var d := p2.distance_to(c2)
		if d > RADIUS:
			continue
		var dir := (p2 - c2).normalized() if d > 0.05 else Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
		var push := lerpf(17.0, 6.0, d / RADIUS)
		var v := Vector3(m.prev_velocity.x, 0.0, m.prev_velocity.z) + Vector3(dir.x, 0.0, dir.y) * push
		_pending_obstacle_impulses.append({"m": m, "vel": v, "hop": 1.6})
	var col := TazoDB.get_color("onda")
	if juice:
		juice.spawn_impact_vfx(center, 1.0, col, true)
		juice.trigger_hitstop(0.07, true)
		juice.haptic(60)
		juice.play_marble_hit(1.0)
		if camera:
			var sp := camera.unproject_position(center + Vector3(0.0, 1.0, 0.0))
			juice.spawn_onomatopoeia(sp + Vector2(0, 24), "¡BUUM!", col)
			juice.spawn_callout(hud, sp, "¡ONDA EXPANSIVA!", col)
	if camera_rig:
		camera_rig.shake_tier(CameraRig.ShakeTier.MEDIUM)


# --- Terremoto
func _trigger_terremoto(caster: Marble) -> void:
	for m in marbles:
		if not is_instance_valid(m) or m.is_eliminated or m == caster:
			continue
		var ang := randf_range(0.0, TAU)
		var spd := randf_range(7.0, 12.0)
		_pending_obstacle_impulses.append({"m": m, "vel": Vector3(cos(ang), 0.0, sin(ang)) * spd, "hop": 1.4})
		if juice:
			juice.spawn_dust_puff(m.global_position, Vector3.ZERO, 0.9)
	if juice:
		juice.haptic(80)
		juice.play_rock_sfx(1.0)
	if camera_rig:
		camera_rig.shake_tier(CameraRig.ShakeTier.STRONG)


# --- Barricada
func _find_barricade_spot(m: Marble) -> Vector2:
	var me := Vector2(m.global_position.x, m.global_position.z)
	var threat := _get_current_matona()
	if threat == m:
		threat = null
	if threat == null:
		var best_d := INF
		for o in marbles:
			if is_instance_valid(o) and not o.is_eliminated and o != m:
				var d := me.distance_to(Vector2(o.global_position.x, o.global_position.z))
				if d < best_d:
					best_d = d
					threat = o
	var dir := Vector2(0.0, -1.0)
	if threat:
		var t2 := Vector2(threat.global_position.x, threat.global_position.z)
		if t2.distance_to(me) > 0.01:
			dir = (t2 - me).normalized()
	var positions: Array[Vector2] = []
	for o in marbles:
		if is_instance_valid(o) and not o.is_eliminated:
			positions.append(Vector2(o.global_position.x, o.global_position.z))
	var dist := Marble.MARBLE_RADIUS + Arena.BARRICADE_RADIUS + 0.45
	for off in [0.0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4]:
		var cand := me + dir.rotated(off) * dist
		if arena.is_spot_free_for_obstacle(cand, Arena.BARRICADE_RADIUS, positions):
			return cand
	return Vector2(999.0, 999.0)


# --- Escudo de Púas
func _trigger_puas(defender: Marble, attacker: Marble, contact_pos: Vector3, screen_pt: Vector2) -> void:
	defender.puas_active = false
	defender._refresh_tazo_ring()
	var away := attacker.global_position - defender.global_position
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)
	_pending_obstacle_impulses.append({"m": attacker, "vel": away * 22.0, "hop": 2.0})
	_pending_obstacle_impulses.append({"m": defender, "vel": Vector3.ZERO, "hop": 0.0})
	if is_instance_valid(active_marble):
		active_marble.is_matona = false
	var col := TazoDB.get_color("puas")
	if juice:
		juice.play_marble_hit(1.0)
		juice.spawn_impact_vfx(contact_pos, 1.0, col, true)
		juice.trigger_hitstop(0.08, true)
		juice.haptic(60)
		juice.spawn_onomatopoeia(screen_pt + Vector2(0, 26), "¡ZAS!", col)
		juice.spawn_callout(hud, screen_pt, "¡PÚAS! SIN FLAMA", col)
	if camera_rig:
		camera_rig.shake_tier(CameraRig.ShakeTier.MEDIUM, away)
	_update_hud()


# --- Trueque
func _apply_trueque_swap(a: Marble, b: Marble) -> void:
	if not is_instance_valid(a) or not is_instance_valid(b) or a.is_eliminated or b.is_eliminated:
		return
	var pa := a.global_position
	var pb := b.global_position
	a.global_position = Vector3(pb.x, pa.y, pb.z)
	b.global_position = Vector3(pa.x, pb.y, pa.z)
	for m in [a, b]:
		m.linear_velocity = Vector3.ZERO
		m.prev_velocity = Vector3.ZERO
		m.play_elastic_squash(1.0)
	var col := TazoDB.get_color("trueque")
	if juice:
		juice.spawn_impact_vfx(pa, 0.8, col, false)
		juice.spawn_impact_vfx(pb, 0.8, col, false)
		juice.haptic(40)
		if camera:
			var sp := camera.unproject_position(a.global_position + Vector3(0.0, 1.2, 0.0))
			juice.spawn_callout(hud, sp, "¡TRUEQUE!", col)


# --- Tiro Dividido
func _spawn_split_clone(world_dir: Vector3, speed: float) -> void:
	var owner_m := active_marble
	owner_m.split_armed = false
	owner_m._refresh_tazo_ring()
	var clone := MARBLE_SCENE.instantiate() as Marble
	clone.is_clone = true
	clone.clone_owner = owner_m
	marbles_container.add_child(clone)
	clone.setup(owner_m.player_id, owner_m.player_name, owner_m.marble_color, owner_m.secondary_color, owner_m.style_id)
	clone.configure_arena_bounds(arena.half_width, arena.half_length, arena.pit_radius, arena.pit_depth, arena.pit_center, arena.mud_center, arena.mud_radius)
	clone.has_shield = false
	clone.global_position = owner_m.global_position
	clone.collision_mask = owner_m.collision_mask
	clone.add_collision_exception_with(owner_m)
	owner_m.add_collision_exception_with(clone)
	if clone.sphere_mesh:
		clone.sphere_mesh.transparency = 0.45
	clone.marble_impact.connect(_on_marble_impact)
	var side := 1.0 if randf() < 0.5 else -1.0
	var clone_dir := world_dir.rotated(Vector3.UP, side * 0.42)
	clone.apply_central_impulse(clone_dir * speed * 0.85 * clone.mass)
	_clones.append(clone)
	if juice:
		juice.spawn_impact_vfx(owner_m.global_position, 0.7, TazoDB.get_color("dividido"), false)


func _free_clones() -> void:
	for c in _clones:
		if is_instance_valid(c):
			if is_instance_valid(c.clone_owner):
				c.clone_owner.remove_collision_exception_with(c)
			c.eliminate(false)
	_clones.clear()


# ---------------------------------------------------------------- Ritmo: reloj, cámara rápida, muerte súbita

func _build_shot_clock_label() -> void:
	_shot_clock_label = Label.new()
	_shot_clock_label.name = "ShotClock"
	_shot_clock_label.add_theme_font_override("font", UiKit.FONT)
	_shot_clock_label.add_theme_font_size_override("font_size", 64)
	_shot_clock_label.add_theme_color_override("font_color", Color.WHITE)
	_shot_clock_label.add_theme_color_override("font_outline_color", UiKit.NAVY)
	_shot_clock_label.add_theme_constant_override("outline_size", 14)
	_shot_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shot_clock_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_shot_clock_label.size = Vector2(120.0, 80.0)
	_shot_clock_label.pivot_offset = _shot_clock_label.size * 0.5
	_shot_clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shot_clock_label.visible = false
	hud.add_child(_shot_clock_label)


func _hide_shot_clock() -> void:
	if _shot_clock_label:
		_shot_clock_label.visible = false


func _tick_shot_clock(delta: float) -> void:
	if not _is_current_turn_human() or game_over_modal.visible:
		_hide_shot_clock()
		return
	# Con el dedo apuntando el reloj se detiene (no te dispara a medio jalón),
	# salvo los últimos instantes: así nadie congela el turno para siempre.
	if is_dragging and _shot_clock > 1.0:
		_shot_clock = maxf(1.0, _shot_clock - delta * 0.25)
	else:
		_shot_clock -= delta
	if _shot_clock <= 0.0:
		_on_shot_clock_expired()
		return
	if not _shot_clock_label or _shot_clock > SHOT_CLOCK_SHOW_SEC:
		_hide_shot_clock()
		return
	var secs := int(ceil(_shot_clock))
	_shot_clock_label.text = str(secs)
	_shot_clock_label.visible = true
	var urgent := secs <= 3
	_shot_clock_label.add_theme_color_override("font_color", UiKit.CORAL if urgent else Color.WHITE)
	if secs != _shot_clock_last_sec:
		_shot_clock_last_sec = secs
		_shot_clock_label.scale = Vector2.ONE * (1.45 if urgent else 1.2)
		if urgent and juice:
			juice.haptic(10)
	_shot_clock_label.scale = _shot_clock_label.scale.lerp(Vector2.ONE, minf(1.0, delta * 9.0))
	# Flota sobre la canica en turno
	var anchor := active_marble.global_position + Vector3(0.0, 1.6, 0.0)
	if camera and not camera.is_position_behind(anchor):
		var sp := camera.unproject_position(anchor)
		_shot_clock_label.position = sp - _shot_clock_label.size * 0.5 - Vector2(0.0, 30.0)


func _on_shot_clock_expired() -> void:
	_hide_shot_clock()
	# Si estaba arrastrando con fuerza suficiente, el tiro sale tal cual
	if is_dragging and not shot_cancelled:
		is_dragging = false
		_active_touch_index = -1
		aim_visual.clear_aim()
		if camera_rig:
			camera_rig.set_aim_tension(0.0)
		_shoot_active_marble()
		return
	is_dragging = false
	_active_touch_index = -1
	aim_visual.clear_aim()
	active_marble.clear_aim_charge()
	if camera_rig:
		camera_rig.set_aim_tension(0.0)
	var sp := camera.unproject_position(active_marble.global_position + Vector3(0.0, 1.2, 0.0)) if camera else Vector2(360.0, 600.0)
	if is_opening_phase and not _has_thrown_in[current_player_index]:
		# En la tirada inicial todos deben entrar: tiro flojo automático
		if juice:
			juice.spawn_callout(hud, sp, "¡TIEMPO!", UiKit.CORAL)
		var dir := Vector3(randf_range(-0.25, 0.25), 0.0, -1.0).normalized()
		_execute_launch_velocity(dir * (max_pull * force_multiplier * 0.45))
		return
	if juice:
		juice.spawn_callout(hud, sp, "¡PIERDE TURNO!", UiKit.CORAL)
		juice.haptic(25)
	captured_hole_this_turn = false
	eliminated_this_turn.clear()
	_rivals_hit_this_shot.clear()
	state = GameState.RESOLVE_TURN
	_resolve_turn()


func _update_fast_forward() -> void:
	if _shot_elapsed < FAST_FORWARD_AFTER_SEC or _active_ko_flights > 0:
		_set_fast_forward(false)
		return
	if juice and juice.is_in_smash_freeze():
		_set_fast_forward(false)
		return
	for m in marbles + _clones:
		if not is_instance_valid(m) or m.is_eliminated or not m.visible:
			continue
		if m.is_airborne() or m.linear_velocity.length() > FAST_FORWARD_MAX_SPEED:
			_set_fast_forward(false)
			return
	_set_fast_forward(true)


func _set_fast_forward(on: bool) -> void:
	if juice:
		juice.base_time_scale = FAST_FORWARD_SCALE if on else 1.0
	else:
		Engine.time_scale = FAST_FORWARD_SCALE if on else 1.0


## Muerte súbita: tras SUDDEN_DEATH_ROUNDS rondas, el pozo crece un poco cada turno.
func _maybe_grow_pit() -> void:
	if is_opening_phase:
		return
	var alive := _get_alive_marbles().size()
	var start_turn := SUDDEN_DEATH_ROUNDS * maxi(alive, 2)
	if _turns_played < start_turn:
		return
	var target := minf(_pit_scale + SUDDEN_DEATH_GROWTH, SUDDEN_DEATH_MAX)
	if is_equal_approx(target, _pit_scale):
		return
	_set_pit_scale(target)
	if juice and camera:
		var sp := camera.unproject_position(hole.global_position + Vector3(0.0, 1.0, 0.0))
		var txt := "¡MUERTE SÚBITA!" if not _sudden_death_announced else "¡EL POZO CRECE!"
		juice.spawn_callout(hud, sp, txt, UiKit.CORAL)
		juice.haptic(30)
	_sudden_death_announced = true
	if camera_rig:
		camera_rig.shake_tier(CameraRig.ShakeTier.SMALL)


func _set_pit_scale(k: float) -> void:
	_pit_scale = k
	if _base_arena_pit_r <= 0.0:
		return
	arena.pit_radius = _base_arena_pit_r * k
	arena._rebuild_floor_for_pit()
	hole.set_pit_size(_base_hole_pit_r * k, _base_hole_settle_r * k)
	for m in marbles:
		if is_instance_valid(m):
			m.configure_arena_bounds(arena.half_width, arena.half_length, arena.pit_radius, arena.pit_depth, arena.pit_center, arena.mud_center, arena.mud_radius)
			m.sleeping = false
			if not m.is_eliminated:
				var d := Vector2(m.global_position.x, m.global_position.z).distance_to(arena.pit_center)
				if d <= hole.pit_radius:
					hole.mark_inside(m)


# ---------------------------------------------------------------- Ventanas (estilo del menú)

## Pausa y fin de partida con el mismo look del menú: panel con trazo de plumón,
## Lilita One y botones gruesos con ícono.
func _restyle_modals() -> void:
	for modal in [pause_modal, game_over_modal]:
		if modal == null:
			continue
		(modal as ColorRect).color = Color(UiKit.NAVY, 0.78)
		modal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var pause_panel := pause_modal.get_node("Center/Panel") as PanelContainer
	var over_panel := game_over_modal.get_node("Center/ModalPanel") as PanelContainer
	for panel in [pause_panel, over_panel]:
		panel.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 22.0))
		panel.custom_minimum_size = Vector2(600, 0)
	_style_modal_label(pause_modal.get_node("Center/Panel/Margin/VBox/TitleLabel") as Label, 52, UiKit.YELLOW)
	_style_modal_label(game_over_modal.get_node("Center/ModalPanel/Margin/VBox/TitleLabel") as Label, 30, UiKit.CREAM)
	_style_modal_label(winner_label, 50, UiKit.YELLOW)
	_style_modal_label(economy_label, 26, Color.WHITE)
	economy_label.add_theme_constant_override("line_spacing", 6)
	_style_modal_button(resume_button, "CONTINUAR", UiKit.GREEN, "jugar")
	_style_modal_button(pause_restart_button, "REINICIAR", UiKit.CORAL, "cambiar")
	_style_modal_button(pause_menu_button, "MENÚ", UiKit.BLUE, "flecha_izq")
	_style_modal_button(modal_restart_button, "OTRA RONDA", UiKit.YELLOW, "cambiar")
	_style_modal_button(modal_menu_button, "MENÚ", UiKit.BLUE, "flecha_izq")


func _style_modal_label(l: Label, size: int, col: Color) -> void:
	if l == null:
		return
	l.add_theme_font_override("font", UiKit.FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", UiKit.NAVY)
	l.add_theme_constant_override("outline_size", 10)


func _style_modal_button(b: Button, text: String, col: Color, icon_name: String) -> void:
	if b == null:
		return
	b.text = text
	b.custom_minimum_size = Vector2(0, 100)
	b.focus_mode = Control.FOCUS_NONE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.add_theme_font_override("font", UiKit.FONT)
	b.add_theme_font_size_override("font_size", 36)
	for c in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_color_override("font_outline_color", UiKit.NAVY)
	b.add_theme_constant_override("outline_size", 9)
	b.add_theme_constant_override("h_separation", 12)
	b.add_theme_constant_override("icon_max_width", 52)
	b.icon = UiKit.icon(icon_name)
	UiKit.style_button(b, col)
