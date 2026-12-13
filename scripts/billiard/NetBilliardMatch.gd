extends BilliardMatch
class_name NetBilliardMatch
## Billar 1v1 contra un amigo en la misma Wi-Fi (sala en Lan.gd).
##
## El HOST manda en todo: arma la mesa, simula la física y decide reglas y azar. El INVITADO ve un
## espejo: sus canicas no simulan física (Marble.net_mirror); el host le manda fotos de dónde va
## cada una 30 veces por segundo y los momentos clave (tiro, hoyo, turno, fin), con su hora. El
## invitado va un poco atrás del host para que se vea fluido (_render_delay: arranca en
## Lan.render_delay() y se ajusta solo a lo que tiembla la conexión), y aplica cada momento cuando su
## reloj llega a esa hora.
##
## En los dos teléfonos el lugar 0 es "yo" y el 1 es el amigo. Los mensajes del host traen los
## lugares con su numeración y el invitado los voltea (1 - p). El invitado gira la cámara 180°
## para ver su tiradora abajo, igual que el host. Cada canica tiene un número (meta "nid") que es
## igual en los dos teléfonos: 0 y 1 las tiradoras (numeración del host), 2.. las demás.
##
## Tazos: quien lo usa lo activa en su teléfono con una semilla de azar y le manda al otro
## {id, semilla, siguiente nid}; el otro corre lo mismo con la misma semilla y sale igual (mismo
## portal, misma pintura, mismo revoltijo). Lo que pasa a media tirada (explosiones, pintura,
## trueque, freno, dados) lo manda el host como momento. Al cambiar de turno el host manda la
## lista completa de canicas (dueño, lugar, Adrenalina) y el invitado corrige cualquier diferencia.
##
## Volado: el host decide quién rompe y si hay evento rancio (va en la mesa inicial con su semilla);
## cuando su moneda sale, le avisa al invitado, que la tira igual (misma semilla = mismas vueltas).
## Mesas con trucos: zonas, hoyo que se cierra, portales y bumpers salen iguales con la semilla de la
## mesa; lo que cambia cada turno (manecilla, hornillas) va en el paquete del turno, y lo que pasa a
## media tirada (piedras que se rompen, canicas en llamas, especiales) como momentos.

const SNAP_EVERY := 2              # cuadros de física entre fotos quietas (60 / 2 = 30 por segundo)
# mientras ruedan las canicas va una foto por cuadro (60 por segundo): el invitado puede dibujar
# más al día y su tiro se ve salir antes
const AIM_EVERY := 0.07
const READY_EVERY := 1.0
const HOST_GRACE := 0.6            # el host le da tiempo extra al reloj del amigo (más lo que tarda la red)
const HB_EVERY := 0.25             # latido: "sigo aquí"
const WAIT_SHOW := 0.6             # ...y si dura más que esto, sale el aviso
const GIVE_UP := 60.0              # sin el amigo este tiempo, se acaba la partida

var _host := true
var _peer_ready := false
var _table_seed := 0
var _nid := {}                 # nid -> Marble
var _next_nid := 2
var _snaps: Array = []         # invitado: [[ms, PackedFloat32Array], ...]
var _events: Array = []        # invitado: momentos por aplicar, en orden de hora
var _offset := -INF            # invitado: hora del host menos hora local (la más alta vista)
var _render_delay := -1.0      # invitado: cuánto colchón quiere (ms); se ajusta solo a la red
var _play_t := -1.0            # invitado: hora del host que se está dibujando (su reloj de reproducción)
var _newest_ms := -1.0         # invitado: hora de la foto más nueva que ha llegado
var play_rate := 1.0           # invitado: velocidad de la reproducción (pruebas)
var _jit := 25.0               # invitado: cuánto llegan tarde las fotos (ms, sube rápido y baja lento)
const DELAY_MIN := 38.0        # una foto cada 17 ms (rodando) + margen
const DELAY_MAX := 220.0
var _snap_frame := 0
var _tick_us := 0                # invitado: hora real del cuadro anterior
var _last_snap_ms := 0.0         # host: cuándo salió la última foto
var _hits: Array = []          # host: choques desde la última foto
var _applying := false         # invitado: aplicando algo que mandó el host
var _own_shot := false         # invitado: el tiro en curso es suyo (ignora el eco del host)
var _aim_t := 0.0
var _aim_on := false
var _ready_t := 0.0
var _has_setup := false
var _rematch := [false, false]
var _overlay: Control = null
var _auto_nid := false
var _dice_nodes: Array = []    # los dos dados (host: los de verdad; invitado: copias que siguen al host)
var _dice_frames: Array = []   # invitado: [[ms, PackedFloat32Array], ...]
var _dice_sent_end := false
var _sent_moving := false
var last_turn_jump := 0.0      # invitado: cuánto brincaron las canicas al llegar el turno (pruebas)


func _ready() -> void:
	_host = Lan.is_host()
	state = State.INTRO
	_show_cover()
	Lan.net_message.connect(_on_msg)
	Lan.failed.connect(_on_net_failed)
	Lan.link_changed.connect(_on_link_changed)
	_last_rx = _now()
	super._ready()
	if not _host:
		camera_rig.yaw_degrees = 180.0
		camera_rig.reset_hybrid_state()
	modal_restart_button.pressed.disconnect(_on_play_again)   # en línea es revancha (sin anuncio)
	modal_restart_button.pressed.connect(_on_rematch)
	pause_restart_button.visible = false


func _exit_tree() -> void:
	super._exit_tree()
	if Lan.net_message.is_connected(_on_msg):
		Lan.net_message.disconnect(_on_msg)
	if Lan.failed.is_connected(_on_net_failed):
		Lan.failed.disconnect(_on_net_failed)
	if Lan.link_changed.is_connected(_on_link_changed):
		Lan.link_changed.disconnect(_on_link_changed)


func _now() -> float:
	return float(Time.get_ticks_msec())


# ================================================================ arranque

func start_round() -> void:
	_rematch = [false, false]
	modal_restart_button.text = "REVANCHA"
	modal_restart_button.disabled = false
	modal_menu_button.text = "SALIR"
	if not _host:
		# el invitado espera a que el host le diga cómo es la mesa
		_has_setup = false
		state = State.INTRO
		_status_persist((tr("VOLVIENDO A LA MESA CON %s...") if Lan.resume else tr("CONECTANDO CON %s...")) % _name(1), Color.WHITE)
		_ready_t = 0.0
		return
	if not _peer_ready:
		state = State.INTRO
		_status_persist(tr("ESPERANDO A %s...") % _name(1), Color.WHITE)
		return
	_table_seed = randi()
	_auto_nid = false
	super.start_round()
	shooters[1].is_remote = true
	_nid.clear()
	_set_nid(shooters[0], 0)
	_set_nid(shooters[1], 1)
	_next_nid = 2
	for b in balls:
		_set_nid(b, _next_nid)
		_next_nid += 1
	_auto_nid = true
	# el volado se decide ya, para que el invitado lo sepa desde la mesa inicial
	_volado_ev = super._roll_volado_event()
	_volado_seed = randi()
	_send_setup()
	_hide_cover()


## La canica con ese número (null si ya no existe: los clones se borran al acabar el tiro).
func _by_nid(id: Variant) -> Marble:
	var v: Variant = _nid.get(int(id))
	return v as Marble if is_instance_valid(v) else null


func _set_nid(m: Marble, id: int) -> void:
	m.set_meta("nid", id)
	_nid[id] = m


## re = el amigo vuelve a una partida que ya iba: la mesa como está ahorita (sin animación de inicio).
func _send_setup(re := false) -> void:
	var pl: Array = []
	for s in shooters:
		pl.append([s.player_name, s.style_id, s.marble_color.to_html(false), s.secondary_color.to_html(false)])
	var bl: Array = []
	for b in balls:
		if re and (not is_instance_valid(b) or b.is_eliminated or _kind(b) != 1):
			continue   # las doradas y clones las pone el turno que va detrás
		var sp: Dictionary = _specials.get(b.get_instance_id(), {})
		bl.append([int(b.get_meta("nid")), int(ball_owner.get(b.get_instance_id(), 0)), b.global_position.x, b.global_position.z,
			String(sp.get("type", ""))])
	var msg := {"t": "setup", "seed": _table_seed, "shape": table_shape, "theme": _theme_seed,
		"cur": current, "pl": pl, "balls": bl, "pk": pockets, "nn": _next_nid,
		"vev": _volado_ev, "vsd": _volado_seed}
	if re:
		msg["re"] = true
		msg["bpp"] = balls_per_player
		msg["sh"] = [shooters[0].global_position.x, shooters[0].global_position.z, shooters[1].global_position.x, shooters[1].global_position.z]
		msg["bl"] = [_blink_closed, _blink_left]
		msg["sl"] = _slip_turns
		for ob in _round_obs:
			if bool(ob.get("hard", false)) and is_equal_approx(float(ob["r"]), HEAVY_R):
				msg["hv"] = [(ob["c"] as Vector2).x, (ob["c"] as Vector2).y]   # moneda pesada
	Lan.send(msg)


func _build_table(kind: String) -> void:
	# misma semilla = misma mesa en los dos teléfonos
	seed(_table_seed)
	super._build_table(kind)
	randomize()


## Invitado: arma la mesa igual que el host, con sus lugares volteados.
func _build_from_setup(st: Dictionary) -> void:
	_has_setup = true
	_rematch = [false, false]
	_snaps.clear()
	_events.clear()
	_reset_round_state()
	_auto_nid = false
	_dice_nodes.clear()
	_table_seed = int(st.get("seed", 0))
	_build_table(String(st.get("shape", "rect")))
	_theme_seed = int(st.get("theme", 0))
	arena.apply_table_theme.call_deferred(_theme_seed)
	var host_pk: Array = st.get("pk", [])
	if host_pk.size() != pockets.size():
		push_warning("NetBilliard: la mesa del invitado salió distinta (%d hoyos vs %d)" % [pockets.size(), host_pk.size()])
	_home = [_home[1], _home[0]]
	var pl: Array = st.get("pl", [])
	_nid.clear()
	for lp in range(2):
		var hp := 1 - lp
		var d: Array = pl[hp]
		var s := _spawn_marble(_home[lp], Color.html(String(d[2])), Color.html(String(d[3])), String(d[1]))
		s.player_name = String(d[0])
		s.player_id = lp
		s.is_bot = false
		s.is_remote = lp == 1
		var prof: Dictionary = Lan.me if lp == 0 else Lan.friend
		s.deck = (prof.get("deck", []) as Array).duplicate()
		s.apply_deck_mods(prof.get("mods", {}))
		shooters.append(s)
		_set_nid(s, hp)
	for e: Array in st.get("balls", []):
		var xz := Vector2(float(e[2]), float(e[3]))
		if int(e[1]) == -3 and e.size() > 4:
			# canica especial (bomba, chicle, piñata, imán)
			_set_nid(_spawn_special(String(e[4]), xz), int(e[0]))
			continue
		var o := 1 - int(e[1])
		var col: Color = shooters[o].marble_color
		var b := _spawn_marble(xz, col, col.lightened(0.4), OBJECT_STYLE)
		b.player_id = o
		balls.append(b)
		ball_owner[b.get_instance_id()] = o
		_set_nid(b, int(e[0]))
	balls_per_player = maxi(1, int(balls.filter(func(x): return x.player_id >= 0).size() / 2.0))   # sin especiales
	_next_nid = int(st.get("nn", 2))
	_auto_nid = true
	_volado_ev = String(st.get("vev", ""))
	_volado_seed = int(st.get("vsd", 0))
	current = 1 - int(st.get("cur", 0))
	_apply_avatars()
	_apply_cone()
	_k4_reset()
	_tomatoes_left = TOMATOES_PER_MATCH
	_update_hud()
	_build_trays()
	if bool(st.get("re", false)):
		_resume_from(st)
	else:
		# las especiales no se acomodan con las demás (en el host salen después, con su propio "pop" y tamaño)
		_toss_in(balls.filter(func(x): return x.player_id >= 0), tr("EMPIEZA %s") % _name(current))
	_hide_cover()


