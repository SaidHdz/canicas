extends Control
class_name BagOpener
## Pantalla de abrir Bolsa de Botana: la bolsa tiembla, se toca para abrir y salen los Tazos
## uno por uno (Tazo real con su material, NUEVO / MEJORA / REPETIDO y sus stats).
## Al final, resumen de canicas y monedas.

signal closed

var _result: Dictionary = {}
var _step: int = -1            # -1 = bolsa cerrada; 0..n-1 = Tazo; n = resumen
var _bag_icon: TextureRect
var _stage: Control
var _hint: Label
var _busy: bool = false
var _last_tap_ms: int = -1000
var _thumb: Thumb3D
var _scratch: float = 0.0       # 0..1 progreso de "rasca para abrir"
var _bar: ScratchBar
var _pressing := false
var _shake_t := 0.0
const SCRATCH_PX := 1300.0      # cuánto hay que rascar (en px de dedo)


## Abre en fila las bolsas compradas (GameConfig.bag_stash): al cerrar una sale la siguiente enfrente.
## Si cierran el juego a media fila, las que faltan se quedan guardadas en la tienda.
static func open_chain(parent: Control) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var r := GameConfig.open_stash_bag()
	if r.is_empty():
		return
	var o := open(parent, r)
	o.closed.connect(func() -> void: open_chain(parent))


static func open(parent: Control, result: Dictionary) -> BagOpener:
	var o := BagOpener.new()
	o._result = result
	parent.add_child(o)
	return o


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.92)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var info: Dictionary = GameConfig.BAG_KINDS.get(String(_result.get("kind", "chica")), {})
	var title := UiKit.label(String(info.get("name", "BOLSA")), 46, UiKit.YELLOW, 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 120
	title.offset_bottom = 180
	add_child(title)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)

	_bag_icon = TextureRect.new()
	_bag_icon.texture = UiKit.icon(String(info.get("icon", "bolsa")))
	_bag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bag_icon.set_anchors_preset(Control.PRESET_CENTER)
	_bag_icon.offset_left = -180
	_bag_icon.offset_right = 180
	_bag_icon.offset_top = -220
	_bag_icon.offset_bottom = 140
	_bag_icon.pivot_offset = Vector2(180, 180)
	_bag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_bag_icon)
	_thumb = Thumb3D.bag(String(_result.get("kind", "chica")), 360)
	_thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_thumb.modulate.a = 0.0   # solo se usa su imagen para los pedazos al romperse
	_bag_icon.add_child(_thumb)
	# bolsa 3D en vivo: respira, se mece y de vez en cuando da un brinquito
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# el visor es el doble de grande que la bolsa (y la cámara el doble de lejos): así al
	# crecer, brincar o mecerse no se corta por los bordes
	svc.offset_left = -180; svc.offset_right = 180; svc.offset_top = -180; svc.offset_bottom = 180
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bag_icon.add_child(svc)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(vp)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 0.05, 4.8)
	vp.add_child(cam)
	_live_bag = BotanaBag.for_kind(String(_result.get("kind", "chica")))
	vp.add_child(_live_bag)
	if false:
		# Sin ícono cartoon: bolsa provisional como caja de color con su nombre
		var ph := PanelContainer.new()
		ph.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.CORAL, 10.0))
		ph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ph.offset_left = 50
		ph.offset_right = -50
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pl := UiKit.label("BOTANAZ", 54, UiKit.YELLOW, 10)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph.add_child(pl)
		_bag_icon.add_child(ph)

	_bar = ScratchBar.new()
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.offset_left = -230
	_bar.offset_right = 230
	_bar.offset_top = -300
	_bar.offset_bottom = -244
	add_child(_bar)

	_hint = UiKit.label("¡RASCA PARA ABRIR!", 30, Color.WHITE, 8)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -220
	_hint.offset_bottom = -170
	add_child(_hint)




