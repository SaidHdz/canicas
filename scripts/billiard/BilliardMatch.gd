extends Node3D
class_name BilliardMatch
## Modo principal 1v1: Billar de Canicas.
## - Mesa vertical con 4 o 6 hoyos. Cada jugador tiene una tiradora y 5 canicas de su color.
## - Meter una tuya: +1 punto y repites. Rebotes y varias en un tiro dan Adrenalina.
## - Faltas: meter una rival le da el punto a él y pierdes el turno; meter tu propia tiradora
##   le da Bola en Mano al rival (+Adrenalina).
## - Cuando alguien ya no tiene canicas en la mesa sale la Canica Dorada: quien la meta gana.

enum State { AIMING, PLACING, MOVING, GAME_OVER }

const MARBLE_SCENE := preload("res://scenes/Marble.tscn")
const MENU_SCENE_PATH := "res://scenes/menu/Menu.tscn"
const BALLS_PER_PLAYER := 5
const POCKET_R := 1.25
const R := Marble.MARBLE_RADIUS
const STOP_SPEED := 0.6
const PROPS_ENABLED := false   # obstáculos de mesa apagados por ahora
const TAIL_SPEED := 2.2        # abajo de esto la canica frena rápido (nada de colas eternas)
const TAIL_DECEL := 7.0
const SHOT_MAX_SEC := 9.0
const FOUL_ADRENALINE := 10
const GOLD_COLOR := Color(1.0, 0.80, 0.18)
const OBJECT_STYLE := "cristalina"

@export var max_pull: float = 210.0
@export var deadzone: float = 25.0
@export var force_multiplier: float = 0.27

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

var state: State = State.AIMING
var pockets: Array[Vector2] = []
var shooters: Array[Marble] = []
var balls: Array[Marble] = []          # canicas objetivo en la mesa (incluye la dorada)
var ball_owner: Dictionary = {}        # instance_id -> 0 / 1 / -1 (dorada)
var gold: Marble = null
var scores: Array[int] = [0, 0]
var current: int = 0

var _home: Array[Vector2] = []
var _shooter_pocketed: Array[bool] = [false, false]
var _shot_pocketed: Array[Dictionary] = []
var _shot_hits: int = 0
var _shot_walls: int = 0
var _shot_elapsed: float = 0.0
var _status: Label = null

# Apuntado (mismo control que el modo Caos)
var is_dragging: bool = false
var _active_touch_index: int = -1
var drag_start: Vector2 = Vector2.ZERO
var drag_current: Vector2 = Vector2.ZERO
var pull_vector: Vector2 = Vector2.ZERO
var shot_cancelled: bool = true
var _pull_history: Array = []
var _max_pull_buzzed: bool = false

# IA
var _ai_timer: float = 0.0
var _ai_wait: float = 0.0
var _ai_vel: Vector3 = Vector3.ZERO
var _ai_pending: bool = false

# Tazos en el billar
var _tazo_used: bool = false
var _used_tazo_id: String = ""
var _clones: Array[Marble] = []
var _first_contact_done: bool = false
var _rayo_hit: bool = false
var _skip_next: Array[bool] = [false, false]
var _puas_owner: int = -1                 # dueño cuyas canicas regresan si el rival las mete
var _blocked_pockets: Array[Dictionary] = []  # {idx, node, owner, turns}
var _pending_swap: Array = []

# Reloj de tiro
const SHOT_CLOCK_SEC := 10.0
var _shot_clock: float = SHOT_CLOCK_SEC
var _clock_label: Label = null


func _ready() -> void:
	modal_restart_button.pressed.connect(start_round)
	modal_menu_button.pressed.connect(_on_menu_pressed)
	resume_button.pressed.connect(_on_resume_pressed)
	pause_restart_button.pressed.connect(start_round)
	pause_menu_button.pressed.connect(_on_menu_pressed)
	floating_hud.pause_pressed.connect(_on_pause_pressed)
	floating_hud.tazo_pressed.connect(_on_tazo_pressed)
	_restyle_modals()
	# El pozo del modo Caos no se usa aquí
	hole.visible = false
	hole.set_physics_process(false)
	hole.monitoring = false
	_build_status_label()
	# Vista casi cenital, como mesa vista desde arriba
	camera_rig.pitch_degrees = -87.0
	_clock_label = UiKit.label("", 44, Color.WHITE, 10)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_label.size = Vector2(120, 60)
	_clock_label.visible = false
	hud.add_child(_clock_label)
	start_round()


func _exit_tree() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0


# ------------------------------------------------------------------ Partida

func start_round() -> void:
	get_tree().paused = false
	pause_modal.visible = false
	game_over_modal.visible = false
	juice.reset_state()
	camera_rig.reset_hybrid_state()
	aim_visual.clear_aim()
	is_dragging = false
	_ai_pending = false
	scores = [0, 0]
	_shooter_pocketed = [false, false]
	_skip_next = [false, false]
	_pinball = false
	_hidra_armed = false
	_bomb_armed = false
	_bomb_timer = 0.0
	_trap_pocket_idx = -1
	_portal_turns = 0
	_puas_owner = -1
	for bp in _blocked_pockets:
		if is_instance_valid(bp["node"]):
			(bp["node"] as Node).queue_free()
	_blocked_pockets.clear()
	_clones.clear()
	gold = null
	for c in marbles_container.get_children():
		marbles_container.remove_child(c)
		c.queue_free()
	shooters.clear()
	balls.clear()
	ball_owner.clear()

	var hw := arena.half_width
	var hl := arena.half_length
	pockets.clear()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			pockets.append(Vector2(sx * (hw - 0.95), sz * (hl - 0.95)))
	if randf() < 0.5:
		pockets.append(Vector2(-(hw - 0.7), 0.0))
		pockets.append(Vector2(hw - 0.7, 0.0))
	arena.setup_billiard_table(pockets, POCKET_R)
	_build_table_props()
	arena.apply_table_theme.call_deferred(randi())

	_home = [Vector2(0.0, hl - 4.5), Vector2(0.0, -(hl - 4.5))]
	for p in range(2):
		var cfg := GameConfig.get_player_config(p)
		var s := _spawn_marble(_home[p], cfg.get("primary_color", Color.RED), cfg.get("secondary_color", Color.ORANGE),
			String(cfg.get("style_id", "trebol")))
		s.player_name = String(cfg.get("name", "J%d" % (p + 1)))
		s.player_id = p
		s.is_bot = GameConfig.is_slot_ai(p)
		s.deck = TazoDB.random_deck() if s.is_bot else GameConfig.get_player_deck(p)
		if not s.is_bot:
			s.apply_deck_mods(GameConfig.get_deck_mods(s.deck))
		shooters.append(s)
	# Colores de equipo que se distingan bien (las canicas objetivo usan el color de su dueño)
	var c0: Color = shooters[0].marble_color
	var c1: Color = shooters[1].marble_color
	var hue_gap := absf(c0.h - c1.h)
	hue_gap = minf(hue_gap, 1.0 - hue_gap)
	if hue_gap < 0.18:
		var alt := Color(0.95, 0.22, 0.26) if absf(c0.h - 0.0) > 0.12 and absf(c0.h - 1.0) > 0.12 else Color(0.16, 0.48, 0.96)
		shooters[1].apply_style(shooters[1].style_id, alt, alt.lightened(0.4))

	# Rombo de 10 canicas al centro, colores revueltos (5 y 5)
	var owners: Array[int] = []
	for i in range(BALLS_PER_PLAYER):
		owners.append(0)
		owners.append(1)
	owners.shuffle()
	var rows := [1, 2, 4, 2, 1]
	var sp := 2.0 * R + 0.16
	var k := 0
	for ri in range(rows.size()):
		var n: int = rows[ri]
		var z := (float(ri) - 2.0) * sp * 0.9
		for j in range(n):
			var x := (float(j) - float(n - 1) * 0.5) * sp
			var o := owners[k]
			k += 1
			var col: Color = shooters[o].marble_color
			var b := _spawn_marble(Vector2(x, z), col, col.lightened(0.4), OBJECT_STYLE)
			b.player_id = o
			balls.append(b)
			ball_owner[b.get_instance_id()] = o

	current = 0 if randf() < 0.5 else 1
	_update_hud()
	_build_trays()
	_flash_status("EMPIEZA %s" % _name(current), Color.WHITE)
	_begin_turn()