## Invitado que vuelve a la mesa: todo en su lugar de una vez; el turno que manda el host termina de acomodar.
func _resume_from(st: Dictionary) -> void:
	Lan.resume = false
	_status.visible = false
	balls_per_player = maxi(1, int(st.get("bpp", balls_per_player)))
	_build_trays()
	var sh: Array = st.get("sh", [])
	if sh.size() == 4:
		# en el host shooters[0] es él; aquí está volteado
		shooters[1].global_position = Vector3(float(sh[0]), shooters[1].global_position.y, float(sh[1]))
		shooters[0].global_position = Vector3(float(sh[2]), shooters[0].global_position.y, float(sh[3]))
	var bl: Array = st.get("bl", [])
	if bl.size() == 2 and _blink_idx >= 0:
		_blink_closed = bool(bl[0])
		_blink_left = int(bl[1])
		arena.set_pocket_lid(_blink_idx, 1.0 if _blink_closed else 0.0)
		_refresh_blink_label()
	if int(st.get("sl", 0)) > 0:
		_ev_resbalosa()
	var hv: Array = st.get("hv", [])
	if hv.size() == 2:
		var coin := CoinFlip.new()
		add_child(coin)
		var mat: ShaderMaterial = coin.get_meta("mat")
		mat.set_shader_parameter("face_a", GameConfig.avatar_tex(GameConfig.avatar_id))
		mat.set_shader_parameter("face_b", GameConfig.avatar_tex(_rival_avatar))
		coin.position = Vector3(float(hv[0]), 0.45, float(hv[1]))
		coin.scale = Vector3.ONE * (HEAVY_R / CoinFlip.RADIUS)
		_table_nodes.append(coin)
		_round_obs.append({"c": Vector2(float(hv[0]), float(hv[1])), "r": HEAVY_R, "hard": true})
	for m in _table_marbles():
		m.visible = true


func _spawn_marble(xz: Vector2, col: Color, col2: Color, style: String) -> Marble:
	var m := super._spawn_marble(xz, col, col2, style)
	# lo que sale a media partida (clones, Botellazo, Púas, dorada) toma el siguiente número;
	# los dos teléfonos llevan la cuenta igual
	if _auto_nid:
		_set_nid(m, _next_nid)
		_next_nid += 1
	if not _host:
		m.net_mirror = true
		m.axis_lock_linear_y = false   # no simula; sin esto no puede subir con la Mesa Chueca
		m.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		m.freeze = true
	return m


# ================================================================ lo que cambia en red

func _player_setup(p: int) -> Dictionary:
	var prof: Dictionary = Lan.me if p == 0 else Lan.friend
	return {
		"name": String(prof.get("name", "J%d" % (p + 1))),
		"style": String(prof.get("style", "trebol")),
		"c1": Color.html(String(prof.get("c1", "ff0000"))),
		"c2": Color.html(String(prof.get("c2", "ffa500"))),
		"bot": false,
		"deck": (prof.get("deck", []) as Array).duplicate(),
		"mods": prof.get("mods", {}),
	}


func _name(p: int) -> String:
	var prof: Dictionary = Lan.me if p == 0 else Lan.friend
	return String(prof.get("name", "J%d" % (p + 1)))


func _apply_avatars() -> void:
	_rival_avatar = String(Lan.friend.get("avatar", "gatito"))   # cara de la moneda del volado
	floating_hud.set_avatar(0, GameConfig.avatar_tex(String(Lan.me.get("avatar", "gatito"))))
	floating_hud.set_avatar(1, GameConfig.avatar_tex(String(Lan.friend.get("avatar", "gatito"))))


func _tazo_viewer() -> Marble:
	return shooters[0]


func _pick_shape() -> String:
	if force_shape != "":
		return force_shape
	return _fresh_shape()


## El invitado no echa volado por su cuenta: lo tira cuando el host le avisa.
func _wants_coin_flip() -> bool:
	return _host


func _news_allowed() -> bool:
	return false


## En red la pausa no detiene el juego (el otro teléfono sigue).
func _on_pause_pressed() -> void:
	if state == State.GAME_OVER:
		return
	_modals_on_top()
	pause_modal.visible = true


func _on_menu_pressed() -> void:
	if not _host and state != State.GAME_OVER and shooters.size() == 2 and _link_ok() \
			and not (_overlay and is_instance_valid(_overlay)):
		# el invitado puede volver: el host lo espera y en el menú le sale ENTRAR
		Lan.leave_for_now(_name(1))
	else:
		Lan.send({"t": "bye"})
		Lan.stop()
	super._on_menu_pressed()


# ================================================================ cada cuadro

func _physics_process(delta: float) -> void:
	if not _host:
		# el invitado no simula: solo dibuja lo que manda el host. Pero sí graba lo que ve para
		# su CAUGHT IN 4K (el host le avisa cuál tiro valió la pena)
		if state == State.MOVING:
			if not _k4_guest_on:
				_k4_guest_on = true
				_k4_begin()
			_k4_record()
		elif _k4_guest_on:
			_k4_guest_on = false
			_k4_rec = false
		return
	super._physics_process(delta)
	_snap_frame += 1
	if state == State.MOVING:
		# entró en movimiento sin tiro (Terremoto, Dados): el invitado también
		if not _sent_moving:
			_sent_moving = true
			Lan.send({"t": "moving", "ms": _now()})
		_send_snap()
	else:
		_sent_moving = false
	if not _dice_nodes.is_empty() and _snap_frame % SNAP_EVERY == 0:
		_send_dice()


func _process(delta: float) -> void:
	_tick_link(delta)
	if shooters.size() < 2:
		# todavía sin mesa: el invitado avisa que ya está listo hasta que le llegue
		if not _host and not _has_setup:
			_ready_t -= delta
			if _ready_t <= 0.0:
				_ready_t = READY_EVERY
				Lan.send({"t": "need" if Lan.resume else "ready"})
		return
	super._process(delta)
	if not _emote_placed and _emote_btn:
		_emote_placed = true
		_place_emote_btn.call_deferred()   # la tarjeta de perfil ya existe
	# host en hit-stop o cámara lenta: casi no hay cuadros de física, pero el invitado necesita fotos
	# seguido (aunque digan lo mismo) o cree que se quedó sin datos y se pone en cámara lenta
	if _host and state == State.MOVING and _now() - _last_snap_ms > 24.0:
		_send_snap()
	_tick_windup()
	_tick_remote_aim(delta)
	if not _host:
		_guest_tick()
		_follow_specials()   # las etiquetas de las especiales siguen a su canica
	_tick_aim_send(delta)


func _send_snap() -> void:
	var arr := PackedFloat32Array()
	for m in _table_marbles():
		if not m.has_meta("nid"):
			continue
		arr.append_array([float(m.get_meta("nid")), m.global_position.x, m.global_position.z,
			m.linear_velocity.x, m.linear_velocity.z])
	_last_snap_ms = _now()
	var msg := {"t": "snap", "ms": _now(), "d": arr, "h": _hits}
	if _clock_hand and is_instance_valid(_clock_hand):
		msg["ck"] = _clock_hand.rotation.y
	Lan.send(msg, false)
	_hits = []


## Mientras apuntas, el otro ve tu tiradora cargándose hacia donde apuntas.
func _tick_aim_send(delta: float) -> void:
	# bola en mano: el otro ve por dónde la vas arrastrando
	if state == State.PLACING and _is_local(current) and _place_drag and _drag_xz != null:
		_aim_t -= delta
		if _aim_t <= 0.0:
			_aim_t = AIM_EVERY
			Lan.send({"t": "drag", "x": (_drag_xz as Vector2).x, "z": (_drag_xz as Vector2).y}, false)
		return
	var mine := state == State.AIMING and _is_local(current) and is_dragging and not shot_cancelled
	if mine:
		_aim_t -= delta
		if _aim_t <= 0.0:
			_aim_t = AIM_EVERY
			var dir := _pull_to_world_dir(pull_vector)
			Lan.send({"t": "aim", "d": [dir.x, dir.z], "s": clampf(pull_vector.length() / max_pull, 0.0, 1.0)}, false)
			_aim_on = true
	elif _aim_on:
		_aim_on = false
		Lan.send({"t": "aim_off"}, false)


var _drag_xz: Variant = null


func _update_place_hint(screen_pos: Vector2) -> void:
	super._update_place_hint(screen_pos)
	var hit: Variant = Plane(Vector3.UP, R).intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	_drag_xz = Vector2((hit as Vector3).x, (hit as Vector3).z) if hit != null else null


## El amigo arrastra su bola en mano: se ve la misma guía (verde/roja) donde va su dedo.
func _show_remote_drag(xz: Vector2) -> void:
	if state != State.PLACING or _is_local(current):
		return
	if _place_hint == null or not is_instance_valid(_place_hint) or not _place_hint.visible:
		_show_place_hint(true)
	var w := Vector3(xz.x, R, xz.y)
	_place_hint.dragging = true
	_place_hint.finger = camera.unproject_position(w)
	_place_hint.ok = _spot_ok(xz, arena.half_width - 0.8, arena.half_length - 0.8, shooters[current])


var _remote_aiming := false
var _ra_dir := Vector2.ZERO    # a dónde apunta el rival (lo último que llegó)
var _ra_cur := Vector2.ZERO    # lo que se dibuja (se desliza hacia _ra_dir: llega cada 70 ms)
var _ra_s := 0.0


## La mira del rival: se ve su trazo (la misma guía que la tuya) y cómo se aplasta su canica.
func _tick_remote_aim(delta: float) -> void:
	if not _remote_aiming:
		return
	if state != State.AIMING or _is_local(current) or not _windup.is_empty():
		_remote_aiming = false
		if _guide:
			_guide.hide_guide()
		return
	var s := shooters[current]
	if not is_instance_valid(s) or _ra_dir == Vector2.ZERO:
		return
	if _ra_cur == Vector2.ZERO:
		_ra_cur = _ra_dir
	var a := _ra_cur.angle_to(_ra_dir)
	_ra_cur = _ra_cur.rotated(a * clampf(delta * 14.0, 0.0, 1.0)).normalized()
	s.set_aim_charge(Vector3(_ra_cur.x, 0, _ra_cur.y), _ra_s)
	_update_guide(s, _ra_cur, _ra_s)


