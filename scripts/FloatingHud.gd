extends MarginContainer
class_name FloatingHud

signal pause_pressed
signal tazo_pressed(slot_idx: int)

const PIXEL_FONT := preload("res://assets/fonts/PressStart2P-Regular.ttf")

const TEX_PAUSE := preload("res://assets/ui/icons/icon_pause.png")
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
	var _shield_rect: TextureRect = null
	var _name_label: Label = null
	var _pop_tween: Tween = null

	func _init(p_align_right: bool) -> void:
		align_right = p_align_right
		custom_minimum_size = Vector2(176.0, 80.0)
		size = Vector2(176.0, 80.0)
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

		_shield_rect = TextureRect.new()
		_shield_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shield_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_shield_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_shield_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_shield_rect.texture = TEX_SHIELD_ON
		_shield_rect.size = Vector2(36.0, 36.0)
		_shield_rect.position = Vector2(64.0, 35.0) if align_right else Vector2(74.0, 35.0)
		add_child(_shield_rect)

		_name_label = Label.new()
		_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name_label.add_theme_font_override("font", PIXEL_FONT)
		_name_label.add_theme_font_size_override("font_size", 12)
		_name_label.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
		_name_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08, 1.0))
		_name_label.add_theme_constant_override("outline_size", 7)
		_name_label.add_theme_color_override("font_shadow_color", Color(0.04, 0.03, 0.07, 0.7))
		_name_label.add_theme_constant_override("shadow_offset_y", 3)
		_name_label.size = Vector2(92.0, 26.0)
		_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if align_right else HORIZONTAL_ALIGNMENT_LEFT
		_name_label.position = Vector2(8.0, 10.0) if align_right else Vector2(74.0, 10.0)
		add_child(_name_label)

	func _draw() -> void:
		var ink := Color(0.05, 0.04, 0.08, 1.0)
		var plate := PackedVector2Array([
			Vector2(10.0, 10.0),
			Vector2(168.0, 6.0),
			Vector2(162.0, 66.0),
			Vector2(6.0, 70.0),
		])
		if align_right:
			plate = PackedVector2Array([
				Vector2(8.0, 6.0),
				Vector2(166.0, 10.0),
				Vector2(170.0, 70.0),
				Vector2(14.0, 66.0),
			])

		var shadow := PackedVector2Array()
		for pt in plate:
			shadow.append(pt + Vector2(4.0, 5.0))
		draw_colored_polygon(shadow, ink)

		var border := plate.duplicate()
		border.append(plate[0])
		if is_turn and not is_ko:
			draw_polyline(border, Color(1.0, 0.94, 0.35, 1.0), 8.5, true)

		var fill := badge_color if not is_ko else Color(0.28, 0.28, 0.34, 1.0)
		draw_colored_polygon(plate, fill)
		draw_polyline(border, ink, 4.0, true)

	func mark_ko(tag_text: String) -> void:
		is_turn = false
		is_ko = true
		_name_label.text = tag_text
		modulate.a = 0.54
		_avatar_rect.texture = TEX_AVATAR_KO
		_shield_rect.texture = TEX_SHIELD_BROKEN
		queue_redraw()


	func update_from_marble(m: Marble, tag_text: String, active_turn: bool) -> void:
		var turn_changed := is_turn != active_turn and active_turn and not m.is_eliminated
		is_turn = active_turn
		is_ko = m.is_eliminated
		badge_color = m.marble_color
		_name_label.text = tag_text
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
	_bag_holder.offset_top = -134.0
	_bag_holder.offset_bottom = -84.0

	_bag_icon = TextureRect.new()
	_bag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bag_icon.custom_minimum_size = Vector2(50.0, 50.0)
	_bag_icon.pivot_offset = Vector2(25.0, 25.0)
	_bag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bag_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bag_icon.texture = TEX_BAG
	_bag_holder.add_child(_bag_icon)

	_bank_label = Label.new()
	_bank_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bank_label.add_theme_font_override("font", PIXEL_FONT)
	_bank_label.add_theme_font_size_override("font_size", 18)
	_bank_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
	_bank_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08, 1.0))
	_bank_label.add_theme_constant_override("outline_size", 8)
	_bank_label.add_theme_color_override("font_shadow_color", Color(0.04, 0.03, 0.07, 0.7))
	_bank_label.add_theme_constant_override("shadow_offset_y", 3)
	_bank_label.text = "x%d" % GameConfig.marbles_bank
	_bag_holder.add_child(_bank_label)

	# Floating Top-Center Pause Button using AI-generated hexagon badge (explicit centered offsets)
	_pause_btn = Button.new()
	_pause_btn.custom_minimum_size = Vector2(78.0, 78.0)
	_pause_btn.pivot_offset = Vector2(39.0, 39.0)
	_pause_btn.flat = true
	var empty := StyleBoxEmpty.new()
	_pause_btn.add_theme_stylebox_override("normal", empty)
	_pause_btn.add_theme_stylebox_override("hover", empty)
	_pause_btn.add_theme_stylebox_override("pressed", empty)
	_pause_btn.add_theme_stylebox_override("focus", empty)
	_root_layer.add_child(_pause_btn)
	_pause_btn.anchor_left = 0.5
	_pause_btn.anchor_right = 0.5
	_pause_btn.anchor_top = 0.0
	_pause_btn.anchor_bottom = 0.0
	_pause_btn.offset_left = -39.0
	_pause_btn.offset_right = 39.0
	_pause_btn.offset_top = -2.0
	_pause_btn.offset_bottom = 76.0

	var pause_icon := TextureRect.new()
	pause_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pause_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pause_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	pause_icon.texture = TEX_PAUSE
	_pause_btn.add_child(pause_icon)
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
	_tazo_bar.tazo_denied.connect(_on_tazo_denied)

	# Aviso corto encima de la barra (por qué no se puede usar un Tazo)
	_toast = Label.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_theme_font_override("font", PIXEL_FONT)
	_toast.add_theme_font_size_override("font_size", 14)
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
	_toast.offset_top = -TazoBar.BAR_H - 40.0
	_toast.offset_bottom = -TazoBar.BAR_H - 12.0
	_toast.modulate.a = 0.0

	if not GameConfig.marbles_bank_changed.is_connected(update_bank_display):
		GameConfig.marbles_bank_changed.connect(update_bank_display)


