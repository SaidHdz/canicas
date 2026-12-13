extends MarginContainer
class_name FloatingHud

signal pause_pressed
signal tazo_pressed(slot_idx: int)

const TEX_BAG := preload("res://assets/ui/icons/icon_bag.png")
const TEX_SHIELD_ON := preload("res://assets/ui/icons/icon_shield_on.png")
const TEX_SHIELD_BROKEN := preload("res://assets/ui/icons/icon_shield_broken.png")

const TEX_AVATAR_READY := preload("res://assets/ui/icons/avatar_ready.png")
const TEX_AVATAR_MATONA := preload("res://assets/ui/icons/avatar_matona.png")
const TEX_AVATAR_HURT := preload("res://assets/ui/icons/avatar_hurt.png")
const TEX_AVATAR_KO := preload("res://assets/ui/icons/avatar_ko.png")


class CornerPlayerCard extends Control:
	var align_right: bool = false
	var badge_color: Color = Color(0.90, 0.24, 0.28)
	var is_turn: bool = false
	var is_ko: bool = false

	var _avatar_rect: TextureRect = null
	var _photo: AvatarPic = null
	var _shield_rect: TextureRect = null
	var _name_label: Label = null
	var _score_label: Label = null   # billar: el nombre va arriba (se achica para caber) y los puntos abajo
	var _name_max := 26
	var _pop_tween: Tween = null

	func _init(p_align_right: bool) -> void:
		align_right = p_align_right
		custom_minimum_size = Vector2(176.0, 80.0)
		size = Vector2(176.0, 80.0)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pivot_offset = Vector2(88.0, 40.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

		_avatar_rect = TextureRect.new()
		_avatar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_avatar_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_avatar_rect.texture = TEX_AVATAR_READY
		_avatar_rect.size = Vector2(62.0, 62.0)
		_avatar_rect.position = Vector2(106.0, 9.0) if align_right else Vector2(8.0, 9.0)
		add_child(_avatar_rect)
		_avatar_rect.visible = false  # avatares cartoon apagados por ahora

		_shield_rect = TextureRect.new()
		_shield_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shield_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_shield_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_shield_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_shield_rect.texture = TEX_SHIELD_ON
		_shield_rect.size = Vector2(36.0, 36.0)
		_shield_rect.position = Vector2(64.0, 35.0) if align_right else Vector2(74.0, 35.0)
		add_child(_shield_rect)
		_shield_rect.visible = false

		_name_label = Label.new()
		_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name_label.add_theme_font_override("font", UiKit.FONT)
		_name_label.add_theme_font_size_override("font_size", 26)
		_name_label.add_theme_color_override("font_color", Color.WHITE)
		_name_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.05, 1.0))
		_name_label.add_theme_constant_override("outline_size", 8)
		_name_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.05, 0.8))
		_name_label.add_theme_constant_override("shadow_offset_y", 3)
		_name_label.size = Vector2(156.0, 60.0)
		_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_name_label.position = Vector2(10.0, 4.0)
		_name_label.clip_text = true
		add_child(_name_label)

		_score_label = _name_label.duplicate() as Label
		_score_label.visible = false
		add_child(_score_label)

		_photo = AvatarPic.new()
		_photo.size = Vector2(70.0, 70.0)
		_photo.pivot_offset = Vector2(35.0, 35.0)
		_photo.position = Vector2(size.x - 64.0, -14.0) if align_right else Vector2(-6.0, -6.0)
		_photo.round_pic = true
		_photo.visible = false
		add_child(_photo)

	## Cuánto puede crecer la tarjeta a lo ancho cuando el nombre no cabe a una letra que se lea
	## (la de arriba crece hacia la derecha; la de abajo hacia la izquierda). on_grow avisa cuánto creció.
	var extra_max := 0.0
	var on_grow: Callable
	var _grown := 0.0
	const READ_SIZE := 19       # letra mínima cómoda para el nombre; abajo de eso, la tarjeta crece

	## Pone la foto de perfil y recorre el nombre para que no la tape.
	func set_photo(t: Texture2D) -> void:
		_photo.tex = t
		_photo.visible = t != null
		_photo.queue_redraw()
		if t != null:
			_name_max = 22
			_name_label.add_theme_font_size_override("font_size", 22)
			_name_label.size = Vector2(108.0 + _grown, 60.0)
			_name_label.position = Vector2(6.0, 8.0) if align_right else Vector2(62.0, 8.0)
			_layout_text()

	## Nombre + puntos en dos renglones (nombres largos se achican en vez de cortarse).
	func set_name_score(n: String, score: int) -> void:
		if _name_label.text == n and _score_label.visible and _score_label.text == str(score):
			return
		_name_label.text = n
		_score_label.text = str(score)
		_score_label.visible = true
		_layout_text()

	## Un solo texto (modos de un jugador: TIROS 5, NIVEL 3...).
	func set_single(t: String) -> void:
		_name_label.text = t
		_score_label.visible = false
		_layout_text()

	func _grow_to(g: float) -> void:
		g = clampf(g, 0.0, extra_max)
		if is_equal_approx(g, _grown):
			return
		var dg := g - _grown
		_grown = g
		if align_right:
			offset_left -= dg
			_photo.position.x += dg     # la foto va pegada a la orilla derecha
		else:
			offset_right += dg
		_name_label.size.x += dg
		_score_label.size.x += dg
		queue_redraw()
		if on_grow.is_valid():
			on_grow.call(g)

	func _layout_text() -> void:
		if extra_max > 0.0 and _score_label.visible:
			var need := UiKit.FONT.get_string_size(_name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, READ_SIZE).x + 10.0
			_grow_to(need - (_name_label.size.x - _grown))
		var x := _name_label.position.x
		var w := _name_label.size.x
		if _score_label.visible:
			_name_label.position.y = 7.0
			_name_label.size = Vector2(w, 32.0)
			_score_label.position = Vector2(x, 36.0)
			_score_label.size = Vector2(w, 34.0)
			_score_label.add_theme_font_size_override("font_size", 28 if _name_max >= 26 else 26)
			_fit(_name_label, 22 if _name_max < 26 else 24, 12)
		else:
			_name_label.position.y = 8.0 if _name_max < 26 else 4.0
			_name_label.size = Vector2(w, 60.0)
			_fit(_name_label, _name_max, 14)

	## Achica la letra hasta que el texto quepa a lo ancho.
	static func _fit(l: Label, max_s: int, min_s: int) -> void:
		var s := max_s
		while s > min_s and UiKit.FONT.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x + 10.0 > l.size.x:
			s -= 1
		l.add_theme_font_size_override("font_size", s)

	func _draw() -> void:
		# Placa con el mismo trazo de plumón que los botones del menú (textura teñida)
		var plate := Rect2(Vector2(2.0, 2.0), size - Vector2(4.0, 4.0))
		if is_turn and not is_ko:
			var glow := StyleBoxFlat.new()
			glow.bg_color = UiKit.YELLOW
			glow.set_corner_radius_all(22)
			draw_style_box(glow, plate.grow(4.0))
		var fill := badge_color if not is_ko else Color(0.36, 0.36, 0.44, 1.0)
		draw_style_box(UiKit.skin_box(fill), plate)

	func mark_ko(tag_text: String) -> void:
		is_turn = false
		is_ko = true
		set_single(tag_text)
		modulate.a = 0.54
		_avatar_rect.texture = TEX_AVATAR_KO
		_shield_rect.texture = TEX_SHIELD_BROKEN
		queue_redraw()


	func update_from_marble(m: Marble, tag_text: String, active_turn: bool) -> void:
		var turn_changed := is_turn != active_turn and active_turn and not m.is_eliminated
		is_turn = active_turn
		is_ko = m.is_eliminated
		badge_color = m.marble_color
		if not _score_label.visible:
			set_single(tag_text)
		modulate.a = 0.54 if is_ko else 1.0

		if is_ko:
			_avatar_rect.texture = TEX_AVATAR_KO
		elif m.is_matona:
			_avatar_rect.texture = TEX_AVATAR_MATONA
		elif not m.has_shield or m.stun_turns > 0:
			_avatar_rect.texture = TEX_AVATAR_HURT
		else:
			_avatar_rect.texture = TEX_AVATAR_READY

		_shield_rect.texture = TEX_SHIELD_ON if (m.has_shield and not is_ko) else TEX_SHIELD_BROKEN
		queue_redraw()

		if turn_changed:
			if _pop_tween and _pop_tween.is_valid():
				_pop_tween.kill()
			scale = Vector2(1.16, 1.16)
			_pop_tween = create_tween()
			_pop_tween.tween_property(self, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Foto de perfil: marco de tinta con borde crema, un poquito chueca (estampa pegada).
class AvatarPic extends Control:
	var tex: Texture2D = null
	var selected := false
	var round_pic := false
	var locked := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if tex == null:
			return
		var r := Rect2(Vector2.ZERO, size)
		if round_pic:
			_draw_round(r)
			return
		if selected:
			var glow := StyleBoxFlat.new()
			glow.bg_color = UiKit.YELLOW
			glow.set_corner_radius_all(14)
			draw_style_box(glow, r.grow(7.0))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.04, 0.05)
		sb.set_corner_radius_all(10)
		draw_style_box(sb, r.grow(2.0))
		var inner := r.grow(-3.0)
		var cream := StyleBoxFlat.new()
		cream.bg_color = Color(0.98, 0.94, 0.84)
		cream.set_corner_radius_all(8)
		draw_style_box(cream, inner)
		draw_texture_rect(tex, inner.grow(-3.0), false, Color(0.42, 0.42, 0.48) if locked else Color.WHITE)
		if locked:
			_draw_lock(r)

	func _draw_round(r: Rect2) -> void:
		var c := r.get_center()
		var rad := minf(r.size.x, r.size.y) * 0.5
		if selected:
			draw_circle(c, rad + 6.0, UiKit.YELLOW)
		draw_circle(c, rad + 1.5, Color(0.05, 0.04, 0.05))
		draw_circle(c, rad - 2.0, Color(0.98, 0.94, 0.84))
		var pr := rad - 5.0
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in range(40):
			var a := TAU * float(i) / 40.0
			var d := Vector2(cos(a), sin(a))
			pts.append(c + d * pr)
			uvs.append(Vector2(0.5, 0.5) + d * 0.5)
		draw_colored_polygon(pts, Color(0.42, 0.42, 0.48) if locked else Color.WHITE, uvs, tex)
		if locked:
			_draw_lock(r)

	## Candado simple dibujado (foto bloqueada).
	func _draw_lock(r: Rect2) -> void:
		var c := r.get_center() + Vector2(0, 4)
		var ink := Color(0.05, 0.04, 0.05)
		draw_arc(c + Vector2(0, -9), 9.0, PI, TAU, 16, ink, 7.0)
		draw_arc(c + Vector2(0, -9), 9.0, PI, TAU, 16, UiKit.YELLOW, 3.5)
		var body := Rect2(c + Vector2(-13, -6), Vector2(26, 20))
		draw_rect(body.grow(2.5), ink)
		draw_rect(body, UiKit.YELLOW)