func _tick_clock(delta: float) -> void:
	# sin el amigo el reloj se detiene; y al volver de segundo plano no se come el turno de golpe
	if not _link_ok() or not _windup.is_empty():
		return
	delta = minf(delta, 0.1)
	# mientras alguien apunta, el reloj va más lento (igual que en el juego normal)
	var slow := (is_dragging or (_remote_aiming and not _is_local(current))) and _shot_clock > 1.0
	if _host:
		if slow and not is_dragging:
			_shot_clock += delta * 0.75   # el de abajo le resta delta completo
		super._tick_clock(delta)
		return
	# el invitado solo enseña el reloj; quien decide que se acabó es el host
	_shot_clock -= delta * (0.25 if slow else 1.0)
	var secs := int(ceil(_shot_clock))
	if _shot_clock <= 5.0 and _shot_clock > 0.0:
		_clock_label.visible = true
		_clock_label.text = str(maxi(secs, 0))
		_clock_label.add_theme_color_override("font_color", UiKit.CORAL if secs <= 3 else Color.WHITE)
		var sp := camera.unproject_position(shooters[current].global_position + Vector3(0, 1.6, 0))
		_clock_label.position = sp - _clock_label.size * 0.5 - Vector2(0, 30)
	else:
		_clock_label.visible = false
	if _shot_clock <= 0.0 and is_dragging and not shot_cancelled:
		_end_drag(false)


# ================================================================ momentos del host

func _launch(vel: Vector3) -> void:
	if _host:
		if current == 0 and not _applying and not _firing:
			# mi tiro (host): toma vuelo un instante con mi efecto de disparo, igual que el invitado
			if not _windup.is_empty():
				return
			Lan.send({"t": "windup", "ms": _now(), "v": [vel.x, vel.z], "cur": current, "fx": GameConfig.shot_fx})
			_windup_begin(vel, GameConfig.shot_fx, false)
			_windup["vel"] = vel
			return
		Lan.send({"t": "launch", "ms": _now(), "v": [vel.x, vel.z], "cur": current, "nn": _next_nid})
		_sent_moving = true
		super._launch(vel)
		return
	if _applying:
		super._launch(vel)   # tiro del host (o eco del mío, ya filtrado)
		return
	if _dice_rolling or not _windup.is_empty():
		return   # el host lo rechazaría y me quedaría esperando
	# tiro mío: se lo pido al host y mientras va y viene la tiradora toma vuelo (efecto de disparo);
	# sale disparada cuando la grabación del host llega al momento en que arrancó
	_own_shot = true
	_windup_begin(vel, GameConfig.shot_fx, true)
	Lan.send({"t": "shot", "v": [vel.x, vel.z], "fx": GameConfig.shot_fx})


# ---------------------------------------------------------------- efecto de disparo (toma de vuelo)
# Lo que tarda el tiro del invitado en ir al host y regresar (~0.15-0.4 s) no se ve como espera:
# la tiradora toma vuelo (ShotFX: Resortera por defecto) y sale cuando llega el eco del host.
# El host hace lo mismo con sus tiros (un instante fijo) para que los dos se sientan igual, y le
# avisa al invitado para que lo vea con el efecto que tenga equipado el host.

const HOST_WINDUP := 0.16      # lo que toma vuelo el tiro del host
const WINDUP_GIVEUP := 2.5     # si el host no lo hizo (se acabó el tiempo), se suelta sola
var _windup := {}
var _firing := false
var _rival_fx := "resortera"   # efecto de disparo del otro jugador (llega con sus tiros)


func _windup_begin(vel: Vector3, fx_id: String, lock_state: bool) -> void:
	_windup_end(false)
	var s := shooters[current]
	s.is_active_turn = false
	if lock_state:
		state = State.MOVING   # (invitado) ya no se apunta ni se usan Tazos mientras sale
	is_dragging = false
	aim_visual.clear_aim()
	if _guide:
		_guide.hide_guide()
	_clock_label.visible = false
	var k := clampf(vel.length() / (max_pull * force_multiplier), 0.2, 1.0)
	var fx := ShotFX.make(fx_id, self, s, vel, k)
	fx.begin()
	_windup = {"m": s, "dir": Vector3(vel.x, 0, vel.z).normalized(), "t": _now(), "fx": fx}


func _tick_windup() -> void:
	if _windup.is_empty():
		return
	var s: Marble = _windup["m"]
	var age := (_now() - float(_windup["t"])) / 1000.0
	if _host and _windup.has("vel"):
		if age >= HOST_WINDUP:
			var vel: Vector3 = _windup["vel"]
			_windup_end(true)
			if state == State.AIMING and current == 0:
				_firing = true
				_launch(vel)
				_firing = false
			return
	elif not is_instance_valid(s) or age > WINDUP_GIVEUP:
		_windup_end(false)
		return
	(_windup["fx"] as ShotFX).tick(age)


func _windup_end(release: bool) -> void:
	if _windup.is_empty():
		return
	var fx: ShotFX = _windup["fx"]
	_windup = {}
	if release:
		fx.release()
	else:
		fx.cancel()


## Host: el tiro del invitado sale ya (él ya tomó vuelo en su teléfono): aquí solo el estallido.
func _host_guest_release(vel: Vector3) -> void:
	var fx := ShotFX.make(_rival_fx, self, shooters[1], vel, 1.0)
	fx.release()


func _can_use_tazo(viewer: Marble) -> bool:
	return _windup.is_empty() and super._can_use_tazo(viewer)


func _unhandled_input(event: InputEvent) -> void:
	if not _windup.is_empty() and state != State.MOVING:
		return   # tomando vuelo: no se vuelve a apuntar
	super._unhandled_input(event)


func _pocket(m: Marble, pk: Vector2) -> void:
	if not _host or not m.has_meta("nid"):
		super._pocket(m, pk)
		return
	# el host decide el festejo (el que eligió quien la metió) y el otro teléfono pone el mismo
	var ms := _now()
	var v := m.linear_velocity
	_fest_out = ""
	super._pocket(m, pk)
	Lan.send({"t": "pocket", "ms": ms, "nid": int(m.get_meta("nid")), "pk": pockets.find(pk),
		"v": [v.x, v.z], "f": _fest_out})


var _fest_out := ""     # host: festejo que salió en el último hoyo
var _fest_in := ""      # invitado: festejo que mandó el host para este hoyo


func _festejo_kind(o: int) -> String:
	if not _host:
		return _fest_in
	_fest_out = super._festejo_kind(o)
	return _fest_out


## En línea cada quien trae su envase (va en el perfil; versiones viejas no lo mandan: refresco).
func _envase_for(i: int) -> String:
	var prof: Dictionary = Lan.me if i == 0 else Lan.friend
	return GameConfig.envase_valid(String(prof.get("envase", "refresco")))


## Cada quien con el festejo que escogió en Ajustes.
func _festejo_pref(o: int) -> String:
	var prof: Dictionary = Lan.me if o == 0 else Lan.friend
	return String(prof.get("festejo", "aleatorio"))


## AL AZAR de cada quien sale de sus propios festejos (versiones viejas no mandan la lista: todos).
func _festejo_owned(o: int, k: String) -> bool:
	var prof: Dictionary = Lan.me if o == 0 else Lan.friend
	if not prof.has("festejos"):
		return true
	return k in (prof["festejos"] as Array)


## Después de Terremoto o Dados el turno sigue sin pasar por _begin_turn: hay que avisar.
func _resolve_shot() -> void:
	var quake := _quake_turn
	super._resolve_shot()
	if _host and quake and state == State.AIMING:
		_send_turn("cont")


func _on_marble_impact(m: Marble, other: Node, contact_pos: Vector3, speed: float) -> void:
	super._on_marble_impact(m, other, contact_pos, speed)
	if not _host or state != State.MOVING:
		return
	if other is Marble:
		if m.get_instance_id() < other.get_instance_id():
			_hits.append([0, contact_pos.x, contact_pos.z, speed, int(m.get_meta("nid", -1)), int((other as Marble).get_meta("nid", -1))])
	else:
		_hits.append([1, contact_pos.x, contact_pos.z, speed, int(m.get_meta("nid", -1)), -1])


func _rattle_fx(m: Marble, pos: Vector3) -> void:
	super._rattle_fx(m, pos)
	if _host and state == State.MOVING:
		_hits.append([2, pos.x, pos.z, 0.0, int(m.get_meta("nid", -1)), -1])


func _flash_status(text: String, col: Color) -> void:
	super._flash_status(text, col)
	if _host and state != State.INTRO and not _applying:
		var sm := {"t": "status", "ms": _now(), "text": text, "col": col.to_html()}
		if not _status_fmt.is_empty():
			sm["tpl"] = _status_fmt[0]   # el invitado lo arma en su idioma (versiones viejas usan "text")
			sm["args"] = _status_fmt[1]
		Lan.send(sm)


func _respawn_shooter(p: int, xz: Vector2) -> void:
	super._respawn_shooter(p, xz)
	if _host:
		Lan.send({"t": "respawn", "ms": _now(), "slot": p, "x": xz.x, "z": xz.y})
	else:
		var m := shooters[p]
		m.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		m.set_deferred("freeze", true)


func _spawn_gold_at(spot: Vector2) -> void:
	super._spawn_gold_at(spot)
	if _host:
		Lan.send({"t": "gold", "ms": _now(), "nid": int(gold.get_meta("nid")), "x": spot.x, "z": spot.y})


func _begin_turn() -> void:
	_remote_aiming = false
	if _host:
		super._begin_turn()
		if current == 1:
			_shot_clock += HOST_GRACE + _rtt
		_send_turn("aim")
	elif _applying:
		super._begin_turn()
	# el invitado no empieza turnos por su cuenta: espera el del host


func _begin_ball_in_hand() -> void:
	if _host:
		super._begin_ball_in_hand()
		_send_turn("place")
	elif _applying:
		super._begin_ball_in_hand()


func _send_turn(kind: String) -> void:
	_send_snap()
	var pos := PackedFloat32Array()
	var own := PackedInt32Array()
	for m in _table_marbles():
		if m.has_meta("nid"):
			pos.append_array([float(m.get_meta("nid")), m.global_position.x, m.global_position.z])
			own.append_array([int(m.get_meta("nid")), int(ball_owner.get(m.get_instance_id(), -2)), _kind(m)])
	Lan.send({"t": "turn", "ms": _now(), "k": kind, "cur": current, "sc": scores,
		"sp": _shooter_pocketed, "pos": pos, "own": own, "nn": _next_nid,
		"tu": _tazo_used, "tid": _used_tazo_id, "brn": _burners_lit(),
		"clk": _clk_target if kind != "cont" else (_clock_hand.rotation.y if _clock_hand and is_instance_valid(_clock_hand) else 0.0),
		"adr": [shooters[0].adrenaline, shooters[1].adrenaline],
		# lo que dura más de un tiro (Rayo, Bombocha, Fantasma): así los dos teléfonos dejan usar lo mismo
		"fl": [_tazo_flags(shooters[0]), _tazo_flags(shooters[1])],
		# reloj que debe ver el invitado (sin el extra que le da el host por la red)
		"sk": _shot_clock - ((HOST_GRACE + _rtt) if current == 1 and kind == "aim" else 0.0)})


func _tazo_flags(m: Marble) -> Array:
	return [m.has_lightning, m.lightning_turns_left, m.bombocha_turns_left, m.ghost_active]


