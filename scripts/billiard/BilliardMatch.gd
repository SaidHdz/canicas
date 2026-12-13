extends Node3D
class_name BilliardMatch
## Modo principal 1v1: Billar de Canicas.
## - Mesa vertical con 4 o 6 hoyos. Cada jugador tiene una tiradora y 5 canicas de su color.
## - Meter una tuya: +1 punto y repites. Rebotes y varias en un tiro dan Adrenalina.
## - Faltas: meter una rival le da el punto a él y pierdes el turno; meter tu propia tiradora
##   le da Bola en Mano al rival (+Adrenalina).
## - Cuando alguien ya no tiene canicas en la mesa sale la Canica Dorada: quien la meta gana.

enum State { AIMING, PLACING, MOVING, GAME_OVER, INTRO }

const MARBLE_SCENE := preload("res://scenes/Marble.tscn")
const MENU_SCENE_PATH := "res://scenes/menu/Menu.tscn"
const BALLS_PER_PLAYER := 5
const POCKET_R := 1.1
const POCKET_FAST := 17.0     # más rápido que esto, la canica escupe del hoyo si no va al centro
const R := Marble.MARBLE_RADIUS
const STOP_SPEED := 0.6
const RAIL_KEEP := 0.84         # la banda devuelve ~80% de la velocidad (billar real)
const PROPS_ENABLED := false   # obstáculos de mesa apagados por ahora
const TAIL_SPEED := 2.2        # abajo de esto la canica frena rápido (nada de colas eternas)
const TAIL_DECEL := 7.0
const SHOT_MAX_SEC := 9.0
const FOUL_ADRENALINE := 10
const ADR_POCKET := 22      # por cada canica tuya que metes
const ADR_MULTI := 10       # extra si metes 2 o más en un tiro
const ADR_BUMP_CAP := 10    # tope de lo que dan choques (2 c/u) y rebotes (1 c/u)
const GOLD_COLOR := Color(1.0, 0.80, 0.18)
const OBJECT_STYLE := "objeto"   # canica objetivo: lisa, sin skin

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
	MusicPlayer.play("match")
	game_over_modal.visibility_changed.connect(func() -> void:
		if game_over_modal.visible:
			_modals_on_top())
	modal_restart_button.pressed.connect(_on_play_again)
	modal_menu_button.pressed.connect(_on_menu_pressed)
	resume_button.pressed.connect(_on_resume_pressed)
	pause_restart_button.pressed.connect(start_round)
	pause_menu_button.pressed.connect(_on_menu_pressed)
	floating_hud.pause_pressed.connect(_on_pause_pressed)
	floating_hud.tazo_pressed.connect(_on_tazo_pressed)
	_build_emote_button.call_deferred()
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
	# efectos listos desde antes del primer tiro (en el teléfono, lo primero que se dibuja compila
	# su shader y da un tirón): los choques se arman ya y todo se dibuja una vez escondido
	_ensure_impact_fx()
	EffectWarmup.run(self)
	start_round()


func _exit_tree() -> void:
	Arena.tilt_normal = Vector3.UP   # la Mesa Chueca no se queda para la siguiente partida
	Arena.tilt_pivot = Vector2.ZERO
	get_tree().paused = false
	Engine.time_scale = 1.0


# ------------------------------------------------------------------ Partida

func start_round() -> void:
	_reset_round_state()
	_drop_pending = true   # la mesa cae desde arriba antes de acomodar las canicas
	_tuto_reset()

	var hw := arena.half_width
	var hl := arena.half_length
	_build_table(_pick_shape())
	_theme_seed = TUTO_THEME_SEED if _tuto_on else randi()
	arena.apply_table_theme.call_deferred(_theme_seed)
	for p in range(2):
		var ps := _player_setup(p)
		var s := _spawn_marble(_home[p], ps["c1"], ps["c2"], String(ps["style"]))
		s.player_name = String(ps["name"])
		s.player_id = p
		s.is_bot = bool(ps["bot"])
		s.deck = ps["deck"]
		if not s.is_bot:
			s.apply_deck_mods(ps["mods"] if ps.has("mods") else GameConfig.get_deck_mods(s.deck))
		shooters.append(s)
	_fix_team_colors()

	# Cuántas canicas por jugador cambia cada partida (3 a 7), colores revueltos
	balls_per_player = randi_range(3, 7)
	if table_shape == "sarten":
		balls_per_player = randi_range(3, 5)   # solo 2 hoyos: menos canicas para que no se haga eterna
	var owners: Array[int] = []
	for i in range(balls_per_player):
		owners.append(0)
		owners.append(1)
	owners.shuffle()
	var spots := _rack_spots(owners.size())
	if _tuto_on:
		# primera partida: siempre igual (el rombo normal, 3 y 3, los colores siempre en el mismo orden)
		balls_per_player = TUTO_OWNERS.size() / 2
		owners.assign(TUTO_OWNERS)
		spots = _rack_spots(owners.size())
	for k in range(owners.size()):
		var o := owners[k]
		var col: Color = shooters[o].marble_color
		var b := _spawn_marble(spots[k], col, col.lightened(0.4), OBJECT_STYLE)
		b.player_id = o
		balls.append(b)
		ball_owner[b.get_instance_id()] = o

	current = 0 if (_tuto_on or randf() < 0.5) else 1
	_apply_avatars()
	_apply_cone()
	_k4_reset()
	_tomatoes_left = TOMATOES_PER_MATCH
	_ai_tomato_used = false
	_update_hud()
	_build_trays()
	_toss_in(balls.duplicate(), tr("EMPIEZA %s") % _name(current))
	if not _tuto_on:
		_spawn_random_specials()


var _theme_seed := 0


## Nombre, skin, colores, mazo y si es IA de cada lugar (la partida en red lo cambia).
func _player_setup(p: int) -> Dictionary:
	var cfg := GameConfig.get_player_config(p)
	var sty := String(cfg.get("style_id", "trebol"))
	var bot := GameConfig.is_slot_ai(p)
	if bot and not _tuto_on and randf() < 0.4:
		# De vez en cuando la IA trae skin
		sty = String((GameConfig.MARBLE_STYLES.pick_random() as Dictionary)["id"])
	return {
		"name": String(cfg.get("name", "J%d" % (p + 1))),
		"style": sty,
		"c1": cfg.get("primary_color", Color.RED),
		"c2": cfg.get("secondary_color", Color.ORANGE),
		"bot": bot,
		"deck": TazoDB.random_deck() if bot else GameConfig.get_player_deck(p),
	}


## Colores de equipo que se distingan bien (las canicas objetivo usan el color de su dueño)
func _fix_team_colors() -> void:
	var c0: Color = shooters[0].marble_color
	var c1: Color = shooters[1].marble_color
	var hue_gap := absf(c0.h - c1.h)
	hue_gap = minf(hue_gap, 1.0 - hue_gap)
	if hue_gap < 0.18:
		var alt := Color(0.95, 0.22, 0.26) if absf(c0.h - 0.0) > 0.12 and absf(c0.h - 1.0) > 0.12 else Color(0.16, 0.48, 0.96)
		shooters[1].apply_style(shooters[1].style_id, alt, alt.lightened(0.4))


## Limpia todo lo de la partida anterior (mesa, canicas, Tazos armados, modales).
func _reset_round_state() -> void:
	_botellazo_used = [false, false]
	_rayo_uses = [0, 0]
	_reset_new_stuff()
	_bonus_turn_p = -1
	_clear_slip()
	# lo que quedó colgado de la partida anterior (volado a medias, bola en mano, joystick)
	if _active_coin and is_instance_valid(_active_coin):
		_active_coin.queue_free()
	_active_coin = null
	_place_drag = false
	_show_place_hint(false)
	if _stick:
		_stick.stop()
	if _status_tween and _status_tween.is_valid():
		_status_tween.kill()
	_status.visible = false
	get_tree().paused = false
	pause_modal.visible = false
	game_over_modal.visible = false
	juice.reset_state()
	camera_rig.reset_hybrid_state()
	aim_visual.clear_aim()
	is_dragging = false
	_ai_pending = false
	scores = [0, 0]
	_shown_scores = [0, 0]
	_shooter_pocketed = [false, false]
	_skip_next = [false, false]
	_stunned = -1
	_pinball = false
	_hidra_armed = false
	_bomb_armed = false
	_bomb_timer = 0.0
	_trap_pocket_idx = -1
	_portal_turns = 0
	_puas_owner = -1
	_specials.clear()
	_gum_stuck.clear()
	_sniper = false
	_smoke_armed = false
	_clear_smoke()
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
	_dice_rolling = false


func _spawn_marble(xz: Vector2, col: Color, col2: Color, style: String) -> Marble:
	var m := MARBLE_SCENE.instantiate() as Marble
	marbles_container.add_child(m)
	# Las canicas objetivo son lisas; la tiradora lleva la skin del jugador
	m.flat_look = 0 if style == OBJECT_STYLE else -1
	if style != OBJECT_STYLE:
		# La tiradora se distingue: más grandecita y con su skin
		m.sphere_mesh.scale = Vector3.ONE * 1.14
	m.setup(0, "", col, col2, style)
	m.has_shield = false
	m.linear_damp = 0.3
	if m.ribbon:
		# Rastro delgado blanco que se desvanece (estilo rayón de velocidad)
		m.ribbon.min_speed = 4.0
		m.ribbon.sample_interval = 0.05      # ~2x más larga que antes
		m.ribbon.trail_color = Color(1, 1, 1, 0.85)
		m.ribbon._mat.set_shader_parameter("base_width", 0.34)
		m.ribbon._mat.set_shader_parameter("fade_tail", true)
	m.configure_arena_bounds(arena.half_width, arena.half_length, 0.01, 0.0, Vector2(999, 999), arena.mud_center, arena.mud_radius)
	m.position = Vector3(xz.x, R, xz.y)
	m.marble_impact.connect(_on_marble_impact)
	return m


var _rival_avatar := ""


## Tu foto de perfil y una al azar (distinta) para el rival.
func _apply_avatars() -> void:
	# contra la IA siempre hay un rival con nombre y foto (aunque no se haya pasado por la búsqueda)
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI and _wants_coin_flip() and GameConfig.bot_rival.is_empty():
		GameConfig.new_bot_rival()
	if _rival_avatar == "" and not GameConfig.bot_rival.is_empty():
		_rival_avatar = String(GameConfig.bot_rival.get("avatar", ""))
	if _rival_avatar == "":
		var pool: Array = GameConfig.AVATARS.duplicate()
		pool.erase(GameConfig.avatar_id)
		_rival_avatar = String(pool.pick_random())
	floating_hud.set_avatar(0, GameConfig.avatar_tex(GameConfig.avatar_id))
	# en los modos de un jugador la tarjeta de arriba es el nivel/tiempo, sin rival
	floating_hud.set_avatar(1, GameConfig.avatar_tex(_rival_avatar) if _wants_coin_flip() else null)


func _name(p: int) -> String:
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
		if p == 0:
			var dn := GameConfig.display_name()
			return tr(dn) if dn == "TÚ" else dn   # el nombre que escribió el jugador no se traduce
		return GameConfig.ai_rival_name()
	return tr("J%d") % (p + 1)


func _begin_turn() -> void:
	if _stunned == current:
		_stunned = -1   # ya le toca otra vez: se le quita el mareo
	if _place_hint and is_instance_valid(_place_hint) and _place_hint.visible:
		_show_place_hint(false)
	if floating_hud._tazo_bar and not floating_hud._tazo_bar.refresher.is_valid():
		floating_hud._tazo_bar.refresher = _update_hud
	_tick_blink()
	_maybe_smoke()
	_new_stuff_begin_turn()
	_stove_new_turn()
	_sarten_new_turn()
	_clock_tick()
	state = State.AIMING
	_hole_picking = false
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
	if _tuto_on:
		_tuto_on_turn()
	if _cone_announce:
		_cone_announce = false
		_cone_callout()
	if shooters[current].is_bot:
		_ai_maybe_use_tazo()
		_plan_ai_shot()


# ------------------------------------------------------------------ Input y apuntado

func _unhandled_input(event: InputEvent) -> void:
	# Chanfle: mientras rueda, el dedo a un lado la curva
	if state == State.MOVING and _chanfle_on and _is_local(current) \
			and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		_chanfle_input(event)
		return
	# Freno de Mano: tocar mientras tu tiradora rueda la clava en seco
	if state == State.MOVING and event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		if _is_local(current):
			_try_hand_brake()
		return
	if _hole_picking and state == State.AIMING and _is_local(current):
		if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			if not _on_controls((event as InputEventScreenTouch).position):
				_try_hole((event as InputEventScreenTouch).position)
			get_viewport().set_input_as_handled()
		return
	if _relevo_picking and state == State.AIMING and _is_local(current):
		if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			_try_relevo((event as InputEventScreenTouch).position)
			get_viewport().set_input_as_handled()
		return
	if state == State.PLACING and _is_local(current):
		# Arrastra para ver dónde cabe (verde/rojo) y suelta para acomodarla
		if event is InputEventScreenTouch:
			var t := event as InputEventScreenTouch
			if t.pressed:
				if _on_controls(t.position):
					return
				_place_drag = true
				_update_place_hint(t.position)
			elif _place_drag:
				_place_drag = false
				if _place_hint:
					_place_hint.dragging = false
				_try_place_ball_in_hand(t.position)
		elif event is InputEventScreenDrag and _place_drag:
			_update_place_hint((event as InputEventScreenDrag).position)
		return
	if state != State.AIMING or not _is_local(current) or game_over_modal.visible or _dice_rolling:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if not is_dragging and _on_controls(touch.position):
				return
			if not is_dragging:
				is_dragging = true
				_active_touch_index = touch.index
				drag_start = touch.position
				drag_current = touch.position
				pull_vector = Vector2.ZERO
				shot_cancelled = true
				_pull_history.clear()
				_aim_stick().start(touch.position, max_pull, deadzone)
		elif touch.index == _active_touch_index:
			_end_drag(touch.canceled)
	elif event is InputEventScreenDrag and is_dragging:
		var drag := event as InputEventScreenDrag
		if drag.index == _active_touch_index:
			drag_current = drag.position
			if _stick:
				_stick.move(drag.position)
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
	if _stick:
		_stick.stop()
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
	juice.haptic(14)   # golpecito en la mano al soltar: el tiro se siente al instante
	_launch(dir * pull_vector.length() * force_multiplier * s.shot_power_mult)


var _stick: AimStick = null


func _aim_stick() -> AimStick:
	if _stick == null or not is_instance_valid(_stick):
		_stick = AimStick.new()
		hud.add_child(_stick)
		hud.move_child(_stick, 0)   # debajo del resto del HUD
	return _stick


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
		if _guide:
			_guide.hide_guide()
		s.clear_aim_charge()
		camera_rig.set_aim_tension(0.0)
		return
	var dir := _pull_to_world_dir(pull_vector)
	var strength := clampf(pull_vector.length() / max_pull, 0.0, 1.0)
	s.set_aim_charge(dir, strength)
	camera_rig.set_aim_pull(strength, dir, s.global_position)
	if pull_vector.length() < deadzone:
		_guide.hide_guide()
		return
	_update_guide(s, Vector2(dir.x, dir.z).normalized(), strength)


# ------------------------------------------------------------------ Visor de tiro (trayectoria real)

var _guide: AimGuide = null
var _wall_segs: Array = []   # [a: Vector2, b: Vector2, n_hacia_adentro: Vector2]


func _set_rect_walls() -> void:
	var hw := arena.half_width
	var hl := arena.half_length
	var c := [Vector2(-hw, -hl), Vector2(hw, -hl), Vector2(hw, hl), Vector2(-hw, hl)]
	_set_poly_walls(c)


## Paredes a partir de un polígono en sentido horario o antihorario (normales hacia el centro).
func _set_poly_walls(poly: Array) -> void:
	_wall_segs.clear()
	var ctr := Vector2.ZERO
	for p in poly:
		ctr += p
	ctr /= float(poly.size())
	for i in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var n := Vector2(-(b - a).y, (b - a).x).normalized()
		if n.dot(ctr - (a + b) * 0.5) < 0.0:
			n = -n
		_wall_segs.append([a, b, n])


## Primer choque de una canica de radio R que sale de `o` en dirección `d`.
## Devuelve {t, kind: "ball"/"wall"/"none", ball, normal}
func _cast(o: Vector2, d: Vector2, ignore: Marble, max_t: float = 80.0) -> Dictionary:
	var best := {"t": max_t, "kind": "none"}
	for m in _table_marbles():
		if m == ignore:
			continue
		var c := Vector2(m.global_position.x, m.global_position.z)
		var oc := o - c
		var b := oc.dot(d)
		var cc := oc.length_squared() - (2.0 * R) * (2.0 * R)
		var disc := b * b - cc
		if disc < 0.0:
			continue
		var t := -b - sqrt(disc)
		if t > 0.001 and t < float(best["t"]):
			best = {"t": t, "kind": "ball", "ball": m}
	for ob in _round_obs:
		var oc2: Vector2 = o - (ob["c"] as Vector2)
		var rad: float = float(ob["r"]) + R
		var b2 := oc2.dot(d)
		var disc2 := b2 * b2 - (oc2.length_squared() - rad * rad)
		if disc2 >= 0.0:
			var t2 := -b2 - sqrt(disc2)
			if t2 > 0.001 and t2 < float(best["t"]):
				var hitp := o + d * t2
				best = {"t": t2, "kind": "wall", "normal": (hitp - (ob["c"] as Vector2)).normalized()}
	for seg in _wall_segs:
		var a: Vector2 = seg[0] + seg[2] * R
		var bb: Vector2 = seg[1] + seg[2] * R
		var n: Vector2 = seg[2]
		var den := d.dot(n)
		if den >= -0.0001:
			continue
		var t := (a - o).dot(n) / den
		if t <= 0.001 or t >= float(best["t"]):
			continue
		var hit := o + d * t
		var ab := bb - a
		var u := (hit - a).dot(ab) / ab.length_squared()
		if u < -0.05 or u > 1.05:
			continue
		best = {"t": t, "kind": "wall", "normal": n}
	return best


func _update_guide(s: Marble, d: Vector2, strength: float) -> void:
	d = _crooked_guide_dir(d)   # Mira Chueca: la guía miente unos grados
	if _guide == null:
		_guide = AimGuide.new()
		aim_visual.get_parent().add_child(_guide)
	var o := Vector2(s.global_position.x, s.global_position.z)
	var segs: Array = []   # pares de puntos en pantalla
	var ghost := Vector2.INF
	var tgt_line: Array = []
	var defl_line: Array = []
	var bounces := 0
	var cur := o
	var dir := d
	var reach := lerpf(10.0, 40.0, strength)
	var max_b := 1
	if _sniper:
		reach = 140.0
		max_b = 3
	var blind := _smoke_on and current == _smoke_for
	if blind:
		# a ciegas: la guía apenas asoma
		reach = minf(reach, 4.0)
		max_b = 0
	while reach > 0.0 and bounces <= max_b:
		var h := _cast(cur, dir, s, reach)
		var t: float = h["t"]
		var end := cur + dir * t
		segs.append([_scr(cur), _scr(end)])
		reach -= t
		if h["kind"] == "ball" and blind:
			break
		if h["kind"] == "ball":
			ghost = end
			var bc := Vector2((h["ball"] as Marble).global_position.x, (h["ball"] as Marble).global_position.z)
			var nrm := (bc - end).normalized()
			var cut := clampf(dir.dot(nrm), 0.0, 1.0)
			tgt_line = [_scr(bc), _scr(bc + nrm * lerpf(1.5, 6.0, strength) * cut)]
			var tang := dir - nrm * dir.dot(nrm)
			if tang.length() > 0.05:
				defl_line = [_scr(end), _scr(end + tang.normalized() * lerpf(1.0, 3.5, strength) * (1.0 - cut))]
			break
		elif h["kind"] == "wall":
			var n: Vector2 = h["normal"]
			dir = dir - 2.0 * dir.dot(n) * n
			cur = end
			bounces += 1
		else:
			break
	var ghost_scr := _scr(ghost) if ghost != Vector2.INF else Vector2.INF
	var r_px := (_scr(o + Vector2(R, 0)) - _scr(o)).length()
	_guide.show_guide(segs, ghost_scr, r_px, tgt_line, defl_line, _scr(o), strength)


func _scr(p: Vector2) -> Vector2:
	return camera.unproject_position(Vector3(p.x, R * 0.5, p.y))


class AimGuide extends Node2D:
	var segs: Array = []
	var ghost := Vector2.INF
	var r_px := 10.0
	var tgt: Array = []
	var defl: Array = []
	var origin := Vector2.ZERO
	var strength := 0.0
	var on := false

	func show_guide(p_segs: Array, p_ghost: Vector2, p_r: float, p_tgt: Array, p_defl: Array, p_origin: Vector2, p_str: float) -> void:
		segs = p_segs; ghost = p_ghost; r_px = p_r; tgt = p_tgt; defl = p_defl; origin = p_origin; strength = p_str
		on = true
		queue_redraw()

	func hide_guide() -> void:
		on = false
		queue_redraw()

	func _draw() -> void:
		if not on:
			return
		var white := Color(1, 1, 1, 0.92)
		var shade := Color(0, 0, 0, 0.25)
		for i in range(segs.size()):
			var a: Vector2 = segs[i][0]
			var b: Vector2 = segs[i][1]
			if i == 0:
				draw_line(a + Vector2(0, 2), b + Vector2(0, 2), shade, 4.0, true)
				draw_line(a, b, white, 3.0, true)
			else:
				# después del rebote: punteada
				var L := a.distance_to(b)
				var dd := (b - a) / maxf(L, 0.001)
				var k := 0.0
				while k < L:
					draw_line(a + dd * k, a + dd * minf(k + 10.0, L), Color(1, 1, 1, 0.7), 2.5, true)
					k += 18.0
		if ghost != Vector2.INF:
			draw_arc(ghost, r_px, 0.0, TAU, 28, Color(0, 0, 0, 0.3), 5.0, true)
			draw_arc(ghost, r_px, 0.0, TAU, 28, white, 2.5, true)
		if tgt.size() == 2:
			draw_line(tgt[0], tgt[1], Color(1.0, 0.9, 0.35, 0.95), 3.0, true)
		if defl.size() == 2:
			draw_line(defl[0], defl[1], Color(1, 1, 1, 0.5), 2.0, true)
		# anillo de fuerza alrededor de la tiradora
		var col := Color.WHITE.lerp(Color(1.0, 0.35, 0.2), strength)
		draw_arc(origin, r_px * 2.0, -PI * 0.5, -PI * 0.5 + TAU * strength, 32, Color(0, 0, 0, 0.35), 7.0, true)
		draw_arc(origin, r_px * 2.0, -PI * 0.5, -PI * 0.5 + TAU * strength, 32, col, 4.0, true)


