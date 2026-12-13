extends Control
class_name SeasonPassPanel
## VISTA PREVIA del pase de temporada (todavía no funciona: no hay puntos, ni compra, ni se cobra nada).
## Arriba el nombre de la temporada y la barra de nivel; abajo el camino de niveles con dos carriles:
## GRATIS a la izquierda y PASE MALDITO (de paga) a la derecha, con candado. Los premios son cosas
## que ya existen en el juego: canicas, monedas, bolsas, skins, envases y festejos. El último premio
## del pase es una skin exclusiva de la temporada (por ahora "???").

signal closed

const SEASON_NAME := "LA RANCIA"
const SEASON_N := 1
const COL_FREE := Color(0.29, 0.55, 0.60)
const COL_GOLD := Color(0.98, 0.70, 0.22)
const COL_PANEL := Color(0.15, 0.10, 0.21)
const CELL_W := 248.0
const CELL_H := 150.0
const SPINE_W := 92.0

## Un premio por nivel en cada carril. tipo: canicas / monedas / bolsa / skin / envase / festejo / secreto
const TIERS := [
	[{"canicas": 50}, {"skin": "lumbre"}],
	[{"bolsa": "chica"}, {"monedas": 10}],
	[{"canicas": 80}, {"envase": "ziploc"}],
	[{"skin": "aguita"}, {"festejo": "scuba"}],
	[{"bolsa": "mediana"}, {"bolsa": "familiar"}],
	[{"canicas": 120}, {"skin": "pecera"}],
	[{"monedas": 5}, {"envase": "papas"}],
	[{"bolsa": "mediana"}, {"festejo": "nuclear"}],
	[{"canicas": 150}, {"skin": "galaxia"}],
	[{"skin": "lunares"}, {"envase": "calcetin"}],
	[{"bolsa": "familiar"}, {"monedas": 25}],
	[{"canicas": 250}, {"secreto": true}],
]

var _panel: PanelContainer


