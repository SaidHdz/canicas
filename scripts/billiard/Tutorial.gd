class_name Tutorial
extends Control
## Tutorial de la primera partida (lo maneja BilliardMatch). Un paso a la vez: velo oscuro con huecos
## de luz sobre lo que importa, toques animados (aros y estela de puntitos, sin mano) y un globo con
## el texto. Dos tipos de paso:
##   - de "haz esto" (interactive): el velo deja pasar los toques al juego; se cierra solo cuando el
##     jugador lo hace (BilliardMatch llama close()).
##   - de "lee esto" (modal): pausa el juego y espera ¡VA!.
## SALTAR (arriba) quita el tutorial completo: emite skipped.

signal closed
signal skipped

const VEIL := """
shader_type canvas_item;
uniform vec2 screen = vec2(720.0, 1280.0);
uniform vec4 holes[4];   // xy centro, z radio (px)
uniform vec4 rects[2];   // xy esquina, zw tamaño
uniform int n_holes = 0;
uniform int n_rects = 0;
uniform float alpha = 0.66;
uniform float pulse = 0.0;
void fragment() {
	vec2 p = UV * screen;
	float a = alpha;
	float ring = 0.0;
	for (int i = 0; i < 4; i++) {
		if (i >= n_holes) break;
		float d = length(p - holes[i].xy) - holes[i].z;
		a *= smoothstep(-3.0, 3.0, d);
		ring = max(ring, 1.0 - smoothstep(0.0, 3.0, abs(d - 6.0 - pulse * 8.0)));
	}
	for (int i = 0; i < 2; i++) {
		if (i >= n_rects) break;
		vec2 q = abs(p - (rects[i].xy + rects[i].zw * 0.5)) - rects[i].zw * 0.5 + 18.0;
		float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 18.0;
		a *= smoothstep(-3.0, 3.0, d);
		ring = max(ring, 1.0 - smoothstep(0.0, 3.0, abs(d - 6.0 - pulse * 8.0)));
	}
	// aro de luz que late alrededor de cada hueco
	vec3 col = mix(vec3(0.05, 0.03, 0.10), vec3(1.0, 0.95, 0.75), ring);
	COLOR = vec4(col, max(a, ring * (1.0 - pulse) * 0.9));
}
"""

static var _veil_shader: Shader = null


## Toques animados: "drag" = aro donde empieza y puntito que se va hacia `to` (y vuelve a empezar);
## "tap" = toques que laten en `from`.
class TouchFx extends Control:
	var mode := ""
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var t := 0.0
	const TOUCH := Color(1.0, 0.95, 0.75)
	const INK := Color(0.08, 0.05, 0.12)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		if mode == "drag":
			var cyc := fmod(t, 1.8)
			var k := clampf((cyc - 0.25) / 1.0, 0.0, 1.0)
			k = 1.0 - pow(1.0 - k, 2.0)
			var fade := 1.0 - clampf((cyc - 1.45) / 0.35, 0.0, 1.0)
			var at := from.lerp(to, k)
			# estela de puntitos que crece hacia donde va el dedo
			var n := 9
			for i in n:
				var f := float(i + 1) / float(n + 1)
				if f > k:
					break
				draw_circle(from.lerp(to, f), 4.0 + 8.0 * f, Color(TOUCH, (0.2 + 0.5 * f) * fade))
			draw_arc(from, 34.0, 0, TAU, 40, Color(TOUCH, 0.75 * fade), 5.0)
			_touch(at, fade, cyc)
		elif mode == "tap":
			_touch(from, 1.0, fmod(t, 1.1) * 1.4)

	func _touch(p: Vector2, fade: float, ph: float) -> void:
		for i in 4:
			draw_circle(p, 44.0 - i * 8.0, Color(TOUCH, (0.07 + i * 0.05) * fade))
		draw_circle(p, 19.0, Color(INK, fade))
		draw_circle(p, 15.0, Color(TOUCH, fade))
		# ondas que se abren
		for i in 2:
			var w := fmod(ph + i * 0.5, 1.0)
			draw_arc(p, 30.0 + w * 70.0, 0, TAU, 48, Color(TOUCH, (1.0 - w) * 0.8 * fade), 5.0 - 2.0 * w)


var _veil: ColorRect
var _mat: ShaderMaterial
var _fx: TouchFx
var _bubble: PanelContainer
var _skip: Button
var _modal := false
var _was_paused := false
var _t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _veil_shader == null:
		_veil_shader = Shader.new()
		_veil_shader.code = VEIL
	_veil = ColorRect.new()
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = _veil_shader
	_veil.material = _mat
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_fx = TouchFx.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fx)
	_skip = UiKit.button("SALTAR", UiKit.PANEL_SOLID, 22, 64)
	_skip.custom_minimum_size = Vector2(150, 64)
	_skip.pressed.connect(_on_skip)
	add_child(_skip)
	visible = false