## Dos barras blancas con contorno de tinta (ícono de pausa).
class PauseGlyph extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5 + Vector2(2.0, 0.0)
		for dx in [-10.0, 10.0]:
			var r := Rect2(c + Vector2(dx - 6.0, -15.0), Vector2(12.0, 30.0))
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color.WHITE
			sb.set_corner_radius_all(4)
			sb.set_border_width_all(3)
			sb.border_color = Color(0.05, 0.04, 0.05)
			sb.expand_margin_left = 1.5
			sb.expand_margin_right = 1.5
			sb.expand_margin_top = 1.5
			sb.expand_margin_bottom = 1.5
			draw_style_box(sb, r)


var _root_layer: Control = null
var _cards: Array[CornerPlayerCard] = []
var _bag_holder: HBoxContainer = null
var _bag_icon: TextureRect = null
var _bank_label: Label = null
var _pause_btn: Button = null
var _bag_tween: Tween = null
var _tazo_bar: TazoBar = null
var _toast: Label = null
var _toast_tween: Tween = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_apply_safe_margins()
	if get_viewport() and not get_viewport().size_changed.is_connected(_apply_safe_margins):
		get_viewport().size_changed.connect(_apply_safe_margins)
	get_tree().create_timer(0.15).timeout.connect(_apply_safe_margins)

	_root_layer = Control.new()
	_root_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_layer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_root_layer)

	# 4-Corner Player / AI Cards with explicit negative/positive anchor offsets so NONE clip off-screen:
	# Slot 0 ("TU"/"J1") -> Bottom-Right, Slot 1 -> Top-Left, Slot 2 -> Top-Right, Slot 3 -> Bottom-Left
	const CARD_W := 176.0
	const CARD_H := 80.0
	var corner_specs := [
		{"ax": 1.0, "ay": 1.0, "ox0": -CARD_W, "ox1": 0.0, "oy0": -CARD_H, "oy1": 0.0, "right": true},   # Slot 0: Bottom-Right
		{"ax": 0.0, "ay": 0.0, "ox0": 0.0, "ox1": CARD_W, "oy0": 0.0, "oy1": CARD_H, "right": false},    # Slot 1: Top-Left
		{"ax": 1.0, "ay": 0.0, "ox0": -CARD_W, "ox1": 0.0, "oy0": 0.0, "oy1": CARD_H, "right": true},    # Slot 2: Top-Right
		{"ax": 0.0, "ay": 1.0, "ox0": 0.0, "ox1": CARD_W, "oy0": -CARD_H, "oy1": 0.0, "right": false},   # Slot 3: Bottom-Left
	]
	for i in range(4):
		var c: Dictionary = corner_specs[i]
		var card := CornerPlayerCard.new(bool(c["right"]))
		_root_layer.add_child(card)
		card.anchor_left = float(c["ax"])
		card.anchor_right = float(c["ax"])
		card.anchor_top = float(c["ay"])
		card.anchor_bottom = float(c["ay"])
		card.offset_left = float(c["ox0"])
		card.offset_right = float(c["ox1"])
		card.offset_top = float(c["oy0"])
		card.offset_bottom = float(c["oy1"])
		_cards.append(card)

	# Marble Economy Bag widget docked cleanly directly above Slot 0 (Bottom-Right)
	_bag_holder = HBoxContainer.new()
	_bag_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bag_holder.add_theme_constant_override("separation", 6)
	_bag_holder.alignment = BoxContainer.ALIGNMENT_END
	_root_layer.add_child(_bag_holder)
	_bag_holder.anchor_left = 1.0
	_bag_holder.anchor_right = 1.0
	_bag_holder.anchor_top = 1.0
	_bag_holder.anchor_bottom = 1.0
	_bag_holder.offset_left = -176.0
	_bag_holder.offset_right = -4.0
	_bag_holder.offset_top = -148.0
	_bag_holder.offset_bottom = -88.0

	# Píldora de canicas como la del menú; su ícono es el destino de las canicas que vuelan
	var pill := UiKit.currency_pill("canica", "%d" % GameConfig.marbles_bank)
	pill.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bag_holder.add_child(pill)
	_bank_label = pill.get_node("Amount") as Label
	for c in pill.get_children():
		if c is TextureRect:
			_bag_icon = c
	_bag_icon.pivot_offset = _bag_icon.size * 0.5

	# Botón de pausa: mismo botón de plumón del menú, con dos barras dibujadas
	_pause_btn = UiKit.button("", UiKit.BLUE, 24, 80.0)
	_pause_btn.custom_minimum_size = Vector2(84.0, 80.0)
	_pause_btn.pivot_offset = Vector2(42.0, 40.0)
	_root_layer.add_child(_pause_btn)
	_pause_btn.anchor_left = 0.5
	_pause_btn.anchor_right = 0.5
	_pause_btn.anchor_top = 0.0
	_pause_btn.anchor_bottom = 0.0
	_pause_btn.offset_left = -42.0
	_pause_btn.offset_right = 42.0
	_pause_btn.offset_top = -2.0
	_pause_btn.offset_bottom = 78.0
	var glyph := PauseGlyph.new()
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.offset_bottom = -8.0
	_pause_btn.add_child(glyph)
	_pause_btn.button_down.connect(_on_pause_btn_down)
	_pause_btn.button_up.connect(_on_pause_btn_up)
	_pause_btn.pressed.connect(func() -> void: pause_pressed.emit())

	# Barra de Tazos: abajo al centro, entre las tarjetas de esquina (zona del pulgar)
	_tazo_bar = TazoBar.new()
	_root_layer.add_child(_tazo_bar)
	_tazo_bar.anchor_left = 0.5
	_tazo_bar.anchor_right = 0.5
	_tazo_bar.anchor_top = 1.0
	_tazo_bar.anchor_bottom = 1.0
	_tazo_bar.offset_left = -TazoBar.BAR_W * 0.5
	_tazo_bar.offset_right = TazoBar.BAR_W * 0.5
	_tazo_bar.offset_top = -TazoBar.BAR_H
	_tazo_bar.offset_bottom = 0.0
	_tazo_bar.visible = false
	_tazo_bar.tazo_pressed.connect(func(idx: int) -> void: tazo_pressed.emit(idx))
	# nombres largos: la tarjeta del rival (arriba) crece a la derecha; la tuya (abajo) a la izquierda y
	# la barra de Tazos se recorre lo necesario para no encimarse
	_cards[1].extra_max = 84.0
	_cards[0].extra_max = 72.0
	_cards[0].on_grow = func(g: float) -> void:
		var shift := maxf(0.0, g - 12.0)
		_tazo_bar.offset_left = -TazoBar.BAR_W * 0.5 - shift
		_tazo_bar.offset_right = TazoBar.BAR_W * 0.5 - shift
	_tazo_bar.tazo_denied.connect(_on_tazo_denied)

	# Aviso corto encima de la barra (por qué no se puede usar un Tazo)
	_toast = Label.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_override("font", UiKit.FONT)
	_toast.add_theme_font_size_override("font_size", 26)
	_toast.add_theme_color_override("font_color", Color(1.0, 0.92, 0.40))
	_toast.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08, 1.0))
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root_layer.add_child(_toast)
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_left = -200.0
	_toast.offset_right = 200.0
	_toast.offset_top = -TazoBar.BAR_H - 48.0
	_toast.offset_bottom = -TazoBar.BAR_H - 12.0
	_toast.modulate.a = 0.0

	if not GameConfig.marbles_bank_changed.is_connected(update_bank_display):
		GameConfig.marbles_bank_changed.connect(update_bank_display)


