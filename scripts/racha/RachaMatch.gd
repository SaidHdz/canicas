extends BilliardMatch
class_name RachaMatch
## RACHA MALDITA: 2 mesas de billar contra la IA y luego el jefe, PELONCHAS. Si pierdes una mesa (o
## contra el jefe) la racha se rompe y empiezas de cero.
##
## El jefe: su bola es su cabeza pelona (más grande y pesada). Pone sus canicas en la mesa: cada una
## que metes le baja vida (barra con el juice de la BarraSalud del ajedrez, ver BossBar). Si metes
## alguna vuelves a tirar; si fallas, ataca él y te toca ESQUIVAR (estilo Undertale): arrastras el
## dedo para mover tu canica mientras embiste, escupe pelonchitos, le llueven cocos o suelta ondas.
## Tienes 3 vidas. Son 3 fases (5 canicas cada una); en cada fase pega más feo.

const BOSS_HP := 150
const BOSS_PHASES := 3
const BALLS_PER_PHASE := 5
const BALL_DMG := BOSS_HP / (BOSS_PHASES * BALLS_PER_PHASE)
const LIVES := 3
const BOSS_SIZE := 1.9
const BOSS_COLOR := Color(0.93, 0.93, 0.97)
const DODGE_SPEED := 12.0
## Tiros que tienes antes de que Pelonchas ataque, por fase (meter canica no gasta tiro)
const SHOTS_BEFORE_ATTACK := [3, 2, 2]
const DODGE_TIME := [5.0, 6.0, 7.0]
const INVULN := 1.2

var stage := 0
var _boss := false
var _hp := BOSS_HP
var _lives := LIVES
var _phase := 0
var _arena_r := 9.0
var _bar: BossBar = null
var _hearts: _Hearts = null
var _head: PelonchasHead = null
var _boss_skip := false        # se cayó al hoyo: se salta su siguiente ataque
var _shots_left := 3           # tiros fallados que te quedan antes de su ataque
var _meter: _AttackMeter = null
var _last_warned := false      # ya avisó "ÚLTIMO TIRO" en esta vuelta

# esquivar
var _dodge_on := false
var _dodge_t := 0.0
var _dodge_end := 0.0
var _script: Array = []        # [{t, kind}] ataques que faltan en esta ronda
var _haz: Array = []           # peligros vivos (dicts)
var _inv_t := 0.0
var _touch_id := -1
var _steer := Vector2.ZERO     # a dónde quiere ir tu canica (solo el bot de pruebas)
var _joy: _DodgeOverlay = null # joystick flotante + pistas (aro "TÚ", barra de AGUANTA)
var _prep := 0.0               # segundos de preparación antes del primer ataque
var _dodges_seen := 0          # en la primera esquivada la preparación es más larga
var _knock := Vector2.ZERO     # empujón al recibir un golpe (le gana al joystick un ratito)
var _knock_t := 0.0
var _hud_filters := {}         # cómo recibían toques los nodos de abajo antes de esconderlos
var dodge_bot := false         # pruebas: esquiva sola
var _quip := ""


func _ready() -> void:
	# set_game_mode (y no solo game_mode) para que el jugador 2 quede como IA: si antes jugaste en
	# MISMO CEL, su canica seguía siendo humana y tú tirabas con las dos
	if GameConfig.game_mode != GameConfig.GameMode.VS_AI or not GameConfig.is_slot_ai(1):
		GameConfig.set_game_mode(GameConfig.GameMode.VS_AI)
	super._ready()


func _tutorial_wanted() -> bool:
	return false


func _pick_shape() -> String:
	if _boss:
		return "jefe"
	return super._pick_shape()


func start_round() -> void:
	stage = clampi(GameConfig.racha_stage, 0, GameConfig.RACHA_STAGES - 1)
	_boss = stage >= GameConfig.RACHA_STAGES - 1
	_clear_boss()
	_rival_avatar = ""
	_quip = ""
	if not _boss:
		GameConfig.bot_rival = {}
		randomize()   # que cada mesa traiga otro rival (la partida anterior pudo dejar la semilla fija)
		GameConfig.new_bot_rival()
		super.start_round()
		_stage_banner.call_deferred(tr("RACHA MALDITA · MESA %d DE 3") % (stage + 1))
		return
	GameConfig.bot_rival = {"name": "PELONCHAS"}
	super.start_round()
	_ai_pending = false
	_hp = BOSS_HP
	_lives = LIVES
	_phase = 0
	_boss_skip = false
	_reset_attack_count()
	_arena_r = (_table_poly[0] as Vector2).length() if not _table_poly.is_empty() else minf(arena.half_width, arena.half_length)
	for b in balls:
		if is_instance_valid(b):
			b.queue_free()
	balls.clear()
	ball_owner.clear()
	# la cabeza de Pelonchas: canica grande y pesada, con su cara encima (no rueda)
	var bs := shooters[1]
	bs.is_bot = true
	bs.player_name = "PELONCHAS"
	bs._size_mult = BOSS_SIZE
	bs._update_mass_and_radius()
	bs.set_deferred("mass", 9.0)
	bs.visual.visible = false
	bs.global_position = Vector3(0, R, -_arena_r * 0.5)
	bs.linear_velocity = Vector3.ZERO
	_head = PelonchasHead.new()
	add_child(_head)
	_head.build(Marble.MARBLE_RADIUS * BOSS_SIZE)
	_head.target = bs
	shooters[0].global_position = Vector3(0, R, _arena_r * 0.55)
	_spawn_phase_balls()
	current = 0
	_apply_avatars()
	# HUD: barra del jefe arriba (en lugar de la tarjeta del rival) y tus vidas
	if floating_hud._cards.size() > 1:
		floating_hud._cards[1].visible = false
	# su envase junta las canicas que le vas metiendo (las 15); el tuyo no se usa
	if _bottles.size() == 2:
		_bottles[0].visible = false
		_bottles[1].max_count = BOSS_PHASES * BALLS_PER_PHASE
	_status.offset_top = 262
	_status.offset_bottom = 342
	_status.offset_left = 130
	_status.offset_right = -130
	_bar = BossBar.new()
	hud.add_child(_bar)
	_bar.setup("PELONCHAS", BOSS_HP, BOSS_PHASES)
	_hearts = _Hearts.new()
	hud.add_child(_hearts)
	_hearts.lives = _lives
	_meter = _AttackMeter.new()
	hud.add_child(_meter)
	_meter.total = int(SHOTS_BEFORE_ATTACK[0])
	_meter.left = _shots_left
	_place_boss_hud.call_deferred()
	_toss_in(balls.duplicate(), tr("¡PELONCHAS! METE SUS CANICAS PARA BAJARLE VIDA"))
	# el primer _toss_in (el de la partida normal) escondió la mesa para dejarla caer y se canceló
	arena.visible = true
	# mesa verde azulado: los avisos rojos se tienen que ver bien
	arena.apply_table_theme.call_deferred(2)