func _process(delta: float) -> void:
	_crinkle_cd -= delta
	if _step != -1 or _busy:
		return
	# se calma cuando dejas de rascar
	_shake_t = maxf(0.0, _shake_t - delta)
	var k := _shake_t * 6.0
	_bag_icon.position.x = _bag_base_x() + randf_range(-k, k) * 4.0
	_idle_t += delta
	if _base_y == INF:
		_base_y = _bag_icon.position.y
	# brinquito cada ~3 s (con apretón al caer)
	var ph := fposmod(_idle_t, 3.2)
	var hop := sin(ph / 0.45 * PI) * 30.0 if ph < 0.45 else 0.0
	_bag_icon.position.y = _base_y + sin(_idle_t * 1.5) * 8.0 - hop
	if _live_bag:
		var br := sin(_idle_t * 2.3)
		var land := 0.0
		if ph > 0.42 and ph < 0.62:
			land = sin((ph - 0.42) / 0.2 * PI)
		_live_bag.scale = Vector3(1.0 + 0.03 * br + 0.08 * land, 1.0 + 0.02 * br - 0.1 * land, 1.0 + 0.05 * br)
		_live_bag.rotation = Vector3(sin(_idle_t * 0.9) * 0.06, -0.3 + sin(_idle_t * 0.75) * 0.4, 0.1 + sin(_idle_t * 1.2) * 0.05)
	_bar.value = _scratch


## Sonidos: arrugar (pedacitos al azar mientras rascas), rasgar (se corta la tapa) y pop (abre).
const SFX_CRINKLE := [preload("res://assets/sfx/bolsa/arruga_0.wav"), preload("res://assets/sfx/bolsa/arruga_1.wav"),
	preload("res://assets/sfx/bolsa/arruga_2.wav"), preload("res://assets/sfx/bolsa/arruga_3.wav"),
	preload("res://assets/sfx/bolsa/arruga_4.wav"), preload("res://assets/sfx/bolsa/arruga_5.wav"),
	preload("res://assets/sfx/bolsa/arruga_6.wav"), preload("res://assets/sfx/bolsa/arruga_7.wav"),
	preload("res://assets/sfx/bolsa/arruga_8.wav"), preload("res://assets/sfx/bolsa/arruga_9.wav")]
const SFX_RIP := preload("res://assets/sfx/bolsa/rasgar.wav")
const SFX_POP := preload("res://assets/sfx/bolsa/pop.wav")
var _crinkle_players: Array[AudioStreamPlayer] = []
var _crinkle_i := 0
var _crinkle_last := -1
var _crinkle_cd := 0.0
var _crinkle_speed := 0.0


func _sfx(stream: AudioStream, vol_db: float, pitch: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = vol_db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


## Un pedacito de arrugado distinto cada vez, con tono y volumen según qué tan rápido rascas;
## el tono sube tantito conforme se va abriendo (se siente que "ya mero").
func _crinkle(px: float) -> void:
	_crinkle_speed = maxf(_crinkle_speed, px)
	if _crinkle_cd > 0.0:
		return
	if _crinkle_players.is_empty():
		for i in range(3):
			var p := AudioStreamPlayer.new()
			add_child(p)
			_crinkle_players.append(p)
	var idx := randi() % SFX_CRINKLE.size()
	if idx == _crinkle_last:
		idx = (idx + 1 + randi() % (SFX_CRINKLE.size() - 1)) % SFX_CRINKLE.size()
	_crinkle_last = idx
	var p := _crinkle_players[_crinkle_i]
	_crinkle_i = (_crinkle_i + 1) % _crinkle_players.size()
	p.stream = SFX_CRINKLE[idx]
	var spd := clampf(_crinkle_speed / 45.0, 0.0, 1.0)
	p.volume_db = lerpf(-14.0, -3.0, spd) + randf_range(-1.5, 1.5)
	p.pitch_scale = randf_range(0.9, 1.1) + 0.14 * _scratch + 0.06 * spd
	p.play(randf_range(0.0, 0.04))
	_crinkle_cd = randf_range(0.075, 0.13) * lerpf(1.3, 0.8, spd)
	_crinkle_speed = 0.0


var _base_x := INF
var _base_y := INF
var _idle_t := 0.0
var _live_bag: BotanaBag = null
func _bag_base_x() -> float:
	if _base_x == INF:
		_base_x = _bag_icon.position.x
	return _base_x


func _scratch_by(px: float, at: Vector2) -> void:
	if _step != -1 or _busy:
		return
	_scratch = minf(1.0, _scratch + px / SCRATCH_PX)
	_crinkle(px)
	_shake_t = 0.18
	if randf() < 0.35:
		_crumb(at)
	if randf() < 0.12:
		var tw := create_tween()
		tw.tween_property(_bag_icon, "scale", Vector2(1.06, 0.95), 0.05)
		tw.tween_property(_bag_icon, "scale", Vector2.ONE, 0.08)
	if _scratch >= 1.0:
		_tear_open()


## Boronitas que saltan al rascar
func _crumb(at: Vector2) -> void:
	var c := ColorRect.new()
	c.size = Vector2(10, 10)
	c.color = [UiKit.YELLOW, UiKit.CORAL, UiKit.GREEN, UiKit.CREAM].pick_random()
	c.position = at
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.rotation = randf() * TAU
	add_child(c)
	var tw := c.create_tween()
	var to := at + Vector2(randf_range(-90, 90), randf_range(-120, -30))
	tw.tween_property(c, "position", to, 0.25).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "position:y", to.y + 160.0, 0.35).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(c, "modulate:a", 0.0, 0.35)
	tw.tween_callback(c.queue_free)


