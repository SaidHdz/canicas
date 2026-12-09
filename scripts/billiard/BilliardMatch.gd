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
const STOP_SPEED := 0.35
const SHOT_MAX_SEC := 9.0
const FOUL_ADRENALINE := 10
const GOLD_COLOR := Color(1.0, 0.80, 0.18)
const OBJECT_STYLE := "cristalina"

@export var max_pull: float = 210.0
@export var deadzone: float = 25.0
@export var force_multiplier: float = 0.2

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


func _ready() -> void:
	modal_restart_button.pressed.connect(start_round)
	modal_menu_button.pressed.connect(_on_menu_pressed)
	resume_button.pressed.connect(_on_resume_pressed)
	pause_restart_button.pressed.connect(start_round)
	pause_menu_button.pressed.connect(_on_menu_pressed)
	floating_hud.pause_pressed.connect(_on_pause_pressed)
	floating_hud.tazo_pressed.connect(func(_i: int) -> void:
		_flash_status("TAZOS EN BILLAR: MUY PRONTO", UiKit.YELLOW))
	_restyle_modals()
	# El pozo del modo Caos no se usa aquí
	hole.visible = false
	hole.set_physics_process(false)
	hole.monitoring = false
	_build_status_label()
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
	_flash_status("EMPIEZA %s" % _name(current), Color.WHITE)
	_begin_turn()


func _spawn_marble(xz: Vector2, col: Color, col2: Color, style: String) -> Marble:
	var m := MARBLE_SCENE.instantiate() as Marble
	marbles_container.add_child(m)
	m.setup(0, "", col, col2, style)
	m.has_shield = false
	m.configure_arena_bounds(arena.half_width, arena.half_length, 0.01, 0.0, Vector2(999, 999), Vector2(999, 999), 1.0)
	m.position = Vector3(xz.x, R, xz.y)
	m.marble_impact.connect(_on_marble_impact)
	return m


func _name(p: int) -> String:
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
		return "TÚ" if p == 0 else "LA IA"
	return "J%d" % (p + 1)


func _begin_turn() -> void:
	state = State.AIMING
	is_dragging = false
	shot_cancelled = true
	aim_visual.clear_aim()
	for i in range(2):
		shooters[i].is_active_turn = (i == current)
	_update_hud()
	if shooters[current].is_bot:
		_plan_ai_shot()


# ------------------------------------------------------------------ Input y apuntado

func _unhandled_input(event: InputEvent) -> void:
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
	camera_rig.release_aim_snap(strength)
	camera_rig.add_trauma(0.15 * strength, 0.0, -dir)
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
	for m in _table_marbles():
		var xz := Vector2(m.global_position.x, m.global_position.z)
		for pk in pockets:
			var d := xz.distance_to(pk)
			if d < POCKET_R * 0.78:
				_pocket(m, pk)
				break
			elif d < POCKET_R * 1.08 and d > 0.001:
				# Labio del hoyo: lo jala tantito hacia adentro
				var to := (pk - xz) / d
				m.linear_velocity += Vector3(to.x, 0.0, to.y) * (7.0 * delta)
	var moving := false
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
	return out


func _on_marble_impact(m: Marble, other: Node, contact_pos: Vector3, speed: float) -> void:
	if state != State.MOVING:
		return
	if other is Marble:
		if m.get_instance_id() < other.get_instance_id():
			_shot_hits += 1
			juice.play_marble_hit(clampf(speed / 20.0, 0.1, 1.0))
			juice.spawn_impact_vfx(contact_pos, clampf(speed / 22.0, 0.1, 1.0), m.marble_color)
			if speed > 14.0:
				juice.trigger_hitstop(0.03)
	else:
		_shot_walls += 1
		juice.play_bounce_sfx(clampf(speed / 20.0, 0.1, 0.8))


func _pocket(m: Marble, pk: Vector2) -> void:
	var entry := {}
	var shooter_idx := shooters.find(m)
	if shooter_idx >= 0:
		entry = {"kind": "shooter", "owner": shooter_idx}
		_shooter_pocketed[shooter_idx] = true
		_hide_shooter(m, pk)
	else:
		var o := int(ball_owner.get(m.get_instance_id(), 0))
		entry = {"kind": "gold" if o == -1 else "ball", "owner": o}
		m.global_position = Vector3(pk.x, m.global_position.y, pk.y)
		m.eliminate(true)
		balls.erase(m)
	_shot_pocketed.append(entry)
	var sp := camera.unproject_position(Vector3(pk.x, 0.6, pk.y))
	juice.spawn_impact_vfx(Vector3(pk.x, 0.2, pk.y), 0.8, m.marble_color, true)
	juice.trigger_hitstop(0.07)
	juice.haptic(25)
	camera_rig.add_trauma(0.18, 0.0, Vector3.ZERO)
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
	scores[p] += own_in
	scores[q] += rival_in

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
	if own_in > 0 and not foul:
		_flash_status("¡OTRA VEZ!" if own_in == 1 else "¡COMBO x%d! OTRA VEZ" % own_in, UiKit.YELLOW)
		_begin_turn()
		return
	if own_shooter_in:
		_flash_status("FALTA: BOLA EN MANO PARA %s" % _name(q), UiKit.CORAL)
	elif rival_in > 0:
		_flash_status("FALTA: PUNTO PARA %s" % _name(q), UiKit.CORAL)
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
		get_tree().create_timer(0.7).timeout.connect(func() -> void:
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
	_ai_wait = randf_range(0.9, 1.5)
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
	floating_hud.update_hud_state(shooters[current], shooters)
	for i in range(2):
		floating_hud.set_card_text(i, "%s  %d" % [_name(i), scores[i]])
	var viewer := shooters[0] if not shooters[0].is_bot else shooters[1]
	floating_hud.update_tazo_bar(viewer, false, "")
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