func _place_boss_hud() -> void:
	if _bar == null:
		return
	var vp := get_viewport().get_visible_rect().size
	_bar.position = Vector2((vp.x - BossBar.W) * 0.5, 118.0)
	_hearts.position = Vector2((vp.x - BossBar.W) * 0.5, 118.0 + 82.0)
	if _meter:
		_meter.position = Vector2((vp.x + BossBar.W) * 0.5 - _meter.size.x, 118.0 + 82.0)


func _stage_banner(t: String) -> void:
	var sp := get_viewport().get_visible_rect().size * Vector2(0.5, 0.3)
	juice.spawn_callout(hud, sp, t, Color(0.78, 0.58, 1.0))


## Las 5 canicas de la fase, regadas por la mesa (lejos de tu canica y de la cabeza).
func _spawn_phase_balls() -> void:
	for i in BALLS_PER_PHASE:
		var a := TAU * float(i) / float(BALLS_PER_PHASE) + randf_range(-0.3, 0.3) + float(_phase) * 0.7
		var c := Vector2.from_angle(a) * randf_range(_arena_r * 0.22, _arena_r * 0.52)
		c = _free_spot_near(c)
		var b := _spawn_marble(c, BOSS_COLOR, Color(0.55, 0.58, 0.75), OBJECT_STYLE)
		b.player_id = 1
		balls.append(b)
		ball_owner[b.get_instance_id()] = 1


func _clear_boss() -> void:
	_end_dodge_nodes()
	if _head and is_instance_valid(_head):
		_head.queue_free()
	_head = null
	if _bar and is_instance_valid(_bar):
		_bar.queue_free()
	_bar = null
	if _hearts and is_instance_valid(_hearts):
		_hearts.queue_free()
	_hearts = null
	if _meter and is_instance_valid(_meter):
		_meter.queue_free()
	_meter = null
	_dodge_on = false
	if floating_hud and floating_hud._cards.size() > 1:
		floating_hud._cards[1].visible = true
		floating_hud._cards[1].modulate.a = 1.0
	if _status:
		_status.offset_top = 150
		_status.offset_bottom = 230
		_status.offset_left = 30
		_status.offset_right = -30


# ------------------------------------------------------------------ Reglas que cambian con el jefe

func _specials_allowed() -> bool:
	return false if _boss else super._specials_allowed()


func _gimmicks_allowed() -> bool:
	return false if _boss else super._gimmicks_allowed()


func _blink_allowed() -> bool:
	return false if _boss else super._blink_allowed()


func _maybe_spawn_gold() -> void:
	if not _boss:
		super._maybe_spawn_gold()


func _tick_clock(delta: float) -> void:
	if not _boss:
		super._tick_clock(delta)


func _wants_coin_flip() -> bool:
	return false if _boss else super._wants_coin_flip()


func _begin_turn() -> void:
	if _boss:
		current = 0
	super._begin_turn()
	if _boss and _shots_left == 1 and not _last_warned and state != State.GAME_OVER:
		_last_warned = true
		if _head:
			_head.angry = clampf(_head.angry + 0.5, 0.0, 1.0)
			_head.punch(Vector3(1.3, 0.8, 1.3))
		var sp := get_viewport().get_visible_rect().size * Vector2(0.5, 0.34)
		juice.spawn_callout(hud, sp, tr("¡ÚLTIMO TIRO! LUEGO ATACA"), UiKit.CORAL)


## Vuelve a llenar el contador de tiros antes del ataque (al empezar, tras su ataque y al cambiar de fase).
func _reset_attack_count() -> void:
	_shots_left = int(SHOTS_BEFORE_ATTACK[mini(_phase, SHOTS_BEFORE_ATTACK.size() - 1)])
	_last_warned = false
	if _head:
		_head.angry = clampf(float(_phase) * 0.6, 0.0, 1.0)
	if _meter and is_instance_valid(_meter):
		_meter.total = _shots_left
		_meter.left = _shots_left


func _name(p: int) -> String:
	if _boss and p == 1:
		return "PELONCHAS"
	return super._name(p)


func _update_hud() -> void:
	super._update_hud()
	if _boss and floating_hud._cards.size() > 1:
		floating_hud._cards[1].visible = false
		floating_hud._cards[1].modulate.a = 0.0


func _result_quip() -> String:
	return _quip if _quip != "" else super._result_quip()