func _guide_points(from: Vector3, dir: Vector3, length: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a := from + dir * (R * 0.85)
	for i in range(8):
		var p3 := a + dir * (length * float(i) / 7.0)
		if not camera.is_position_behind(p3):
			pts.append(camera.unproject_position(p3))
	return pts


## Freno de Mano: clava la tiradora en seco (si lo tiene armado).
func _try_hand_brake() -> bool:
	var sm := shooters[current]
	if not sm.brake_armed or not sm.use_hand_brake():
		return false
	_brake_fx(sm)
	return true


func _brake_fx(sm: Marble) -> void:
	juice.spawn_dust_puff(sm.global_position, Vector3.ZERO, 1.0)
	juice.haptic(40)
	juice.spawn_callout(hud, camera.unproject_position(sm.global_position + Vector3(0, 1.2, 0)), "¡FRENO!", TazoDB.get_color("freno"))
	_update_hud()


## Efecto de disparo del que tira ahora (las estelas de salida salen también contra la IA).
func _shot_trail_fx() -> String:
	return GameConfig.shot_fx if not shooters[current].is_bot else ""


func _launch(vel: Vector3) -> void:
	if _tuto_on:
		_tuto_on_shot()
	_k4_begin()
	var s := shooters[current]
	s.is_active_turn = false
	s.clear_aim_charge()
	var dir := vel.normalized() if vel.length_squared() > 0.001 else Vector3.FORWARD
	var speed := vel.length()
	var strength := clampf(speed / (max_pull * force_multiplier), 0.1, 1.0)
	# velocidad directa: el impulso tardaba 2 cuadros de física en aplicarse (se sentía lag al soltar)
	s.sleeping = false
	s.linear_velocity = dir * speed
	s.play_launch_squash(dir, strength)
	if strength >= 0.7:
		s.play_elastic_squash(clampf((strength - 0.55) / 0.45, 0.4, 1.0))
		s.boost_trail(0.35)
	juice.spawn_launch_burst(s.global_position, dir, strength)
	ShotTrail.spawn(self, s, _shot_trail_fx(), dir)
	_first_contact_done = false
	_rayo_hit = false
	if _guide:
		_guide.hide_guide()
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
	_ruleta_done = false
	_shot_hits = 0
	_shot_walls = 0
	_shot_elapsed = 0.0
	state = State.MOVING
	_update_hud()


# ------------------------------------------------------------------ Física del tiro

var _tazo_refresh_t := 0.0


func _process(delta: float) -> void:
	_tick_new_visuals(delta)
	if _stick and _stick._on and not is_dragging:
		_stick.stop()   # por si algo cortó el apuntado (cambio de turno, Tazo, etc.)
	# Mientras apuntas, los Tazos se re-evalúan seguido (por si una animación dejó el estado viejo)
	if state == State.AIMING:
		_tazo_refresh_t -= delta
		if _tazo_refresh_t <= 0.0:
			_tazo_refresh_t = 0.25
			var v := _tazo_viewer()
			floating_hud.update_tazo_bar(v, _can_use_tazo(v), _used_tazo_id)
	if _guide and _guide.on and not is_dragging and not _ai_pending:
		_guide.hide_guide()
	if state == State.AIMING or state == State.MOVING:
		camera_rig.set_follow_target(shooters[current].global_position if not _shooter_pocketed[current] else Vector3.ZERO)
	if state == State.AIMING and not shooters[current].is_bot and not game_over_modal.visible and not _tuto_on:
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
			_update_guide(s, Vector2(d.x, d.z).normalized(), cur)
		if _ai_timer >= _ai_wait:
			_ai_pending = false
			aim_visual.clear_aim()
			_launch(_ai_vel)


func _physics_process(delta: float) -> void:
	if state != State.MOVING:
		return
	_k4_record()
	_shot_elapsed += delta
	if _sarten_on:
		_sarten_physics(delta)
	if _bomb_timer > 0.0:
		_bomb_timer -= delta
		if _bomb_timer <= 0.0:
			var bs := shooters[current]
			if not bs.is_eliminated:
				_bomb_boom(bs.global_position, 7.0, "¡BUM!")
	if not _pending_swap.is_empty():
		var a: Marble = _pending_swap[0]
		var b: Marble = _pending_swap[1]
		_pending_swap.clear()
		if is_instance_valid(a) and is_instance_valid(b) and not a.is_eliminated and not b.is_eliminated:
			_do_trueque(a, b)
	_tick_surfaces_and_portals(delta)
	_tick_extras(delta)
	_tick_new_stuff(delta)
	_tick_slip(delta)
	_enforce_round_obs()
	_tick_table_gimmicks(delta)
	_tick_paint()
	_tick_dice(delta)
	# Final rápido: la canica corre mucho pero se planta en seco al final
	for tm in _table_marbles():
		var sp := tm.linear_velocity.length()
		if sp > 0.0 and sp < TAIL_SPEED:
			tm.linear_velocity = tm.linear_velocity.move_toward(Vector3.ZERO, TAIL_DECEL * delta)
	var magnet := shooters[current].magnet_active
	for m in _table_marbles():
		if m.freeze:
			continue
		var xz := Vector2(m.global_position.x, m.global_position.z)
		var o := int(ball_owner.get(m.get_instance_id(), -2))
		var lip := POCKET_R * 0.95
		var pull := 3.5 if m.linear_velocity.length() < 8.0 else 0.0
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
			var spd := m.linear_velocity.length()
			var pr := POCKET_R * _pocket_r_mult(pi)   # Hoyo Tímido: más chico
			# a toda velocidad avanza casi un hoyo por paso: se revisa todo el tramo, no solo el punto
			var step := Vector2(m.linear_velocity.x, m.linear_velocity.z) * delta
			var dseg := pk.distance_to(Geometry2D.get_closest_point_to_segment(pk, xz, xz + step)) if spd > POCKET_FAST else d
			if minf(d, dseg) < pr * 0.62:
				if m == _fly_ball:
					# con mosca no entra: rebota del labio (hasta que una tiradora le pegue)
					var outd := (xz - pk).normalized() if d > 0.01 else Vector2(0, 1)
					var sp2 := maxf(spd * 0.6, 4.0)
					m.linear_velocity = Vector3(outd.x * sp2, 0.0, outd.y * sp2)
					m.global_position = Vector3(pk.x + outd.x * pr * 0.75, m.global_position.y, pk.y + outd.y * pr * 0.75)
					if _rattle_ok(m):
						_rattle_fx(m, Vector3(xz.x, 0.3, xz.y))
					break
				# ESCUPIDA: solo si llega MUY fuerte y DE LADO. Lo que cuenta es qué tan lejos del
				# centro del hoyo pasa su línea (b): si va al centro entra aunque vaya volando; entre
				# más fuerte, más al centro hay que pegarle.
				var v2 := Vector2(m.linear_velocity.x, m.linear_velocity.z)
				var b := absf(v2.normalized().cross(pk - xz)) if spd > 0.01 else 0.0
				if spd < POCKET_FAST or b <= _spit_margin(spd) * _pocket_r_mult(pi):
					_pocket(m, pk)
					if pi == _upper_pk:
						_upper_bonus.call_deferred(m)
				elif _rattle_ok(m):
					# le da la vuelta al labio y sigue casi por donde iba, desviada hacia afuera
					# (nada de rebotar para atrás): más desvío entre más pegue en el labio
					var lip_t := clampf((b - _spit_margin(spd)) / maxf(pr * 0.62 - _spit_margin(spd), 0.01), 0.0, 1.0)
					var ang := deg_to_rad(lerpf(38.0, 14.0, lip_t))
					var side := signf(v2.cross(pk - xz))
					v2 = v2.rotated(-side * ang) * 0.7
					m.linear_velocity = Vector3(v2.x, 0.0, v2.y)
					_rattle_fx(m, Vector3(xz.x, 0.3, xz.y))
				break
			elif d < lip * _pocket_r_mult(pi) and d > 0.001 and m != _fly_ball:
				# Labio del hoyo: lo jala tantito hacia adentro (con Imán, mucho más)
				var to := (pk - xz) / d
				m.linear_velocity += Vector3(to.x, 0.0, to.y) * (pull * delta)
	var moving := _spinning > 0 or _bomb_timer > 0.0   # la Bomba de Tiempo explota aunque todo ya se haya parado
	for m in _table_marbles():
		if m.linear_velocity.length() > STOP_SPEED:
			moving = true
			break
	if _shot_elapsed > SHOT_MAX_SEC:
		for m in _table_marbles():
			m.linear_velocity = Vector3.ZERO
		moving = false
	if _ruleta_busy:
		return   # la ruleta está girando: el tiro se cierra cuando cae
	if not moving and _shot_elapsed > 0.35:
		for m in _table_marbles():
			m.linear_velocity = Vector3.ZERO
		if _ruleta_check():
			return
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
	if other is Marble:
		if _specials.has(m.get_instance_id()):
			_special_hit(m, other as Marble, speed)
		elif _specials.has((other as Marble).get_instance_id()):
			_special_hit(other as Marble, m, speed)
	var s := shooters[current]
	if (m == s or other == s) and other is Marble:
		var tgt: Marble = (other as Marble) if m == s else m
		var o := int(ball_owner.get(tgt.get_instance_id(), -2))
		if s.has_lightning and o == 1 - current:
			if not _rayo_hit and _is_authority():
				_rayo_hit_fx(tgt)   # le cae el rayo a la canica rival que golpeaste
			_rayo_hit = true
		if _glue_armed and o == 1 - current and _is_authority():
			_glue_armed = false
			_apply_glue(tgt)
		if _fly_ball and tgt == _fly_ball and _is_authority():
			_shoo_fly()
		if not _first_contact_done:
			_first_contact_done = true
			if s.trueque_armed:
				s.trueque_armed = false
				_pending_swap = [s, tgt]
	if _petardo_armed and (m == s or other == s) and state == State.MOVING:
		_petardo_armed = false
		_trigger_onda(contact_pos, 3.6, "¡PUM!")
		juice.trigger_hitstop(0.08, true)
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
			# Squash & stretch: ambas se aplastan en la dirección del golpe
			var om := other as Marble
			_hit_dust(contact_pos, clampf(speed / 22.0, 0.1, 1.0), m, om)
			var n := (om.global_position - m.global_position)
			n.y = 0.0
			if speed > 9.0:
				m.play_elastic_squash(clampf(speed / 24.0, 0.3, 1.0))
				om.play_elastic_squash(clampf(speed / 24.0, 0.3, 1.0))
			# Hit-stop progresivo y exagerado: medio = 0.05 s, fuerte = 0.09 s con destello
			if speed > 24.0:
				juice.trigger_hitstop(0.09, true)
				juice.haptic(45)
				camera_rig.shake_tier(CameraRig.ShakeTier.MEDIUM, Vector3(n.x, 0, n.z))
				m.hit_flash_white(0.08)
				om.hit_flash_white(0.08)
				camera_rig.add_trauma(0.32, 0.8, n.normalized())
			elif speed > 13.0:
				juice.trigger_hitstop(0.05)
				juice.haptic(22)
				m.hit_flash_white(0.05)
				om.hit_flash_white(0.05)
				camera_rig.add_trauma(clampf(speed / 60.0, 0.1, 0.25), 0.0, n.normalized())
			if _shot_hits >= 3 and _shot_hits % 2 == 1:
				juice.spawn_onomatopoeia(camera.unproject_position(contact_pos + Vector3(0, 1.0, 0)), "x%d" % _shot_hits, UiKit.YELLOW)
	else:
		_shot_walls += 1
		# La banda absorbe algo de energía (antes devolvía ~95%: se sentía pinball)
		if not ((other is Node3D) and (other as Node3D).has_meta("obstacle_type")):
			m.linear_velocity *= RAIL_KEEP
		juice.play_bounce_sfx(clampf(speed / 20.0, 0.1, 0.8), 0.9)
		arena.hit_rail(contact_pos, speed / 30.0)
		if speed > 18.0:
			juice.trigger_hitstop(0.04)
			juice.haptic(18)
			camera_rig.shake_tier(CameraRig.ShakeTier.SMALL, -m.linear_velocity)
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
	var slow := m.vis_vel().length() < 7.0
	var spin_from := Vector2(m.global_position.x, m.global_position.z)
	if shooter_idx >= 0:
		entry = {"kind": "shooter", "owner": shooter_idx}
		_shooter_pocketed[shooter_idx] = true
		_hide_shooter(m, pk)
	else:
		var o := int(ball_owner.get(m.get_instance_id(), 0))
		entry = {"kind": "gold" if o == -1 else "ball", "owner": o}
		if _specials.has(m.get_instance_id()):
			entry = {"kind": "special", "owner": -3, "type": String(_specials[m.get_instance_id()]["type"])}
			_drop_special(m)
		balls.erase(m)
		if slow:
			_rim_spin(m, pk, spin_from)
		else:
			_sink_into(m, pk)
	_shot_pocketed.append(entry)
	var delay := 0.35 if (slow and shooter_idx < 0) else 0.0
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	_pocket_fx(m, pk, entry)
	if not _try_festejo(pk, entry):
		_fly_to_tray(pk, entry)
	if String(entry["kind"]) == "ball":
		var ow := int(entry["owner"])
		var col := UiKit.YELLOW if ow == current else UiKit.CORAL
		_float_number(camera.unproject_position(Vector3(pk.x, 0.5, pk.y)), "+1", col, 70, _card_center(ow), func() -> void:
			_shown_scores[ow] += 1
			_update_hud()
			_pop_card(ow))


## Remate del hoyo: pop grave, columna de chispas, destello, hit-stop y letrero.
func _pocket_fx(m: Marble, pk: Vector2, entry: Dictionary) -> void:
	var fx_col: Color = m.marble_color if is_instance_valid(m) else Color.WHITE
	var sp := camera.unproject_position(Vector3(pk.x, 0.6, pk.y))
	for i in range(0 if entry["kind"] == "shooter" else 4):   # tu tiradora al hoyo: sin chispas
		juice.spawn_impact_vfx(Vector3(pk.x, 0.2 + float(i) * 0.7, pk.y), 0.9 - float(i) * 0.15, fx_col if i % 2 == 0 else UiKit.YELLOW, i == 0)
	juice.play_pocket_pop()
	juice.trigger_hitstop(0.1, true)
	juice.haptic(30)
	camera_rig.add_trauma(0.22, 0.6, Vector3.ZERO)
	var txt := "¡AL HOYO!"
	var col := Color.WHITE
	if entry["kind"] == "gold":
		txt = "¡DORADA!"
		col = GOLD_COLOR
	elif entry["kind"] == "special":
		txt = "¡BOMBA AL HOYO! +50" if String(entry["type"]) == "bomba" else tr("¡FUERA %s!") % tr(String(SPECIAL_NAMES.get(String(entry["type"]), ""))).to_upper()
		col = UiKit.PURPLE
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
			txt = tr("¡COMBO x%d!") % n_own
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
	m.set_meta("hide_tw", tw)
	tw.tween_property(m, "global_position", Vector3(pk.x, m.global_position.y, pk.y), 0.12).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m.visual, "scale", Vector3.ONE * 0.8, 0.12)
	tw.tween_property(m.visual, "position:y", -0.8, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(m.visual, "scale", Vector3.ONE * 0.05, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: m.visible = false)


func _respawn_shooter(p: int, xz: Vector2) -> void:
	var m := shooters[p]
	_shooter_pocketed[p] = false
	# Si cayó justo al final del tiro, la animación de hundirse y los cambios diferidos de
	# _hide_shooter seguían pendientes: la regresaban al hoyo y la dejaban congelada sin colisión.
	if m.has_meta("hide_tw"):
		var tw: Tween = m.get_meta("hide_tw")
		if tw and tw.is_valid():
			tw.kill()
		m.remove_meta("hide_tw")
	m.set_deferred("freeze", false)
	m.set_deferred("collision_layer", Marble.LAYER_MAIN)
	m.set_deferred("collision_mask", m.get_ground_collision_mask())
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
	_slip_shot_done()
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
			elif String(e["kind"]) == "shooter":
				# sin falta: la tiradora que se cayó (sacudida, terremoto) vuelve a su lugar
				var so := int(e["owner"])
				_respawn_shooter(so, _free_spot_near(_home[so]))
		if gold_fell:
			_gold_result(p, false)
			return
		_maybe_spawn_gold()
		state = State.AIMING
		_shot_clock = SHOT_CLOCK_SEC
		shooters[p].is_active_turn = true
		_update_hud()
		if shooters[p].is_bot:
			_plan_ai_shot()
		return
	var bonus := _bonus_turn_p == p
	_bonus_turn_p = -1          # solo vale para el primer tiro de la partida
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
			"special":
				if String(e["type"]) == "bomba":
					shooters[p].add_adrenaline(50)
					_fly_adrenaline(shooters[p], 50)
	_ai_react(p, own_in, rival_in, own_shooter_in)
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
	_k4_eval(p, own_in, own_shooter_in)

	# Adrenalina: lo que más da es METER (ADR_POCKET cada una, +ADR_MULTI si metes 2 o más en el
	# mismo tiro); choques y rebotes dan poquito y con tope, para que tirar al montón no convenga.
	var adr := mini(_shot_hits * 2 + _shot_walls, ADR_BUMP_CAP) + own_in * ADR_POCKET + (ADR_MULTI if own_in >= 2 else 0)
	if _chaos():
		adr = int(adr * 1.6) + 8
	if adr > 0:
		shooters[p].add_adrenaline(adr)
		_fly_adrenaline(shooters[p], adr)

	if gold_in:
		_gold_result(p, own_shooter_in)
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
		if own_in == 1:
			_flash_status("¡OTRA VEZ!", UiKit.YELLOW)
		else:
			_flash_fmt("¡COMBO x%d! OTRA VEZ", [own_in], UiKit.YELLOW)
		_begin_turn()
		return
	if own_shooter_in:
		_flash_fmt("FALTA: BOLA EN MANO PARA %s", [_name(q)], UiKit.CORAL)
	elif rival_in > 0:
		_flash_fmt("FALTA: PUNTO PARA %s", [_name(q)], UiKit.CORAL)
	if _rayo_hit and not own_shooter_in:
		_skip_next[q] = true
	if _skip_next[q] and not own_shooter_in:
		_skip_next[q] = false
		_flash_fmt("¡RAYO! %s PIERDE SU TURNO", [_name(q)], TazoDB.get_color("rayo"))
		_rayo_stun(q)
		_begin_turn()
		return
	if bonus and not own_shooter_in and rival_in == 0:
		_flash_status("¡TURNO DOBLE! TIRA OTRA VEZ", UiKit.YELLOW)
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


## La dorada solo gana si ya metiste TODAS las tuyas; si la metes antes, pierdes al instante.
func _gold_result(p: int, shooter_in: bool) -> void:
	if shooter_in:
		_flash_status("¡TE METISTE CON LA DORADA! PIERDES", UiKit.CORAL)
		_finish(1 - p)
	elif _own_left(p) > 0:
		_flash_fmt("¡DORADA ANTES DE TIEMPO! PIERDE %s", [_name(p)], UiKit.CORAL)
		_finish(1 - p)
	else:
		_finish(p)


func _maybe_spawn_gold() -> void:
	if gold != null:
		return
	if _own_left(0) > 0 and _own_left(1) > 0:
		return
	_spawn_gold_at(_free_spot_near(Vector2.ZERO))


## ¿Se pueden enseñar avisos de ¡NOVEDAD!? (pausan el juego: en red no)
func _news_allowed() -> bool:
	return not _tuto_on


func _spawn_gold_at(spot: Vector2) -> void:
	gold = _spawn_marble(spot, GOLD_COLOR, Color(1.0, 0.97, 0.7), "cromada")
	if _news_allowed():
		NewsPanel.show_new.call_deferred(hud, ["dorada"])
	gold.player_id = -1
	balls.append(gold)
	ball_owner[gold.get_instance_id()] = -1
	gold.visual.scale = Vector3.ONE * 0.05
	gold.create_tween().tween_property(gold.visual, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flash_status("¡DORADA! GANA QUIEN LA META SIN CANICAS PROPIAS", GOLD_COLOR)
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
	if not _inside_table(c, R + 0.3):
		return false
	for ob in _round_obs:
		if c.distance_to(ob["c"]) < float(ob["r"]) + R + 0.3:
			return false
	for bp in _blocker_polys:
		if Geometry2D.is_point_in_polygon(c, bp):
			return false
		for i in range(bp.size()):
			if Geometry2D.get_closest_point_to_segment(c, bp[i], bp[(i + 1) % bp.size()]).distance_to(c) < R + 0.3:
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
	elif not _is_local(current):
		_status_persist(tr("BOLA EN MANO: %s ACOMODA SU TIRADORA") % _name(current), UiKit.YELLOW)
	else:
		_status_persist("BOLA EN MANO: ARRASTRA Y SUELTA TU TIRADORA", UiKit.YELLOW)
		var sp := camera.unproject_position(shooters[current].global_position)
		juice.spawn_callout(hud, sp + Vector2(0, -90), "¡BOLA EN MANO!", UiKit.YELLOW)
		juice.haptic(30)
		_show_place_hint(true)


var _place_hint: PlaceHint = null
var _place_drag := false


func _show_place_hint(on: bool) -> void:
	if on:
		if _place_hint == null or not is_instance_valid(_place_hint):
			_place_hint = PlaceHint.new()
			hud.add_child(_place_hint)
		_place_hint.visible = true
		_place_hint.dragging = false
		_place_hint.target = camera.unproject_position(shooters[current].global_position)
		var edge := camera.unproject_position(shooters[current].global_position + Vector3(R, 0, 0))
		_place_hint.radius = maxf(22.0, edge.distance_to(_place_hint.target) * 1.3)
		_place_hint.set_process(true)
	elif _place_hint and is_instance_valid(_place_hint):
		_place_hint.visible = false
		_place_hint.set_process(false)


func _update_place_hint(screen_pos: Vector2) -> void:
	if _place_hint == null or not is_instance_valid(_place_hint):
		return
	_place_hint.dragging = true
	_place_hint.finger = screen_pos
	var hit: Variant = Plane(Vector3.UP, R).intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	_place_hint.ok = hit != null and _spot_ok(Vector2((hit as Vector3).x, (hit as Vector3).z), arena.half_width - 0.8, arena.half_length - 0.8, shooters[current])


func _try_place_ball_in_hand(screen_pos: Vector2) -> void:
	var hit: Variant = Plane(Vector3.UP, R).intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	if hit == null:
		return
	var xz := Vector2((hit as Vector3).x, (hit as Vector3).z)
	if not _spot_ok(xz, arena.half_width - 0.8, arena.half_length - 0.8, shooters[current]):
		_flash_status("AHÍ NO CABE", UiKit.CORAL)
		return
	# Diferido: el toque puede llegar a media iteración de física (Jolt) y, al terminar el paso,
	# la física le regresaba su posición vieja: parecía que no se podía acomodar la bola en mano.
	state = State.INTRO   # que no se procese otro toque mientras se aplica
	_shooters_place.call_deferred(xz)


func _shooters_place(xz: Vector2) -> void:
	var s := shooters[current]
	s.global_position = Vector3(xz.x, R, xz.y)
	s.linear_velocity = Vector3.ZERO
	s.visual.scale = Vector3.ONE * 0.4
	s.create_tween().tween_property(s.visual, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_status.visible = false
	_show_place_hint(false)
	_begin_turn()


# ------------------------------------------------------------------ IA

func _plan_ai_shot() -> void:
	var plan := _tuto_bot_plan() if _tuto_on else _ai_best_plan()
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
		# la dorada solo le sirve si ya no le quedan canicas propias
		if o == p or (o == -1 and _own_left(p) == 0):
			targets.append(b)
	var cands: Array[Dictionary] = []
	for b in targets:
		var bp := Vector2(b.global_position.x, b.global_position.z)
		for pki in range(pockets.size()):
			if _pocket_blocked(pki):
				continue
			var pk := pockets[pki]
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
	if _tuto_on:
		_tuto_end()
	_cone_result(winner)
	_k4_on_finish.call_deferred()
	aim_visual.clear_aim()
	_status.visible = false
	var place := 1 if winner == 0 else 2
	# filas de recompensa: [ícono, cantidad grande, detalle chico, color]
	var rows: Array = []
	var reward := GameConfig.match_canicas(place)
	GameConfig.add_won_marbles(reward)
	rows.append(["canica", "+%d" % reward, tr("CANICAS · TIENES %d") % GameConfig.marbles_bank, UiKit.CREAM])
	_double_amt = reward
	Ads.match_ended()
	var human := shooters[0]
	var coins := int(round(float(GameConfig.MATCH_MONEDAS_WIN if place == 1 else GameConfig.MATCH_MONEDAS_LOSS) * human.coin_luck_mult))
	GameConfig.add_monedas(coins)
	rows.append(["moneda", "+%d" % coins, "MONEDAS", UiKit.YELLOW])
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
		_aura_before = GameConfig.note_aura(place == 1)
		GameConfig.mission_add("meter", scores[0])
		rows.append(_aura_row())
		GameConfig.record_match(place == 1)
		var dp := GameConfig.apply_match_points(place)
		rows.append(["trofeo", "%+d" % dp, tr("PUNTOS · %s (%d)") % [tr(GameConfig.get_arena_name()), GameConfig.arena_points],
			UiKit.GREEN if dp >= 0 else UiKit.CORAL])
	if place == 1:
		var bag := GameConfig.grant_win_bag()
		if bag != "":
			rows.append(["bolsa", "+1", String(GameConfig.BAG_KINDS[bag]["name"]), UiKit.PURPLE])
		elif GameConfig.bags.size() >= GameConfig.MAX_BAGS:
			rows.append(["bolsa", "LLENO", "RANURAS DE BOLSA LLENAS", UiKit.GREY])
	var vs_ai := GameConfig.game_mode == GameConfig.GameMode.VS_AI
	var won := winner == 0
	winner_label.text = ("¡GANASTE!" if won else "¡PERDISTE!") if vs_ai else tr("¡GANA %s!") % _name(winner)
	winner_label.add_theme_color_override("font_color", UiKit.YELLOW if (won or not vs_ai) else UiKit.CORAL)
	economy_label.visible = false
	_result_won = won or not vs_ai
	_build_result(rows)
	_modals_on_top()
	game_over_modal.visible = true
	_pop_result()
	_update_hud()
	if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
		_aura_callout.call_deferred()


var _aura_before := 0


## Fila del aura en el resultado: "+1 AURA · 6 SEGUIDAS" o "-6 AURA" si se te cayó la racha.
func _aura_row() -> Array:
	var n := GameConfig.aura
	if n > 0:
		var det := tr("%d DE AURA · %d SEGUIDAS") % [n, n] if n > 1 else tr("PRIMERA DE LA RACHA")
		return ["aura", "+1", det, Color(0.75, 0.55, 1.0)]
	if _aura_before >= 2:
		return ["aura", "-%d" % _aura_before, tr("SE TE CAYÓ EL AURA"), UiKit.CORAL]
	return ["aura", "0", tr("AURA · GANA SEGUIDAS PARA SUBIRLA"), UiKit.GREY]


## Festejo de aura al terminar: número grande cuando llegas a 3, 5, 10, 15, 20...
func _aura_callout() -> void:
	var n := GameConfig.aura
	var sp := get_viewport().get_visible_rect().size * Vector2(0.5, 0.2)
	if n > _aura_before and GameConfig.aura_milestone(n):
		juice.spawn_callout(hud, sp, tr("¡%d DE AURA!") % n, Color(0.78, 0.58, 1.0))
	elif n == 0 and _aura_before >= 3:
		juice.spawn_callout(hud, sp, tr("-%d DE AURA") % _aura_before, UiKit.CORAL)


var _result_box: VBoxContainer = null
var _result_won := true   # para el jugo de la pantalla final (ResultFx)
var _double_amt := 0      # canicas que se pueden duplicar viendo un anuncio (0 = ya no)
var _canica_amt: Label = null
var _canica_det: Label = null


## Frasecita debajo del resultado según cómo quedó.
func _result_quip() -> String:
	var me := scores[0]
	var them := scores[1]
	if not _result_won:
		if them - me <= 1:
			return "¡CASI! TE FALTÓ UNA"
		return "LA REVANCHA ES TUYA"
	if them == 0:
		return "¡BLANQUEADA!"
	if me - them <= 1:
		return "¡DE PANZAZO!"
	return "¡QUÉ PRO!"


## Modal de fin: jerarquía clara — resultado GRANDE, marcador, y recompensas en filas con ícono.
func _build_result(rows: Array) -> void:
	if _result_box and is_instance_valid(_result_box):
		_result_box.free()
	_canica_amt = null
	_canica_det = null
	var vb := winner_label.get_parent() as VBoxContainer
	vb.add_theme_constant_override("separation", 14)
	var title := vb.get_node_or_null("TitleLabel") as Label
	if title:
		title.text = "FIN DE LA PARTIDA"
		title.add_theme_font_size_override("font_size", 22)
		title.modulate = Color(1, 1, 1, 0.7)
	winner_label.add_theme_font_size_override("font_size", 64)
	_result_box = VBoxContainer.new()
	_result_box.add_theme_constant_override("separation", 12)
	vb.add_child(_result_box)
	vb.move_child(_result_box, economy_label.get_index())
	var quip := UiKit.tag(_result_quip(), UiKit.CORAL if not _result_won else UiKit.PURPLE, 22)
	quip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quip.rotation = deg_to_rad(-3.0 if _result_won else 2.0)
	_result_box.add_child(quip)
	# Marcador: TÚ 5 – 3 RIVAL
	var sc := HBoxContainer.new()
	sc.alignment = BoxContainer.ALIGNMENT_CENTER
	sc.add_theme_constant_override("separation", 16)
	var n0 := UiKit.label(_name(0), 24, shooters[0].marble_color.lightened(0.35), 6)
	var s0 := UiKit.label(str(scores[0]), 54, Color.WHITE, 10)
	var dash := UiKit.label("–", 40, Color(1, 1, 1, 0.5), 8)
	var s1 := UiKit.label(str(scores[1]), 54, Color.WHITE, 10)
	var n1 := UiKit.label(_name(1), 24, shooters[1].marble_color.lightened(0.35), 6)
	for nl: Label in [n0, n1]:
		# nombres largos (12 letras) se achican para que el marcador no se salga
		var fs := 24
		while fs > 14 and UiKit.FONT.get_string_size(nl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 170.0:
			fs -= 1
		nl.add_theme_font_size_override("font_size", fs)
	for c in [n0, s0, dash, s1, n1]:
		(c as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sc.add_child(c)
	_result_box.add_child(sc)
	# Recompensas en un recuadro hundido
	var head := UiKit.label("RECOMPENSAS", 20, UiKit.CREAM, 5)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.modulate = Color(1, 1, 1, 0.75)
	_result_box.add_child(head)
	var inset := PanelContainer.new()
	inset.add_theme_stylebox_override("panel", UiKit.box(Color(0, 0, 0, 0.28), 18, 16))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	inset.add_child(list)
	_result_box.add_child(inset)
	for r in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var tex := UiKit.icon(String(r[0]))
		if tex:
			var ic := TextureRect.new()
			ic.texture = tex
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(48, 48)
			row.add_child(ic)
		var amt := UiKit.label(String(r[1]), 38, r[3], 8)
		if String(r[0]) == "canica" and _canica_amt == null:
			_canica_amt = amt
		if String(r[1]).begins_with("+") and String(r[1]).substr(1).is_valid_int():
			amt.set_meta("count", int(String(r[1]).substr(1)))
		amt.custom_minimum_size.x = 100
		amt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(amt)
		var det := UiKit.label(String(r[2]), 20, UiKit.CREAM, 5)
		det.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		det.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		det.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(det)
		if amt == _canica_amt:
			_canica_det = det
		list.add_child(row)
	_add_ad_buttons()


## Debajo de las recompensas: x2 canicas viendo un anuncio y, una vez al día a quien ya vio varios,
## la oferta de Sin anuncios. Sin anuncios activos (AdIds.ACTIVOS) no sale nada.
func _add_ad_buttons() -> void:
	if _double_amt > 0 and _canica_amt and Ads.rewarded_on():
		var label := "x2 CANICAS (GRATIS)" if GameConfig.no_ads else "VER ANUNCIO: x2 CANICAS"
		var x2 := UiKit.button(label, UiKit.PURPLE, 26, 76)
		x2.name = "X2"
		x2.pressed.connect(func() -> void:
			UiKit.press_pop(x2)
			Ads.show_rewarded("x2_canicas", func() -> void: _apply_double(x2), func() -> void:
				UiKit.toast(game_over_modal, "NO HAY ANUNCIO AHORITA, INTENTA EN UN RATO")))
		_result_box.add_child(x2)
	if Ads.should_nudge():
		Ads.mark_nudged()
		var na := UiKit.button(tr("QUITAR ANUNCIOS  %s") % Ads.price_text(), UiKit.GREEN, 22, 64)
		na.name = "SinAnuncios"
		na.pressed.connect(func() -> void:
			Ads.buy_no_ads()
			if GameConfig.no_ads:
				na.text = "¡LISTO! YA NO VERÁS ANUNCIOS"
				na.disabled = true)
		_result_box.add_child(na)


func _apply_double(btn: Button) -> void:
	if _double_amt <= 0:
		return
	var extra := _double_amt
	_double_amt = 0
	GameConfig.add_won_marbles(extra)
	if is_instance_valid(_canica_amt):
		_canica_amt.set_meta("count", extra * 2)
		_canica_amt.text = "+%d" % (extra * 2)
		_canica_amt.pivot_offset = _canica_amt.size * 0.5
		var tw := _canica_amt.create_tween()
		tw.tween_property(_canica_amt, "scale", Vector2.ONE * 1.5, 0.12)
		tw.tween_property(_canica_amt, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	if is_instance_valid(_canica_det):
		_canica_det.text = tr("CANICAS x2 · TIENES %d") % GameConfig.marbles_bank
	if is_instance_valid(btn):
		btn.text = "¡DUPLICADAS!"
		btn.disabled = true
		UiKit.style_button(btn, UiKit.GREY)
	juice.haptic(20)


## Entrada escalonada: resultado, marcador y cada recompensa aparecen uno tras otro.
func _pop_result() -> void:
	# entra como popup: el fondo se oscurece y el panel brinca desde chiquito
	var bg := game_over_modal as ColorRect
	var panel := game_over_modal.get_node("Center/ModalPanel") as Control
	var bg_a := 0.0
	if bg:
		if not bg.has_meta("base_a"):
			bg.set_meta("base_a", bg.color.a)
		bg_a = float(bg.get_meta("base_a"))
		bg.color.a = 0.0
		var tb := bg.create_tween().set_ignore_time_scale(true)
		tb.tween_property(bg, "color:a", bg_a, 0.3)
	panel.modulate.a = 0.0
	panel.scale = Vector2.ONE * 0.4
	var items: Array = [winner_label]
	var counters: Array = []
	if _result_box:
		items.append(_result_box.get_child(0))   # frasecita
		items.append(_result_box.get_child(1))   # marcador
		for r in _result_box.get_child(3).get_child(0).get_children():
			items.append(r)
			for c in r.get_children():
				if c.has_meta("count"):
					counters.append([c, d_for_rows(items.size())])
		for extra in _result_box.get_children().slice(4):
			items.append(extra)   # botones de anuncio
	var d := 0.0
	for it in items:
		var c := it as Control
		c.modulate.a = 0.0
		var tw := c.create_tween()
		tw.tween_interval(d + 0.45)
		tw.tween_property(c, "modulate:a", 1.0, 0.18)
		d += 0.25 if it == winner_label else 0.12
	await get_tree().process_frame
	panel.pivot_offset = panel.size * 0.5
	var tp := panel.create_tween().set_ignore_time_scale(true)
	tp.tween_interval(0.15)
	tp.tween_property(panel, "modulate:a", 1.0, 0.12)
	tp.parallel().tween_property(panel, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	juice.play_bounce_sfx(0.6, 1.2, -4.0)
	ResultFx.play(game_over_modal, panel, winner_label, _result_won, juice, camera_rig)
	# las recompensas cuentan hacia arriba
	for cn in counters:
		_count_up(cn[0] as Label, float(cn[1]))


func d_for_rows(n: int) -> float:
	# misma cuenta que el escalonado de _pop_result: título 0.25 y luego 0.12 por cosa
	return 0.45 + 0.25 + 0.12 * float(n - 2) + 0.2


func _count_up(l: Label, delay: float) -> void:
	var target := int(l.get_meta("count"))
	if target <= 0:
		return
	l.text = "+0"
	l.pivot_offset = l.size * 0.5
	var steps := mini(target, 14)
	var tw := l.create_tween().set_ignore_time_scale(true)
	tw.tween_interval(delay + 0.5)
	var dur := clampf(0.04 * float(steps), 0.25, 0.7)
	tw.tween_method(func(k: float) -> void:
		var v := int(round(k * int(l.get_meta("count", target))))   # si se duplica a medio conteo, sigue al nuevo
		if l.text != "+%d" % v:
			l.text = "+%d" % v, 0.0, 1.0, dur)
	tw.tween_property(l, "scale", Vector2.ONE * 1.3, 0.07)
	tw.tween_property(l, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _update_hud() -> void:
	if shooters.size() < 2:
		return
	_update_trays()
	# si algo cambió el marcador sin número volador (faltas, púas), se empareja
	if _fly_count == 0 and state != State.MOVING:
		_shown_scores = scores.duplicate()
	floating_hud.update_hud_state(shooters[current], shooters)
	for i in range(2):
		floating_hud.set_card_name_score(i, _name(i), _shown_scores[i])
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


## Aviso con plantilla (se traduce aquí; en línea viaja la plantilla para que el amigo lo vea en SU idioma).
var _status_fmt: Array = []

func _flash_fmt(tpl: String, args: Array, col: Color) -> void:
	_status_fmt = [tpl, args]
	_flash_status(tr(tpl) % args, col)
	_status_fmt = []


func _flash_status(text: String, col: Color) -> void:
	_status_persist(text, col)
	_status_tween = create_tween()
	_status_tween.tween_interval(1.4)
	_status_tween.tween_property(_status, "modulate:a", 0.0, 0.3)
	_status_tween.tween_callback(func() -> void:
		_status.visible = false
		_status.modulate.a = 1.0
		if state == State.PLACING and not shooters[current].is_bot:
			_status_persist("BOLA EN MANO: ARRASTRA Y SUELTA TU TIRADORA", UiKit.YELLOW))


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
	_modals_on_top()
	pause_modal.visible = true
	get_tree().paused = true


## Los menús de pausa/fin siempre arriba de todo lo que se agrega al HUD después (botellas, ¡JA!...).
func _modals_on_top() -> void:
	for m in [game_over_modal, pause_modal]:
		if is_instance_valid(m) and m.get_parent():
			m.get_parent().move_child(m, -1)
			m.z_index = 50


func _on_resume_pressed() -> void:
	pause_modal.visible = false
	get_tree().paused = false


## OTRA PARTIDA (contra la IA): si toca anuncio, sale antes de la siguiente.
func _on_play_again() -> void:
	Ads.before_leave(func() -> void: Transition.cover_then(start_round))


func _on_menu_pressed() -> void:
	# el anuncio que sale solo, nunca a media partida: solo si ya terminó
	if state == State.GAME_OVER:
		Ads.before_leave(_go_menu)
	else:
		_go_menu()


func _go_menu() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	juice.reset_state()
	Transition.go_to(MENU_SCENE_PATH)


func _restyle_modals() -> void:
	for panel_path in ["HUD/PauseModal/Center/Panel", "HUD/GameOverModal/Center/ModalPanel"]:
		var pnl := get_node_or_null(panel_path) as PanelContainer
		if pnl:
			pnl.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 22))
	var extra: Array = []
	for vb in [winner_label.get_parent(), get_node_or_null("HUD/PauseModal/Center/Panel/Margin/VBox")]:
		if vb:
			for ch in vb.get_children():
				if ch is Label and not (ch in [winner_label, economy_label]):
					extra.append(ch)
					(ch as Label).add_theme_font_size_override("font_size", 30)
					(ch as Label).add_theme_color_override("font_color", UiKit.CREAM)
	for l in [winner_label, economy_label] + extra:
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
	return state == State.AIMING and not _tazo_used and viewer == shooters[current] and _is_local(current) and not is_dragging


func _on_tazo_pressed(slot_idx: int) -> void:
	var v := _tazo_viewer()
	if not _can_use_tazo(v) or slot_idx < 0 or slot_idx >= v.deck.size():
		return
	if _tuto_on:
		_tuto_on_shot()   # el paso de los Tazos ya se cumplió
	# diferido: los Tazos que mueven canicas (Chiras Pelas, Relevo...) no deben correr a media física
	_activate_tazo.call_deferred(v, String(v.deck[slot_idx]))


func _activate_tazo(m: Marble, id: String) -> bool:
	# Rayo: máximo RAYO_MAX por partida (si no, con Adrenalina de sobra el rival nunca jugaba)
	if id == "rayo" and _rayo_uses[current] >= RAYO_MAX:
		if _is_local(m.player_id):
			floating_hud._on_tazo_denied(-1, tr("SOLO %d VECES POR PARTIDA") % RAYO_MAX)
		return false
	if id == "botellazo":
		if _botellazo_used[current]:
			if _is_local(m.player_id):
				floating_hud._on_tazo_denied(-1, "SOLO 1 VEZ POR PARTIDA")
			return false
		if scores[1 - current] <= 0 or _bottles.size() < 2:
			if _is_local(m.player_id):
				floating_hud._on_tazo_denied(-1, "SU BOTELLA ESTÁ VACÍA")
			return false
	if id == "hoyo_timido" and _best_pocket_to_block(current) < 0:
		if _is_local(m.player_id):
			floating_hud._on_tazo_denied(-1, "NO HAY HOYO QUE ENCOGER")
		return false
	if id == "barricada" and _best_pocket_to_block(current) < 0:
		if _is_local(m.player_id):
			floating_hud._on_tazo_denied(-1, "NO HAY HOYO QUE TAPAR")
		return false
	if id in ["cambiazo", "abduccion", "relevo"] and _own_left(current) == 0:
		if _is_local(m.player_id):
			floating_hud._on_tazo_denied(-1, "YA NO TIENES CANICAS")
		return false
	if id == "cambiazo" and _own_left(1 - current) == 0:
		if _is_local(m.player_id):
			floating_hud._on_tazo_denied(-1, "EL RIVAL NO TIENE CANICAS")
		return false
	if id == "traicionero" and (pockets.size() >= 6 or _trap_spot(current).x > 900.0):
		if _is_local(m.player_id):
			floating_hud._on_tazo_denied(-1, "NO CABE OTRO HOYO")
		return false
	if id == "hoyo_portatil" and (pockets.size() >= HOLE_MAX_POCKETS or _center_free_spot().x > 900.0 or _trap_pocket_idx >= 0):
		if _is_local(m.player_id):
			floating_hud._on_tazo_denied(-1, "NO CABE OTRO HOYO")
		return false
	if not m.activate_tazo(id):
		return false
	if id == "rayo":
		_rayo_uses[current] += 1
		_rayo_bolt(m)
	match id:
		"chanfle":
			_chanfle_on = true
			_chanfle_t = 0.0
			_curve_said = false
		"mira_chueca":
			_crooked_for = 1 - current
			_crooked_armed = true
			_crooked_ang = deg_to_rad(randf_range(7.0, 11.0)) * (1.0 if randf() < 0.5 else -1.0)
		"hoyo_timido":
			_timid_pk = _best_pocket_to_block(current)
			_timid_for = 1 - current
		"pegamento":
			_glue_armed = true
		"hoyo_portatil":
			_begin_hole_pick(m)
		"humo":
			_smoke_for = 1 - current
			_smoke_armed = true
		"chiras_pelas":
			_chiras_pelas()
		"francotirador":
			_sniper = true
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
		"cambiazo":
			_do_cambiazo()
		"pintura":
			_drop_paint()
		"abduccion":
			_do_abduction()
		"relevo":
			_begin_relevo(m)
		"dados":
			_roll_dice()
		"botellazo":
			_do_botellazo()
		"petardo":
			_petardo_armed = true
			m.hit_flash_white(0.2)
		"fantasma":
			for b in balls:
				if is_instance_valid(b) and int(ball_owner.get(b.get_instance_id(), -2)) == 1 - current:
					m.add_collision_exception_with(b)
					_ghost_exceptions.append(b)
	_tazo_used = true
	_used_tazo_id = id
	if _is_local(m.player_id) and not _tuto_on and (GameConfig.game_mode == GameConfig.GameMode.VS_AI or Lan.match_on):
		GameConfig.mission_add("tazos")
	# El Tazo sale encima de su canica, de frente EXACTO a la cámara (se ve redondo desde arriba)
	var col := TazoDB.get_color(id)
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = m.global_position + Vector3(0.0, 1.4, 0.0)
	# +Z del disco apuntando a la cámara (no solo al ángulo de la cámara: también corrige la perspectiva)
	holder.look_at(camera.global_position, Vector3(0, 0, -1), true)
	var t3d := Tazo3D.new()
	t3d.setup(id)
	holder.add_child(t3d)
	t3d.play_activation(m, 1.9)
	t3d.tree_exited.connect(holder.queue_free)
	juice.spawn_impact_vfx(m.global_position, 0.8, col, false)
	juice.play_bumper_sfx(0.7)
	juice.haptic(20)
	_tazo_caption(id, col)
	_update_hud()
	return true


func _pocket_blocked(pi: int) -> bool:
	if pi == _blink_idx and _blink_closed:
		return true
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


var _mute_onda_ring := false   # la bomba trae su propio KABOOM: sin el aro de la onda


## Explosión de bomba (Tazo Bomba de Tiempo y bola bomba): el KABOOM de caricatura + la onda que empuja.
func _bomb_boom(pos: Vector3, radius: float, word: String) -> void:
	_ensure_impact_fx()
	_impact_fx.kaboom(pos, radius * 0.58)
	_mute_onda_ring = true
	_trigger_onda(pos, radius, word)
	_mute_onda_ring = false


func _trigger_onda(center: Vector3, radius: float = 5.0, word: String = "¡ONDA!") -> void:
	for m in _table_marbles():
		var d := m.global_position - center
		d.y = 0.0
		var dist := d.length()
		if dist < radius and dist > 0.01 and m != shooters[current]:
			m.linear_velocity += d.normalized() * (14.0 * (1.0 - dist / radius) + 4.0)
	if not _mute_onda_ring:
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
	_ruleta_done = false
	_shot_hits = 0
	_shot_walls = 0
	_shot_elapsed = 0.0
	# El terremoto se resuelve como un tiro sin tiradora; luego sigue tu turno normal
	_quake_turn = true


var _quake_turn: bool = false
var _botellazo_used := [false, false]
const RAYO_MAX := 2
var _rayo_uses := [0, 0]
var _stunned := -1   # jugador mareado por el Rayo (pierde este turno; se le quita cuando le vuelve a tocar)


## Cae un rayo sobre la canica (al activar el Tazo y al marear al rival).
func _rayo_bolt(m: Marble) -> void:
	if not is_instance_valid(m) or m.is_eliminated:
		return
	RayoFX.strike(hud, camera.unproject_position(m.global_position))
	m.hit_flash_white(0.15)
	camera_rig.add_trauma(0.25, 0.0, Vector3.ZERO)
	juice.haptic(40)


## Tu tiradora con Rayo golpeó una canica rival: le cae el rayo a esa canica.
func _rayo_hit_fx(tgt: Marble) -> void:
	_rayo_bolt(tgt)


## El rival pierde su turno por el Rayo: queda mareado (estrellitas) hasta su siguiente turno.
func _rayo_stun(q: int) -> void:
	_stunned = q
	RayoFX.dizzy(hud, shooters[q], camera, func() -> bool: return _stunned == q)

## BOTELLAZO: zape a la botella del rival; una de sus canicas sale volando de regreso a la mesa.
func _do_botellazo() -> void:
	var q := 1 - current
	_botellazo_used[current] = true
	scores[q] = maxi(0, scores[q] - 1)
	var bv: BottleView = _bottles[q] if q < _bottles.size() else null
	if bv and is_instance_valid(bv):
		# el zape: la botella se sacude y se aplasta
		bv.pivot_offset = bv.size * 0.5
		var tw := bv.create_tween()
		for r in [0.35, -0.28, 0.18, -0.1, 0.0]:
			tw.tween_property(bv, "rotation", r, 0.06)
		var tw2 := bv.create_tween()
		tw2.tween_property(bv, "scale", Vector2(1.25, 0.8), 0.06)
		tw2.tween_property(bv, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		juice.spawn_callout(hud, bv.get_global_rect().get_center(), "¡ZAPE!", TazoDB.get_color("botellazo"))
	camera_rig.add_trauma(0.35, 0.0, Vector3.ZERO)
	juice.haptic(50)
	juice.play_bumper_sfx(1.0)
	var spot := _center_free_spot()
	if spot.x > 900.0:
		spot = _free_spot_near(Vector2.ZERO)
	var b := _spawn_marble(spot, shooters[q].marble_color, shooters[q].marble_color.lightened(0.4), OBJECT_STYLE)
	b.player_id = q
	balls.append(b)
	ball_owner[b.get_instance_id()] = q
	b.freeze = true
	b.collision_layer = 0
	b.collision_mask = 0
	b.global_position = _bottle_world(q)
	b.visible = false
	_toss_one(b, Vector3(spot.x, R, spot.y), 0.18, _toss_gen, q, 6)
	_update_trays()
	_update_hud()
var _ghost_exceptions: Array[Marble] = []


func _spawn_clone(s: Marble, dir: Vector3, speed: float) -> void:
	var c := _spawn_marble(Vector2(s.global_position.x, s.global_position.z) + Vector2(dir.x, dir.z) * 0.05, s.marble_color, s.secondary_color, s.style_id)
	c.add_collision_exception_with(s)
	s.add_collision_exception_with(c)
	c.sphere_mesh.transparency = 0.45
	c.apply_central_impulse(dir * speed * c.mass)
	_clones.append(c)


func _end_shot_effects(p: int) -> void:
	_new_stuff_end_shot(p)
	var s := shooters[p]
	_petardo_armed = false
	_sniper = false
	_gum_stuck.clear()
	if _smoke_on and _smoke_for == p:
		_clear_smoke()
	_clear_paint()
	_pinball = false
	_hidra_armed = false
	_bomb_armed = false
	_bomb_timer = 0.0
	if _trap_pocket_idx >= 0:
		pockets.remove_at(_trap_pocket_idx)
		_trap_pocket_idx = -1
		arena.set_pockets(pockets, _pocket_vis_r())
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
	if _tuto_on:
		return
	var s := shooters[current]
	var opts: Array[String] = []
	for id in s.deck:
		var sid := String(id)
		if sid in ["freno", "trueque", "dados", "francotirador", "chanfle"]:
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
	if table_shape == "doble_piso":
		placed.append({"pos": Vector2(-(arena.half_width - 0.15) + 2.2, 0.0), "r": 4.2})
	for pk in pockets:
		placed.append({"pos": pk, "r": POCKET_R + 1.4})
	for bl in _mod_blocks:
		placed.append({"pos": bl[0], "r": float(bl[1]) * 0.75 + 1.0})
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
	_mud_on = mud_c.x < 900.0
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
	body.set_meta("bid", _breakables.size())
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


const PORTAL_SHADER := preload("res://assets/shaders/portal_spiral.gdshader")


func _spawn_portal_visual(xz: Vector2, col: Color) -> Node3D:
	# disco con espiral girando (se nota de lejos que es un portal)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.3, 2.3)
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = PORTAL_SHADER
	mat.set_shader_parameter("portal_color", col)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(xz.x, 0.06, xz.y)
	# late suavecito
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "scale", Vector3(1.08, 1, 1.08), 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_SINE)
	return mi


## Trueque: la tiradora y la canica que golpeó cambian de lugar (y de velocidad).
func _do_trueque(a: Marble, b: Marble) -> void:
	var pa := a.global_position
	a.global_position = b.global_position
	b.global_position = pa
	var va := a.linear_velocity
	a.linear_velocity = b.linear_velocity
	b.linear_velocity = va
	juice.spawn_callout(hud, camera.unproject_position(pa + Vector3(0, 1.2, 0)), "¡TRUEQUE!", TazoDB.get_color("trueque"))


func _tick_surfaces_and_portals(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for m in _table_marbles():
		var xz := Vector2(m.global_position.x, m.global_position.z)
		# Hielo: devolvemos casi toda la fricción, la canica se desliza
		if _ice_center.x < 900.0 and xz.distance_to(_ice_center) < _ice_r and not _clean_on:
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
		"kicker":
			m.linear_velocity = (m.linear_velocity * 1.55 + m.linear_velocity.normalized() * 6.0).limit_length(44.0)
			juice.play_bumper_sfx(1.0)
			juice.spawn_impact_vfx(contact_pos, 0.8, UiKit.YELLOW, false)
			juice.haptic(20)
		"bumper":
			# rebota SIEMPRE hacia afuera del centro del bumper (si la señal llega antes que el
			# rebote del motor, multiplicar la velocidad la metía más y la atravesaba)
			var v := m.linear_velocity
			var bn := Vector3(m.global_position.x - body.global_position.x, 0.0, m.global_position.z - body.global_position.z)
			if bn.length() > 0.01:
				bn = bn.normalized()
				if v.dot(bn) < 0.0:
					v -= 2.0 * v.dot(bn) * bn
			m.linear_velocity = (v * (1.45 if _pinball else 1.12)).limit_length(40.0)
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
			if absf(c.x) > hw or absf(c.y) > hl or not _inside_table(c, POCKET_R + 0.2):
				continue
			var ok := true
			for ob in _round_obs:
				if c.distance_to(ob["c"]) < float(ob["r"]) + POCKET_R + 0.3:
					ok = false
			for bp in _blocker_polys:
				if Geometry2D.is_point_in_polygon(c, bp):
					ok = false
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
	arena.set_pockets(pockets, _pocket_vis_r())
	juice.spawn_impact_vfx(Vector3(c.x, 0.2, c.y), 0.9, TazoDB.get_color("traicionero"), true)


# ------------------------------------------------------------------ Charola de canicas metidas

var _trays: Array[PocketTray] = []


func _build_trays() -> void:
	for t in _trays:
		if is_instance_valid(t):
			t.queue_free()
	_trays.clear()
	for bv in _bottles:
		if is_instance_valid(bv):
			bv.queue_free()
	_bottles.clear()
	for i in range(2):
		var t := PocketTray.new()
		t.slots = balls_per_player
		t.color = shooters[i].marble_color
		t.visible = false          # ahora se juntan en la botella
		hud.add_child(t)
		_trays.append(t)
		var bv := BottleView.new()
		bv.max_count = balls_per_player
		var env := _envase_for(i)
		bv.envase = GameConfig.envase_model(env)
		bv.tint = GameConfig.envase_tint(env)
		bv.vertical = true
		hud.add_child(bv)
		_bottles.append(bv)
	_place_trays.call_deferred()


## Envase de cada jugador: el tuyo el que traes puesto; la IA a veces saca calcetín, bote de papas o bolsa.
func _envase_for(i: int) -> String:
	if i == _human_slot():
		return GameConfig.envase_valid(GameConfig.envase)
	var r := randf()
	if r < 0.2:
		return "calcetin"
	if r < 0.4:
		return "papas"
	if r < 0.6:
		return "ziploc"
	return "refresco"


func _place_trays() -> void:
	for i in range(_trays.size()):
		if i >= floating_hud._cards.size():
			continue
		var card: Control = floating_hud._cards[i]
		var r := card.get_global_rect()
		var vs := get_viewport().get_visible_rect().size
		if i < _bottles.size() and is_instance_valid(_bottles[i]):
			var bv := _bottles[i]
			# Paradas a los costados de la mesa: la del rival a la izquierda (arriba, boca hacia abajo),
			# la tuya a la derecha (abajo, boca hacia arriba). Ya no estorban a la pausa ni a los Tazos.
			bv.vertical = true
			var bw := 96.0
			var bh := 290.0
			if bv.envase == "calcetin" or bv.envase == "ziploc":
				bw = 144.0   # el calcetín es ancho: 50% más grande (tapa un poquito la orilla de la mesa)
			if bv.envase == "ziploc":
				bh = 240.0   # la bolsa es más ancha que alta: así el contador queda pegado a ella
			bv.size = Vector2(bw, bh)
			if r.position.y < 400.0:
				bv.mouth_down = true
				bv.position = Vector2(6.0, vs.y * 0.22)
			else:
				bv.mouth_down = false
				bv.position = Vector2(vs.x - bw - 6.0, vs.y * 0.78 - bh)
			bv.color = shooters[i].marble_color
			bv._refresh()
		var t := _trays[i]
		t.size = Vector2(t.slots * 26 + 8, 30)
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
	var slots := 5

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_style_box(UiBox.make(UiKit.NAVY, 12, 4, 3), Rect2(Vector2(0, -2), size + Vector2(0, 6)))
		for k in range(slots):
			var c := Vector2(17 + k * 26, size.y * 0.5)
			if k < filled:
				draw_circle(c, 10.0, Color(0.04, 0.05, 0.12))
				draw_circle(c, 8.0, color)
				draw_circle(c + Vector2(-2.5, -2.5), 2.6, Color(1, 1, 1, 0.7))
			else:
				draw_arc(c, 8.0, 0.0, TAU, 20, Color(1, 1, 1, 0.35), 2.0, true)


## Cae al hoyo de forma visible: rueda al centro del hoyo, se hunde y se encoge.
func _sink_into(m: Marble, pk: Vector2) -> void:
	m.linear_velocity = Vector3.ZERO
	m.set_deferred("freeze", true)
	m.set_deferred("collision_layer", 0)
	m.set_deferred("collision_mask", 0)
	var tw := m.create_tween()
	tw.tween_property(m, "global_position", Vector3(pk.x, m.global_position.y, pk.y), 0.12).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m.visual, "scale", Vector3.ONE * 0.8, 0.12)
	tw.tween_callback(func() -> void: m.eliminate(true))


## Una bolita vuela del hoyo a la charola del dueño (así se ve a dónde se fue la canica).
## Festejos meme: salen SIEMPRE que metes una canica propia.


## true si el festejo ya se encarga de llevar la canica a la botella (OVNI).
func _try_festejo(pk: Vector2, entry: Dictionary) -> bool:
	# Siempre: cada canica propia que metes lleva su festejo
	if String(entry["kind"]) != "ball" or int(entry["owner"]) != current:
		return false
	var o := int(entry["owner"])
	var kind := _festejo_kind(o)
	if kind == "":
		return false
	var at := camera.unproject_position(Vector3(pk.x, 0.3, pk.y))
	var col := shooters[o].marble_color
	var edge := camera.unproject_position(Vector3(pk.x + POCKET_R, 0.3, pk.y))
	var hole_px := edge.distance_to(at) * 2.0
	if kind == "kaboom":
		camera_rig.add_trauma(0.3, 0.0, Vector3.ZERO)
		juice.haptic(60)
	elif kind == "nuclear":
		camera_rig.add_trauma(0.6, 0.0, Vector3.ZERO)
		juice.haptic(120)
	if kind == "tentaculos":
		_festejo_tentacle(pk, o, col)
		return true
	if kind in Festejos.CARRIERS:
		Festejos.play(hud, kind, at, _bottle_mouth(o), col, func() -> void:
			if o < _bottles.size() and is_instance_valid(_bottles[o]):
				_bottles[o].add_marble(col), hole_px)
		return true
	Festejos.play(hud, kind, at, _bottle_mouth(o), col, Callable(), hole_px)
	return false


## Festejo TENTÁCULOS (paquete OMAKASE): el mismo tentáculo 3D del evento sale del hoyo con la canica en
## la punta, se echa para atrás tomando vuelo, da el latigazo y la avienta en arco hasta tu envase.
const TENT_TIP := Vector3(2.05, 0.82, 0.0)   # punta del modelo (donde se enrosca), en sus coordenadas
const FEST_TENT_SCALE := 2.8                  # el del festejo sale más grande que los del evento
func _festejo_tentacle(pk: Vector2, o: int, col: Color) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = Vector3(pk.x, 0.0, pk.y)
	var dest := _bottle_world(o)
	var to := Vector2(dest.x, dest.z) - pk
	holder.rotation.y = -to.angle() if to.length() > 0.1 else 0.0
	holder.scale = Vector3.ONE * 0.01
	var model := _load_model(TENTACLE_PATH)
	holder.add_child(model)
	# la canica va pegada a la punta (en coordenadas del modelo: crece y se mueve con él)
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = Marble.MARBLE_RADIUS / FEST_TENT_SCALE
	sm.height = sm.radius * 2.0
	ball.mesh = sm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/marble_flat.gdshader")
	mat.set_shader_parameter("look", 0)
	mat.set_shader_parameter("primary_color", col)
	mat.set_shader_parameter("secondary_color", col.lightened(0.4))
	var ol := ShaderMaterial.new()
	ol.shader = preload("res://assets/shaders/toon_outline.gdshader")
	ol.set_shader_parameter("outline_color", Color(0.09, 0.05, 0.11))
	ol.set_shader_parameter("outline_width", 0.03)
	mat.next_pass = ol
	ball.material_override = mat
	ball.position = TENT_TIP + Vector3(0, sm.radius * 0.6, 0)
	model.add_child(ball)
	var tw := holder.create_tween()
	# sale del hoyo de un jalón
	tw.tween_property(holder, "scale", Vector3.ONE * FEST_TENT_SCALE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# toma vuelo (se echa para atrás) y da el latigazo hacia el envase
	tw.tween_property(model, "rotation:z", 0.75, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(model, "rotation:z", -0.5, 0.08).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(ball):
			return
		var from := ball.global_position
		var r := Marble.MARBLE_RADIUS
		var fly := MeshInstance3D.new()
		fly.mesh = sm.duplicate()
		(fly.mesh as SphereMesh).radius = r
		(fly.mesh as SphereMesh).height = r * 2.0
		fly.material_override = mat
		add_child(fly)
		fly.global_position = from
		ball.queue_free()
		juice.play_bounce_sfx(0.9, 1.2, -4.0)
		var dist := from.distance_to(dest)
		var ft := clampf(dist / 26.0, 0.25, 0.45)
		var ftw := fly.create_tween()
		ftw.tween_method(func(k: float) -> void:
			fly.global_position = from.lerp(dest, k) + Vector3(0, sin(k * PI) * clampf(dist * 0.35, 2.0, 6.0), 0)
			fly.rotation.x += 0.4, 0.0, 1.0, ft)
		ftw.tween_callback(func() -> void:
			fly.queue_free()
			if o < _bottles.size() and is_instance_valid(_bottles[o]):
				_bottles[o].add_marble(col)))
	tw.tween_property(model, "rotation:z", 0.0, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	# y se mete otra vez al hoyo
	tw.tween_property(holder, "scale", Vector3.ONE * 0.01, 0.22).set_ease(Tween.EASE_IN)
	tw.tween_callback(holder.queue_free)


## Qué festejo sale cuando el jugador o mete una propia ("" = ninguno): el que eligió en
## Ajustes, o uno al azar.
func _festejo_kind(o: int) -> String:
	var kind: String = Festejos.KINDS.pick_random()
	if not shooters[o].is_bot:
		var pref := _festejo_pref(o)
		if pref == "ninguno":
			return ""
		if pref in Festejos.KINDS:
			kind = pref
		else:
			# AL AZAR: solo entre los que tienes; sin ninguno, no hay festejo
			var mine: Array = Festejos.KINDS.filter(func(k) -> bool: return _festejo_owned(o, String(k)))
			kind = String(mine.pick_random()) if not mine.is_empty() else ""
	return kind


func _festejo_owned(_o: int, k: String) -> bool:
	return GameConfig.owns_festejo(k)


func _festejo_pref(_o: int) -> String:
	return GameConfig.festejo


func _fly_to_tray(pk: Vector2, entry: Dictionary) -> void:
	if String(entry["kind"]) != "ball":
		return
	var o := int(entry["owner"])
	if o < 0 or o >= _trays.size() or not is_instance_valid(_trays[o]):
		return
	var dot: TrayDot = _dot_pool.pop_back() if not _dot_pool.is_empty() else null
	if dot == null or not is_instance_valid(dot):
		dot = TrayDot.new()
		hud.add_child(dot)
	dot.color = shooters[o].marble_color
	dot.queue_redraw()
	dot.visible = true
	dot.scale = Vector2.ONE
	var from := camera.unproject_position(Vector3(pk.x, 0.3, pk.y))
	dot.position = from - Vector2(12, 12)
	var to := _bottle_mouth(o) - Vector2(12, 12)
	var col := shooters[o].marble_color
	var tw := dot.create_tween()
	tw.tween_property(dot, "scale", Vector2.ONE * 1.4, 0.12)
	tw.tween_property(dot, "position", to, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(dot, "scale", Vector2.ONE, 0.45)
	tw.tween_callback(func() -> void:
		if o < _bottles.size() and is_instance_valid(_bottles[o]):
			_bottles[o].add_marble(col)
		dot.visible = false
		_dot_pool.append(dot))


func _pending_count(o: int) -> int:
	var n := 0
	for e in _shot_pocketed:
		if String(e["kind"]) == "ball" and int(e["owner"]) == o:
			n += 1
	return n


var _dot_pool: Array[TrayDot] = []


class TrayDot extends Control:
	var color := Color.WHITE
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(24, 24)
		pivot_offset = Vector2(12, 12)
	func _draw() -> void:
		draw_circle(Vector2(12, 12), 11.0, Color(0.04, 0.05, 0.12))
		draw_circle(Vector2(12, 12), 9.0, color)


## Estrella de impacto: rayitas blancas que salen del choque (2D sobre la mesa).
## Choque entre canicas: cuñas blancas hacia atrás del golpe y corona de polvo (antes: aro + resplandor).
## La que salió más rápido es la que recibió el golpe; las cuñas salen en sentido contrario a ella.
func _hit_dust(pos: Vector3, power: float, a: Marble, b: Marble) -> void:
	if power < 0.12:
		return
	var spray := Vector3.ZERO
	if a and b and is_instance_valid(a) and is_instance_valid(b):
		# la golpeada es la que se aleja más de la otra por la línea de centros (sirve antes o después
		# de que la física resuelva el choque, y aunque la que pega rebote hacia atrás)
		var ab := b.global_position - a.global_position
		ab.y = 0.0
		var away_a := a.vis_vel().dot(-ab)
		var away_b := b.vis_vel().dot(ab)
		var struck := b if away_b >= away_a else a
		var other := a if struck == b else b
		spray = other.global_position - struck.global_position   # hacia atrás: de la golpeada a la que pega
		spray.y = 0.0
	_ensure_impact_fx()
	_impact_fx.dust_hit(pos, power, spray)


func _spawn_star(world_pos: Vector3, inten: float, col: Color = Color(1.0, 0.82, 0.25)) -> void:
	if inten < 0.25:
		return
	_ensure_impact_fx()
	_impact_fx.burst(world_pos, inten, col)


func _ensure_impact_fx() -> void:
	if _impact_fx == null or not is_instance_valid(_impact_fx):
		_impact_fx = ImpactFX.new()
		add_child(_impact_fx)
		_impact_fx.prewarm()


var _impact_fx: ImpactFX = null


var _stars_node: StarLayer = null


## Todas las estrellas de impacto se dibujan en UN solo nodo (sin crear/borrar nodos por choque).
func _star_layer() -> StarLayer:
	if _stars_node == null or not is_instance_valid(_stars_node):
		_stars_node = StarLayer.new()
		hud.add_child(_stars_node)
	return _stars_node


class StarLayer extends Node2D:
	const LIFE := 0.22
	const MAX := 24
	var _list: Array = []     # [pos, power, t, rays]

	func add(p: Vector2, power: float) -> void:
		if _list.size() >= MAX:
			_list.pop_front()
		var n := 7 + int(power * 4)
		var off := randf() * TAU
		var rays := PackedFloat32Array()
		for i in range(n):
			rays.append(off + TAU * float(i) / float(n) + randf_range(-0.2, 0.2))
			rays.append(randf_range(0.6, 1.0))
		_list.append([p, power, 0.0, rays])
		set_process(true)

	func _process(delta: float) -> void:
		# Tiempo real: la estrella se ve completa aunque haya hit-stop
		var dt := delta / maxf(Engine.time_scale, 0.05)
		for k in range(_list.size() - 1, -1, -1):
			_list[k][2] = float(_list[k][2]) + dt
			if float(_list[k][2]) >= LIFE:
				_list.remove_at(k)
		queue_redraw()
		if _list.is_empty():
			set_process(false)

	func _draw() -> void:
		for st in _list:
			var c: Vector2 = st[0]
			var power: float = st[1]
			var k := float(st[2]) / LIFE
			var rays: PackedFloat32Array = st[3]
			var reach := lerpf(18.0, 60.0 + 40.0 * power, sqrt(k))
			var inner := lerpf(6.0, reach * 0.75, k)
			var w := lerpf(5.0, 1.0, k)
			for r in range(0, rays.size(), 2):
				var d := Vector2.from_angle(rays[r])
				draw_line(c + d * inner, c + d * reach * rays[r + 1], Color(1, 1, 1, 1.0 - k * 0.6), w, true)
			if k < 0.35:
				draw_circle(c, lerpf(14.0, 4.0, k / 0.35) * (0.6 + power), Color(1, 1, 1, 0.9))


# ------------------------------------------------------------------ Mesas con forma

## Formas de mesa. En 1v1 (contra la IA y en línea) todas salen igual de seguido, y no se repite
## ninguna de las últimas RECENT_SHAPES: así los mapas raros salen tanto como los comunes.
const SHAPES := ["rect", "ovalo", "estadio", "hexagono", "cacahuate", "cruz", "octagono", "redondo", "cuadrado",
	"dona", "reloj", "pinball", "islas", "hex_plano", "muescas", "reloj_arena", "estufa",
	"mesa_l", "mesa_t", "estrella", "ruleta", "porteria", "navidad", "sarten"]
const NET_SKIP_SHAPES := ["sarten"]   # todavía no se sincronizan en línea (el hoyo que se mueve)
const RECENT_SHAPES := 8
static var _recent_shapes: Array = []
const SHAPES_IN_1V1 := true
var table_shape := "rect"
var _table_poly: PackedVector2Array = PackedVector2Array()


var force_shape := ""   # pruebas: fuerza una forma de mesa


func _pick_shape() -> String:
	if force_shape != "":
		return force_shape
	if _tuto_on:
		return "rect"
	# pruebas: `-- --mesa=navidad` fuerza una forma
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mesa="):
			return arg.trim_prefix("--mesa=")
	# pruebas: `-- --mesas_nuevas` saca solo las mesas nuevas
	if "--mesas_nuevas" in OS.get_cmdline_user_args():
		return String(["dona", "reloj", "estufa"].pick_random())
	if not SHAPES_IN_1V1:
		return "rect"
	return _fresh_shape()


## Una mesa al azar que no haya salido en las últimas partidas (todas con la misma probabilidad).
func _fresh_shape() -> String:
	var pool: Array = SHAPES.filter(func(k): return not _recent_shapes.has(k) and not (Lan.match_on and k in NET_SKIP_SHAPES))
	if pool.is_empty():
		pool = SHAPES.duplicate()
	var pick := String(pool.pick_random())
	_recent_shapes.append(pick)
	while _recent_shapes.size() > RECENT_SHAPES:
		_recent_shapes.pop_front()
	return pick


func _build_table(kind: String) -> void:
	table_shape = kind
	var hw := arena.half_width
	var hl := arena.half_length
	var W := hw - 0.15
	var H := hl - 0.15
	if kind in STRETCH_SHAPES:
		# añadido modular: la mesa sale más angosta o más corta cada partida
		W *= randf_range(0.8, 1.0)
		H *= randf_range(0.86, 1.0)
	var poly: Array = []
	var pk_raw: Array = []
	_center_obstacle_r = 0.0
	_rack_ring_r = 0.0
	_round_obs.clear()
	_mod_blocks.clear()
	_clear_table_extras()
	arena.christmas = kind == "navidad"
	_sarten_undo()
	_skin_table_undo()
	match kind:
		"jefe":
			# Arena del jefe (Racha Maldita): redonda, 4 hoyos y sin tapón (se necesita espacio para esquivar)
			var rj := minf(W, H)
			for i in range(44):
				var a := TAU * float(i) / 44.0
				poly.append(Vector2(cos(a), sin(a)) * rj)
			for deg in [45.0, 135.0, 225.0, 315.0]:
				pk_raw.append(Vector2.from_angle(deg_to_rad(deg)) * rj)
		"sarten":
			# LA SARTÉN: redonda, 2 hoyos que cambian de lugar cada 2 turnos y huevos que frenan
			var rs := minf(W, H)
			for i in range(44):
				var a := TAU * float(i) / 44.0
				poly.append(Vector2(cos(a), sin(a)) * rs)
			_sarten_r = rs
			var a0 := randf() * TAU
			pk_raw = [Vector2.from_angle(a0) * (rs - 2.6), Vector2.from_angle(a0 + PI + randf_range(-0.6, 0.6)) * (rs - 2.6)]
		"dona":
			# Isla grande al centro: hay que rodearla con rebotes
			for i in range(44):
				var a := TAU * float(i) / 44.0
				poly.append(Vector2(cos(a) * W, sin(a) * H))
			for deg in [45.0, 135.0, 225.0, 315.0, 90.0, 270.0]:
				var a2 := deg_to_rad(deg)
				pk_raw.append(Vector2(cos(a2) * W, sin(a2) * H))
			_center_obstacle_r = 3.0
		"reloj_arena":
			# Reloj de arena: dos salas anchas y un pasillo angosto en medio
			var wz := 3.6
			var cz2 := 2.4
			poly = [Vector2(-W, -H), Vector2(W, -H), Vector2(W, -H * 0.38), Vector2(wz, -cz2), Vector2(wz, cz2),
				Vector2(W, H * 0.38), Vector2(W, H), Vector2(-W, H), Vector2(-W, H * 0.38), Vector2(-wz, cz2),
				Vector2(-wz, -cz2), Vector2(-W, -H * 0.38)]
			pk_raw = [Vector2(-W, -H), Vector2(W, -H), Vector2(W, H), Vector2(-W, H), Vector2(wz, 0), Vector2(-wz, 0)]
		"reloj":
			# EL RELOJ: mesa ovalada con carátula al centro y una manecilla que barre
			for i in range(44):
				var a := TAU * float(i) / 44.0
				poly.append(Vector2(cos(a) * W, sin(a) * H))
			for deg in [45.0, 135.0, 225.0, 315.0, 90.0, 270.0]:
				var a2 := deg_to_rad(deg)
				pk_raw.append(Vector2(cos(a2) * W, sin(a2) * H))
			_center_obstacle_r = CLOCK_HUB_R
			_rack_ring_r = CLOCK_HAND_LEN + R + 1.0
		"navidad":
			# NAVIDAD: mesa nevada con un pino al centro (tapón) y regalos que estorban
			poly = [Vector2(-W, -H), Vector2(W, -H), Vector2(W, H), Vector2(-W, H)]
			pk_raw = poly.duplicate()
			pk_raw.append(Vector2(W, 0))
			pk_raw.append(Vector2(-W, 0))
			_center_obstacle_r = PINE_R
		"estufa":
			# LA ESTUFA: rectángulo con 4 hornillas; cada turno se prenden 1 o 2
			poly = [Vector2(-W, -H), Vector2(W, -H), Vector2(W, H), Vector2(-W, H)]
			pk_raw = poly.duplicate()
			pk_raw.append(Vector2(W, 0))
			pk_raw.append(Vector2(-W, 0))
		"pinball":
			# Cancha de pinball: arriba curva y dos "resorteras" abajo que rebotan durísimo
			# la curva queda lejos del jugador (arriba en pantalla) y las resorteras cerca
			var cz3 := H - W
			poly = [Vector2(W, H), Vector2(-W, H)]
			for i in range(23):
				var a := PI + PI * float(i) / 22.0
				poly.append(Vector2(cos(a) * W, -cz3 + sin(a) * W))
			pk_raw = [Vector2(-W, H), Vector2(W, H), Vector2(W, H * 0.05), Vector2(-W, H * 0.05), Vector2(0, -H)]
		"islas":
			# Dos islas separadas por una barda; solo se pasa por los portales de las orillas
			poly = [Vector2(-W, -H), Vector2(W, -H), Vector2(W, H), Vector2(-W, H)]
			pk_raw = poly.duplicate()
			pk_raw.append(Vector2(0, 2.6))
			pk_raw.append(Vector2(0, -2.6))
		"redondo":
			# Mesa redonda con un tapón al centro (las canicas arrancan en anillo alrededor)
			var rr := minf(W, H)
			for i in range(44):
				var a := TAU * float(i) / 44.0
				poly.append(Vector2(cos(a), sin(a)) * rr)
			for deg in [45.0, 135.0, 225.0, 315.0]:
				pk_raw.append(Vector2.from_angle(deg_to_rad(deg)) * rr)
			_center_obstacle_r = 1.5
		"mesa_l", "mesa_t", "estrella":
			# L (una esquina mordida), T (barra y tronco) y estrella: cambian de tamaño cada partida
			var md := _shaped_table(kind, W, H)
			poly = md["poly"]
			pk_raw = md["pk"]
		"ruleta", "doble_piso":
			# rectángulo; la ruleta (al centro) y la plataforma (a la izquierda) las pone _build_table_extras
			poly = [Vector2(-W, -H), Vector2(W, -H), Vector2(W, H), Vector2(-W, H)]
			pk_raw = poly.duplicate()
			pk_raw.append(Vector2(W, 0))
			if kind == "ruleta":
				pk_raw.append(Vector2(-W, 0))
				_rack_ring_r = RULETA_R + R + 1.0   # el acomodo rodea el disco (que se vea y no gire al tirar)
		"porteria":
			# Sin hoyos en las esquinas: en cada cabecera la banda se abre en una portería (un hueco
			# de GOAL_HW de medio ancho y GOAL_D de fondo) con la red 3D encima. Adentro van 3 hoyos
			# que cubren todo el hueco: la canica que cruza la línea de gol entra.
			var gl := H - GOAL_D
			poly = [Vector2(-W, -gl), Vector2(-GOAL_HW, -gl), Vector2(-GOAL_HW, -H), Vector2(GOAL_HW, -H),
				Vector2(GOAL_HW, -gl), Vector2(W, -gl), Vector2(W, gl), Vector2(GOAL_HW, gl), Vector2(GOAL_HW, H),
				Vector2(-GOAL_HW, H), Vector2(-GOAL_HW, gl), Vector2(-W, gl)]
			for sz in [-1.0, 1.0]:
				for gx in [-1.9, 0.0, 1.9]:
					pk_raw.append(Vector2(gx, sz * (H - GOAL_D * 0.45)))
		"cuadrado":
			# Cuadrado con 3 bumpers en triángulo al centro
			var q := minf(W, H)
			poly = [Vector2(-q, -q), Vector2(q, -q), Vector2(q, q), Vector2(-q, q)]
			pk_raw = poly.duplicate()
		"ovalo":
			for i in range(44):
				var a := TAU * float(i) / 44.0
				poly.append(Vector2(cos(a) * W, sin(a) * H))
			for deg in [55.0, 125.0, 235.0, 305.0, 0.0, 180.0]:
				var a2 := deg_to_rad(deg)
				pk_raw.append(Vector2(cos(a2) * W, sin(a2) * H))
		"estadio":
			var cz := H - W
			for i in range(21):
				var a := PI * float(i) / 20.0
				poly.append(Vector2(cos(a) * W, cz + sin(a) * W))
			for i in range(21):
				var a := PI + PI * float(i) / 20.0
				poly.append(Vector2(cos(a) * W, -cz + sin(a) * W))
			pk_raw = [Vector2(0, H), Vector2(0, -H), Vector2(W, cz), Vector2(-W, cz), Vector2(W, -cz), Vector2(-W, -cz)]
		"hex_plano":
			# Hexágono con arriba/abajo planos y picos a los lados
			var tw := W * 0.5
			poly = [Vector2(-tw, -H), Vector2(tw, -H), Vector2(W, 0), Vector2(tw, H), Vector2(-tw, H), Vector2(-W, 0)]
			pk_raw = poly.duplicate()
		"muescas":
			# Rectángulo con dos "bahías" que entran desde las bandas laterales (simetría de giro):
			# tapan tiros directos y hay que rodearlas
			var nz := H * 0.36          # centro de cada muesca
			var nh := 1.5               # medio ancho de la muesca
			var nd := W * 0.5           # qué tanto entra
			poly = [Vector2(-W, -H), Vector2(W, -H), Vector2(W, nz - nh), Vector2(W - nd, nz - nh), Vector2(W - nd, nz + nh),
				Vector2(W, nz + nh), Vector2(W, H), Vector2(-W, H), Vector2(-W, -nz + nh), Vector2(-W + nd, -nz + nh),
				Vector2(-W + nd, -nz - nh), Vector2(-W, -nz - nh)]
			pk_raw = [Vector2(-W, -H), Vector2(W, -H), Vector2(W, H), Vector2(-W, H), Vector2(-W, nz), Vector2(W, -nz)]
		"hexagono":
			poly = [Vector2(0, -H), Vector2(W, -H * 0.45), Vector2(W, H * 0.45), Vector2(0, H), Vector2(-W, H * 0.45), Vector2(-W, -H * 0.45)]
			pk_raw = poly.duplicate()
		"cacahuate":
			var rc := W
			var cz := minf(H - rc, rc * 0.5)   # cintura ancha: el rombo cabe en medio
			var wa := asin(clampf(cz / rc, -1.0, 1.0))   # ángulo del cruce de los círculos
			# lóbulo de arriba (z positivo): de -wa a PI+wa pasando por arriba
			for i in range(23):
				var a := -wa + (PI + 2.0 * wa) * float(i) / 22.0
				poly.append(Vector2(cos(a) * rc, cz + sin(a) * rc))
			for i in range(23):
				var a := PI - wa + (PI + 2.0 * wa) * float(i) / 22.0
				poly.append(Vector2(cos(a) * rc, -cz + sin(a) * rc))
			pk_raw = [Vector2(0, cz + rc), Vector2(0, -(cz + rc))]
			for sz in [1.0, -1.0]:
				for sx in [1.0, -1.0]:
					pk_raw.append(Vector2(sx * rc * 0.72, sz * (cz + rc * 0.7)))
		"cruz":
			var a := H * 0.30
			var b := W * 0.55
			poly = [Vector2(-b, -H), Vector2(b, -H), Vector2(b, -a), Vector2(W, -a), Vector2(W, a), Vector2(b, a),
				Vector2(b, H), Vector2(-b, H), Vector2(-b, a), Vector2(-W, a), Vector2(-W, -a), Vector2(-b, -a)]
			pk_raw = [Vector2(0, H), Vector2(0, -H), Vector2(W, 0), Vector2(-W, 0)]
		"octagono":
			var c := 3.2
			poly = [Vector2(-W + c, -H), Vector2(W - c, -H), Vector2(W, -H + c), Vector2(W, H - c),
				Vector2(W - c, H), Vector2(-W + c, H), Vector2(-W, H - c), Vector2(-W, -H + c)]
			pk_raw = [Vector2(W - c * 0.5, H - c * 0.5), Vector2(-W + c * 0.5, H - c * 0.5),
				Vector2(W - c * 0.5, -H + c * 0.5), Vector2(-W + c * 0.5, -H + c * 0.5), Vector2(W, 0), Vector2(-W, 0)]
		_:
			table_shape = "rect"
	pockets.clear()
	if table_shape == "rect":
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				pockets.append(Vector2(sx * (hw - POCKET_EDGE), sz * (hl - POCKET_EDGE)))
		if randf() < 0.5:
			pockets.append(Vector2(-(hw - POCKET_EDGE + 0.25), 0.0))
			pockets.append(Vector2(hw - POCKET_EDGE + 0.25, 0.0))
		_table_poly = PackedVector2Array()
	else:
		for q in pk_raw:
			var v: Vector2 = q
			if (kind == "islas" and absf(v.x) < 0.1) or kind == "porteria":
				pockets.append(v)
			else:
				pockets.append(_pocket_clear_of_rails(v - v.normalized() * POCKET_EDGE, poly))
		_table_poly = PackedVector2Array(poly)
	_place_mod_blocks(W, H)
	arena.setup_billiard_table(pockets, POCKET_R)
	arena.set_table_shape(poly if table_shape != "rect" else [])
	arena.build_rail_blocks(poly if table_shape != "rect" else [])
	if _center_obstacle_r > 0.0:
		_spawn_center_plug(_center_obstacle_r)
	if table_shape == "cuadrado":
		# 3 bumpers en triángulo al centro (con 4 tapaban los 4 hoyos). Una punta hacia cada
		# banda de los lados para que quede parejo para los dos jugadores; los hoyos quedan libres.
		var r3 := minf(W, H) * 0.42
		for c in [Vector2(r3, 0.0), Vector2(-r3 * 0.5, r3 * 0.866), Vector2(-r3 * 0.5, -r3 * 0.866)]:
			arena.spawn_bumper(c)
			_round_obs.append({"c": c, "r": 1.0})
	_build_table_props()
	if table_shape == "rect":
		_set_rect_walls()
	else:
		_set_poly_walls(poly)
	_build_table_extras(poly)
	match table_shape:
		"reloj":
			_build_clock()
		"estufa":
			_build_stove(W, H)
	_frame_camera(poly if table_shape != "islas" else [])
	# Casas de las tiradoras: sobre el eje largo, a 3.5 de la banda
	var from_y := 1.0 if table_shape == "islas" else 0.0
	var up := _reach_along(from_y, 1.0)
	var dn := _reach_along(from_y, -1.0)
	_home = [Vector2(0.0, up - 3.5), Vector2(0.0, -(dn - 3.5))]


## Qué tan lejos llega la mesa por el eje largo (hacia arriba sgn=1 o abajo sgn=-1) desde el centro.
## Si el rayo pasa justo por una esquina (la muesca de arriba de la ESTRELLA) se cuela entre las dos
## bandas y no pega con nada: daba 80 y las tiradoras salían fuera de la mesa. Por eso se tiran tres
## rayos un poquito separados y se queda el más corto, sin pasar del largo de la mesa.
func _reach_along(from_y: float, sgn: float) -> float:
	var best := INF
	for dx in [0.0, 0.08, -0.08]:
		var t := float(_cast(Vector2(dx, from_y * sgn), Vector2(0, sgn), null)["t"])
		best = minf(best, t)
	return minf(best + from_y, arena.half_length)


## Empuja el hoyo hacia dentro hasta que quede a POCKET_EDGE de TODAS las bandas
## (en esquinas agudas el hoyo quedaba medio metido bajo la banda y se veía tapado).
const POCKET_EDGE := 1.4    # el hoyo ya no va pegado a la banda


func _pocket_clear_of_rails(v: Vector2, poly: Array) -> Vector2:
	if poly.size() < 3:
		return v
	for _it in range(24):
		var worst := 99.0
		var push := Vector2.ZERO
		for i in range(poly.size()):
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var cp := Geometry2D.get_closest_point_to_segment(v, a, b)
			var d := cp.distance_to(v)
			if not Geometry2D.is_point_in_polygon(v, PackedVector2Array(poly)):
				d = -d
			if d < worst:
				worst = d
				push = (v - cp).normalized() if d > 0.001 else -v.normalized()
				if d < 0.0:
					push = -push
		if worst >= POCKET_EDGE - 0.01:
			break
		v += push * (POCKET_EDGE - worst) * 0.6
	return v


func _inside_table(c: Vector2, margin: float) -> bool:
	if _table_poly.is_empty():
		return absf(c.x) <= arena.half_width - margin and absf(c.y) <= arena.half_length - margin
	if not Geometry2D.is_point_in_polygon(c, _table_poly):
		return false
	for i in range(_table_poly.size()):
		var a := _table_poly[i]
		var b := _table_poly[(i + 1) % _table_poly.size()]
		if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) < margin:
			return false
	return true


var balls_per_player: int = 5


## Acomodo inicial: triángulo/rombo al centro, o anillo alrededor del centro si hay algo ahí.
func _rack_spots(total: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var sp := 2.0 * R + 0.16
	if table_shape == "islas":
		# media carga en cada isla
		var half := total / 2
		table_shape = "rect"
		var a := _rack_spots(half)
		var b := _rack_spots(total - half)
		table_shape = "islas"
		for v in a:
			out.append(v + Vector2(0, 7.0))
		for v in b:
			out.append(v + Vector2(0, -7.0))
		return out
	if _center_obstacle_r > 0.0 or _rack_ring_r > 0.0:
		var ring_r := _rack_ring_r if _rack_ring_r > 0.0 else _center_obstacle_r + R + 1.1
		for i in range(total):
			var a := TAU * float(i) / float(total) + PI * 0.5
			var rr := ring_r + (0.0 if i % 2 == 0 else 0.0)
			out.append(Vector2(cos(a), sin(a)) * maxf(rr, float(total) * sp / TAU))
		return out
	# filas que crecen y luego bajan (rombo) hasta juntar `total`
	var rows: Array[int] = []
	var left := total
	var w := 1
	var growing := true
	while left > 0:
		var n := mini(w, left)
		rows.append(n)
		left -= n
		if growing and w >= 4:
			growing = false
		w += 1 if growing else -1
		w = maxi(w, 1)
	for ri in range(rows.size()):
		var z := (float(ri) - float(rows.size() - 1) * 0.5) * sp * 0.9
		for j in range(rows[ri]):
			out.append(Vector2((float(j) - float(rows[ri] - 1) * 0.5) * sp, z))
	return out


## Qué tan lejos del centro del hoyo puede pasar una canica rápida y todavía entrar: justo en
## POCKET_FAST cabe casi todo el hoyo; a velocidad máxima hay que ir bien al centro.
func _spit_margin(spd: float) -> float:
	return POCKET_R * lerpf(0.45, 0.2, clampf((spd - POCKET_FAST) / 23.0, 0.0, 1.0))


## Rebote en el labio del hoyo: golpe seco, estrella y "¡ESCUPIDA!" (en línea el host se lo manda al otro).
func _rattle_fx(m: Marble, pos: Vector3) -> void:
	juice.play_rock_sfx(0.6)
	_spawn_star(pos, 0.5)
	var at := m.global_position if is_instance_valid(m) else pos
	juice.spawn_onomatopoeia(camera.unproject_position(at + Vector3(0, 1, 0)), "¡ESCUPIDA!", UiKit.CORAL)


## Un rebote "fuerte y chueco" por canica por tiro, para que no se quede vibrando en el labio.
var _rattled: Dictionary = {}
func _rattle_ok(m: Marble) -> bool:
	var id := m.get_instance_id()
	var now := Time.get_ticks_msec()
	if now - int(_rattled.get(id, 0)) < 250:
		return false
	_rattled[id] = now
	return true


var _center_obstacle_r: float = 0.0
var _rack_ring_r: float = 0.0   # radio del anillo inicial si no es el del tapón (El Reloj)


## Nada atraviesa los obstáculos redondos "duros" (tapón, dona, moneda pesada, eje del reloj):
## si una canica quedó adentro (tiro muy rápido), se saca a la orilla y rebota hacia afuera.
func _enforce_round_obs() -> void:
	for ob in _round_obs:
		if not bool(ob.get("hard", false)):
			continue
		var c: Vector2 = ob["c"]
		var rr: float = float(ob["r"]) + R
		for m in _table_marbles():
			if m.freeze or m.collision_mask == 0 or m.ghost_active:
				continue
			var d := Vector2(m.global_position.x, m.global_position.z) - c
			var dl := d.length()
			if dl >= rr - 0.03:
				continue
			var n := d / dl if dl > 0.001 else Vector2(0, 1)
			m.global_position = Vector3(c.x + n.x * (rr + 0.02), m.global_position.y, c.y + n.y * (rr + 0.02))
			var v := Vector2(m.linear_velocity.x, m.linear_velocity.z)
			if v.dot(n) < 0.0:
				v -= 2.0 * v.dot(n) * n
			m.linear_velocity = Vector3(v.x * 0.95, m.linear_velocity.y, v.y * 0.95)


# ------------------------------------------------------------------ Mesas con gimmick: Dona, Reloj, Estufa, Pendiente

## LA DONA: la isla del centro es una dona (pan, glaseado rosa y chispitas).
func _build_donut_visual(body: Node3D, r: float) -> void:
	var bread := MeshInstance3D.new()
	var tb := TorusMesh.new()
	tb.inner_radius = r * 0.32
	tb.outer_radius = r
	tb.rings = 40
	tb.ring_segments = 16
	bread.mesh = tb
	bread.scale = Vector3(1, 0.62, 1)
	bread.position.y = 0.45
	bread.material_override = arena.make_prop_material(Color(0.86, 0.58, 0.3))
	body.add_child(bread)
	var icing := MeshInstance3D.new()
	var ti := TorusMesh.new()
	ti.inner_radius = r * 0.38
	ti.outer_radius = r * 0.93
	ti.rings = 40
	ti.ring_segments = 16
	icing.mesh = ti
	icing.scale = Vector3(1, 0.5, 1)
	icing.position.y = 0.7
	icing.material_override = arena.make_prop_material(Color(1.0, 0.55, 0.75))
	body.add_child(icing)
	var cols := [Color(1, 0.95, 0.3), Color(0.4, 0.85, 1.0), Color(1, 1, 1), Color(0.5, 1.0, 0.55), Color(0.75, 0.45, 1.0)]
	for i in range(26):
		var a := randf() * TAU
		var rad := randf_range(r * 0.45, r * 0.85)
		var sp := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.08, 0.38)
		sp.mesh = bm
		sp.position = Vector3(cos(a) * rad, 1.0, sin(a) * rad)
		sp.rotation.y = randf() * TAU
		var mt := StandardMaterial3D.new()
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mt.albedo_color = cols[i % cols.size()]
		sp.material_override = mt
		body.add_child(sp)
	# el último hijo respira (lo usa el tween del tapón)
	var breath := MeshInstance3D.new()
	body.add_child(breath)


## EL RELOJ: carátula en el piso, eje al centro (tapón) y manecilla que barre.
const CLOCK_HUB_R := 0.85
const CLOCK_HAND_LEN := 4.6
const CLOCK_SPEED := deg_to_rad(40.0)   # mientras ruedan las canicas
var _clock_hand: AnimatableBody3D = null


func _build_clock() -> void:
	var face_r := CLOCK_HAND_LEN + 0.7
	var face := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = face_r
	fm.bottom_radius = face_r
	fm.height = 0.02
	fm.radial_segments = 48
	face.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color = Color(1.0, 0.97, 0.88, 0.22)
	face.material_override = fmat
	face.position.y = 0.02
	add_child(face)
	_table_nodes.append(face)
	for i in range(12):
		var tick := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.22, 0.02, 0.9 if i % 3 == 0 else 0.5)
		tick.mesh = bm
		var tm := StandardMaterial3D.new()
		tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tm.albedo_color = Color(0.07, 0.04, 0.1, 0.8)
		tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tick.material_override = tm
		var a := TAU * float(i) / 12.0
		tick.position = Vector3(sin(a) * (face_r - 0.6), 0.04, -cos(a) * (face_r - 0.6))
		tick.rotation.y = -a
		add_child(tick)
		_table_nodes.append(tick)
	var hand := AnimatableBody3D.new()
	hand.sync_to_physics = true
	hand.set_meta("obstacle_type", "manecilla")
	hand.collision_layer = Marble.LAYER_SOLID_OBSTACLES
	hand.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.6
	pm.friction = 0.0
	hand.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 1.6, CLOCK_HAND_LEN - CLOCK_HUB_R)
	cs.shape = box
	cs.position = Vector3(0, 0.6, -(CLOCK_HUB_R + (CLOCK_HAND_LEN - CLOCK_HUB_R) * 0.5))
	hand.add_child(cs)
	var vis := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.55, 0.7, CLOCK_HAND_LEN - CLOCK_HUB_R)
	vis.mesh = hm
	vis.position = cs.position + Vector3(0, -0.15, 0)
	vis.material_override = arena.make_prop_material(Color(0.95, 0.3, 0.3))
	hand.add_child(vis)
	var tip := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(1.3, 1.1, 0.7)
	tip.mesh = pr
	tip.rotation = Vector3(-PI * 0.5, 0, 0)
	tip.position = Vector3(0, 0.45, -CLOCK_HAND_LEN - 0.3)
	tip.material_override = arena.make_prop_material(Color(0.95, 0.3, 0.3))
	hand.add_child(tip)
	hand.rotation.y = randf() * TAU
	arena.get_props_container().add_child(hand)
	_table_nodes.append(hand)
	_clock_hand = hand


## Cada turno la manecilla brinca una hora (tic).
func _clock_tick() -> void:
	if _clock_hand == null or not is_instance_valid(_clock_hand):
		return
	var tw := _clock_hand.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(_clock_hand, "rotation:y", _clock_hand.rotation.y - TAU / 12.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	juice.play_combo_clack(0.4, 0)


## LA ESTUFA: 4 hornillas; cada turno se prenden 1 o 2. Si una canica pasa por una prendida, sale disparada.
const BURNER_R := 1.7
var _burners: Array = []   # {c, lit, coils: Array[StandardMaterial3D], glow: MeshInstance3D}
var _burn_cd := {}


func _build_stove(W: float, H: float) -> void:
	for c in [Vector2(W * 0.5, H * 0.47), Vector2(-W * 0.5, H * 0.47), Vector2(W * 0.5, -H * 0.47), Vector2(-W * 0.5, -H * 0.47)]:
		var root := Node3D.new()
		add_child(root)
		root.position = Vector3(c.x, 0.0, c.y)
		_table_nodes.append(root)
		var base := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = BURNER_R
		bm.bottom_radius = BURNER_R
		bm.height = 0.03
		base.mesh = bm
		var bmat := StandardMaterial3D.new()
		bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bmat.albedo_color = Color(0.14, 0.12, 0.16)
		base.material_override = bmat
		base.position.y = 0.02
		root.add_child(base)
		var coils: Array = []
		for rr in [0.55, 1.05, 1.45]:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = rr - 0.1
			tm.outer_radius = rr + 0.1
			tm.rings = 32
			tm.ring_segments = 6
			ring.mesh = tm
			ring.scale = Vector3(1, 0.4, 1)
			ring.position.y = 0.06
			var cm := StandardMaterial3D.new()
			cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			cm.albedo_color = Color(0.32, 0.3, 0.34)
			ring.material_override = cm
			root.add_child(ring)
			coils.append(cm)
		var glow := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = BURNER_R + 0.35
		gm.bottom_radius = BURNER_R + 0.35
		gm.height = 0.01
		glow.mesh = gm
		var glm := StandardMaterial3D.new()
		glm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glm.albedo_color = Color(1.0, 0.35, 0.05, 0.0)
		glm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.material_override = glm
		glow.position.y = 0.05
		root.add_child(glow)
		_burners.append({"c": c, "lit": false, "coils": coils, "glow": glm})


func _stove_new_turn() -> void:
	if _burners.is_empty():
		return
	var idx := range(_burners.size())
	idx.shuffle()
	var n := 1 if randf() < 0.5 else 2
	for i in range(_burners.size()):
		_set_burner(i, idx.find(i) < n)


func _set_burner(i: int, on: bool) -> void:
	var b: Dictionary = _burners[i]
	b["lit"] = on
	for cm in b["coils"]:
		(cm as StandardMaterial3D).albedo_color = Color(1.0, 0.45, 0.1) if on else Color(0.32, 0.3, 0.34)
	var glm: StandardMaterial3D = b["glow"]
	glm.albedo_color.a = 0.5 if on else 0.0


func _tick_table_gimmicks(delta: float) -> void:
	# la manecilla barre mientras ruedan las canicas
	if _clock_hand and is_instance_valid(_clock_hand):
		_clock_hand.rotation.y -= CLOCK_SPEED * delta
	# las hornillas prendidas avientan lo que pasa encima
	if not _burners.is_empty():
		var now := Time.get_ticks_msec()
		var pulse := 0.4 + 0.15 * sin(float(now) * 0.012)
		for b in _burners:
			if not bool(b["lit"]):
				continue
			(b["glow"] as StandardMaterial3D).albedo_color.a = pulse
			var c: Vector2 = b["c"]
			for m in _table_marbles():
				if m.freeze:
					continue
				var d := Vector2(m.global_position.x, m.global_position.z) - c
				if d.length() > BURNER_R or now < int(_burn_cd.get(m.get_instance_id(), 0)):
					continue
				_burn_cd[m.get_instance_id()] = now + 900
				var v := Vector2(m.linear_velocity.x, m.linear_velocity.z)
				if v.length() < 0.5:
					continue
				_burn_marble(m)


## Hornilla prendida: agarra velocidad extra hacia donde ya iba y se prende en llamas.
func _burn_marble(m: Marble) -> void:
	var v := Vector2(m.linear_velocity.x, m.linear_velocity.z)
	var spd := v.length()
	if spd > 0.01:
		v = v / spd * minf(maxf(spd * 1.6, 14.0), 32.0)
		m.linear_velocity = Vector3(v.x, m.linear_velocity.y, v.y)
	m.set_burning(2.2)
	m.boost_trail(0.5)
	juice.spawn_impact_vfx(m.global_position, 0.8, Color(1.0, 0.5, 0.1), false)
	juice.spawn_onomatopoeia(camera.unproject_position(m.global_position + Vector3(0, 1, 0)), "¡EN LLAMAS!", Color(1.0, 0.55, 0.15))


var _round_obs: Array = []   # obstáculos redondos {c, r} (para el visor y para no aparecer encima)


func _spawn_center_plug(r: float) -> void:
	var body := StaticBody3D.new()
	body.set_meta("obstacle_type", "bumper")
	body.collision_layer = Marble.LAYER_SOLID_OBSTACLES
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.95
	pm.friction = 0.0
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r
	cyl.height = 2.0
	cs.shape = cyl
	cs.position.y = 0.6
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	if table_shape == "dona":
		_build_donut_visual(body, r)
		mi = body.get_child(body.get_child_count() - 1) as MeshInstance3D
	elif table_shape == "navidad":
		# el pino: choca como tapón redondo; las ramas de abajo quedan arriba de las canicas
		var pino: Node3D = PINE_SCRIPT.new()
		body.add_child(pino)
		mi.visible = false
		body.add_child(mi)
	elif table_shape == "reloj":
		# eje del reloj: tuerca oscura con tapa dorada
		var cmh := CylinderMesh.new()
		cmh.top_radius = r
		cmh.bottom_radius = r
		cmh.height = 1.3
		mi.mesh = cmh
		mi.position.y = 0.5
		mi.material_override = arena.make_prop_material(Color(0.25, 0.22, 0.3))
		body.add_child(mi)
		var capg := MeshInstance3D.new()
		var cmg := CylinderMesh.new()
		cmg.top_radius = r * 0.55
		cmg.bottom_radius = r * 0.55
		cmg.height = 1.45
		capg.mesh = cmg
		capg.position.y = 0.55
		capg.material_override = arena.make_prop_material(Color(1.0, 0.8, 0.25))
		body.add_child(capg)
	else:
		var cm := CylinderMesh.new()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = 1.1
		mi.mesh = cm
		mi.position.y = 0.4
		mi.material_override = arena.make_prop_material(Color(1.0, 0.80, 0.25))
		body.add_child(mi)
		var cap := MeshInstance3D.new()
		var cm2 := CylinderMesh.new()
		cm2.top_radius = r * 0.55
		cm2.bottom_radius = r * 0.55
		cm2.height = 1.2
		cap.mesh = cm2
		cap.position.y = 0.5
		cap.material_override = arena.make_prop_material(Color(1.0, 0.39, 0.38))
		body.add_child(cap)
	arena.get_props_container().add_child(body)
	_round_obs.append({"c": Vector2.ZERO, "r": r, "hard": true})
	# respira como la banda
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "scale", Vector3(1.04, 0.94, 1.04), 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_SINE)


# ------------------------------------------------------------------ Tazos: cambiazo, pintura, abducción, relevo, dados, petardo

var _petardo_armed := false
var _relevo_picking := false
var _paint: Dictionary = {}       # {c, r, owner, node}
var _dice_time: float = 0.0
var _dice_dir: Vector2 = Vector2.ZERO
var _dice_owner: int = -1


func _own_balls(p: int) -> Array[Marble]:
	var out: Array[Marble] = []
	for b in balls:
		if is_instance_valid(b) and not b.is_eliminated and int(ball_owner.get(b.get_instance_id(), -2)) == p:
			out.append(b)
	return out


func _poof(pos: Vector3, col: Color) -> void:
	juice.spawn_impact_vfx(pos, 0.7, col, false)
	_spawn_star(pos, 0.6)


## Cambiazo: cada una de tus canicas cambia de lugar con una del rival.
func _do_cambiazo() -> void:
	var mine := _own_balls(current)
	var theirs := _own_balls(1 - current)
	theirs.shuffle()
	for i in range(mini(mine.size(), theirs.size())):
		var a := mine[i]
		var b := theirs[i]
		var pa := a.global_position
		a.global_position = b.global_position
		b.global_position = pa
		_poof(a.global_position, TazoDB.get_color("cambiazo"))
		_poof(b.global_position, TazoDB.get_color("cambiazo"))
	juice.play_bumper_sfx(0.8)
	camera_rig.add_trauma(0.25, 0.0, Vector3.ZERO)


## Pintura: un bote cae en un lugar al azar y deja un charco del color del que lo usó.
func _drop_paint() -> void:
	_clear_paint()
	var c := _free_spot_near(Vector2(randf_range(-3.0, 3.0), randf_range(-5.0, 5.0)))
	var col := shooters[current].marble_color
	var puddle := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.4
	cm.bottom_radius = 2.4
	cm.height = 0.02
	puddle.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.55)
	puddle.material_override = mat
	add_child(puddle)
	puddle.global_position = Vector3(c.x, 0.03, c.y)
	puddle.scale = Vector3(0.05, 1, 0.05)
	# el bote cae del cielo
	var bucket := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.7
	bm.bottom_radius = 0.55
	bm.height = 1.0
	bucket.mesh = bm
	bucket.material_override = arena.make_prop_material(col)
	add_child(bucket)
	bucket.global_position = Vector3(c.x, 14.0, c.y)
	var tw := create_tween()
	tw.tween_property(bucket, "global_position:y", 0.5, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func() -> void:
		juice.spawn_impact_vfx(Vector3(c.x, 0.3, c.y), 1.0, col, true)
		juice.play_pocket_pop()
		camera_rig.add_trauma(0.3, 0.0, Vector3.ZERO)
		juice.haptic(40)
		bucket.queue_free())
	tw.tween_property(puddle, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_paint = {"c": c, "r": 2.4, "owner": current, "node": puddle}


func _tick_paint() -> void:
	if _paint.is_empty():
		return
	var o: int = _paint["owner"]
	for b in balls:
		if not is_instance_valid(b) or b.is_eliminated:
			continue
		if int(ball_owner.get(b.get_instance_id(), -2)) != 1 - o:
			continue
		if Vector2(b.global_position.x, b.global_position.z).distance_to(_paint["c"]) < float(_paint["r"]):
			_convert_ball(b, o)


func _convert_ball(b: Marble, o: int) -> void:
	ball_owner[b.get_instance_id()] = o
	b.player_id = o
	var col := shooters[o].marble_color
	b.apply_style(b.style_id, col, col.lightened(0.4))
	b.hit_flash_white(0.1)
	_poof(b.global_position, col)
	juice.spawn_onomatopoeia(camera.unproject_position(b.global_position + Vector3(0, 1, 0)), "¡SPLASH!", col)


func _clear_paint() -> void:
	if not _paint.is_empty() and is_instance_valid(_paint["node"]):
		var n: Node3D = _paint["node"]
		var tw := n.create_tween()
		tw.tween_property(n, "scale", Vector3(0.01, 1, 0.01), 0.3)
		tw.tween_callback(n.queue_free)
	_paint = {}


## Abducción: un ovni recoge 2 de tus canicas y las deja junto a hoyos.
func _do_abduction() -> void:
	var mine := _own_balls(current)
	mine.sort_custom(func(a: Marble, b: Marble) -> bool: return _dist_to_pocket(a) > _dist_to_pocket(b))
	var take := mine.slice(0, mini(2, mine.size()))
	# los destinos se deciden antes de animar: el azar no se cruza con nada (en red sale igual)
	var tgts: Array[Vector2] = []
	for b in take:
		var pk := pockets[randi() % pockets.size()]
		var tgt := pk + (-pk).normalized() * (POCKET_R + 1.4)
		if not _spot_ok(tgt, arena.half_width - 0.8, arena.half_length - 0.8, b):
			tgt = _free_spot_near(tgt)
		tgts.append(tgt)
	# el mismo ovni del festejo (misma vista y mismo rayo), dibujado encima de la pantalla
	var edge := camera.unproject_position(Vector3(POCKET_R, 0.3, 0.0))
	var hole_px := edge.distance_to(camera.unproject_position(Vector3(0.0, 0.3, 0.0))) * 2.0
	var rig := Festejos.ufo_rig(hud, hole_px)
	rig._dot_r = clampf(hole_px * 0.22, 9.0, 16.0)
	var lift := Vector2(0, -170)
	if not take.is_empty():
		rig._ufo = camera.unproject_position((take[0] as Marble).global_position) + Vector2(-320, -260)
	for k in range(take.size()):
		var b: Marble = take[k]
		if not is_instance_valid(b):
			continue
		var tgt := tgts[k]
		var tgt3 := Vector3(tgt.x, R, tgt.y)
		var at := camera.unproject_position(b.global_position)
		var drop := camera.unproject_position(tgt3)
		b.freeze = true
		b.collision_layer = 0
		b.collision_mask = 0
		rig._col = b.marble_color
		rig._a = at
		var tw := rig.create_tween()
		tw.tween_property(rig, "_ufo", at + lift, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(rig, "_beam", 1.0, 0.1)
		tw.tween_callback(func() -> void:
			if is_instance_valid(b):
				b.visual.visible = false
			rig._dot = at
			rig._dot_on = true)
		tw.tween_property(rig, "_dot", at + lift + Vector2(0, 20), 0.3).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void:
			rig._dot_on = false
			if is_instance_valid(b):
				b.global_position = tgt3)
		tw.tween_property(rig, "_beam", 0.0, 0.08)
		tw.tween_property(rig, "_ufo", drop + lift, 0.45).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void:
			rig._a = drop
			rig._dot = drop + lift + Vector2(0, 20)
			rig._dot_on = true)
		tw.tween_property(rig, "_beam", 1.0, 0.08)
		tw.tween_property(rig, "_dot", drop, 0.22).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void: rig._dot_on = false)
		tw.tween_property(rig, "_beam", 0.0, 0.1)
		await tw.finished
		if is_instance_valid(b):
			b.visual.visible = true
			b.global_position = tgt3
			b.freeze = false
			b.collision_layer = Marble.LAYER_MAIN
			b.collision_mask = b.get_ground_collision_mask()
			b.linear_velocity = Vector3.ZERO
			_poof(b.global_position, TazoDB.get_color("abduccion"))
	if not is_instance_valid(rig):
		return
	var out := rig.create_tween()
	out.tween_property(rig, "_ufo", rig._ufo + Vector2(420, -420), 0.45).set_ease(Tween.EASE_IN)
	out.tween_callback(rig.queue_free)


func _dist_to_pocket(b: Marble) -> float:
	var xz := Vector2(b.global_position.x, b.global_position.z)
	var best := INF
	for pk in pockets:
		best = minf(best, xz.distance_to(pk))
	return best


## Relevo: el humano toca una de sus canicas; la IA escoge la más cerca de un hoyo.
func _begin_relevo(m: Marble) -> void:
	if m.is_bot:
		var mine := _own_balls(current)
		mine.sort_custom(func(a: Marble, b: Marble) -> bool: return _dist_to_pocket(a) < _dist_to_pocket(b))
		# mejor quedar lejos del hoyo para tirarle a la que está cerca: toma la más lejana
		_swap_with(m, mine[mine.size() - 1] as Marble)
		return
	if m.is_remote:
		_status_persist(tr("RELEVO: %s ESCOGE UNA CANICA") % _name(current), TazoDB.get_color("relevo"))
		return
	_relevo_picking = true
	_status_persist("TOCA UNA DE TUS CANICAS", TazoDB.get_color("relevo"))


func _try_relevo(screen_pos: Vector2) -> void:
	var hit: Variant = Plane(Vector3.UP, R).intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	if hit == null:
		return
	var xz := Vector2((hit as Vector3).x, (hit as Vector3).z)
	for b in _own_balls(current):
		if Vector2(b.global_position.x, b.global_position.z).distance_to(xz) < 1.3:
			_relevo_picking = false
			_status.visible = false
			_swap_with.call_deferred(shooters[current], b)   # diferido: ver _try_place_ball_in_hand
			return


func _swap_with(s: Marble, b: Marble) -> void:
	var ps := s.global_position
	s.global_position = b.global_position
	b.global_position = ps
	s.linear_velocity = Vector3.ZERO
	b.linear_velocity = Vector3.ZERO
	_poof(s.global_position, TazoDB.get_color("relevo"))
	_poof(b.global_position, TazoDB.get_color("relevo"))
	juice.play_bumper_sfx(0.7)


## Dados: dirección (8 flechas) y segundos (1 a 3). Tus canicas se deslizan hacia allá.
func _roll_dice() -> void:
	var dirs := [Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1)]
	# mientras ruedan no se puede tirar (si no, el tiro se comía el efecto de los dados)
	_dice_rolling = true
	is_dragging = false
	aim_visual.clear_aim()
	# dos dados físicos (modelo de Blender): ruedan, rebotan y el resultado es la cara de arriba.
	# Piso invisible que solo ven los dados (las canicas ni los sienten).
	var floor_b := StaticBody3D.new()
	floor_b.collision_layer = Dice3D.LAYER_DICE
	floor_b.collision_mask = 0
	var fcs := CollisionShape3D.new()
	fcs.shape = WorldBoundaryShape3D.new()
	floor_b.add_child(fcs)
	add_child(floor_b)
	var from := shooters[current].global_position
	var side := Vector3(1.2, 0, 0)
	var d1 := Dice3D.create("flecha", arena.make_prop_material)
	var d2 := Dice3D.create("puntos", arena.make_prop_material)
	var clack := func(v: float) -> void: juice.play_combo_clack(v, 0)
	for d in [d1, d2]:
		d.on_clack = clack
		add_child(d)
		for mb in _table_marbles():
			d.add_collision_exception_with(mb)
	d1.throw(from - side, Vector3(-2.0, 0, from.z * 0.25))
	d2.throw(from + side, Vector3(2.0, 0, from.z * 0.25))
	var owner_p := current
	while not ((not is_instance_valid(d1) or d1.done) and (not is_instance_valid(d2) or d2.done)):
		await get_tree().physics_frame
	var di: int = d1.value if is_instance_valid(d1) else randi() % 8
	var secs: int = d2.value if is_instance_valid(d2) else randi_range(1, 3)
	if is_instance_valid(d2):
		juice.spawn_callout(hud, camera.unproject_position(d2.global_position + Vector3(0, 1.8, 0)), tr("%d SEG") % secs, TazoDB.get_color("dados"))
	juice.haptic(15)
	await get_tree().create_timer(0.75).timeout
	for d in [d1, d2]:
		if is_instance_valid(d):
			d.vanish()
	floor_b.queue_free()
	_dice_rolling = false
	if state != State.AIMING:
		return
	_dice_dir = (dirs[di] as Vector2).normalized()
	_dice_time = float(secs)
	_dice_owner = owner_p
	is_dragging = false
	aim_visual.clear_aim()
	state = State.MOVING
	_shot_pocketed.clear()
	_ruleta_done = false
	_shot_hits = 0
	_shot_walls = 0
	_shot_elapsed = 0.0
	_quake_turn = true


var _dice_rolling := false


func _tick_dice(delta: float) -> void:
	if _dice_time <= 0.0:
		return
	_dice_time -= delta
	var v := Vector3(_dice_dir.x, 0.0, _dice_dir.y) * 7.0
	for b in _own_balls(_dice_owner):
		b.linear_velocity = b.linear_velocity.lerp(v, 0.25)


class DiceRoll extends Control:
	var final_dir := 0
	var final_secs := 1
	var _t := 0.0
	var _face_dir := 0
	var _face_secs := 1
	var _swap := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		size = Vector2(300, 150)
		position = get_viewport_rect().size * 0.5 - size * 0.5 - Vector2(0, 120)
		pivot_offset = size * 0.5

	func _process(delta: float) -> void:
		_t += delta / maxf(Engine.time_scale, 0.05)
		if _t < 0.9:
			_swap -= delta
			if _swap <= 0.0:
				_swap = 0.07
				_face_dir = randi() % 8
				_face_secs = randi_range(1, 3)
				rotation = randf_range(-0.12, 0.12)
		else:
			_face_dir = final_dir
			_face_secs = final_secs
			rotation = 0.0
			scale = Vector2.ONE * (1.0 + 0.25 * maxf(0.0, 1.0 - (_t - 0.9) * 6.0))
		if _t > 2.0:
			modulate.a = maxf(0.0, 1.0 - (_t - 2.0) * 4.0)
		if _t > 2.3:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		for i in range(2):
			var r := Rect2(Vector2(i * 160 + 10, 10), Vector2(130, 130))
			draw_style_box(UiBox.make(Color(0.97, 0.95, 0.9), 22, 8, 4), r)
			var c := r.get_center() - Vector2(0, 4)
			if i == 0:
				var a := -PI * 0.5 + TAU * float(_face_dir) / 8.0
				var d := Vector2.from_angle(a)
				var sd := Vector2(-d.y, d.x)
				var tip := c + d * 42.0
				draw_line(c - d * 34.0, c + d * 14.0, UiBox.INK, 14.0, true)
				draw_colored_polygon(PackedVector2Array([tip, c + d * 8.0 + sd * 24.0, c + d * 8.0 - sd * 24.0]), UiBox.INK)
			else:
				var f := UiKit.FONT
				var txt := "%ds" % _face_secs
				var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 64)
				draw_string(f, c + Vector2(-ts.x * 0.5, 22), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, UiBox.INK)


# ------------------------------------------------------------------ Números flotantes que viajan

var _shown_scores: Array = [0, 0]
var _fly_count: int = 0


func _card_center(i: int) -> Vector2:
	if i < floating_hud._cards.size():
		return (floating_hud._cards[i] as Control).get_global_rect().get_center()
	return Vector2(360, 60)


func _pop_card(i: int) -> void:
	if i >= floating_hud._cards.size():
		return
	var c: Control = floating_hud._cards[i]
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * 1.18, 0.07)
	tw.tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	juice.play_bounce_sfx(0.35, 1.8, -6.0)