func _set_tazo_flags(m: Marble, f: Variant) -> void:
	if not (f is Array) or (f as Array).size() < 4 or not is_instance_valid(m):
		return
	var hl := bool(f[0])
	if hl and not m.has_lightning:
		m.grant_lightning()
	m.has_lightning = hl
	m.lightning_turns_left = int(f[1])
	var bt := int(f[2])
	if bt > 0 and m.bombocha_turns_left <= 0:
		m.grant_bombocha()
	elif bt <= 0 and m.bombocha_turns_left > 0:
		m.bombocha_turns_left = 0
		m._size_mult = 1.0
		m._update_mass_and_radius()
		m._update_visual_state(true)
	m.bombocha_turns_left = bt
	if bool(f[3]) != m.ghost_active:
		m.set_ghost(bool(f[3]))
	m._update_visual_state(false)


## 0 tiradora, 1 canica, 2 dorada, 3 clon
func _kind(m: Marble) -> int:
	if m == shooters[0] or m == shooters[1]:
		return 0
	if m == gold:
		return 2
	if _clones.has(m):
		return 3
	return 1


## Invitado: bola en mano. La acomoda ya en su pantalla y le pide al host que la ponga ahí.
func _shooters_place(xz: Vector2) -> void:
	if _host or _applying:
		super._shooters_place(xz)
		return
	var s := shooters[current]
	s.global_position = Vector3(xz.x, R, xz.y)
	_status.visible = false
	_show_place_hint(false)
	Lan.send({"t": "place", "x": xz.x, "z": xz.y})


func _finish(winner: int) -> void:
	if _host:
		_finish_msg = {"t": "finish", "ms": _now(), "w": winner, "sc": scores}
		Lan.send(_finish_msg)
	elif not _applying:
		return
	state = State.GAME_OVER
	_cone_result(winner)
	_k4_on_finish.call_deferred()
	Lan.clear_return()   # ya terminó: no hay a qué volver
	aim_visual.clear_aim()
	_status.visible = false
	_clock_label.visible = false
	var place := 1 if winner == 0 else 2
	# partida amistosa: solo canicas (sin monedas, puntos ni bolsa, para que no se regalen)
	var reward := GameConfig.match_canicas(place)
	GameConfig.add_won_marbles(reward)
	var rows: Array = [["canica", "+%d" % reward, tr("CANICAS · TIENES %d") % GameConfig.marbles_bank, UiKit.CREAM]]
	_double_amt = reward
	Ads.match_ended()
	if Lan.quick:
		# en línea sí cuenta para el aura (la racha de victorias)
		_aura_before = GameConfig.note_aura(winner == 0)
		GameConfig.mission_add("jugar")
		if winner == 0:
			GameConfig.mission_add("ganar")
		GameConfig.mission_add("meter", scores[0])
		GameConfig.save_economy()
		rows.append(_aura_row())
		rows.append(["trofeo", "EN LÍNEA", "PRONTO CONTARÁ PARA TU ARENA", UiKit.GREY])
	else:
		rows.append(["trofeo", "AMISTOSA", "NO CUENTA PARA TU ARENA", UiKit.GREY])
	winner_label.text = "¡GANASTE!" if winner == 0 else "¡PERDISTE!"
	winner_label.add_theme_color_override("font_color", UiKit.YELLOW if winner == 0 else UiKit.CORAL)
	economy_label.visible = false
	_result_won = winner == 0
	_build_result(rows)
	_modals_on_top()
	game_over_modal.visible = true
	_pop_result()
	_update_hud()
	if Lan.quick:
		_aura_callout.call_deferred()


# ================================================================ revancha y salidas

func _on_rematch() -> void:
	if _rematch[0]:
		return
	_rematch[0] = true
	Lan.send({"t": "rematch"})
	modal_restart_button.text = "ESPERANDO..."
	modal_restart_button.disabled = true
	_check_rematch()


func _check_rematch() -> void:
	if _host and _rematch[0] and _rematch[1]:
		start_round()


func _on_net_failed(reason: String) -> void:
	if reason in ["salio", "no_conecta"]:
		_friend_gone("TU AMIGO SE DESCONECTÓ")


