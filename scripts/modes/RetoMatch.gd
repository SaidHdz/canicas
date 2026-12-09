extends BilliardMatch
class_name RetoMatch
## Reto Diario "Un Solo Tiro": una mesa ya acomodada (igual para todos ese día), un solo tiro
## y un Tazo específico. Mete 3 canicas de un golpe. El premio se da una vez al día.

const DAY_TAZOS := ["iman", "abduccion", "onda", "pinball", "terremoto", "petardo"]
const GOAL := 3
var day := 0
var reto_tazo := ""
var _reto_in := 0


func _pick_shape() -> String:
	if force_shape != "":
		return force_shape
	return ["rect", "ovalo", "octagono", "hexagono", "estadio"][day % 5]


func _specials_allowed() -> bool:
	return false


func _gimmicks_allowed() -> bool:
	return false


func _maybe_spawn_gold() -> void:
	pass


func _tick_clock(_delta: float) -> void:
	pass


func start_round() -> void:
	day = GameConfig.today_key()
	seed(day * 31 + 7)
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
	_reto_in = 0
	reto_tazo = DAY_TAZOS[day % DAY_TAZOS.size()]
	_build_puzzle()
	randomize()
	var s := shooters[0]
	s.deck = [reto_tazo]
	s.adrenaline = 0
	s.add_adrenaline(TazoDB.ADRENALINE_MAX)
	current = 0
	if _trays.size() == 2:
		_trays[0].slots = GOAL
		_trays[1].visible = false
	_update_hud()
	_toss_in(balls.duplicate(), "RETO: METE %d DE UN TIRO · TAZO %s" % [GOAL, String(TazoDB.TAZOS[reto_tazo]["name"])])


## 3 canicas tuyas cerca de 3 hoyos distintos y unas canicas grises que estorban.
func _build_puzzle() -> void:
	var col: Color = shooters[0].marble_color
	var idx := range(pockets.size())
	idx.shuffle()
	var placed := 0
	for i in idx:
		if placed >= GOAL:
			break
		var pk := pockets[i]
		var to_c := (-pk).normalized()
		var side := Vector2(-to_c.y, to_c.x)
		var spot := pk + to_c * randf_range(2.6, 4.2) + side * randf_range(-1.2, 1.2)
		if not _spot_ok(spot, arena.half_width - 1.0, arena.half_length - 1.0):
			spot = _free_spot_near(spot)
		_add(spot, col, 0)
		placed += 1
	var grey := Color(0.55, 0.52, 0.58)
	for k in range(2 + day % 3):
		var c := Vector2(randf_range(-4.0, 4.0), randf_range(-5.0, 3.0))
		_add(_free_spot_near(c), grey, 1)


func _add(xz: Vector2, col: Color, owner: int) -> void:
	var b := _spawn_marble(xz, col, col.lightened(0.4), OBJECT_STYLE)
	b.player_id = owner
	balls.append(b)
	ball_owner[b.get_instance_id()] = owner


func _resolve_shot() -> void:
	var shooter_in := false
	for e in _shot_pocketed:
		if String(e["kind"]) == "ball" and int(e["owner"]) == 0:
			_reto_in += 1
		elif String(e["kind"]) == "shooter":
			shooter_in = true
	scores[0] = _reto_in
	if _quake_turn:
		# El Terremoto no gasta tu tiro: lo que cae cuenta y luego tiras
		_quake_turn = false
		_end_shot_effects(0)
		_begin_turn()
		return
	_end_shot_effects(0)
	_finish_reto(_reto_in >= GOAL and not shooter_in)


func _finish_reto(win: bool) -> void:
	state = State.GAME_OVER
	aim_visual.clear_aim()
	_status.visible = false
	var lines: Array[String] = []
	if win:
		winner_label.text = "¡RETO SUPERADO!"
		if GameConfig.reto_done_day != day:
			GameConfig.reto_done_day = day
			GameConfig.add_monedas(30)
			lines.append("+30 MONEDAS")
			var bag := GameConfig.grant_win_bag()
			if bag != "":
				lines.append("+1 %s" % String(GameConfig.BAG_KINDS[bag]["name"]))
			GameConfig.save_economy()
		else:
			lines.append("YA COBRASTE EL PREMIO DE HOY")
		lines.append("MAÑANA HAY OTRO")
		modal_restart_button.text = "OTRA VEZ"
	else:
		winner_label.text = "¡CASI!"
		lines.append("METISTE %d DE %d" % [_reto_in, GOAL])
		lines.append("PISTA: USA EL TAZO %s" % String(TazoDB.TAZOS[reto_tazo]["name"]))
		modal_restart_button.text = "REINTENTAR"
	economy_label.text = "\n".join(lines)
	game_over_modal.visible = true
	_update_hud()


func _update_hud() -> void:
	super._update_hud()
	if shooters.size() < 2:
		return
	floating_hud.set_card_text(0, "METIDAS %d/%d" % [_reto_in, GOAL])
	floating_hud.set_card_text(1, "1 TIRO")
