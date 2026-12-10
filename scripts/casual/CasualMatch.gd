extends BilliardMatch
class_name CasualMatch
## Modo Casual: tú solo contra la mesa. Mete todas tus canicas con tiros limitados.
## Cada nivel se genera con una semilla fija (siempre sale igual): forma de mesa, colores y acomodo.

const FORMATIONS := ["rombo", "fila", "anillo", "dispersas", "esquinas", "cruz"]

var level: int = 1
var shots_left: int = 0
var _goal: int = 0
var _advance_next := false
var _star_row: StarRow = null
var _shots_total: int = 0


func _ready() -> void:
	super._ready()
	modal_menu_button.pressed.disconnect(_on_menu_pressed)
	modal_menu_button.pressed.connect(_to_map)
	pause_menu_button.pressed.disconnect(_on_menu_pressed)
	pause_menu_button.pressed.connect(_to_map)


func _to_map() -> void:
	GameConfig.open_casual_map = true
	_on_menu_pressed()


## Mesas por etapa: las primeras son sencillas; las raras (islas con portales) no salen en Carrera.
const EASY_SHAPES := ["rect", "ovalo", "estadio"]
const MID_SHAPES := ["rect", "ovalo", "estadio", "hexagono", "octagono", "cuadrado", "redondo"]
const HARD_SHAPES := ["rect", "ovalo", "estadio", "hexagono", "octagono", "cuadrado", "redondo",
	"cacahuate", "cruz", "dona", "reloj", "pinball"]


func _pick_shape() -> String:
	if force_shape != "":
		return force_shape
	var pool: Array = EASY_SHAPES if level <= 5 else (MID_SHAPES if level <= 14 else HARD_SHAPES)
	return String(pool[(level - 1) % pool.size()])


## Tiros: al menos 1.5 por canica (redondeado hacia arriba) y un colchón extra al principio.
static func shots_for(goal: int, lvl: int) -> int:
	var base := int(ceil(float(goal) * 1.5))
	return base + (2 if lvl <= 5 else 1)


func start_round() -> void:
	if _advance_next:
		_advance_next = false
		GameConfig.casual_level += 1
	level = GameConfig.casual_level
	seed(level * 7919 + 13)
	super.start_round()
	_ai_pending = false
	# Sin rival: la segunda tiradora se guarda fuera de la mesa
	var s1 := shooters[1]
	s1.is_eliminated = true
	s1.visible = false
	s1.freeze = true
	s1.collision_layer = 0
	s1.collision_mask = 0
	s1.global_position = Vector3(0, -20, 0)
	for b in balls:
		if is_instance_valid(b):
			b.queue_free()
	balls.clear()
	ball_owner.clear()
	# la meta sube despacio: +1 canica cada 4 niveles, máximo 8
	_goal = clampi(3 + (level - 1) / 4, 3, 8)
	_spawn_formation(FORMATIONS[(level * 5 + 2) % FORMATIONS.size()], _goal)
	randomize()
	shots_left = shots_for(_goal, level)
	_shots_total = shots_left
	current = 0
	_apply_avatars()
	if _trays.size() == 2:
		_trays[0].slots = _goal
		_trays[1].visible = false
		_place_trays.call_deferred()
	_toss_in(balls.duplicate(), tr("NIVEL %d · METE %d EN %d TIROS") % [level, _goal, shots_left])


func _spawn_formation(kind: String, n: int) -> void:
	var col: Color = shooters[0].marble_color.lerp(Color(1.0, 0.45, 0.3), 0.0)
	var spots: Array[Vector2] = []
	var sp := 2.0 * R + 0.2
	match kind:
		"rombo":
			var rows := [1, 2, 3, 2, 1, 1]
			for ri in range(rows.size()):
				for j in range(int(rows[ri])):
					spots.append(Vector2((float(j) - float(rows[ri] - 1) * 0.5) * sp, (float(ri) - 2.5) * sp * 0.9 - 2.0))
		"fila":
			for i in range(n):
				spots.append(Vector2((float(i % 5) - 2.0) * sp * 1.3, -2.0 - float(i / 5) * 3.0))
		"anillo":
			for i in range(n):
				var a := TAU * float(i) / float(n)
				spots.append(Vector2(cos(a), sin(a)) * 3.2 + Vector2(0, -2.0))
		"esquinas":
			for i in range(n):
				var pk := pockets[i % pockets.size()]
				spots.append(pk * 0.62 + Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)))
		"cruz":
			for i in range(n):
				var arm := i % 4
				var d := 1.6 + float(i / 4) * sp
				var v: Vector2 = [Vector2(d, 0), Vector2(-d, 0), Vector2(0, d), Vector2(0, -d)][arm]
				spots.append(v + Vector2(0, -2.0))
		_:
			pass
	var placed := 0
	for c in spots:
		if placed >= n:
			break
		_add_ball(_playable_spot(c), col)
		placed += 1
	while placed < n:
		var rnd := Vector2(randf_range(-arena.half_width, arena.half_width), randf_range(-arena.half_length, arena.half_length * 0.3)) * 0.6
		_add_ball(_playable_spot(rnd), col)
		placed += 1


## Lugar cercano a `c` donde la canica SÍ se puede meter: lejos de la banda, con línea limpia a
## un hoyo y con línea limpia desde la tiradora. Así ningún nivel es imposible.
func _playable_spot(c: Vector2) -> Vector2:
	if _playable(c):
		return c
	for ring in range(1, 12):
		var rr := float(ring) * 0.7
		var steps := 8 + ring * 2
		for k in range(steps):
			var a := TAU * float(k) / float(steps) + float(ring) * 0.37
			var q := c + Vector2(cos(a), sin(a)) * rr
			if _playable(q):
				return q
	# respaldo: cualquier lugar jugable de la mesa
	for attempt in range(200):
		var q := Vector2(randf_range(-arena.half_width, arena.half_width), randf_range(-arena.half_length, arena.half_length)) * 0.8
		if _playable(q):
			return q
	return _free_spot_near(c)