func _resolve_shot() -> void:
	if not _boss:
		super._resolve_shot()
		return
	_slip_shot_done()
	var hit := 0
	var own_in := false
	var boss_in := false
	for e in _shot_pocketed:
		match String(e["kind"]):
			"ball":
				hit += 1
			"shooter":
				if int(e["owner"]) == 0:
					own_in = true
				else:
					boss_in = true
	scores[0] += hit
	_end_shot_effects(0)
	var adr := mini(_shot_hits * 2 + _shot_walls, ADR_BUMP_CAP) + hit * ADR_POCKET + (ADR_MULTI if hit >= 2 else 0)
	if adr > 0:
		shooters[0].add_adrenaline(adr)
		_fly_adrenaline(shooters[0], adr)
	if hit > 0:
		_damage_boss(hit * BALL_DMG)
	if boss_in:
		_respawn_shooter(1, _free_spot_near(Vector2(0, -_arena_r * 0.5)))
		shooters[1].visual.visible = false
		_boss_skip = true
		_flash_status("¡PELONCHAS SE CAYÓ! SE SALTA SU ATAQUE", UiKit.YELLOW)
	if own_in:
		_respawn_shooter(0, _free_spot_near(Vector2(0, _arena_r * 0.55)))
		_lose_life(shooters[0].global_position, "¡TE CAÍSTE AL HOYO!")
	if _lives <= 0:
		_boss_end(false)
		return
	if _hp <= 0:
		_boss_end(true)
		return
	if _own_left(1) == 0:
		_next_phase()
		return
	if hit > 0 and not own_in:
		if hit >= 2:
			_flash_fmt("¡COMBO x%d! OTRA VEZ", [hit], UiKit.YELLOW)
		else:
			_flash_status("¡OTRA VEZ!", UiKit.YELLOW)
		_begin_turn()
		return
	if _boss_skip:
		_boss_skip = false
		_reset_attack_count()
		_begin_turn()
		return
	_shots_left -= 1
	if _meter:
		_meter.left = _shots_left
		_meter.pop()
	if _shots_left > 0:
		if _shots_left == 1:
			_flash_status("¡FALLASTE! TE QUEDA 1 TIRO ANTES DE QUE ATAQUE", UiKit.CORAL)
		else:
			_flash_fmt("¡FALLASTE! TE QUEDAN %d TIROS ANTES DE QUE ATAQUE", [_shots_left], UiKit.CREAM)
		_begin_turn()
		return
	_start_dodge()


func _damage_boss(n: int) -> void:
	_hp = maxi(0, _hp - n)
	if _bar:
		_bar.set_hp(_hp)
	if _head:
		_head.hurt()
	juice.trigger_hitstop(0.07)
	camera_rig.shake_tier(1)


func _next_phase() -> void:
	_phase += 1
	state = State.INTRO
	aim_visual.clear_aim()
	if _head:
		_head.angry = clampf(float(_phase) * 0.6, 0.0, 1.0)
		_head.punch(Vector3(0.7, 1.4, 0.7))
	camera_rig.shake_tier(2)
	var sp := get_viewport().get_visible_rect().size * Vector2(0.5, 0.32)
	juice.spawn_callout(hud, sp, tr("¡FASE %d!") % (_phase + 1), UiKit.CORAL)
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree() or state == State.GAME_OVER:
		return
	_spawn_phase_balls()
	_reset_attack_count()
	_toss_in(balls.duplicate(), tr("¡SE ENOJÓ! AHORA PEGA MÁS FUERTE") if _phase == 1 else tr("¡ÚLTIMA FASE!"))


# ------------------------------------------------------------------ Esquivar (turno del jefe)

func _start_dodge() -> void:
	state = State.INTRO
	aim_visual.clear_aim()
	_dodge_on = true
	_dodge_t = 0.0
	_inv_t = 0.0
	_touch_id = -1
	_dodge_end = float(DODGE_TIME[mini(_phase, DODGE_TIME.size() - 1)])
	var s0 := shooters[0]
	_steer = Vector2(s0.global_position.x, s0.global_position.z)
	for b in balls:
		if is_instance_valid(b):
			b.freeze = true
			b.linear_velocity = Vector3.ZERO
	var bs := shooters[1]
	bs.linear_velocity = Vector3.ZERO
	bs.freeze = true
	bs.collision_layer = 0
	bs.collision_mask = 0
	# un rato para entender antes de que empiecen los ataques (más largo la primera vez)
	_prep = 2.2 if _dodges_seen == 0 else 1.0
	_dodges_seen += 1
	_script = _attack_script(_phase)
	for e in _script:
		e["t"] = float(e["t"]) + _prep
	_dodge_end += _prep
	var sp := get_viewport().get_visible_rect().size * Vector2(0.5, 0.36)
	juice.spawn_callout(hud, sp, tr("¡ESQUIVA!"), UiKit.CORAL)
	_flash_status("ARRASTRA EN CUALQUIER LUGAR PARA MOVERTE", UiKit.CREAM)
	if _joy == null or not is_instance_valid(_joy):
		_joy = _DodgeOverlay.new()
		_joy.match_ref = self
		hud.add_child(_joy)
	_joy.reset(_dodges_seen == 1)
	_fade_bottom_hud(0.0)


## Los ataques de cada fase (segundo en que salen). Un poquito al azar para que no sea igual siempre.
func _attack_script(ph: int) -> Array:
	var out: Array = []
	match ph:
		0:
			out = [[0.6, "charge"], [2.3, "charge"], [3.9, "charge"]]
		1:
			out = [[0.5, "charge"], [1.9, "minis"], [3.0, "rain"], [4.4, "charge"]]
		_:
			out = [[0.5, "ring"], [1.7, "charge"], [3.0, "minis"], [3.3, "rain"], [4.5, "ring"], [5.6, "charge"]]
	var res: Array = []
	for e in out:
		res.append({"t": float(e[0]) + randf_range(-0.15, 0.2), "kind": String(e[1])})
	return res