func _on_pause_btn_down() -> void:
	if _pause_btn:
		_pause_btn.modulate = Color(0.82, 0.82, 0.88, 1.0)
		_pause_btn.scale = Vector2(0.92, 0.92)


func _on_pause_btn_up() -> void:
	if _pause_btn:
		_pause_btn.modulate = Color.WHITE
		_pause_btn.scale = Vector2.ONE


func _apply_safe_margins() -> void:
	var m := GameConfig.get_safe_margins(get_viewport(), 16.0, 52.0, 16.0, 28.0)
	add_theme_constant_override("margin_left", int(m["left"]))
	add_theme_constant_override("margin_top", int(m["top"]))
	add_theme_constant_override("margin_right", int(m["right"]))
	add_theme_constant_override("margin_bottom", int(m["bottom"]))


func update_bank_display(count: int) -> void:
	if _bank_label:
		_bank_label.text = "x%d" % count


func update_hud_state(active_marble: Marble, all_marbles: Array[Marble]) -> void:
	for i in range(_cards.size()):
		var card := _cards[i]
		if i < all_marbles.size():
			card.visible = true
			var tag := "J%d" % (i + 1)
			if GameConfig.game_mode == GameConfig.GameMode.VS_AI:
				tag = "TU" if i == 0 else "IA %d" % i
			if is_instance_valid(all_marbles[i]):
				var m := all_marbles[i]
				card.update_from_marble(m, tag, m == active_marble)
			else:
				card.mark_ko(tag)
		else:
			card.visible = false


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