func _process(delta: float) -> void:
	_t += delta
	if visible:
		_mat.set_shader_parameter("pulse", fmod(_t, 1.2) / 1.2)


## Enseña un paso. holes: [Vector3(x, y, radio)], rects: [Rect2] (en pixeles de pantalla).
## fx: "", "drag" o "tap" (con fx_from / fx_to). modal = pausa y espera ¡VA!.
func show_step(title: String, body: String, holes: Array, rects: Array, fx: String, fx_from: Vector2,
		fx_to: Vector2, modal: bool) -> void:
	var vs := get_viewport_rect().size
	_mat.set_shader_parameter("screen", vs)
	var hv := PackedVector4Array()
	for h in holes:
		hv.append(Vector4(h.x, h.y, h.z, 0.0))
	while hv.size() < 4:
		hv.append(Vector4.ZERO)
	var rv := PackedVector4Array()
	for r in rects:
		var rr := (r as Rect2).grow(10.0)
		rv.append(Vector4(rr.position.x, rr.position.y, rr.size.x, rr.size.y))
	while rv.size() < 2:
		rv.append(Vector4.ZERO)
	_mat.set_shader_parameter("holes", hv)
	_mat.set_shader_parameter("n_holes", holes.size())
	_mat.set_shader_parameter("rects", rv)
	_mat.set_shader_parameter("n_rects", rects.size())
	_fx.mode = fx
	_fx.from = fx_from
	_fx.to = fx_to
	_fx.t = 0.0
	_modal = modal
	# modal: el velo se come los toques y el juego se pausa; si no, los toques pasan a la mesa
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP if modal else Control.MOUSE_FILTER_IGNORE
	if modal:
		add_to_group("menu_modal")   # el botón de regresar del teléfono = ¡VA!
		_was_paused = get_tree().paused
		get_tree().paused = true
	elif is_in_group("menu_modal"):
		remove_from_group("menu_modal")
	# el globo va donde no tape los huecos
	var focus_y := vs.y * 0.5
	if not holes.is_empty():
		focus_y = holes[0].y
	elif not rects.is_empty():
		focus_y = (rects[0] as Rect2).get_center().y
	_build_bubble(title, body, modal)
	_bubble.reset_size()
	var by := vs.y * 0.62 if focus_y < vs.y * 0.5 else vs.y * 0.24
	_bubble.position = Vector2(vs.x * 0.5 - _bubble.size.x * 0.5, by - _bubble.size.y * 0.5)
	_bubble.pivot_offset = _bubble.size * 0.5
	_skip.reset_size()
	_skip.position = Vector2(vs.x - _skip.size.x - 18.0, vs.y * 0.115)
	visible = true
	modulate.a = 0.0
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.2)
	_bubble.scale = Vector2(0.7, 0.7)
	var tb := _bubble.create_tween()
	tb.set_ignore_time_scale(true)
	tb.tween_property(_bubble, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func is_showing() -> bool:
	return visible


func is_modal() -> bool:
	return visible and _modal


func _build_bubble(title: String, body: String, modal: bool) -> void:
	if _bubble and is_instance_valid(_bubble):
		_bubble.queue_free()
	_bubble = PanelContainer.new()
	_bubble.add_theme_stylebox_override("panel", UiKit.skin_box(UiKit.PANEL_SOLID, 16.0))
	_bubble.custom_minimum_size = Vector2(620, 0)
	_bubble.mouse_filter = Control.MOUSE_FILTER_STOP if modal else Control.MOUSE_FILTER_IGNORE
	add_child(_bubble)
	move_child(_skip, -1)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_child(v)
	var t := UiKit.label(title, 28, UiKit.YELLOW, 8)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var b := UiKit.label(body, 30, Color.WHITE, 8)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(580, 0)
	v.add_child(b)
	if modal:
		var ok := UiKit.button("¡VA!", UiKit.GREEN, 30, 76)
		ok.pressed.connect(_close)
		v.add_child(ok)


## Quita el paso que está (sin quitar el tutorial).
func close() -> void:
	if not visible:
		return
	if _modal:
		get_tree().paused = _was_paused
		_modal = false
	if is_in_group("menu_modal"):
		remove_from_group("menu_modal")
	visible = false
	_fx.mode = ""


func _close() -> void:
	if not visible:
		return
	close()
	closed.emit()


func _on_skip() -> void:
	close()
	skipped.emit()
