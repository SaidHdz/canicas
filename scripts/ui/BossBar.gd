extends Control
class_name BossBar
## Barra de vida del jefe (Racha Maldita). Es la BarraSalud del juego de ajedrez portada con sus
## mismas reglas de juice, dibujada con el estilo de aquí (tinta gruesa, Lilita):
##  - la vida mostrada baja suave: shown = lerp(shown, hp, 10·dt); si cura, sube a 90/s con chispitas
##  - el "chunk" de daño (gris) espera 0.4 s y luego alcanza: chunk = lerp(chunk, shown, 7·dt)
##  - al recibir daño: temblor 0.15 s, flash blanco (x2.4 que baja a 9/s) y punch elástico en Y
##    (1.3 → resorte 240 con amortiguado 0.70), número "-N" que salta y se desvanece
##  - color por porcentaje: verde > 60 %, amarillo > 30 %, rojo abajo
## Extra de aquí: nombre del jefe, rayitas de las fases y el letrero "HP x / y".

const W := 600.0
const BAR_H := 34.0
const HEAD_H := 30.0
const C_HIGH := Color("4ade80")
const C_MID := Color("facc15")
const C_LOW := Color("ef4444")
const CHUNK_COL := Color(0.68, 0.68, 0.72)
const INK := Color(0.07, 0.05, 0.11)
const SHAKE_PX := 10.0   # 4 px en la barra de 194 del ajedrez, escalado a este ancho

var boss_name := "PELONCHAS"
var phases := 3            # rayitas que parten la barra (cambios de fase)
var hp_max := 100
var hp_target := 100
var shown := 100.0
var chunk := 100.0
var _chunk_delay := 0.0
var _shake := 0.0
var _flash := 0.0
var _punch := 1.0
var _punch_v := 0.0
var _shake_off := Vector2.ZERO
var _spark_t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(W, HEAD_H + BAR_H + 8.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(p_name: String, max_hp: int, p_phases: int = 3) -> void:
	boss_name = p_name
	phases = p_phases
	hp_max = max_hp
	hp_target = max_hp
	shown = float(max_hp)
	chunk = float(max_hp)
	queue_redraw()


func set_hp(hp: int) -> void:
	var dif := hp_target - hp
	hp_target = clampi(hp, 0, hp_max)
	if dif > 0:
		_chunk_delay = 0.4
		_shake = 0.15
		_flash = 1.0
		_punch = 1.3
		_punch_v = 0.0
		_damage_number(dif)
	elif dif < 0:
		_chunk_delay = 0.0


func damage(n: int) -> void:
	set_hp(hp_target - n)


func _process(delta: float) -> void:
	# 1. vida mostrada
	if shown > float(hp_target):
		shown = lerpf(shown, float(hp_target), clampf(10.0 * delta, 0.0, 1.0))
		if absf(shown - float(hp_target)) < 0.05:
			shown = float(hp_target)
	elif shown < float(hp_target):
		shown = move_toward(shown, float(hp_target), 90.0 * delta)
		_spark_t -= delta
		if _spark_t <= 0.0:
			_spark_t = 0.03
			_heal_spark()
	# 2. chunk de daño
	if _chunk_delay > 0.0:
		_chunk_delay -= delta
	else:
		chunk = lerpf(chunk, shown, clampf(7.0 * delta, 0.0, 1.0))
		if absf(chunk - shown) < 0.05:
			chunk = shown
	if shown > chunk:
		chunk = shown
	# 4. temblor
	if _shake > 0.0:
		_shake -= delta
		var ratio := maxf(_shake, 0.0) / 0.15
		_shake_off = Vector2(randf_range(-SHAKE_PX, SHAKE_PX), randf_range(0.0, SHAKE_PX * 0.5)) * ratio
	else:
		_shake_off = Vector2.ZERO
	# 5. flash
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - 9.0 * delta)
	# 6. punch elástico en Y
	if absf(_punch - 1.0) > 0.001 or absf(_punch_v) > 0.01:
		var f := (1.0 - _punch) * 240.0
		_punch_v = (_punch_v + f * delta) * 0.70
		_punch += _punch_v * delta
		if absf(_punch - 1.0) < 0.002 and absf(_punch_v) < 0.02:
			_punch = 1.0
			_punch_v = 0.0
	queue_redraw()