func _gui_input(event: InputEvent) -> void:
	if _step == -1 and not _busy:
		if event is InputEventScreenDrag:
			_scratch_by((event as InputEventScreenDrag).relative.length(), (event as InputEventScreenDrag).position)
			accept_event()
			return
		if event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT):
			_scratch_by((event as InputEventMouseMotion).relative.length(), (event as InputEventMouseMotion).position)
			accept_event()
			return
		var tap := (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
			or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
		if tap:
			# un toque también rasca tantito
			var pos: Vector2 = event.position
			_scratch_by(SCRATCH_PX * 0.07, pos)
			accept_event()
		return
	var tapped := (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
		or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed)
	if tapped and not _busy:
		accept_event()
		# un toque llega dos veces (toque + clic emulado): sin esto se brincaba una carta de cada dos
		var now := Time.get_ticks_msec()
		if now - _last_tap_ms < 150:
			return
		_last_tap_ms = now
		_advance()


func _advance() -> void:
	var tazos: Array = _result.get("tazos", [])
	if _step == -1:
		return
	_step += 1
	if _step > tazos.size() + _extra():
		closed.emit()
		queue_free()
		return
	_show_step()


func _show_step() -> void:
	for c in _stage.get_children():
		if c != _bag_icon:
			c.queue_free()
	var tazos: Array = _result.get("tazos", [])
	var card: Control
	if _step < tazos.size():
		card = _tazo_card(tazos[_step])
		_hint.text = tr("TOCA PARA SEGUIR  (%d/%d)") % [_step + 1, tazos.size() + _extra()]
	elif _extra() > 0 and _step == tazos.size():
		card = _skin_card(String(_result["skin"]))
		_hint.text = "TOCA PARA SEGUIR"
	else:
		card = _summary_card()
		_hint.text = "TOCA PARA TERMINAR"
	_stage.add_child(card)
	card.position = size * 0.5 - card.custom_minimum_size * 0.5 - Vector2(0, 30)
	card.size = card.custom_minimum_size
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.2, 0.2)
	var tw := create_tween()
	tw.tween_property(card, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _tazo_card(t: Dictionary) -> Control:
	var id := String(t["id"])
	var mat := String(t["material"])
	var mat_info: Dictionary = TazoDB.MATERIALS[mat]
	var rc: Color = UiKit.RARITY_COLORS.get(String(mat_info["rarity"]), UiKit.GREY)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(540, 760)
	p.add_theme_stylebox_override("panel", UiKit.skin_box(rc.darkened(0.15), 14.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)

	var res := String(t["result"])
	var res_txt := "¡NUEVO!" if res == "nuevo" else ("¡MEJORA!" if res == "mejora" else tr("REPETIDO  +%d CANICAS") % int(t["canicas"]))
	var res_l := UiKit.label(res_txt, 34 if res != "repetido" else 26, UiKit.YELLOW if res != "repetido" else Color.WHITE, 9)
	res_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(res_l)

	var art := TextureRect.new()
	art.texture = TazoIcons.get_texture(id, mat, true)
	art.custom_minimum_size = Vector2(380, 380)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)

	var name_l := UiKit.label(TazoDB.get_display_name(id), 44, Color.WHITE, 10)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	var tg := UiKit.tag(String(mat_info["name"]), rc, 20)
	tg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(tg)
	var stats: Array = t.get("stats", [])
	if stats.is_empty():
		var none := UiKit.label("SIN STATS EXTRA", 20, UiKit.CREAM, 5)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(none)
	for st in stats:
		var sl := UiKit.label(TazoDB.stat_text(st), 24, UiKit.GREEN.lightened(0.35), 7)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sl)
	return p


