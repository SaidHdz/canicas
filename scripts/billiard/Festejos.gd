extends Node2D
class_name Festejos
## Festejos meme al meter canica (todo 2D, barato):
##   "ovni"   — llega un OVNI, abduce la canica y la mete en tu botella
##   "kaboom" — explosión de cómic con "¡KABOOM!" (o assets/festejos/explosion.png si existe)
##   "faahhh" — letrero gigante "FAAAHHH" con su sonido (assets/festejos/faahhh.*)

const KINDS := ["ovni", "kaboom", "faahhh"]
const INK := Color(0.07, 0.04, 0.1)
const DIR := "res://assets/festejos/"

var kind := ""
var _t := 0.0
var _a := Vector2.ZERO        # punto del hoyo (pantalla)
var _b := Vector2.ZERO        # boca de la botella
var _col := Color.WHITE
var _done: Callable
var _ufo := Vector2.ZERO
var _beam := 0.0
var _dot := Vector2.ZERO
var _dot_on := false
var _seed := 0


## kind "ovni" llama on_done al dejar la canica en la botella (reemplaza el vuelo normal).
static func play(parent: Node, p_kind: String, at: Vector2, bottle: Vector2, col: Color, on_done: Callable = Callable()) -> Festejos:
	var f := Festejos.new()
	f.kind = p_kind
	f._a = at
	f._b = bottle
	f._col = col
	f._done = on_done
	f._seed = randi() % 1000
	parent.add_child(f)
	f._start()
	return f


static func _find(base: String, exts: Array) -> String:
	for e in exts:
		if ResourceLoader.exists(DIR + base + "." + e):
			return DIR + base + "." + e
	return ""


