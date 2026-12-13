extends Node3D
## Menú principal estilo Clash Royale: 3 pestañas (Tienda | Inicio | Mazo).
## Cada pestaña es su propia escena (scenes/menu/*Screen.tscn). Se cambia con la barra
## inferior o deslizando. El escenario 3D tiene un "set" por pestaña y la cámara viaja entre ellos.

const GAME_SCENE := "res://scenes/Main.tscn"
const MARBLE_SCENE := preload("res://scenes/Marble.tscn")
const TOON := preload("res://assets/shaders/toon_object.gdshader")
const OUTLINE := preload("res://assets/shaders/toon_outline.gdshader")
const SCREENS := [
	preload("res://scenes/menu/ShopScreen.tscn"),
	preload("res://scenes/menu/HomeScreen.tscn"),
	preload("res://scenes/menu/DeckScreen.tscn"),
]
const TAB_NAMES := ["TIENDA", "INICIO", "MAZO"]
const TAB_ICONS := ["tienda", "jugar", "mazo"]
const TAB_TITLES := ["TIENDA", "CANICAS", "MAZO"]
const SPOT_X := [-12.0, 0.0, 12.0]
## Altura/encuadre de cada set (la UI tapa la parte baja de la pantalla)
const CAM_LOOK_Y := [-0.6, -0.9, -1.6]
const CAM_DIST := 15.0
const TAB_BAR_H := 144.0
const TOP_BAR_H := 182.0
const SWIPE_MIN := 90.0

var tab := 1
var _cam: Camera3D
var _cam_tw: Tween
var _pager: Control
var _screens: Array[Control] = []
var _tab_btns: Array[Button] = []
var _home_marble: Marble
var _deck_marble: Marble
var _deck_tazos: Node3D
var _profile_chip: ProfileChip
var _lean := Vector2.ZERO
var _spinners: Array[Node3D] = []
var _touch_start := Vector2.ZERO
var _touching := false
var _ui: Control
var _title: Label
var _pill: Control


func _ready() -> void:
	Engine.time_scale = 1.0
	MusicPlayer.play("menu")
	_build_stage()
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_go_to(1, false)
	_announce_unlocks.call_deferred()
	# saliste de una partida en red y tu amigo aún te espera: NO / ENTRAR
	(func() -> void:
		if ReturnPrompt.open_if_needed(_ui) == null:
			# la oferta sale un ratito después: primero se ve el menú (y ya cargaron las texturas de las bolsas)
			get_tree().create_timer(1.0).timeout.connect(func() -> void:
				if is_inside_tree():
					OfferPopup.open_if_due(_ui))).call_deferred()
	# nombre único y regalos del servidor (si no hay internet no pasa nada)
	Api.gifts_arrived.connect(_show_gifts)
	Api.sync_name()
	Api.check_gifts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if is_inside_tree():
			Api.check_gifts()


## Llegó un regalo del servidor (ya se sumó y guardó): se avisa con el panel de novedades.
func _show_gifts(gifts: Array) -> void:
	var mon := 0
	var can := 0
	var msg := ""
	for g in gifts:
		mon += int(g.get("monedas", 0))
		can += int(g.get("canicas", 0))
		var m := String(g.get("mensaje", "")).strip_edges()
		if m != "":
			msg = m
	var items: Array = []
	if mon > 0:
		items.append([tr("+%d MONEDAS") % mon, msg if msg != "" else "Ya están en tu cartera.", UiKit.YELLOW, UiKit.icon("monedas_pila")])
	if can > 0:
		items.append([tr("+%d CANICAS") % can, msg if msg != "" and mon == 0 else "Ya están en tu bolsa.", UiKit.CREAM, UiKit.icon("canica")])
	if not items.is_empty() and _ui and _ui.is_inside_tree():
		await NewsPanel.show_items(_ui, "¡TE LLEGÓ UN REGALO!", items)


## Si ganaste fotos de perfil jugando, te avisa con el panel de novedades.
func _announce_unlocks() -> void:
	var items: Array = []
	for id in GameConfig.pending_new_avatars():
		GameConfig.mark_seen("foto_" + String(id))
		items.append([String(GameConfig.AVATAR_NAMES.get(id, id)), "Foto de perfil nueva: póntela en tu perfil.", UiKit.YELLOW, GameConfig.avatar_tex(String(id))])
	if not items.is_empty():
		await NewsPanel.show_items(_ui, "¡FOTO NUEVA!" if items.size() == 1 else "¡FOTOS NUEVAS!", items)