func _process(delta: float) -> void:
	super._process(delta)
	if not _boss:
		return
	if shooters.size() > 1 and is_instance_valid(shooters[1]) and shooters[1].visual.visible:
		shooters[1].visual.visible = false
	if floating_hud._cards.size() > 1:
		floating_hud._cards[1].visible = false
		floating_hud._cards[1].modulate.a = 0.0
	if _bottles.size() == 2 and _bottles[0].visible:
		_bottles[0].visible = false
	if _dodge_on:
		_dodge_tick(delta)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not _dodge_on:
		return
	var s0 := shooters[0]
	var p := Vector2(s0.global_position.x, s0.global_position.z)
	var lim := _arena_r - Marble.MARBLE_RADIUS - 0.25
	var dv := Vector2.ZERO
	if dodge_bot:
		_steer = _bot_steer()
		if _steer.length() > lim:
			_steer = _steer.normalized() * lim
		dv = (_steer - p) * 9.0
		if dv.length() > DODGE_SPEED:
			dv = dv.normalized() * DODGE_SPEED
	elif _joy:
		# joystick: la dirección se pasa de la pantalla a la mesa con la cámara (arriba en la pantalla
		# = arriba en la mesa); la fuerza según qué tanto jalas
		var v: Vector2 = _joy.vec()
		if v != Vector2.ZERO:
			var w := _screen_to_xz(_joy._base + v * 40.0) - _screen_to_xz(_joy._base)
			dv = w.normalized() * v.length() * DODGE_SPEED
	if _knock_t > 0.0:
		_knock_t -= delta
		dv = _knock
	# que no se salga de la arena: se quita lo que empuja hacia fuera
	if p.length() > lim - 0.05 and dv.dot(p) > 0.0:
		var n := p.normalized()
		dv -= n * dv.dot(n)
	s0.linear_velocity = Vector3(dv.x, 0.0, dv.y)


func _unhandled_input(event: InputEvent) -> void:
	if not _dodge_on:
		super._unhandled_input(event)
		return
	# joystick flotante: donde pongas el dedo sale el aro, y la canica va hacia donde jalas
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _touch_id == -1:
			_touch_id = t.index
			if _joy:
				_joy.press(t.position)
		elif not t.pressed and t.index == _touch_id:
			_touch_id = -1
			if _joy:
				_joy.release()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _touch_id and _joy:
			_joy.drag(d.position)
	get_viewport().set_input_as_handled()


func _screen_to_xz(sp: Vector2) -> Vector2:
	var o := camera.project_ray_origin(sp)
	var n := camera.project_ray_normal(sp)
	if absf(n.y) < 0.001:
		return Vector2(o.x, o.z)
	var t := (R - o.y) / n.y
	var w := o + n * t
	return Vector2(w.x, w.z)


func _dodge_tick(delta: float) -> void:
	_dodge_t += delta
	_inv_t = maxf(0.0, _inv_t - delta)
	var s0 := shooters[0]
	# parpadeo de invencible
	s0.visual.visible = _inv_t <= 0.0 or fmod(_inv_t, 0.16) < 0.09
	while not _script.is_empty() and _dodge_t >= float(_script[0]["t"]):
		var e: Dictionary = _script.pop_front()
		_spawn_attack(String(e["kind"]))
	var pp := Vector2(s0.global_position.x, s0.global_position.z)
	for h in _haz.duplicate():
		if not _dodge_on:
			return
		if not _haz_update(h, delta, pp):
			_haz_free(h)
			_haz.erase(h)
	if not _dodge_on:
		return
	if _dodge_t >= _dodge_end and _script.is_empty() and _haz.is_empty():
		_end_dodge()


func _boss_xz() -> Vector2:
	var bs := shooters[1]
	return Vector2(bs.global_position.x, bs.global_position.z)


func _player_xz() -> Vector2:
	var s0 := shooters[0]
	return Vector2(s0.global_position.x, s0.global_position.z)


func _spawn_attack(kind: String) -> void:
	match kind:
		"charge":
			# aviso: línea roja hacia donde estás; luego embiste en esa dirección
			var from := _boss_xz()
			var to := _player_xz()
			var dir := (to - from).normalized() if to.distance_to(from) > 0.1 else Vector2.DOWN
			# largo hasta la orilla de la arena (que el aviso no se salga de la mesa)
			var bdot := from.dot(dir)
			var reach := -bdot + sqrt(maxf(bdot * bdot - from.length_squared() + _arena_r * _arena_r, 0.0))
			var line := _warn_line(from, dir, maxf(reach - 0.3, 1.0))
			_haz.append({"kind": "charge", "t": 0.0, "tele": [0.75, 0.6, 0.5][mini(_phase, 2)],
				"dir": dir, "spd": [17.0, 20.0, 23.0][mini(_phase, 2)], "node": line, "moving": false})
			if _head:
				_head.punch(Vector3(1.25, 0.8, 1.25))
		"minis":
			# escupe pelonchitos en abanico hacia ti
			var from := _boss_xz()
			var base := (_player_xz() - from).angle()
			var n := 3 if _phase < 2 else 5
			for i in n:
				var a := base + (float(i) - float(n - 1) * 0.5) * 0.38
				var mh := PelonchasHead.new()
				add_child(mh)
				mh.build(0.42)
				mh.global_position = Vector3(from.x, R, from.y)
				_haz.append({"kind": "mini", "t": 0.0, "pos": from, "vel": Vector2.from_angle(a) * 8.5,
					"node": mh, "r": 0.42, "bounces": 1})
			if _head:
				_head.punch(Vector3(0.8, 1.25, 0.8))
		"rain":
			# cocos que caen del cielo: círculo de aviso y luego ¡PUM!
			var spots: Array = [_player_xz()]
			for i in (2 if _phase < 2 else 4):
				spots.append(Vector2.from_angle(randf() * TAU) * randf_range(1.0, _arena_r * 0.8))
			for i in spots.size():
				var c: Vector2 = spots[i]
				var mark := _warn_circle(c, 1.15)
				_haz.append({"kind": "rain", "t": -0.25 * float(i), "pos": c, "node": mark, "r": 1.15, "fall": null})
		"ring":
			# pisotón: onda que crece desde la cabeza con un hueco por donde pasar
			var c := _boss_xz()
			var gap := (_player_xz() - c).angle() + randf_range(1.6, 3.6) * (1.0 if randf() < 0.5 else -1.0)
			var ring := Node3D.new()
			add_child(ring)
			var segs := 40
			for i in segs:
				var a := TAU * float(i) / float(segs)
				if absf(angle_difference(a, gap)) < 0.55:
					continue
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.42, 0.25, 0.3)
				mi.mesh = bm
				mi.material_override = _flat_mat(Color(1.0, 0.45, 0.4))
				mi.set_meta("a", a)
				ring.add_child(mi)
			_haz.append({"kind": "ring", "t": 0.0, "pos": c, "node": ring, "gap": gap, "rad": 0.6})
			if _head:
				_head.punch(Vector3(1.4, 0.6, 1.4))
			camera_rig.shake_tier(1)


