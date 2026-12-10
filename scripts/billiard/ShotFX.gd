class_name ShotFX
extends RefCounted
## Efecto de disparo (cosmético que se equipa junto a los colores de la canica). En línea tapa lo
## que tarda el tiro en ir y venir del host: mientras, la tiradora "toma vuelo" y al llegar sale.
## Todos traen RESORTERA; los demás salen en bolsas (GameConfig.SHOT_FX).

const PULL_T := 0.18   # en cuánto tiempo toma todo el vuelo

var id := "resortera"
var match_node: Node   # BilliardMatch
var m: Marble
var dir := Vector3.FORWARD
var k := 1.0           # fuerza del tiro 0.2..1
var _ring: MeshInstance3D
var _burst: Control


static func make(fx_id: String, p_match: Node, p_m: Marble, p_dir: Vector3, p_k: float) -> ShotFX:
	var f := ShotFX.new()
	f.id = fx_id if GameConfig.SHOT_FX.has(fx_id) else "resortera"
	f.match_node = p_match
	f.m = p_m
	f.dir = Vector3(p_dir.x, 0, p_dir.z).normalized() if p_dir.length_squared() > 0.0001 else Vector3.FORWARD
	f.k = clampf(p_k, 0.2, 1.0)
	return f


func begin() -> void:
	if not is_instance_valid(m):
		return
	match id:
		"carga":
			# pool: el aro se queda escondido en la partida y se reusa en cada tiro
			_ring = match_node.get_node_or_null("FxCargaRing")
			if _ring == null:
				_ring = MeshInstance3D.new()
				_ring.name = "FxCargaRing"
				var tm := TorusMesh.new()
				tm.inner_radius = 0.82
				tm.outer_radius = 1.0
				tm.rings = 32
				_ring.mesh = tm
				var mat := StandardMaterial3D.new()
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_ring.material_override = mat
				match_node.add_child(_ring)
			(_ring.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.92, 0.35, 0.0)
			_ring.scale = Vector3(3.4, 1.0, 3.4)
			_ring.visible = true
			_ring.global_position = m.global_position + Vector3(0, 0.1, 0)
		"comic":
			m.hit_flash_white(0.25)
			# pool: el globo ¡PAM! se queda escondido en el HUD y se reusa
			_burst = match_node.hud.get_node_or_null("FxComicBurst")
			if _burst == null:
				_burst = _make_burst()
				_burst.name = "FxComicBurst"
				match_node.hud.add_child(_burst)
			var old: Tween = _burst.get_meta("tw", null)
			if old and old.is_valid():
				old.kill()
			_burst.modulate.a = 1.0
			_burst.visible = true
			_place_burst()
			_burst.scale = Vector2.ZERO
			var tw := _burst.create_tween()
			tw.tween_property(_burst, "scale", Vector2.ONE * 1.1, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(_burst, "scale", Vector2.ONE, 0.06)
			match_node.camera_rig.add_trauma(0.12, -3.5, Vector3.ZERO)


## age en segundos desde que empezó
func tick(age: float) -> void:
	if not is_instance_valid(m):
		return
	var p := clampf(age / PULL_T, 0.0, 1.0)
	p = 1.0 - (1.0 - p) * (1.0 - p)
	match id:
		"carga":
			m.set_aim_charge(dir, 0.3 + 0.5 * p)
			if _ring:
				var sc := lerpf(3.4, 0.62, p * p) + sin(age * 30.0) * 0.04 * p
				_ring.scale = Vector3(sc, 1.0, sc)
				_ring.global_position = m.global_position + Vector3(0, 0.1, 0)
				(_ring.material_override as StandardMaterial3D).albedo_color.a = lerpf(0.15, 1.0, p)
		"comic":
			m.set_aim_charge(dir, 1.0)
			_place_burst()
		_:
			# RESORTERA: se aplasta, se echa para atrás y tiembla como liga estirada (lo hace Marble)
			m.set_aim_charge(dir, 0.55 + 0.45 * p)
			m.windup_offset = -dir * 0.42 * (0.5 + 0.5 * k) * p


## Sale el tiro: quita lo de la espera y suelta el estallido.
func release() -> void:
	var back := Vector3.ZERO
	if is_instance_valid(m):
		back = m.windup_offset
	_clear()
	if not is_instance_valid(m):
		return
	var juice = match_node.juice
	match id:
		"carga":
			juice.spawn_impact_vfx(m.global_position, 1.0, Color(1.0, 0.92, 0.35), true)
		"comic":
			juice.spawn_impact_vfx(m.global_position, 0.8, Color(1.0, 0.86, 0.2), false)
		_:
			juice.spawn_impact_vfx(m.global_position + back - dir * 0.2, 0.7, Color.WHITE, false)


## Se cancela sin estallido (el host no hizo el tiro).
func cancel() -> void:
	_clear()


func _clear() -> void:
	if is_instance_valid(m):
		m.windup_offset = Vector3.ZERO
		m.clear_aim_charge()
	if _ring and is_instance_valid(_ring):
		_ring.visible = false
	_ring = null
	if _burst and is_instance_valid(_burst):
		var b := _burst
		var old: Tween = b.get_meta("tw", null)
		if old and old.is_valid():
			old.kill()
		var tw := b.create_tween()
		tw.tween_property(b, "modulate:a", 0.0, 0.18).set_delay(0.08)
		tw.tween_callback(func() -> void: b.visible = false)
		b.set_meta("tw", tw)
	_burst = null


func _place_burst() -> void:
	if _burst == null or not is_instance_valid(m):
		return
	var cam: Camera3D = match_node.camera
	var c := cam.unproject_position(m.global_position)
	var ds := (cam.unproject_position(m.global_position + dir) - c).normalized()
	_burst.position = c - _burst.size * 0.5 - ds * 34.0


func _make_burst() -> Control:
	var c := Control.new()
	c.size = Vector2(170, 170)
	c.pivot_offset = c.size * 0.5
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outline := Polygon2D.new()
	var fill := Polygon2D.new()
	var po := PackedVector2Array()
	var pf := PackedVector2Array()
	var n := 14
	for i in range(n * 2):
		var a := TAU * float(i) / float(n * 2) - PI * 0.5
		var r := 84.0 if i % 2 == 0 else 52.0
		var rr := r * (0.92 + 0.12 * sin(float(i) * 2.7))
		po.append(c.size * 0.5 + Vector2(cos(a), sin(a)) * (rr + 6.0))
		pf.append(c.size * 0.5 + Vector2(cos(a), sin(a)) * rr)
	outline.polygon = po
	outline.color = Color(0.08, 0.06, 0.1)
	fill.polygon = pf
	fill.color = Color(1.0, 0.86, 0.2)
	c.add_child(outline)
	c.add_child(fill)
	var l := Label.new()
	l.text = "¡PAM!"
	l.add_theme_font_override("font", load("res://assets/fonts/LilitaOne-Regular.ttf"))
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_color", Color(0.95, 0.25, 0.2))
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.1))
	l.add_theme_constant_override("outline_size", 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = c.size
	l.rotation = -0.18
	l.pivot_offset = c.size * 0.5
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(l)
	return c
