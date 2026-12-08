extends Node

enum GameMode { VS_AI, LOCAL_MULTIPLAYER }
enum ControlType { HUMAN, AI }

const MARBLE_STYLES := [
	{"id": "trebol", "name": "TREBOL", "desc": "Cristal con petalos internos"},
	{"id": "cristalina", "name": "CRISTALINA", "desc": "Vidrio puro con burbujas"},
	{"id": "cromada", "name": "CROMADA", "desc": "Acero espejo metalico"},
	{"id": "rubi", "name": "FACETADA", "desc": "Gema tallada estilizada"},
	{"id": "lechera", "name": "LECHERA", "desc": "Porcelana marmoleada"},
	{"id": "galaxia", "name": "GALAXIA", "desc": "Nebulosa con destellos"},
	{"id": "ambar", "name": "AMBAR", "desc": "Resina translucida calida"},
]

const COLOR_PRESETS := [
	{"name": "CARMESI", "primary": Color(0.90, 0.14, 0.28), "secondary": Color(1.00, 0.62, 0.24)},
	{"name": "COBALTO", "primary": Color(0.16, 0.48, 0.96), "secondary": Color(0.52, 0.90, 1.00)},
	{"name": "ESMERALDA", "primary": Color(0.16, 0.78, 0.38), "secondary": Color(0.82, 1.00, 0.38)},
	{"name": "ORO SOLAR", "primary": Color(0.96, 0.72, 0.14), "secondary": Color(1.00, 0.96, 0.68)},
	{"name": "AMATISTA", "primary": Color(0.62, 0.22, 0.92), "secondary": Color(1.00, 0.42, 0.82)},
	{"name": "TURQUESA", "primary": Color(0.08, 0.78, 0.76), "secondary": Color(0.72, 1.00, 0.94)},
	{"name": "PLATA", "primary": Color(0.82, 0.86, 0.92), "secondary": Color(0.38, 0.46, 0.60)},
	{"name": "OBSIDIANA", "primary": Color(0.18, 0.18, 0.24), "secondary": Color(0.95, 0.36, 0.22)},
]

const DEFAULT_SLOT_NAMES := ["J1", "J2", "J3", "J4"]
const SAVE_PATH := "user://economy.cfg"

signal marbles_bank_changed(new_total: int)

var game_mode: GameMode = GameMode.VS_AI
var player_count: int = 4
var players: Array[Dictionary] = []
var marbles_bank: int = 12


func _ready() -> void:
	if players.is_empty():
		reset_default_players()
	load_economy()


func load_economy() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		marbles_bank = 12
		return
	marbles_bank = maxi(0, int(cfg.get_value("economy", "marbles_bank", 12)))

	# Preferencias de partida y personalización de cada slot
	game_mode = clampi(int(cfg.get_value("settings", "game_mode", GameMode.VS_AI)), 0, 1) as GameMode
	player_count = clampi(int(cfg.get_value("settings", "player_count", 4)), 2, 4)
	for i in range(players.size()):
		var section := "slot_%d" % i
		var style_id := String(cfg.get_value(section, "style_id", players[i]["style_id"]))
		if _is_valid_style(style_id):
			players[i]["style_id"] = style_id
		var color_idx := int(cfg.get_value(section, "color_index", players[i]["color_index"]))
		_apply_color_preset(i, color_idx)
		var deck: Array = cfg.get_value(section, "deck", players[i]["deck"])
		if _is_valid_deck(deck):
			players[i]["deck"] = deck.duplicate()
	_sync_control_types()


func save_economy() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("economy", "marbles_bank", marbles_bank)
	cfg.set_value("settings", "game_mode", int(game_mode))
	cfg.set_value("settings", "player_count", player_count)
	for i in range(players.size()):
		var section := "slot_%d" % i
		cfg.set_value(section, "style_id", players[i]["style_id"])
		cfg.set_value(section, "color_index", players[i]["color_index"])
		cfg.set_value(section, "deck", players[i]["deck"])
	cfg.save(SAVE_PATH)


func _is_valid_deck(deck: Array) -> bool:
	if deck.size() != 3:
		return false
	for id in deck:
		if not TazoDB.exists(String(id)):
			return false
	return true


func get_player_deck(slot_idx: int) -> Array:
	var deck: Array = get_player_config(slot_idx).get("deck", TazoDB.DEFAULT_DECK)
	return deck.duplicate() if _is_valid_deck(deck) else TazoDB.DEFAULT_DECK.duplicate()


func set_player_deck(slot_idx: int, deck: Array) -> void:
	if slot_idx < 0 or slot_idx >= players.size() or not _is_valid_deck(deck):
		return
	players[slot_idx]["deck"] = deck.duplicate()
	save_economy()


func _is_valid_style(style_id: String) -> bool:
	for s in MARBLE_STYLES:
		if s["id"] == style_id:
			return true
	return false


func set_player_count(count: int) -> void:
	player_count = clampi(count, 2, 4)
	save_economy()


func add_won_marbles(amount: int) -> void:
	if amount == 0:
		return
	marbles_bank = maxi(0, marbles_bank + amount)
	save_economy()
	marbles_bank_changed.emit(marbles_bank)