func _spawn_marble(xz: Vector2, col: Color, col2: Color, style: String) -> Marble:
	var m := MARBLE_SCENE.instantiate() as Marble
	marbles_container.add_child(m)
	m.setup(0, "", col, col2, style)
	m.has_shield = false
	m.linear_damp = 0.3
	m.configure_arena_bounds(arena.half_width, arena.half_length, 0.01, 0.0, Vector2(999, 999), arena.mud_center, arena.mud_radius)
	m.position = Vector3(xz.x, R, xz.y)
	m.marble_impact.connect(_on_marble_impact)
	return m


func _name(p: int) -> String:
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
		return "TÚ" if p == 0 else "LA IA"
	return "J%d" % (p + 1)


func _begin_turn() -> void:
	state = State.AIMING
	_tazo_used = false
	_used_tazo_id = ""
	_shot_clock = SHOT_CLOCK_SEC
	if _puas_owner == current:
		_puas_owner = -1
	is_dragging = false
	shot_cancelled = true
	aim_visual.clear_aim()
	for i in range(2):
		shooters[i].is_active_turn = (i == current)
	_update_hud()
	if shooters[current].is_bot:
		_ai_maybe_use_tazo()
		_plan_ai_shot()


# ------------------------------------------------------------------ Input y apuntado

func _unhandled_input(event: InputEvent) -> void:
	# Freno de Mano: tocar mientras tu tiradora rueda la clava en seco
	if state == State.MOVING and event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		var sm := shooters[current]
		if not sm.is_bot and sm.brake_armed and sm.use_hand_brake():
			juice.spawn_dust_puff(sm.global_position, Vector3.ZERO, 1.0)
			juice.haptic(40)
			juice.spawn_callout(hud, camera.unproject_position(sm.global_position + Vector3(0, 1.2, 0)), "¡FRENO!", TazoDB.get_color("freno"))
			_update_hud()
		return
	if state == State.PLACING and not shooters[current].is_bot:
		if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			var t := event as InputEventScreenTouch
			if floating_hud.is_screen_point_on_controls(t.position):
				return
			_try_place_ball_in_hand(t.position)
		return
	if state != State.AIMING or shooters[current].is_bot or game_over_modal.visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if not is_dragging and floating_hud.is_screen_point_on_controls(touch.position):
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
			_pull_history.append([Time.get_ticks_msec(), pull_vector])
			while _pull_history.size() > 1 and Time.get_ticks_msec() - int(_pull_history[0][0]) > 250:
				_pull_history.pop_front()
			var pl := pull_vector.length()
			if pl >= max_pull - 0.5 and not _max_pull_buzzed:
				_max_pull_buzzed = true
				juice.haptic(15)
				camera_rig.add_trauma(0.12, 0.0, Vector3.ZERO)
			elif pl < max_pull * 0.92:
				_max_pull_buzzed = false
			_refresh_aim_visual()


func _input(event: InputEvent) -> void:
	if not is_dragging or state != State.AIMING:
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
	camera_rig.set_aim_tension(0.0)
	var s := shooters[current]
	if canceled or shot_cancelled:
		s.clear_aim_charge()
		return
	var now := Time.get_ticks_msec()
	for i in range(_pull_history.size() - 1, -1, -1):
		var e: Array = _pull_history[i]
		if now - int(e[0]) >= 70:
			var old: Vector2 = e[1]
			if old.distance_to(pull_vector) <= 18.0 and old.length() >= deadzone:
				pull_vector = old
			break
	var dir := _pull_to_world_dir(pull_vector)
	_launch(dir * pull_vector.length() * force_multiplier * s.shot_power_mult)


func _pull_to_world_dir(pull: Vector2) -> Vector3:
	var mp := shooters[current].global_position
	if pull.length_squared() < 0.0001 or camera.is_position_behind(mp):
		return camera_rig.screen_pull_to_world_dir(pull)
	var t_scr := camera.unproject_position(mp) + pull.normalized() * 120.0
	var hit: Variant = Plane(Vector3.UP, mp.y).intersects_ray(camera.project_ray_origin(t_scr), camera.project_ray_normal(t_scr))
	if hit == null:
		return camera_rig.screen_pull_to_world_dir(pull)
	var d: Vector3 = (hit as Vector3) - mp
	d.y = 0.0
	return d.normalized() if d.length_squared() > 0.0001 else camera_rig.screen_pull_to_world_dir(pull)


func _refresh_aim_visual() -> void:
	var s := shooters[current]
	if shot_cancelled:
		aim_visual.clear_aim()
		s.clear_aim_charge()
		camera_rig.set_aim_tension(0.0)
		return
	var dir := _pull_to_world_dir(pull_vector)
	var strength := clampf(pull_vector.length() / max_pull, 0.0, 1.0)
	s.set_aim_charge(dir, strength)
	camera_rig.set_aim_pull(strength, dir, s.global_position)
	aim_visual.update_aim_short(_guide_points(s.global_position, dir, lerpf(2.6, 6.5, strength)),
		pull_vector, max_pull, deadzone, drag_start, drag_current)


