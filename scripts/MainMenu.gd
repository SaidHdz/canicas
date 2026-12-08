extends Node3D
class_name MainMenu

const MARBLE_SCENE := preload("res://scenes/Marble.tscn")
const GAME_SCENE_PATH := "res://scenes/Main.tscn"
const TOON_SHADER := preload("res://assets/shaders/toon_object.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")

const TEX_PLAY := preload("res://assets/ui/icons/icon_play.png")
const TEX_FIRE := preload("res://assets/ui/icons/icon_fire.png")
const TEX_PREV := preload("res://assets/ui/icons/icon_prev.png")
const TEX_NEXT := preload("res://assets/ui/icons/icon_next.png")
const TEX_MODE := preload("res://assets/ui/icons/icon_mode.png")
const TEX_PLAYERS := preload("res://assets/ui/icons/icon_players.png")
const TEX_AVATAR_READY := preload("res://assets/ui/icons/avatar_ready.png")

var selected_slot: int = 0
var preview_matona: bool = false
var _preview_marble: Marble = null
var _pop_tween: Tween = null
var _spin_speed: float = 1.35
var _dragging_spin: bool = false
var _last_drag_x: float = 0.0
var _swatch_btns: Array[Button] = []

@onready var showcase_pivot: Node3D = $ShowcasePivot
@onready var pedestal_mesh: MeshInstance3D = $ShowcasePivot/PedestalMesh
@onready var header_panel: PanelContainer = $UI/HeaderPanel
@onready var bottom_panel: PanelContainer = $UI/BottomPanel
@onready var subtitle_label: Label = $UI/HeaderPanel/HeaderRow/VBox/SubtitleLabel
@onready var bag_count_label: Label = $UI/HeaderPanel/HeaderRow/BagPill/BagCount

@onready var mode_btn: Button = $UI/BottomPanel/Margin/VBox/ModeRow/ModeButton
@onready var count_btn: Button = $UI/BottomPanel/Margin/VBox/ModeRow/CountButton
@onready var slot_box: HBoxContainer = $UI/BottomPanel/Margin/VBox/SlotRow
@onready var prev_style_btn: Button = $UI/BottomPanel/Margin/VBox/StyleRow/PrevStyleBtn
@onready var style_label: Label = $UI/BottomPanel/Margin/VBox/StyleRow/StyleInfo/StyleNameLabel
@onready var style_desc_label: Label = $UI/BottomPanel/Margin/VBox/StyleRow/StyleInfo/StyleDescLabel
@onready var next_style_btn: Button = $UI/BottomPanel/Margin/VBox/StyleRow/NextStyleBtn
@onready var color_name_label: Label = $UI/BottomPanel/Margin/VBox/ColorHeader/ColorNameLabel
@onready var fire_toggle_btn: Button = $UI/BottomPanel/Margin/VBox/ColorHeader/FirePreviewBtn
@onready var swatches_grid: GridContainer = $UI/BottomPanel/Margin/VBox/SwatchesGrid
@onready var play_btn: Button = $UI/BottomPanel/Margin/VBox/PlayButton


func _ready() -> void:
	Engine.time_scale = 1.0
	_apply_safe_area()
	if get_viewport() and not get_viewport().size_changed.is_connected(_apply_safe_area):
		get_viewport().size_changed.connect(_apply_safe_area)
	get_tree().create_timer(0.15).timeout.connect(_apply_safe_area)

	_style_pedestal()
	_spawn_preview_marble()
	_style_static_buttons()
	_build_slot_buttons()
	_build_color_swatches()

	mode_btn.pressed.connect(_on_mode_pressed)
	count_btn.pressed.connect(_on_count_pressed)
	prev_style_btn.pressed.connect(func() -> void: _cycle_style(-1))
	next_style_btn.pressed.connect(func() -> void: _cycle_style(1))
	fire_toggle_btn.pressed.connect(_on_fire_toggle)
	play_btn.pressed.connect(_on_play_pressed)
	if not GameConfig.marbles_bank_changed.is_connected(_on_marbles_bank_changed):
		GameConfig.marbles_bank_changed.connect(_on_marbles_bank_changed)

	_refresh_all_ui(true)


func _style_static_buttons() -> void:
	GameConfig.style_comic_button(mode_btn, Color(0.14, 0.72, 0.90), TEX_MODE, 46)
	GameConfig.style_comic_button(count_btn, Color(0.56, 0.28, 0.88), TEX_PLAYERS, 46)
	GameConfig.style_comic_button(play_btn, Color(0.14, 0.78, 0.36), TEX_PLAY, 56)
	_style_chevron_btn(prev_style_btn, TEX_PREV)
	_style_chevron_btn(next_style_btn, TEX_NEXT)


func _style_chevron_btn(btn: Button, icon_tex: Texture2D) -> void:
	if not btn:
		return
	var empty := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("focus", empty)
	btn.text = ""
	btn.icon = null
	var tex_rect: TextureRect = null
	for ch in btn.get_children():
		if ch is TextureRect:
			tex_rect = ch as TextureRect
			break
	if not tex_rect:
		tex_rect = TextureRect.new()
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		btn.add_child(tex_rect)
	tex_rect.texture = icon_tex
	if not btn.button_down.is_connected(_on_chevron_down):
		btn.button_down.connect(_on_chevron_down.bind(btn))
	if not btn.button_up.is_connected(_on_chevron_up):
		btn.button_up.connect(_on_chevron_up.bind(btn))