func _on_pause_btn_down() -> void:
	pass


func _on_pause_btn_up() -> void:
	pass


func _apply_safe_margins() -> void:
	var m := GameConfig.get_safe_margins(get_viewport(), 16.0, 52.0, 16.0, 28.0)
	add_theme_constant_override("margin_left", int(m["left"]))
	add_theme_constant_override("margin_top", int(m["top"]))
	add_theme_constant_override("margin_right", int(m["right"]))
	add_theme_constant_override("margin_bottom", int(m["bottom"]))


func update_bank_display(count: int) -> void:
	if _bank_label:
		_bank_label.text = "%d" % count


func update_hud_state(active_marble: Marble, all_marbles: Array[Marble]) -> void:
	for i in range(_cards.size()):
		var card := _cards[i]
		if i < all_marbles.size():
			card.visible = true
			var tag := tr("J%d") % (i + 1)
			if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
				tag = tr("TU") if i == 0 else (GameConfig.ai_rival_name().left(8) if all_marbles.size() == 2 else tr("IA %d") % i)
			if is_instance_valid(all_marbles[i]):
				var m := all_marbles[i]
				card.update_from_marble(m, tag, m == active_marble)
			else:
				card.mark_ko(tag)
		else:
			card.visible = false


## Foto de perfil en la tarjeta i (null la quita).
func set_avatar(i: int, t: Texture2D) -> void:
	if i >= 0 and i < _cards.size():
		_cards[i].set_photo(t)