func _guide_points(from: Vector3, dir: Vector3, length: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a := from + dir * (R * 0.85)
	for i in range(8):
		var p3 := a + dir * (length * float(i) / 7.0)
		if not camera.is_position_behind(p3):
			pts.append(camera.unproject_position(p3))
	return pts


func _launch(vel: Vector3) -> void:
	var s := shooters[current]
	s.is_active_turn = false
	s.clear_aim_charge()
	var dir := vel.normalized() if vel.length_squared() > 0.001 else Vector3.FORWARD
	var speed := vel.length()
	var strength := clampf(speed / (max_pull * force_multiplier), 0.1, 1.0)
	s.apply_central_impulse(dir * speed * s.mass)
	s.play_launch_squash(dir, strength)
	if strength >= 0.7:
		s.play_elastic_squash(clampf((strength - 0.55) / 0.45, 0.4, 1.0))
		s.boost_trail(0.35)
	juice.spawn_launch_burst(s.global_position, dir, strength)
	_first_contact_done = false
	_rayo_hit = false
	_clock_label.visible = false
	if s.split_armed:
		s.split_armed = false
		_spawn_clone(s, dir.rotated(Vector3.UP, deg_to_rad(20.0)), speed)
	if _hidra_armed:
		_hidra_armed = false
		_spawn_clone(s, dir.rotated(Vector3.UP, deg_to_rad(24.0)), speed * 0.95)
		_spawn_clone(s, dir.rotated(Vector3.UP, deg_to_rad(-24.0)), speed * 0.95)
	if _bomb_armed:
		_bomb_armed = false
		_bomb_timer = 2.5
	camera_rig.release_aim_snap(strength)
	# Kickback: la cámara se va hacia atrás del tiro y el FOV da un empujón
	camera_rig.add_trauma(0.18 * strength, -1.6 * strength, -dir)
	_shot_pocketed.clear()
	_shot_hits = 0
	_shot_walls = 0
	_shot_elapsed = 0.0
	state = State.MOVING
	_update_hud()


# ------------------------------------------------------------------ Física del tiro

func _process(delta: float) -> void:
	if state == State.AIMING or state == State.MOVING:
		camera_rig.set_follow_target(shooters[current].global_position if not _shooter_pocketed[current] else Vector3.ZERO)
	if state == State.AIMING and not shooters[current].is_bot and not game_over_modal.visible:
		_tick_clock(delta)
	elif _clock_label.visible:
		_clock_label.visible = false
	if state == State.AIMING and _ai_pending:
		_ai_timer += delta
		var s := shooters[current]
		var t := clampf(_ai_timer / _ai_wait, 0.0, 1.0)
		var str_target := clampf(_ai_vel.length() / (max_pull * force_multiplier), 0.2, 1.0)
		if t > 0.3:
			var cur := str_target * (t - 0.3) / 0.7
			var d := _ai_vel.normalized()
			s.set_aim_charge(d, cur)
			var m_scr := camera.unproject_position(s.global_position)
			aim_visual.update_aim_short(_guide_points(s.global_position, d, lerpf(2.6, 6.5, cur)),
				Vector2(0.0, -cur * max_pull), max_pull, deadzone, m_scr, m_scr)
		if _ai_timer >= _ai_wait:
			_ai_pending = false
			aim_visual.clear_aim()
			_launch(_ai_vel)


func _physics_process(delta: float) -> void:
	if state != State.MOVING:
		return
	_shot_elapsed += delta
	if _bomb_timer > 0.0:
		_bomb_timer -= delta
		if _bomb_timer <= 0.0:
			var bs := shooters[current]
			if not bs.is_eliminated:
				_trigger_onda(bs.global_position, 7.0, "¡BUM!")
	if not _pending_swap.is_empty():
		var a: Marble = _pending_swap[0]
		var b: Marble = _pending_swap[1]
		_pending_swap.clear()
		if is_instance_valid(a) and is_instance_valid(b) and not a.is_eliminated and not b.is_eliminated:
			var pa := a.global_position
			a.global_position = b.global_position
			b.global_position = pa
			var va := a.linear_velocity
			a.linear_velocity = b.linear_velocity
			b.linear_velocity = va
			juice.spawn_callout(hud, camera.unproject_position(pa + Vector3(0, 1.2, 0)), "¡TRUEQUE!", TazoDB.get_color("trueque"))
	_tick_surfaces_and_portals(delta)
	# Final rápido: la canica corre mucho pero se planta en seco al final
	for tm in _table_marbles():
		var sp := tm.linear_velocity.length()
		if sp > 0.0 and sp < TAIL_SPEED:
			tm.linear_velocity = tm.linear_velocity.move_toward(Vector3.ZERO, TAIL_DECEL * delta)
	var magnet := shooters[current].magnet_active
	for m in _table_marbles():
		var xz := Vector2(m.global_position.x, m.global_position.z)
		var o := int(ball_owner.get(m.get_instance_id(), -2))
		var lip := POCKET_R * 1.08
		var pull := 7.0
		if magnet and (o == current or o == -1):
			lip = POCKET_R * 2.6
			pull = 16.0
		if o == current:
			var hm := shooters[current].hole_magnet_mult
			lip *= hm
			pull *= hm
		for pi in range(pockets.size()):
			if _pocket_blocked(pi):
				continue
			var pk := pockets[pi]
			var d := xz.distance_to(pk)
			if d < POCKET_R * 0.78:
				_pocket(m, pk)
				break
			elif d < lip and d > 0.001:
				# Labio del hoyo: lo jala tantito hacia adentro (con Imán, mucho más)
				var to := (pk - xz) / d
				m.linear_velocity += Vector3(to.x, 0.0, to.y) * (pull * delta)
	var moving := _spinning > 0
	for m in _table_marbles():
		if m.linear_velocity.length() > STOP_SPEED:
			moving = true
			break
	if _shot_elapsed > SHOT_MAX_SEC:
		for m in _table_marbles():
			m.linear_velocity = Vector3.ZERO
		moving = false
	if not moving and _shot_elapsed > 0.35:
		for m in _table_marbles():
			m.linear_velocity = Vector3.ZERO
		_resolve_shot()


func _table_marbles() -> Array[Marble]:
	var out: Array[Marble] = []
	for s in shooters:
		if is_instance_valid(s) and not s.is_eliminated:
			out.append(s)
	for b in balls:
		if is_instance_valid(b) and not b.is_eliminated:
			out.append(b)
	for c in _clones:
		if is_instance_valid(c) and not c.is_eliminated:
			out.append(c)
	return out


func _on_marble_impact(m: Marble, other: Node, contact_pos: Vector3, speed: float) -> void:
	if state != State.MOVING:
		return
	var s := shooters[current]
	if (m == s or other == s) and other is Marble:
		var tgt: Marble = (other as Marble) if m == s else m
		var o := int(ball_owner.get(tgt.get_instance_id(), -2))
		if s.has_lightning and o == 1 - current:
			_rayo_hit = true
		if not _first_contact_done:
			_first_contact_done = true
			if s.trueque_armed:
				s.trueque_armed = false
				_pending_swap = [s, tgt]
	if (m == s) and s.blast_armed and speed > 7.0:
		s.blast_armed = false
		_trigger_onda(contact_pos)
	if other is Node3D and (other as Node3D).has_meta("obstacle_type"):
		_on_prop_hit(m, other as Node3D, contact_pos, speed)
	if other is Marble:
		if m.get_instance_id() < other.get_instance_id():
			var inten := clampf(speed / 20.0, 0.1, 1.0)
			juice.play_combo_clack(inten, _shot_hits)
			_shot_hits += 1
			juice.spawn_impact_vfx(contact_pos, clampf(speed / 22.0, 0.1, 1.0), m.marble_color)
			# Squash & stretch: ambas se aplastan en la dirección del golpe
			var om := other as Marble
			var n := (om.global_position - m.global_position)
			n.y = 0.0
			if speed > 9.0:
				m.play_elastic_squash(clampf(speed / 24.0, 0.3, 1.0))
				om.play_elastic_squash(clampf(speed / 24.0, 0.3, 1.0))
			# Micro hit-stop progresivo: suave = nada, fuerte = 0.03 s con destello
			if speed > 20.0:
				juice.trigger_hitstop(0.03)
				m.hit_flash_white(0.05)
				om.hit_flash_white(0.05)
				camera_rig.add_trauma(clampf(speed / 60.0, 0.08, 0.3), 0.0, n.normalized())
			if _shot_hits >= 3 and _shot_hits % 2 == 1:
				juice.spawn_onomatopoeia(camera.unproject_position(contact_pos + Vector3(0, 1.0, 0)), "x%d" % _shot_hits, UiKit.YELLOW)
	else:
		_shot_walls += 1
		juice.play_bounce_sfx(clampf(speed / 20.0, 0.1, 0.8), 0.9)
		if _pinball and speed > 3.0:
			m.linear_velocity = (m.linear_velocity * 1.35).limit_length(40.0)
			juice.play_bumper_sfx(0.6)
			juice.spawn_impact_vfx(contact_pos, 0.5, TazoDB.get_color("pinball"), false)
		if speed > 12.0:
			camera_rig.add_trauma(0.08, 0.0, -m.linear_velocity.normalized())


func _pocket(m: Marble, pk: Vector2) -> void:
	var entry := {}
	if m in _clones:
		_clones.erase(m)
		m.eliminate(true)
		return
	var shooter_idx := shooters.find(m)
	var slow := m.linear_velocity.length() < 7.0
	var spin_from := Vector2(m.global_position.x, m.global_position.z)
	if shooter_idx >= 0:
		entry = {"kind": "shooter", "owner": shooter_idx}
		_shooter_pocketed[shooter_idx] = true
		_hide_shooter(m, pk)
	else:
		var o := int(ball_owner.get(m.get_instance_id(), 0))
		entry = {"kind": "gold" if o == -1 else "ball", "owner": o}
		balls.erase(m)
		if slow:
			_rim_spin(m, pk, spin_from)
		else:
			m.global_position = Vector3(pk.x, m.global_position.y, pk.y)
			m.eliminate(true)
	_shot_pocketed.append(entry)
	var delay := 0.35 if (slow and shooter_idx < 0) else 0.0
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	_pocket_fx(m, pk, entry)


## Remate del hoyo: pop grave, columna de chispas, destello, hit-stop y letrero.
func _pocket_fx(m: Marble, pk: Vector2, entry: Dictionary) -> void:
	var fx_col: Color = m.marble_color if is_instance_valid(m) else Color.WHITE
	var sp := camera.unproject_position(Vector3(pk.x, 0.6, pk.y))
	for i in range(4):
		juice.spawn_impact_vfx(Vector3(pk.x, 0.2 + float(i) * 0.7, pk.y), 0.9 - float(i) * 0.15, fx_col if i % 2 == 0 else UiKit.YELLOW, i == 0)
	juice.play_pocket_pop()
	juice.trigger_hitstop(0.045, true)
	juice.haptic(30)
	camera_rig.add_trauma(0.22, 0.6, Vector3.ZERO)
	var txt := "¡AL HOYO!"
	var col := Color.WHITE
	if entry["kind"] == "gold":
		txt = "¡DORADA!"
		col = GOLD_COLOR
	elif entry["kind"] == "shooter":
		txt = "¡TIRADORA!"
		col = UiKit.CORAL
	elif int(entry["owner"]) == current:
		col = UiKit.YELLOW
		var n_own := 0
		for e in _shot_pocketed:
			if String(e["kind"]) == "ball" and int(e["owner"]) == current:
				n_own += 1
		if n_own >= 2:
			txt = "¡COMBO x%d!" % n_own
	else:
		txt = "¡ERA DEL RIVAL!"
		col = UiKit.CORAL
	juice.spawn_callout(hud, sp, txt, col)


func _hide_shooter(m: Marble, pk: Vector2) -> void:
	m.is_eliminated = true
	m.linear_velocity = Vector3.ZERO
	m.global_position = Vector3(pk.x, m.global_position.y, pk.y)
	m.set_deferred("freeze", true)
	m.set_deferred("collision_layer", 0)
	m.set_deferred("collision_mask", 0)
	if m.ribbon:
		m.ribbon.clear_trail()
	var tw := m.create_tween()
	tw.tween_property(m.visual, "scale", Vector3.ONE * 0.05, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: m.visible = false)


func _respawn_shooter(p: int, xz: Vector2) -> void:
	var m := shooters[p]
	_shooter_pocketed[p] = false
	m.global_position = Vector3(xz.x, R, xz.y)
	m.linear_velocity = Vector3.ZERO
	m.freeze = false
	m.collision_layer = Marble.LAYER_MAIN
	m.collision_mask = m.get_ground_collision_mask()
	m.collision_shape.disabled = false
	m.visual.scale = Vector3.ONE
	m.visual.position = Vector3.ZERO
	m.visible = true
	m.is_eliminated = false
	if m.ribbon:
		m.ribbon.target = m


# ------------------------------------------------------------------ Reglas

func _resolve_shot() -> void:
	var p := current
	var q := 1 - p
	if _quake_turn:
		# Terremoto: lo que cayó cuenta para su dueño, sin faltas; luego tiras normal
		_quake_turn = false
		var gold_fell := false
		for e in _shot_pocketed:
			if String(e["kind"]) == "ball":
				scores[int(e["owner"])] += 1
			elif String(e["kind"]) == "gold":
				gold_fell = true
		if gold_fell:
			_finish(p)
			return
		_maybe_spawn_gold()
		state = State.AIMING
		_shot_clock = SHOT_CLOCK_SEC
		shooters[p].is_active_turn = true
		_update_hud()
		if shooters[p].is_bot:
			_plan_ai_shot()
		return
	var own_in := 0
	var rival_in := 0
	var own_shooter_in := false
	var rival_shooter_in := false
	var gold_in := false
	for e in _shot_pocketed:
		match String(e["kind"]):
			"ball":
				if int(e["owner"]) == p:
					own_in += 1
				else:
					rival_in += 1
			"shooter":
				if int(e["owner"]) == p:
					own_shooter_in = true
				else:
					rival_shooter_in = true
			"gold":
				gold_in = true
	# Púas: las canicas protegidas que el rival metió regresan a la mesa (y no cuentan)
	if _puas_owner == q and rival_in > 0:
		for i in range(rival_in):
			var back := _spawn_marble(_free_spot_near(Vector2.ZERO), shooters[q].marble_color, shooters[q].marble_color.lightened(0.4), OBJECT_STYLE)
			back.player_id = q
			balls.append(back)
			ball_owner[back.get_instance_id()] = q
		_flash_status("¡PÚAS! LAS CANICAS REGRESAN", TazoDB.get_color("puas"))
		rival_in = 0
	scores[p] += own_in
	scores[q] += rival_in
	_end_shot_effects(p)

	# Adrenalina por jugar agresivo: choques, rebotes y meter varias
	var adr := mini(_shot_hits * 4 + _shot_walls * 2, 30) + own_in * 12 + (15 if own_in >= 2 else 0)
	if adr > 0:
		shooters[p].add_adrenaline(adr)
		if not shooters[p].is_bot:
			floating_hud.pulse_adrenaline()

	if gold_in:
		_finish(q if own_shooter_in else p)
		return

	if rival_shooter_in:
		_respawn_shooter(q, _free_spot_near(_home[q]))
	if own_shooter_in:
		# El que falla vuelve a su lugar; el rival coloca su tiradora donde quiera
		_respawn_shooter(p, _free_spot_near(_home[p]))
		shooters[q].add_adrenaline(FOUL_ADRENALINE)

	_maybe_spawn_gold()

	var foul := own_shooter_in or rival_in > 0
	if own_in > 0 and not foul and _rayo_hit:
		_skip_next[q] = true
	if own_in > 0 and not foul:
		_flash_status("¡OTRA VEZ!" if own_in == 1 else "¡COMBO x%d! OTRA VEZ" % own_in, UiKit.YELLOW)
		_begin_turn()
		return
	if own_shooter_in:
		_flash_status("FALTA: BOLA EN MANO PARA %s" % _name(q), UiKit.CORAL)
	elif rival_in > 0:
		_flash_status("FALTA: PUNTO PARA %s" % _name(q), UiKit.CORAL)
	if _rayo_hit and not own_shooter_in:
		_skip_next[q] = true
	if _skip_next[q] and not own_shooter_in:
		_skip_next[q] = false
		_flash_status("¡RAYO! %s PIERDE SU TURNO" % _name(q), TazoDB.get_color("rayo"))
		_begin_turn()
		return
	current = q
	if own_shooter_in:
		_begin_ball_in_hand()
	else:
		_begin_turn()


func _own_left(p: int) -> int:
	var n := 0
	for b in balls:
		if is_instance_valid(b) and int(ball_owner.get(b.get_instance_id(), -2)) == p:
			n += 1
	return n


func _maybe_spawn_gold() -> void:
	if gold != null:
		return
	if _own_left(0) > 0 and _own_left(1) > 0:
		return
	var spot := _free_spot_near(Vector2.ZERO)
	gold = _spawn_marble(spot, GOLD_COLOR, Color(1.0, 0.97, 0.7), "cromada")
	gold.player_id = -1
	balls.append(gold)
	ball_owner[gold.get_instance_id()] = -1
	gold.visual.scale = Vector3.ONE * 0.05
	gold.create_tween().tween_property(gold.visual, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flash_status("¡CANICA DORADA! QUIEN LA META GANA", GOLD_COLOR)
	juice.haptic(40)


func _free_spot_near(target: Vector2) -> Vector2:
	var hw := arena.half_width - 1.0
	var hl := arena.half_length - 1.0
	for ring in range(0, 12):
		var n := maxi(1, ring * 8)
		for i in range(n):
			var a := TAU * float(i) / float(n)
			var c := target + Vector2(cos(a), sin(a)) * (float(ring) * 0.9)
			if _spot_ok(c, hw, hl):
				return c
	return target


func _spot_ok(c: Vector2, hw: float, hl: float, ignore: Marble = null) -> bool:
	if absf(c.x) > hw or absf(c.y) > hl:
		return false
	for pk in pockets:
		if c.distance_to(pk) < POCKET_R + 1.0:
			return false
	for m in _table_marbles():
		if m == ignore:
			continue
		if Vector2(m.global_position.x, m.global_position.z).distance_to(c) < 2.0 * R + 0.25:
			return false
	return true


# ------------------------------------------------------------------ Bola en mano

func _begin_ball_in_hand() -> void:
	state = State.PLACING
	for i in range(2):
		shooters[i].is_active_turn = (i == current)
	_update_hud()
	if shooters[current].is_bot:
		get_tree().create_timer(0.4).timeout.connect(func() -> void:
			if state != State.PLACING:
				return
			var plan := _ai_best_plan()
			var spot: Vector2 = plan.get("place", _home[current])
			_shooters_place(spot))
	else:
		_status_persist("BOLA EN MANO: TOCA DONDE PONER TU TIRADORA", UiKit.YELLOW)


func _try_place_ball_in_hand(screen_pos: Vector2) -> void:
	var hit: Variant = Plane(Vector3.UP, R).intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	if hit == null:
		return
	var xz := Vector2((hit as Vector3).x, (hit as Vector3).z)
	if not _spot_ok(xz, arena.half_width - 0.8, arena.half_length - 0.8, shooters[current]):
		_flash_status("AHÍ NO CABE", UiKit.CORAL)
		return
	_shooters_place(xz)


func _shooters_place(xz: Vector2) -> void:
	var s := shooters[current]
	s.global_position = Vector3(xz.x, R, xz.y)
	s.linear_velocity = Vector3.ZERO
	s.visual.scale = Vector3.ONE * 0.4
	s.create_tween().tween_property(s.visual, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_status.visible = false
	_begin_turn()


# ------------------------------------------------------------------ IA

func _plan_ai_shot() -> void:
	var plan := _ai_best_plan()
	var vel: Vector3 = plan.get("vel", Vector3.ZERO)
	_ai_vel = vel
	_ai_timer = 0.0
	_ai_wait = randf_range(0.45, 0.8)
	_ai_pending = true


## Busca el mejor tiro: canica propia (o la dorada) -> hoyo, con el método de la "bola fantasma".
## Tiene error humano en dirección y fuerza.
func _ai_best_plan() -> Dictionary:
	var p := current
	var s := shooters[p]
	var sp := Vector2(s.global_position.x, s.global_position.z)
	var targets: Array[Marble] = []
	for b in balls:
		if not is_instance_valid(b) or b.is_eliminated:
			continue
		var o := int(ball_owner.get(b.get_instance_id(), -2))
		if o == p or o == -1:
			targets.append(b)
	var cands: Array[Dictionary] = []
	for b in targets:
		var bp := Vector2(b.global_position.x, b.global_position.z)
		for pk in pockets:
			var to_pk := pk - bp
			var d2 := to_pk.length()
			var dir_bp := to_pk / maxf(d2, 0.001)
			var ghost := bp - dir_bp * (2.0 * R)
			var aim := ghost - sp
			var d1 := aim.length()
			if d1 < 0.3:
				continue
			var cut := rad_to_deg(acos(clampf((aim / d1).dot(dir_bp), -1.0, 1.0)))
			if cut > 72.0:
				continue
			var blocked := _segment_blocked(sp, ghost, [s, b]) or _segment_blocked(bp, pk, [b])
			var score := 100.0 - d1 * 1.6 - d2 * 2.0 - cut * 0.7 - (70.0 if blocked else 0.0)
			if int(ball_owner.get(b.get_instance_id(), -2)) == -1:
				score += 25.0
			var speed := clampf(10.0 + (d1 + d2 * 1.5 / maxf(cos(deg_to_rad(cut)), 0.35)) * 0.95, 11.0, max_pull * force_multiplier)
			cands.append({"score": score, "dir": aim / d1, "speed": speed, "place": ghost - dir_bp * 5.0})
	var plan := {}
	if cands.is_empty():
		# Sin tiro claro: pegarle suave a la propia más cercana
		var best_d := INF
		var tgt := Vector2.ZERO
		for b in targets:
			var bp2 := Vector2(b.global_position.x, b.global_position.z)
			if bp2.distance_to(sp) < best_d:
				best_d = bp2.distance_to(sp)
				tgt = bp2
		var dd := (tgt - sp).normalized() if best_d < INF else Vector2(0, -1 if p == 0 else 1)
		plan = {"dir": dd, "speed": 16.0, "place": _home[p]}
	else:
		cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] > b["score"])
		var pick := 0
		var r := randf()
		if cands.size() > 1 and r > 0.6 and float(cands[1]["score"]) > float(cands[0]["score"]) - 20.0:
			pick = 1
		plan = cands[pick]
	var dir2: Vector2 = plan["dir"]
	dir2 = dir2.rotated(randfn(0.0, 0.03))
	var spd: float = float(plan["speed"]) * randf_range(0.88, 1.1)
	var place: Vector2 = plan.get("place", _home[p])
	if not _spot_ok(place, arena.half_width - 1.0, arena.half_length - 1.0, s):
		place = _free_spot_near(place)
	return {"vel": Vector3(dir2.x, 0.0, dir2.y) * spd, "place": place}


func _segment_blocked(a: Vector2, b: Vector2, ignore: Array) -> bool:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return false
	for m in _table_marbles():
		if m in ignore:
			continue
		var c := Vector2(m.global_position.x, m.global_position.z)
		var t := clampf((c - a).dot(ab) / l2, 0.0, 1.0)
		if (a + ab * t).distance_to(c) < 2.0 * R * 1.02:
			return true
	return false


# ------------------------------------------------------------------ Fin, HUD y menús

func _finish(winner: int) -> void:
	state = State.GAME_OVER
	aim_visual.clear_aim()
	_status.visible = false
	var place := 1 if winner == 0 else 2
	var lines: Array[String] = []
	lines.append("MARCADOR  %d - %d" % [scores[0], scores[1]])
	var reward := GameConfig.match_canicas(place)
	GameConfig.add_won_marbles(reward)
	lines.append("+%d CANICAS (TOTAL: %d)" % [reward, GameConfig.marbles_bank])
	var human := shooters[0]
	var coins := int(round((6.0 if place == 1 else 2.0) * human.coin_luck_mult))
	GameConfig.add_monedas(coins)
	lines.append("+%d MONEDAS" % coins)
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
		var dp := GameConfig.apply_match_points(place)
		lines.append("%+d PUNTOS · %s (%d)" % [dp, GameConfig.get_arena_name(), GameConfig.arena_points])
	if place == 1:
		var bag := GameConfig.grant_win_bag()
		if bag != "":
			lines.append("+1 %s" % String(GameConfig.BAG_KINDS[bag]["name"]))
		elif GameConfig.bags.size() >= GameConfig.MAX_BAGS:
			lines.append("RANURAS DE BOLSA LLENAS")
	winner_label.text = "¡GANASTE!" if (winner == 0 and GameConfig.game_mode == GameConfig.GameMode.VS_AI) else "¡GANA %s!" % _name(winner)
	economy_label.text = "\n".join(lines)
	game_over_modal.visible = true
	_update_hud()


func _update_hud() -> void:
	if shooters.size() < 2:
		return
	_update_trays()
	floating_hud.update_hud_state(shooters[current], shooters)
	for i in range(2):
		floating_hud.set_card_text(i, "%s  %d" % [_name(i), scores[i]])
	var viewer := _tazo_viewer()
	floating_hud.update_tazo_bar(viewer, _can_use_tazo(viewer), _used_tazo_id)
	floating_hud.update_bank_display(GameConfig.marbles_bank)


func _build_status_label() -> void:
	_status = UiKit.label("", 30, Color.WHITE, 10)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_status.offset_top = 150
	_status.offset_bottom = 230
	_status.offset_left = 30
	_status.offset_right = -30
	_status.visible = false
	hud.add_child(_status)


var _status_tween: Tween = null


func _flash_status(text: String, col: Color) -> void:
	_status_persist(text, col)
	_status_tween = create_tween()
	_status_tween.tween_interval(1.4)
	_status_tween.tween_property(_status, "modulate:a", 0.0, 0.3)
	_status_tween.tween_callback(func() -> void:
		_status.visible = false
		_status.modulate.a = 1.0
		if state == State.PLACING and not shooters[current].is_bot:
			_status_persist("BOLA EN MANO: TOCA DONDE PONER TU TIRADORA", UiKit.YELLOW))


func _status_persist(text: String, col: Color) -> void:
	if _status_tween and _status_tween.is_valid():
		_status_tween.kill()
	_status.text = text
	_status.add_theme_color_override("font_color", col)
	_status.modulate.a = 1.0
	_status.visible = true
	_status.scale = Vector2.ONE


func _on_pause_pressed() -> void:
	if state == State.GAME_OVER:
		return
	pause_modal.visible = true
	get_tree().paused = true


func _on_resume_pressed() -> void:
	pause_modal.visible = false
	get_tree().paused = false


func _on_menu_pressed() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	juice.reset_state()
	get_tree().change_scene_to_file(MENU_SCENE_PATH)


func _restyle_modals() -> void:
	for panel_path in ["HUD/PauseModal/Center/Panel", "HUD/GameOverModal/Center/ModalPanel"]:
		var pnl := get_node_or_null(panel_path) as PanelContainer
		if pnl:
			pnl.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 22))
	for l in [winner_label, economy_label, get_node_or_null("HUD/PauseModal/Center/Panel/Margin/VBox/TitleLabel")]:
		if l is Label:
			(l as Label).add_theme_font_override("font", UiKit.FONT)
			(l as Label).add_theme_color_override("font_outline_color", UiBox.INK)
			(l as Label).add_theme_constant_override("outline_size", 8)
	winner_label.add_theme_font_size_override("font_size", 46)
	winner_label.add_theme_color_override("font_color", UiKit.YELLOW)
	economy_label.add_theme_font_size_override("font_size", 26)
	for pair in [[resume_button, "CONTINUAR", UiKit.GREEN], [pause_restart_button, "REINICIAR", UiKit.CORAL],
			[pause_menu_button, "MENÚ", UiKit.BLUE], [modal_restart_button, "OTRA PARTIDA", UiKit.YELLOW],
			[modal_menu_button, "MENÚ", UiKit.BLUE]]:
		var b: Button = pair[0]
		b.text = pair[1]
		b.icon = null
		b.custom_minimum_size.y = 100
		b.add_theme_font_override("font", UiKit.FONT)
		b.add_theme_font_size_override("font_size", 36)
		UiKit.style_button(b, pair[2])


