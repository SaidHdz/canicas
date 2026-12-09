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

var time_left := START_TIME
var rush_score := 0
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
		floating_hud.set_card_text(1, "TIEMPO %d" % secs)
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
	var adr := mini(_shot_hits * 4 + _shot_walls * 2, 30) + own_in * 12
	if adr > 0:
		shooters[0].add_adrenaline(adr)
	if own_in > 0:
		time_left += BONUS * own_in
		_flash_status("+%d s" % int(BONUS * own_in), UiKit.GREEN)
	if shooter_in:
		time_left -= 3.0
		_respawn_shooter(0, _free_spot_near(_home[0]))
		_flash_status("¡TIRADORA AL HOYO! -3 s", UiKit.CORAL)
	if _own_left(0) == 0:
		_rush_ball(true)
		_rush_ball(true)
	if time_left > 0.0:
		_begin_turn()


func _finish_rush() -> void:
	_running = false
	state = State.GAME_OVER
	aim_visual.clear_aim()
	_status.visible = false
	for m in _table_marbles():
		m.linear_velocity = Vector3.ZERO
	var coins := int(round(float(rush_score) * 2.0 * shooters[0].coin_luck_mult))
	GameConfig.add_monedas(coins)
	var record := rush_score > GameConfig.rush_best
	if record:
		GameConfig.rush_best = rush_score
	GameConfig.save_economy()
	winner_label.text = "¡NUEVO RÉCORD!" if record and rush_score > 0 else "¡SE ACABÓ EL TIEMPO!"
	var lines: Array[String] = []
	lines.append("METISTE %d CANICAS" % rush_score)
	lines.append("RÉCORD: %d" % GameConfig.rush_best)
	lines.append("+%d MONEDAS" % coins)
	economy_label.text = "\n".join(lines)
	modal_restart_button.text = "OTRA VEZ"
	game_over_modal.visible = true
	floating_hud.set_card_text(1, "TIEMPO 0")


func _update_hud() -> void:
	super._update_hud()
	if shooters.size() < 2:
		return
	floating_hud.set_card_text(0, "METIDAS %d" % rush_score)
	floating_hud.set_card_text(1, "TIEMPO %d" % int(ceil(maxf(time_left, 0.0))))


func _wants_coin_flip() -> bool:
	return false