func _friend_gone(text: String) -> void:
	if _overlay and is_instance_valid(_overlay):
		return
	if state == State.GAME_OVER and game_over_modal.visible:
		# ya hay resultado: no se tapa; solo ya no hay revancha
		_show_wait(false)
		modal_restart_button.text = tr("%s SE FUE") % _name(1).left(10)
		modal_restart_button.disabled = true
		_gone = true
		return
	if _cover and is_instance_valid(_cover):
		_cover.get_parent().queue_free()   # que se vea el aviso aunque la mesa no haya llegado
		_cover = null
	state = State.GAME_OVER
	is_dragging = false
	if _stick:
		_stick.stop()
	aim_visual.clear_aim()
	_status.visible = false
	game_over_modal.visible = false
	pause_modal.visible = false
	_overlay = ColorRect.new()
	(_overlay as ColorRect).color = Color(UiKit.NAVY, 0.85)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.z_index = 60
	hud.add_child(_overlay)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.custom_minimum_size.x = 560
	v.add_theme_constant_override("separation", 24)
	_overlay.add_child(v)
	var l := UiKit.label(text, 40, UiKit.CORAL, 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var b := UiKit.button("SALIR", UiKit.YELLOW, 32, 92)
	b.pressed.connect(func() -> void:
		Lan.stop()
		super._on_menu_pressed())
	v.add_child(b)


func _hide_overlay() -> void:
	if _overlay and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null


# ================================================================ mensajes

func _on_msg(msg: Dictionary) -> void:
	_last_rx = _now()
	var t := String(msg.get("t", ""))
	if msg.has("ms") and not _host:
		_offset = maxf(_offset, float(msg["ms"]) - _now())
	match t:
		"hb":
			Lan.send({"t": "hbr", "e": msg.get("p", 0.0)}, false)
			return
		"hbr":
			var rtt := (_now() - float(msg.get("e", _now()))) / 1000.0
			if rtt >= 0.0 and rtt < 3.0:
				_rtt = lerpf(_rtt, rtt, 0.2)
			return
		"away":
			_away = true
			return
		"back":
			_away = false
			return
		"left":
			_left = true
			return
		"emote":
			_remote_emote(String(msg.get("id", "")))
			return
		"tomate":
			if shooters.size() >= 2:
				super._throw_tomato(1)
			return
		"bye":
			_friend_gone("TU AMIGO SALIÓ DE LA PARTIDA")
		"rematch":
			_rematch[1] = true
			if not _rematch[0]:
				# el botón cambia para que se note que el amigo ya quiere otra
				modal_restart_button.text = "¡ACEPTAR REVANCHA!"
				modal_restart_button.pivot_offset = modal_restart_button.size * 0.5
				var tw := modal_restart_button.create_tween().set_loops(3)
				tw.tween_property(modal_restart_button, "scale", Vector2.ONE * 1.06, 0.18)
				tw.tween_property(modal_restart_button, "scale", Vector2.ONE, 0.18)
			_check_rematch()
		"aim":
			if state == State.AIMING and not _is_local(current):
				var d: Array = msg.get("d", [0, 0])
				_ra_dir = Vector2(float(d[0]), float(d[1])).normalized()
				_ra_s = clampf(float(msg.get("s", 0)), 0.0, 1.0)
				if not _remote_aiming:
					_ra_cur = _ra_dir   # empieza donde apunta (sin barrer desde la mira anterior)
				_remote_aiming = true
		"drag":
			_show_remote_drag(Vector2(float(msg.get("x", 0)), float(msg.get("z", 0))))
		"aim_off":
			_remote_aiming = false
			if state == State.AIMING and not _is_local(current):
				shooters[current].clear_aim_charge()
				if _guide:
					_guide.hide_guide()
		_:
			if _host:
				_host_msg(t, msg)
			else:
				_guest_msg(t, msg)


func _host_msg(t: String, msg: Dictionary) -> void:
	match t:
		"curve":
			# Chanfle del invitado: ya viene en el mundo (derecha de SU pantalla)
			if state == State.MOVING and current == 1 and _chanfle_on:
				var cv: Array = msg.get("v", [0, 0])
				_curve_vec = Vector2(float(cv[0]), float(cv[1]))
		"tazo":
			_host_remote_tazo(msg)
		"hoyo":
			if state == State.AIMING and current == 1 and _trap_pocket_idx < 0:
				_applying = true
				_place_hole_at(Vector2(float(msg.get("x", 0.0)), float(msg.get("z", 0.0))))
				_applying = false
				_status.visible = false
		"relevo":
			var b: Marble = _by_nid(int(msg.get("nid", -1)))
			if state == State.AIMING and current == 1 and b and is_instance_valid(b) and int(ball_owner.get(b.get_instance_id(), -2)) == 1:
				_applying = true
				_swap_with(shooters[1], b)
				_applying = false
				_status.visible = false
		"brake":
			if state == State.MOVING and current == 1 and shooters[1].use_hand_brake():
				_brake_fx(shooters[1])
				Lan.send({"t": "brake", "ms": _now()})
		"need":
			# el amigo volvió a abrir la mesa (salió al menú o se le cerró la app)
			_left = false
			if shooters.size() == 2:
				_send_setup(true)
				_resync()
		"ready":
			if not _peer_ready:
				_peer_ready = true
				if shooters.is_empty():
					start_round()
		"shot":
			if state != State.AIMING or current != 1 or game_over_modal.visible or _dice_rolling:
				return
			var v: Array = msg.get("v", [0, 0])
			var vel := Vector3(float(v[0]), 0, float(v[1]))
			# nunca más fuerte de lo que se puede jalar
			vel = vel.limit_length(max_pull * force_multiplier * 1.05)
			if vel.length() < 0.5:
				return
			_rival_fx = String(msg.get("fx", "resortera"))
			_host_guest_release(vel)
			_launch(vel)
		"place":
			if state != State.PLACING or current != 1:
				return
			var xz := Vector2(float(msg.get("x", 0)), float(msg.get("z", 0)))
			if not _spot_ok(xz, arena.half_width - 0.8, arena.half_length - 0.8, shooters[current]):
				_send_turn("place")   # no cabe: que lo vuelva a intentar
				return
			state = State.INTRO
			_show_place_hint(false)
			_shooters_place.call_deferred(xz)


func _guest_msg(t: String, msg: Dictionary) -> void:
	match t:
		"setup":
			_hide_overlay()
			_build_from_setup(msg)
		"dice":
			_dice_frames.append([float(msg.get("ms", 0)), msg.get("d", PackedFloat32Array())])
		"snap":
			_track_jitter(float(msg.get("ms", 0)))
			_snaps.append([float(msg.get("ms", 0)), msg.get("d", PackedFloat32Array()), msg.get("ck", null)])
			_newest_ms = maxf(_newest_ms, float(msg.get("ms", 0)))
			var h: Array = msg.get("h", [])
			if not h.is_empty():
				_queue({"t": "hits", "ms": float(msg.get("ms", 0)), "h": h})
		_:
			if msg.has("ms"):
				_queue(msg)


func _queue(msg: Dictionary) -> void:
	# llegan en orden casi siempre; las fotos sin confirmar pueden adelantarse a un momento
	var ms := float(msg.get("ms", 0))
	var i := _events.size()
	while i > 0 and float(_events[i - 1].get("ms", 0)) > ms:
		i -= 1
	_events.insert(i, msg)


## Invitado: aplica los momentos cuya hora ya pasó y acomoda las canicas entre dos fotos.
func _guest_tick() -> void:
	# nada simula física en el invitado (algunas animaciones del juego las descongelan al final)
	for m in _table_marbles():
		if not m.freeze:
			m.freeze = true
	if _offset == -INF:
		return
	if _render_delay < 0.0:
		_render_delay = Lan.render_delay()
	# el atraso se acerca a lo que pide la conexión sin brincos (máx. 40 ms por segundo)
	var want := clampf(28.0 + _jit * 1.4, DELAY_MIN, DELAY_MAX)
	# tiempo REAL (no el del juego): el hit-stop y la cámara lenta del host ya vienen en sus fotos;
	# si el reloj del invitado también se frenaba, el congelón salía doble y luego se atrasaba
	var now_us := Time.get_ticks_usec()
	var dt := 16.7 if _tick_us == 0 else clampf((now_us - _tick_us) / 1000.0, 0.0, 100.0)
	_tick_us = now_us
	_render_delay = move_toward(_render_delay, want, dt * 0.04)
	var rt := _play_clock(dt)
	_tick_dice_frames(rt)
	while not _events.is_empty() and float(_events[0].get("ms", 0)) <= rt:
		_apply(_events.pop_front())
	while _snaps.size() >= 2 and float(_snaps[1][0]) <= rt:
		_snaps.pop_front()
	if _snaps.is_empty():
		return
	var a: Array = _snaps[0]
	if _snaps.size() >= 2 and float(a[0]) <= rt:
		var b: Array = _snaps[1]
		var k := clampf((rt - float(a[0])) / maxf(1.0, float(b[0]) - float(a[0])), 0.0, 1.0)
		_apply_snap(a[1], b[1], k)
		if a[2] != null and b[2] != null and _clock_hand and is_instance_valid(_clock_hand):
			_clock_hand.rotation.y = lerp_angle(float(a[2]), float(b[2]), k)
	elif float(a[0]) <= rt:
		_apply_snap(a[1], a[1], 0.0)


## Reloj de reproducción del invitado. Va _render_delay atrás del host (colchón para lo que tiembla la
## red), pero no a brincos: si se está quedando sin fotos va más lento (hasta 0.55x, como cámara
## lenta cortita) y cuando le sobran se pone al día un poco más rápido. Así un atorón del internet
## no congela la mesa.
func _play_clock(dt: float) -> float:
	var target := _now() + _offset - _render_delay
	if _play_t < 0.0 or absf(target - _play_t) > 1500.0:
		_play_t = target   # arranque, o volvió de segundo plano: sin cámara lenta de varios segundos
		play_rate = 1.0
		return _play_t
	var rate := clampf(1.0 + (target - _play_t) / 250.0, 0.85, 1.2)
	# solo a media tirada del host (cuando sí llegan fotos seguido): apuntando no llega nada y no
	# hay que frenar
	if _newest_ms > 0.0 and state == State.MOVING and _windup.is_empty() and _newest_ms > _now() + _offset - 1500.0:
		var buf := _newest_ms - _play_t
		var low := maxf(_render_delay * 0.5, 20.0)
		if buf < low:
			rate = minf(rate, lerpf(0.55, 1.0, clampf(buf / low, 0.0, 1.0)))
	play_rate = rate
	_play_t += dt * rate
	return _play_t


## Qué tan tarde llegó esta foto comparada con la que llegó más rápido: si la red tiembla se dibuja
## más atrás (para no trabarse), y si está estable se dibuja casi al día (el tiro del invitado
## se ve salir antes).
func _track_jitter(ms: float) -> void:
	if _offset == -INF:
		return
	var late := maxf(0.0, _now() + _offset - ms)
	_jit = lerpf(_jit, late, 0.5 if late > _jit else 0.012)


func _apply_snap(da: PackedFloat32Array, db: PackedFloat32Array, k: float) -> void:
	var next := {}
	for i in range(0, db.size() - 4, 5):
		next[int(db[i])] = i
	for i in range(0, da.size() - 4, 5):
		var m: Marble = _by_nid(int(da[i]))
		if m == null or not is_instance_valid(m) or not _on_table(m):
			continue
		var p := Vector2(da[i + 1], da[i + 2])
		var v := Vector2(da[i + 3], da[i + 4])
		if next.has(int(da[i])):
			var j: int = next[int(da[i])]
			var pb := Vector2(db[j + 1], db[j + 2])
			if p.distance_to(pb) > 2.5:
				# brincó (portal, trueque): sin deslizarla por en medio de la mesa
				if k >= 0.5:
					p = pb
					v = Vector2(db[j + 3], db[j + 4])
			else:
				p = p.lerp(pb, k)
				v = v.lerp(Vector2(db[j + 3], db[j + 4]), k)
		if not m.freeze:
			m.freeze = true
		m.global_position = Vector3(p.x, _tilt_follow_y(m, p), p.y)
		m.net_vel = Vector3(v.x, 0, v.y)


## Mesa Chueca: el espejo no simula física, así que su altura sigue al tapete inclinado aquí.
## Altura absoluta (con la mesa derecha da 0, como siempre en el invitado): sumar diferencias se
## desfasaba porque la física del cuerpo congelado regresa la altura con un cuadro de retraso.
func _tilt_follow_y(_m: Marble, xz: Vector2) -> float:
	return Arena.tilt_height(xz)


func _on_tilt_moved() -> void:
	if _host:
		return
	for m in _table_marbles():
		if is_instance_valid(m) and _on_table(m):
			var xz := Vector2(m.global_position.x, m.global_position.z)
			m.global_position.y = _tilt_follow_y(m, xz)


func _on_table(m: Marble) -> bool:
	if m.is_eliminated:
		return false
	return m == shooters[0] or m == shooters[1] or balls.has(m)


func _apply(msg: Dictionary) -> void:
	_applying = true
	match String(msg.get("t", "")):
		"launch":
			var cur := 1 - int(msg.get("cur", 0))
			if cur == 0 and _own_shot:
				# mi tiro llegó al host: ahora sí sale (fx, clones de Tazos, todo al mismo tiempo que allá)
				_own_shot = false
				_windup_end(true)
				_next_nid = int(msg.get("nn", _next_nid))
				var v0: Array = msg.get("v", [0, 0])
				_launch(Vector3(float(v0[0]), 0, float(v0[1])))
			else:
				_own_shot = false
				_windup_end(true)   # el host terminó de tomar vuelo
				current = cur
				_next_nid = int(msg.get("nn", _next_nid))
				var v: Array = msg.get("v", [0, 0])
				_launch(Vector3(float(v[0]), 0, float(v[1])))
		"windup":
			# el host toma vuelo con su efecto de disparo
			var wc := 1 - int(msg.get("cur", 0))
			if wc == current and state == State.AIMING:
				var wv: Array = msg.get("v", [0, 0])
				_rival_fx = String(msg.get("fx", "resortera"))
				_windup_begin(Vector3(float(wv[0]), 0, float(wv[1])), _rival_fx, false)
		"pocket":
			var m: Marble = _by_nid(int(msg.get("nid", -1)))
			var pi := int(msg.get("pk", -1))
			if m and is_instance_valid(m) and _on_table(m) and pi >= 0 and pi < pockets.size():
				var v: Array = msg.get("v", [0, 0])
				m.net_vel = Vector3(float(v[0]), 0, float(v[1]))
				_fest_in = String(msg.get("f", ""))
				_pocket(m, pockets[pi])
		"hits":
			for h: Array in msg.get("h", []):
				_hit_fx(h)
		"status":
			var stxt := String(msg.get("text", ""))
			if msg.has("tpl") and msg.get("args") is Array:
				stxt = tr(String(msg["tpl"])) % (msg["args"] as Array)
			super._flash_status(stxt, Color.html(String(msg.get("col", "ffffff"))))
		"stun":
			_rayo_stun(1 - int(msg.get("q", 0)))
		"rbolt":
			var rb: Marble = _by_nid(int(msg.get("nid", -1)))
			if rb and is_instance_valid(rb):
				super._rayo_hit_fx(rb)
		"respawn":
			_respawn_shooter(1 - int(msg.get("slot", 0)), Vector2(float(msg.get("x", 0)), float(msg.get("z", 0))))
		"gold":
			_next_nid = int(msg.get("nid", _next_nid))
			_spawn_gold_at(Vector2(float(msg.get("x", 0)), float(msg.get("z", 0))))
		"turn":
			_apply_turn(msg)
		"tazo":
			_next_nid = int(msg.get("nn", _next_nid))
			seed(int(msg.get("seed", 0)))
			_activate_tazo(shooters[current], String(msg.get("id", "")))
			randomize()
		"relevo":
			var b: Marble = _by_nid(int(msg.get("nid", -1)))
			if b and is_instance_valid(b):
				_swap_with(shooters[current], b)
				_status.visible = false
		"k4":
			_guest_k4(msg)
		"hoyo":
			if _trap_pocket_idx < 0:
				_applying = true
				_place_hole_at(Vector2(float(msg.get("x", 0.0)), float(msg.get("z", 0.0))))
				_applying = false
				_status.visible = false
		"brake":
			if _own_brake:
				_own_brake = false   # el mío: ya lo vi
			else:
				shooters[current].use_hand_brake()
				_brake_fx(shooters[current])
		"onda":
			var c: Array = msg.get("c", [0, 0, 0])
			var oc := Vector3(float(c[0]), float(c[1]), float(c[2]))
			if bool(msg.get("k", false)):
				_bomb_boom(oc, float(msg.get("r", 5.0)), String(msg.get("w", "¡BUM!")))   # Bomba de Tiempo
			else:
				_trigger_onda(oc, float(msg.get("r", 5.0)), String(msg.get("w", "¡ONDA!")))
		"trueque":
			var a: Marble = _by_nid(int(msg.get("a", -1)))
			var b2: Marble = _by_nid(int(msg.get("b", -1)))
			if a and b2 and is_instance_valid(a) and is_instance_valid(b2):
				_do_trueque(a, b2)
		"convert":
			var cb: Marble = _by_nid(int(msg.get("nid", -1)))
			if cb and is_instance_valid(cb) and not cb.is_eliminated:
				_convert_ball(cb, 1 - int(msg.get("o", 0)))
		"endfx":
			_end_shot_effects(1 - int(msg.get("p", 0)))
		"pockets":
			var arr: Array[Vector2] = []
			var pk: Array = msg.get("pk", [])
			for i in range(0, pk.size() - 1, 2):
				arr.append(Vector2(float(pk[i]), float(pk[i + 1])))
			if not arr.is_empty():
				_set_pockets_to(arr, true)
		"glue":
			var gb: Marble = _by_nid(int(msg.get("nid", -1)))
			if gb and is_instance_valid(gb):
				_apply_glue(gb)
		"fly":
			var fb: Marble = _by_nid(int(msg.get("nid", -1)))
			if fb and is_instance_valid(fb):
				_set_fly(fb)
		"fly_off":
			_shoo_fly()
		"tremor":
			_tremor_fx()
		"wev":
			_world_event(String(msg.get("id", "")), int(msg.get("s", 0)))
		"diab":
			_diablito_fx(float(msg.get("z", 0.0)), float(msg.get("d", 1.0)))
		"meteor":
			_meteor_fx(Vector2(float(msg.get("x", 0.0)), float(msg.get("z", 0.0))))
		"slap":
			_tentacle_slap_fx(int(msg.get("i", -1)), Vector2(float(msg.get("x", 0.0)), float(msg.get("z", 0.0))))
		"ruleta":
			_ruleta_fx(String(msg.get("k", "rojo")), Vector2(float(msg.get("x", 0.0)), float(msg.get("z", 0.0))))
		"moving":
			_dice_rolling = false
			if state != State.MOVING:
				state = State.MOVING
				is_dragging = false
				shot_cancelled = true
				aim_visual.clear_aim()
				_relevo_picking = false
				_hole_picking = false
		"dice_end":
			_guest_dice_end(int(msg.get("secs", 1)))
		"coin":
			_guest_coin(int(msg.get("sd", 0)))
		"burn":
			var bm: Marble = _by_nid(int(msg.get("nid", -1)))
			if bm and is_instance_valid(bm):
				_burn_marble(bm)
		"brk":
			for info: Dictionary in _breakables.values():
				var body: Node3D = info["node"]
				if is_instance_valid(body) and int(body.get_meta("bid", -1)) == int(msg.get("bid", -2)):
					super._on_prop_hit(shooters[current], body, body.global_position, 10.0)
					break
		"sph":
			var a2: Marble = _by_nid(int(msg.get("a", -1)))
			var b3: Marble = _by_nid(int(msg.get("b", -1)))
			if a2 and b3 and is_instance_valid(a2) and is_instance_valid(b3):
				_special_hit(a2, b3, float(msg.get("s", 0.0)))
		"bomb":
			var bb: Marble = _by_nid(int(msg.get("nid", -1)))
			if bb and is_instance_valid(bb):
				_explode_bomb(bb)
		"pinata":
			var pm: Marble = _by_nid(int(msg.get("nid", -1)))
			if pm and is_instance_valid(pm):
				_next_nid = int(msg.get("nn", _next_nid))
				_burst_pinata(pm)
		"slip_off":
			_clear_slip()
		"sync":
			_sync_positions(msg.get("pos", PackedFloat32Array()))
		"finish":
			var sc: Array = msg.get("sc", [0, 0])
			scores = [int(sc[1]), int(sc[0])]
			_finish(1 - int(msg.get("w", 0)))
	_applying = false


func _apply_turn(msg: Dictionary) -> void:
	_windup_end(false)   # el host no hizo mi tiro (se acabó el tiempo): la resortera se suelta
	_snaps.clear()
	var pos: PackedFloat32Array = msg.get("pos", PackedFloat32Array())
	last_turn_jump = 0.0
	for i in range(0, pos.size() - 2, 3):
		var m: Marble = _by_nid(int(pos[i]))
		if m and is_instance_valid(m) and not m.is_eliminated:
			var jump := Vector2(m.global_position.x, m.global_position.z).distance_to(Vector2(pos[i + 1], pos[i + 2]))
			last_turn_jump = maxf(last_turn_jump, jump)
			if jump > 1.0 and (m == shooters[0] or m == shooters[1]):
				# bola en mano del amigo: aparece con el mismo "pop" que al acomodarla
				m.visual.scale = Vector3.ONE * 0.4
				m.create_tween().tween_property(m.visual, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			m.freeze = true
			m.global_position = Vector3(pos[i + 1], _tilt_follow_y(m, Vector2(pos[i + 1], pos[i + 2])), pos[i + 2])
			m.net_vel = Vector3.ZERO
	_reconcile(msg.get("own", PackedInt32Array()), pos)
	_next_nid = int(msg.get("nn", _next_nid))
	var fl: Array = msg.get("fl", [])
	if fl.size() == 2:
		_set_tazo_flags(shooters[0], fl[1])
		_set_tazo_flags(shooters[1], fl[0])
	var adr: Array = msg.get("adr", [])
	if adr.size() == 2:
		shooters[0].adrenaline = int(adr[1])
		shooters[1].adrenaline = int(adr[0])
	var sc: Array = msg.get("sc", [0, 0])
	scores = [int(sc[1]), int(sc[0])]
	var sp: Array = msg.get("sp", [false, false])
	_shooter_pocketed = [bool(sp[1]), bool(sp[0])]
	current = 1 - int(msg.get("cur", 0))
	_own_shot = false
	_own_brake = false
	_dice_rolling = false
	_show_place_hint(false)
	_brn_in = msg.get("brn", [])
	_clk_in = float(msg.get("clk", 0.0))
	var kind := String(msg.get("k", "aim"))
	_quake_turn = false   # el Terremoto/Explota lo resuelve el host
	if kind == "cont":
		# sigue el mismo turno (como en el juego normal tras Terremoto o Dados: sin _begin_turn)
		if _clock_hand and is_instance_valid(_clock_hand):
			_clock_hand.rotation.y = _clk_in
		_stove_new_turn()   # mismas hornillas que el host (al volver a la mesa venían apagadas)
		state = State.AIMING
		_shot_clock = SHOT_CLOCK_SEC
		is_dragging = false
		aim_visual.clear_aim()
		for i in range(2):
			shooters[i].is_active_turn = (i == current)
	elif kind == "place":
		_begin_ball_in_hand()
	else:
		_status.visible = false   # quita "BOLA EN MANO..." si el amigo ya acomodó
		_begin_turn()
	# tras Terremoto o Dados el turno sigue, pero el Tazo ya se usó
	_tazo_used = bool(msg.get("tu", false))
	_used_tazo_id = String(msg.get("tid", ""))
	if msg.has("sk") and kind != "place":
		_shot_clock = clampf(float(msg["sk"]), 0.5, SHOT_CLOCK_SEC)
	_update_hud()


## Invitado: chispas y sonidos de los choques que vio el host.
func _hit_fx(h: Array) -> void:
	var pos := Vector3(float(h[1]), R, float(h[2]))
	var speed := float(h[3])
	var a: Marble = _by_nid(int(h[4]))
	if int(h[0]) == 2:
		if a and is_instance_valid(a):
			_rattle_fx(a, pos)
	elif int(h[0]) == 0:
		var b: Marble = _by_nid(int(h[5]))
		var inten := clampf(speed / 20.0, 0.1, 1.0)
		juice.play_combo_clack(inten, _shot_hits)
		_shot_hits += 1
		_hit_dust(pos, clampf(speed / 22.0, 0.1, 1.0), a, b)
		if speed > 9.0:
			for m in [a, b]:
				if m and is_instance_valid(m):
					(m as Marble).play_elastic_squash(clampf(speed / 24.0, 0.3, 1.0))
		# lo mismo que ve el host: destello, sacudida y el "x3, x5…" de los choques en cadena
		# (sin hit-stop: aquí el tiempo lo manda el host y frenarlo descuadraría las fotos)
		if speed > 13.0:
			for m in [a, b]:
				if m and is_instance_valid(m):
					(m as Marble).hit_flash_white(0.08 if speed > 24.0 else 0.05)
			juice.haptic(45 if speed > 24.0 else 22)
			if speed > 24.0:
				camera_rig.shake_tier(CameraRig.ShakeTier.MEDIUM, Vector3.ZERO)
				camera_rig.add_trauma(0.32, 0.8, Vector3.ZERO)
			else:
				camera_rig.add_trauma(clampf(speed / 60.0, 0.1, 0.25), 0.0, Vector3.ZERO)
		if _shot_hits >= 3 and _shot_hits % 2 == 1:
			juice.spawn_onomatopoeia(camera.unproject_position(pos + Vector3(0, 1.0, 0)), "x%d" % _shot_hits, UiKit.YELLOW)
	else:
		juice.play_bounce_sfx(clampf(speed / 20.0, 0.1, 0.8), 0.9)
		arena.hit_rail(pos, speed / 30.0)
		if speed > 18.0:
			juice.haptic(18)
			camera_rig.shake_tier(CameraRig.ShakeTier.SMALL, Vector3.ZERO)
		elif speed > 12.0:
			camera_rig.add_trauma(0.08, 0.0, Vector3.ZERO)


# ================================================================ Tazos

## Tazo usado en ESTE teléfono: se activa aquí con una semilla y se le manda al otro.
## Cuando llega del otro (_applying), se corre igual con su semilla.
func _activate_tazo(m: Marble, id: String) -> bool:
	if _applying:
		# ya lo validó el teléfono de quien lo usó: aquí no se rechaza por la Adrenalina (la copia
		# de este lado puede ir un poquito atrás) ni se queda sin animación
		m.adrenaline = maxi(m.adrenaline, m.tazo_cost(id))
		var ok := super._activate_tazo(m, id)
		if not ok:
			push_warning("Tazo del amigo no se pudo activar aquí: %s" % id)
		return ok
	if not _is_local(m.player_id):
		return false
	var sd := randi()
	var nn := _next_nid
	seed(sd)
	var ok := super._activate_tazo(m, id)
	randomize()
	if ok:
		Lan.send({"t": "tazo", "ms": _now(), "id": id, "seed": sd, "nn": nn})
		_after_tazo()
	return ok


## Host: el amigo usó un Tazo en su teléfono. Se revisa que se pueda y se corre igual.
func _host_remote_tazo(msg: Dictionary) -> void:
	var id := String(msg.get("id", ""))
	var s := shooters[1]
	if state != State.AIMING or current != 1 or _tazo_used or not s.deck.has(id):
		_send_turn("aim")   # no se pudo: que su teléfono regrese a como estaba
		return
	if int(msg.get("nn", _next_nid)) != _next_nid:
		push_warning("NetBilliard: cuenta de canicas distinta (%d vs %d)" % [int(msg.get("nn", 0)), _next_nid])
	_applying = true
	seed(int(msg.get("seed", 0)))
	var ok := super._activate_tazo(s, id)
	randomize()
	_applying = false
	if not ok:
		_send_turn("aim")
		return
	_after_tazo()


## Host: un rato después de un Tazo (cuando ya acomodó todo), manda dónde quedó cada canica
## por si algo salió distinto en el otro teléfono.
func _after_tazo() -> void:
	if not _host:
		return
	await get_tree().create_timer(2.4).timeout
	if state != State.AIMING or not is_inside_tree():
		return
	var pos := PackedFloat32Array()
	for m in _table_marbles():
		if m.has_meta("nid"):
			pos.append_array([float(m.get_meta("nid")), m.global_position.x, m.global_position.z])
	Lan.send({"t": "sync", "ms": _now(), "pos": pos})


func _sync_positions(pos: PackedFloat32Array) -> void:
	for i in range(0, pos.size() - 2, 3):
		var m: Marble = _by_nid(int(pos[i]))
		if m and is_instance_valid(m) and not m.is_eliminated:
			var to := Vector3(pos[i + 1], m.global_position.y, pos[i + 2])
			if m.global_position.distance_to(to) > 0.05:
				m.create_tween().tween_property(m, "global_position", to, 0.2)


## Hoyo Portátil: el que lo pone lo pone aquí y le avisa al otro (en coordenadas de la mesa).
func _place_hole_at(c: Vector2) -> void:
	super._place_hole_at(c)
	if not _applying:
		Lan.send({"t": "hoyo", "ms": _now(), "x": c.x, "z": c.y})


## CAUGHT IN 4K: el host decide qué tiro fue épico y le avisa al invitado, que arma el clip con lo
## que él mismo grabó (sus canicas, como las vio).
var _k4_guest_on := false


func _k4_eval(p: int, own_in: int, shooter_in: bool) -> void:
	var before := _k4_clip
	super._k4_eval(p, own_in, shooter_in)
	if _host and not _k4_clip.is_empty() and not is_same(_k4_clip, before):
		Lan.send({"t": "k4", "ms": _now(), "kind": String(_k4_clip["kind"]), "score": int(_k4_clip["score"])})


func _guest_k4(msg: Dictionary) -> void:
	if _k4_frames.size() < 20:
		return
	var score := int(msg.get("score", 0))
	_k4_clip = {"frames": _k4_frames, "src": _k4_src, "kind": String(msg.get("kind", "epico")), "score": score}
	if _k4_best.is_empty() or score >= int(_k4_best.get("score", 0)):
		_k4_best = _k4_clip


## Relevo: el que escoge su canica la cambia aquí y le avisa al otro.
func _swap_with(sm: Marble, b: Marble) -> void:
	super._swap_with(sm, b)
	if not _applying and b.has_meta("nid"):
		Lan.send({"t": "relevo", "ms": _now(), "nid": int(b.get_meta("nid"))})


func _try_hand_brake() -> bool:
	if _host:
		var ok := super._try_hand_brake()
		if ok:
			Lan.send({"t": "brake", "ms": _now()})
		return ok
	# invitado: se ve el freno ya; el host lo aplica de verdad (y su eco no se repite)
	var sm := shooters[current]
	if not sm.brake_armed:
		return false
	sm.brake_armed = false
	_brake_fx(sm)
	_own_brake = true
	Lan.send({"t": "brake"})
	return true


var _own_brake := false


func _trigger_onda(center: Vector3, radius: float = 5.0, word: String = "¡ONDA!") -> void:
	super._trigger_onda(center, radius, word)
	if _host and not _mute_onda:   # la de la bomba ya va en su propio momento
		Lan.send({"t": "onda", "ms": _now(), "c": [center.x, center.y, center.z], "r": radius, "w": word, "k": _mute_onda_ring})


func _do_trueque(a: Marble, b: Marble) -> void:
	super._do_trueque(a, b)
	if _host:
		Lan.send({"t": "trueque", "ms": _now(), "a": int(a.get_meta("nid", -1)), "b": int(b.get_meta("nid", -1))})


func _convert_ball(b: Marble, o: int) -> void:
	super._convert_ball(b, o)
	if _host:
		Lan.send({"t": "convert", "ms": _now(), "nid": int(b.get_meta("nid", -1)), "o": o})


func _end_shot_effects(p: int) -> void:
	super._end_shot_effects(p)
	if _host:
		Lan.send({"t": "endfx", "ms": _now(), "p": p})


# ---------------------------------------------------------------- dados

## Los dados ruedan con física de verdad en el host; el invitado ve copias que lo siguen.
func _roll_dice() -> void:
	if _host:
		_dice_sent_end = false
		var before := get_children()
		super._roll_dice()   # sigue solo (espera a que paren)
		_dice_nodes.clear()
		for c in get_children():
			if c is Dice3D and not before.has(c):
				_dice_nodes.append(c)
		return
	_dice_frames.clear()
	_dice_nodes.clear()
	_dice_rolling = true
	is_dragging = false
	aim_visual.clear_aim()
	for kind in ["flecha", "puntos"]:
		var d := Dice3D.create(kind, arena.make_prop_material)
		add_child(d)
		d.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		d.freeze = true
		d.collision_layer = 0
		d.collision_mask = 0
		d.set_physics_process(false)
		d.global_position = shooters[current].global_position + Vector3(0, -20, 0)
		_dice_nodes.append(d)


func _send_dice() -> void:
	var arr := PackedFloat32Array()
	var all_done := true
	for d in _dice_nodes:
		if not is_instance_valid(d):
			continue
		var dn := d as Dice3D
		var q := dn.global_transform.basis.get_rotation_quaternion()
		arr.append_array([dn.global_position.x, dn.global_position.y, dn.global_position.z, q.x, q.y, q.z, q.w])
		if not dn.done:
			all_done = false
	if arr.size() == 14:
		Lan.send({"t": "dice", "ms": _now(), "d": arr}, false)
	if all_done and not _dice_sent_end:
		_dice_sent_end = true
		var d2: Dice3D = _dice_nodes[1] if _dice_nodes.size() > 1 and is_instance_valid(_dice_nodes[1]) else null
		Lan.send({"t": "dice_end", "ms": _now(), "secs": d2.value if d2 else 1})
		_dice_nodes.clear()


func _tick_dice_frames(rt: float) -> void:
	if _dice_frames.is_empty() or _dice_nodes.size() < 2:
		return
	while _dice_frames.size() >= 2 and float(_dice_frames[1][0]) <= rt:
		_dice_frames.pop_front()
	var a: Array = _dice_frames[0]
	if float(a[0]) > rt:
		return
	var b: Array = _dice_frames[1] if _dice_frames.size() >= 2 else a
	var k := 0.0
	if b != a:
		k = clampf((rt - float(a[0])) / maxf(1.0, float(b[0]) - float(a[0])), 0.0, 1.0)
	var da: PackedFloat32Array = a[1]
	var db: PackedFloat32Array = b[1]
	for i in range(2):
		var d: Dice3D = _dice_nodes[i]
		if not is_instance_valid(d):
			continue
		var o := i * 7
		var pa := Vector3(da[o], da[o + 1], da[o + 2]).lerp(Vector3(db[o], db[o + 1], db[o + 2]), k)
		var qa := Quaternion(da[o + 3], da[o + 4], da[o + 5], da[o + 6]).slerp(Quaternion(db[o + 3], db[o + 4], db[o + 5], db[o + 6]), k)
		d.global_transform = Transform3D(Basis(qa), pa)


func _guest_dice_end(secs: int) -> void:
	# sigue bloqueado hasta que el host diga que ya se mueven (o regrese el turno)
	var dice := _dice_nodes.duplicate()
	_dice_nodes.clear()
	_dice_frames.clear()
	if dice.size() > 1 and is_instance_valid(dice[1]):
		juice.spawn_callout(hud, camera.unproject_position((dice[1] as Node3D).global_position + Vector3(0, 1.8, 0)), tr("%d SEG") % secs, TazoDB.get_color("dados"))
	juice.haptic(15)
	await get_tree().create_timer(0.75).timeout
	for d in dice:
		if is_instance_valid(d):
			(d as Dice3D).vanish()


# ---------------------------------------------------------------- corrección al cambiar de turno

## Invitado: deja la mesa exactamente como la tiene el host (canicas que faltan o sobran, dueños).
func _reconcile(own: PackedInt32Array, pos: PackedFloat32Array) -> void:
	if own.is_empty():
		return
	var where := {}
	for i in range(0, pos.size() - 2, 3):
		where[int(pos[i])] = Vector2(pos[i + 1], pos[i + 2])
	var seen := {}
	for i in range(0, own.size() - 2, 3):
		var id := own[i]
		var o := own[i + 1]
		var kind := own[i + 2]
		seen[id] = true
		if kind == 0:
			continue
		var lo := 1 - o if o >= 0 else o
		var m: Marble = _by_nid(id)
		if m == null or not is_instance_valid(m) or m.is_eliminated:
			# el host la tiene y yo no (Púas, un clon...): aparece
			var xz: Vector2 = where.get(id, Vector2.ZERO)
			var was := _auto_nid
			_auto_nid = false
			if kind == 2:
				m = _spawn_marble(xz, GOLD_COLOR, Color(1.0, 0.97, 0.7), "cromada")
				gold = m
			else:
				var col: Color = shooters[lo].marble_color if lo >= 0 else Color.WHITE
				m = _spawn_marble(xz, col, col.lightened(0.4), OBJECT_STYLE)
			_auto_nid = was
			_set_nid(m, id)
			m.player_id = lo
			if kind == 3:
				_clones.append(m)
			else:
				balls.append(m)
				ball_owner[m.get_instance_id()] = lo
			continue
		if kind == 1 and int(ball_owner.get(m.get_instance_id(), -2)) != lo and lo >= 0:
			ball_owner[m.get_instance_id()] = lo
			m.player_id = lo
			var c2: Color = shooters[lo].marble_color
			m.apply_style(m.style_id, c2, c2.lightened(0.4))
	# las que yo tengo y el host ya no: se van sin ruido
	for m in _table_marbles():
		if m == shooters[0] or m == shooters[1] or not m.has_meta("nid"):
			continue
		if not seen.has(int(m.get_meta("nid"))):
			balls.erase(m)
			_clones.erase(m)
			ball_owner.erase(m.get_instance_id())
			if m == gold:
				gold = null
			m.queue_free()
	_update_trays()


# ---------------------------------------------------------------- pantalla de carga

var _cover: ColorRect = null


## Tapa la mesa de fábrica de la escena hasta que la mesa de la partida está armada.
func _show_cover() -> void:
	if _cover and is_instance_valid(_cover):
		return
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_cover = ColorRect.new()
	_cover.color = UiKit.NAVY
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_cover)
	var l := UiKit.label("ARMANDO LA MESA...", 34, UiKit.CREAM, 8)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.grow_vertical = Control.GROW_DIRECTION_BOTH
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cover.add_child(l)


func _hide_cover() -> void:
	if _cover == null or not is_instance_valid(_cover):
		return
	var c := _cover
	_cover = null
	# el tema de la mesa se pinta un cuadro después: se espera para no enseñar el viejo
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(c):
		return
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 0.0, 0.2)
	tw.tween_callback(c.get_parent().queue_free)