# ------------------------------------------------------------------ Tazos

func _tazo_viewer() -> Marble:
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
		return shooters[0]
	return shooters[current]


func _can_use_tazo(viewer: Marble) -> bool:
	return state == State.AIMING and not _tazo_used and viewer == shooters[current] and not viewer.is_bot and not is_dragging


func _on_tazo_pressed(slot_idx: int) -> void:
	var v := _tazo_viewer()
	if not _can_use_tazo(v) or slot_idx < 0 or slot_idx >= v.deck.size():
		return
	_activate_tazo(v, String(v.deck[slot_idx]))


func _activate_tazo(m: Marble, id: String) -> bool:
	if id == "barricada" and _best_pocket_to_block(current) < 0:
		floating_hud._on_tazo_denied(-1, "NO HAY HOYO QUE TAPAR")
		return false
	if id == "traicionero" and (pockets.size() >= 6 or _trap_spot(current).x > 900.0):
		if not m.is_bot:
			floating_hud._on_tazo_denied(-1, "NO CABE OTRO HOYO")
		return false
	if not m.activate_tazo(id):
		return false
	match id:
		"barricada":
			var pi := _best_pocket_to_block(current)
			var node := arena.spawn_barricade(pockets[pi])
			node.scale = Vector3.ONE * (POCKET_R / Arena.BARRICADE_RADIUS) * 1.05
			_blocked_pockets.append({"idx": pi, "node": node, "owner": current, "turns": 2})
		"terremoto":
			_trigger_terremoto()
		"puas":
			_puas_owner = current
		"hidra":
			_hidra_armed = true
		"bomba":
			_bomb_armed = true
		"pinball":
			_pinball = true
		"portalito":
			_place_portalito()
		"traicionero":
			_open_trap_pocket()
		"fantasma":
			for b in balls:
				if is_instance_valid(b) and int(ball_owner.get(b.get_instance_id(), -2)) == 1 - current:
					m.add_collision_exception_with(b)
					_ghost_exceptions.append(b)
	_tazo_used = true
	_used_tazo_id = id
	var t3d := Tazo3D.new()
	t3d.setup(id)
	add_child(t3d)
	t3d.global_position = m.global_position + Vector3(0.0, 1.4, 0.0)
	t3d.play_activation(m, 1.35)
	var col := TazoDB.get_color(id)
	juice.spawn_callout(hud, camera.unproject_position(m.global_position + Vector3(0.0, 1.3, 0.0)), "¡%s!" % TazoDB.get_display_name(id), col)
	juice.spawn_impact_vfx(m.global_position, 0.8, col, false)
	juice.play_bumper_sfx(0.7)
	juice.haptic(20)
	_update_hud()
	return true