## Avanza un peligro. Regresa false cuando ya terminó.
func _haz_update(h: Dictionary, delta: float, pp: Vector2) -> bool:
	h["t"] = float(h["t"]) + delta
	var t: float = h["t"]
	match String(h["kind"]):
		"charge":
			var bs := shooters[1]
			if t < float(h["tele"]):
				var ln := h["node"] as Node3D
				if ln:
					ln.visible = fmod(t, 0.16) < 0.11
				return true
			if not bool(h["moving"]):
				h["moving"] = true
				if h["node"]:
					(h["node"] as Node).queue_free()
					h["node"] = null
			var dir: Vector2 = h["dir"]
			var p := _boss_xz() + dir * float(h["spd"]) * delta
			if _head:
				_head.stretch_dir = dir
			var lim := _arena_r - Marble.MARBLE_RADIUS * BOSS_SIZE - 0.1
			var done := false
			if p.length() > lim:
				p = p.normalized() * lim
				done = true
			bs.global_position = Vector3(p.x, R, p.y)
			if p.distance_to(pp) < Marble.MARBLE_RADIUS * (BOSS_SIZE + 1.0) - 0.1:
				_hit(pp, dir)
			if done:
				if _head:
					_head.stretch_dir = Vector2.ZERO
					_head.punch(Vector3(0.65, 1.3, 1.2))
				camera_rig.shake_tier(2)
				juice.spawn_dust_puff(bs.global_position, Vector3(-dir.x, 0, -dir.y), 1.2)
				juice.play_bumper_sfx(0.9)
				return false
			return true
		"mini":
			var p: Vector2 = h["pos"]
			var v: Vector2 = h["vel"]
			p += v * delta
			var lim := _arena_r - float(h["r"]) - 0.05
			if p.length() > lim:
				if int(h["bounces"]) <= 0:
					return false
				h["bounces"] = int(h["bounces"]) - 1
				var nrm := p.normalized()
				v = v - 2.0 * v.dot(nrm) * nrm
				p = nrm * lim
			h["pos"] = p
			h["vel"] = v
			var node := h["node"] as Node3D
			node.global_position = Vector3(p.x, R * 0.7, p.y)
			if p.distance_to(pp) < float(h["r"]) + Marble.MARBLE_RADIUS - 0.05:
				_hit(pp, v.normalized())
				return false
			return t < 3.2
		"rain":
			if t < 0.0:
				(h["node"] as Node3D).visible = false
				return true
			(h["node"] as Node3D).visible = true
			var c: Vector2 = h["pos"]
			var fall_t := 0.95
			if h["fall"] == null and t > fall_t - 0.35:
				var coco := PelonchasHead.new()
				add_child(coco)
				coco.build(0.75)
				h["fall"] = coco
			if h["fall"] != null:
				var k := clampf((t - (fall_t - 0.35)) / 0.35, 0.0, 1.0)
				(h["fall"] as Node3D).global_position = Vector3(c.x, lerpf(14.0, R, k * k), c.y)
			if t >= fall_t:
				juice.spawn_dust_puff(Vector3(c.x, 0.1, c.y), Vector3.ZERO, 1.4)
				camera_rig.shake_tier(1)
				juice.play_rock_sfx(0.8)
				if c.distance_to(pp) < float(h["r"]) + Marble.MARBLE_RADIUS * 0.6:
					_hit(pp, (pp - c).normalized() if pp.distance_to(c) > 0.05 else Vector2.DOWN)
				return false
			return true
		"ring":
			var rad: float = float(h["rad"]) + 6.5 * delta
			h["rad"] = rad
			var c: Vector2 = h["pos"]
			for mi in (h["node"] as Node3D).get_children():
				var a: float = mi.get_meta("a")
				var q := c + Vector2.from_angle(a) * rad
				(mi as Node3D).global_position = Vector3(q.x, 0.25, q.y)
				(mi as Node3D).rotation.y = -a
			var d := pp.distance_to(c)
			if absf(d - rad) < 0.3 + Marble.MARBLE_RADIUS * 0.8:
				var ang := (pp - c).angle()
				if absf(angle_difference(ang, float(h["gap"]))) > 0.5:
					_hit(pp, (pp - c).normalized())
			return rad < _arena_r * 2.0
	return false


func _haz_free(h: Dictionary) -> void:
	for k in ["node", "fall"]:
		if h.get(k) != null and is_instance_valid(h[k]):
			(h[k] as Node).queue_free()


func _hit(pp: Vector2, dir: Vector2) -> void:
	if _inv_t > 0.0 or not _dodge_on:
		return
	_inv_t = INVULN
	_steer = pp + dir * 2.2
	_knock = dir.normalized() * 14.0 if dir.length() > 0.01 else Vector2.ZERO
	_knock_t = 0.18
	_lose_life(Vector3(pp.x, R, pp.y), "¡AUCH!")
	if _lives <= 0:
		_end_dodge(false)
		_boss_end(false)


func _lose_life(at: Vector3, msg: String) -> void:
	_lives = maxi(0, _lives - 1)
	if _hearts:
		_hearts.lives = _lives
		_hearts.pop()
	juice.spawn_impact_vfx(at, 1.0, UiKit.CORAL)
	juice.trigger_hitstop(0.12)
	juice.haptic(45)
	camera_rig.shake_tier(2)
	var sp := camera.unproject_position(at)
	juice.spawn_callout(hud, sp, msg, UiKit.CORAL)