func _start() -> void:
	match kind:
		"ovni":
			_ufo = Vector2(_a.x + 260.0, -120.0)
			_dot = _a
			_dot_on = true
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(self, "_ufo", _a + Vector2(0, -170), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "_beam", 1.0, 0.12)
			tw.tween_property(self, "_dot", _a + Vector2(0, -150), 0.45).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(func() -> void: _dot_on = false)
			tw.tween_property(self, "_beam", 0.0, 0.1)
			tw.tween_property(self, "_ufo", _b + Vector2(0, -40), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			tw.tween_callback(func() -> void:
				_dot = _b + Vector2(0, -20)
				_dot_on = true)
			tw.tween_property(self, "_dot", _b, 0.14)
			tw.tween_callback(func() -> void:
				_dot_on = false
				if _done.is_valid():
					_done.call())
			tw.tween_property(self, "_ufo", Vector2(-200, -200), 0.35).set_ease(Tween.EASE_IN)
			tw.tween_callback(queue_free)
		"kaboom":
			var path := _find("explosion", ["png", "webp"])
			if path != "":
				var s := Sprite2D.new()
				s.texture = load(path)
				s.position = _a + Vector2(0, -60)
				var k := 360.0 / maxf(1.0, float(s.texture.get_width()))
				s.scale = Vector2.ONE * k * 0.2
				add_child(s)
				var tw2 := create_tween().set_ignore_time_scale(true)
				tw2.tween_property(s, "scale", Vector2.ONE * k, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				tw2.tween_interval(0.55)
				tw2.tween_property(s, "modulate:a", 0.0, 0.25)
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(self, "_t", 1.0, 1.0)
			tw.tween_callback(queue_free)
		"faahhh":
			var snd := _find("faahhh", ["ogg", "wav", "mp3"])
			var p := AudioStreamPlayer.new()
			p.bus = "Master"
			if snd != "":
				p.stream = load(snd)
			else:
				p.stream = load("res://assets/sfx/bumper_ping.wav")
				p.pitch_scale = 0.45
			add_child(p)
			p.play()
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_property(self, "_t", 1.0, 1.4)
			tw.tween_callback(queue_free)


func _process(delta: float) -> void:
	if kind == "ovni":
		_t += delta
	queue_redraw()


func _draw() -> void:
	match kind:
		"ovni":
			_draw_ovni()
		"kaboom":
			_draw_kaboom()
		"faahhh":
			_draw_faahhh()


func _draw_ovni() -> void:
	if _beam > 0.0:
		var top := _ufo + Vector2(0, 18)
		var poly := PackedVector2Array([top + Vector2(-26, 0), top + Vector2(26, 0), _a + Vector2(70, 10), _a + Vector2(-70, 10)])
		draw_colored_polygon(poly, Color(0.55, 1.0, 0.6, 0.35 * _beam))
		draw_colored_polygon(PackedVector2Array([top + Vector2(-12, 0), top + Vector2(12, 0), _a + Vector2(30, 10), _a + Vector2(-30, 10)]), Color(0.85, 1.0, 0.85, 0.35 * _beam))
	if _dot_on:
		draw_circle(_dot, 15.0, INK)
		draw_circle(_dot, 12.0, _col)
		draw_circle(_dot + Vector2(-4, -4), 4.0, Color(1, 1, 1, 0.7))
	var u := _ufo + Vector2(0, sin(_t * 9.0) * 4.0)
	# cúpula
	draw_circle(u + Vector2(0, -10), 30.0, INK)
	draw_circle(u + Vector2(0, -10), 26.0, Color(0.6, 0.95, 1.0, 0.9))
	draw_circle(u + Vector2(-9, -20), 8.0, Color(1, 1, 1, 0.7))
	# alien
	draw_circle(u + Vector2(0, -8), 11.0, Color(0.45, 0.9, 0.4))
	draw_circle(u + Vector2(-4, -10), 3.5, INK)
	draw_circle(u + Vector2(4, -10), 3.5, INK)
	# plato
	_ellipse(u + Vector2(0, 6), Vector2(66, 20), INK)
	_ellipse(u + Vector2(0, 4), Vector2(60, 15), Color(0.72, 0.74, 0.8))
	_ellipse(u + Vector2(0, 0), Vector2(60, 9), Color(0.85, 0.87, 0.92))
	for i in range(5):
		var on := int(_t * 10.0 + i) % 2 == 0
		draw_circle(u + Vector2(-40 + i * 20, 8), 4.5, Color(1, 0.85, 0.2) if on else Color(1, 0.35, 0.4))


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(24):
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)


func _draw_kaboom() -> void:
	var k := _t
	var pop := minf(1.0, k / 0.15)
	var fade := 1.0 - maxf(0.0, (k - 0.6) / 0.4)
	var c := _a + Vector2(0, -40)
	# humo
	for i in range(7):
		var ang := TAU * i / 7.0 + float(_seed)
		var p := c + Vector2.from_angle(ang) * (40.0 + 110.0 * k)
		draw_circle(p, (34.0 + 18.0 * sin(i + _seed)) * pop, Color(0.35, 0.32, 0.38, 0.7 * fade))
	# estallido con picos
	var size := 150.0 * pop * (1.0 + 0.15 * k)
	for layer in range(3):
		var r_out: float = size * [1.0, 0.75, 0.45][layer]
		var col: Color = [INK, Color(1.0, 0.45, 0.1), Color(1.0, 0.88, 0.2)][layer]
		var pts := PackedVector2Array()
		var n := 14
		for i in range(n * 2):
			var a := TAU * i / (n * 2.0) + float(_seed) * 0.1
			var rr: float = r_out * (1.0 if i % 2 == 0 else 0.58) * (0.85 + 0.3 * fposmod(sin(i * 12.9 + _seed) * 437.0, 1.0))
			pts.append(c + Vector2.from_angle(a) * (rr + (8.0 if layer == 0 else 0.0)))
		draw_colored_polygon(pts, Color(col, fade))
	if k < 0.12:
		draw_circle(c, size * 0.4, Color(1, 1, 1, 0.9))
	# texto
	var font := ThemeDB.fallback_font
	var fs := int(64 * pop)
	if fs > 4:
		var txt := "¡KABOOM!"
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tp := c + Vector2(-w * 0.5, 20) + Vector2(sin(k * 60.0) * 6.0 * (1.0 - k), 0)
		draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 14, Color(INK, fade))
		draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, fade))


func _draw_faahhh() -> void:
	var k := _t
	var vs := get_viewport_rect().size
	var font := ThemeDB.fallback_font
	var txt := "FAAAHHH"
	var fs := 110
	var pop := minf(1.0, k / 0.12)
	var fade := 1.0 - maxf(0.0, (k - 0.75) / 0.25)
	var x0 := lerpf(vs.x * 0.06, -vs.x * 0.12, k)
	var y := vs.y * 0.42
	var x := x0
	for i in range(txt.length()):
		var ch := txt[i]
		var wob := sin(k * 22.0 + i * 0.9) * 14.0 * (1.0 - k * 0.5)
		var s := int(fs * pop * (1.0 + 0.08 * sin(k * 30.0 + i)))
		if s < 4:
			continue
		var p := Vector2(x, y + wob)
		draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, s, 18, Color(INK, fade))
		draw_string(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(1.0, 0.85 - i * 0.06, 0.2 + i * 0.05, fade))
		x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x * 1.02