func _pocket_blocked(pi: int) -> bool:
	for bp in _blocked_pockets:
		if int(bp["idx"]) == pi:
			return true
	return false


## Hoyo que más le sirve al rival (el más cercano a sus canicas) para taparlo.
func _best_pocket_to_block(p: int) -> int:
	var best := -1
	var best_score := INF
	for pi in range(pockets.size()):
		if _pocket_blocked(pi):
			continue
		var sc := 0.0
		var any := false
		for b in balls:
			if is_instance_valid(b) and int(ball_owner.get(b.get_instance_id(), -2)) == 1 - p:
				sc += Vector2(b.global_position.x, b.global_position.z).distance_to(pockets[pi])
				any = true
		if any and sc < best_score:
			best_score = sc
			best = pi
	return best


func _trigger_onda(center: Vector3, radius: float = 5.0, word: String = "¡ONDA!") -> void:
	for m in _table_marbles():
		var d := m.global_position - center
		d.y = 0.0
		var dist := d.length()
		if dist < radius and dist > 0.01 and m != shooters[current]:
			m.linear_velocity += d.normalized() * (14.0 * (1.0 - dist / radius) + 4.0)
	juice.spawn_impact_vfx(center, 1.0, TazoDB.get_color("onda"), true)
	camera_rig.add_trauma(0.35, 0.0, Vector3.ZERO)
	juice.trigger_hitstop(0.05)
	juice.spawn_callout(hud, camera.unproject_position(center + Vector3(0, 1.2, 0)), word, TazoDB.get_color("onda"))