func _end_dodge(go_on: bool = true) -> void:
	_dodge_on = false
	_end_dodge_nodes()
	var s0 := shooters[0]
	s0.visual.visible = true
	s0.linear_velocity = Vector3.ZERO
	for b in balls:
		if is_instance_valid(b):
			b.freeze = false
	var bs := shooters[1]
	bs.freeze = false
	bs.collision_layer = Marble.LAYER_MAIN
	bs.collision_mask = bs.get_ground_collision_mask()
	bs.linear_velocity = Vector3.ZERO
	# que no quede encimado en tu canica ni en sus canicas
	var bp := _boss_xz()
	if bp.distance_to(_player_xz()) < Marble.MARBLE_RADIUS * (BOSS_SIZE + 1.0) + 0.2:
		var np := _free_spot_near(-bp.normalized() * _arena_r * 0.4 if bp.length() > 0.1 else Vector2(0, -3))
		bs.global_position = Vector3(np.x, R, np.y)
	# tampoco encima de un hoyo (al tirar se caería sola)
	var pp := _player_xz()
	for pk in pockets:
		if pp.distance_to(pk) < POCKET_R + Marble.MARBLE_RADIUS:
			var np2 := _free_spot_near(pp - (pk - pp).normalized() * 1.5)
			s0.global_position = Vector3(np2.x, R, np2.y)
			break
	if _head:
		_head.stretch_dir = Vector2.ZERO
	_reset_attack_count()
	if go_on and state != State.GAME_OVER:
		_flash_status("¡TE TOCA!", UiKit.YELLOW)
		_begin_turn()


## Mientras esquivas no sirven los Tazos, la adrenalina, el JAJA ni tu tarjeta: se esconden para que
## abajo quede libre el joystick.
func _fade_bottom_hud(a: float) -> void:
	var nodes: Array = [floating_hud._tazo_bar, _emote_btn]
	if floating_hud._cards.size() > 0:
		nodes.append(floating_hud._cards[0])
	for n in nodes:
		if n != null and is_instance_valid(n):
			var c := n as CanvasItem
			c.create_tween().tween_property(c, "modulate:a", a, 0.2)
			if c is Control:
				var ctl := c as Control
				if a < 0.5:
					if not _hud_filters.has(ctl):
						_hud_filters[ctl] = ctl.mouse_filter
					ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				elif _hud_filters.has(ctl):
					ctl.mouse_filter = _hud_filters[ctl]
	if a >= 0.5:
		_hud_filters.clear()


func _end_dodge_nodes() -> void:
	_fade_bottom_hud(1.0)
	_touch_id = -1
	if _joy and is_instance_valid(_joy):
		_joy.queue_free()
	_joy = null
	for h in _haz:
		_haz_free(h)
	_haz.clear()
	_script.clear()


## Para las pruebas: se aleja de la cabeza y de lo que viene.
func _bot_steer() -> Vector2:
	var p := _player_xz()
	var away := Vector2.ZERO
	var bp := _boss_xz()
	away += (p - bp).normalized() * 3.0 / maxf(p.distance_to(bp), 0.5)
	for h in _haz:
		if h.has("pos"):
			var hp: Vector2 = h["pos"]
			away += (p - hp).normalized() * 2.0 / maxf(p.distance_to(hp), 0.5)
		if String(h["kind"]) == "charge" and not bool(h["moving"]):
			var dir: Vector2 = h["dir"]
			away += Vector2(-dir.y, dir.x) * 2.0
	away -= p * 0.04
	return p + away.normalized() * 2.0 if away.length() > 0.01 else p


# ------------------------------------------------------------------ Visuales de aviso

func _flat_mat(c: Color, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _warn_line(from: Vector2, dir: Vector2, length: float) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(Marble.MARBLE_RADIUS * BOSS_SIZE * 1.6, 0.04, length)
	mi.mesh = bm
	mi.material_override = _flat_mat(Color(1.0, 0.25, 0.25), 0.38)
	add_child(mi)
	var mid := from + dir * length * 0.5
	mi.global_position = Vector3(mid.x, 0.05, mid.y)
	mi.rotation.y = atan2(dir.x, dir.y)
	return mi


func _warn_circle(c: Vector2, r: float) -> Node3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.03
	cm.radial_segments = 32
	mi.mesh = cm
	mi.material_override = _flat_mat(Color(1.0, 0.3, 0.3), 0.5)
	add_child(mi)
	mi.global_position = Vector3(c.x, 0.05, c.y)
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "scale", Vector3(1.08, 1, 1.08), 0.15)
	tw.tween_property(mi, "scale", Vector3(0.95, 1, 0.95), 0.15)
	return mi


# ------------------------------------------------------------------ Fin

## Mesas 1 y 2 (contra la IA): pasas a la siguiente o se rompe la racha.
func _finish(winner: int) -> void:
	if _boss:
		return
	state = State.GAME_OVER
	_k4_on_finish.call_deferred()
	aim_visual.clear_aim()
	_status.visible = false
	var won := winner == 0
	var rows: Array = []
	Ads.match_ended()
	GameConfig.mission_add("meter", scores[0])
	GameConfig.record_match(won)
	var reward := 25 + stage * 15 if won else 10
	GameConfig.add_won_marbles(reward)
	rows.append(["canica", "+%d" % reward, tr("CANICAS · TIENES %d") % GameConfig.marbles_bank, UiKit.CREAM])
	_double_amt = reward
	if won:
		GameConfig.racha_stage = stage + 1
		var next_boss := GameConfig.racha_stage >= GameConfig.RACHA_STAGES - 1
		rows.append(["aura", "%d/3" % (stage + 1), tr("SIGUE: EL JEFE") if next_boss else tr("SIGUE: MESA %d") % (stage + 2), Color(0.75, 0.55, 1.0)])
		winner_label.text = tr("¡MESA %d SUPERADA!") % (stage + 1)
		_quip = "AHORA VIENE PELONCHAS" if next_boss else "LA RACHA SIGUE VIVA"
		modal_restart_button.text = tr("¡AL JEFE!") if next_boss else tr("SIGUIENTE MESA")
	else:
		GameConfig.racha_stage = 0
		rows.append(["aura", "0/3", tr("SE ROMPIÓ LA RACHA · EMPIEZAS DE CERO"), UiKit.CORAL])
		winner_label.text = "¡PERDISTE!"
		_quip = "LA RACHA SE ROMPIÓ"
		modal_restart_button.text = tr("OTRA VEZ")
	GameConfig.save_economy()
	winner_label.add_theme_color_override("font_color", UiKit.YELLOW if won else UiKit.CORAL)
	economy_label.visible = false
	_result_won = won
	_build_result(rows)
	_fit_title()
	_modals_on_top()
	game_over_modal.visible = true
	_pop_result()
	_update_hud()