func _summary_card() -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(520, 380)
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 16.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var t := UiKit.label("¡LISTO!", 44, UiKit.YELLOW, 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(_reward_row("canica", tr("+%d CANICAS") % int(_result.get("canicas", 0))))
	if int(_result.get("monedas", 0)) > 0:
		v.add_child(_reward_row("moneda", tr("+%d MONEDAS") % int(_result.get("monedas", 0))))
	if _result.has("shot_fx"):
		v.add_child(UiKit.label("EFECTO DE DISPARO NUEVO", 26, UiKit.YELLOW, 7))
		var fl := UiKit.label(String((GameConfig.SHOT_FX.get(String(_result["shot_fx"]), {}) as Dictionary).get("name", "")), 32, Color.WHITE, 8)
		fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(fl)
	if _result.has("festejo"):
		v.add_child(UiKit.label("FESTEJO NUEVO", 26, UiKit.YELLOW, 7))
		var fel := UiKit.label(String(GameConfig.FESTEJOS.get(String(_result["festejo"]), "")), 32, Color.WHITE, 8)
		fel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(fel)
	if _result.has("foto"):
		v.add_child(UiKit.label("FOTO DE PERFIL NUEVA", 26, UiKit.YELLOW, 7))
		var fol := UiKit.label(String(GameConfig.AVATAR_NAMES.get(String(_result["foto"]), "")), 32, Color.WHITE, 8)
		fol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(fol)
	if _result.has("emote"):
		v.add_child(UiKit.label("FRASE NUEVA", 26, UiKit.YELLOW, 7))
		var eb := EmoteBubble.make(GameConfig.emote_text(String(_result["emote"])), 26)
		eb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(eb)
	return p


func _reward_row(icon: String, text: String) -> Control:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	var ic := TextureRect.new()
	ic.texture = UiKit.icon(icon)
	ic.custom_minimum_size = Vector2(84, 84) if ic.texture else Vector2.ZERO
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(ic)
	h.add_child(UiKit.label(text, 34, Color.WHITE, 8))
	return h


func _extra() -> int:
	return 1 if _result.has("skin") else 0


## Carta de skin nueva: la canica girando con su sombreador plano.
func _skin_card(sid: String) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(460, 520)
	p.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PURPLE, 16.0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var t := UiKit.label("¡SKIN NUEVA!", 42, UiKit.YELLOW, 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var th := Thumb3D.marble_live(sid, UiKit.CORAL, 250)
	th.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(th)
	var n := UiKit.label(GameConfig.style_name(sid), 36, Color.WHITE, 9)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var h := UiKit.label("Póntela en MAZO", 22, UiKit.CREAM, 6)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	juice_pop(p)
	return p


func juice_pop(c: Control) -> void:
	var tw := c.create_tween().set_loops(3)
	tw.tween_property(c, "rotation", 0.04, 0.06)
	tw.tween_property(c, "rotation", -0.04, 0.06)
	tw.tween_property(c, "rotation", 0.0, 0.06)


## La bolsa se rompe: la parte de arriba sale volando y los premios brotan de adentro.
func _tear_open() -> void:
	_busy = true
	_hint.text = ""
	var btw := _bar.create_tween()
	btw.tween_property(_bar, "modulate:a", 0.0, 0.2)
	var tex: Texture2D = _thumb.texture
	var rect := _bag_icon.get_global_rect()
	var mouth := rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.3)
	# apretón antes de romperse
	var tw := create_tween()
	tw.tween_property(_bag_icon, "scale", Vector2(1.18, 0.82), 0.10)
	tw.tween_property(_bag_icon, "scale", Vector2(0.92, 1.12), 0.08)
	await tw.finished
	# se corta la tapa (rasgado) y luego un pop suavecito al abrirse del todo
	for p in _crinkle_players:
		p.stop()
	_sfx(SFX_RIP, -2.0, randf_range(0.96, 1.05))
	get_tree().create_timer(0.2).timeout.connect(func() -> void:
		if is_instance_valid(self):
			_sfx(SFX_POP, -9.0, randf_range(0.95, 1.08)))
	if tex:
		_bag_icon.visible = false
		var top := _piece(tex, Rect2(0, 0, 256, 80), rect, 0.0, 80.0 / 256.0)
		var bot := _piece(tex, Rect2(0, 80, 256, 176), rect, 80.0 / 256.0, 1.0)
		var t1 := top.create_tween()
		t1.tween_property(top, "position", top.position + Vector2(220, -420), 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		t1.parallel().tween_property(top, "rotation", 2.4, 0.55)
		t1.parallel().tween_property(top, "modulate:a", 0.0, 0.55)
		t1.tween_callback(top.queue_free)
		var t2 := bot.create_tween()
		t2.tween_property(bot, "scale", Vector2(1.1, 0.9), 0.08)
		t2.tween_property(bot, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t2.tween_interval(0.55)
		t2.tween_property(bot, "position:y", bot.position.y + 700.0, 0.35).set_ease(Tween.EASE_IN)
		t2.tween_callback(bot.queue_free)
	else:
		_bag_icon.visible = false
	_flash()
	# brotan los premios
	var n_t: int = (_result.get("tazos", []) as Array).size()
	for i in range(n_t):
		_burst(mouth, UiKit.YELLOW, 46.0, true)
	for i in range(mini(14, 4 + int(_result.get("canicas", 0)) / 10)):
		_burst(mouth, Color(0.55, 0.85, 1.0), 22.0, false)
	for i in range(mini(8, int(_result.get("monedas", 0)))):
		_burst(mouth, UiKit.YELLOW, 22.0, false)
	if _result.has("skin"):
		_burst(mouth, UiKit.PURPLE, 40.0, false)
	await get_tree().create_timer(0.75).timeout
	_busy = false
	_step = 0
	_show_step()


func _piece(tex: Texture2D, region: Rect2, rect: Rect2, v0: float, v1: float) -> TextureRect:
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = region
	var tr := TextureRect.new()
	tr.texture = at
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var side := minf(rect.size.x, rect.size.y)
	var origin := rect.get_center() - Vector2(side, side) * 0.5
	tr.position = origin + Vector2(0, side * v0)
	tr.size = Vector2(side, side * (v1 - v0))
	tr.pivot_offset = tr.size * 0.5
	add_child(tr)
	return tr


func _flash() -> void:
	var f := ColorRect.new()
	f.color = Color(1, 0.95, 0.8, 0.8)
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(f)
	var tw := f.create_tween()
	tw.tween_property(f, "modulate:a", 0.0, 0.3)
	tw.tween_callback(f.queue_free)


## Un premio sale disparado de la boca de la bolsa en arco.
func _burst(from: Vector2, col: Color, r: float, card: bool) -> void:
	var d := BurstDot.new()
	d.col = col
	d.r = r
	d.card = card
	d.position = from
	add_child(d)
	var vel := Vector2(randf_range(-420, 420), randf_range(-900, -520))
	var tw := d.create_tween()
	tw.tween_method(func(t: float) -> void:
		d.position = from + vel * t + Vector2(0, 1500.0) * t * t
		d.rotation = t * vel.x * 0.01, 0.0, 0.9, 0.9)
	tw.parallel().tween_property(d, "modulate:a", 0.0, 0.3).set_delay(0.6)
	tw.tween_callback(d.queue_free)


class BurstDot extends Node2D:
	var col := Color.WHITE
	var r := 20.0
	var card := false

	func _draw() -> void:
		if card:
			draw_style_box(UiBox.make(col, 10, 4, 3), Rect2(-r * 0.5, -r * 0.65, r, r * 1.3))
		else:
			draw_circle(Vector2.ZERO, r + 3.0, UiBox.INK)
			draw_circle(Vector2.ZERO, r, col)
			draw_circle(Vector2(-r * 0.35, -r * 0.35), r * 0.28, Color(1, 1, 1, 0.8))


## Barra de "rasca para abrir"
class ScratchBar extends Control:
	var value := 0.0:
		set(v):
			value = v
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UiBox.make(UiKit.NAVY, 18, 4, 3), r)
		if value > 0.0:
			var fr := Rect2(Vector2(6, 6), Vector2((size.x - 12) * value, size.y - 16))
			if fr.size.x > 24:
				draw_style_box(UiBox.make(UiKit.YELLOW.lerp(UiKit.GREEN, value), 14, 3, 0), fr)
		var f := UiKit.FONT
		var txt := "%d%%" % int(value * 100.0)
		var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
		draw_string_outline(f, Vector2(size.x * 0.5 - ts.x * 0.5, size.y * 0.5 + 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 6, UiBox.INK)
		draw_string(f, Vector2(size.x * 0.5 - ts.x * 0.5, size.y * 0.5 + 6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