func _trigger_terremoto() -> void:
	for b in balls:
		if is_instance_valid(b) and not b.is_eliminated:
			var a := randf() * TAU
			b.linear_velocity += Vector3(cos(a), 0.0, sin(a)) * randf_range(5.0, 10.0)
	camera_rig.add_trauma(0.5, 0.0, Vector3.ZERO)
	juice.haptic(60)
	state = State.MOVING
	_shot_pocketed.clear()
	_shot_hits = 0
	_shot_walls = 0
	_shot_elapsed = 0.0
	# El terremoto se resuelve como un tiro sin tiradora; luego sigue tu turno normal
	_quake_turn = true


var _quake_turn: bool = false
var _ghost_exceptions: Array[Marble] = []


func _spawn_clone(s: Marble, dir: Vector3, speed: float) -> void:
	var c := _spawn_marble(Vector2(s.global_position.x, s.global_position.z) + Vector2(dir.x, dir.z) * 0.05, s.marble_color, s.secondary_color, s.style_id)
	c.add_collision_exception_with(s)
	s.add_collision_exception_with(c)
	c.sphere_mesh.transparency = 0.45
	c.apply_central_impulse(dir * speed * c.mass)
	_clones.append(c)


func _end_shot_effects(p: int) -> void:
	var s := shooters[p]
	_pinball = false
	_hidra_armed = false
	_bomb_armed = false
	_bomb_timer = 0.0
	if _trap_pocket_idx >= 0:
		pockets.remove_at(_trap_pocket_idx)
		_trap_pocket_idx = -1
		arena.set_pockets(pockets, POCKET_R)
	if _portal_turns > 0:
		_portal_turns -= 1
		if _portal_turns == 0:
			_clear_portals()
	if s.ghost_active:
		s.set_ghost(false)
	for b in _ghost_exceptions:
		if is_instance_valid(b):
			s.remove_collision_exception_with(b)
	_ghost_exceptions.clear()
	s.on_owner_turn_finished()
	for c in _clones:
		if is_instance_valid(c):
			c.eliminate(false)
	_clones.clear()
	# Las barricadas del rival se gastan con cada turno suyo
	for bp in _blocked_pockets.duplicate():
		if int(bp["owner"]) != p:
			bp["turns"] = int(bp["turns"]) - 1
			if int(bp["turns"]) <= 0:
				if is_instance_valid(bp["node"]):
					(bp["node"] as Node).queue_free()
				_blocked_pockets.erase(bp)


func _ai_maybe_use_tazo() -> void:
	var s := shooters[current]
	var opts: Array[String] = []
	for id in s.deck:
		var sid := String(id)
		if sid in ["freno", "trueque"]:
			continue
		if s.can_afford_tazo(sid) and s.is_tazo_usable(sid):
			opts.append(sid)
	if opts.is_empty() or randf() > 0.45:
		return
	_activate_tazo(s, opts.pick_random())