func _fly_adrenaline(s: Marble, amount: int) -> void:
	if s.is_bot or floating_hud._tazo_bar == null:
		return
	var bar: Control = floating_hud._tazo_bar
	var tgt := bar.get_global_rect().position + Vector2(TazoBar.BAR_W * 0.5, TazoBar.METER_H * 0.5)
	var from := camera.unproject_position(s.global_position + Vector3(0, 1.2, 0))
	_float_number(from, "+%d" % amount, Color(1.0, 0.55, 0.2), 52, tgt, func() -> void:
		floating_hud.pulse_adrenaline())


## Número jugoso: brinca con rebote, se bambolea, flota tantito y vuela en curva a su destino.
func _float_number(from: Vector2, text: String, col: Color, size_px: int, to: Vector2, on_land: Callable) -> void:
	_fly_count += 1
	var n: FloatNum = _float_pool.pop_back() if not _float_pool.is_empty() else null
	if n == null or not is_instance_valid(n):
		n = FloatNum.new()
		hud.add_child(n)
	n.setup(text, col, size_px)
	n.visible = true
	n.position = from
	n.scale = Vector2.ZERO
	n.rotation = randf_range(-0.35, 0.35)
	var ctrl := from + Vector2(randf_range(-120, 120), -160)
	var tw := n.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(n, "scale", Vector2.ONE * 1.45, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(n, "rotation", 0.0, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "scale", Vector2.ONE, 0.12)
	tw.parallel().tween_property(n, "position", from + Vector2(0, -36), 0.32).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(t: float) -> void:
		var a := (from + Vector2(0, -36)).lerp(ctrl, t)
		var b := ctrl.lerp(to, t)
		n.position = a.lerp(b, t)
		n.scale = Vector2.ONE * lerpf(1.0, 0.55, t), 0.0, 1.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_fly_count -= 1
		_spawn_star_screen(to)
		n.visible = false
		_float_pool.append(n)
		if on_land.is_valid():
			on_land.call())