func _on_chevron_down(btn: Button) -> void:
	if btn:
		btn.modulate = Color(0.80, 0.80, 0.86, 1.0)


func _on_chevron_up(btn: Button) -> void:
	if btn:
		btn.modulate = Color.WHITE


func _apply_safe_area() -> void:
	var m := GameConfig.get_safe_margins(get_viewport(), 14.0, 50.0, 14.0, 26.0)
	if header_panel:
		header_panel.anchor_left = 0.0
		header_panel.anchor_right = 1.0
		header_panel.anchor_top = 0.0
		header_panel.anchor_bottom = 0.0
		var h := maxf(104.0, header_panel.offset_bottom - header_panel.offset_top)
		header_panel.offset_left = float(m["left"])
		header_panel.offset_right = -float(m["right"])
		header_panel.offset_top = float(m["top"])
		header_panel.offset_bottom = float(m["top"]) + h
	if bottom_panel:
		bottom_panel.anchor_left = 0.0
		bottom_panel.anchor_right = 1.0
		bottom_panel.anchor_top = 1.0
		bottom_panel.anchor_bottom = 1.0
		bottom_panel.offset_left = float(m["left"])
		bottom_panel.offset_right = -float(m["right"])
		bottom_panel.offset_bottom = -float(m["bottom"])
		bottom_panel.offset_top = -(float(m["bottom"]) + 612.0)


func _on_marbles_bank_changed(_new_total: int) -> void:
	if bag_count_label:
		bag_count_label.text = "x%d" % GameConfig.marbles_bank


func _style_pedestal() -> void:
	if not pedestal_mesh:
		return
	var out_mat := ShaderMaterial.new()
	out_mat.shader = OUTLINE_SHADER
	out_mat.set_shader_parameter("outline_color", Color(0.07, 0.06, 0.11, 1.0))
	out_mat.set_shader_parameter("outline_width", 0.045)

	var ped_mat := ShaderMaterial.new()
	ped_mat.shader = TOON_SHADER
	ped_mat.next_pass = out_mat
	ped_mat.set_shader_parameter("use_texture", false)
	ped_mat.set_shader_parameter("specular_size", 0.05)
	ped_mat.set_shader_parameter("shadow_tint", 0.52)
	ped_mat.set_shader_parameter("tint_color", Color(0.32, 0.28, 0.40, 1.0))
	pedestal_mesh.material_override = ped_mat


func _spawn_preview_marble() -> void:
	_preview_marble = MARBLE_SCENE.instantiate() as Marble
	_preview_marble.is_menu_preview = true
	_preview_marble.freeze = true
	showcase_pivot.add_child(_preview_marble)
	_preview_marble.set_physics_process(false)
	_preview_marble.collision_layer = 0
	_preview_marble.collision_mask = 0
	_preview_marble.position = Vector3(0.0, 1.15, 0.0)
	_preview_marble.scale = Vector3.ONE * 1.75


func _build_slot_buttons() -> void:
	for ch in slot_box.get_children():
		ch.queue_free()
	for i in range(4):
		var b := Button.new()
		b.custom_minimum_size = Vector2(0.0, 64.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 13)
		b.icon = TEX_AVATAR_READY
		b.add_theme_constant_override("icon_max_width", 36)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var slot_idx := i
		b.pressed.connect(func() -> void:
			selected_slot = slot_idx
			_refresh_all_ui(true)
		)
		slot_box.add_child(b)


func _build_color_swatches() -> void:
	_swatch_btns.clear()
	for ch in swatches_grid.get_children():
		ch.queue_free()

	for i in range(GameConfig.COLOR_PRESETS.size()):
		var preset: Dictionary = GameConfig.COLOR_PRESETS[i]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 60)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = ""
		GameConfig.style_comic_button(btn, preset["primary"], null, 0)

		var accent := ColorRect.new()
		accent.color = preset["secondary"]
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		accent.anchor_left = 0.64
		accent.anchor_top = 0.22
		accent.anchor_right = 0.86
		accent.anchor_bottom = 0.78
		btn.add_child(accent)

		var idx := i
		btn.pressed.connect(func() -> void:
			GameConfig.set_player_color_preset(selected_slot, idx)
			_refresh_all_ui(true)
		)
		swatches_grid.add_child(btn)
		_swatch_btns.append(btn)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var max_spin_y := bottom_panel.position.y if bottom_panel else 580.0
		if t.pressed and t.position.y < max_spin_y:
			_dragging_spin = true
			_last_drag_x = t.position.x
		elif not t.pressed:
			_dragging_spin = false
	elif event is InputEventScreenDrag and _dragging_spin:
		var d := event as InputEventScreenDrag
		var dx := d.position.x - _last_drag_x
		_last_drag_x = d.position.x
		if _preview_marble and _preview_marble.sphere_mesh:
			_preview_marble.sphere_mesh.rotate_y(dx * 0.018)


