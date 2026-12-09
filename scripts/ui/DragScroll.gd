extends Node
class_name DragScroll
## Deja deslizar un ScrollContainer con el dedo aunque el toque empiece encima de un botón.
## Si arrastras más de DRAG_PX, el botón ya no se presiona al soltar. Al soltar sigue
## resbalando tantito (inercia). Uso: DragScroll.attach(mi_scroll_container)

const DRAG_PX := 14.0

var _scroll: ScrollContainer
var _down := false
var _dist := 0.0
var _vel := 0.0
var _injecting := false


static func attach(sc: ScrollContainer) -> DragScroll:
	var d := DragScroll.new()
	d._scroll = sc
	# el arrastre lo hacemos aquí; el del contenedor contaría doble
	sc.scroll_deadzone = 100000
	sc.add_child(d)
	return d


func _input(event: InputEvent) -> void:
	if _injecting or not is_instance_valid(_scroll) or not _scroll.is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_down = _scroll.get_global_rect().has_point(event.position) and not covered(_scroll)
			_dist = 0.0
			_vel = 0.0
		else:
			_down = false
	elif event is InputEventScreenDrag and _down:
		var dy: float = event.relative.y
		_dist += absf(dy)
		_scroll.scroll_vertical -= int(dy)
		_vel = -dy * 60.0
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		# fue arrastre: el botón no debe presionarse. Le mandamos la soltada lejos para
		# que se le quite lo apretado sin disparar su "pressed".
		if _dist > DRAG_PX:
			get_viewport().set_input_as_handled()
			var far := event.duplicate() as InputEventMouseButton
			far.position = Vector2(-9999, -9999)
			far.global_position = far.position
			_injecting = true
			Input.parse_input_event(far)
			_injecting = false
			_dist = 0.0


## ¿Hay una ventana encima (bolsa, ficha, visor…) que no contiene a este nodo?
## Entonces lo de abajo no debe moverse aunque el dedo pase por su área.
static func covered(n: Node) -> bool:
	var top: Node = null
	for m in n.get_tree().get_nodes_in_group("menu_modal"):
		if (m as Node).is_inside_tree() and (top == null or (m as Node).is_greater_than(top)):
			top = m
	return top != null and not top.is_ancestor_of(n)


func _process(delta: float) -> void:
	if _down or absf(_vel) < 5.0 or not is_instance_valid(_scroll):
		return
	if covered(_scroll):
		_vel = 0.0
		return
	_scroll.scroll_vertical += int(_vel * delta)
	_vel = move_toward(_vel, 0.0, 2600.0 * delta)