func _boss_end(won: bool) -> void:
	if state == State.GAME_OVER:
		return
	state = State.GAME_OVER
	_dodge_on = false
	_end_dodge_nodes()
	aim_visual.clear_aim()
	_status.visible = false
	Ads.match_ended()
	GameConfig.mission_add("meter", scores[0])
	var rows: Array = []
	GameConfig.racha_stage = 0
	if won:
		var first := GameConfig.racha_wins == 0
		GameConfig.racha_wins += 1
		var canicas := 150
		GameConfig.add_won_marbles(canicas)
		rows.append(["canica", "+%d" % canicas, tr("CANICAS · TIENES %d") % GameConfig.marbles_bank, UiKit.CREAM])
		_double_amt = canicas
		GameConfig.add_monedas(5)
		rows.append(["moneda", "+5", "MONEDAS", UiKit.YELLOW])
		if first:
			GameConfig.bag_stash.append("familiar")
			GameConfig.stash_changed.emit()
			rows.append(["bolsa", "+1", tr("BOLSA FAMILIAR · PRIMERA VEZ"), UiKit.PURPLE])
		rows.append(["aura", "x%d" % GameConfig.racha_wins, tr("VECES QUE LE HAS GANADO"), Color(0.75, 0.55, 1.0)])
		winner_label.text = tr("¡LE GANASTE A PELONCHAS!")
		_quip = "QUEDÓ MÁS PELÓN QUE NUNCA"
		modal_restart_button.text = tr("OTRA RACHA")
		if _head:
			_head.hurt()
	else:
		var canicas := 15
		GameConfig.add_won_marbles(canicas)
		rows.append(["canica", "+%d" % canicas, tr("CANICAS · TIENES %d") % GameConfig.marbles_bank, UiKit.CREAM])
		_double_amt = canicas
		rows.append(["aura", "%d" % _hp, tr("VIDA QUE LE QUEDÓ A PELONCHAS"), UiKit.CORAL])
		winner_label.text = tr("¡PELONCHAS TE GANÓ!")
		_quip = "LA RACHA SE ROMPIÓ"
		modal_restart_button.text = tr("OTRA VEZ")
	GameConfig.save_economy()
	winner_label.add_theme_color_override("font_color", UiKit.YELLOW if won else UiKit.CORAL)
	economy_label.visible = false
	_result_won = won
	await get_tree().create_timer(0.8).timeout
	if not is_inside_tree():
		return
	_build_result(rows)
	_fit_title()
	_modals_on_top()
	game_over_modal.visible = true
	_pop_result()
	_update_hud()


## Los títulos largos ("¡LE GANASTE A PELONCHAS!") no caben a 64: se achican.
func _fit_title() -> void:
	var n := winner_label.text.length()
	if n > 13:
		winner_label.add_theme_font_size_override("font_size", clampi(int(64.0 * 13.0 / float(n)), 34, 64))


# ------------------------------------------------------------------ Vidas (corazones)

class _Hearts extends Control:
	var lives := 3:
		set(v):
			lives = v
			queue_redraw()
	var _pop := 0.0

	func _ready() -> void:
		size = Vector2(260, 52)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func pop() -> void:
		_pop = 1.0

	func _process(delta: float) -> void:
		if _pop > 0.0:
			_pop = maxf(0.0, _pop - delta * 2.5)
			queue_redraw()

	func _draw() -> void:
		var ink := Color(0.07, 0.05, 0.11)
		for i in RachaMatch.LIVES:
			var on := i < lives
			var c := Vector2(26 + i * 52, 26)
			var s := 1.0
			if i == lives and _pop > 0.0:
				s = 1.0 + _pop * 0.5
				c += Vector2(randf_range(-3, 3), randf_range(-3, 3)) * _pop
			_heart(c, 20.0 * s + 4.0, ink)
			_heart(c, 20.0 * s, Color(0.95, 0.3, 0.38) if on else Color(0.3, 0.24, 0.34))
			if on:
				draw_circle(c + Vector2(-7, -6) * s, 4.0 * s, Color(1, 1, 1, 0.7))

	func _heart(c: Vector2, r: float, col: Color) -> void:
		draw_circle(c + Vector2(-r * 0.48, -r * 0.2), r * 0.55, col)
		draw_circle(c + Vector2(r * 0.48, -r * 0.2), r * 0.55, col)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 1.0, -r * 0.05), c + Vector2(r * 1.0, -r * 0.05), c + Vector2(0, r * 0.95)]), col)