func _playable(c: Vector2) -> bool:
	if not _spot_ok(c, arena.half_width - 1.0, arena.half_length - 1.0):
		return false
	if not _inside_table(c, R + 0.9):
		return false
	var home: Vector2 = _home[0]
	if c.distance_to(home) < 3.0 or not _clear_line(home, c, null):
		return false
	for pk in pockets:
		if _clear_line(c, pk, pk):
			return true
	return false


## Línea libre de paredes, isla del centro y obstáculos (sin contar canicas).
func _clear_line(a: Vector2, b: Vector2, pocket) -> bool:
	for i in range(1, 10):
		var t := float(i) / 10.0
		var q := a.lerp(b, t)
		var near_pk: bool = pocket != null and q.distance_to(pocket as Vector2) < POCKET_R * 1.6
		if not near_pk and not _inside_table(q, R * 0.9):
			return false
		for ob in _round_obs:
			if q.distance_to(ob["c"]) < float(ob["r"]) + R + 0.1:
				return false
		for bp in _blocker_polys:
			if Geometry2D.is_point_in_polygon(q, bp):
				return false
	return true


func _add_ball(xz: Vector2, col: Color) -> void:
	var b := _spawn_marble(xz, col, col.lightened(0.4), OBJECT_STYLE)
	b.player_id = 0
	balls.append(b)
	ball_owner[b.get_instance_id()] = 0


func _maybe_spawn_gold() -> void:
	pass


func _specials_allowed() -> bool:
	return false


## Hielo, aceite y bandas desde el nivel 8 (sin hoyos que se tapan: en Carrera frustran).
func _gimmicks_allowed() -> bool:
	return level >= 8


func _blink_allowed() -> bool:
	return false


func _tick_clock(_delta: float) -> void:
	pass


func _resolve_shot() -> void:
	if _quake_turn:
		super._resolve_shot()
		return
	var own_in := 0
	var shooter_in := false
	for e in _shot_pocketed:
		if String(e["kind"]) == "ball":
			own_in += 1
		elif String(e["kind"]) == "shooter":
			shooter_in = true
	scores[0] += own_in
	_end_shot_effects(0)
	var adr := mini(_shot_hits * 4 + _shot_walls * 2, 30) + own_in * 12
	if adr > 0:
		shooters[0].add_adrenaline(adr)
		floating_hud.pulse_adrenaline()
	shots_left -= 1
	if shooter_in:
		_respawn_shooter(0, _free_spot_near(_home[0]))
		_flash_status("¡TIRADORA AL HOYO! VUELVE A SU LUGAR", UiKit.CORAL)
	if _own_left(0) == 0:
		_finish_casual(true)
	elif shots_left <= 0:
		_finish_casual(false)
	else:
		if own_in >= 2:
			_flash_status(tr("¡COMBO x%d!") % own_in, UiKit.YELLOW)
		_begin_turn()


func _stars() -> int:
	var spare_max := maxi(_shots_total - _goal, 1)
	if shots_left * 2 >= spare_max:
		return 3
	return 2 if shots_left >= 1 else 1


func _finish_casual(win: bool) -> void:
	state = State.GAME_OVER
	aim_visual.clear_aim()
	_status.visible = false
	var lines: Array[String] = []
	if _star_row == null:
		_star_row = StarRow.new(52.0)
		_star_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var vb := winner_label.get_parent()
		vb.add_child(_star_row)
		vb.move_child(_star_row, winner_label.get_index() + 1)
	if win:
		var st := _stars()
		var prev := int(GameConfig.casual_stars.get(level, 0))
		GameConfig.casual_stars[level] = maxi(prev, st)
		GameConfig.casual_unlocked = maxi(GameConfig.casual_unlocked, level + 1)
		# canicas siempre; monedas (premium) solo por las estrellas nuevas (no se farmean)
		var canicas := int(round(float(10 + st * 5) * shooters[0].coin_luck_mult))
		GameConfig.add_won_marbles(canicas)
		lines.append(tr("+%d CANICAS") % canicas)
		var coins := maxi(st - prev, 0)
		GameConfig.save_economy()
		winner_label.text = tr("¡NIVEL %d SUPERADO!") % level
		_star_row.stars = st
		if coins > 0:
			GameConfig.add_monedas(coins)
			lines.append(tr("+%d MONEDAS (ESTRELLAS NUEVAS)") % coins)
		lines.append(tr("TE SOBRARON %d TIROS") % maxi(shots_left, 0))
		modal_restart_button.text = "SIGUIENTE"
		_advance_next = true
	else:
		winner_label.text = "¡SIN TIROS!"
		_star_row.stars = 0
		lines.append(tr("TE FALTARON %d CANICAS") % _own_left(0))
		modal_restart_button.text = "REINTENTAR"
		_advance_next = false
	economy_label.text = "\n".join(lines)
	game_over_modal.visible = true
	_update_hud()


func _update_hud() -> void:
	super._update_hud()
	if shooters.size() < 2:
		return
	floating_hud.set_card_text(0, tr("TIROS %d") % maxi(shots_left, 0))
	floating_hud.set_card_text(1, tr("NIVEL %d") % level)


func _wants_coin_flip() -> bool:
	return false