# ================================================================ volado

var _volado_ev := ""
var _volado_seed := 0


func _roll_volado_event() -> String:
	return _volado_ev


## Host: tira la moneda y le avisa al invitado (con la semilla: mismas vueltas, misma duración).
func _coin_flip() -> bool:
	if not _host:
		return await super._coin_flip()
	var sd := randi()
	Lan.send({"t": "coin", "ms": _now(), "sd": sd})
	seed(sd)
	var r: bool = await super._coin_flip()
	randomize()
	return r


func _guest_coin(sd: int) -> void:
	seed(sd)
	await super._coin_flip()
	randomize()


## Cambio de papeles: al azar, pero igual en los dos. En el invitado los lugares van volteados,
## así que el cambio se hace con el orden del host (si no, cada tiradora se va a otra canica).
func _ev_papeles() -> void:
	seed(_volado_seed)
	if not _host:
		shooters.reverse()
	super._ev_papeles()
	if not _host:
		shooters.reverse()
	randomize()


func _clear_slip() -> void:
	super._clear_slip()
	if _host and shooters.size() == 2:
		Lan.send({"t": "slip_off", "ms": _now()})


# ================================================================ mesas con trucos

var _clk_target := 0.0
var _clk_in := 0.0
var _brn_in: Array = []


func _clock_tick() -> void:
	if _clock_hand == null or not is_instance_valid(_clock_hand):
		return
	if _host:
		_clk_target = _clock_hand.rotation.y - TAU / 12.0
		super._clock_tick()
		return
	var tw := _clock_hand.create_tween()
	tw.tween_property(_clock_hand, "rotation:y", _clk_in, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	juice.play_combo_clack(0.4, 0)


func _stove_new_turn() -> void:
	if _host:
		super._stove_new_turn()
		return
	for i in range(mini(_burners.size(), _brn_in.size())):
		_set_burner(i, bool(_brn_in[i]))


func _burners_lit() -> Array:
	var out: Array = []
	for b in _burners:
		out.append(bool(b["lit"]))
	return out


func _burn_marble(m: Marble) -> void:
	super._burn_marble(m)
	if _host:
		Lan.send({"t": "burn", "ms": _now(), "nid": int(m.get_meta("nid", -1))})


func _on_prop_hit(m: Marble, body: Node3D, contact_pos: Vector3, speed: float) -> void:
	var bid := int(body.get_meta("bid", -1))
	var hp_before := -1
	if bid >= 0:
		hp_before = int((_breakables.get(body.get_instance_id(), {}) as Dictionary).get("hp", -1))
	super._on_prop_hit(m, body, contact_pos, speed)
	if _host and bid >= 0 and hp_before > 0:
		var info: Dictionary = _breakables.get(body.get_instance_id(), {})
		if info.is_empty() or int(info.get("hp", hp_before)) != hp_before:
			Lan.send({"t": "brk", "ms": _now(), "bid": bid})


# ================================================================ canicas especiales

var _mute_onda := false


func _special_hit(sm: Marble, other: Marble, speed: float) -> void:
	super._special_hit(sm, other, speed)
	if _host:
		Lan.send({"t": "sph", "ms": _now(), "a": int(sm.get_meta("nid", -1)), "b": int(other.get_meta("nid", -1)), "s": speed})


func _explode_bomb(m: Marble) -> void:
	if not _host and not _applying:
		return   # en el invitado explota cuando lo dice el host
	if _host:
		Lan.send({"t": "bomb", "ms": _now(), "nid": int(m.get_meta("nid", -1))})
		_mute_onda = true
	super._explode_bomb(m)
	_mute_onda = false


func _burst_pinata(m: Marble) -> void:
	if not _host and not _applying:
		return
	if _host:
		Lan.send({"t": "pinata", "ms": _now(), "nid": int(m.get_meta("nid", -1)), "nn": _next_nid})
	super._burst_pinata(m)


## En el invitado los lugares van volteados: así cada canica nueva toma el mismo número.
func _pinata_owners() -> Array:
	return [0, 1] if _host else [1, 0]


## Amistosa: la piñata da canicas solo a quien tiró, y nada de monedas.
func _pinata_reward(_broke: bool) -> String:
	if _is_local(current):
		GameConfig.add_won_marbles(3)
	return "+3 CANICAS"


# ================================================================ conexión: latidos, segundo plano y reconexión

var _last_rx := 0.0     # hora local del último mensaje del amigo
var _hb_t := 0.0
var _rtt := 0.1         # ida y vuelta (s), suavizado
var _away := false      # el amigo avisó que su app se fue a segundo plano
var _left := false      # el amigo se salió al menú (puede volver)
var _gone := false      # se fue cuando ya había resultado (no hay revancha)
var _bad_t := 0.0       # cuánto lleva la conexión mal (s)
var _wait_ui: Control = null
var _wait_label: Label = null
var _wait_sub: Label = null
var _finish_msg := {}   # host: el final, por si el amigo vuelve después y no lo vio


func _link_ok() -> bool:
	return Lan.link_up and not _away and not _left and _now() - _last_rx < Lan.stale_ms()


func _tick_link(delta: float) -> void:
	_hb_t -= delta
	if _hb_t <= 0.0:
		_hb_t = HB_EVERY
		Lan.send({"t": "hb", "p": _now()}, false)
	if _overlay and is_instance_valid(_overlay) or _gone:
		return   # ya se acabó (salió o se rindió la espera)
	if _link_ok():
		_bad_t = 0.0
		_show_wait(false)
		return
	_bad_t += minf(delta, 0.25)   # lo que estuvo congelada ESTA app no cuenta
	if _bad_t >= GIVE_UP:
		_show_wait(false)
		Lan.stop()
		_friend_gone("TU AMIGO SE DESCONECTÓ")
		return
	if _bad_t >= WAIT_SHOW and state != State.GAME_OVER:
		_show_wait(true)   # con el resultado en pantalla no se tapa nada


func _show_wait(on: bool) -> void:
	if not on:
		if _wait_ui and is_instance_valid(_wait_ui):
			_wait_ui.queue_free()
		_wait_ui = null
		return
	if _wait_ui == null or not is_instance_valid(_wait_ui):
		is_dragging = false
		if _stick:
			_stick.stop()
		aim_visual.clear_aim()
		_wait_ui = ColorRect.new()
		(_wait_ui as ColorRect).color = Color(UiKit.NAVY, 0.6)
		_wait_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_wait_ui.mouse_filter = Control.MOUSE_FILTER_STOP   # nadie tira mientras el otro no ve
		_wait_ui.z_index = 55
		hud.add_child(_wait_ui)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiBox.make(UiKit.CREAM, 22, 6, 4))
		p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		p.grow_horizontal = Control.GROW_DIRECTION_BOTH
		p.grow_vertical = Control.GROW_DIRECTION_BOTH
		p.custom_minimum_size.x = 560
		_wait_ui.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 14)
		p.add_child(v)
		_wait_label = UiKit.label("", 34, UiKit.CORAL, 8)
		_wait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_wait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(_wait_label)
		_wait_sub = UiKit.label("", 22, Color.WHITE, 6)
		_wait_sub.add_theme_color_override("font_outline_color", UiBox.INK)
		_wait_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_wait_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(_wait_sub)
		var b := UiKit.button("SALIR", UiKit.YELLOW, 26, 72)
		b.pressed.connect(_on_menu_pressed)
		v.add_child(b)
		_modals_on_top()
	var who := _name(1)
	if _left:
		_wait_label.text = tr("%s SALIÓ DE LA PARTIDA") % who
	elif _away:
		_wait_label.text = tr("%s SALIÓ DE LA APP") % who
	elif not Lan.link_up:
		_wait_label.text = tr("RECONECTANDO CON %s...") % who
	else:
		_wait_label.text = tr("ESPERANDO A %s...") % who
	_wait_sub.text = tr("LA PARTIDA SIGUE CUANDO VUELVA · %d S") % maxi(0, int(ceil(GIVE_UP - _bad_t)))


