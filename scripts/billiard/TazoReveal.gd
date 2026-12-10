extends Control
class_name TazoReveal
## Presentación del Tazo al lanzarlo: sale de su botón girando, se planta GRANDE con rayos
## y su nombre en una cinta, y luego cae sobre la canica. Todo 2D (barato, sin lag).

const DISC := 300.0
const INK := Color(0.07, 0.04, 0.1)
const MASK := """
shader_type canvas_item;
void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p);
	if (d > 0.5) discard;
	COLOR = texture(TEXTURE, UV);
}
"""

var _col := Color.WHITE
var _rays_t := 0.0
var _rays_a := 0.0
var _disc: Control
var _art: TextureRect
var _banner: Control
static var _mask_shader: Shader


static func play(parent: Node, id: String, from: Vector2, to: Vector2) -> void:
	var r := TazoReveal.new()
	parent.add_child(r)
	r._run(id, from, to)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_rays_t += delta / maxf(Engine.time_scale, 0.05)
	queue_redraw()


func _draw() -> void:
	if _rays_a <= 0.01 or _disc == null:
		return
	var c := _disc.position + _disc.pivot_offset
	var n := 14
	for i in range(n):
		var a0 := _rays_t * 1.4 + TAU * float(i) / n
		var a1 := a0 + TAU / n * 0.5
		var R := DISC * 1.35
		var pts := PackedVector2Array([c, c + Vector2.from_angle(a0) * R, c + Vector2.from_angle(a1) * R])
		draw_colored_polygon(pts, Color(_col.lightened(0.3), 0.35 * _rays_a))
	draw_circle(c, DISC * 0.62, Color(1, 1, 1, 0.18 * _rays_a))


func _run(id: String, from: Vector2, to: Vector2) -> void:
	_col = TazoDB.get_color(id)
	var vs := get_viewport_rect().size
	var center := Vector2(vs.x * 0.5, vs.y * 0.4)
	# Disco: aro de tinta + aro de color + arte del personaje recortado en círculo
	_disc = Control.new()
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.size = Vector2(DISC, DISC)
	_disc.pivot_offset = _disc.size * 0.5
	_disc.position = from - _disc.pivot_offset
	_disc.scale = Vector2.ONE * 0.22
	add_child(_disc)
	var ring := DiscRing.new()
	ring.col = _col
	ring.size = _disc.size
	_disc.add_child(ring)
	_art = TextureRect.new()
	_art.texture = Tazo3D.load_character(id)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art.position = Vector2(DISC * 0.1, DISC * 0.1)
	_art.size = Vector2(DISC * 0.8, DISC * 0.8)
	if _mask_shader == null:
		_mask_shader = Shader.new()
		_mask_shader.code = MASK
	var sm := ShaderMaterial.new()
	sm.shader = _mask_shader
	_art.material = sm
	_disc.add_child(_art)
	var shine := DiscShine.new()
	shine.size = _disc.size
	_disc.add_child(shine)
	# Cinta con el nombre
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", UiBox.make(_col.darkened(0.15), 14, 6, 4))
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := UiKit.label(tr("¡%s!") % tr(TazoDB.get_display_name(id)), 40, Color.WHITE, 10)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(lbl)
	add_child(_banner)
	_banner.reset_size()
	_banner.pivot_offset = _banner.size * 0.5
	_banner.position = Vector2(center.x - _banner.size.x * 0.5, center.y + DISC * 0.5 - 10)
	_banner.scale = Vector2(0.2, 0.2)
	_banner.modulate.a = 0.0

	var tw := create_tween().set_ignore_time_scale(true)
	# 1) sale girando (voltea 2 veces) y vuela al centro
	tw.tween_method(func(t: float) -> void:
		var e := 1.0 - pow(1.0 - t, 3.0)
		var arc := from.lerp(center, e) + Vector2(0, -120.0 * sin(PI * t))
		_disc.position = arc - _disc.pivot_offset
		var s := lerpf(0.22, 1.08, e)
		_disc.scale = Vector2(s * cos(t * TAU * 2.0), s)
		_disc.rotation = (1.0 - e) * -0.6, 0.0, 1.0, 0.42)
	tw.tween_callback(func() -> void:
		_disc.scale = Vector2.ONE * 1.08
		_rays_a = 1.0)
	# 2) asienta con rebote y sale la cinta
	tw.tween_property(_disc, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_banner, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_banner, "modulate:a", 1.0, 0.12)
	tw.tween_interval(0.5)
	# 3) cae sobre la canica (se encoge) y se apaga
	tw.tween_method(func(t: float) -> void:
		var e := t * t
		_disc.position = center.lerp(to, e) - _disc.pivot_offset
		_disc.scale = Vector2.ONE * lerpf(1.0, 0.15, e)
		_disc.rotation = e * 2.5
		_rays_a = 1.0 - t
		_banner.modulate.a = 1.0 - t * 1.6, 0.0, 1.0, 0.3)
	tw.tween_callback(queue_free)


class DiscRing extends Control:
	var col := Color.WHITE
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5
		draw_circle(c + Vector2(6, 9), r, Color(0, 0, 0, 0.35))
		draw_circle(c, r, Color(0.07, 0.04, 0.1))
		draw_circle(c, r - 6, col)
		draw_circle(c, r - 16, col.darkened(0.35))
		draw_circle(c, r * 0.8 + 2, Color(0.07, 0.04, 0.1))
		draw_circle(c, r * 0.8, col.lightened(0.55))


class DiscShine extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.5
		draw_arc(c, r * 0.72, deg_to_rad(200), deg_to_rad(250), 16, Color(1, 1, 1, 0.75), 7.0, true)
		draw_arc(c, r * 0.72, deg_to_rad(258), deg_to_rad(268), 6, Color(1, 1, 1, 0.75), 7.0, true)
