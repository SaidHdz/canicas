extends BilliardMatch
class_name RushMatch
## Contrarreloj: 60 s para meter todas las canicas que puedas. Van apareciendo nuevas y
## cada una que metes te regala +3 s. Para farmear monedas rápido.

const START_TIME := 60.0
const BONUS := 3.0
const SPAWN_EVERY := 3.2
const MAX_ON_TABLE := 9
const PALETTE := [Color(0.88, 0.40, 0.35), Color(0.29, 0.55, 0.95), Color(0.98, 0.76, 0.30),
	Color(0.47, 0.78, 0.40), Color(0.70, 0.45, 0.90), Color(1.0, 0.55, 0.78)]

## Racha: cada tiro seguido en que metes algo sube el multiplicador (x1..x5).
const PTS_PER_BALL := 10
const MAX_MULT := 5
const STREAK_COLORS := [Color.WHITE, Color(0.55, 0.9, 1.0), Color(0.6, 1.0, 0.5), Color(1.0, 0.85, 0.3), Color(1.0, 0.55, 0.25), Color(1.0, 0.3, 0.4)]

var time_left := START_TIME
var rush_score := 0       # canicas metidas
var rush_points := 0      # puntos (con racha)
var streak := 0
var best_streak := 0
var _spawn_t := 0.0
var _running := false
var _shown_secs := -1


func _pick_shape() -> String:
	if force_shape != "":
		return force_shape
	return ["rect", "ovalo", "estadio", "octagono", "hexagono", "reloj", "dona"].pick_random()


func _specials_allowed() -> bool:
	return false


func _maybe_spawn_gold() -> void:
	pass


func _tick_clock(_delta: float) -> void:
	pass


func start_round() -> void:
	_running = false
	super.start_round()
	_ai_pending = false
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
	time_left = START_TIME
	rush_score = 0
	rush_points = 0
	streak = 0
	best_streak = 0
	_spawn_t = 0.0
	_shown_secs = -1
	for i in range(6):
		_rush_ball(false)
	current = 0
	_apply_avatars()
	if _trays.size() == 2:
		_trays[1].visible = false
	_update_hud()
	_toss_in(balls.duplicate(), "¡60 SEGUNDOS! MÉTELE")


func _begin_turn() -> void:
	super._begin_turn()
	_running = true