func _spawn_star_screen(p: Vector2) -> void:
	_star_layer().add(p, 0.35)


var _float_pool: Array[FloatNum] = []


class FloatNum extends Node2D:
	var _lbl: Label

	func setup(text: String, col: Color, size_px: int) -> void:
		if _lbl == null:
			_lbl = Label.new()
			add_child(_lbl)
		_lbl.text = text
		_lbl.add_theme_font_override("font", UiKit.FONT)
		_lbl.add_theme_font_size_override("font_size", size_px)
		_lbl.add_theme_color_override("font_color", col)
		_lbl.add_theme_color_override("font_outline_color", UiBox.INK)
		_lbl.add_theme_constant_override("outline_size", int(size_px * 0.22))
		_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
		_lbl.add_theme_constant_override("shadow_offset_y", 5)
		_lbl.reset_size()
		_lbl.position = -_lbl.size * 0.5


## La cámara se acerca a la mesa: las formas chicas se ven tan grandes como el rectángulo.
func _frame_camera(poly: Array) -> void:
	var half := Vector2(arena.half_width, arena.half_length)
	if poly.size() >= 3:
		half = Vector2.ZERO
		for p in poly:
			half.x = maxf(half.x, absf((p as Vector2).x))
			half.y = maxf(half.y, absf((p as Vector2).y))
	# banda + un respiro alrededor (misma proporción que el encuadre original)
	half += Vector2(1.7, 2.1)
	camera_rig.set_frame(half)


## Globito compacto bajo el nombre del Tazo: qué hace (mismo estilo que el de dejar presionado).
func _tazo_caption(id: String, col: Color) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.NAVY, 2.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var n := UiKit.label(TazoDB.get_display_name(id), 22, col.lightened(0.25), 7)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var l := UiKit.label(String(TazoDB.get_info(id).get("desc", "")), 18, UiKit.CREAM, 5)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 380
	v.add_child(l)
	hud.add_child(p)
	p.reset_size()
	var vs := get_viewport().get_visible_rect().size
	p.position = Vector2(vs.x * 0.5 - p.size.x * 0.5, 168)
	p.pivot_offset = Vector2(p.size.x * 0.5, 0)
	p.scale = Vector2(0.7, 0.7)
	p.rotation = -0.03
	var tw := p.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(p, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.25)
	tw.tween_callback(p.queue_free)


# ------------------------------------------------------------------ Entrada: las canicas se lanzan y se acomodan solas

var _toss_gen := 0


## Avienta las canicas desde tu lado de la mesa; cada una cae en arco a su lugar con su "clac".
func _toss_in(list: Array, msg: String) -> void:
	_toss_gen += 1
	var gen := _toss_gen
	state = State.INTRO
	_ensure_impact_fx()   # se prepara desde ya (compila el shader) para que el primer choque no dé tirón
	# escondidas desde el primer cuadro: empiezan en las botellas (antes se asomaban acomodadas)
	for b in list:
		if is_instance_valid(b):
			(b as Marble).visible = false
	if _drop_pending:
		_drop_pending = false
		arena.visible = false   # se destapa la pantalla con el puro suelo del nivel y luego cae la mesa
		await get_tree().process_frame
		if Transition.busy:
			await Transition.revealed
		if gen != _toss_gen or not is_inside_tree():
			return
		await _drop_table()
		if gen != _toss_gen or not is_inside_tree():
			return
	# las botellas empiezan llenas con las canicas de cada quien
	await get_tree().process_frame
	for o in range(_bottles.size()):
		if not is_instance_valid(_bottles[o]):
			continue
		var n := 0
		for b in list:
			if is_instance_valid(b) and int(ball_owner.get((b as Marble).get_instance_id(), -2)) == o:
				n += 1
		_bottles[o].clear()
		_bottles[o].fill(n, shooters[o].marble_color)
		_bottles[o].visible = shooters[o].visible
	await get_tree().create_timer(0.35).timeout
	if gen != _toss_gen:
		return
	var i := 0
	for b in list:
		if not is_instance_valid(b):
			continue
		var m: Marble = b
		var o2 := int(ball_owner.get(m.get_instance_id(), 0))
		var spot := m.global_position
		m.freeze = true
		m.collision_layer = 0
		m.collision_mask = 0
		m.global_position = _bottle_world(o2)
		m.visible = false
		_toss_one(m, spot, TOSS_GAP * i, gen, o2, i)
		i += 1
	await get_tree().create_timer(TOSS_GAP * i + 0.9).timeout
	if gen != _toss_gen or not is_inside_tree():
		return
	if _news_allowed():
		await NewsPanel.show_new(hud, _table_news())
	if gen != _toss_gen or not is_inside_tree():
		return
	if _wants_coin_flip():
		var handled: bool = await _coin_flip()
		if gen != _toss_gen or not is_inside_tree() or handled:
			return
	_flash_status(msg, Color.WHITE)
	_begin_turn()


var _drop_pending := false


