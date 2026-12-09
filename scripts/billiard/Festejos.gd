extends Node2D
class_name Festejos
## Festejos meme al meter canica (todo 2D, barato):
##   "ovni"   — llega un OVNI, abduce la canica y la mete en tu botella
##   "kaboom" — bola de fuego realista (shader) saliendo del hoyo, del tamaño del hoyo
##   "faahhh" — letrero gigante "FAAAHHH" con su sonido (assets/festejos/faahhh.*)

const KINDS := ["kaboom", "faahhh"]   # "ovni" guardado por ahora
const INK := Color(0.07, 0.04, 0.1)
const DIR := "res://assets/festejos/"
const FIRE := preload("res://assets/shaders/explosion_fire.gdshader")
const BOOM_SFX := preload("res://assets/festejos/explosion.wav")

var kind := ""
var hole_px := 60.0     # diámetro del hoyo en pantalla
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
static func play(parent: Node, p_kind: String, at: Vector2, bottle: Vector2, col: Color, on_done: Callable = Callable(), p_hole_px: float = 60.0) -> Festejos:
	var f := Festejos.new()
	f.hole_px = p_hole_px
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
			# bola de fuego con shader (como el video de pantalla verde)
			var cr := ColorRect.new()
			cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			# el fuego llega a ~1.2x el hoyo; el quad es un poco mayor por los bordes turbulentos
			var q := hole_px * 1.6 * 1.15
			cr.size = Vector2(q, q)
			cr.position = _a - cr.size * 0.5
			var sm := ShaderMaterial.new()
			sm.shader = FIRE
			sm.set_shader_parameter("seed", randf() * 50.0)
			cr.material = sm
			add_child(cr)
			var boom := AudioStreamPlayer.new()
			boom.bus = "Master"
			boom.stream = BOOM_SFX
			add_child(boom)
			boom.play()
			var tw := create_tween().set_ignore_time_scale(true)
			tw.tween_method(func(v: float) -> void:
				sm.set_shader_parameter("progress", v)
				_t = v, 0.0, 1.0, 1.25)
			tw.tween_callback(func() -> void:
				cr.visible = false
				if boom.playing:
					await boom.finished
				queue_free())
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
			tw.tween_property(self, "_t", 1.0, 1.2)
			tw.tween_callback(func() -> void:
				kind = ""   # deja de dibujar; se borra cuando acabe el audio
				if p.playing:
					await p.finished
				queue_free())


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
	if _t < 0.08:
		draw_circle(_a, hole_px * 0.5 * (1.0 - _t / 0.08), Color(1, 1, 0.9, 0.7))


const FAH_FS := 110   # tamaño fijo de letra; se escala con transform (sin regenerar glifos = sin lag)


func _draw_faahhh() -> void:
	# Sale del hoyo chiquito y crece hacia la cámara hasta "atravesar" la pantalla
	var k := _t
	var font := ThemeDB.fallback_font
	var txt := "FAAAHHH"
	var sc := 0.05 * exp(k * 4.4)                 # 0.05 → ~4x
	var vs := get_viewport_rect().size
	var c := _a.lerp(vs * 0.5, smoothstep(0.0, 0.8, k))
	var fade := 1.0 - smoothstep(0.72, 1.0, k)
	if k < 0.25:
		draw_circle(_a, hole_px * 0.6 * (1.0 - k / 0.25), Color(1, 0.9, 0.3, 0.5))
	var total := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, FAH_FS).x
	draw_set_transform(c, sin(k * 18.0) * 0.06, Vector2(sc, sc))
	var x := -total * 0.5
	for i in range(txt.length()):
		var ch := txt[i]
		var p := Vector2(x, FAH_FS * 0.35 + sin(k * 24.0 + i * 0.9) * 8.0)
		draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FAH_FS, 18, Color(INK, fade))
		draw_string(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FAH_FS, Color(1.0, 0.85 - i * 0.06, 0.2 + i * 0.05, fade))
		x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, FAH_FS).x
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