# ------------------------------------------------------------------ Reloj de tiro

func _tick_clock(delta: float) -> void:
	if is_dragging and _shot_clock > 1.0:
		_shot_clock = maxf(1.0, _shot_clock - delta * 0.25)
	else:
		_shot_clock -= delta
	var secs := int(ceil(_shot_clock))
	if _shot_clock <= 5.0:
		_clock_label.visible = true
		_clock_label.text = str(maxi(secs, 0))
		_clock_label.add_theme_color_override("font_color", UiKit.CORAL if secs <= 3 else Color.WHITE)
		var sp := camera.unproject_position(shooters[current].global_position + Vector3(0, 1.6, 0))
		_clock_label.position = sp - _clock_label.size * 0.5 - Vector2(0, 30)
	if _shot_clock <= 0.0:
		_clock_label.visible = false
		if is_dragging and not shot_cancelled:
			_end_drag(false)
			return
		is_dragging = false
		aim_visual.clear_aim()
		shooters[current].clear_aim_charge()
		camera_rig.set_aim_tension(0.0)
		_flash_status("¡TIEMPO! PIERDES EL TURNO", UiKit.CORAL)
		shooters[current].on_owner_turn_finished()
		current = 1 - current
		_begin_turn()


# ------------------------------------------------------------------ Suspenso en el borde

var _spinning: int = 0


## Entró despacio: gira rápido alrededor del borde medio segundo y luego cae.
func _rim_spin(m: Marble, pk: Vector2, from: Vector2) -> void:
	_spinning += 1
	m.linear_velocity = Vector3.ZERO
	m.set_deferred("freeze", true)
	m.set_deferred("collision_layer", 0)
	m.set_deferred("collision_mask", 0)
	var start_a := (from - pk).angle()
	var r0 := clampf(from.distance_to(pk), POCKET_R * 0.45, POCKET_R * 0.8)
	var y := m.global_position.y
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(m):
			return
		var a := start_a + t * TAU * 1.6
		var r := lerpf(r0, 0.0, t * t)
		m.global_position = Vector3(pk.x + cos(a) * r, y - t * 0.15, pk.y + sin(a) * r), 0.0, 1.0, 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_spinning -= 1
		if is_instance_valid(m):
			m.eliminate(true))
	juice.play_bounce_sfx(0.3, 1.4, -4.0)


# ------------------------------------------------------------------ Mesa: obstáculos y superficies

var _ice_center: Vector2 = Vector2(999, 999)
var _ice_r: float = 0.0
var _breakables: Dictionary = {}       # instance_id del cuerpo -> {node, hp, mesh}
var _portals: Array[Vector2] = []
var _portal_nodes: Array[Node3D] = []
var _portal_cd: Dictionary = {}        # instance_id de canica -> msec hasta cuando no se teletransporta


func _build_table_props() -> void:
	if not PROPS_ENABLED:
		_clear_portals()
		_breakables.clear()
		_ice_center = Vector2(999, 999)
		arena.set_table_surfaces(Vector2(999, 999), 2.0, Vector2(999, 999), 0.0)
		return
	for n in _portal_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_portal_nodes.clear()
	_portals.clear()
	_breakables.clear()
	_portal_cd.clear()
	var placed: Array[Dictionary] = [{"pos": Vector2.ZERO, "r": 4.4}]
	for pk in pockets:
		placed.append({"pos": pk, "r": POCKET_R + 1.4})
	for h in [Vector2(0.0, arena.half_length - 4.5), Vector2(0.0, -(arena.half_length - 4.5))]:
		placed.append({"pos": h, "r": 2.4})

	# Superficie: lodo, hielo o ninguna
	var mud_c := Vector2(999, 999)
	var mud_r := 2.0
	_ice_center = Vector2(999, 999)
	_ice_r = 2.4
	var roll := randf()
	if roll < 0.3:
		mud_c = _prop_spot(placed, mud_r + 0.4)
		if mud_c.x < 900.0:
			placed.append({"pos": mud_c, "r": mud_r + 0.6})
	elif roll < 0.6:
		_ice_center = _prop_spot(placed, _ice_r + 0.4)
		if _ice_center.x < 900.0:
			placed.append({"pos": _ice_center, "r": _ice_r + 0.6})
	arena.set_table_surfaces(mud_c, mud_r, _ice_center, _ice_r)

	for i in range(randi_range(0, 2)):
		var sp := _prop_spot(placed, 1.4)
		if sp.x < 900.0:
			placed.append({"pos": sp, "r": 1.8})
			arena.spawn_bumper(sp)
	for i in range(randi_range(0, 2)):
		var sp2 := _prop_spot(placed, 1.4)
		if sp2.x < 900.0:
			placed.append({"pos": sp2, "r": 1.8})
			_spawn_breakable(sp2)
	if randf() < 0.5:
		var sp3 := _prop_spot(placed, 2.2)
		if sp3.x < 900.0:
			placed.append({"pos": sp3, "r": 2.4})
			_spawn_rebote_wall(sp3)
	if randf() < 0.35:
		var a := _prop_spot(placed, 1.3)
		if a.x < 900.0:
			placed.append({"pos": a, "r": 1.6})
			var b := _prop_spot(placed, 1.3)
			if b.x < 900.0 and a.distance_to(b) > 8.0:
				placed.append({"pos": b, "r": 1.6})
				_portals = [a, b]
				_portal_nodes.append(_spawn_portal_visual(a, Color(0.62, 0.36, 1.0)))
				_portal_nodes.append(_spawn_portal_visual(b, Color(1.0, 0.55, 0.15)))


func _prop_spot(placed: Array[Dictionary], r: float) -> Vector2:
	var hw := arena.half_width - 2.0 - r * 0.5
	var hl := arena.half_length - 2.4 - r * 0.5
	for _t in range(40):
		var c := Vector2(randf_range(-hw, hw), randf_range(-hl, hl))
		var ok := true
		for p in placed:
			if c.distance_to(p["pos"]) < float(p["r"]) + r:
				ok = false
				break
		if ok:
			return c
	return Vector2(999, 999)


func _spawn_breakable(xz: Vector2) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, 0.0, xz.y)
	body.rotation.y = randf_range(0.0, PI)
	body.set_meta("obstacle_type", "breakable")
	body.collision_layer = Marble.LAYER_SOLID_OBSTACLES
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.7
	pm.friction = 0.0
	body.physics_material_override = pm
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 1.2, 1.5)
	col.shape = box
	col.position.y = 0.5
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 1.0, 1.4)
	mi.mesh = bm
	mi.position.y = 0.5
	mi.material_override = arena.make_prop_material(Color(1.0, 0.78, 0.30))
	body.add_child(mi)
	arena.get_props_container().add_child(body)
	_breakables[body.get_instance_id()] = {"node": body, "hp": 2, "mesh": mi}


func _spawn_rebote_wall(xz: Vector2) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, 0.0, xz.y)
	body.rotation.y = randf_range(0.0, PI)
	body.set_meta("obstacle_type", "rebote")
	body.collision_layer = Marble.LAYER_SOLID_OBSTACLES
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.bounce = 1.0
	pm.friction = 0.0
	body.physics_material_override = pm
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.4, 1.2, 0.55)
	col.shape = box
	col.position.y = 0.5
	body.add_child(col)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.3, 0.8, 0.5)
	mi.mesh = bm
	mi.position.y = 0.4
	mi.material_override = arena.make_prop_material(Color(0.62, 0.36, 1.0))
	body.add_child(mi)
	arena.get_props_container().add_child(body)


func _spawn_portal_visual(xz: Vector2, col: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.75
	tm.outer_radius = 1.05
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mi.material_override = mat
	mi.scale = Vector3(1.0, 0.25, 1.0)
	add_child(mi)
	mi.global_position = Vector3(xz.x, 0.08, xz.y)
	var inner := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.78
	cyl.bottom_radius = 0.78
	cyl.height = 0.02
	inner.mesh = cyl
	var im := StandardMaterial3D.new()
	im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	im.albedo_color = col.darkened(0.55)
	inner.material_override = im
	mi.add_child(inner)
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "rotation:y", TAU, 2.0).from(0.0)
	return mi