## Inicio de partida: la mesa cae desde arriba (se ve grande y se va achicando, porque la cámara la ve
## desde arriba), rebota tantito con polvo y temblor, y luego aparecen las tiradoras.
func _drop_table() -> void:
	var hidden: Array[Marble] = []
	for c in marbles_container.get_children():
		if c is Marble and (c as Marble).visible:
			hidden.append(c)
			(c as Marble).visible = false
	var frozen: Array[bool] = []
	for m in hidden:
		frozen.append(m.freeze)
		m.freeze = true   # sin piso mientras la mesa va cayendo
	var cam_y := camera.global_position.y if is_instance_valid(camera) else 40.0
	var h := maxf(cam_y * 0.5, 6.0)
	arena.position.y = h
	arena.visible = true
	var tw := create_tween()
	tw.tween_property(arena, "position:y", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_inside_tree():
		return
	camera_rig.add_trauma(0.45, -2.5, Vector3.ZERO)
	var hw := arena.half_width
	var hl := arena.half_length
	for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(0, -1), Vector2(0, 1)]:
		juice.spawn_dust_puff(Vector3(k.x * hw, 0.0, k.y * hl), Vector3(k.x, 0.0, k.y), 1.0)
	var tw2 := create_tween()
	tw2.tween_property(arena, "position:y", h * 0.025, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw2.tween_property(arena, "position:y", 0.0, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw2.finished
	if not is_inside_tree():
		return
	arena.position.y = 0.0
	# las tiradoras (y especiales) aparecen con un brinquito de polvo
	for i in hidden.size():
		var m := hidden[i]
		if not is_instance_valid(m):
			continue
		m.freeze = frozen[i]
		m.visible = true
		juice.spawn_dust_puff(m.global_position, Vector3.ZERO, 0.6)
	await get_tree().create_timer(0.2).timeout


## Lo que trae esta mesa que podría ser nuevo para el jugador (ver NewsPanel.CATALOG).
func _table_news() -> Array:
	var out: Array = []
	for z in _zones:
		out.append(["zona_hielo", "zona_aceite", "zona_banda"][clampi(int(z["kind"]), 0, 2)])
	if _blink_idx >= 0:
		out.append("blink")
	if table_shape == "islas":
		out.append("portales")
	if table_shape == "pinball":
		out.append("pinball")
	if table_shape in ["dona", "reloj", "estufa", "ruleta", "porteria", "navidad", "sarten"]:
		out.append(table_shape)
	if not _mod_blocks.is_empty():
		out.append("paredes")
	for d in _specials.values():
		out.append(String(d["type"]))
	return out


## ¿Se echa volado para ver quién rompe? (los modos de un jugador no)
func _wants_coin_flip() -> bool:
	return true


## Volado con la moneda rancia: cara = tu foto, cruz = la del rival. Decide `current`.
## Devuelve true si ya no hay que llamar _begin_turn (un evento arrancó la jugada o se reinició).
var _active_coin: Node3D = null


func _coin_flip() -> bool:
	var gen := _toss_gen
	var coin := CoinFlip.new()
	add_child(coin)
	_active_coin = coin
	var cam_y := camera.global_position.y
	var base_y := 2.0
	var peak_y := minf(cam_y * 0.5, 14.0) * randf_range(0.8, 1.05)
	coin.position = Vector3(randf_range(-0.8, 0.8), base_y, randf_range(-0.8, 0.8))
	juice.play_combo_clack(0.5, 1)
	await coin.flip(current, GameConfig.avatar_tex(GameConfig.avatar_id), GameConfig.avatar_tex(_rival_avatar), base_y, peak_y)
	if gen != _toss_gen or not is_instance_valid(coin):
		return true
	juice.play_pocket_pop()
	juice.haptic(30)
	var sp := camera.unproject_position(coin.global_position + Vector3(0, 0, -2.2))
	juice.spawn_callout(hud, sp, "¡ROMPES TÚ!" if (current == 0 and GameConfig.game_mode == GameConfig.GameMode.VS_AI) else tr("¡ROMPE %s!") % _name(current), UiKit.YELLOW)
	await get_tree().create_timer(0.8).timeout
	if gen != _toss_gen or not is_instance_valid(coin):
		return true
	var ev := _roll_volado_event()
	if ev != "":
		return await _run_volado_event(ev, coin, gen)
	_shrink_coin(coin)
	return false


# ------------------------------------------------------------------ Eventos rancios del volado

const VOLADO_EVENT_CHANCE := 0.20   # en TOTAL (luego se elige uno de VOLADO_EVENTS)
const VOLADO_EVENTS := {
	"explota": ["NADIE ROMPE, LO HAGO YO", "La moneda revienta el triángulo"],
	"papeles": ["CAMBIO DE PAPELES", "Las tiradoras cambian de lugar"],
	"pesada": ["MONEDA PESADA", "Se queda en la mesa como bumper toda la partida"],
	"doble": ["TURNO DOBLE GRATIS", "Tu primer turno tiras 2 veces y +50 de adrenalina"],
	"resbalosa": ["MESA RESBALOSA", "Todo resbala los primeros 2 turnos"],
	"temblor": ["TEMBLOR", "La mesa tiembla a media tirada en los próximos 3 tiros"],
	"viento": ["VIENTO", "Sopla hacia un lado durante 3 tiros de cada uno"],
	"mosca": ["MOSCA", "Una mosca se para en una canica: no entra hasta que una tiradora le pegue"],
}
var _slip_turns := 0
static var _ev_cycle := -1
var _bonus_turn_p := -1   # TURNO DOBLE: ese jugador repite UNA vez en su primer turno
var _slip_overlay: MeshInstance3D = null


## Para probar: correr el juego con `-- --volado_evento` (siempre al azar) o `--volado_evento=pesada`.
func _roll_volado_event() -> String:
	if _tuto_on:
		return ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--volado_evento"):
			var parts := arg.split("=")
			if parts.size() > 1 and VOLADO_EVENTS.has(parts[1]):
				return parts[1]
			if parts.size() > 1 and parts[1] == "ciclo":   # uno distinto cada partida
				_ev_cycle += 1
				return String(VOLADO_EVENTS.keys()[_ev_cycle % VOLADO_EVENTS.size()])
			return String(VOLADO_EVENTS.keys().pick_random())
	if randf() < VOLADO_EVENT_CHANCE:
		return String(_event_pool().pick_random())
	return ""


## Los eventos que tienen sentido en esta mesa.
func _event_pool() -> Array:
	return VOLADO_EVENTS.keys().filter(func(id): return _volado_event_ok(String(id)))


func _volado_event_ok(id: String) -> bool:
	match id:
		"tapete_nuevo":
			return not _zones.is_empty() or _ice_center.x < 900.0 or _mud_on
		"hoyos_locos":
			return not table_shape in ["islas", "porteria"]
	return true


## La moneda "dice" el evento: globito chico que sale de ella (no tapa la mesa).
func _coin_says(id: String, coin: Node3D) -> void:
	var info: Array = VOLADO_EVENTS[id]
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiBox.make(UiKit.CREAM, 16, 5, 3))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var t := UiKit.label(String(info[0]), 26, UiKit.CORAL, 6)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var d := UiKit.label(String(info[1]), 20, Color.WHITE, 6)   # blanco con contorno negro: se lee mejor
	d.add_theme_color_override("font_outline_color", UiBox.INK)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 320
	v.add_child(d)
	var pad := Control.new()
	pad.custom_minimum_size.y = 10   # el labio del panel tapaba la última línea
	v.add_child(pad)
	var tail := BubbleTail.new()
	p.add_child(tail)
	hud.add_child(p)
	p.reset_size()
	var vs := get_viewport().get_visible_rect().size
	var cp := camera.unproject_position(coin.global_position)
	# arriba de la orilla de la moneda (no encima de su cara)
	var rim := camera.unproject_position(coin.global_position + Vector3(CoinFlip.RADIUS * coin.scale.x, 0, 0))
	var cr := rim.distance_to(cp)
	cp.y -= cr
	var pos := cp + Vector2(-p.size.x * 0.5, -p.size.y - 40.0)
	pos.x = clampf(pos.x, 12.0, vs.x - p.size.x - 12.0)
	pos.y = maxf(pos.y, 120.0)
	p.position = pos
	tail.tip = cp - pos
	tail.base_y = p.size.y - 4.0
	p.pivot_offset = Vector2(clampf(cp.x - pos.x, 0.0, p.size.x), p.size.y)
	p.scale = Vector2.ONE * 0.2
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.1)
	tw.tween_property(p, "modulate:a", 0.0, 0.2)
	tw.tween_callback(p.queue_free)
	# la moneda brinca como si hablara
	var hop := coin.create_tween()
	hop.tween_property(coin, "position:y", coin.position.y + 0.8, 0.12).set_ease(Tween.EASE_OUT)
	hop.tween_property(coin, "position:y", coin.position.y, 0.16).set_ease(Tween.EASE_IN)
	juice.play_bumper_sfx(0.6)
	juice.haptic(25)


## Colita del globito apuntando a la moneda.
class BubbleTail extends Control:
	var tip := Vector2.ZERO
	var base_y := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var bx := clampf(tip.x, 30.0, get_parent().size.x - 30.0)
		var a := Vector2(bx - 14, base_y)
		var b := Vector2(bx + 14, base_y)
		var t := Vector2(lerpf(bx, tip.x, 0.5), base_y + 34)
		draw_colored_polygon(PackedVector2Array([a + Vector2(-4, 0), b + Vector2(4, 0), t + Vector2(0, 6)]), UiBox.INK)
		draw_colored_polygon(PackedVector2Array([a, b, t]), UiKit.CREAM)


func _run_volado_event(id: String, coin: CoinFlip, gen: int) -> bool:
	_coin_says(id, coin)
	await get_tree().create_timer(1.1).timeout
	if gen != _toss_gen or not is_instance_valid(coin):
		return true
	match id:
		"explota":
			await _ev_explota(coin, gen)
			return true
		"papeles":
			_shrink_coin(coin)
			_ev_papeles()
		"pesada":
			await _ev_pesada(coin, gen)
		"doble":
			_shrink_coin(coin)
			_bonus_turn_p = current
			shooters[current].add_adrenaline(50)
			_fly_adrenaline(shooters[current], 50)
		"resbalosa":
			_shrink_coin(coin)
			_ev_resbalosa()
		"temblor":
			_shrink_coin(coin)
			_tremor_shots = 3
		"viento":
			_shrink_coin(coin)
			_start_wind()
		"mosca":
			_shrink_coin(coin)
			# en línea el host dice en qué canica (y se lo manda al otro)
			var pool: Array = balls.filter(func(b): return is_instance_valid(b) and not b.is_eliminated)
			if not pool.is_empty() and _is_authority():
				_set_fly(pool[randi() % pool.size()])
	await get_tree().create_timer(1.0).timeout
	return gen != _toss_gen