## Lo que se dibuja encima mientras esquivas: el joystick flotante (o su fantasma enseñando cómo
## se usa, mientras no toques), un aro con "TÚ" sobre tu canica y la barra de ¡AGUANTA!.
class _DodgeOverlay extends Control:
	const RADIUS := 78.0        # cuánto se puede jalar la perilla (px)
	const DEAD := 0.12
	var match_ref = null
	var _active := false
	var _base := Vector2.ZERO
	var _knob := Vector2.ZERO
	var _t := 0.0
	var _touched := false       # ya lo usó: se quita la pista
	var _first := true

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func reset(first: bool) -> void:
		_first = first
		_active = false
		_touched = false
		_t = 0.0

	func press(p: Vector2) -> void:
		_active = true
		_touched = true
		_base = p
		_knob = p

	func drag(p: Vector2) -> void:
		var d := p - _base
		if d.length() > RADIUS:
			# si te pasas, el aro te sigue (no hay que regresar el dedo)
			_base = p - d.normalized() * RADIUS
			d = d.normalized() * RADIUS
		_knob = _base + d

	func release() -> void:
		_active = false

	## Dirección y fuerza (0..1) en el plano de la mesa: x = derecha, y = abajo de la pantalla (+Z).
	func vec() -> Vector2:
		if not _active:
			return Vector2.ZERO
		var v := (_knob - _base) / RADIUS
		var l := v.length()
		if l < DEAD:
			return Vector2.ZERO
		return v.normalized() * clampf((l - DEAD) / (1.0 - DEAD), 0.0, 1.0)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var m = match_ref
		if m == null or not is_instance_valid(m):
			return
		var vs := size
		var f := UiKit.FONT
		# --- aro "TÚ" sobre tu canica
		var s0 = m.shooters[0]
		if is_instance_valid(s0):
			var sp: Vector2 = m.camera.unproject_position(s0.global_position)
			var pr := 34.0 + sin(_t * 6.0) * 3.0
			draw_arc(sp, pr, 0.0, TAU, 40, UiKit.NAVY, 9.0)
			draw_arc(sp, pr, 0.0, TAU, 40, UiKit.YELLOW, 5.0)
			_text(f, sp + Vector2(0, -pr - 12.0), tr("TÚ"), 24, UiKit.YELLOW)
		# --- barra de AGUANTA (cuánto falta para que te toque tirar)
		var total: float = maxf(float(m._dodge_end), 0.01)
		var left := clampf(1.0 - float(m._dodge_t) / total, 0.0, 1.0)
		var bw := 320.0
		var br := Rect2(Vector2((vs.x - bw) * 0.5, vs.y - 330.0), Vector2(bw, 22.0))
		draw_style_box(UiKit.box(UiKit.NAVY, 11, 0), br.grow(4))
		draw_style_box(UiKit.box(Color(0.25, 0.18, 0.3), 9, 0), br)
		if left > 0.0:
			draw_style_box(UiKit.box(UiKit.CORAL, 9, 0), Rect2(br.position, Vector2(maxf(br.size.x * left, 18.0), br.size.y)))
		_text(f, br.position + Vector2(bw * 0.5, -10.0), tr("¡AGUANTA!"), 22, Color.WHITE)
		# --- joystick de verdad
		if _active:
			_ring(_base, RADIUS, 1.0)
			_knob_at(_knob, 1.0)
			return
		# --- fantasma enseñando cómo: aro abajo al centro y la perilla que se mueve sola
		if _touched and not _first:
			return
		var a := 0.85 if not _touched else 0.0
		if a <= 0.0:
			return
		var c := Vector2(vs.x * 0.5, vs.y - 200.0)
		var ang := _t * 2.2
		var off := Vector2(cos(ang), sin(ang * 2.0) * 0.6) * RADIUS * 0.7
		_ring(c, RADIUS, a * 0.8)
		_knob_at(c + off, a)
		for k in 4:
			var dir := Vector2.RIGHT.rotated(TAU * float(k) / 4.0)
			var tip := c + dir * (RADIUS + 26.0 + sin(_t * 5.0) * 4.0)
			var side := dir.orthogonal() * 10.0
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * 16.0 + side, tip - dir * 16.0 - side]), Color(UiKit.YELLOW, a))
		_text(f, c + Vector2(0, RADIUS + 66.0), tr("ARRASTRA EN CUALQUIER LUGAR"), 22, Color(1, 1, 1, a))

	func _ring(c: Vector2, r: float, a: float) -> void:
		draw_circle(c, r, Color(0.05, 0.03, 0.08, 0.35 * a))
		draw_arc(c, r, 0.0, TAU, 48, Color(UiKit.NAVY, a), 9.0)
		draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.75 * a), 4.0)

	func _knob_at(c: Vector2, a: float) -> void:
		draw_circle(c, 34.0, Color(UiKit.NAVY, a))
		draw_circle(c, 29.0, Color(UiKit.YELLOW, a))
		draw_circle(c + Vector2(-8, -9), 9.0, Color(1, 1, 1, 0.55 * a))

	func _text(f: Font, center: Vector2, t: String, fs: int, col: Color) -> void:
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := center + Vector2(-w * 0.5, fs * 0.36)
		draw_string_outline(f, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(UiKit.NAVY, col.a))
		draw_string(f, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## "ATACA EN" + bolitas: cuántos tiros fallados te quedan antes de que Pelonchas ataque. En el último
## se pone roja y late.
class _AttackMeter extends Control:
	var total := 3:
		set(v):
			total = v
			queue_redraw()
	var left := 3:
		set(v):
			left = v
			queue_redraw()
	var _pop := 0.0
	var _t := 0.0

	func _ready() -> void:
		size = Vector2(300, 52)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func pop() -> void:
		_pop = 1.0

	func _process(delta: float) -> void:
		_t += delta
		_pop = maxf(0.0, _pop - delta * 2.5)
		if left <= 1 or _pop > 0.0:
			queue_redraw()

	func _draw() -> void:
		var ink := Color(0.07, 0.05, 0.11)
		var danger := left <= 1
		var f := UiKit.FONT
		var fs := 22
		var txt := tr("ATACA EN")
		var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var dot_w := 38.0
		var x0 := size.x - float(total) * dot_w - tw - 14.0
		var col := UiKit.CORAL if danger else Color.WHITE
		var base := Vector2(x0, 26.0 + fs * 0.36)
		draw_string_outline(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, ink)
		draw_string(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		for i in total:
			var c := Vector2(x0 + tw + 14.0 + dot_w * (float(i) + 0.5), 26.0)
			var on := i < left
			var r := 14.0
			if on and danger:
				r += sin(_t * 9.0) * 2.5
			if i == left and _pop > 0.0:
				r += _pop * 6.0
			draw_circle(c, r + 4.0, ink)
			draw_circle(c, r, (UiKit.CORAL if danger else UiKit.YELLOW) if on else Color(0.3, 0.24, 0.34))
			if on:
				draw_circle(c + Vector2(-r * 0.3, -r * 0.35), r * 0.3, Color(1, 1, 1, 0.5))