func _tick_surfaces_and_portals(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for m in _table_marbles():
		var xz := Vector2(m.global_position.x, m.global_position.z)
		# Hielo: devolvemos casi toda la fricción, la canica se desliza
		if _ice_center.x < 900.0 and xz.distance_to(_ice_center) < _ice_r:
			var v := m.linear_velocity
			if v.length() > 0.3:
				m.linear_velocity += v.normalized() * (Marble.ROLLING_DECEL * 0.85 * delta)
		# Portales: entras por uno y sales por el otro con la misma velocidad
		if _portals.size() == 2 and now >= int(_portal_cd.get(m.get_instance_id(), 0)):
			for i in range(2):
				if xz.distance_to(_portals[i]) < 0.7:
					var out := _portals[1 - i]
					var v2 := m.linear_velocity
					var push := Vector2(v2.x, v2.z).normalized() * 1.0 if v2.length() > 0.1 else Vector2.ZERO
					m.global_position = Vector3(out.x + push.x, m.global_position.y, out.y + push.y)
					_portal_cd[m.get_instance_id()] = now + 700
					juice.spawn_impact_vfx(Vector3(out.x, 0.3, out.y), 0.6, Color(0.62, 0.36, 1.0), false)
					juice.play_bounce_sfx(0.5, 1.6, -3.0)
					break


func _on_prop_hit(m: Marble, body: Node3D, contact_pos: Vector3, speed: float) -> void:
	var t := String(body.get_meta("obstacle_type"))
	match t:
		"rebote":
			m.linear_velocity = (m.linear_velocity * 1.3).limit_length(42.0)
			juice.play_bumper_sfx(clampf(speed / 18.0, 0.3, 1.0))
			juice.spawn_impact_vfx(contact_pos, 0.6, Color(0.62, 0.36, 1.0), false)
			if state == State.MOVING:
				shooters[current].add_adrenaline(3)
		"bumper":
			m.linear_velocity = (m.linear_velocity * (1.45 if _pinball else 1.12)).limit_length(40.0)
			juice.play_bumper_sfx(clampf(speed / 18.0, 0.3, 1.0))
		"breakable":
			if speed < 5.0:
				return
			var info: Dictionary = _breakables.get(body.get_instance_id(), {})
			if info.is_empty():
				return
			info["hp"] = int(info["hp"]) - 1
			var mi: MeshInstance3D = info["mesh"]
			if int(info["hp"]) > 0:
				mi.material_override = arena.make_prop_material(Color(0.85, 0.52, 0.22))
				mi.scale = Vector3(0.92, 0.85, 0.92)
				juice.play_rock_sfx(0.7)
				juice.spawn_onomatopoeia(camera.unproject_position(contact_pos + Vector3(0, 1.0, 0)), "¡CRAC!", UiKit.YELLOW)
			else:
				_breakables.erase(body.get_instance_id())
				juice.spawn_impact_vfx(body.global_position + Vector3(0, 0.5, 0), 1.0, Color(1.0, 0.78, 0.30), true)
				juice.play_rock_sfx(1.0)
				juice.trigger_hitstop(0.05)
				camera_rig.add_trauma(0.25, 0.0, Vector3.ZERO)
				juice.spawn_callout(hud, camera.unproject_position(body.global_position + Vector3(0, 1.2, 0)), "¡ROTO!", UiKit.YELLOW)
				if state == State.MOVING:
					shooters[current].add_adrenaline(12)
				body.queue_free()


# ------------------------------------------------------------------ Tazos nuevos

var _pinball: bool = false
var _hidra_armed: bool = false
var _bomb_armed: bool = false
var _bomb_timer: float = 0.0
var _trap_pocket_idx: int = -1
var _portal_turns: int = 0


func _clear_portals() -> void:
	for n in _portal_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_portal_nodes.clear()
	_portals.clear()


## Portalito: un portal a media mesa y el otro junto al hoyo más cercano a tus canicas. Dura 2 tiros.
func _place_portalito() -> void:
	_clear_portals()
	var best_pk := pockets[0]
	var best_d := INF
	for pk in pockets:
		for b in balls:
			if is_instance_valid(b) and int(ball_owner.get(b.get_instance_id(), -2)) == current:
				var d := Vector2(b.global_position.x, b.global_position.z).distance_to(pk)
				if d < best_d:
					best_d = d
					best_pk = pk
	var toward := (-best_pk).normalized()
	var near := best_pk + toward * (POCKET_R + 1.6)
	var s := shooters[current]
	var mid := Vector2(s.global_position.x, s.global_position.z) * 0.5
	if mid.distance_to(near) < 6.0:
		mid = Vector2(-near.x * 0.5, -near.y * 0.5)
	_portals = [mid, near]
	_portal_nodes.append(_spawn_portal_visual(mid, Color(0.62, 0.36, 1.0)))
	_portal_nodes.append(_spawn_portal_visual(near, Color(1.0, 0.55, 0.15)))
	_portal_turns = 2


func _trap_spot(p: int) -> Vector2:
	var hw := arena.half_width - 1.2
	var hl := arena.half_length - 1.2
	var cands: Array = []
	for b in balls:
		if is_instance_valid(b) and int(ball_owner.get(b.get_instance_id(), -2)) == p:
			cands.append(b)
	cands.shuffle()
	for b in cands:
		var bxz := Vector2(b.global_position.x, b.global_position.z)
		for k in range(8):
			var a := TAU * float(k) / 8.0
			var c := bxz + Vector2(cos(a), sin(a)) * (POCKET_R + 0.9)
			if absf(c.x) > hw or absf(c.y) > hl:
				continue
			var ok := true
			for m in _table_marbles():
				if Vector2(m.global_position.x, m.global_position.z).distance_to(c) < POCKET_R + 0.3:
					ok = false
					break
			for pk in pockets:
				if pk.distance_to(c) < POCKET_R * 3.0:
					ok = false
			if ok:
				return c
	return Vector2(999, 999)


func _open_trap_pocket() -> void:
	var c := _trap_spot(current)
	if c.x > 900.0:
		return
	pockets.append(c)
	_trap_pocket_idx = pockets.size() - 1
	arena.set_pockets(pockets, POCKET_R)
	juice.spawn_impact_vfx(Vector3(c.x, 0.2, c.y), 0.9, TazoDB.get_color("traicionero"), true)


# ------------------------------------------------------------------ Charola de canicas metidas

var _trays: Array[PocketTray] = []


func _build_trays() -> void:
	for t in _trays:
		if is_instance_valid(t):
			t.queue_free()
	_trays.clear()
	for i in range(2):
		var t := PocketTray.new()
		t.color = shooters[i].marble_color
		hud.add_child(t)
		_trays.append(t)
	_place_trays.call_deferred()


func _place_trays() -> void:
	for i in range(_trays.size()):
		if i >= floating_hud._cards.size():
			continue
		var card: Control = floating_hud._cards[i]
		var r := card.get_global_rect()
		var t := _trays[i]
		t.size = Vector2(5 * 26 + 8, 30)
		# debajo de la tarjeta de arriba / encima de la de abajo
		var y := r.end.y + 6.0 if r.position.y < 400.0 else r.position.y - 84.0
		t.global_position = Vector2(r.get_center().x - t.size.x * 0.5, y)


func _update_trays() -> void:
	for i in range(_trays.size()):
		if is_instance_valid(_trays[i]):
			_trays[i].filled = scores[i]
			_trays[i].queue_redraw()


class PocketTray extends Control:
	var color := Color.WHITE
	var filled := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.04, 0.05, 0.12, 0.7)
		bg.set_corner_radius_all(15)
		draw_style_box(bg, Rect2(Vector2.ZERO, size))
		for k in range(5):
			var c := Vector2(17 + k * 26, size.y * 0.5)
			if k < filled:
				draw_circle(c, 10.0, Color(0.04, 0.05, 0.12))
				draw_circle(c, 8.0, color)
				draw_circle(c + Vector2(-2.5, -2.5), 2.6, Color(1, 1, 1, 0.7))
			else:
				draw_arc(c, 8.0, 0.0, TAU, 20, Color(1, 1, 1, 0.35), 2.0, true)