## La píldora de canicas sube a la esquina de arriba a la derecha (abajo va el botón de frases).
func move_bank_to_top() -> void:
	_bag_holder.anchor_top = 0.0
	_bag_holder.anchor_bottom = 0.0
	_bag_holder.offset_top = 6.0
	_bag_holder.offset_bottom = 66.0


## Texto libre en la tarjeta de un jugador (p. ej. "TÚ  3" en el billar).
func set_card_text(i: int, text: String) -> void:
	if i >= 0 and i < _cards.size():
		_cards[i].set_single(text)


func set_card_name_score(i: int, n: String, score: int) -> void:
	if i >= 0 and i < _cards.size():
		_cards[i].set_name_score(n, score)


func get_bag_screen_center() -> Vector2:
	if _bag_icon:
		return _bag_icon.global_position + _bag_icon.size * 0.5
	var vp := get_viewport().get_visible_rect().size if get_viewport() else Vector2(720.0, 1280.0)
	return Vector2(vp.x - 100.0, vp.y - 120.0)


func pulse_bag() -> void:
	if not _bag_icon:
		return
	if _bag_tween and _bag_tween.is_valid():
		_bag_tween.kill()
	_bag_icon.scale = Vector2(1.36, 1.36)
	_bag_tween = create_tween()
	_bag_tween.tween_property(_bag_icon, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func update_tazo_bar(viewer: Marble, interactive: bool, used_tazo_id: String) -> void:
	if _tazo_bar:
		_tazo_bar.refresh(viewer, interactive, used_tazo_id)


func pulse_adrenaline() -> void:
	if _tazo_bar:
		_tazo_bar.pulse()


## true si el punto toca un control del HUD (Tazos o pausa) y no debe iniciar un tiro.
func is_screen_point_on_controls(screen_pos: Vector2) -> bool:
	if _tazo_bar and _tazo_bar.is_point_on_chip(screen_pos):
		return true
	if _pause_btn and _pause_btn.get_global_rect().has_point(screen_pos):
		return true
	return false


func _on_tazo_denied(_slot_idx: int, reason: String) -> void:
	if not _toast:
		return
	_toast.text = reason
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(0.9)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.25)