# ------------------------------------------------------------------ escenario 3D
func _build_stage() -> void:
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.88, 0.86)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.transform = Transform3D(Basis(Vector3(0.866025, 0, -0.5), Vector3(-0.383022, 0.642788, -0.663414), Vector3(0.321394, 0.766044, 0.55667)), Vector3(0, 26, 0))
	sun.light_color = Color(1, 0.97, 0.92)
	sun.light_energy = 0.98
	add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	add_child(_cam)
	UiKit.add_gradient_background(_cam)

	# TIENDA: la tienda ocupa toda la pantalla (lista por secciones); sin bolsas 3D detrás
	for i in 0:
		var bag := BotanaBag.new()
		bag.flavor = "chile" if i == 0 else "queso"
		bag.position = Vector3(SPOT_X[0] + (-1.6 if i == 0 else 1.6), 2.1, 0.0)
		bag.rotation_degrees = Vector3(0, 12 if i == 0 else -12, -6 if i == 0 else 6)
		bag.scale = Vector3.ONE * 1.9
		add_child(bag)
		_spinners.append(bag)

	# INICIO: canica del jugador en pedestal + bolsa de premio
	# Sin base: la canica flota sola en el centro
	_home_marble = _make_marble(Vector3(SPOT_X[1], 1.5, 0.0), 1.9)
	var prize := BotanaBag.new()
	prize.position = Vector3(SPOT_X[1] + 2.3, 1.6, -1.2)
	prize.rotation_degrees = Vector3(0, -24, 10)
	prize.scale = Vector3.ONE * 0.85
	add_child(prize)

	# MAZO: canica + los 3 Tazos del mazo flotando
	_deck_marble = _make_marble(Vector3(SPOT_X[2], 2.0, 0.0), 1.9)
	_deck_marble.visible = false
	_deck_tazos = Node3D.new()
	_deck_tazos.position = Vector3(SPOT_X[2], 2.0, 0.0)
	add_child(_deck_tazos)
	_rebuild_deck_tazos(GameConfig.get_player_deck(0))
	_refresh_marbles(0)


