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
var _ad_used := false             # el "+2 TIROS" con anuncio sale una vez por intento
var _offer: Control = null

# Ayuda silenciosa (estilo juegos de niveles): si pierdes el mismo nivel varias veces seguidas, el
# siguiente intento trae un tirito extra y hoyos un pelín más generosos. No se anuncia: se siente
# como "ahora sí me salió". Ganar borra la cuenta.
const HELP_SHOTS := [0, 0, 1, 1, 2, 2, 3]            # tiros extra según perdidas seguidas (0..6+)
const HELP_POCKET := [1.0, 1.0, 1.0, 1.08, 1.12, 1.12, 1.16]
# El anuncio de +2 TIROS solo sale cuando de verdad salva el nivel: te falta 1 (o 2 si ya llevas
# 2 perdidas seguidas aquí), y máximo AD_PER_DAY al día. Medido con el bot (30 niveles): ofrecerlo
# siempre que faltaran 1-2 salía en casi la mitad de los intentos y solo salvaba 1 de cada 4.
const AD_PER_DAY := 6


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
	var fails := mini(GameConfig.casual_fails(level), HELP_SHOTS.size() - 1)
	shots_left = shots_for(_goal, level) + int(HELP_SHOTS[fails])
	pocket_assist = float(HELP_POCKET[fails])
	_shots_total = shots_left
	_ad_used = false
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
		if _can_offer_shots():
			_offer_more_shots()
		else:
			_finish_casual(false)
	else:
		if own_in >= 2:
			_flash_status(tr("¡COMBO x%d!") % own_in, UiKit.YELLOW)
		_begin_turn()


func _can_offer_shots() -> bool:
	if _ad_used or not Ads.rewarded_on() or GameConfig.shot_ads_today() >= AD_PER_DAY:
		return false
	var left := _own_left(0)
	return left == 1 or (left == 2 and GameConfig.casual_fails(level) >= 2)


## Se acabaron los tiros pero te falta poquito: "¿+2 TIROS?" viendo un anuncio, o te rindes.
func _offer_more_shots() -> void:
	_ad_used = true
	state = State.GAME_OVER          # nada se mueve mientras decide
	aim_visual.clear_aim()
	var left := _own_left(0)
	_offer = Control.new()
	_offer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_offer.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(_offer)
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_offer.add_child(dim)
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(600, 0)
	p.add_theme_stylebox_override("panel", UiKit.box(Color(0.15, 0.10, 0.21), 24, 24, 5, UiKit.NAVY))
	_offer.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	p.add_child(v)
	var t := UiKit.label(tr("¡TE FALTA %d!") % left if left == 1 else tr("¡TE FALTAN %d!") % left, 46, UiKit.YELLOW, 11)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var big := UiKit.label("+2", 110, Color.WHITE, 16)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(big)
	var s := UiKit.label("TIROS MÁS PARA ACABAR EL NIVEL", 22, UiKit.CREAM, 6)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var no := UiKit.button("ME RINDO", UiKit.PANEL_SOLID, 24, 80)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(no)
	var yes := UiKit.button("+2 GRATIS" if GameConfig.no_ads else "VER ANUNCIO", UiKit.GREEN, 26, 80)
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes.size_flags_stretch_ratio = 1.4
	row.add_child(yes)
	no.pressed.connect(func() -> void:
		_close_offer()
		_finish_casual(false))
	yes.pressed.connect(func() -> void:
		UiKit.press_pop(yes)
		yes.disabled = true
		Ads.show_rewarded("mas_tiros", func() -> void:
			GameConfig.note_shot_ad()
			_grant_more_shots(), func() -> void:
			yes.disabled = false
			UiKit.toast(_offer, "NO HAY ANUNCIO AHORITA, INTENTA EN UN RATO")))
	big.pivot_offset = Vector2(300, 60)
	big.scale = Vector2.ONE * 0.4
	big.create_tween().tween_property(big, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _grant_more_shots() -> void:
	_close_offer()
	if game_over_modal.visible:
		return
	shots_left += 2
	_shots_total += 2   # las estrellas se cuentan sobre todos los tiros que tuviste
	# que el anuncio valga la pena: esos 2 tiros traen hoyos un poco más generosos (no se ve)
	pocket_assist = maxf(pocket_assist, 1.15)
	state = State.AIMING
	_flash_status("¡+2 TIROS!", UiKit.GREEN)
	_begin_turn()
	_update_hud()


func _close_offer() -> void:
	if _offer and is_instance_valid(_offer):
		_offer.queue_free()
	_offer = null


func _stars() -> int:
	var spare_max := maxi(_shots_total - _goal, 1)
	if shots_left * 2 >= spare_max:
		return 3
	return 2 if shots_left >= 1 else 1


func _finish_casual(win: bool) -> void:
	state = State.GAME_OVER
	GameConfig.casual_note_result(level, win)
	GameConfig.mission_add("meter", _goal - _own_left(0))
	if win:
		GameConfig.mission_add("carrera")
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
		GameConfig.save_economy()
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