## Esta app se va a segundo plano o regresa (Android/iOS): se le avisa al amigo.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		Lan.send({"t": "away"})
		Lan.flush()
		if not _host and state != State.GAME_OVER and shooters.size() == 2:
			Lan.save_return(_name(1))   # si el sistema cierra la app, en el menú le sale ENTRAR
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		Lan.send({"t": "back"})


func _on_link_changed(up: bool) -> void:
	if not up:
		return
	_last_rx = _now()
	_away = false
	_left = false
	if _host:
		_resync.call_deferred()


## Host: el amigo volvió; se le manda cómo va la partida (lo que pasó mientras no estaba se perdió).
func _resync() -> void:
	if shooters.size() < 2:
		return
	if state == State.GAME_OVER:
		if not _finish_msg.is_empty():
			Lan.send(_finish_msg)
		if _rematch[0]:
			Lan.send({"t": "rematch"})
	elif state == State.AIMING:
		_send_turn("cont")
	elif state == State.PLACING:
		_send_turn("place")
	# si las canicas van rodando, el turno que sigue lo acomoda todo


# ================================================================ frases

var _emote_placed := false
var _remote_emote_cd := 0


func _say(p: int, id: String) -> void:
	super._say(p, id)
	if _is_local(p):
		Lan.send({"t": "emote", "id": id})