func _add_pedestal(pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.5
	cyl.bottom_radius = 1.7
	cyl.height = 0.5
	mi.mesh = cyl
	var mat := ShaderMaterial.new()
	mat.shader = TOON
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("tint_color", Color(0.45, 0.32, 0.24))
	mat.set_shader_parameter("shadow_tint", 0.52)
	var out := ShaderMaterial.new()
	out.shader = OUTLINE
	out.set_shader_parameter("outline_color", UiKit.INK)
	out.set_shader_parameter("outline_width", 0.045)
	mat.next_pass = out
	mi.material_override = mat
	mi.position = pos + Vector3(0, 0.1, 0)
	add_child(mi)


func _make_marble(pos: Vector3, s: float) -> Marble:
	var m := MARBLE_SCENE.instantiate() as Marble
	m.is_menu_preview = true
	m.freeze = true
	add_child(m)
	m.set_physics_process(false)
	m.collision_layer = 0
	m.collision_mask = 0
	m.position = pos
	m.scale = Vector3.ONE * s
	return m


func _refresh_marbles(slot: int) -> void:
	var cfg := GameConfig.get_player_config(slot)
	for m in [_home_marble, _deck_marble]:
		if m:
			m.apply_style(String(cfg.get("style_id", "trebol")), cfg.get("primary_color", Color.RED), cfg.get("secondary_color", Color.ORANGE))
	if _deck_marble:
		var tw := create_tween()
		_deck_marble.scale = Vector3.ONE * 1.5
		tw.tween_property(_deck_marble, "scale", Vector3.ONE * 1.3, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _rebuild_deck_tazos(deck: Array) -> void:
	for c in _deck_tazos.get_children():
		c.queue_free()
	for i in deck.size():
		var t := Tazo3D.new()
		t.setup(String(deck[i]))
		t.position = Vector3((i - 1) * 1.6, -absf(i - 1) * 0.3, 0.0)
		t.rotation_degrees = Vector3(72, 0, (i - 1) * 10.0)
		t.scale = Vector3.ONE * 0.8
		_deck_tazos.add_child(t)


func _process(delta: float) -> void:
	for m in [_home_marble, _deck_marble]:
		if m and m.sphere_mesh:
			var sp := float(_spin.get(m.get_instance_id(), 0.0))
			_spin[m.get_instance_id()] = maxf(0.0, sp - delta * sp * 2.5 - delta)
			m.sphere_mesh.rotate_y(delta * (1.2 + sp))
			m.sphere_mesh.rotate_x(delta * (0.4 + sp * 0.5))
	var tt := Time.get_ticks_msec() * 0.001
	if _home_marble:
		_home_marble.position.y = 1.5 + sin(tt * 1.4) * 0.14
	for i in _spinners.size():
		_spinners[i].position.y = 2.1 + sin(tt * 1.6 + i * 1.7) * 0.08
	if _deck_tazos:
		for i in _deck_tazos.get_child_count():
			var t := _deck_tazos.get_child(i) as Node3D
			t.position.y = -absf(i - 1) * 0.3 + sin(tt * 2.0 + i) * 0.07
			# se inclinan hacia el dedo/mouse (máx. ~20°) y se mecen solos: así el foil cambia de color
			var tgt := Vector3(72.0 + _lean.y * 16.0 + sin(tt * 0.8 + i) * 6.0, _lean.x * 20.0 + sin(tt * 0.6 + i * 2.0) * 9.0, (i - 1) * 10.0)
			t.rotation_degrees = t.rotation_degrees.lerp(tgt, minf(1.0, delta * 6.0))
	var vp := get_viewport()
	if vp:
		var vs := vp.get_visible_rect().size
		var mp := vp.get_mouse_position()
		var want := ((mp - vs * Vector2(0.5, 0.25)) / (vs * 0.5)).clamp(Vector2(-1, -1), Vector2(1, 1))
		_lean = _lean.lerp(want, minf(1.0, delta * 4.0))


# ------------------------------------------------------------------ UI
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# El proyecto filtra en "nearest" (fuente pixel del HUD): la UI del menú va suavizada
	_ui.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	layer.add_child(_ui)

	_pager = Control.new()
	_pager.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_pager)
	for i in SCREENS.size():
		var s := (SCREENS[i] as PackedScene).instantiate() as Control
		_pager.add_child(s)
		_screens.append(s)
	var home := _screens[1] as HomeScreen
	home.play_requested.connect(func() -> void:
		if GameConfig.match_type == "casual":
			_open_casual_map()
		else:
			Transition.go_to(GameConfig.get_match_scene()))
	if GameConfig.open_casual_map:
		GameConfig.open_casual_map = false
		_open_casual_map.call_deferred()
	home.config_changed.connect(func() -> void: (_screens[2] as DeckScreen).refresh())
	var deck := _screens[2] as DeckScreen
	deck.deck_changed.connect(_rebuild_deck_tazos)
	deck.skin_changed.connect(func(slot: int) -> void: _refresh_marbles(slot))
	deck.page_changed.connect(func(is_skin: bool) -> void:
		_deck_marble.visible = is_skin
		_deck_tazos.visible = not is_skin)

	# Barra superior: tu perfil (foto cuadrada + nombre) a la izquierda; a la derecha el engrane
	# de ajustes y abajo de él las canicas y las monedas.
	var top := HBoxContainer.new()
	top.name = "TopBar"
	# solo sus botones reciben toques; el hueco de abajo del perfil es del Inicio (Megáfono)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	_ui.add_child(top)
	_title = UiKit.label("", 44, Color.WHITE, 10)
	_title.visible = false
	top.add_child(_title)
	_profile_chip = ProfileChip.new()
	_profile_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_profile_chip.pressed.connect(func() -> void:
		UiKit.press_pop(_profile_chip)
		ProfileModal.open(_ui))
	top.add_child(_profile_chip)
	GameConfig.avatar_changed.connect(_profile_chip.refresh)
	GameConfig.points_changed.connect(func(_p: int) -> void: _profile_chip.refresh())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 2)
	top.add_child(right)
	var gear := UiKit.button("", UiKit.PANEL_SOLID, 20, 62)
	gear.custom_minimum_size = Vector2(66, 62)
	gear.size_flags_horizontal = Control.SIZE_SHRINK_END
	var gg := GearGlyph.new()
	gg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gear.add_child(gg)
	gear.pressed.connect(func() -> void:
		UiKit.press_pop(gear)
		SettingsModal.open(_ui))
	right.add_child(gear)
	_pill = UiKit.currency_pill("canica", str(GameConfig.marbles_bank))
	_pill.custom_minimum_size = Vector2(170, 50)
	right.add_child(_pill)
	GameConfig.marbles_bank_changed.connect(_on_bank_changed)
	var coin_pill := UiKit.currency_pill("moneda", str(GameConfig.monedas))
	coin_pill.custom_minimum_size = Vector2(170, 50)
	right.add_child(coin_pill)
	_coin_pill = coin_pill
	GameConfig.monedas_changed.connect(_on_monedas_changed)
	GameConfig.collection_changed.connect(_on_collection_changed)

	# Barra inferior de pestañas (fondo marino, pestaña activa resaltada)
	var bar_bg := Panel.new()
	bar_bg.name = "TabBarBg"
	var bsb := UiKit.box(Color(UiKit.NAVY, 0.92), 0, 0)
	bsb.corner_radius_top_left = 24
	bsb.corner_radius_top_right = 24
	bar_bg.add_theme_stylebox_override("panel", bsb)
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(bar_bg)
	var bar := HBoxContainer.new()
	bar.name = "TabBar"
	bar.add_theme_constant_override("separation", 8)
	_ui.add_child(bar)
	for i in TAB_NAMES.size():
		var b := UiKit.button_vertical(TAB_NAMES[i], UiKit.PANEL_SOLID, 20, TAB_BAR_H - 28.0, TAB_ICONS[i])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.25 if i == 1 else 1.0
		var idx := i
		b.pressed.connect(func() -> void: _go_to(idx))
		bar.add_child(b)
		_tab_btns.append(b)


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m := GameConfig.get_safe_margins(get_viewport(), 16.0, 40.0, 16.0, 16.0)
	var bar := _ui.get_node("TabBar") as HBoxContainer
	var bar_bg := _ui.get_node("TabBarBg") as Panel
	bar_bg.position = Vector2(0, vp.y - float(m["bottom"]) - TAB_BAR_H)
	bar_bg.size = Vector2(vp.x, TAB_BAR_H + float(m["bottom"]))
	bar.position = Vector2(float(m["left"]), bar_bg.position.y + 12.0)
	bar.size = Vector2(vp.x - float(m["left"]) - float(m["right"]), TAB_BAR_H - 20.0)
	var topbar := _ui.get_node("TopBar") as HBoxContainer
	topbar.position = Vector2(float(m["left"]) + 6.0, float(m["top"]))
	topbar.size = Vector2(vp.x - float(m["left"]) - float(m["right"]) - 6.0, TOP_BAR_H)
	var top := float(m["top"]) + TOP_BAR_H + 8.0
	var h := bar_bg.position.y - top - 14.0
	for i in _screens.size():
		var s := _screens[i]
		s.position = Vector2(vp.x * i + float(m["left"]), top)
		s.size = Vector2(vp.x - float(m["left"]) - float(m["right"]), h)
	_pager.position.x = -vp.x * tab