func _rush_ball(pop: bool) -> void:
	var hw := arena.half_width - 1.2
	var hl := arena.half_length - 1.2
	var spot := Vector2(999, 999)
	for attempt in range(40):
		var c := Vector2(randf_range(-hw, hw), randf_range(-hl * 0.7, hl * 0.4))
		if _spot_ok(c, hw, hl) and c.distance_to(_home[0]) > 3.0:
			spot = c
			break
	if spot.x > 900.0:
		return
	var col: Color = PALETTE.pick_random()
	var b := _spawn_marble(spot, col, col.lightened(0.4), OBJECT_STYLE)
	b.player_id = 0
	balls.append(b)
	ball_owner[b.get_instance_id()] = 0
	if pop:
		b.visual.scale = Vector3.ONE * 0.05
		b.create_tween().tween_property(b.visual, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		juice.spawn_impact_vfx(Vector3(spot.x, 0.3, spot.y), 0.5, col, false)


func _process(delta: float) -> void:
	super._process(delta)
	if not _running or state == State.GAME_OVER or get_tree().paused:
		return
	time_left -= delta
	_spawn_t += delta
	if _spawn_t >= SPAWN_EVERY:
		_spawn_t = 0.0
		if _own_left(0) < MAX_ON_TABLE:
			_rush_ball(true)
	var secs := int(ceil(maxf(time_left, 0.0)))
	if secs != _shown_secs:
		_shown_secs = secs
		floating_hud.set_card_text(1, tr("TIEMPO %d") % secs)
		if secs <= 10 and secs > 0:
			juice.haptic(8)
			_pop_card(1)
	if time_left <= 0.0:
		_finish_rush()


func _resolve_shot() -> void:
	if _quake_turn:
		_quake_turn = false
	var own_in := 0
	var shooter_in := false
	for e in _shot_pocketed:
		if String(e["kind"]) == "ball":
			own_in += 1
		elif String(e["kind"]) == "shooter":
			shooter_in = true
	rush_score += own_in
	scores[0] = rush_score
	_end_shot_effects(0)
	# adrenaline más rápida que en billar: aquí los Tazos son para ir más rápido
	var adr := int((mini(_shot_hits * 4 + _shot_walls * 2, 30) + own_in * 14) * 1.5)
	if adr > 0:
		shooters[0].add_adrenaline(adr)
		_fly_adrenaline(shooters[0], adr)
	if own_in > 0 and not shooter_in:
		streak += 1
		best_streak = maxi(best_streak, streak)
		var mult := mini(streak, MAX_MULT)
		# cada canica vale 10 x racha; meter varias de un tiro suma extra
		var pts := own_in * PTS_PER_BALL * mult + maxi(own_in - 1, 0) * 15 * mult
		rush_points += pts
		var secs := BONUS * own_in + (1.0 if streak >= 3 else 0.0)
		time_left += secs
		_streak_fx(mult, pts, secs, own_in)
	elif own_in > 0:
		rush_points += own_in * PTS_PER_BALL
		time_left += BONUS * own_in
		_break_streak()
	else:
		_break_streak()
	if shooter_in:
		time_left -= 3.0
		_respawn_shooter(0, _free_spot_near(_home[0]))
		_flash_status("¡TIRADORA AL HOYO! -3 s", UiKit.CORAL)
	if _own_left(0) == 0:
		_rush_ball(true)
		_rush_ball(true)
	if time_left > 0.0:
		_begin_turn()


func _streak_fx(mult: int, pts: int, secs: float, own_in: int) -> void:
	var col: Color = STREAK_COLORS[clampi(mult, 0, STREAK_COLORS.size() - 1)]
	var sp := camera.unproject_position(shooters[0].global_position + Vector3(0, 1.5, 0))
	_float_number(sp, "+%d" % pts, col, 64 + mult * 6, _card_center(0), func() -> void:
		_update_hud()
		_pop_card(0))
	_flash_status("+%d s" % int(secs), UiKit.GREEN)
	juice.play_combo_clack(clampf(0.4 + mult * 0.12, 0.4, 1.0), 2 + mult * 2)
	if mult >= 2:
		var txt := tr("RACHA x%d") % mult
		if streak >= 6:
			txt = tr("¡EN LLAMAS! x%d") % mult
		elif own_in >= 3:
			txt = tr("¡TRIPLE! x%d") % mult
		juice.spawn_callout(hud, get_viewport().get_visible_rect().size * Vector2(0.5, 0.36), txt, col)
		camera_rig.add_trauma(0.12 + mult * 0.05, 0.5, Vector3.ZERO)
		juice.haptic(15 + mult * 8)
	if mult >= 4:
		juice.trigger_hitstop(0.07, true)


func _break_streak() -> void:
	if streak >= 3:
		juice.spawn_callout(hud, get_viewport().get_visible_rect().size * Vector2(0.5, 0.36), "RACHA ROTA", UiKit.CORAL)
	streak = 0
	_update_hud()


func _finish_rush() -> void:
	_running = false
	state = State.GAME_OVER
	aim_visual.clear_aim()
	_status.visible = false
	for m in _table_marbles():
		m.linear_velocity = Vector3.ZERO
	# canicas por puntos; monedas (premium) poquitas
	var canicas := int(round(float(rush_points) / 5.0 * shooters[0].coin_luck_mult))
	var coins := rush_points / 250
	GameConfig.add_won_marbles(canicas)
	GameConfig.add_monedas(coins)
	var record := rush_points > GameConfig.rush_best
	if record:
		GameConfig.rush_best = rush_points
	GameConfig.save_economy()
	winner_label.text = "¡NUEVO RÉCORD!" if record and rush_points > 0 else "¡SE ACABÓ EL TIEMPO!"
	var lines: Array[String] = []
	lines.append(tr("%d PUNTOS · %d CANICAS METIDAS") % [rush_points, rush_score])
	lines.append(tr("MEJOR RACHA: x%d · RÉCORD: %d") % [best_streak, GameConfig.rush_best])
	lines.append(tr("+%d CANICAS") % canicas)
	if coins > 0:
		lines.append(tr("+%d MONEDAS") % coins)
	economy_label.text = "\n".join(lines)
	modal_restart_button.text = "OTRA VEZ"
	game_over_modal.visible = true
	floating_hud.set_card_text(1, "TIEMPO 0")


func _update_hud() -> void:
	super._update_hud()
	if shooters.size() < 2:
		return
	var mult := mini(maxi(streak, 1), MAX_MULT)
	floating_hud.set_card_text(0, ("%d  x%d" % [rush_points, mult]) if streak >= 2 else tr("PTS %d") % rush_points)
	floating_hud.set_card_text(1, tr("TIEMPO %d") % int(ceil(maxf(time_left, 0.0))))


func _wants_coin_flip() -> bool:
	return false
