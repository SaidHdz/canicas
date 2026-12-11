class_name Replay4K
extends Control
## CAUGHT IN 4K: vuelve a pasar en cámara lenta un tiro épico (o un desastre). No es video: BilliardMatch
## guarda dónde estaba cada canica en cada cuadro de física del tiro, y aquí se dibujan copias de las
## canicas en esas posiciones (las de verdad se esconden y el juego se pausa). Tocar = salir.

signal finished

const FPS := 60.0
const SLOW := 0.45          # velocidad de la repetición
const MAX_SECS := 6.5       # si el pedazo es largo, se acelera para no pasar de esto
const BAR := 120.0
const RED := Color(0.93, 0.18, 0.2)

## clip: {"frames": [{id: [Transform3D, visible]}...], "src": {id: [mesh, material_override, surface_mat]}, "kind": "epico"|"suerte"|"desastre"}
var clip: Dictionary = {}
var world: Node3D = null          # donde se ponen las copias (el partido)
var hide_node: Node3D = null      # las canicas de verdad (se esconden mientras)

var _ghosts := {}
var _start := 0
var _end := 0
var _f := 0.0
var _speed := SLOW
var _root: Node3D
var _was_paused := false
var _hold := 0.0
var _t := 0.0
var _stamp: Label
var _rec: Label
var _done := false
var _hidden: Array = []


static func play(parent: Node, p_world: Node3D, p_hide: Node3D, p_clip: Dictionary) -> Replay4K:
	var r := Replay4K.new()
	r.clip = p_clip
	r.world = p_world
	r.hide_node = p_hide
	parent.add_child(r)
	return r


## Tramo que vale la pena: desde 1.5 s antes de que algo caiga hasta medio segundo después de lo último.
static func window(frames: Array) -> Vector2i:
	var n := frames.size()
	var first := -1
	var last := -1
	for i in range(1, n):
		var prev: Dictionary = frames[i - 1]
		var cur: Dictionary = frames[i]
		for id in prev:
			var was: bool = prev[id][1]
			var now: bool = cur[id][1] if cur.has(id) else false
			if was and not now:
				if first < 0:
					first = i
				last = i
	if first < 0:
		return Vector2i(maxi(0, n - int(FPS * 3.0)), n - 1)
	return Vector2i(maxi(0, first - int(FPS * 1.5)), mini(n - 1, last + int(FPS * 0.6)))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("menu_modal")   # el botón de regresar del teléfono sale de la repetición
	_was_paused = get_tree().paused
	get_tree().paused = true
	var frames: Array = clip.get("frames", [])
	var w := window(frames)
	_start = w.x
	_end = w.y
	_f = float(_start)
	var secs := float(_end - _start) / FPS / SLOW
	_speed = SLOW * maxf(1.0, secs / MAX_SECS)
	_root = Node3D.new()
	_root.process_mode = Node.PROCESS_MODE_ALWAYS
	world.add_child(_root)
	var src: Dictionary = clip.get("src", {})
	for id in src:
		var s: Array = src[id]
		var mi := MeshInstance3D.new()
		mi.mesh = s[0]
		mi.material_override = s[1]
		if s[2] != null:
			mi.set_surface_override_material(0, s[2])
		mi.visible = false
		_root.add_child(mi)
		_ghosts[id] = mi
	if hide_node:
		hide_node.visible = false
	# lo que estaba en pantalla (letreros, festejos, botones) se esconde: solo la mesa y las canicas
	for c in get_parent().get_children():
		if c != self and c is CanvasItem and (c as CanvasItem).visible:
			_hidden.append(c)
			(c as CanvasItem).visible = false
	_build_ui()
	_apply(_f)


func _build_ui() -> void:
	var vs := get_viewport_rect().size
	for y in [0.0, vs.y - BAR]:
		var bar := ColorRect.new()
		bar.color = Color(0.02, 0.01, 0.04, 0.92)
		bar.position = Vector2(0, y)
		bar.size = Vector2(vs.x, BAR)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
	_rec = UiKit.label("● REC", 30, RED, 6)
	_rec.position = Vector2(28, 38)
	add_child(_rec)
	var spd := UiKit.label("x%.1f" % _speed, 26, Color.WHITE, 6)
	spd.position = Vector2(vs.x - 120, 42)
	add_child(spd)
	var kind := String(clip.get("kind", "epico"))
	var txt: String = {"epico": "¡TIRAZO ÉPICO!", "suerte": "¡PURA SUERTE!", "desastre": "DESASTRE TOTAL"}.get(kind, "¡TIRAZO ÉPICO!")
	var k := UiKit.label(txt, 30, UiKit.YELLOW if kind != "desastre" else UiKit.CORAL, 8)
	k.position = Vector2(28, vs.y - BAR + 18)
	add_child(k)
	var wm := UiKit.label("SUPER CURSED POOL", 22, Color(1, 1, 1, 0.75), 6)
	wm.position = Vector2(28, vs.y - BAR + 66)
	add_child(wm)
	var tap := UiKit.label("TOCA PARA SALIR", 20, Color(1, 1, 1, 0.6), 5)
	tap.reset_size()
	tap.position = Vector2(vs.x - tap.size.x - 24, vs.y - BAR + 70)
	add_child(tap)
	# el sello: entra grande y se azota
	_stamp = UiKit.label("CAUGHT IN 4K", 64, RED, 12)
	_stamp.reset_size()
	_stamp.pivot_offset = _stamp.size * 0.5
	_stamp.position = Vector2(vs.x * 0.5, BAR + 70) - _stamp.size * 0.5
	_stamp.rotation = -0.12
	add_child(_stamp)
	_stamp.scale = Vector2(2.6, 2.6)
	_stamp.modulate.a = 0.0
	var tw := _stamp.create_tween().set_ignore_time_scale(true)
	tw.tween_property(_stamp, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_stamp, "modulate:a", 1.0, 0.12)


func _process(_delta: float) -> void:
	if _done:
		return
	# tiempo real (los hitstops del juego cambian time_scale; aquí no deben contar)
	var dt := get_process_delta_time() / maxf(Engine.time_scale, 0.05)
	_t += dt
	_rec.visible = fmod(_t, 1.0) < 0.6
	if _f < float(_end):
		_f = minf(_f + dt * FPS * _speed, float(_end))
		_apply(_f)
	else:
		_hold += dt
		if _hold > 0.8:
			_finish()


func _apply(f: float) -> void:
	var frames: Array = clip.get("frames", [])
	if frames.is_empty():
		return
	var i := clampi(int(f), 0, frames.size() - 1)
	var j := mini(i + 1, frames.size() - 1)
	var k := f - float(i)
	var a: Dictionary = frames[i]
	var b: Dictionary = frames[j]
	for id in _ghosts:
		var g: MeshInstance3D = _ghosts[id]
		if not a.has(id):
			g.visible = false
			continue
		var ta: Transform3D = a[id][0]
		g.visible = bool(a[id][1])
		if b.has(id) and bool(b[id][1]):
			g.global_transform = ta.interpolate_with(b[id][0], k)
		else:
			g.global_transform = ta


func _gui_input(event: InputEvent) -> void:
	var pressed := (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed) \
		or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed)
	if pressed and _t > 0.3:
		accept_event()
		_finish()


func _close() -> void:   # botón de regresar del teléfono
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(_root):
		_root.queue_free()
	if hide_node and is_instance_valid(hide_node):
		hide_node.visible = true
	for c in _hidden:
		if is_instance_valid(c):
			(c as CanvasItem).visible = true
	get_tree().paused = _was_paused
	finished.emit()
	queue_free()