func _shrink_coin(coin: Node3D) -> void:
	var tw := coin.create_tween()
	tw.tween_property(coin, "scale", Vector3.ONE * 0.01, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(coin.queue_free)


## La moneda cae sobre el triángulo y revienta: es el tiro de ruptura del que ganó el volado.
func _ev_explota(coin: Node3D, gen: int) -> void:
	var c := Vector3.ZERO
	var n := 0
	for b in balls:
		if is_instance_valid(b) and not b.is_eliminated:
			c += b.global_position
			n += 1
	if n > 0:
		c /= float(n)
	c.y = R
	var tw := coin.create_tween()
	tw.tween_property(coin, "position", Vector3(c.x, coin.position.y + 3.0, c.z), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(coin, "position", Vector3(c.x, 0.4, c.z), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if gen != _toss_gen:
		return
	if is_instance_valid(coin):
		coin.queue_free()
	_ensure_impact_fx()
	_impact_fx.kaboom(c, 4.0, 1.1)
	camera_rig.add_trauma(0.6, 0.0, Vector3.ZERO)
	juice.trigger_hitstop(0.06)
	juice.haptic(80)
	for m in balls:
		if not is_instance_valid(m) or m.is_eliminated:
			continue
		var d := m.global_position - c
		d.y = 0.0
		var dist := d.length()
		var dir := d.normalized() if dist > 0.05 else Vector3(cos(randf() * TAU), 0, sin(randf() * TAU))
		m.linear_velocity = dir * (randf_range(16.0, 24.0) * clampf(1.2 - dist / 6.0, 0.4, 1.0))
	# se resuelve como el terremoto: lo que caiga cuenta para su dueño y luego tira el que ganó
	_quake_turn = true
	_shot_pocketed.clear()
	_ruleta_done = false
	_shot_hits = 0
	_shot_walls = 0
	_shot_elapsed = 0.0
	shooters[current].is_active_turn = false
	state = State.MOVING


## Cambio de papeles: o las tiradoras cambian de lado, o cada una cambia de lugar con una canica.
func _ev_papeles() -> void:
	var a := shooters[0]
	var b := shooters[1]
	if randf() < 0.5:
		_swap_pos(a, b)
		_flash_status("¡LAS TIRADORAS CAMBIARON DE LADO!", UiKit.YELLOW)
	else:
		var pool: Array = balls.filter(func(x): return is_instance_valid(x) and not x.is_eliminated)
		pool.shuffle()
		for i in range(mini(2, pool.size())):
			_swap_pos(shooters[i], pool[i])
		_flash_status("¡LAS TIRADORAS SE METIERON AL TRIÁNGULO!", UiKit.YELLOW)


func _swap_pos(a: Marble, b: Marble) -> void:
	var pa := a.global_position
	a.global_position = b.global_position
	b.global_position = pa
	a.linear_velocity = Vector3.ZERO
	b.linear_velocity = Vector3.ZERO
	for m in [a, b]:
		juice.spawn_impact_vfx(m.global_position, 0.7, Color(1.0, 0.85, 0.3), false)
		var full := Vector3.ONE * _vis_size(m)   # la piñata es más grande: que no se encoja
		m.visual.scale = full * 0.3
		m.create_tween().tween_property(m.visual, "scale", full, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Moneda pesada: cae acostada en un hueco libre cerca del centro y se queda como bumper.
const HEAVY_R := 1.25


func _ev_pesada(coin: CoinFlip, gen: int) -> void:
	var spot := Vector2(999, 999)
	for ring in range(0, 9):
		var cnt := maxi(1, ring * 8)
		for k in range(cnt):
			var cnd := Vector2.from_angle(TAU * float(k) / float(cnt) + 0.3) * float(ring) * 0.9
			if not _inside_table(cnd, HEAVY_R + 0.6):
				continue
			var ok := true
			for m in _table_marbles():
				if Vector2(m.global_position.x, m.global_position.z).distance_to(cnd) < HEAVY_R + R + 0.5:
					ok = false
					break
			for pk in pockets:
				if ok and pk.distance_to(cnd) < POCKET_R + HEAVY_R + 1.2:
					ok = false
			for ob in _round_obs:
				if ok and (ob["c"] as Vector2).distance_to(cnd) < float(ob["r"]) + HEAVY_R + 1.0:
					ok = false
			if ok:
				spot = cnd
				break
		if spot.x < 900.0:
			break
	if spot.x > 900.0:
		_shrink_coin(coin)
		return
	var k := HEAVY_R / CoinFlip.RADIUS
	var tw := coin.create_tween()
	tw.tween_property(coin, "position", Vector3(spot.x, 0.45, spot.y), 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(coin, "scale", Vector3.ONE * k, 0.4)
	await tw.finished
	if gen != _toss_gen or not is_instance_valid(coin):
		return
	_active_coin = null   # ahora es parte de la mesa (se borra con _table_nodes)
	camera_rig.add_trauma(0.3, 0.0, Vector3.ZERO)
	juice.play_bumper_sfx(1.0)
	var body := StaticBody3D.new()
	body.set_meta("obstacle_type", "bumper")
	body.collision_layer = Marble.LAYER_SOLID_OBSTACLES
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.95
	pm.friction = 0.0
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = HEAVY_R
	cyl.height = 2.0
	cs.shape = cyl
	cs.position.y = 0.6
	body.add_child(cs)
	body.position = Vector3(spot.x, 0, spot.y)
	arena.get_props_container().add_child(body)
	_table_nodes.append(body)
	_table_nodes.append(coin)
	_round_obs.append({"c": spot, "r": HEAVY_R, "hard": true})


## Mesa resbalosa: hielo en toda la mesa durante los primeros 2 tiros.
func _ev_resbalosa() -> void:
	_slip_turns = 2
	if _slip_overlay == null or not is_instance_valid(_slip_overlay):
		_slip_overlay = MeshInstance3D.new()
		_slip_overlay.mesh = _floor_shape_mesh()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.65, 0.92, 1.0, 0.0)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_slip_overlay.material_override = mat
		_slip_overlay.position.y = 0.03
		_slip_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_slip_overlay)
	var m3 := _slip_overlay.material_override as StandardMaterial3D
	_slip_overlay.create_tween().tween_property(m3, "albedo_color:a", 0.22, 0.4)


## Malla plana con la forma exacta del suelo de la mesa (para capas como el hielo).
func _floor_shape_mesh() -> ArrayMesh:
	var poly: PackedVector2Array = PackedVector2Array(_table_poly)
	if poly.size() < 3:
		var hw := arena.half_width
		var hl := arena.half_length
		poly = PackedVector2Array([Vector2(-hw, -hl), Vector2(hw, -hl), Vector2(hw, hl), Vector2(-hw, hl)])
	var idx := Geometry2D.triangulate_polygon(poly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in idx:
		st.add_vertex(Vector3(poly[i].x, 0.0, poly[i].y))
	return st.commit()


func _tick_slip(delta: float) -> void:
	if _slip_turns <= 0:
		return
	for m in _table_marbles():
		if m.freeze:
			continue
		var v := m.linear_velocity
		var spd := v.length()
		if spd > 0.3:
			m.linear_velocity += v / spd * (Marble.ROLLING_DECEL * 0.85 * delta)


func _slip_shot_done() -> void:
	if _slip_turns <= 0:
		return
	_slip_turns -= 1
	if _slip_turns == 0:
		_clear_slip()
		_flash_status("SE SECÓ LA MESA", UiKit.CREAM)


func _clear_slip() -> void:
	_slip_turns = 0
	if _slip_overlay and is_instance_valid(_slip_overlay):
		_slip_overlay.queue_free()
	_slip_overlay = null


const TOSS_GAP := 0.085        # separación entre canica y canica al acomodarse
const TOSS_PITCH0 := 0.85      # tono del primer "clac"; cada canica sube un poco


func _toss_one(m: Marble, spot: Vector3, delay: float, gen: int, o: int = 0, idx: int = 0) -> void:
	await get_tree().create_timer(delay).timeout
	if not is_instance_valid(m) or gen != _toss_gen:
		return
	if o >= 0 and o < _bottles.size() and is_instance_valid(_bottles[o]):
		_bottles[o].take_marble()
	m.visible = true
	var a := m.global_position
	var peak := 4.5 + randf() * 1.5
	var v := m.visual
	v.scale = Vector3.ONE * 0.6
	var tw := m.create_tween()
	# Arco suave: avanza rápido al principio y frena al llegar (ease-out), altura en parábola
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(m):
			var e := 1.0 - pow(1.0 - t, 2.2)
			var p := a.lerp(spot, e)
			p.y = lerpf(a.y, spot.y, t) + peak * 4.0 * t * (1.0 - t)
			m.global_position = p
			v.scale = Vector3.ONE * lerpf(0.6, 1.0, minf(1.0, t * 2.5)), 0.0, 1.0, 0.55)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(m):
			return
		m.global_position = spot
		# cada canica suena un poquito más aguda que la anterior (escalera musical)
		var pitch := TOSS_PITCH0 * pow(1.0594631, float(mini(idx, 14)) * 1.0)
		juice.play_bounce_sfx(0.42, pitch, -2.0)
		juice.spawn_dust_puff(spot, Vector3.ZERO, 0.45)
		var sq := v.create_tween()
		sq.tween_property(v, "scale", Vector3(1.28, 0.68, 1.28), 0.05)
		sq.tween_property(v, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	# rebotito antes de asentarse
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(m):
			m.global_position = spot + Vector3(0, 0.55 * 4.0 * t * (1.0 - t), 0), 0.0, 1.0, 0.16)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(m):
			return
		m.global_position = spot
		m.freeze = false
		m.collision_layer = Marble.LAYER_MAIN
		m.collision_mask = m.get_ground_collision_mask()
		m.linear_velocity = Vector3.ZERO
		juice.play_bounce_sfx(0.18, TOSS_PITCH0 * pow(1.0594631, float(mini(idx, 14))) * 1.5, -9.0))


# ------------------------------------------------------------------ Frases rancias en partida

var _emote_btn: Button
var _emote_menu: Control
var _emote_cd := 0
var _ai_emote_cd := 0
const AI_HAPPY := ["six_seven", "aura", "cocinar", "cine", "ez", "domadito"]
const AI_MOCK := ["skill_issue", "pies", "npc", "desinstala"]
const AI_SAD := ["resbalo", "rng"]


func _build_emote_button() -> void:
	if _emote_btn:
		return
	# Encima de tu tarjeta de perfil (abajo a la derecha); las canicas suben a la esquina
	# Texto "JAJA" (más claro que un ícono) y botón grande
	_emote_btn = UiKit.button("JAJA", UiKit.CREAM, 32, 84)
	_emote_btn.add_theme_color_override("font_color", UiBox.INK)
	_emote_btn.add_theme_constant_override("outline_size", 0)
	_emote_btn.custom_minimum_size = Vector2(124, 84)
	hud.add_child(_emote_btn)
	floating_hud.move_bank_to_top()
	_place_emote_btn.call_deferred()
	# si tu tarjeta crece por un nombre largo, el JAJA la sigue
	if not floating_hud._cards.is_empty():
		(floating_hud._cards[0] as Control).resized.connect(_place_emote_btn)
	_emote_btn.pressed.connect(_toggle_emote_menu)
	Tomatazo.prewarm(hud)   # el tomate 3D se arma desde ya (que el primero no dé tirón)


func _place_emote_btn() -> void:
	if not is_instance_valid(_emote_btn) or floating_hud._cards.is_empty():
		return
	var r := (floating_hud._cards[0] as Control).get_global_rect()
	_emote_btn.reset_size()
	_emote_btn.global_position = Vector2(r.position.x + 4.0, r.position.y - _emote_btn.size.y - 8.0)


## ¿El jugador p juega en ESTE teléfono? (no es IA ni el amigo del otro teléfono)
func _is_local(p: int) -> bool:
	return p >= 0 and p < shooters.size() and not shooters[p].is_bot and not shooters[p].is_remote


func _human_slot() -> int:
	for i in range(shooters.size()):
		if not shooters[i].is_bot:
			return i
	return -1


func _toggle_emote_menu() -> void:
	if _emote_menu and is_instance_valid(_emote_menu):
		_emote_menu.queue_free()
		_emote_menu = null
		return
	UiKit.press_pop(_emote_btn)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	if _tomato_allowed():
		var wait_s := ceili((_tomato_ready_at - Time.get_ticks_msec()) / 1000.0)
		var txt := tr("TOMATAZO (%d)") % _tomatoes_left
		if _tomatoes_left > 0 and wait_s > 0:
			txt = tr("TOMATAZO EN %d s") % wait_s
		var tb := UiKit.button(txt, UiKit.CORAL, 20, 72)
		tb.custom_minimum_size.x = 300
		if Tomatazo.icon_tex:
			tb.icon = Tomatazo.icon_tex
			tb.add_theme_constant_override("icon_max_width", 50)
		tb.disabled = _tomatoes_left <= 0 or wait_s > 0
		tb.pressed.connect(func() -> void:
			_toggle_emote_menu()
			var h := _human_slot()
			if h >= 0 and _tomatoes_left > 0 and Time.get_ticks_msec() > maxi(_emote_cd, _tomato_ready_at):
				_emote_cd = Time.get_ticks_msec() + 2500
				_tomato_ready_at = Time.get_ticks_msec() + TOMATO_WAIT_MS
				_tomatoes_left -= 1
				_throw_tomato(h))
		box.add_child(tb)
	for id in GameConfig.equipped_emotes:
		var eid := String(id)
		var b := UiKit.button(GameConfig.emote_text(eid), UiKit.CREAM, 20, 60)
		b.add_theme_color_override("font_color", UiBox.INK)
		b.add_theme_constant_override("outline_size", 0)
		b.custom_minimum_size.x = 300
		b.pressed.connect(func() -> void:
			_toggle_emote_menu()
			var h := _human_slot()
			if h >= 0 and Time.get_ticks_msec() > _emote_cd:
				_emote_cd = Time.get_ticks_msec() + 2500
				_say(h, eid))
		box.add_child(b)
	hud.add_child(box)
	var vs := get_viewport().get_visible_rect().size
	box.reset_size()
	var er := _emote_btn.get_global_rect()
	box.position = Vector2(vs.x - box.size.x - 14, er.position.y - box.size.y - 10)
	box.pivot_offset = Vector2(box.size.x, box.size.y)
	box.scale = Vector2(0.6, 0.6)
	var tw := box.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(box, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_emote_menu = box


## Globo de frase sobre la tiradora del jugador p.
func _say(p: int, id: String) -> void:
	if p < 0 or p >= shooters.size() or not is_instance_valid(shooters[p]):
		return
	var b := EmoteBubble.make(GameConfig.emote_text(id), 24)
	b.follow = shooters[p]
	b.cam = camera
	b.life = 2.4
	if shooters[p].is_bot:
		b.fill = Color(1.0, 0.86, 0.84)
	hud.add_child(b)
	juice.play_bounce_sfx(0.4, 1.6, -4.0)


## La IA se burla o se lamenta de vez en cuando.
func _ai_react(p: int, own_in: int, rival_in: int, shooter_in: bool) -> void:
	if Time.get_ticks_msec() < _ai_emote_cd:
		return
	var ai := -1
	for i in range(shooters.size()):
		if shooters[i].is_bot:
			ai = i
	if ai < 0:
		return
	var pool: Array = []
	if p == ai:
		if own_in >= 1 and randf() < 0.45:
			pool = AI_HAPPY
		elif (shooter_in or rival_in > 0) and randf() < 0.45:
			pool = AI_SAD
	else:
		if own_in >= 2 and randf() < 0.5:
			pool = AI_SAD
		elif (shooter_in or rival_in > 0) and randf() < 0.5:
			pool = AI_MOCK
	if pool.is_empty():
		return
	_ai_emote_cd = Time.get_ticks_msec() + 7000
	if pool == AI_MOCK and not _ai_tomato_used and _tomato_allowed() and randf() < 0.5:
		_ai_tomato_used = true
		get_tree().create_timer(0.5).timeout.connect(func() -> void: _throw_tomato(ai))
		return
	var id := String(pool.pick_random())
	get_tree().create_timer(0.5).timeout.connect(func() -> void: _say(ai, id))


func _on_controls(pos: Vector2) -> bool:
	if floating_hud.is_screen_point_on_controls(pos):
		return true
	if _emote_btn and _emote_btn.get_global_rect().grow(6).has_point(pos):
		return true
	if _emote_menu and is_instance_valid(_emote_menu) and _emote_menu.get_global_rect().grow(6).has_point(pos):
		return true
	return false


var _bottles: Array[BottleView] = []


func _bottle_mouth(o: int) -> Vector2:
	if o >= 0 and o < _bottles.size() and is_instance_valid(_bottles[o]):
		return _bottles[o].mouth_screen_pos()
	return Vector2(60, 1200)


## Punto en el mundo "debajo" de la boca de la botella (de ahí salen volando las canicas).
func _bottle_world(o: int) -> Vector3:
	var sp := _bottle_mouth(o)
	var hit: Variant = Plane(Vector3.UP, 3.0).intersects_ray(camera.project_ray_origin(sp), camera.project_ray_normal(sp))
	if hit == null:
		return Vector3(0, 3, 0)
	return hit as Vector3


# ------------------------------------------------------------------ Mesas nuevas y piso con trucos

const ZONE_ICE := 0
const ZONE_OIL := 1
const ZONE_BELT := 2
const BLINK_TURNS := 2
var _table_nodes: Array[Node] = []
var _blocker_polys: Array[PackedVector2Array] = []
var _zones: Array[Dictionary] = []          # {kind, c, half, ang}
var _table_portals: Array = []               # [[a, b], ...]
var _blink_idx: int = -1
var _blink_closed: bool = false
var _blink_left: int = 0
var _blink_label: Label3D = null


## ¿Esta mesa puede traer hielo/aceite/bandas y hoyos que parpadean? (los modos lo cambian)
func _gimmicks_allowed() -> bool:
	return not _tuto_on


func _blink_allowed() -> bool:
	return not _tuto_on


## Modo Caos: siempre zonas, hoyos que se tapan, más especiales y adrenalina rápida.
func _chaos() -> bool:
	return false


func _clear_table_extras() -> void:
	for n in _table_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_table_nodes.clear()
	_burners.clear()
	_clock_hand = null
	_blocker_polys.clear()
	_zones.clear()
	_table_portals.clear()
	_blink_idx = -1
	_blink_closed = false
	_blink_label = null
	arena.clear_floor_zones()
	arena.clear_pocket_lids()


func _build_table_extras(_poly: Array) -> void:
	match table_shape:
		"sarten":
			_build_sarten()
		"navidad":
			_build_navidad()
		"islas":
			_build_islas()
		"pinball":
			_build_pinball()
		"ruleta":
			_build_ruleta()
		"doble_piso":
			_build_doble_piso()
		"porteria":
			_build_porteria()
	for bl in _mod_blocks:
		_spawn_block(bl[0], bl[1])
	if not _gimmicks_allowed() or table_shape in ["reloj", "estufa", "dona", "ruleta", "doble_piso", "porteria", "navidad", "sarten"] \
			or not _mod_blocks.is_empty():
		return   # las mesas con gimmick propio no llevan además zonas al azar
	var chaos := _chaos()
	if chaos or randf() < 0.45:
		var kinds := [ZONE_ICE, ZONE_OIL, ZONE_BELT]
		kinds.shuffle()
		var n := (2 + randi() % 2) if chaos else (1 if randf() < 0.6 else 2)
		for i in range(n):
			_place_zone(int(kinds[i]))
	if _blink_allowed() and pockets.size() >= 4 and randf() < (0.75 if chaos else 0.3):
		_setup_blink(randi() % pockets.size())


func _place_zone(kind: int) -> void:
	var hw := arena.half_width
	var hl := arena.half_length
	for attempt in range(30):
		var sz := Vector2(5.4, 1.9) if kind == ZONE_BELT else Vector2(randf_range(4.0, 5.6), randf_range(3.0, 4.0))
		var c := Vector2(randf_range(-hw * 0.55, hw * 0.55), randf_range(-hl * 0.62, hl * 0.62))
		if c.length() < 4.8:
			continue
		var ang := [0.0, PI * 0.5, PI * 0.25, -PI * 0.25].pick_random() as float
		if kind == ZONE_BELT:
			# o te jala a un hoyo o te avienta a la pared
			var best := pockets[0]
			for pk in pockets:
				if pk.distance_to(c) < best.distance_to(c):
					best = pk
			ang = (best - c).angle() if randf() < 0.6 else (0.0 if c.x > 0.0 else PI)
		var ok := true
		for z in _zones:
			if (z["c"] as Vector2).distance_to(c) < 5.5:
				ok = false
		for pk in pockets:
			if pk.distance_to(c) < POCKET_R + 3.2:
				ok = false
		if not ok:
			continue
		var half := sz * 0.5
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var wpt := c + (half * (corner as Vector2)).rotated(ang)
			if not _inside_table(wpt, 0.4):
				ok = false
			for bp in _blocker_polys:
				if Geometry2D.is_point_in_polygon(wpt, bp):
					ok = false
		if not ok:
			continue
		arena.add_floor_zone(kind, c, sz, ang)
		_zones.append({"kind": kind, "c": c, "half": half, "ang": ang})
		return


func _setup_blink(i: int) -> void:
	_blink_idx = i
	_blink_closed = false
	_blink_left = BLINK_TURNS + 1
	var pk := pockets[i]
	var lb := Label3D.new()
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.font = UiKit.FONT
	lb.font_size = 64
	lb.pixel_size = 0.016
	lb.outline_size = 18
	lb.outline_modulate = UiBox.INK
	add_child(lb)
	lb.global_position = Vector3(pk.x, 0.6, pk.y) + Vector3(-pk.x, 0, -pk.y).normalized() * (POCKET_R + 1.1)
	_blink_label = lb
	_table_nodes.append(lb)
	_refresh_blink_label()


func _tick_blink() -> void:
	if _blink_idx < 0 or _blink_idx >= pockets.size():
		return
	_blink_left -= 1
	if _blink_left <= 0:
		_blink_closed = not _blink_closed
		_blink_left = BLINK_TURNS
		var idx := _blink_idx
		var from := 0.0 if _blink_closed else 1.0
		var tw := create_tween()
		tw.tween_method(func(v: float) -> void: arena.set_pocket_lid(idx, v), from, 1.0 - from, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var pk := pockets[idx]
		juice.spawn_callout(hud, camera.unproject_position(Vector3(pk.x, 1.0, pk.y)), "¡HOYO CERRADO!" if _blink_closed else "¡HOYO ABIERTO!", UiKit.CORAL if _blink_closed else UiKit.GREEN)
		juice.play_rock_sfx(0.5)
	_refresh_blink_label()


func _refresh_blink_label() -> void:
	if _blink_label == null or not is_instance_valid(_blink_label):
		return
	_blink_label.text = tr("ABRE EN %d" if _blink_closed else "CIERRA EN %d") % _blink_left
	_blink_label.modulate = UiKit.CORAL if _blink_closed else UiKit.GREEN


## Dos islas separadas por una barda; se pasa de una a otra por los portales de las orillas.
func _build_islas() -> void:
	var hw := arena.half_width - 0.15
	var thick := 0.8
	var body := StaticBody3D.new()
	body.collision_layer = arena.collision_layer
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.88
	pm.friction = 0.02
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(hw * 2.0 + 0.6, 3.0, thick)
	cs.shape = box
	cs.position = Vector3(0, 0.8, 0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(hw * 2.0, 1.2, thick)
	mi.mesh = bm
	mi.position = Vector3(0, 0.45, 0)
	mi.material_override = arena.make_prop_material(Color(0.80, 0.70, 0.55))
	body.add_child(mi)
	add_child(body)
	_table_nodes.append(body)
	var t2 := thick * 0.5
	_blocker_polys.append(PackedVector2Array([Vector2(-hw, -t2), Vector2(hw, -t2), Vector2(hw, t2), Vector2(-hw, t2)]))
	_wall_segs.append([Vector2(-hw, t2), Vector2(hw, t2), Vector2(0, 1)])
	_wall_segs.append([Vector2(-hw, -t2), Vector2(hw, -t2), Vector2(0, -1)])
	var cols := [Color(0.62, 0.36, 1.0), Color(1.0, 0.55, 0.15)]
	for k in range(2):
		var x := (hw - 1.7) * (-1.0 if k == 0 else 1.0)
		var a := Vector2(x, 3.4)
		var b := Vector2(x, -3.4)
		_table_portals.append([a, b])
		_table_nodes.append(_spawn_portal_visual(a, cols[k]))
		_table_nodes.append(_spawn_portal_visual(b, cols[k]))


## Pinball: dos resorteras triangulares abajo que rebotan durísimo.
func _build_pinball() -> void:
	var W := arena.half_width - 0.15
	var H := arena.half_length - 0.15
	for sx in [-1.0, 1.0]:
		var c := Vector2(sx * W * 0.52, H * 0.5)
		var tri := PackedVector2Array([c + Vector2(sx * 1.1, 1.7), c + Vector2(sx * 1.1, -1.7), c + Vector2(-sx * 1.1, 1.7)])
		_spawn_kicker(tri)


func _spawn_kicker(tri: PackedVector2Array) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = arena.collision_layer
	body.collision_mask = 0
	body.set_meta("obstacle_type", "kicker")
	var pm := PhysicsMaterial.new()
	pm.bounce = 1.0
	pm.friction = 0.0
	body.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var shp := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for v in tri:
		pts.append(Vector3(v.x, -0.2, v.y))
		pts.append(Vector3(v.x, 1.4, v.y))
	shp.points = pts
	cs.shape = shp
	body.add_child(cs)
	# prisma visible
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hgt := 0.7
	var ctr := (tri[0] + tri[1] + tri[2]) / 3.0
	for i in range(3):
		var a := tri[i]
		var b := tri[(i + 1) % 3]
		var quad := [Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, hgt, b.y), Vector3(a.x, 0, a.y), Vector3(b.x, hgt, b.y), Vector3(a.x, hgt, a.y)]
		var n := Vector2(-(b - a).y, (b - a).x).normalized()
		if n.dot((a + b) * 0.5 - ctr) < 0.0:
			quad.reverse()
		for v in quad:
			st.add_vertex(v)
		quad.reverse()
		for v in quad:
			st.add_vertex(v)
	var top := [Vector3(tri[0].x, hgt, tri[0].y), Vector3(tri[1].x, hgt, tri[1].y), Vector3(tri[2].x, hgt, tri[2].y)]
	if (tri[1] - tri[0]).cross(tri[2] - tri[0]) > 0.0:
		top.reverse()
	for v in top:
		st.add_vertex(v)
	top.reverse()
	for v in top:
		st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	# mismo look que los bloques de la banda (bajitas, color crema y con trama de tinta)
	var mat := ShaderMaterial.new()
	mat.shader = Arena.RAIL_BLOCK_SHADER
	mat.set_shader_parameter("tint_color", Color(0.94, 0.86, 0.74))
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)
	_table_nodes.append(body)
	_blocker_polys.append(tri)
	for i in range(3):
		var a := tri[i]
		var b := tri[(i + 1) % 3]
		var n := Vector2(-(b - a).y, (b - a).x).normalized()
		if n.dot((a + b) * 0.5 - ctr) < 0.0:
			n = -n
		_wall_segs.append([a, b, n])


## Hielo, aceite, bandas, portales de mesa, imanes y chicle (cada cuadro de física).
func _tick_extras(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for m in _table_marbles():
		if m.freeze:
			continue
		var xz := Vector2(m.global_position.x, m.global_position.z)
		var v := m.linear_velocity
		var spd := v.length()
		for z in ([] if _clean_on else _zones):
			var l := (xz - (z["c"] as Vector2)).rotated(-float(z["ang"]))
			var half: Vector2 = z["half"]
			if absf(l.x) > half.x or absf(l.y) > half.y:
				continue
			match int(z["kind"]):
				ZONE_ICE:
					if spd > 0.3:
						m.linear_velocity += v / spd * (Marble.ROLLING_DECEL * 0.85 * delta)
				ZONE_OIL:
					if spd > 0.2:
						m.linear_velocity += v / spd * (Marble.ROLLING_DECEL * delta) + v * (0.3 * delta)
				ZONE_BELT:
					if spd > 0.5:
						var dir := Vector2.from_angle(float(z["ang"]))
						m.linear_velocity = (m.linear_velocity + Vector3(dir.x, 0, dir.y) * (17.0 * delta)).limit_length(30.0)
		if not _table_portals.is_empty() and now >= int(_portal_cd.get(m.get_instance_id(), 0)):
			for pair in _table_portals:
				for i in range(2):
					var pin: Vector2 = pair[i]
					if xz.distance_to(pin) < 0.75:
						var out: Vector2 = pair[1 - i]
						var push := Vector2(v.x, v.z).normalized() * 1.0 if spd > 0.1 else Vector2.ZERO
						m.global_position = Vector3(out.x + push.x, m.global_position.y, out.y + push.y)
						_portal_cd[m.get_instance_id()] = now + 700
						juice.spawn_impact_vfx(Vector3(out.x, 0.3, out.y), 0.6, Color(0.62, 0.36, 1.0), false)
						juice.play_bounce_sfx(0.5, 1.6, -3.0)
						break
	_tick_specials(delta)


# ------------------------------------------------------------------ Canicas especiales

const SPECIAL_NAMES := {"bomba": "bola bomba", "chicle": "bola chicle", "pinata": "piñata", "iman": "bola imán"}
var _specials: Dictionary = {}     # instance_id -> {type, m, hits, cd, label, ring}
var _gum_stuck: Dictionary = {}    # Marble -> chicle


func _specials_allowed() -> bool:
	return true


func _spawn_random_specials() -> void:
	if not _specials_allowed():
		return
	var r := randf()
	var n := 0
	if _chaos():
		n = 2 + randi() % 2
	elif r < 0.38:
		n = 1
	elif r < 0.52:
		n = 2
	var types := ["bomba", "chicle", "pinata", "iman"]
	types.shuffle()
	if "--especiales" in OS.get_cmdline_user_args():
		n = 4   # pruebas: las cuatro especiales en la mesa
	for i in range(n):
		var c := _special_spot()
		if c.x > 900.0:
			return
		_spawn_special(String(types[i]), c)


func _special_spot() -> Vector2:
	var hw := arena.half_width - 1.6
	var hl := arena.half_length - 2.0
	for attempt in range(60):
		var c := Vector2(randf_range(-hw, hw), randf_range(-hl, hl))
		if c.length() < 4.6:
			continue
		var near_home := false
		for h in _home:
			if (h as Vector2).distance_to(c) < 3.2:
				near_home = true
		if near_home:
			continue
		if _spot_ok(c, hw, hl):
			return c
	return Vector2(999, 999)


func _spawn_special(type: String, c: Vector2) -> Marble:
	var col := Color.WHITE
	var col2 := Color.WHITE
	var sty := "trebol"
	match type:
		"bomba":
			col = Color(0.17, 0.16, 0.21)
			col2 = Color(0.40, 0.38, 0.45)
		"chicle":
			col = Color(1.0, 0.56, 0.78)
			col2 = Color(1.0, 0.82, 0.92)
			sty = "cristalina"
		"pinata":
			col = Color(1.0, 0.42, 0.72)
			col2 = Color(0.98, 0.84, 0.25)
			sty = "cuadros"
		"iman":
			col = Color(0.90, 0.20, 0.26)
			col2 = Color(0.88, 0.90, 0.95)
			sty = "rayada"
	var m := _spawn_marble(c, col, col2, sty)
	m.player_id = -3
	balls.append(m)
	ball_owner[m.get_instance_id()] = -3
	var d := {"type": type, "m": m, "hits": 3, "cd": 0, "label": null, "ring": null}
	match type:
		"bomba", "pinata":
			var lb := Label3D.new()
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.no_depth_test = true
			lb.font = UiKit.FONT
			lb.font_size = 80
			lb.pixel_size = 0.012
			lb.outline_size = 20
			lb.modulate = UiKit.YELLOW if type == "bomba" else Color.WHITE
			lb.outline_modulate = UiBox.INK
			lb.text = "3"
			lb.top_level = true
			m.add_child(lb)
			d["label"] = lb
			if type == "pinata":
				m._size_mult = 1.55   # así su tamaño no se pierde cuando la canica refresca su dibujo (en línea pasaba)
				m.visual.scale = Vector3.ONE * 1.55
				(m.collision_shape.shape as SphereShape3D).radius = R * 1.55
				m.mass = 2.4
		"chicle":
			var pm := PhysicsMaterial.new()
			pm.bounce = 0.0
			pm.friction = 1.0
			m.physics_material_override = pm
			m.linear_damp = 2.5
		"iman":
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 4.2
			tm.outer_radius = 4.45
			ring.mesh = tm
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.95, 0.25, 0.3, 0.45)
			ring.material_override = mat
			ring.scale = Vector3(1, 0.05, 1)
			ring.top_level = true
			m.add_child(ring)
			var tw := ring.create_tween().set_loops()
			tw.tween_property(ring, "scale", Vector3(0.55, 0.05, 0.55), 0.9).from(Vector3(1, 0.05, 1))
			d["ring"] = ring
	_specials[m.get_instance_id()] = d
	m.visual.scale *= 0.05
	var full := Vector3.ONE * (1.55 if type == "pinata" else 1.0)
	m.create_tween().tween_property(m.visual, "scale", full, 0.35).set_delay(0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_follow_specials()
	return m


func _follow_specials() -> void:
	for d in _specials.values():
		var m: Marble = d["m"]
		if not is_instance_valid(m):
			continue
		var lb: Label3D = d["label"]
		if lb and is_instance_valid(lb):
			lb.global_position = m.global_position + Vector3(0, 1.0, 0)
		var ring: MeshInstance3D = d["ring"]
		if ring and is_instance_valid(ring):
			ring.global_position = Vector3(m.global_position.x, 0.05, m.global_position.z)


func _tick_specials(delta: float) -> void:
	for g in _gum_stuck.keys():
		if is_instance_valid(g):
			(g as Marble).linear_velocity = Vector3.ZERO
	for d in _specials.values():
		var mg: Marble = d["m"]
		if String(d["type"]) != "iman" or not is_instance_valid(mg) or mg.is_eliminated:
			continue
		var c := Vector2(mg.global_position.x, mg.global_position.z)
		for m in _table_marbles():
			if m == mg or m.freeze:
				continue
			var xz := Vector2(m.global_position.x, m.global_position.z)
			var dist := xz.distance_to(c)
			if dist < 4.4 and dist > 0.2 and m.linear_velocity.length() > 0.4:
				var to := (c - xz) / dist
				m.linear_velocity += Vector3(to.x, 0, to.y) * ((1.0 - dist / 4.4) * 12.0 * delta)
	_follow_specials()


func _special_hit(sm: Marble, other: Marble, speed: float) -> void:
	var d: Dictionary = _specials.get(sm.get_instance_id(), {})
	if d.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now < int(d["cd"]):
		return
	var sp := camera.unproject_position(sm.global_position + Vector3(0, 1.2, 0))
	match String(d["type"]):
		"bomba":
			if speed < 2.0:
				return
			d["cd"] = now + 200
			d["hits"] = int(d["hits"]) - 1
			if d["label"]:
				(d["label"] as Label3D).text = str(maxi(int(d["hits"]), 0))
			if int(d["hits"]) <= 0:
				_explode_bomb.call_deferred(sm)
			else:
				juice.spawn_onomatopoeia(sp, tr("¡TIC! %d") % int(d["hits"]), UiKit.YELLOW)
				sm.hit_flash_white(0.1)
		"chicle":
			if speed < 0.8:
				return
			d["cd"] = now + 120
			other.linear_velocity = Vector3.ZERO
			sm.linear_velocity = Vector3.ZERO
			_gum_stuck[other] = sm
			juice.spawn_onomatopoeia(sp, "¡PLOP!", Color(1.0, 0.56, 0.78))
		"pinata":
			if speed < 5.0:
				return
			d["cd"] = now + 250
			d["hits"] = int(d["hits"]) - 1
			if d["label"]:
				(d["label"] as Label3D).text = str(maxi(int(d["hits"]), 0))
			juice.spawn_callout(hud, sp, _pinata_reward(int(d["hits"]) <= 0), UiKit.YELLOW)
			juice.spawn_impact_vfx(sm.global_position, 0.7, [UiKit.YELLOW, UiKit.CORAL, UiKit.BLUE, UiKit.GREEN].pick_random(), false)
			if int(d["hits"]) <= 0:
				_burst_pinata.call_deferred(sm)


## Tamaño normal de una canica (la piñata es 1.55 veces más grande).
func _vis_size(m: Marble) -> float:
	var d: Dictionary = _specials.get(m.get_instance_id(), {})
	return 1.55 if String(d.get("type", "")) == "pinata" else 1.0


## Premio de cada golpe a la piñata: canicas por golpe; la moneda (premium) solo al romperla.
## Devuelve el texto que sale.
func _pinata_reward(broke: bool) -> String:
	if broke:
		GameConfig.add_monedas(1)
		return "+1 MONEDA"
	GameConfig.add_won_marbles(3)
	return "+3 CANICAS"


## De quién es cada una de las dos canicas que suelta la piñata (en orden).
func _pinata_owners() -> Array:
	return [0, 1] if shooters.size() > 1 and shooters[1].visible else [0, 0]


func _drop_special(m: Marble) -> void:
	var d: Dictionary = _specials.get(m.get_instance_id(), {})
	_specials.erase(m.get_instance_id())
	for k in ["label", "ring"]:
		var n: Node = d.get(k)
		if n and is_instance_valid(n):
			n.queue_free()
	for g in _gum_stuck.keys():
		if _gum_stuck[g] == m:
			_gum_stuck.erase(g)


func _explode_bomb(m: Marble) -> void:
	if not is_instance_valid(m) or m.is_eliminated:
		return
	var pos := m.global_position
	_drop_special(m)
	balls.erase(m)
	m.eliminate(false)
	_bomb_boom(pos, 5.5, "¡KABOOM!")
	camera_rig.shake_tier(CameraRig.ShakeTier.MEDIUM, Vector3.ZERO)
	juice.haptic(60)


func _burst_pinata(m: Marble) -> void:
	if not is_instance_valid(m) or m.is_eliminated:
		return
	var pos := Vector2(m.global_position.x, m.global_position.z)
	_drop_special(m)
	balls.erase(m)
	m.eliminate(false)
	for k in range(4):
		juice.spawn_impact_vfx(m.global_position + Vector3(0, 0.2 * k, 0), 0.9, [UiKit.YELLOW, UiKit.CORAL, UiKit.BLUE, UiKit.GREEN][k], k == 0)
	juice.spawn_callout(hud, camera.unproject_position(m.global_position + Vector3(0, 1.2, 0)), "¡PIÑATA!", UiKit.YELLOW)
	var owners := _pinata_owners()
	for i in range(2):
		var o: int = owners[i]
		var col: Color = shooters[o].marble_color
		var spot := _free_spot_near(pos + Vector2(-0.9 if i == 0 else 0.9, 0))
		var b := _spawn_marble(spot, col, col.lightened(0.4), OBJECT_STYLE)
		b.player_id = o
		balls.append(b)
		ball_owner[b.get_instance_id()] = o
		var out := (spot - pos).normalized()
		b.linear_velocity = Vector3(out.x, 0, out.y) * 7.0


# ------------------------------------------------------------------ Tazos: hoyo portátil, humo, chiras pelas, francotirador

var _sniper: bool = false
var _smoke_armed: bool = false
var _smoke_for: int = -1
var _smoke_on: bool = false
var _smoke_node: MeshInstance3D = null


## ¿Cabe un hoyo aquí? (dentro de la mesa, lejos de canicas, hoyos, obstáculos y paredes)
func _hole_spot_ok(c: Vector2) -> bool:
	if not _inside_table(c, POCKET_R + 0.3):
		return false
	for m in _table_marbles():
		if Vector2(m.global_position.x, m.global_position.z).distance_to(c) < POCKET_R + 0.35:
			return false
	for pk in pockets:
		if pk.distance_to(c) < POCKET_R * 3.0:
			return false
	for ob in _round_obs:
		if c.distance_to(ob["c"]) < float(ob["r"]) + POCKET_R + 0.3:
			return false
	for bp in _blocker_polys:
		if Geometry2D.is_point_in_polygon(c, bp):
			return false
	return true


func _center_free_spot() -> Vector2:
	for ring in range(0, 7):
		for k in range(maxi(1, ring * 6)):
			var a := TAU * float(k) / float(maxi(1, ring * 6))
			var c := Vector2(cos(a), sin(a)) * float(ring) * 1.1
			if _hole_spot_ok(c):
				return c
	return Vector2(999, 999)


# Hoyo Portátil: el humano toca la mesa donde quiere el hoyo (dura su tiro); la IA lo pone en medio.
const HOLE_MAX_POCKETS := 8
var _hole_picking := false


func _begin_hole_pick(m: Marble) -> void:
	if m.is_bot:
		_place_hole_at(_center_free_spot())
		return
	if m.is_remote:
		_status_persist(tr("%s ESCOGE DÓNDE VA EL HOYO") % _name(current), TazoDB.get_color("hoyo_portatil"))
		return
	is_dragging = false
	if _stick:
		_stick.stop()
	aim_visual.clear_aim()
	_hole_picking = true
	_status_persist("TOCA DONDE QUIERES EL HOYO", TazoDB.get_color("hoyo_portatil"))


func _try_hole(screen_pos: Vector2) -> void:
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	if hit == null:
		return
	var c := Vector2((hit as Vector3).x, (hit as Vector3).z)
	if not _hole_spot_ok(c):
		juice.spawn_callout(hud, screen_pos + Vector2(0, -60), tr("AHÍ NO CABE"), UiKit.CORAL)
		juice.haptic(20)
		return
	_hole_picking = false
	_status.visible = false
	_place_hole_at.call_deferred(c)


func _place_hole_at(c: Vector2) -> void:
	if c.x > 900.0 or _trap_pocket_idx >= 0:
		return
	pockets.append(c)
	_trap_pocket_idx = pockets.size() - 1
	arena.set_pockets(pockets, _pocket_vis_r())
	juice.spawn_impact_vfx(Vector3(c.x, 0.2, c.y), 1.0, TazoDB.get_color("hoyo_portatil"), true)
	juice.spawn_callout(hud, camera.unproject_position(Vector3(c.x, 1.0, c.y)), "¡HOYO PORTÁTIL!", TazoDB.get_color("hoyo_portatil"))
	juice.haptic(30)


func _maybe_smoke() -> void:
	if _smoke_armed and current == _smoke_for:
		_smoke_armed = false
		_spawn_smoke()


func _spawn_smoke() -> void:
	_clear_smoke()
	var up := 0
	for b in balls:
		if is_instance_valid(b) and int(ball_owner.get(b.get_instance_id(), -2)) == _smoke_for:
			up += 1 if b.global_position.z > 0.0 else -1
	var side := 1.0 if up >= 0 else -1.0
	var hw := arena.half_width + 1.5
	var hl := arena.half_length + 1.5
	var sz := Vector2(hw * 2.0, hl)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = sz
	mi.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/smoke_cloud.gdshader")
	mat.set_shader_parameter("size", sz)
	mat.set_shader_parameter("amount", 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(0, 2.4, side * hl * 0.5)
	_smoke_node = mi
	_smoke_on = true
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("amount", v), 0.0, 1.0, 0.5)
	juice.spawn_callout(hud, camera.unproject_position(mi.global_position), "¡BOMBA DE HUMO!", TazoDB.get_color("humo"))


func _clear_smoke() -> void:
	_smoke_on = false
	if _smoke_node and is_instance_valid(_smoke_node):
		var n := _smoke_node
		var mat := n.material_override as ShaderMaterial
		var tw := n.create_tween()
		tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("amount", v), 1.0, 0.0, 0.4)
		tw.tween_callback(n.queue_free)
	_smoke_node = null


## Chiras pelas: todas las canicas de la mesa se teletransportan a lugares al azar.
func _chiras_pelas() -> void:
	var list: Array[Marble] = []
	for b in balls:
		if is_instance_valid(b) and not b.is_eliminated:
			list.append(b)
	var ys := {}
	for b in list:
		_poof(b.global_position, b.marble_color)
		ys[b] = b.global_position.y
		b.linear_velocity = Vector3.ZERO
		b.global_position = Vector3(b.global_position.x, -30.0, b.global_position.z)
	var hw := arena.half_width - 1.0
	var hl := arena.half_length - 1.0
	for b in list:
		var spot := Vector2(999, 999)
		for attempt in range(60):
			var c := Vector2(randf_range(-hw, hw), randf_range(-hl, hl))
			if _spot_ok(c, hw, hl, b):
				spot = c
				break
		if spot.x > 900.0:
			spot = _free_spot_near(Vector2.ZERO)
		b.global_position = Vector3(spot.x, float(ys[b]), spot.y)
		_poof(b.global_position, b.marble_color)
	_follow_specials()
	camera_rig.add_trauma(0.3, 0.0, Vector3.ZERO)
	juice.spawn_callout(hud, camera.unproject_position(Vector3(0, 1, 0)), "¡CHIRAS PELAS!", TazoDB.get_color("chiras_pelas"))


# ================================================================== Novedades 0.9.13
# Tazos: Chanfle, Mira Chueca, Hoyo Tímido, Pegamento, Mesa Chueca, Tapete Nuevo, Hoyos Locos y
# Tormenta de Corcholatas. Mesas: L, Ruleta, Doble Piso y Portería. Eventos del volado: Temblor,
# Viento y Mosca. En línea la física la hace el host: aquí solo lo que decide el host se marca con
# _is_authority(), y lo que el otro teléfono necesita ver se le avisa (NetBilliardMatch).

## ¿Este teléfono decide lo que sale al azar a media partida? (en línea solo el host)
func _is_authority() -> bool:
	return true


## Limpia todo lo nuevo (al empezar otra partida).
func _reset_new_stuff() -> void:
	_reset_events()
	_chanfle_on = false
	_curve_input = 0.0
	_curve_touch = -1
	_crooked_armed = false
	_crooked_on = false
	_crooked_for = -1
	if _timid_on and _timid_pk >= 0:
		_set_timid_visual(false)
	_timid_pk = -1
	_timid_on = false
	_release_glue()
	_glue_armed = false
	_clear_tilt()
	if _clean_on:
		_set_clean(false)
	_crazy_left = 0
	_crazy_orig.clear()
	_clear_storm()
	_tremor_shots = 0
	_tremor_done = false
	_wind_turns = 0
	_clear_wind()
	_clear_fly()
	_ruleta_disk = null
	_upper_pk = -1


## Tick de física de todo lo nuevo (solo durante el tiro; en línea solo en el host).
func _tick_new_stuff(delta: float) -> void:
	_tick_chanfle(delta)
	_tick_events(delta)
	var fade := 0.0
	if _tilt_on and _shot_elapsed < TILT_SECS:
		fade = 1.0 - _shot_elapsed / TILT_SECS
		for m in _table_marbles():
			if m.freeze or m.is_eliminated:
				continue
			m.sleeping = false
			m.linear_velocity += Vector3(_tilt_dir.x, 0, _tilt_dir.y) * (TILT_ACCEL * fade * delta)
	if _wind_turns > 0 and _shot_elapsed < WIND_SECS:
		fade = 1.0 - _shot_elapsed / WIND_SECS
		for m in _table_marbles():
			if m.freeze or m.linear_velocity.length() < 0.5:
				continue
			m.linear_velocity += Vector3(_wind_dir.x, 0, _wind_dir.y) * (WIND_ACCEL * fade * delta)
	if _tremor_shots > 0 and not _tremor_done and _shot_elapsed >= 0.7 and _is_authority():
		_tremor_done = true
		_tremor_shots -= 1
		for m in _table_marbles():
			if m.freeze or m.is_eliminated:
				continue
			m.sleeping = false
			var a := randf() * TAU
			m.linear_velocity += Vector3(cos(a), 0, sin(a)) * randf_range(2.5, 5.0)
		_tremor_fx()
	if table_shape == "ruleta" and _shot_elapsed < RULETA_SECS:
		var k := clampf(2.2 * delta, 0.0, 1.0) * (1.0 - _shot_elapsed / RULETA_SECS)
		for m in _table_marbles():
			if m.freeze:
				continue
			var r := Vector2(m.global_position.x, m.global_position.z)
			if r.length() > RULETA_R:
				continue
			var vd := Vector2(-r.y, r.x) * RULETA_W
			var v := Vector2(m.linear_velocity.x, m.linear_velocity.z)
			v += (vd - v) * k
			m.sleeping = false
			m.linear_velocity = Vector3(v.x, m.linear_velocity.y, v.y)
	if table_shape == "doble_piso":
		_tick_ramp(delta)


## Qué tanto se encoge un hoyo (Hoyo Tímido).
var pocket_assist := 1.0   # Carrera: hoyos un poquito más generosos si llevas varias perdidas (no se ve)


func _pocket_r_mult(pi: int) -> float:
	return (0.5 if (_timid_on and pi == _timid_pk) else 1.0) * pocket_assist * (SARTEN_POCKET if _sarten_on else 1.0)


## Radio con que se dibujan los hoyos (en la Sartén son más grandes: son solo 2).
func _pocket_vis_r() -> float:
	return POCKET_R * (SARTEN_POCKET if _sarten_on else 1.0)


## Lo nuevo que se arma al empezar un turno (en los dos teléfonos).
func _new_stuff_begin_turn() -> void:
	if _crooked_armed and current == _crooked_for:
		_crooked_armed = false
		_crooked_on = true
		var sp := camera.unproject_position(shooters[current].global_position + Vector3(0, 1.6, 0))
		juice.spawn_callout(hud, sp, "¿SEGURO?", TazoDB.get_color("mira_chueca"))
	if _timid_pk >= 0 and not _timid_on and current == _timid_for:
		_timid_on = true
		_set_timid_visual(true)
	if _tilt_ev_left > 0 and not _tilt_on:
		_tilt_ev_left -= 1
		_ev_seed(100 + _tilt_ev_left)
		_start_tilt()
		_ev_unseed()
	_maybe_world_event()


## Lo nuevo que se acaba con el tiro del jugador p (en los dos teléfonos).
func _new_stuff_end_shot(p: int) -> void:
	_chanfle_on = false
	_curve_input = 0.0
	_curve_vec = Vector2.ZERO
	_curve_touch = -1
	if _crooked_on and p == _crooked_for:
		_crooked_on = false
	if _timid_on and p == _timid_for:
		_timid_on = false
		_set_timid_visual(false)
		_timid_pk = -1
	if _glue_ball and p == _glue_for:
		_release_glue()
	_glue_armed = false
	_clear_tilt()
	if _clean_on and not _clean_match:
		_set_clean(false)
	if _crazy_left > 0:
		_crazy_left -= 1
		if _is_authority():
			if _crazy_left == 0:
				var back: Array[Vector2] = pockets.duplicate()
				for i in range(mini(back.size(), _crazy_orig.size())):
					back[i] = _crazy_orig[i]
				_set_pockets_to(back, true)
			else:
				_shuffle_pockets()
	if _storm_turns > 0:
		_storm_turns -= 1
		if _storm_turns == 0:
			_clear_storm()
	_tremor_done = false
	_events_end_shot()
	if _wind_turns > 0:
		_wind_turns -= 1
		if _wind_turns == 0:
			_clear_wind()


# ---------------------------------------------------------------- Chanfle
const CHANFLE_SECS := 1.8
const CHANFLE_ACCEL := 26.0
var _chanfle_on := false
var _chanfle_t := 0.0
var _curve_input := 0.0
var _curve_vec := Vector2.ZERO   # derecha de la pantalla del que tira (xz) * cuánto
var _curve_touch := -1
var _curve_x0 := 0.0
var _curve_said := false


## Toques mientras rueda con Chanfle: el dedo a la derecha la curva a la derecha (de la pantalla).
func _chanfle_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _curve_touch < 0:
			_curve_touch = t.index
			_curve_x0 = t.position.x
		elif not t.pressed and t.index == _curve_touch:
			_curve_touch = -1
			_set_curve(0.0)
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _curve_touch:
		_set_curve(clampf(((event as InputEventScreenDrag).position.x - _curve_x0) / 150.0, -1.0, 1.0))


## Guarda la curva ya en el mundo (derecha de MI pantalla): en línea el host la usa tal cual.
func _set_curve(v: float) -> void:
	_curve_input = v
	var right := camera.global_transform.basis.x
	_curve_vec = Vector2(right.x, right.z).normalized() * v


func _tick_chanfle(delta: float) -> void:
	if not _chanfle_on or _chanfle_t >= CHANFLE_SECS:
		return
	_chanfle_t += delta
	var s := shooters[current]
	if not is_instance_valid(s) or s.is_eliminated or _curve_vec.length() < 0.05:
		return
	var v := s.linear_velocity
	var v2 := Vector2(v.x, v.z)
	var spd := v2.length()
	if spd < 2.0:
		return
	v2 = (v2 + _curve_vec * (CHANFLE_ACCEL * delta)).normalized() * spd
	s.linear_velocity = Vector3(v2.x, v.y, v2.y)
	if not _curve_said:
		_curve_said = true
		juice.spawn_onomatopoeia(camera.unproject_position(s.global_position + Vector3(0, 1, 0)), "¡CHANFLE!", TazoDB.get_color("chanfle"))


# ---------------------------------------------------------------- Mira Chueca
var _crooked_for := -1
var _crooked_armed := false
var _crooked_on := false
var _crooked_ang := 0.0


## La guía del que tiene la mira chueca apunta unos grados de lado (su tiro sale derecho).
func _crooked_guide_dir(d: Vector2) -> Vector2:
	return d.rotated(_crooked_ang) if (_crooked_on and current == _crooked_for) else d


# ---------------------------------------------------------------- Hoyo Tímido
var _timid_pk := -1
var _timid_for := -1
var _timid_on := false
var _timid_node: MeshInstance3D = null


## Aro del color del fieltro que tapa la orilla del hoyo: se ve más chico.
func _set_timid_visual(on: bool) -> void:
	if _timid_node and is_instance_valid(_timid_node):
		var old := _timid_node
		var tw := old.create_tween()
		tw.tween_property(old, "scale", Vector3(1.6, 1, 1.6), 0.15)
		tw.tween_callback(old.queue_free)
	_timid_node = null
	if not on or _timid_pk < 0 or _timid_pk >= pockets.size():
		return
	var pk := pockets[_timid_pk]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0 := POCKET_R * 0.5
	var r1 := POCKET_R * 1.18
	var n := 40
	for i in range(n):
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var p00 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var p01 := Vector3(cos(a0) * r1, 0, sin(a0) * r1)
		var p10 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var p11 := Vector3(cos(a1) * r1, 0, sin(a1) * r1)
		for v in [p00, p11, p01, p00, p10, p11]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = arena._felt_color.lightened(0.08)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(pk.x, 0.03, pk.y)
	# contorno de tinta en la boca chiquita
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r0 - 0.06
	tm.outer_radius = r0 + 0.02
	ring.mesh = tm
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = TazoDB.get_color("hoyo_timido")
	ring.material_override = rm
	ring.scale = Vector3(1, 0.05, 1)
	mi.add_child(ring)
	mi.scale = Vector3(1.6, 1, 1.6)
	mi.create_tween().tween_property(mi, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_timid_node = mi
	juice.spawn_callout(hud, camera.unproject_position(Vector3(pk.x, 1.0, pk.y)), "¡HOYO TÍMIDO!", TazoDB.get_color("hoyo_timido"))


# ---------------------------------------------------------------- Pegamento
var _glue_armed := false
var _glue_ball: Marble = null
var _glue_for := -1
var _glue_node: Node3D = null


## La canica rival se queda pegada (quieta, como obstáculo) hasta que acabe el tiro del rival.
func _apply_glue(b: Marble) -> void:
	if not is_instance_valid(b) or b.is_eliminated:
		return
	_release_glue()
	_glue_ball = b
	_glue_for = int(ball_owner.get(b.get_instance_id(), 1 - current))
	if _is_authority():
		b.linear_velocity = Vector3.ZERO
		b.freeze = true
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.95
	cm.bottom_radius = 0.95
	cm.height = 0.02
	cm.radial_segments = 20
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = TazoDB.get_color("pegamento")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(b.global_position.x, 0.02, b.global_position.z)
	mi.scale = Vector3(0.2, 1, 0.2)
	mi.create_tween().tween_property(mi, "scale", Vector3(1.0, 1, 0.85), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_glue_node = mi
	juice.spawn_onomatopoeia(camera.unproject_position(b.global_position + Vector3(0, 1, 0)), "¡PEGADA!", TazoDB.get_color("pegamento"))
	juice.play_bounce_sfx(0.4, 0.6, -2.0)


func _release_glue() -> void:
	if _glue_ball and is_instance_valid(_glue_ball) and _is_authority() and not _glue_ball.is_eliminated:
		_glue_ball.freeze = false
	_glue_ball = null
	_glue_for = -1
	if _glue_node and is_instance_valid(_glue_node):
		var n := _glue_node
		var tw := n.create_tween()
		tw.tween_property(n, "scale", Vector3(0.05, 1, 0.05), 0.2)
		tw.tween_callback(n.queue_free)
	_glue_node = null


# ---------------------------------------------------------------- Mesa Chueca
const TILT_SECS := 3.0
const TILT_ACCEL := 9.0
var _tilt_on := false
var _tilt_dir := Vector2.ZERO
var _tilt_node: Node3D = null


const TILT_DEG := 8.0
var _tilt_tw: Tween = null
var _tilt_ang := 0.0


## Inclina la mesa DE VERDAD (gira el modelo 3D sobre su centro); las canicas siguen la altura del tapete.
func _set_tilt_angle(deg: float) -> void:
	_tilt_ang = deg
	var k := Vector3.UP.cross(Vector3(_tilt_dir.x, 0.0, _tilt_dir.y))
	if k.length_squared() < 0.5:
		return
	# gira sobre la orilla de abajo (el lado que baja se queda en su lugar, el otro se levanta)
	var edge := 0.0
	for p in pockets:
		edge = maxf(edge, p.dot(_tilt_dir))
	var piv := Vector3(_tilt_dir.x, 0.0, _tilt_dir.y) * edge
	var b := Basis(k.normalized(), deg_to_rad(deg))
	arena.transform = Transform3D(b, piv - b * piv)
	Arena.tilt_normal = b.y.normalized()
	Arena.tilt_pivot = Vector2(piv.x, piv.z)
	_on_tilt_moved()


## En línea el invitado acomoda aquí la altura de sus canicas (no simulan física).
func _on_tilt_moved() -> void:
	pass


func _tilt_to(deg: float, secs: float, wobble := false) -> void:
	if _tilt_tw and _tilt_tw.is_valid():
		_tilt_tw.kill()
	_tilt_tw = create_tween()
	if wobble:
		# se chuecea de golpe con su rebote
		_tilt_tw.tween_method(_set_tilt_angle, _tilt_ang, deg * 1.35, secs * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tilt_tw.tween_method(_set_tilt_angle, deg * 1.35, deg * 0.85, secs * 0.3).set_trans(Tween.TRANS_SINE)
		_tilt_tw.tween_method(_set_tilt_angle, deg * 0.85, deg, secs * 0.25).set_trans(Tween.TRANS_SINE)
	else:
		_tilt_tw.tween_method(_set_tilt_angle, _tilt_ang, deg, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _start_tilt() -> void:
	var dirs := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
	if _tilt_ang > 0.01:
		_set_tilt_angle(0.0)
	_tilt_dir = dirs[randi() % dirs.size()]
	_tilt_on = true
	_tilt_to(TILT_DEG, 0.5, true)   # sin banda de flechas: ya se ve la mesa inclinada
	camera_rig.add_trauma(0.35, 0.0, Vector3(_tilt_dir.x, 0, _tilt_dir.y))
	juice.spawn_callout(hud, camera.unproject_position(Vector3(0, 1, 0)), "¡MESA CHUECA!", TazoDB.get_color("mesa_chueca"))


func _clear_tilt() -> void:
	if _tilt_on or _tilt_ang > 0.01:
		_tilt_to(0.0, 0.45)
	_tilt_on = false
	if _tilt_node and is_instance_valid(_tilt_node):
		_tilt_node.queue_free()
	_tilt_node = null


# ---------------------------------------------------------------- Tapete Nuevo
var _clean_on := false
var _clean_match := false   # evento Tapete Nuevo: toda la partida


func _set_clean(on: bool) -> void:
	_clean_on = on
	Marble.mud_off = on
	arena.set_surfaces_hidden(on, _ice_r if _ice_center.x < 900.0 else 0.0)
	if on:
		juice.spawn_callout(hud, camera.unproject_position(Vector3(0, 1, 0)), "¡TAPETE NUEVO!", TazoDB.get_color("tapete_nuevo"))


# ---------------------------------------------------------------- Hoyos Locos
var _crazy_left := 0
var _crazy_orig: Array[Vector2] = []


## Los hoyos (menos los tapados, el portátil y los de las islas) se van a otro lado de la banda.
func _shuffle_pockets() -> void:
	var poly: Array = []
	if _table_poly.is_empty():
		var hw := arena.half_width - 0.15
		var hl := arena.half_length - 0.15
		poly = [Vector2(-hw, -hl), Vector2(hw, -hl), Vector2(hw, hl), Vector2(-hw, hl)]
	else:
		poly = Array(_table_poly)
	var ctr := Vector2.ZERO
	for p in poly:
		ctr += p
	ctr /= float(poly.size())
	var lens: Array[float] = []
	var total := 0.0
	for i in range(poly.size()):
		var l := (poly[(i + 1) % poly.size()] as Vector2).distance_to(poly[i])
		lens.append(l)
		total += l
	var out: Array[Vector2] = []
	for i in range(pockets.size()):
		var keep := _pocket_blocked(i) or i == _trap_pocket_idx or i == _blink_idx \
			or (table_shape == "islas" and absf(pockets[i].x) < 0.1) or i == _upper_pk
		out.append(pockets[i] if keep else Vector2(999, 999))
	for i in range(out.size()):
		if out[i].x < 900.0:
			continue
		var best := pockets[i]
		for _t in range(40):
			var w := randf() * total
			var e := 0
			while e < lens.size() - 1 and w > lens[e]:
				w -= lens[e]
				e += 1
			var a: Vector2 = poly[e]
			var b: Vector2 = poly[(e + 1) % poly.size()]
			var pt := a.lerp(b, randf_range(0.12, 0.88))
			var nin := Vector2(-(b - a).y, (b - a).x).normalized()
			if nin.dot(ctr - pt) < 0.0:
				nin = -nin
			var q := _pocket_clear_of_rails(pt + nin * POCKET_EDGE, poly)
			var ok := true
			for o in out:
				if o.x < 900.0 and o.distance_to(q) < POCKET_R * 3.0:
					ok = false
			for m in _table_marbles():
				if Vector2(m.global_position.x, m.global_position.z).distance_to(q) < POCKET_R + R + 0.3:
					ok = false
			for ob in _round_obs:
				if q.distance_to(ob["c"]) < float(ob["r"]) + POCKET_R + 0.2:
					ok = false
			if ok:
				best = q
				break
		out[i] = best
	_set_pockets_to(out, true)


func _set_pockets_to(arr: Array[Vector2], fx: bool) -> void:
	pockets.clear()
	for p in arr:
		pockets.append(p)
	arena.set_pockets(pockets, _pocket_vis_r())
	if _timid_on:
		_set_timid_visual(true)
	if fx:
		for pk in pockets:
			juice.spawn_impact_vfx(Vector3(pk.x, 0.2, pk.y), 0.6, TazoDB.get_color("hoyos_locos"), false)
		juice.play_bumper_sfx(0.6)
	_pockets_moved()


## En línea el host le manda los hoyos nuevos al otro teléfono.
func _pockets_moved() -> void:
	pass


# ---------------------------------------------------------------- Tormenta de Corcholatas
var _storm: Array = []   # StaticBody3D
var _storm_turns := 0


func _start_storm() -> void:
	_clear_storm()
	var placed: Array[Vector2] = []
	for _k in range(3):
		var c := Vector2(999, 999)
		for _t in range(50):
			var q := Vector2(randf_range(-arena.half_width + 2.0, arena.half_width - 2.0), randf_range(-arena.half_length + 2.5, arena.half_length - 2.5))
			if not _inside_table(q, 1.6):
				continue
			var ok := true
			for m in _table_marbles():
				if Vector2(m.global_position.x, m.global_position.z).distance_to(q) < 1.9:
					ok = false
			for pk in pockets:
				if pk.distance_to(q) < POCKET_R + 2.0:
					ok = false
			for o in placed:
				if o.distance_to(q) < 2.6:
					ok = false
			for ob in _round_obs:
				if q.distance_to(ob["c"]) < float(ob["r"]) + 1.6:
					ok = false
			for bp in _blocker_polys:
				if Geometry2D.is_point_in_polygon(q, bp):
					ok = false
			if ok:
				c = q
				break
		if c.x > 900.0:
			continue
		placed.append(c)
		var body := arena.spawn_bumper(c)
		_storm.append(body)
		_round_obs.append({"c": c, "r": 1.0, "storm": true})
		var vis := body.get_node_or_null("BumperVisual") as Node3D
		if vis:
			vis.position.y = 7.0
			var tw := vis.create_tween()
			tw.tween_interval(0.12 * float(_k))
			tw.tween_property(vis, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(func() -> void:
				juice.spawn_impact_vfx(Vector3(c.x, 0.2, c.y), 0.8, TazoDB.get_color("tormenta"), false)
				juice.play_bumper_sfx(0.8)
				camera_rig.add_trauma(0.15))
	_storm_turns = 2
	juice.spawn_callout(hud, camera.unproject_position(Vector3(0, 1, 0)), "¡TORMENTA!", TazoDB.get_color("tormenta"))


func _clear_storm() -> void:
	for b in _storm:
		if is_instance_valid(b):
			arena.remove_obstacle(b)
	_storm.clear()
	_storm_turns = 0
	for i in range(_round_obs.size() - 1, -1, -1):
		if bool((_round_obs[i] as Dictionary).get("storm", false)):
			_round_obs.remove_at(i)


# ---------------------------------------------------------------- Eventos del volado nuevos
const WIND_SECS := 4.0
const WIND_ACCEL := 4.5
var _tremor_shots := 0
var _tremor_done := false
var _wind_turns := 0
var _wind_dir := Vector2.ZERO
var _wind_streaks: Array = []   # MeshInstance3D que cruzan la mesa


## Cámara que se sacude con el temblor (en línea el host se lo manda al otro).
func _tremor_fx() -> void:
	camera_rig.add_trauma(0.9)
	juice.haptic(60)
	juice.play_bumper_sfx(0.9)
	juice.spawn_callout(hud, camera.unproject_position(Vector3(0, 1, 0)), "¡TEMBLOR!", Color(0.85, 0.55, 0.30))


func _start_wind() -> void:
	var dirs := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
	_wind_dir = dirs[randi() % dirs.size()]
	_wind_turns = 6   # 3 tiros de cada uno
	_clear_wind()
	for i in range(12):
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(randf_range(1.6, 3.0), 0.09)
		mi.mesh = pm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1, 1, 1, 0.45)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.y = -_wind_dir.angle()
		add_child(mi)
		mi.position = Vector3(randf_range(-arena.half_width, arena.half_width), 0.05, randf_range(-arena.half_length, arena.half_length))
		mi.set_meta("spd", randf_range(5.0, 9.0))
		_wind_streaks.append(mi)


func _clear_wind() -> void:
	for n in _wind_streaks:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_wind_streaks.clear()


## Rayitas de viento cruzando la mesa (y la mosca siguiendo su canica). Cada cuadro.
func _tick_new_visuals(delta: float) -> void:
	_tick_events_visual(delta)
	if not _wind_streaks.is_empty():
		var hw := arena.half_width + 1.0
		var hl := arena.half_length + 1.0
		for n in _wind_streaks:
			var mi := n as MeshInstance3D
			if not is_instance_valid(mi):
				continue
			mi.position += Vector3(_wind_dir.x, 0, _wind_dir.y) * float(mi.get_meta("spd")) * delta
			if mi.position.x > hw:
				mi.position.x = -hw
			elif mi.position.x < -hw:
				mi.position.x = hw
			if mi.position.z > hl:
				mi.position.z = -hl
			elif mi.position.z < -hl:
				mi.position.z = hl
	if _ruleta_disk and is_instance_valid(_ruleta_disk) and not _ruleta_busy:
		# solo gira mientras arrastra (los primeros segundos del tiro), cada vez más lento
		if state == State.MOVING:
			_ruleta_vis_t += delta
			if _ruleta_vis_t < RULETA_SECS:
				_ruleta_disk.rotation.y -= RULETA_W * delta * (1.0 - _ruleta_vis_t / RULETA_SECS)
		else:
			_ruleta_vis_t = 0.0
	_tick_fly(delta)


# ---------------------------------------------------------------- Mosca (evento)
var _fly_ball: Marble = null
var _fly_node: Node3D = null
var _fly_t := 0.0


func _set_fly(b: Marble) -> void:
	_clear_fly()
	if not is_instance_valid(b):
		return
	_fly_ball = b
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.18
	sm.height = 0.3
	body.mesh = sm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.08, 0.07, 0.10)
	bmat.metallic = 0.4
	bmat.roughness = 0.3
	body.material_override = bmat
	root.add_child(body)
	for sx in [-1.0, 1.0]:
		var w := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.34, 0.18)
		w.mesh = pm
		var wm := StandardMaterial3D.new()
		wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.albedo_color = Color(0.85, 0.95, 1.0, 0.7)
		wm.cull_mode = BaseMaterial3D.CULL_DISABLED
		w.material_override = wm
		w.position = Vector3(sx * 0.2, 0.08, 0.05)
		w.name = "WingL" if sx < 0 else "WingR"
		root.add_child(w)
	add_child(root)
	_fly_node = root
	juice.spawn_callout(hud, camera.unproject_position(b.global_position + Vector3(0, 1.2, 0)), "¡MOSCA!", Color(0.45, 0.85, 0.40))


## La mosca se va (alguien le pegó a su canica).
func _clear_fly() -> void:
	if _fly_node and is_instance_valid(_fly_node):
		var n := _fly_node
		var tw := n.create_tween()
		tw.tween_property(n, "position", n.position + Vector3(randf_range(-6, 6), 7, randf_range(-6, 6)), 0.6).set_ease(Tween.EASE_IN)
		tw.tween_callback(n.queue_free)
	_fly_node = null
	_fly_ball = null


func _shoo_fly() -> void:
	if _fly_ball and is_instance_valid(_fly_ball):
		juice.spawn_onomatopoeia(camera.unproject_position(_fly_ball.global_position + Vector3(0, 1, 0)), "¡BZZZ!", Color(0.45, 0.85, 0.40))
	_clear_fly()


func _tick_fly(delta: float) -> void:
	if _fly_node == null or not is_instance_valid(_fly_node):
		return
	if _fly_ball == null or not is_instance_valid(_fly_ball) or _fly_ball.is_eliminated:
		_clear_fly()
		return
	_fly_t += delta
	var vis: Node3D = _fly_ball.visual if _fly_ball.visual else _fly_ball
	_fly_node.global_position = vis.global_position + Vector3(sin(_fly_t * 3.0) * 0.12, R + 0.25 + sin(_fly_t * 9.0) * 0.05, cos(_fly_t * 2.3) * 0.1)
	var flap := sin(_fly_t * 60.0) * 0.6
	var wl := _fly_node.get_node_or_null("WingL") as Node3D
	var wr := _fly_node.get_node_or_null("WingR") as Node3D
	if wl:
		wl.rotation.z = flap
	if wr:
		wr.rotation.z = -flap


# ---------------------------------------------------------------- Mesas nuevas
const RULETA_R := 4.0
const RULETA_W := 1.3      # rad/s
const RULETA_SECS := 5.0   # la ruleta arrastra lo que pasa encima los primeros segundos del tiro
var _ruleta_disk: Node3D = null
var _upper_pk := -1        # Doble Piso: el hoyo de arriba
var _ramp_rect := Rect2()  # Doble Piso: la rampa (x, z)
var _plat_rect := Rect2()


func _build_ruleta() -> void:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var cols := [Color(0.80, 0.14, 0.18), Color(0.10, 0.09, 0.12)]
	for y in range(256):
		for x in range(256):
			var p := Vector2(x - 127.5, y - 127.5)
			var r := p.length()
			if r > 127.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var c: Color
			if r > 118.0:
				c = Color(0.95, 0.80, 0.35)
			elif r < 26.0:
				c = Color(0.95, 0.80, 0.35) if r > 20.0 else Color(0.16, 0.45, 0.25)
			else:
				var seg := int(floor((p.angle() + PI) / TAU * 16.0)) % 16
				c = cols[seg % 2]
				if seg == 0:
					c = Color(0.16, 0.55, 0.28)
				if fmod((p.angle() + PI) / TAU * 16.0, 1.0) < 0.035:
					c = Color(0.95, 0.80, 0.35)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(RULETA_R * 2.0, RULETA_R * 2.0)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.albedo_texture = tex
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, 0.012, 0)
	add_child(mi)
	_table_nodes.append(mi)
	_ruleta_disk = mi


## Premios de la ruleta. Si al acabar el tiro una canica (de algún jugador) quedó parada encima,
## la ruleta da vueltas y cae en una casilla (16: 1 verde, 7 rojas, 8 negras):
##   verde: una canica de quien tiró se va directo a su botella (cuenta como metida)
##   roja:  +RULETA_RED_ADR de adrenalina para quien tiró
##   negra: la ruleta escupe esa canica a otro lado de la mesa
const RULETA_RED_ADR := 20
const RULETA_SPIN_SECS := 1.2
var _ruleta_busy := false
var _ruleta_done := false
var _ruleta_vis_t := 0.0
var force_ruleta := ""   # pruebas: fuerza la casilla


## Se llama cuando todo se paró. true = la ruleta va a girar y el tiro se cierra después.
func _ruleta_check() -> bool:
	if table_shape != "ruleta" or _ruleta_done or not _is_authority():
		return false
	_ruleta_done = true
	var on := _ruleta_ball()
	if on == null:
		return false
	var r := randi() % 16
	var kind := "verde" if r == 0 else ("negro" if r % 2 == 1 else "rojo")
	if force_ruleta != "":
		kind = force_ruleta
	_ruleta_busy = true
	_ruleta_fx(kind, Vector2(on.global_position.x, on.global_position.z))
	get_tree().create_timer(RULETA_SPIN_SECS).timeout.connect(_ruleta_apply.bind(kind, on, current))
	return true


## La canica de algún jugador más cercana al centro que esté encima del disco.
func _ruleta_ball() -> Marble:
	var on: Marble = null
	var best := RULETA_R - 0.35
	for b in balls:
		if not is_instance_valid(b) or b.is_eliminated or b.freeze:
			continue
		if int(ball_owner.get(b.get_instance_id(), -2)) < 0:
			continue
		var d := Vector2(b.global_position.x, b.global_position.z).length()
		if d < best:
			best = d
			on = b
	return on


func _ruleta_apply(kind: String, on: Marble, p: int) -> void:
	if state != State.MOVING:
		_ruleta_busy = false
		return
	match kind:
		"verde":
			var mine: Marble = null
			if is_instance_valid(on) and not on.is_eliminated and int(ball_owner.get(on.get_instance_id(), -2)) == p:
				mine = on
			else:
				var best := 999.0
				for b in balls:
					if is_instance_valid(b) and not b.is_eliminated and not b.freeze \
							and int(ball_owner.get(b.get_instance_id(), -2)) == p:
						var d := Vector2(b.global_position.x, b.global_position.z).length()
						if d < best:
							best = d
							mine = b
			if mine:
				# brinca de la ruleta al hoyo más cercano
				var from := Vector2(mine.global_position.x, mine.global_position.z)
				var pk := pockets[0]
				for q in pockets:
					if q.distance_to(from) < pk.distance_to(from):
						pk = q
				mine.freeze = true
				mine.collision_layer = 0
				mine.collision_mask = 0
				var tw := create_tween()
				tw.tween_method(func(t: float) -> void:
					if is_instance_valid(mine):
						var xz := from.lerp(pk, t)
						mine.global_position = Vector3(xz.x, R + sin(t * PI) * 3.0, xz.y), 0.0, 1.0, 0.5)
				await tw.finished
				if is_instance_valid(mine) and state == State.MOVING:
					_pocket(mine, pk)
		"rojo":
			shooters[p].add_adrenaline(RULETA_RED_ADR)
			_fly_adrenaline(shooters[p], RULETA_RED_ADR)
		"negro":
			if is_instance_valid(on) and not on.is_eliminated:
				var W := arena.half_width - 2.0
				var H := arena.half_length - 3.0
				var target := Vector2(randf_range(-W, W), randf_range(-H, H))
				if target.length() < RULETA_R + 2.0:
					target = target.normalized() * (RULETA_R + 3.0) if target.length() > 0.1 else Vector2(0, RULETA_R + 3.0)
				var spot := _free_spot_near(target)
				juice.spawn_impact_vfx(on.global_position + Vector3(0, 0.4, 0), 0.8, Color(0.1, 0.09, 0.12), true)
				on.global_position = Vector3(spot.x, R, spot.y)
				on.linear_velocity = Vector3.ZERO
				juice.spawn_impact_vfx(Vector3(spot.x, 0.4, spot.y), 0.8, UiKit.YELLOW, true)
	_ruleta_busy = false


## Lo que se ve: la ruleta da vueltas, frena y sale el letrero de la casilla.
func _ruleta_fx(kind: String, at: Vector2) -> void:
	if _ruleta_disk == null or not is_instance_valid(_ruleta_disk):
		return
	_ruleta_busy = true
	var tw := create_tween()
	tw.tween_property(_ruleta_disk, "rotation:y", _ruleta_disk.rotation.y - TAU * 2.5, RULETA_SPIN_SECS) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	juice.play_bounce_sfx(0.4, 1.8, -6.0)
	var txt := "¡VERDE! DIRECTO A LA BOTELLA"
	var col := Color(0.3, 0.85, 0.45)
	if kind == "rojo":
		txt = tr("¡ROJO! +%d ADRENALINA") % RULETA_RED_ADR
		col = UiKit.CORAL
	elif kind == "negro":
		txt = "¡NEGRO! LA RULETA LA ESCUPE"
		col = Color(0.75, 0.72, 0.85)
	var sp := camera.unproject_position(Vector3(at.x, 1.0, at.y))
	get_tree().create_timer(RULETA_SPIN_SECS * 0.85).timeout.connect(func() -> void:
		if is_inside_tree():
			juice.spawn_callout(hud, sp, txt, col)
			if not _is_authority():
				_ruleta_busy = false)


## Pared recta que rebota (para la plataforma del Doble Piso).
func _spawn_wall(a: Vector2, b: Vector2, thick: float, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = arena.collision_layer
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.85
	pm.friction = 0.02
	body.physics_material_override = pm
	var len := a.distance_to(b)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(len + thick, 3.0, thick)
	cs.shape = box
	cs.position = Vector3(0, 0.8, 0)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(len + thick, 0.9, thick)
	mi.mesh = bm
	mi.position = Vector3(0, 0.35, 0)
	mi.material_override = arena.make_prop_material(tint)
	body.add_child(mi)
	add_child(body)
	var mid := (a + b) * 0.5
	body.global_position = Vector3(mid.x, 0, mid.y)
	body.rotation.y = -(b - a).angle()
	_table_nodes.append(body)
	var dir := (b - a).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	var t2 := thick * 0.5
	_blocker_polys.append(PackedVector2Array([a + nrm * t2, b + nrm * t2, b - nrm * t2, a - nrm * t2]))
	_wall_segs.append([a + nrm * t2, b + nrm * t2, nrm])
	_wall_segs.append([a - nrm * t2, b - nrm * t2, -nrm])


## Doble Piso: plataforma en la banda izquierda con su propio hoyo; se sube por una rampa.
## Meter una canica tuya arriba vale DOBLE: se va otra de tus canicas a tu botella.
func _build_doble_piso() -> void:
	var W := arena.half_width - 0.15
	var px := -W + 3.6           # orilla de adentro de la plataforma
	var hz := 2.8
	var gap := 1.0
	var tint := Color(0.80, 0.70, 0.55)
	_spawn_wall(Vector2(-W, -hz), Vector2(px, -hz), 0.5, tint)
	_spawn_wall(Vector2(-W, hz), Vector2(px, hz), 0.5, tint)
	_spawn_wall(Vector2(px, -hz), Vector2(px, -gap), 0.5, tint)
	_spawn_wall(Vector2(px, gap), Vector2(px, hz), 0.5, tint)
	_plat_rect = Rect2(Vector2(-W, -hz), Vector2(px + W, hz * 2.0))
	_ramp_rect = Rect2(Vector2(px, -gap), Vector2(2.2, gap * 2.0))
	# piso de arriba (más claro) y la rampa con flechas
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = _plat_rect.size
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = arena._felt_color.lightened(0.18)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(_plat_rect.get_center().x, 0.008, _plat_rect.get_center().y)
	_table_nodes.append(mi)
	_table_nodes.append(arena.add_floor_zone(ZONE_BELT, _ramp_rect.get_center(), _ramp_rect.size, PI))
	var lb := Label3D.new()
	lb.text = "x2"
	lb.font = UiKit.FONT
	lb.font_size = 96
	lb.pixel_size = 0.014
	lb.outline_size = 22
	lb.outline_modulate = UiBox.INK
	lb.modulate = UiKit.YELLOW
	lb.rotation_degrees = Vector3(-90, 0, 0)
	add_child(lb)
	lb.global_position = Vector3(_plat_rect.get_center().x, 0.05, -hz + 0.9)
	_table_nodes.append(lb)
	# el hoyo de arriba
	var up := Vector2(-W + POCKET_EDGE + 0.1, 0.0)
	pockets.append(up)
	_upper_pk = pockets.size() - 1
	arena.set_pockets(pockets, _pocket_vis_r())


## La rampa: subirla frena mucho; si no llega arriba, se regresa rodando.
func _tick_ramp(delta: float) -> void:
	for m in _table_marbles():
		if m.freeze:
			continue
		var xz := Vector2(m.global_position.x, m.global_position.z)
		if not _ramp_rect.has_point(xz):
			continue
		m.sleeping = false
		var v := m.linear_velocity
		if v.x < 0.0:
			v.x += 11.0 * delta   # subiendo (hacia la plataforma)
			if v.x > -0.6:
				v.x = 0.8         # no le alcanzó: se regresa
		else:
			v.x += 4.0 * delta    # bajando: agarra vuelo
		m.linear_velocity = v


## Doble Piso: una canica tuya entró arriba. Otra de tus canicas se va también a tu botella.
func _upper_bonus(scorer: Marble) -> void:
	var o := int(ball_owner.get(scorer.get_instance_id(), -2))
	if o != current or not _is_authority():
		return
	var best: Marble = null
	for b in balls:
		if is_instance_valid(b) and b != scorer and not b.is_eliminated and not b.freeze \
				and int(ball_owner.get(b.get_instance_id(), -2)) == current:
			best = b
			break
	juice.spawn_callout(hud, camera.unproject_position(Vector3(pockets[_upper_pk].x, 1.0, pockets[_upper_pk].y)), "¡DOBLE PISO x2!", UiKit.YELLOW)
	if best:
		_pocket(best, pockets[_upper_pk])


## Portería: medio ancho de la boca y fondo del hueco (ver "porteria" en _build_table).
const GOAL_HW := 3.0
const GOAL_D := 2.0
const GOAL_SCENE := preload("res://assets/models/porteria.glb")


## Portería: el modelo 3D (postes con franjas y red) sobre el hueco de cada cabecera.
func _build_porteria() -> void:
	var H := arena.half_length - 0.15
	for sz in [-1.0, 1.0]:
		var g: Node3D = GOAL_SCENE.instantiate()
		add_child(g)
		# el modelo trae la red hacia -Z; en la cabecera de abajo (z+) se voltea
		g.global_position = Vector3(0, 0, sz * (H - GOAL_D))
		g.rotation.y = 0.0 if sz < 0.0 else PI
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_table_nodes.append(g)


# === Añadido modular (para todas las mesas) y mesas L / T / estrella

## Mesas simples que pueden salir más angostas o más cortas (las de gimmick usan medidas fijas).
const STRETCH_SHAPES := ["ovalo", "estadio", "hexagono", "cacahuate", "cruz", "octagono", "hex_plano",
	"muescas", "reloj_arena", "mesa_l", "mesa_t", "estrella"]
## Mesas donde pueden salir paredes cuadradas adentro.
const BLOCK_SHAPES := ["rect", "ovalo", "estadio", "hexagono", "cacahuate", "cruz", "octagono", "redondo",
	"hex_plano", "muescas", "reloj_arena", "mesa_l", "mesa_t", "estrella"]
const BLOCK_CHANCE := 0.35

var _mod_blocks: Array = []   # paredes cuadradas de adentro: [centro: Vector2, lado: float]
var force_blocks := false     # pruebas: siempre pone paredes


## Esquinas mordidas de un rectángulo. cuts: {índice de esquina: [nx, nz]} (0 arriba-izq, 1 arriba-der,
## 2 abajo-der, 3 abajo-izq). Los hoyos van en las esquinas que quedan y en las 2 puntas de cada mordida.
func _cut_rect(W: float, H: float, cuts: Dictionary) -> Dictionary:
	var poly: Array = []
	var pk: Array = []
	var corners := [Vector2(-W, -H), Vector2(W, -H), Vector2(W, H), Vector2(-W, H)]
	for i in range(4):
		var c: Vector2 = corners[i]
		if not cuts.has(i):
			poly.append(c)
			pk.append(c)
			continue
		var nx: float = cuts[i][0]
		var nz: float = cuts[i][1]
		var sx := signf(c.x)
		var sz := signf(c.y)
		var a: Vector2
		var b: Vector2
		if i % 2 == 0:
			a = c - Vector2(0, sz * nz)
			b = c - Vector2(sx * nx, 0)
		else:
			a = c - Vector2(sx * nx, 0)
			b = c - Vector2(0, sz * nz)
		poly.append(a)
		poly.append(c - Vector2(sx * nx, sz * nz))
		poly.append(b)
		pk.append(a)
		pk.append(b)
	return {"poly": poly, "pk": pk}


func _shaped_table(kind: String, W: float, H: float) -> Dictionary:
	match kind:
		"mesa_l":
			# le falta una esquina (cualquiera) de tamaño variable; hoyo extra en la banda larga de enfrente
			var ci := randi() % 4
			var md := _cut_rect(W, H, {ci: [W * randf_range(0.55, 1.15), H * randf_range(0.35, 0.75)]})
			var far := Vector2(-W if ci == 1 or ci == 2 else W, 0)
			(md["pk"] as Array).append(far)
			return md
		"mesa_t":
			# barra ancha en una cabecera y tronco angosto hacia la otra (a veces de cabeza)
			var sw := W * randf_range(0.48, 0.68)
			var bh := 2.0 * H * randf_range(0.3, 0.45)
			var cut := [W - sw, 2.0 * H - bh]
			return _cut_rect(W, H, {2: cut, 3: cut} if randf() < 0.5 else {0: cut, 1: cut})
		_:
			# estrella de 6 picos (2 a los lados y 4 en diagonal); arriba y abajo quedan valles,
			# donde salen las blancas, así ningún hoyo queda pegado a la salida
			var ir := randf_range(0.64, 0.8)
			var poly: Array = []
			var pk: Array = []
			for k in range(12):
				var a := float(k) * PI / 6.0
				var v := Vector2(cos(a), sin(a)) * Vector2(W, H) * (1.0 if k % 2 == 0 else ir)
				poly.append(v)
				if k % 2 == 0:
					pk.append(v)
			return {"poly": poly, "pk": pk}


## Añadido modular: a veces salen 2 o 4 paredes cuadradas adentro (simétricas al girar 180°),
## lejos de hoyos, del acomodo del centro, de las salidas y de otros obstáculos.
func _place_mod_blocks(W: float, H: float) -> void:
	var want := force_blocks or "--bloques" in OS.get_cmdline_user_args()
	if not want:
		if not table_shape in BLOCK_SHAPES or not _gimmicks_allowed() or randf() >= BLOCK_CHANCE:
			return
	var sd := randf_range(1.8, 2.8)
	var pairs := 2 if randf() < 0.5 else 1
	for _try in range(60):
		if _mod_blocks.size() >= pairs * 2:
			break
		var c := Vector2(randf_range(sd * 0.5 + 1.3, W - 2.0) * (1.0 if randf() < 0.5 else -1.0),
			randf_range(4.2, H - 5.0) * (1.0 if randf() < 0.5 else -1.0))
		# lejos del acomodo del centro (triángulo o anillo)
		var ok := c.length() >= maxf(5.5, _rack_ring_r + R + 1.0) + sd * 0.75
		for q in [c, -c]:
			if not _inside_table(q, sd * 0.75 + 1.2):
				ok = false
			for pkv in pockets:
				if q.distance_to(pkv) < POCKET_R + sd * 0.75 + 1.6:
					ok = false
			for ob in _round_obs:
				if q.distance_to(ob["c"]) < float(ob["r"]) + sd + 1.2:
					ok = false
			for bl in _mod_blocks:
				if q.distance_to(bl[0]) < sd * 2.0 + 1.4:
					ok = false
		if not ok:
			continue
		for q in [c, -c]:
			_mod_blocks.append([q, sd])
			_round_obs.append({"c": q, "r": sd * 0.6})


## Mesa NAVIDAD: radio del pino (tapón) y regalos parejos para los dos lados.
const PINE_R := 2.5
const PINE_SCRIPT := preload("res://scripts/billiard/Pino.gd")
const NAV_DECO := preload("res://scripts/billiard/NavidadDeco.gd")
const NAV_GIFTS := [[Vector2(-5.2, -8.2), 1.7], [Vector2(5.2, 8.2), 1.7], [Vector2(5.0, -6.6), 1.4], [Vector2(-5.0, 6.6), 1.4]]


func _build_navidad() -> void:
	var W := arena.half_width - 0.15
	var H := arena.half_length - 0.15
	for k in NAV_GIFTS.size():
		var c: Vector2 = NAV_GIFTS[k][0]
		var sd: float = NAV_GIFTS[k][1]
		_spawn_block(c, sd)
		# el bloque se ve como regalo (mismo choque que un bloque normal)
		var body: Node3D = _table_nodes.back()
		for ch in body.get_children():
			if ch is MeshInstance3D:
				ch.queue_free()
		var g := NAV_DECO.gift(Vector3(sd, sd * randf_range(0.62, 0.8), sd), k)
		g.rotation.y = 0.0
		body.add_child(g)
	var lights: Node3D = NAV_DECO.rail_lights(W, H)
	arena.add_child(lights)
	_table_nodes.append(lights)
	var snow: Node3D = NAV_DECO.snowfall(W, H)
	add_child(snow)
	_table_nodes.append(snow)


## Pared cuadrada adentro de la mesa (para la guía también cuenta como 4 bandas).
func _spawn_block(c: Vector2, sd: float) -> void:
	_spawn_wall(c - Vector2(0.005, 0), c + Vector2(0.005, 0), sd, arena._rail_color)
	# se ve como un pedazo de banda: borde oscuro, cojín y tapa más clara
	var body: Node3D = _table_nodes.back()
	for ch in body.get_children():
		if ch is MeshInstance3D:
			ch.queue_free()
	var tint: Color = arena._rail_color
	for layer in [[sd + 0.16, 0.9, Color(0.07, 0.06, 0.11)], [sd, 1.0, tint.darkened(0.35)],
			[sd - 0.42, 1.06, tint.lightened(0.12)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(layer[0], layer[1], layer[0])
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = layer[2]
		mi.material_override = mat
		mi.position = Vector3(0, float(layer[1]) * 0.5, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
	# _spawn_wall la dejó como pared delgada: se corrige su contorno y sus 4 lados
	_blocker_polys.pop_back()
	_wall_segs.pop_back()
	_wall_segs.pop_back()
	var h := sd * 0.5
	var q := [c + Vector2(-h, -h), c + Vector2(h, -h), c + Vector2(h, h), c + Vector2(-h, h)]
	_blocker_polys.append(PackedVector2Array(q))
	for i in range(4):
		var a: Vector2 = q[i]
		var b: Vector2 = q[(i + 1) % 4]
		var mid := (a + b) * 0.5
		_wall_segs.append([a, b, (mid - c).normalized()])


# === Eventos del volado (0.9.13): mesa chueca por turnos, diablito, meteoritos y tentáculos.
# Lo físico lo decide _is_authority() (en línea el host) y lo que se ve sale en los dos teléfonos
# (el de red manda un mensaje en cada *_fx).

var _mud_on := false
var _tilt_ev_left := 0          # Mesa Chueca (evento): tiros que faltan inclinados


## En línea los dos teléfonos sortean igual lo del evento (el de red siembra con la del volado).
func _ev_seed(_n: int) -> void:
	pass


func _ev_unseed() -> void:
	pass


func _reset_events() -> void:
	_world_turns = 0
	# se decide una vez por partida, con su propio dado (no mueve el azar de lo demás)
	var wr := RandomNumberGenerator.new()
	wr.randomize()
	_world_at = wr.randi_range(WORLD_TURN_MIN, WORLD_TURN_MAX) if wr.randf() < WORLD_CHANCE else -1
	_tilt_ev_left = 0
	_clean_match = false
	_diablito_left = 0
	_diablito_wait = 0
	if not _diab.is_empty():
		_spinning = maxi(0, _spinning - 1)
	_diab = {}
	if _diab_node and is_instance_valid(_diab_node):
		_diab_node.queue_free()
	_diab_node = null
	_meteor_shots = 0
	_meteor_plan.clear()
	_meteor_planned = false
	_tent_shots = 0
	_clear_tentacles(false)


## Al acabar cada tiro (en los dos teléfonos).
func _events_end_shot() -> void:
	_meteor_planned = false
	_meteor_plan.clear()
	if _meteor_shots > 0:
		_meteor_shots -= 1
	for t in _tents:
		t["used"] = false
	if _tent_shots > 0:
		_tent_shots -= 1
		if _tent_shots == 0:
			_clear_tentacles(true)


## Físico (solo quien manda), cada cuadro mientras ruedan.
func _tick_events(delta: float) -> void:
	if not _is_authority():
		return
	# el diablero sale una vez por tiro, a medio tiro
	if _diablito_left > 0 and _diab.is_empty() and _shot_elapsed >= _diab_at and _shot_elapsed - delta < _diab_at:
		_maybe_diablito()
	if not _diab.is_empty():
		_tick_diablito(delta)
	if _meteor_shots > 0:
		if not _meteor_planned:
			_plan_meteors()
		for i in range(_meteor_plan.size() - 1, -1, -1):
			if _shot_elapsed >= float(_meteor_plan[i][0]):
				var c: Vector2 = _meteor_plan[i][1]
				_meteor_plan.remove_at(i)
				_meteor_launch(c)
	if _tent_shots > 0 and not _tents.is_empty():
		_tick_tentacles()


func _tick_events_visual(delta: float) -> void:
	if _diab_node and is_instance_valid(_diab_node):
		_diab_vis_t += delta
		var k := _diab_vis_t / DIABLITO_SECS
		var W := arena.half_width + DIABLITO_OUT
		var x := lerpf(-_diab_vis_dir * W, _diab_vis_dir * W, k)
		_diab_node.global_position = Vector3(x, absf(sin(_diab_vis_t * 16.0)) * 0.18, _diab_vis_z)
		_diab_node.rotation.z = sin(_diab_vis_t * 16.0) * 0.05
		if int(_diab_vis_t * 10.0) % 2 == 0 and int((_diab_vis_t - delta) * 10.0) % 2 == 1:
			juice.spawn_impact_vfx(Vector3(x - _diab_vis_dir * 1.2, 0.1, _diab_vis_z), 0.35, Color(0.85, 0.78, 0.65), false)
		if k >= 1.0:
			_diab_node.queue_free()
			_diab_node = null
	var t := Time.get_ticks_msec() / 1000.0
	for i in range(_tents.size()):
		var d: Dictionary = _tents[i]
		var holder: Node3D = d["node"]
		if not is_instance_valid(holder):
			continue
		var pi := int(d["pk"])
		if pi < pockets.size():
			var pk: Vector2 = pockets[pi]
			holder.global_position = Vector3(pk.x, 0.0, pk.y)
			if not bool(d.get("anim", false)):
				# en reposo: se mece y ve hacia el centro de la mesa
				var to := -pk
				if to.length() > 0.1:
					holder.rotation.y = lerp_angle(holder.rotation.y, -to.angle(), 0.08)
				(d["model"] as Node3D).rotation.z = sin(t * 2.2 + float(i) * 1.7) * 0.12


## Carga un modelo .glb (sin sombras). Si no existe, una caja para que no truene.
func _load_model(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var ps := load(path) as PackedScene
		if ps:
			var n: Node3D = ps.instantiate()
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return n
	var f := MeshInstance3D.new()
	f.mesh = BoxMesh.new()
	return f


# ---------------------------------------------------------------- Diablito (Central de Abastos)
const DIABLERO_PATH := "res://assets/models/diablero.glb"
const DIABLITO_SECS := 2.8      # lo que tarda en cruzar
const DIABLITO_OUT := 6.0       # arranca y termina fuera de la mesa
const DIABLERO_SCALE := 2.3
var _diablito_left := 0         # cuántas veces más va a pasar
var _diablito_wait := 0         # tiros seguidos sin que pase
var _diab_at := 0.5             # a qué segundo del tiro aparece
var _diab: Dictionary = {}      # cruce en curso (quien manda): z, dir, t, carried, dropped
var _diab_node: Node3D = null
var _diab_vis_t := 0.0
var _diab_vis_dir := 1.0
var _diab_vis_z := 0.0


func _maybe_diablito() -> void:
	_diablito_wait += 1
	if randf() > 0.4 and _diablito_wait < 3:
		return
	_diablito_wait = 0
	_diablito_left -= 1
	# pasa por donde hay canicas
	var zs: Array = []
	for m in _table_marbles():
		if not m.freeze and not m.is_eliminated:
			zs.append(m.global_position.z)
	var hl := arena.half_length - 4.0
	var z := clampf(float(zs.pick_random()) if not zs.is_empty() else randf_range(-hl, hl), -hl, hl)
	var dir := 1.0 if randf() < 0.5 else -1.0
	_diab = {"z": z, "dir": dir, "t": 0.0, "carried": [], "dropped": false}
	_spinning += 1   # el tiro no se acaba mientras cruza
	_diablito_fx(z, dir)


## Lo que se ve: el diablero cruza la mesa gritando.
func _diablito_fx(z: float, dir: float) -> void:
	if _diab_node and is_instance_valid(_diab_node):
		_diab_node.queue_free()
	var n := _load_model(DIABLERO_PATH)
	add_child(n)
	_diab_vis_t = 0.0
	_diab_vis_dir = dir
	_diab_vis_z = z
	n.global_position = Vector3(-dir * (arena.half_width + DIABLITO_OUT), 0.0, z)
	n.rotation.y = 0.0 if dir < 0.0 else PI   # el modelo corre hacia -X
	n.scale = Vector3.ONE * DIABLERO_SCALE
	_diab_node = n
	juice.spawn_callout(hud, camera.unproject_position(Vector3(0, 1.5, z)), "¡GOLPE AVISA!", UiKit.YELLOW)
	juice.play_bumper_sfx(0.5)


func _tick_diablito(delta: float) -> void:
	_diab["t"] = float(_diab["t"]) + delta
	var dir := float(_diab["dir"])
	var z := float(_diab["z"])
	var k := float(_diab["t"]) / DIABLITO_SECS
	var W := arena.half_width + DIABLITO_OUT
	var x := lerpf(-dir * W, dir * W, k)
	var carried: Array = _diab["carried"]
	if not bool(_diab["dropped"]):
		for m in _table_marbles():
			if m.freeze or m.is_eliminated or m in carried:
				continue
			var p := m.global_position
			var ahead := (p.x - x) * dir
			if absf(p.z - z) < 1.8 and ahead > -0.6 and ahead < 3.2:
				carried.append(m)
				m.linear_velocity = Vector3.ZERO
				m.freeze = true
				m.collision_layer = 0
				m.collision_mask = 0
				juice.spawn_impact_vfx(p, 0.5, UiKit.YELLOW, false)
		# las que se lleva van arriba de las cajas
		for i in range(carried.size()):
			var c: Marble = carried[i]
			if is_instance_valid(c):
				c.global_position = Vector3(x + dir * (2.4 - float(i % 3) * 0.7), R + 3.2 + float(i / 3) * 0.8,
					z + (0.3 if i % 2 == 0 else -0.3))
		# al llegar a la otra banda las avienta adentro de la mesa
		if x * dir > arena.half_width - 2.5:
			_diab["dropped"] = true
			for c in carried:
				if is_instance_valid(c):
					_drop_back(c, Vector2(dir * (arena.half_width - 2.5), z), -dir)
			carried.clear()
	if k >= 1.0:
		_diab = {}
		_spinning = maxi(0, _spinning - 1)


## Regresa una canica a la mesa cerca de `near` (hacia adentro si cae fuera de la forma).
func _drop_back(m: Marble, near: Vector2, push_x: float) -> void:
	var spot := near
	for _i in range(30):
		if _inside_table(spot, R + 0.5):
			break
		spot = spot.lerp(Vector2.ZERO, 0.12)
	spot = _free_spot_near(spot)
	m.freeze = false
	m.collision_layer = Marble.LAYER_MAIN
	m.collision_mask = m.get_ground_collision_mask()
	m.global_position = Vector3(spot.x, R, spot.y)
	m.linear_velocity = Vector3(push_x * randf_range(2.0, 4.0), 0.0, randf_range(-2.0, 2.0))


# ---------------------------------------------------------------- Lluvia de meteoritos
const METEOR_PATH := "res://assets/models/meteoro.glb"
const METEOR_FALL := 0.6        # segundos de caída
const METEOR_R := 3.4           # radio de la onda
var _meteor_shots := 0
var _meteor_plan: Array = []    # [segundo del tiro, punto]
var _meteor_planned := false


func _plan_meteors() -> void:
	_meteor_planned = true
	var times := [0.4, 1.0, 1.7]
	for tt in times:
		for _try in range(30):
			var c := Vector2(randf_range(-arena.half_width + 2.0, arena.half_width - 2.0),
				randf_range(-arena.half_length + 3.0, arena.half_length - 3.0))
			if not _inside_table(c, 1.2):
				continue
			var ok := true
			for pk in pockets:
				if pk.distance_to(c) < POCKET_R + 1.5:
					ok = false
			if ok:
				_meteor_plan.append([tt, c])
				break


func _meteor_launch(c: Vector2) -> void:
	_spinning += 1   # el tiro espera a que caiga
	_meteor_fx(c)
	get_tree().create_timer(METEOR_FALL).timeout.connect(func() -> void:
		_spinning = maxi(0, _spinning - 1)
		if not is_inside_tree() or state != State.MOVING:
			return
		# onda leve: empuja todo lo que esté cerca (también a la tiradora)
		for m in _table_marbles():
			if m.freeze or m.is_eliminated:
				continue
			var d := Vector2(m.global_position.x, m.global_position.z) - c
			var dist := d.length()
			if dist < METEOR_R:
				var n := d / dist if dist > 0.01 else Vector2.from_angle(randf() * TAU)
				var v := n * (10.0 * (1.0 - dist / METEOR_R) + 3.0)
				m.sleeping = false
				m.linear_velocity += Vector3(v.x, 0.0, v.y))


## Lo que se ve: la piedra cae en diagonal con estela, pega, cráter y letrero.
func _meteor_fx(c: Vector2) -> void:
	var rock := _load_model(METEOR_PATH)
	add_child(rock)
	var from := Vector3(c.x + 5.0, 18.0, c.y - 6.0)
	var to := Vector3(c.x, R, c.y)
	rock.global_position = from
	rock.scale = Vector3.ONE * 1.3
	# estela: cono que brilla, alineado con la caída
	var trail := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.6
	cm.height = 4.5
	trail.mesh = cm
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.albedo_color = Color(1.0, 0.55, 0.15, 0.55)
	trail.material_override = tm
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)
	var dirv := (to - from).normalized()
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		if not is_instance_valid(rock):
			return
		var p := from.lerp(to, k)
		rock.global_position = p
		rock.rotation = Vector3(k * 9.0, k * 5.0, 0.0)
		if is_instance_valid(trail):
			trail.global_position = p - dirv * 2.4
			trail.look_at(p + dirv, Vector3.UP if absf(dirv.y) < 0.99 else Vector3.RIGHT)
			trail.rotate_object_local(Vector3.RIGHT, -PI * 0.5), 0.0, 1.0, METEOR_FALL).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func() -> void:
		if is_instance_valid(trail):
			trail.queue_free()
		var at := Vector3(c.x, 0.3, c.y)
		juice.spawn_impact_vfx(at, 1.0, Color(1.0, 0.55, 0.15), true)
		juice.spawn_impact_vfx(at + Vector3(0, 0.6, 0), 0.8, UiKit.YELLOW, true)
		juice.play_rock_sfx(1.0)
		juice.haptic(40)
		camera_rig.add_trauma(0.3, 0.0, Vector3.ZERO)
		juice.spawn_callout(hud, camera.unproject_position(at + Vector3(0, 1.2, 0)), "¡PUM!", Color(1.0, 0.6, 0.2))
		_spawn_crater(c)
		if is_instance_valid(rock):
			# se hunde y desaparece
			var t2 := rock.create_tween()
			t2.tween_interval(0.5)
			t2.tween_property(rock, "scale", Vector3.ONE * 0.01, 0.4).set_ease(Tween.EASE_IN)
			t2.tween_callback(rock.queue_free))


## Cráter (mancha quemada) que se desvanece.
func _spawn_crater(c: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.4
	cyl.bottom_radius = 1.4
	cyl.height = 0.01
	cyl.radial_segments = 24
	mi.mesh = cyl
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.08, 0.05, 0.04, 0.55)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(c.x, 0.015, c.y)
	var tw := mi.create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(m, "albedo_color:a", 0.0, 1.0)
	tw.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- Hoyos con tentáculos
const TENTACLE_PATH := "res://assets/models/tentaculo.glb"
const TENT_REACH := 1.8         # qué tan lejos del labio alcanzan
const TENT_SCALE := 1.7
var _tent_shots := 0
var _tents: Array = []          # {node, model, pk, used, anim}


func _spawn_tentacles() -> void:
	_clear_tentacles(false)
	for i in range(pockets.size()):
		if _pocket_blocked(i):
			continue
		var holder := Node3D.new()
		add_child(holder)
		var model := _load_model(TENTACLE_PATH)
		holder.add_child(model)
		var pk: Vector2 = pockets[i]
		holder.global_position = Vector3(pk.x, 0.0, pk.y)
		holder.rotation.y = -(-pk).angle()
		holder.scale = Vector3.ONE * 0.01
		var tw := holder.create_tween()
		tw.tween_interval(float(i) * 0.08)
		tw.tween_property(holder, "scale", Vector3.ONE * TENT_SCALE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tents.append({"node": holder, "model": model, "pk": i, "used": false, "anim": false})
	juice.play_bumper_sfx(0.3)


func _clear_tentacles(animated: bool) -> void:
	for d in _tents:
		var h: Node3D = d["node"]
		if not is_instance_valid(h):
			continue
		if animated:
			var tw := h.create_tween()
			tw.tween_property(h, "scale", Vector3.ONE * 0.01, 0.3).set_ease(Tween.EASE_IN)
			tw.tween_callback(h.queue_free)
		else:
			h.queue_free()
	_tents.clear()


## Cada tentáculo manotea una vez por tiro a la primera canica que se le acerque.
func _tick_tentacles() -> void:
	for i in range(_tents.size()):
		var d: Dictionary = _tents[i]
		if bool(d["used"]) or int(d["pk"]) >= pockets.size():
			continue
		var pk: Vector2 = pockets[int(d["pk"])]
		for m in _table_marbles():
			if m.freeze or m.is_eliminated:
				continue
			var xz := Vector2(m.global_position.x, m.global_position.z)
			var to := pk - xz
			var dist := to.length()
			if dist > POCKET_R + TENT_REACH or dist < 0.01:
				continue
			var v := Vector2(m.linear_velocity.x, m.linear_velocity.z)
			if v.length() < 0.5 or v.dot(to) <= 0.0:
				continue
			# ¡PLAF! la avienta lejos del hoyo
			var away := -to / dist
			var nv := away * maxf(9.0, v.length() * 0.9) + away.orthogonal() * randf_range(-2.0, 2.0)
			m.linear_velocity = Vector3(nv.x, 0.0, nv.y)
			d["used"] = true
			_tentacle_slap_fx(i, xz)
			break


## Lo que se ve: el tentáculo voltea hacia la canica y la azota.
func _tentacle_slap_fx(i: int, at: Vector2) -> void:
	if i < 0 or i >= _tents.size():
		return
	var d: Dictionary = _tents[i]
	var holder: Node3D = d["node"]
	var model: Node3D = d["model"]
	if not is_instance_valid(holder):
		return
	d["used"] = true
	d["anim"] = true
	var pk := Vector2(holder.global_position.x, holder.global_position.z)
	holder.rotation.y = -(at - pk).angle()
	var tw := model.create_tween()
	tw.tween_property(model, "rotation:z", 0.55, 0.07)
	tw.tween_property(model, "rotation:z", -0.45, 0.08).set_ease(Tween.EASE_IN)
	tw.tween_property(model, "rotation:z", 0.0, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: d["anim"] = false)
	juice.spawn_impact_vfx(Vector3(at.x, 0.4, at.y), 0.6, Color(0.7, 0.35, 0.95), false)
	juice.spawn_callout(hud, camera.unproject_position(Vector3(at.x, 1.0, at.y)), "¡PLAF!", Color(0.8, 0.5, 1.0))
	juice.play_bounce_sfx(0.7, 0.8, -2.0)


# ---------------------------------------------------------------- Eventos de mundo
# Pasan de la nada a media partida, sin moneda: el host decide al empezar algunos turnos y los dos
# teléfonos lo aplican con la misma semilla (`salt`). El diablito ni se anuncia: solo pasa.
# Son raros: 5% de las partidas tienen UNO, en un turno al azar. (Meteoritos sin aprobar: fuera de la lista;
# su código sigue para probarlo con --evento_mundo=meteoritos.)
const WORLD_EVENTS := ["diablito", "tentaculos", "tormenta", "mesa_chueca", "hoyos_locos", "tapete_nuevo"]
const WORLD_CHANCE := 0.05      # por partida
const WORLD_TURN_MIN := 3       # el turno en que pasa se escoge entre estos
const WORLD_TURN_MAX := 10
const WORLD_NAMES := {"meteoritos": "¡LLUVIA DE METEORITOS!", "tentaculos": "¡SALIERON TENTÁCULOS DE LOS HOYOS!",
	"tormenta": "¡TORMENTA DE CORCHOLATAS!", "mesa_chueca": "¡SE CHUECEÓ LA MESA!", "hoyos_locos": "¡SE VOLVIERON LOCOS LOS HOYOS!",
	"tapete_nuevo": "¡TAPETE NUEVO!"}
var _world_turns := 0
var _world_at := -1             # turno en que pasa el evento de esta partida (-1: esta partida no hay)
var _ev_salt := 0


func _maybe_world_event() -> void:
	if not _is_authority() or state == State.GAME_OVER or _tuto_on:
		return
	_world_turns += 1
	var forced := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evento_mundo=") and _world_turns == 2:
			forced = arg.split("=")[1]
	if forced == "" and _world_turns != _world_at:
		return
	var pool := WORLD_EVENTS.filter(func(id): return _volado_event_ok(String(id)) and not _world_busy(String(id)))
	if forced != "":
		pool = [forced]
	if pool.is_empty():
		return
	_world_at = -1
	var id := String(pool.pick_random())
	var salt := randi() % 100000
	# un instante después del cambio de turno, para que salga "de la nada" y el invitado ya tenga el turno
	get_tree().create_timer(randf_range(0.5, 1.1)).timeout.connect(func() -> void:
		if is_inside_tree() and state != State.GAME_OVER and state != State.INTRO:
			_world_event(id, salt))


func _world_busy(id: String) -> bool:
	match id:
		"diablito": return _diablito_left > 0 or not _diab.is_empty()
		"meteoritos": return _meteor_shots > 0
		"tentaculos": return _tent_shots > 0
		"tormenta": return _storm_turns > 0
		"mesa_chueca": return _tilt_ev_left > 0 or _tilt_on
		"hoyos_locos": return _crazy_left > 0
		"tapete_nuevo": return _clean_match
	return false


## Arranca un evento de mundo (en los dos teléfonos; el de red lo manda al invitado).
func _world_event(id: String, salt: int) -> void:
	_ev_salt = salt
	if _is_authority() and WORLD_NAMES.has(id):
		_flash_status(String(WORLD_NAMES[id]), UiKit.YELLOW)
	match id:
		"diablito":
			if _is_authority():
				_diablito_left = 1
				_diablito_wait = 5
				_diab_at = randf_range(0.3, 1.4)
		"meteoritos":
			if _is_authority():
				_meteor_shots = 1
			camera_rig.add_trauma(0.15, 0.0, Vector3.ZERO)
		"tentaculos":
			_tent_shots = 3
			_spawn_tentacles()
		"tormenta":
			_ev_seed(1)
			_start_storm()
			_ev_unseed()
		"mesa_chueca":
			_tilt_ev_left = 3
			if not _tilt_on:
				_ev_seed(100)
				_start_tilt()
				_ev_unseed()
		"hoyos_locos":
			_crazy_orig = pockets.duplicate()
			_crazy_left = 4
			if _is_authority():
				_shuffle_pockets()
		"tapete_nuevo":
			_clean_match = true
			_set_clean(true)



# ------------------------------------------------------------------ Tutorial (primera partida)
# La primera partida de alguien nuevo siempre es igual: mesa normal, 3 y 3 canicas acomodadas, rompes
# tú, sin eventos ni reloj, y la IA tira flojito a donde no hay nada (la ganas). Mientras se enseña un
# paso de "lee esto" el juego está en pausa; los de "haz esto" esperan a que lo hagas.

const TUTO_THEME_SEED := 20261210
## de quién es cada canica del rombo (en el orden de _rack_spots)
const TUTO_OWNERS := [1, 0, 1, 1, 0, 0]

var _tuto_on := false
var _tuto: Tutorial = null
var _tuto_stage := 0          # 0 cómo tirar, 1 esperando el tiro, 2 botella, 3 Tazos, 4 ya nada (salvo la dorada)
var _tuto_turn := 0
var _tuto_tazo_after := 0
var _tuto_gold_shown := false


## ¿Esta partida es la del tutorial? Solo la primera de alguien que nunca ha jugado (contra la IA).
func _tutorial_wanted() -> bool:
	if "--tutorial" in OS.get_cmdline_user_args():
		return get_script() != null and String(get_script().resource_path) == "res://scripts/billiard/BilliardMatch.gd"
	if get_script() == null or String(get_script().resource_path) != "res://scripts/billiard/BilliardMatch.gd":
		return false
	if GameConfig.game_mode != GameConfig.GameMode.VS_AI:
		return false
	return not GameConfig.seen.has("tutorial") and int(GameConfig.stats.get("games", 0)) == 0


func _tuto_reset() -> void:
	if _tuto and is_instance_valid(_tuto):
		_tuto.close()
		_tuto.queue_free()
	_tuto = null
	_tuto_on = _tutorial_wanted()
	_tuto_stage = 0
	_tuto_turn = 0
	_tuto_tazo_after = 0
	_tuto_gold_shown = false


func _tuto_ui() -> Tutorial:
	if _tuto == null or not is_instance_valid(_tuto):
		_tuto = Tutorial.new()
		hud.add_child(_tuto)
		_tuto.skipped.connect(_tuto_skip)
		_tuto.closed.connect(_tuto_closed)
	hud.move_child(_tuto, -1)   # encima de las botellas y los Tazos
	return _tuto


func _tuto_screen(p: Vector3) -> Vector2:
	return camera.unproject_position(p)


func _tuto_on_turn() -> void:
	_tuto_turn += 1
	if _tuto_stage == 0 and current == 0:
		_tuto_stage = 1
		var s := shooters[0]
		var sp := _tuto_screen(s.global_position)
		var target := sp + Vector2(0, -200)
		for b in balls:
			if is_instance_valid(b) and not b.is_eliminated and int(ball_owner.get(b.get_instance_id(), -2)) == 0:
				target = _tuto_screen(b.global_position)
				break
		var back := sp - (target - sp).normalized() * 170.0
		_tuto_ui().show_step(tr("CÓMO TIRAR"), tr("Arrastra hacia atrás para apuntar y suelta para tirar. ¡Pégale a TU canica!"),
			[Vector3(sp.x, sp.y, 70.0), Vector3(target.x, target.y, 46.0)], [], "drag", sp, back, false)
		return
	if _tuto_stage == 2:
		_tuto_stage = 3
		_tuto_tazo_after = _tuto_turn
		var rects: Array = []
		if _bottles.size() > 0 and is_instance_valid(_bottles[0]):
			rects.append(_bottles[0].get_global_rect())
		var pk := pockets[0] if not pockets.is_empty() else Vector2.ZERO
		for q in pockets:
			if q.y > pk.y or (q.y == pk.y and q.x > pk.x):
				pk = q
		var pp := _tuto_screen(Vector3(pk.x, 0, pk.y))
		_tuto_ui().show_step(tr("LA BOTELLA"), tr("Cada canica TUYA que metes llena tu botella. Si se cae tu tiradora es FALTA."),
			[Vector3(pp.x, pp.y, 58.0)], rects, "tap", pp, pp, true)
		return
	if _tuto_stage == 3 and current == 0 and _tuto_turn > _tuto_tazo_after:
		_tuto_stage = 4
		var s := shooters[0]
		s.add_adrenaline(TazoDB.ADRENALINE_MAX)
		_fly_adrenaline(s, TazoDB.ADRENALINE_MAX)
		_update_hud()
		var bar: Control = floating_hud._tazo_bar
		if bar and is_instance_valid(bar):
			var r := bar.get_global_rect()
			var tap := Vector2(r.get_center().x, r.position.y + r.size.y * 0.68)
			_tuto_ui().show_step(tr("LOS TAZOS"), tr("¡Te llenamos la ADRENALINA! Toca un Tazo para usar su poder."),
				[], [r], "tap", tap, tap, false)
		return
	if gold != null and is_instance_valid(gold) and not _tuto_gold_shown and current == 0:
		_tuto_gold_shown = true
		_tuto_show_gold.call_deferred()


## La dorada sale creciendo: se espera tantito para que se vea dentro del hueco de luz.
func _tuto_show_gold() -> void:
	var gen := _toss_gen
	await get_tree().create_timer(0.45).timeout
	if gen != _toss_gen or gold == null or not is_instance_valid(gold) or state != State.AIMING or current != 0:
		return
	if not is_dragging:
		var gp := _tuto_screen(gold.global_position)
		_tuto_ui().show_step(tr("LA DORADA"), tr("Cuando llenas tu botella sale la DORADA: métela para ganar. Si la metes antes, ¡pierdes!"),
				[Vector3(gp.x, gp.y, 52.0)], [], "", gp, gp, true)


## Ya tiró (o usó un Tazo): se quita el paso de "haz esto" que estuviera.
func _tuto_on_shot() -> void:
	if _tuto and is_instance_valid(_tuto) and _tuto.is_showing() and not _tuto.is_modal():
		_tuto.close()
	if _tuto_stage == 1:
		_tuto_stage = 2


func _tuto_closed() -> void:
	pass


func _tuto_skip() -> void:
	_tuto_stage = 4
	_tuto_gold_shown = true
	GameConfig.mark_seen("tutorial")


func _tuto_end() -> void:
	if _tuto and is_instance_valid(_tuto):
		_tuto.close()
	GameConfig.mark_seen("tutorial")


## La IA del tutorial juega "de verdad" (apunta a sus canicas, con su fuerza normal) pero falla por
## poquito: la canica pega cerca del hoyo y no entra. Si por suerte mete una, no pasa nada, pero nunca
## se le deja quedarse sin canicas (ni meter la dorada).
func _tuto_bot_plan() -> Dictionary:
	var plan := _ai_best_plan()
	var vel: Vector3 = plan.get("vel", Vector3.ZERO)
	if vel.length() < 0.5:
		return plan
	var p := current
	var left := _own_left(p)
	var miss := randf_range(5.0, 8.0) if left > 1 else (randf_range(11.0, 15.0) if left == 1 else randf_range(16.0, 22.0))
	vel = vel.rotated(Vector3.UP, deg_to_rad(miss) * (1.0 if randf() < 0.5 else -1.0))
	plan["vel"] = vel * randf_range(0.85, 1.0)
	return plan


# ------------------------------------------------------------------ Cono de la vergüenza
# El que pierde trae un cono en su tiradora en la revancha; si la gana, se le cae.

var _cone_for := -1        # quién lo trae en la siguiente ronda (lugar local)
var _cone: Cono = null
var _cone_announce := false


func _apply_cone() -> void:
	if _cone and is_instance_valid(_cone):
		_cone.queue_free()
	_cone = null
	if _cone_for < 0 or _cone_for >= shooters.size() or _tuto_on:
		return
	_cone = Cono.put_on(shooters[_cone_for])
	_cone_announce = true


func _cone_callout() -> void:
	if _cone == null or not is_instance_valid(_cone) or _cone_for < 0:
		return
	var sp := camera.unproject_position(shooters[_cone_for].global_position + Vector3(0, 1.8, 0))
	var txt := tr("¡CONO DE LA VERGÜENZA!") if _cone_for == 0 else tr("%s TRAE EL CONO") % _name(_cone_for)
	juice.spawn_callout(hud, sp, txt, Cono.ORANGE)


func _cone_result(winner: int) -> void:
	if _cone and is_instance_valid(_cone):
		if winner == _cone_for:
			_cone.knock_off()
			var sp := camera.unproject_position(shooters[winner].global_position + Vector3(0, 1.8, 0))
			juice.spawn_callout(hud, sp, tr("¡ADIÓS CONO!"), Cono.ORANGE)
	_cone = null if winner == _cone_for else _cone
	_cone_for = 1 - winner


# ------------------------------------------------------------------ Tomatazo
# Desde el menú de frases: un tomate vuela de tu tarjeta de perfil a la del rival. Solo se ve.

const TOMATOES_PER_MATCH := 2
const TOMATO_WAIT_MS := 20000     # entre un tomatazo y otro (para que no se spamee)
var _tomatoes_left := TOMATOES_PER_MATCH
var _tomato_ready_at := 0
var _ai_tomato_used := false


func _tomato_allowed() -> bool:
	return not _tuto_on and shooters.size() >= 2


func _throw_tomato(from_p: int) -> void:
	if from_p < 0 or from_p > 1 or floating_hud._cards.size() < 2:
		return
	var a: Control = floating_hud._cards[from_p]
	var b: Control = floating_hud._cards[1 - from_p]
	if not is_instance_valid(a) or not is_instance_valid(b):
		return
	Tomatazo.throw(hud, a.get_global_rect().get_center(), b.get_global_rect().get_center(), b)
	juice.play_bounce_sfx(0.4, 1.3, -6.0)
	get_tree().create_timer(Tomatazo.FLY).timeout.connect(func() -> void:
		juice.play_bounce_sfx(0.9, 0.55, -2.0)
		juice.haptic(25))


# ------------------------------------------------------------------ CAUGHT IN 4K
# Cada tiro se va guardando (dónde está cada canica en cada cuadro de física). Si al final salió algo
# épico, de suerte o un desastre, aparece el botón CAUGHT IN 4K y se puede ver otra vez en cámara lenta.
# En línea no se puede pausar a media partida: ahí el botón sale al final con el mejor tiro.

const K4_MAX_FRAMES := 60 * 10
var _k4_frames: Array = []
var _k4_src := {}
var _k4_nodes := {}
var _k4_rec := false
var _k4_clip: Dictionary = {}      # el último que vale la pena
var _k4_best: Dictionary = {}      # el mejor de la partida (para el final)
var _k4_btn: Button = null
var _k4_over_btn: Button = null
var _k4_btn_gen := 0


func _k4_reset() -> void:
	_k4_frames = []
	_k4_src = {}
	_k4_nodes = {}
	_k4_rec = false
	_k4_clip = {}
	_k4_best = {}
	_k4_hide_btn()
	if _k4_over_btn and is_instance_valid(_k4_over_btn):
		_k4_over_btn.queue_free()
	_k4_over_btn = null


func _k4_begin() -> void:
	_k4_frames = []
	_k4_src = {}
	_k4_rec = true


func _k4_record() -> void:
	if not _k4_rec or _k4_frames.size() >= K4_MAX_FRAMES:
		return
	var fr := {}
	for c in marbles_container.get_children():
		var m := c as Marble
		if m == null:
			continue
		var id := m.get_instance_id()
		var sm: MeshInstance3D = _k4_nodes.get(id)
		if sm == null or not is_instance_valid(sm):
			sm = m.get_node_or_null("Visual/DeformPivot/SphereMesh") as MeshInstance3D
			if sm == null:
				continue
			_k4_nodes[id] = sm
		if not _k4_src.has(id):
			_k4_src[id] = [sm.mesh, sm.material_override, sm.get_surface_override_material(0)]
		fr[id] = [sm.global_transform, sm.is_visible_in_tree() and not m.is_eliminated]
	_k4_frames.append(fr)


## ¿Qué tan bueno (o malo) fue el tiro? "" = nada especial.
func _k4_kind(own_in: int, shooter_in: bool) -> Array:
	if own_in >= 3:
		return ["epico", 10]
	if own_in == 2 and _shot_hits >= 5:
		return ["epico", 7]
	if own_in >= 1 and _shot_walls >= 7:
		return ["suerte", 6]
	if shooter_in and own_in == 0 and _shot_hits == 0:
		return ["desastre", 6]
	return ["", 0]


func _k4_eval(_p: int, own_in: int, shooter_in: bool) -> void:
	_k4_rec = false
	if _tuto_on or _k4_frames.size() < 20:
		return
	var r := _k4_kind(own_in, shooter_in)
	if String(r[0]) == "":
		return
	_k4_clip = {"frames": _k4_frames, "src": _k4_src, "kind": r[0], "score": r[1]}
	if _k4_best.is_empty() or int(r[1]) >= int(_k4_best.get("score", 0)):
		_k4_best = _k4_clip
	if _k4_live_ok():
		_k4_show_btn()


## ¿Se puede ver la repetición a media partida? (en línea no: el juego no se puede pausar)
func _k4_live_ok() -> bool:
	return true


func _k4_show_btn() -> void:
	_k4_hide_btn()
	_k4_btn_gen += 1
	var gen := _k4_btn_gen
	var b := UiKit.button("● CAUGHT IN 4K", Replay4K.RED, 24, 70)
	b.custom_minimum_size = Vector2(320, 70)
	hud.add_child(b)
	b.reset_size()
	var vs := get_viewport().get_visible_rect().size
	b.position = Vector2(vs.x * 0.5 - b.size.x * 0.5, vs.y * 0.17)
	b.pivot_offset = b.size * 0.5
	b.scale = Vector2(0.4, 0.4)
	b.create_tween().tween_property(b, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var clip := _k4_clip
	b.pressed.connect(func() -> void:
		_k4_hide_btn()
		_k4_play(clip))
	_k4_btn = b
	# se quita solo después de un ratito
	get_tree().create_timer(5.0).timeout.connect(func() -> void:
		if gen == _k4_btn_gen:
			_k4_hide_btn())


func _k4_hide_btn() -> void:
	if _k4_btn and is_instance_valid(_k4_btn):
		_k4_btn.queue_free()
	_k4_btn = null


func _k4_play(clip: Dictionary) -> void:
	if clip.is_empty():
		return
	is_dragging = false
	if _stick:
		_stick.stop()
	aim_visual.clear_aim()
	var over := game_over_modal.visible
	game_over_modal.visible = false
	var r := Replay4K.play(hud, self, marbles_container, clip)
	r.finished.connect(func() -> void:
		if over and is_inside_tree():
			game_over_modal.visible = true)


func _k4_on_finish() -> void:
	_k4_hide_btn()
	if _k4_best.is_empty() or not is_inside_tree():
		return
	if _k4_over_btn and is_instance_valid(_k4_over_btn):
		_k4_over_btn.queue_free()
	var vb := modal_restart_button.get_parent().get_parent() as Container
	if vb == null:
		return
	var b := UiKit.button("● CAUGHT IN 4K", Replay4K.RED, 22, 64)
	var clip := _k4_best
	b.pressed.connect(func() -> void: _k4_play(clip))
	vb.add_child(b)
	vb.move_child(b, modal_restart_button.get_parent().get_index())
	_k4_over_btn = b


# ------------------------------------------------------------------ Mesas con su propio "cuerpo"
# (Sartén): se esconden las bandas y el fieltro cambia de shader; al cambiar de mesa
# todo regresa como estaba.

var _skin_hidden: Array = []
var _skin_felt_prev: Shader = null


func _skin_table(felt: Shader, hide_felt: bool = false) -> void:
	for mm in arena._rail_mmis:
		if mm.visible:
			mm.visible = false
			_skin_hidden.append(mm)
	for n in arena.find_children("*", "MeshInstance3D", true, false):
		var mi0 := n as MeshInstance3D
		if mi0.visible and mi0.material_override != null and mi0.material_override == arena._skin_rail_mat:
			mi0.visible = false
			_skin_hidden.append(mi0)
	if hide_felt:
		for n in arena.find_children("*", "MeshInstance3D", true, false):
			var mf := n as MeshInstance3D
			if mf.visible and mf.material_override != null and mf.material_override == arena._skin_felt_mat:
				mf.visible = false
				_skin_hidden.append(mf)
	if arena._skin_felt_mat and felt:
		if _skin_felt_prev == null:
			_skin_felt_prev = arena._skin_felt_mat.shader
		arena._skin_felt_mat.shader = felt


func _skin_table_undo() -> void:
	for n in _skin_hidden:
		if is_instance_valid(n):
			(n as Node3D).visible = true
	_skin_hidden.clear()
	if _skin_felt_prev and arena._skin_felt_mat:
		arena._skin_felt_mat.shader = _skin_felt_prev
	_skin_felt_prev = null


# ------------------------------------------------------------------ Mesa Sartén
# Redonda, con la sartén 3D (assets/models/sarten.obj) en lugar de las bandas y fondo de hierro con
# aceite. 2 hoyos que cambian de lugar cada SARTEN_EVERY turnos; el turno de antes sale el aviso (un
# aro amarillo que late donde van a caer). Huevos estrellados: zonas blanditas que frenan.

const SARTEN_MODEL := "res://assets/models/sarten.obj"
const SARTEN_EGG_R := 2.3
const SARTEN_POCKET := 1.25           # solo hay 2 hoyos: un poco más grandes
const SARTEN_HOLES := 2
const SARTEN_EVERY := 2               # cada cuántos turnos brincan los hoyos
const SARTEN_RAMP := 1.6              # ancho de la orilla que se sube
const SARTEN_RAMP_ACC := 34.0         # qué tan fuerte regresa la orilla
var _sarten_on := false
var _sarten_r := 9.0
var _sarten_next: Array = []          # a dónde van a brincar (Vector2 por hoyo)
var _sarten_marks: Array = []
var _sarten_eggs: Array = []          # centros (Vector2) de los huevos
var _sarten_turns := 0


func _build_sarten() -> void:
	_sarten_on = true
	_sarten_turns = 0
	var rr := _sarten_r
	# fuera las bandas de la mesa (la pared es la sartén) y fondo de hierro con aceite
	_skin_table(load("res://assets/shaders/sarten_fondo.gdshader"))
	if arena._skin_felt_mat:
		arena._skin_felt_mat.set_shader_parameter("radius", rr)
	var s := (rr + 0.3) / 7.66
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/sarten_pintado.gdshader")
	mat.set_shader_parameter("cut_floor", false)
	var ol := ShaderMaterial.new()
	ol.shader = load("res://assets/shaders/toon_outline.gdshader")
	ol.set_shader_parameter("outline_width", 0.12 / s)
	ol.set_shader_parameter("outline_color", Color(0.13, 0.05, 0.08))
	mat.next_pass = ol
	var pan := MeshInstance3D.new()
	pan.mesh = load(SARTEN_MODEL)
	pan.material_override = mat
	pan.scale = Vector3.ONE * s
	pan.position = Vector3(0, -0.54 * s - 0.04, 0)
	add_child(pan)
	_table_nodes.append(pan)
	# 1 o 2 huevos estrellados, lejos del centro (ahí arrancan las canicas) y de los hoyos
	_sarten_eggs.clear()
	var n_eggs := 2 if randf() < 0.5 else 1
	var a0 := randf() * TAU
	for i in n_eggs:
		var c := Vector2.ZERO
		for _t in 12:
			var a := a0 + PI * float(i) + randf_range(-0.9, 0.9)
			c = Vector2.from_angle(a) * randf_range(rr * 0.42, rr * 0.58)
			var ok := true
			for pk in pockets:
				if c.distance_to(pk) < SARTEN_EGG_R + _pocket_vis_r() + 0.6:
					ok = false
			if ok:
				break
		_sarten_eggs.append(c)
		var egg := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(SARTEN_EGG_R * 2.6, SARTEN_EGG_R * 2.6)
		egg.mesh = q
		var em := ShaderMaterial.new()
		em.shader = load("res://assets/shaders/huevo.gdshader")
		em.set_shader_parameter("seed", randf() * 9.0)
		egg.material_override = em
		egg.position = Vector3(c.x, 0.03, c.y)
		egg.rotation_degrees.y = randf() * 360.0
		add_child(egg)
		_table_nodes.append(egg)
	_sarten_next.clear()
	arena.set_pockets(pockets, _pocket_vis_r())


## Deja la mesa como estaba (bandas y fieltro) al cambiar a otra forma.
func _sarten_undo() -> void:
	if not _sarten_on:
		return
	_sarten_on = false
	_sarten_clear_marks()


func _sarten_clear_marks() -> void:
	for mk in _sarten_marks:
		if is_instance_valid(mk):
			mk.queue_free()
	_sarten_marks.clear()


## Lugar para un hoyo cerca de la orilla: sin canicas encima, lejos de los huevos, de los otros
## hoyos (los de ahorita y los ya escogidos) y de donde estaba ese mismo hoyo.
func _sarten_spot(avoid: Array) -> Vector2:
	var best := Vector2.ZERO
	var best_d := -1.0
	for _t in 32:
		var c := Vector2.from_angle(randf() * TAU) * randf_range(_sarten_r - 3.0, _sarten_r - 2.3)
		var d := 99.0
		for b in _all_rolling():
			d = minf(d, c.distance_to(Vector2(b.global_position.x, b.global_position.z)))
		for e: Vector2 in _sarten_eggs:
			d = minf(d, c.distance_to(e) - SARTEN_EGG_R + 0.5)
		for v: Vector2 in avoid:
			d = minf(d, (c.distance_to(v) - _sarten_r * 0.8) + 3.0)
		if d > best_d:
			best_d = d
			best = c
		if d > _pocket_vis_r() + Marble.MARBLE_RADIUS + 1.2:
			return c
	return best


func _all_rolling() -> Array:
	var out: Array = []
	for sh in shooters:
		if is_instance_valid(sh) and not sh.is_eliminated:
			out.append(sh)
	for b in balls:
		if is_instance_valid(b):
			out.append(b)
	return out


## Aviso: aros amarillos que laten donde van a caer los hoyos el próximo turno.
func _sarten_show_marks() -> void:
	_sarten_clear_marks()
	for c: Vector2 in _sarten_next:
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = _pocket_vis_r() * 0.86
		tm.outer_radius = _pocket_vis_r() * 1.05
		tm.rings = 32
		tm.ring_segments = 6
		mi.mesh = tm
		mi.scale = Vector3(1, 0.12, 1)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.85, 0.3, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = m
		mi.position = Vector3(c.x, 0.06, c.y)
		add_child(mi)
		_sarten_marks.append(mi)
		_table_nodes.append(mi)
		var tw := mi.create_tween().set_loops()
		tw.tween_property(mi, "scale", Vector3(1.18, 0.12, 1.18), 0.4).set_trans(Tween.TRANS_SINE)
		tw.tween_property(mi, "scale", Vector3(0.9, 0.12, 0.9), 0.4).set_trans(Tween.TRANS_SINE)


## Turno nuevo: cada SARTEN_EVERY turnos los hoyos brincan a donde estaba el aviso; el turno de antes
## se escogen los lugares nuevos y se marcan.
func _sarten_new_turn() -> void:
	if not _sarten_on or pockets.size() < SARTEN_HOLES:
		return
	_sarten_turns += 1
	var phase := _sarten_turns % SARTEN_EVERY
	if phase == 0 and not _sarten_next.is_empty():
		# brincan (si una canica quedó justo en el aviso, ese hoyo busca otro lugar libre)
		for i in SARTEN_HOLES:
			var c: Vector2 = _sarten_next[i]
			for b in _all_rolling():
				if c.distance_to(Vector2(b.global_position.x, b.global_position.z)) < _pocket_vis_r() + Marble.MARBLE_RADIUS:
					c = _sarten_spot([pockets[1 - i] if i == 0 else _sarten_next[0]])
					break
			pockets[i] = c
		arena.set_pockets(pockets, _pocket_vis_r())
		_sarten_next.clear()
		_sarten_clear_marks()
		var mid := (pockets[0] + pockets[1]) * 0.5
		var sp := camera.unproject_position(Vector3(mid.x, 0.5, mid.y))
		juice.spawn_callout(hud, sp, tr("¡LOS HOYOS SE MOVIERON!"), UiKit.YELLOW)
	elif phase == SARTEN_EVERY - 1:
		# aviso: el siguiente turno brincan aquí
		_sarten_next.clear()
		var a := _sarten_spot([pockets[0], pockets[1]])
		_sarten_next.append(a)
		_sarten_next.append(_sarten_spot([pockets[0], pockets[1], a]))
		_sarten_show_marks()


## Huevos: lo que rueda encima se frena como si pisara slime.
## Orillas: la sartén es honda, así que cerca de la pared la canica "sube", se frena y regresa
## rodando (empuje hacia el centro que crece mientras más trepa).
func _sarten_physics(delta: float) -> void:
	var k := exp(-3.2 * delta)
	var r0 := _sarten_r - SARTEN_RAMP
	for b in _all_rolling():
		var p := Vector2(b.global_position.x, b.global_position.z)
		var rb0 := b as RigidBody3D
		var dist := p.length()
		if rb0 and dist > r0 and dist > 0.01:
			var t := clampf((dist - r0) / SARTEN_RAMP, 0.0, 1.0)
			var acc := -p / dist * (SARTEN_RAMP_ACC * t * (0.4 + t))
			rb0.linear_velocity += Vector3(acc.x, 0.0, acc.y) * delta
		for e: Vector2 in _sarten_eggs:
			if p.distance_to(e) < SARTEN_EGG_R:
				var rb := b as RigidBody3D
				if rb:
					rb.linear_velocity = Vector3(rb.linear_velocity.x * k, rb.linear_velocity.y, rb.linear_velocity.z * k)
				break
