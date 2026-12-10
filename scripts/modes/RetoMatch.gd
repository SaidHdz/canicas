extends BilliardMatch
class_name RetoMatch
## Reto Diario "Un Solo Tiro": una mesa ya acomodada (igual para todos ese día), un solo tiro
## y un Tazo específico. Mete 3 canicas de un golpe. El premio se da una vez al día.

## Solo Tazos con los que el reto SIEMPRE se puede: con el Imán, las 3 canicas quedan dentro de su
## alcance y caen solas durante tu tiro (sin él no caen).
const DAY_TAZOS := ["iman"]
var force_day := 0     # pruebas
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
	day = force_day if force_day > 0 else GameConfig.today_key()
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
	_apply_avatars()
	if _trays.size() == 2:
		_trays[0].slots = GOAL
		_trays[1].visible = false
	_update_hud()
	_toss_in(balls.duplicate(), tr("RETO: METE %d DE UN TIRO · USA EL TAZO %s") % [GOAL, tr(String(TazoDB.TAZOS[reto_tazo]["name"]))])


## 3 canicas tuyas, cada una junto a un hoyo distinto y dentro del alcance del Imán (pero fuera
## del jalón normal del hoyo), y unas grises que estorban lejos de los hoyos.
func _build_puzzle() -> void:
	var col: Color = shooters[0].marble_color
	var idx := range(pockets.size())
	idx.shuffle()
	var placed := 0
	var used: Array[Vector2] = []
	for i in idx:
		if placed >= GOAL:
			break
		var pk := pockets[i]
		var spot := _near_pocket_spot(pk)
		if spot.x > 900.0:
			continue
		_add(spot, col, 0)
		used.append(pk)
		placed += 1
	var grey := Color(0.55, 0.52, 0.58)
	for k in range(2 + day % 3):
		for attempt in range(40):
			var c := Vector2(randf_range(-5.0, 5.0), randf_range(-6.0, 4.0))
			var far := true
			for pk in pockets:
				if pk.distance_to(c) < 5.0:
					far = false
			if far and c.distance_to(_home[0]) > 3.0 and _spot_ok(c, arena.half_width - 1.0, arena.half_length - 1.0):
				_add(c, grey, 1)
				break


## Junto al hoyo, hacia el centro: a 1.7-2.2 del centro del hoyo (el Imán alcanza 2.86).
func _near_pocket_spot(pk: Vector2) -> Vector2:
	var to_c := (-pk).normalized()
	var side := Vector2(-to_c.y, to_c.x)
	for attempt in range(30):
		var spot := pk + to_c * randf_range(1.7, 2.2) + side * randf_range(-0.5, 0.5)
		if spot.distance_to(pk) > POCKET_R * 2.6 * 0.85:
			continue
		var ok := _inside_table(spot, R + 0.2)
		for m in balls:
			if is_instance_valid(m) and Vector2(m.global_position.x, m.global_position.z).distance_to(spot) < 2.0 * R + 0.4:
				ok = false
		for pk2 in pockets:
			if pk2 != pk and pk2.distance_to(spot) < POCKET_R * 3.0:
				ok = false
		if ok:
			return spot
	return Vector2(999, 999)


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
	_finish_reto(_reto_in >= GOAL)


func _finish_reto(win: bool) -> void:
	state = State.GAME_OVER
	aim_visual.clear_aim()
	_status.visible = false
	var lines: Array[String] = []
	if win:
		winner_label.text = "¡RETO SUPERADO!"
		if GameConfig.reto_done_day != day:
			GameConfig.reto_done_day = day
			GameConfig.add_monedas(4)
			GameConfig.add_won_marbles(60)
			lines.append(tr("+4 MONEDAS · +60 CANICAS"))
			var bag := GameConfig.grant_win_bag()
			if bag != "":
				lines.append("+1 %s" % tr(String(GameConfig.BAG_KINDS[bag]["name"])))
			GameConfig.save_economy()
		else:
			lines.append(tr("YA COBRASTE EL PREMIO DE HOY"))
		lines.append(tr("MAÑANA HAY OTRO"))
		modal_restart_button.text = "OTRA VEZ"
	else:
		winner_label.text = "¡CASI!"
		lines.append(tr("METISTE %d DE %d") % [_reto_in, GOAL])
		lines.append(tr("PISTA: USA EL TAZO %s") % tr(String(TazoDB.TAZOS[reto_tazo]["name"])))
		modal_restart_button.text = "REINTENTAR"
	economy_label.text = "\n".join(lines)
	game_over_modal.visible = true
	_update_hud()


func _update_hud() -> void:
	super._update_hud()
	if shooters.size() < 2:
		return
	floating_hud.set_card_text(0, tr("METIDAS %d/%d") % [_reto_in, GOAL])
	floating_hud.set_card_text(1, "1 TIRO")


func _wants_coin_flip() -> bool:
	return false