func _go_to(i: int, animate: bool = true) -> void:
	tab = clampi(i, 0, 2)
	var vp := get_viewport().get_visible_rect().size
	for k in _tab_btns.size():
		UiKit.style_button(_tab_btns[k], UiKit.YELLOW if k == tab else UiKit.PANEL_SOLID)
		_tab_btns[k].add_theme_font_size_override("font_size", 20)
	_title.text = TAB_TITLES[tab]
	if tab == 1:
		(_screens[1] as HomeScreen).refresh()
	var cam_pos := Vector3(SPOT_X[tab], 3.4, CAM_DIST)
	var look := Vector3(SPOT_X[tab], CAM_LOOK_Y[tab], 0.0)
	if _cam_tw and _cam_tw.is_valid():
		_cam_tw.kill()
	if not animate:
		_pager.position.x = -vp.x * tab
		_cam.position = cam_pos
		_cam.look_at(look)
		return
	_cam_tw = create_tween().set_parallel(true)
	_cam_tw.tween_property(_pager, "position:x", -vp.x * tab, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var from := _cam.position
	var from_look := from + (-_cam.global_transform.basis.z) * CAM_DIST
	_cam_tw.tween_method(func(t: float) -> void:
		_cam.position = from.lerp(cam_pos, t)
		_cam.look_at(from_look.lerp(look, t)), 0.0, 1.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _input(event: InputEvent) -> void:
	# Deslizar a izquierda/derecha cambia de pestaña (sin bloquear botones ni scroll)
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.index != 0:
			return
		if t.pressed:
			_touch_start = t.position
			# con una ventana encima (visor 3D, ficha, bolsa…) deslizar no cambia de pestaña
			_touching = get_tree().get_first_node_in_group("menu_modal") == null
		elif _touching:
			_touching = false
			if get_tree().get_first_node_in_group("menu_modal") != null:
				return
			var d := t.position - _touch_start
			if absf(d.x) > SWIPE_MIN and absf(d.y) < absf(d.x) * 0.6:
				_go_to(tab + (1 if d.x < 0 else -1))


## Tocar la canica (Inicio o Mazo) = como si le pegaras: brinca aplastándose, gira y suena el golpe.
const HIT_SFX := preload("res://assets/sfx/marble_hit.wav")
var _spin := {}           # id de canica -> giro extra que se va calmando
var _tap_start := Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch) or (event as InputEventScreenTouch).index != 0:
		return
	var t := event as InputEventScreenTouch
	if t.pressed:
		_tap_start = t.position
		return
	if t.position.distance_to(_tap_start) > 24.0 or _cam == null:
		return
	for m in [_home_marble, _deck_marble]:
		if m == null or not is_instance_valid(m) or _cam.is_position_behind(m.global_position):
			continue
		var c := _cam.unproject_position(m.global_position)
		var edge := _cam.unproject_position(m.global_position + _cam.global_transform.basis.x * m.scale.x * Marble.MARBLE_RADIUS)
		if t.position.distance_to(c) <= c.distance_to(edge) * 1.15:
			_poke_marble(m)
			get_viewport().set_input_as_handled()
			return


func _poke_marble(m: Marble) -> void:
	# se aplasta solo lo visual (escalar el cuerpo físico de forma desigual no le gusta a Jolt)
	var vis: Node3D = m.visual if m.visual else m
	var tw := vis.create_tween()
	tw.tween_property(vis, "scale", Vector3(1.22, 0.8, 1.22), 0.06)
	tw.tween_property(vis, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_spin[m.get_instance_id()] = 14.0
	var p := AudioStreamPlayer.new()
	p.stream = HIT_SFX
	p.pitch_scale = randf_range(0.9, 1.15)
	p.volume_db = -2.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	Input.vibrate_handheld(20)


func _exit_tree() -> void:
	UiKit.disconnect_from_config(self)


func _open_casual_map() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var map := CasualMap.new()
	map.tree_exited.connect(layer.queue_free)
	layer.add_child(map)


var _coin_pill: Control = null


func _on_bank_changed(v: int) -> void:
	if is_instance_valid(_pill):
		(_pill.get_node("Amount") as Label).text = str(v)


func _on_monedas_changed(v: int) -> void:
	if is_instance_valid(_coin_pill):
		(_coin_pill.get_node("Amount") as Label).text = str(v)


func _on_collection_changed() -> void:
	_rebuild_deck_tazos(GameConfig.get_player_deck(0))


## Botón de perfil: foto cuadrada con su nombre y puntos a la derecha. Al tocarlo, editas.
class ProfileChip extends Button:
	var _pic: FloatingHud.AvatarPic
	var _name: Label
	var _pts: Label

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(300, 112)
		var sb := UiKit.box(Color(0.06, 0.06, 0.20, 0.85), 18, 8)
		add_theme_stylebox_override("normal", sb)
		add_theme_stylebox_override("hover", sb)
		add_theme_stylebox_override("pressed", sb)
		_pic = FloatingHud.AvatarPic.new()
		_pic.position = Vector2(10, 10)
		_pic.size = Vector2(92, 92)
		add_child(_pic)
		_name = UiKit.label("", 30, Color.WHITE, 8)
		_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # nombre del jugador: no se traduce
		_name.position = Vector2(116, 14)
		_name.size = Vector2(180, 44)
		_name.clip_text = true
		add_child(_name)
		_pts = UiKit.label("", 20, UiKit.YELLOW, 6)
		_pts.position = Vector2(116, 58)
		_pts.size = Vector2(180, 30)
		add_child(_pts)
		var hint := UiKit.label("EDITAR", 15, UiKit.CREAM, 4)
		hint.position = Vector2(116, 82)
		add_child(hint)
		refresh()

	func refresh() -> void:
		_pic.tex = GameConfig.avatar_tex(GameConfig.avatar_id)
		_pic.queue_redraw()
		_name.text = GameConfig.user_name if GameConfig.user_name != "" else tr("SIN NOMBRE")
		_pts.text = tr("%d PTS · %s") % [GameConfig.arena_points, tr(GameConfig.get_arena_name())]


## Engrane dibujado (ícono de ajustes).
class GearGlyph extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5 + Vector2(0, -2)
		var ink := Color(0.05, 0.04, 0.05)
		var pts := PackedVector2Array()
		for i in range(48):
			var a := TAU * float(i) / 48.0
			var tooth := 1.0 if fposmod(float(i), 6.0) < 3.0 else 0.0
			pts.append(c + Vector2(cos(a), sin(a)) * (14.0 + tooth * 5.0))
		var outline := PackedVector2Array()
		for p in pts:
			outline.append(c + (p - c) * 1.18)
		draw_colored_polygon(outline, ink)
		draw_colored_polygon(pts, Color.WHITE)
		draw_circle(c, 7.5, ink)
		draw_circle(c, 4.5, UiKit.PANEL_SOLID)