func _throw_tomato(from_p: int) -> void:
	super._throw_tomato(from_p)
	if _is_local(from_p):
		Lan.send({"t": "tomate"})


## En línea no se pausa a media partida: la repetición sale al final.
func _k4_live_ok() -> bool:
	return false


func _remote_emote(id: String) -> void:
	if not GameConfig.EMOTES.has(id) or shooters.size() < 2:
		return
	if Time.get_ticks_msec() < _remote_emote_cd:
		return   # nada de llenar la pantalla de frases
	_remote_emote_cd = Time.get_ticks_msec() + 1500
	super._say(1, id)


# ------------------------------------------------------------------ Novedades 0.9.13 en línea
# Lo que sale al azar a media partida lo decide el host y se lo avisa al invitado.

func _is_authority() -> bool:
	return _host


func _pockets_moved() -> void:
	if _host:
		var pk := PackedFloat32Array()
		for p in pockets:
			pk.append_array([p.x, p.y])
		Lan.send({"t": "pockets", "ms": _now(), "pk": pk})


func _apply_glue(b: Marble) -> void:
	super._apply_glue(b)
	if _host and is_instance_valid(b) and b.has_meta("nid"):
		Lan.send({"t": "glue", "ms": _now(), "nid": int(b.get_meta("nid"))})


func _set_fly(b: Marble) -> void:
	super._set_fly(b)
	if _host and is_instance_valid(b) and b.has_meta("nid"):
		Lan.send({"t": "fly", "ms": _now(), "nid": int(b.get_meta("nid"))})


func _shoo_fly() -> void:
	super._shoo_fly()
	if _host:
		Lan.send({"t": "fly_off", "ms": _now()})


func _tremor_fx() -> void:
	super._tremor_fx()
	if _host:
		Lan.send({"t": "tremor", "ms": _now()})


var _curve_sent := Vector2(99, 99)

func _set_curve(v: float) -> void:
	super._set_curve(v)
	if not _host and (_curve_vec.distance_to(_curve_sent) > 0.08 or (v == 0.0 and _curve_sent != Vector2.ZERO)):
		_curve_sent = _curve_vec
		Lan.send({"t": "curve", "v": [_curve_vec.x, _curve_vec.y]})



func _ruleta_fx(kind: String, at: Vector2) -> void:
	super._ruleta_fx(kind, at)
	if _host:
		Lan.send({"t": "ruleta", "ms": _now(), "k": kind, "x": at.x, "z": at.y})


## Eventos: los dos teléfonos sortean igual (semilla del volado) y el host avisa lo que pasa.
func _ev_seed(n: int) -> void:
	seed(_volado_seed + _ev_salt * 131 + n * 7919)


func _ev_unseed() -> void:
	randomize()


func _diablito_fx(z: float, dir: float) -> void:
	super._diablito_fx(z, dir)
	if _host:
		Lan.send({"t": "diab", "ms": _now(), "z": z, "d": dir})


func _meteor_fx(c: Vector2) -> void:
	super._meteor_fx(c)
	if _host:
		Lan.send({"t": "meteor", "ms": _now(), "x": c.x, "z": c.y})


func _tentacle_slap_fx(i: int, at: Vector2) -> void:
	super._tentacle_slap_fx(i, at)
	if _host:
		Lan.send({"t": "slap", "ms": _now(), "i": i, "x": at.x, "z": at.y})


func _world_event(id: String, salt: int) -> void:
	if _host:
		Lan.send({"t": "wev", "ms": _now(), "id": id, "s": salt})
	super._world_event(id, salt)


func _shot_trail_fx() -> String:
	return GameConfig.shot_fx if current == 0 else _rival_fx


## Rayo: el host decide quién pierde el turno; el invitado ve el rayo y las estrellitas igual.
func _rayo_stun(q: int) -> void:
	super._rayo_stun(q)
	if _host:
		Lan.send({"t": "stun", "ms": _now(), "q": q})


func _rayo_hit_fx(tgt: Marble) -> void:
	super._rayo_hit_fx(tgt)
	if _host:
		Lan.send({"t": "rbolt", "ms": _now(), "nid": int(tgt.get_meta("nid", -1))})