func _col() -> Color:
	var pct := shown / float(maxi(1, hp_max))
	if pct > 0.6:
		return C_HIGH
	if pct > 0.3:
		return C_MID
	return C_LOW


func _draw() -> void:
	var font := UiKit.FONT
	# encabezado: nombre a la izquierda, HP a la derecha (no tiembla ni se aplasta)
	_text(font, boss_name, Vector2(4, HEAD_H - 6), 28, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_LEFT)
	_text(font, "%d / %d" % [maxi(0, int(round(shown))), hp_max], Vector2(W - 4, HEAD_H - 6), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	# barra: el punch escala hacia abajo desde arriba (no tapa el texto)
	var top := HEAD_H + 2.0
	var h := BAR_H * _punch
	var o := _shake_off
	var outer := Rect2(Vector2(0, top) + o, Vector2(W, h))
	draw_style_box(_box(INK, 12, 0), outer.grow(4.0))
	var inner := outer.grow(-4.0)
	draw_style_box(_box(Color(0.22, 0.16, 0.27), 8, 0), inner)
	var r := maxf(inner.size.x, 1.0)
	var cw := inner.size.x * clampf(chunk / float(maxi(1, hp_max)), 0.0, 1.0)
	if cw > 1.0:
		draw_style_box(_box(CHUNK_COL, 8, 0), Rect2(inner.position, Vector2(cw, inner.size.y)))
	var sw := r * clampf(shown / float(maxi(1, hp_max)), 0.0, 1.0)
	if sw > 1.0:
		var c := _col()
		if _flash > 0.0:
			c = c.lerp(Color.WHITE, clampf(_flash, 0.0, 1.0) * 0.9)
		var fill := Rect2(inner.position, Vector2(sw, inner.size.y))
		draw_style_box(_box(c, 8, 0), fill)
		# brillo de arriba (cel)
		draw_style_box(_box(c.lightened(0.35), 6, 0), Rect2(fill.position + Vector2(4, 3), Vector2(maxf(sw - 8.0, 0.0), inner.size.y * 0.28)))
		# sombra de abajo
		draw_rect(Rect2(fill.position + Vector2(0, inner.size.y * 0.72), Vector2(sw, inner.size.y * 0.28)), Color(0, 0, 0, 0.18))
	# rayitas de fase
	for i in range(1, phases):
		var x := inner.position.x + inner.size.x * float(i) / float(phases)
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), INK, 4.0)


func _text(font: Font, t: String, pos: Vector2, fs: int, col: Color, align: int) -> void:
	var w := -1.0
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		var ts := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		p.x -= ts.x
	draw_string_outline(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, w, fs, 10, INK)
	draw_string(font, p, t, HORIZONTAL_ALIGNMENT_LEFT, w, fs, col)


func _box(c: Color, rad: int, border: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(rad)
	sb.set_border_width_all(border)
	return sb


func _damage_number(n: int) -> void:
	if n <= 0:
		return
	var lbl := UiKit.label("-%d" % n, 34, Color(1.0, 0.3, 0.3), 10)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var px := 6.0 + float(hp_target) / float(maxi(1, hp_max)) * (W - 12.0)
	lbl.position = Vector2(clampf(px - 20.0, 10.0, W - 60.0), HEAD_H + BAR_H * 0.5)
	lbl.pivot_offset = Vector2(20, 18)
	lbl.scale = Vector2(1.25, 1.25)
	add_child(lbl)
	var tw := create_tween()
	tw.tween_property(lbl, "scale", Vector2.ONE, 0.06)
	tw.parallel().tween_property(lbl, "position:y", lbl.position.y + 26.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(lbl, "modulate:a", 0.0, 0.28).set_delay(0.10)
	tw.tween_callback(lbl.queue_free)


func _heal_spark() -> void:
	var px := 6.0 + shown / float(maxi(1, hp_max)) * (W - 12.0)
	var sp := ColorRect.new()
	sp.size = Vector2(4, 4)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.color = Color(0.7, 1.0, 0.5)
	sp.position = Vector2(px, HEAD_H + randf_range(4.0, BAR_H))
	add_child(sp)
	var d := Vector2(randf_range(-14, 14), randf_range(-24, 6))
	var tw := create_tween()
	tw.tween_property(sp, "position", sp.position + d, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(sp, "modulate:a", 0.0, 0.22)
	tw.tween_callback(sp.queue_free)
