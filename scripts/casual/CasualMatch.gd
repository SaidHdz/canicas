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


func _ready() -> void:
	super._ready()
	modal_menu_button.pressed.disconnect(_on_menu_pressed)
	modal_menu_button.pressed.connect(_to_map)
	pause_menu_button.pressed.disconnect(_on_menu_pressed)
	pause_menu_button.pressed.connect(_to_map)


func _to_map() -> void:
	GameConfig.open_casual_map = true
	_on_menu_pressed()


func _pick_shape() -> String:
	return SHAPES[(level - 1) % SHAPES.size()]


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
	_goal = clampi(3 + (level - 1) / 2, 3, 10)
	_spawn_formation(FORMATIONS[(level * 5 + 2) % FORMATIONS.size()], _goal)
	randomize()
	shots_left = _goal + (3 if level <= 3 else (2 if level <= 15 else 1))
	current = 0
	if _trays.size() == 2:
		_trays[0].slots = _goal
		_trays[1].visible = false
		_place_trays.call_deferred()
	_toss_in(balls.duplicate(), "NIVEL %d · METE %d EN %d TIROS" % [level, _goal, shots_left])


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
		var spot: Vector2 = c
		if not _spot_ok(spot, arena.half_width - 1.0, arena.half_length - 1.0):
			spot = _free_spot_near(c)
		_add_ball(spot, col)
		placed += 1
	while placed < n:
		var rnd := Vector2(randf_range(-arena.half_width, arena.half_width), randf_range(-arena.half_length, arena.half_length * 0.3)) * 0.7
		_add_ball(_free_spot_near(rnd), col)
		placed += 1


func _add_ball(xz: Vector2, col: Color) -> void:
	var b := _spawn_marble(xz, col, col.lightened(0.4), OBJECT_STYLE)
	b.player_id = 0
	balls.append(b)
	ball_owner[b.get_instance_id()] = 0


func _maybe_spawn_gold() -> void:
	pass


func _specials_allowed() -> bool:
	return false


## Hielo, bandas y hoyos que parpadean aparecen desde el nivel 4.
func _gimmicks_allowed() -> bool:
	return level >= 4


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
		shots_left -= 1
		_respawn_shooter(0, _free_spot_near(_home[0]))
		_flash_status("¡TIRADORA AL HOYO! -1 TIRO", UiKit.CORAL)
	if _own_left(0) == 0:
		_finish_casual(true)
	elif shots_left <= 0:
		_finish_casual(false)
	else:
		if own_in >= 2:
			_flash_status("¡COMBO x%d!" % own_in, UiKit.YELLOW)
		_begin_turn()


func _stars() -> int:
	if shots_left >= 2:
		return 3
	return 2 if shots_left == 1 else 1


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
		var coins := int(round(float(2 + st * 2) * shooters[0].coin_luck_mult))
		GameConfig.add_monedas(coins)
		GameConfig.save_economy()
		winner_label.text = "¡NIVEL %d SUPERADO!" % level
		_star_row.stars = st
		lines.append("+%d MONEDAS" % coins)
		lines.append("TE SOBRARON %d TIROS" % maxi(shots_left, 0))
		modal_restart_button.text = "SIGUIENTE"
		_advance_next = true
	else:
		winner_label.text = "¡SIN TIROS!"
		_star_row.stars = 0
		lines.append("TE FALTARON %d CANICAS" % _own_left(0))
		modal_restart_button.text = "REINTENTAR"
		_advance_next = false
	economy_label.text = "\n".join(lines)
	game_over_modal.visible = true
	_update_hud()


func _update_hud() -> void:
	super._update_hud()
	if shooters.size() < 2:
		return
	floating_hud.set_card_text(0, "TIROS %d" % maxi(shots_left, 0))
	floating_hud.set_card_text(1, "NIVEL %d" % level)