static func open(parent: Control) -> SeasonPassPanel:
	var p := SeasonPassPanel.new()
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.88)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 16
	_panel.offset_right = -16
	_panel.offset_top = 70
	_panel.offset_bottom = -40
	_panel.add_theme_stylebox_override("panel", UiKit.box(COL_PANEL, 26, 18, 5, UiKit.NAVY))
	add_child(_panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	_panel.add_child(body)
	body.add_child(_header())
	body.add_child(_level_row())
	body.add_child(_lane_titles())
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	DragScroll.attach(sc)
	var track := VBoxContainer.new()
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.add_theme_constant_override("separation", 0)
	sc.add_child(track)
	for i in TIERS.size():
		track.add_child(_tier_row(i, TIERS[i][0], TIERS[i][1]))
	body.add_child(_footer())
	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.94
	await get_tree().process_frame
	_panel.pivot_offset = _panel.size * 0.5
	var tw := _panel.create_tween().set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ arriba

func _header() -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.box(Color(0.42, 0.16, 0.30), 20, 14, 4, UiKit.NAVY))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	box.add_child(v)
	var top := UiKit.label(tr("TEMPORADA %d") % SEASON_N, 22, UiKit.CREAM, 6)
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(top)
	var t := UiKit.label(SEASON_NAME, 52, UiKit.YELLOW, 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UiKit.label("PREMIOS NUEVOS CADA TEMPORADA", 18, Color.WHITE, 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(1, 1, 1, 0.8)
	v.add_child(sub)
	# sello de PRÓXIMAMENTE encima de la esquina, chueco
	var stamp := UiKit.tag(tr("PRÓXIMAMENTE"), UiKit.CORAL, 20)
	stamp.top_level = false
	stamp.rotation_degrees = -8.0
	stamp.position = Vector2(-6, -18)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = Vector2.ZERO
	holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	holder.add_child(stamp)
	box.add_child(holder)
	return box


func _level_row() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var badge := _LevelBadge.new()
	badge.level = 0
	badge.custom_minimum_size = Vector2(76, 76)
	h.add_child(badge)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	h.add_child(v)
	var cap := UiKit.label("JUEGA PARTIDAS PARA SUBIR DE NIVEL", 19, Color.WHITE, 6)
	v.add_child(cap)
	var bar := DailyPanel._Bar.new()
	bar.custom_minimum_size = Vector2(0, 30)
	bar.ratio = 0.0
	bar.text = tr("%d / %d PUNTOS") % [0, 100]
	v.add_child(bar)
	var hint := UiKit.label("JUGAR DA 10 · GANAR DA 25 · MISIÓN DIARIA DA 40", 15, UiKit.CREAM, 5)
	hint.modulate = Color(1, 1, 1, 0.75)
	v.add_child(hint)
	return h


func _lane_titles() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	var f := UiKit.tag(tr("GRATIS"), COL_FREE, 22)
	f.custom_minimum_size = Vector2(CELL_W, 0)
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(f.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(f)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(SPINE_W, 0)
	h.add_child(gap)
	var p := UiKit.tag(tr("PASE MALDITO"), COL_GOLD.darkened(0.1), 22)
	p.custom_minimum_size = Vector2(CELL_W, 0)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(p.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(p)
	return h


# ------------------------------------------------------------------ camino

func _tier_row(i: int, free: Dictionary, paid: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	h.custom_minimum_size = Vector2(0, CELL_H + 14)
	h.add_child(_cell(free, false))
	var sp := _Spine.new()
	sp.level = i + 1
	sp.first = i == 0
	sp.last = i == TIERS.size() - 1
	sp.custom_minimum_size = Vector2(SPINE_W, CELL_H + 14)
	h.add_child(sp)
	h.add_child(_cell(paid, true))
	return h


func _cell(r: Dictionary, paid: bool) -> Control:
	var wrap := MarginContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("margin_top", 7)
	wrap.add_theme_constant_override("margin_bottom", 7)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(CELL_W, CELL_H)
	var bg := Color(0.24, 0.17, 0.32) if not paid else Color(0.30, 0.20, 0.16)
	if r.has("secreto"):
		bg = Color(0.40, 0.14, 0.22)
	p.add_theme_stylebox_override("panel", UiKit.box(bg, 16, 6, 4, COL_GOLD.darkened(0.25) if paid else UiKit.NAVY))
	wrap.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var art := _art(r, 96.0)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(art)
	var name := UiKit.label(_reward_name(r), 18, UiKit.YELLOW if r.has("secreto") else Color.WHITE, 6)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.clip_text = true
	v.add_child(name)
	if paid:
		var lock := _Lock.new()
		lock.custom_minimum_size = Vector2(34, 40)
		lock.size = Vector2(34, 40)
		lock.position = Vector2(CELL_W - 44, 6)
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		holder.add_child(lock)
		p.add_child(holder)
	return wrap


func _art(r: Dictionary, px: float) -> Control:
	if r.has("skin"):
		return Thumb3D.marble(String(r["skin"]), UiKit.CORAL, px)
	if r.has("bolsa"):
		return Thumb3D.bag(String(r["bolsa"]), px)
	if r.has("envase"):
		var path := "res://assets/ui/envases/%s.png" % String(r["envase"])
		var ic := TextureRect.new()
		if ResourceLoader.exists(path):
			ic.texture = load(path)
		ic.custom_minimum_size = Vector2(px, px)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		return ic
	if r.has("canicas") or r.has("monedas"):
		var c := TextureRect.new()
		c.texture = UiKit.icon("canica" if r.has("canicas") else "moneda")
		c.custom_minimum_size = Vector2(px * 0.8, px * 0.8)
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var m := MarginContainer.new()
		m.custom_minimum_size = Vector2(px, px)
		m.add_child(c)
		c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return m
	var d := _Badge.new()
	d.kind = "festejo" if r.has("festejo") else "secreto"
	d.custom_minimum_size = Vector2(px, px)
	return d


func _reward_name(r: Dictionary) -> String:
	if r.has("canicas"):
		return tr("%d CANICAS") % int(r["canicas"])
	if r.has("monedas"):
		return tr("%d MONEDAS") % int(r["monedas"])
	if r.has("bolsa"):
		return tr(String(GameConfig.BAG_KINDS[String(r["bolsa"])]["name"]))
	if r.has("skin"):
		for s in GameConfig.MARBLE_STYLES:
			if String(s["id"]) == String(r["skin"]):
				return tr(String(s["name"]))
		return String(r["skin"])
	if r.has("envase"):
		return tr(String(GameConfig.ENVASES[String(r["envase"])]["name"]))
	if r.has("festejo"):
		return tr(String(GameConfig.FESTEJOS.get(String(r["festejo"]), "FESTEJO")))
	return tr("SKIN EXCLUSIVA")


# ------------------------------------------------------------------ abajo

func _footer() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var buy := UiKit.button(tr("DESBLOQUEAR PASE MALDITO"), COL_GOLD.darkened(0.05), 24, 76)
	buy.pressed.connect(func() -> void:
		UiKit.toast(self, tr("EL PASE TODAVÍA NO SALE: ¡PRONTO!")))
	v.add_child(buy)
	var note := UiKit.label("VISTA PREVIA: TODAVÍA NO SE PUEDE JUGAR", 16, UiKit.CREAM, 5)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.modulate = Color(1, 1, 1, 0.7)
	v.add_child(note)
	var cl := UiKit.button("CERRAR", UiKit.PANEL_SOLID, 24, 68)
	cl.pressed.connect(_close)
	v.add_child(cl)
	return v


func _close() -> void:
	closed.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)


# ------------------------------------------------------------------ dibujitos

## Columna del centro: la línea del camino y el número de nivel en un círculo.
class _Spine extends Control:
	var level := 1
	var first := false
	var last := false

	func _draw() -> void:
		var cx := size.x * 0.5
		var cy := size.y * 0.5
		var y0 := cy if first else 0.0
		var y1 := cy if last else size.y
		draw_line(Vector2(cx, y0), Vector2(cx, y1), UiKit.NAVY, 16.0)
		draw_line(Vector2(cx, y0), Vector2(cx, y1), Color(0.33, 0.23, 0.40), 9.0)
		draw_circle(Vector2(cx, cy), 31.0, UiKit.NAVY)
		draw_circle(Vector2(cx, cy), 26.0, Color(0.33, 0.23, 0.40))
		draw_circle(Vector2(cx, cy - 4.0), 20.0, Color(0.42, 0.31, 0.50))
		var f := UiKit.FONT
		var fs := 30
		var t := str(level)
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := Vector2(cx - w * 0.5, cy + fs * 0.36)
		draw_string_outline(f, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, UiKit.NAVY)
		draw_string(f, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Escudo del nivel actual (arriba, junto a la barra).
class _LevelBadge extends Control:
	var level := 0

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var pts := PackedVector2Array()
		for k in 6:
			var a := PI / 6.0 + TAU * float(k) / 6.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, UiKit.NAVY)
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(c + (p - c) * 0.84)
		draw_colored_polygon(inner, COL_GOLD)
		var hi := PackedVector2Array()
		for p in inner:
			hi.append(c + (p - c) * 0.7 + Vector2(0, -3))
		draw_colored_polygon(hi, COL_GOLD.lightened(0.2))
		var f := UiKit.FONT
		var fs := 34
		var t := str(level)
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := Vector2(c.x - w * 0.5, c.y + fs * 0.36)
		draw_string_outline(f, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, UiKit.NAVY)
		draw_string(f, base, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Candadito dibujado (los íconos PNG del juego están apagados).
class _Lock extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var ink := UiKit.NAVY
		draw_arc(Vector2(w * 0.5, h * 0.42), w * 0.30, PI, TAU, 16, ink, 9.0)
		draw_arc(Vector2(w * 0.5, h * 0.42), w * 0.30, PI, TAU, 16, Color(0.8, 0.8, 0.85), 4.0)
		var body := Rect2(Vector2(2, h * 0.42), Vector2(w - 4, h * 0.56))
		draw_rect(body.grow(2), ink)
		draw_rect(body, COL_GOLD)
		draw_rect(Rect2(body.position, Vector2(body.size.x, 5)), COL_GOLD.lightened(0.3))
		draw_circle(Vector2(w * 0.5, h * 0.66), 4.0, ink)


## Ícono dibujado para festejos (confeti con estrella) y para el premio secreto ("?").
class _Badge extends Control:
	var kind := "festejo"

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		var f := UiKit.FONT
		if kind == "secreto":
			draw_circle(c, r + 4.0, UiKit.NAVY)
			draw_circle(c, r, Color(0.20, 0.10, 0.18))
			draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.25, Color(1, 1, 1, 0.12))
			var fs := int(r * 1.3)
			var w := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var base := Vector2(c.x - w * 0.5, c.y + fs * 0.36)
			draw_string_outline(f, base, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, UiKit.NAVY)
			draw_string(f, base, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_GOLD)
			return
		# estrella gorda con papelitos alrededor
		var pts := PackedVector2Array()
		for k in 10:
			var a := -PI * 0.5 + TAU * float(k) / 10.0
			var rr := r * (1.0 if k % 2 == 0 else 0.5)
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		var out := PackedVector2Array()
		for p in pts:
			out.append(c + (p - c) * 1.18)
		draw_colored_polygon(out, UiKit.NAVY)
		draw_colored_polygon(pts, UiKit.YELLOW)
		var cols := [UiKit.CORAL, COL_FREE.lightened(0.2), UiKit.PURPLE.lightened(0.2), UiKit.GREEN]
		for k in 8:
			var a := TAU * float(k) / 8.0 + 0.3
			var p := c + Vector2(cos(a), sin(a)) * r * 1.12
			var d := Vector2(cos(a + 1.2), sin(a + 1.2)) * 6.0
			draw_line(p - d, p + d, UiKit.NAVY, 7.0)
			draw_line(p - d, p + d, cols[k % 4], 4.0)