func _process(delta: float) -> void:
	if _preview_marble and _preview_marble.sphere_mesh and not _dragging_spin:
		_preview_marble.sphere_mesh.rotate_y(delta * _spin_speed)
		_preview_marble.sphere_mesh.rotate_x(delta * 0.42)


func _on_mode_pressed() -> void:
	var next_mode := (
		GameConfig.GameMode.LOCAL_MULTIPLAYER
		if GameConfig.game_mode == GameConfig.GameMode.VS_AI
		else GameConfig.GameMode.VS_AI
	)
	GameConfig.set_game_mode(next_mode)
	_refresh_all_ui(false)


func _on_count_pressed() -> void:
	GameConfig.set_player_count(2 if GameConfig.player_count >= 4 else (GameConfig.player_count + 1))
	if selected_slot >= GameConfig.player_count:
		selected_slot = GameConfig.player_count - 1
	_refresh_all_ui(true)


func _cycle_style(step_dir: int) -> void:
	var cfg := GameConfig.get_player_config(selected_slot)
	var cur_id := String(cfg.get("style_id", "trebol"))
	var cur_idx := 0
	for i in range(GameConfig.MARBLE_STYLES.size()):
		if GameConfig.MARBLE_STYLES[i]["id"] == cur_id:
			cur_idx = i
			break
	var next_idx := posmod(cur_idx + step_dir, GameConfig.MARBLE_STYLES.size())
	GameConfig.set_player_style(selected_slot, GameConfig.MARBLE_STYLES[next_idx]["id"])
	_refresh_all_ui(true)


func _on_fire_toggle() -> void:
	preview_matona = not preview_matona
	if _preview_marble:
		_preview_marble.is_matona = preview_matona
	_refresh_all_ui(false)


func _refresh_all_ui(pop_marble: bool) -> void:
	if bag_count_label:
		bag_count_label.text = "x%d" % GameConfig.marbles_bank
	if subtitle_label:
		subtitle_label.text = "EDICION Y ARENA"
	mode_btn.text = "1J VS IA" if GameConfig.game_mode == GameConfig.GameMode.VS_AI else "LOCAL"
	count_btn.text = "%d JUG" % GameConfig.player_count

	var slot_btns := slot_box.get_children()
	for i in range(slot_btns.size()):
		var b := slot_btns[i] as Button
		b.visible = i < GameConfig.player_count
		var tag := "IA%d" % i if GameConfig.is_slot_ai(i) else "J%d" % (i + 1)
		if i == 0 and GameConfig.game_mode == GameConfig.GameMode.VS_AI:
			tag = "TU"
		b.text = tag
		var scfg := GameConfig.get_player_config(i)
		var slot_bg: Color = scfg.get("primary_color", Color.RED) if i == selected_slot else Color(0.25, 0.24, 0.34)
		GameConfig.style_comic_button(b, slot_bg, TEX_AVATAR_READY, 36, 9.0)

	var cfg := GameConfig.get_player_config(selected_slot)
	var cur_style_id := String(cfg.get("style_id", "trebol"))
	var style_info: Dictionary = GameConfig.MARBLE_STYLES[0]
	for s in GameConfig.MARBLE_STYLES:
		if s["id"] == cur_style_id:
			style_info = s
			break

	style_label.text = String(style_info["name"])
	style_desc_label.text = String(style_info["desc"])

	var c_idx := int(cfg.get("color_index", 0))
	var active_preset := posmod(c_idx, GameConfig.COLOR_PRESETS.size())
	var preset: Dictionary = GameConfig.COLOR_PRESETS[active_preset]
	color_name_label.text = "COLOR: %s" % String(preset["name"])

	for s_idx in range(_swatch_btns.size()):
		var sb := _swatch_btns[s_idx].get_theme_stylebox("normal") as StyleBoxFlat
		if sb:
			sb.border_color = Color(1.0, 0.94, 0.35, 1.0) if s_idx == active_preset else Color(0.05, 0.04, 0.08, 1.0)

	fire_toggle_btn.text = "MATONA: ON" if preview_matona else "MATONA: OFF"
	GameConfig.style_comic_button(
		fire_toggle_btn,
		Color(0.94, 0.34, 0.12) if preview_matona else Color(0.26, 0.25, 0.35),
		TEX_FIRE,
		38
	)

	if _preview_marble:
		_preview_marble.apply_style(
			cur_style_id,
			cfg.get("primary_color", Color.RED),
			cfg.get("secondary_color", Color.ORANGE)
		)
		_preview_marble.is_matona = preview_matona
		if pop_marble:
			if _pop_tween and _pop_tween.is_valid():
				_pop_tween.kill()
			_pop_tween = create_tween()
			_preview_marble.scale = Vector3.ONE * 1.98
			_pop_tween.tween_property(_preview_marble, "scale", Vector3.ONE * 1.75, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_play_pressed() -> void:
	if _pop_tween and _pop_tween.is_valid():
		_pop_tween.kill()
	get_tree().change_scene_to_file(GAME_SCENE_PATH)