static func get_safe_margins(viewport: Viewport, min_l: float = 16.0, min_t: float = 52.0, min_r: float = 16.0, min_b: float = 28.0) -> Dictionary:
	var defaults := {"left": min_l, "top": min_t, "right": min_r, "bottom": min_b}
	if not viewport:
		return defaults
	var is_mobile := OS.has_feature("mobile") or OS.get_name() == "Android" or OS.get_name() == "iOS"
	if not is_mobile:
		return defaults
	var safe_rect := DisplayServer.get_display_safe_area()
	var win_size := DisplayServer.window_get_size()
	var vis_size := viewport.get_visible_rect().size
	if win_size.x <= 0 or win_size.y <= 0 or vis_size.x <= 0.0 or vis_size.y <= 0.0 or safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return defaults
	if safe_rect.position.x < 0 or safe_rect.position.y < 0 or safe_rect.position.x > win_size.x / 3 or safe_rect.position.y > win_size.y / 3:
		return defaults
	var sx := vis_size.x / float(win_size.x)
	var sy := vis_size.y / float(win_size.y)
	var safe_l := clampf(float(safe_rect.position.x) * sx, 0.0, 48.0)
	var safe_t := clampf(float(safe_rect.position.y) * sy, 0.0, 96.0)
	var safe_r := clampf(float(maxi(0, win_size.x - (safe_rect.position.x + safe_rect.size.x))) * sx, 0.0, 48.0)
	var safe_b := clampf(float(maxi(0, win_size.y - (safe_rect.position.y + safe_rect.size.y))) * sy, 0.0, 68.0)
	return {
		"left": maxf(min_l, safe_l + 10.0),
		"top": maxf(min_t, safe_t + 12.0),
		"right": maxf(min_r, safe_r + 10.0),
		"bottom": maxf(min_b, safe_b + 14.0),
	}


static func get_safe_top_margin(viewport: Viewport, min_margin: float = 48.0, extra_pad: float = 12.0) -> float:
	var m := get_safe_margins(viewport, 16.0, min_margin, 16.0, 28.0)
	return maxf(min_margin, float(m["top"]) + maxf(0.0, extra_pad - 12.0))


static func style_comic_button(btn: Button, bg: Color, icon_tex: Texture2D = null, icon_w: int = 36, h_pad: float = 14.0) -> void:
	if not btn:
		return
	var sb_n := StyleBoxFlat.new()
	sb_n.content_margin_left = h_pad
	sb_n.content_margin_top = 10.0
	sb_n.content_margin_right = h_pad
	sb_n.content_margin_bottom = 10.0
	sb_n.bg_color = bg
	sb_n.set_border_width_all(4)
	sb_n.border_color = Color(0.05, 0.04, 0.08, 1.0)
	sb_n.set_corner_radius_all(10)
	sb_n.shadow_color = Color(0.04, 0.03, 0.07, 0.92)
	sb_n.shadow_size = 1
	sb_n.shadow_offset = Vector2(3, 5)

	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = bg.lightened(0.14)

	var sb_p := sb_n.duplicate() as StyleBoxFlat
	sb_p.bg_color = bg.darkened(0.18)
	sb_p.content_margin_top = 12.0
	sb_p.content_margin_bottom = 8.0
	sb_p.shadow_offset = Vector2(1, 2)

	var sb_f := StyleBoxEmpty.new()

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("focus", sb_f)
	btn.add_theme_constant_override("icon_max_width", icon_w)
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if icon_tex != null:
		btn.icon = icon_tex


func reset_default_players() -> void:
	players.clear()
	var default_styles := ["rubi", "trebol", "cristalina", "cromada"]
	var default_colors := [0, 1, 2, 3]
	for i in range(4):
		var preset: Dictionary = COLOR_PRESETS[default_colors[i]]
		players.append({
			"id": i,
			"name": DEFAULT_SLOT_NAMES[i],
			"control": ControlType.HUMAN if i == 0 else ControlType.AI,
			"style_id": default_styles[i],
			"color_index": default_colors[i],
			"primary_color": preset["primary"],
			"secondary_color": preset["secondary"],
			"deck": TazoDB.DEFAULT_DECK.duplicate(),
		})
	_sync_control_types()


func set_game_mode(mode: GameMode) -> void:
	game_mode = mode
	_sync_control_types()
	save_economy()


func _sync_control_types() -> void:
	for i in range(players.size()):
		if game_mode == GameMode.LOCAL_MULTIPLAYER:
			players[i]["control"] = ControlType.HUMAN
			players[i]["name"] = "J%d" % (i + 1)
		else:
			players[i]["control"] = ControlType.HUMAN if i == 0 else ControlType.AI
			players[i]["name"] = "TU (J1)" if i == 0 else "BOT %d" % i


func set_player_style(slot_idx: int, style_id: String) -> void:
	if slot_idx < 0 or slot_idx >= players.size():
		return
	players[slot_idx]["style_id"] = style_id
	save_economy()


func set_player_color_preset(slot_idx: int, preset_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= players.size():
		return
	_apply_color_preset(slot_idx, preset_idx)
	save_economy()


func _apply_color_preset(slot_idx: int, preset_idx: int) -> void:
	var idx := posmod(preset_idx, COLOR_PRESETS.size())
	var preset: Dictionary = COLOR_PRESETS[idx]
	players[slot_idx]["color_index"] = idx
	players[slot_idx]["primary_color"] = preset["primary"]
	players[slot_idx]["secondary_color"] = preset["secondary"]


func get_player_config(slot_idx: int) -> Dictionary:
	if players.is_empty():
		reset_default_players()
	return players[clampi(slot_idx, 0, players.size() - 1)]


func is_slot_ai(slot_idx: int) -> bool:
	var cfg := get_player_config(slot_idx)
	return int(cfg.get("control", ControlType.AI)) == ControlType.AI
