extends Node
## Botón (o gesto) de regresar del teléfono (autoload "BackNav"). Ya no cierra el juego
## (application/config/quit_on_go_back = false): hace lo mismo que el botón de regresar del juego.
##   1. Si hay una ventana encima (grupo "menu_modal"), la cierra: la de más arriba.
##      Cada ventana puede decir cómo cerrarse con la meta "on_back" (Callable) o un método
##      _close()/close(); si no tiene, se quita.
##   2. En partida: si ya terminó, MENÚ; si está en pausa, CONTINUAR; si no, abre la pausa.
##   3. En el menú: si estás en Tienda o Mazo, regresa a Inicio; en Inicio manda el juego al fondo
##      (como el botón de inicio del teléfono), sin cerrarlo.
## En PC la tecla Esc hace lo mismo (para probar).

var _last := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE \
			and not OS.has_feature("mobile"):
		go_back()
		get_viewport().set_input_as_handled()


func go_back() -> void:
	# algunos teléfonos mandan dos avisos por un solo gesto
	var now := Time.get_ticks_msec()
	if now - _last < 250:
		return
	_last = now
	if _close_top_modal():
		return
	var sc := get_tree().current_scene
	if sc == null:
		return
	if sc.has_method("_on_back"):
		sc.call("_on_back")
	elif sc is BilliardMatch:
		_match_back(sc as BilliardMatch)
	elif sc.has_method("_go_to") and "tab" in sc:
		if int(sc.get("tab")) != 1:
			sc.call("_go_to", 1)
		else:
			SettingsModal.send_to_background()
	elif sc.has_method("_on_pause_pressed"):
		# modo libre viejo (Main.gd)
		var pm = sc.get("pause_modal")
		if pm and pm.visible:
			sc.call("_on_resume_pressed")
		else:
			sc.call("_on_pause_pressed")


func _close_top_modal() -> bool:
	var top: Node = null
	for n in get_tree().get_nodes_in_group("menu_modal"):
		if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
			continue
		if n.is_queued_for_deletion():
			continue
		if top == null or _is_above(n, top):
			top = n
	if top == null:
		return false
	if top.has_meta("on_back"):
		var cb: Callable = top.get_meta("on_back")
		if cb.is_valid():
			cb.call()
			return true
	if top.has_method("_close"):
		top.call("_close")
	elif top.has_method("close"):
		top.call("close")
	elif top.has_method("_advance"):
		top.call("_advance")   # abriendo bolsa: como tocar para seguir
	else:
		top.queue_free()
	return true


## ¿`a` se dibuja encima de `b`? (más adelante en el árbol: hijo o hermano posterior)
func _is_above(a: Node, b: Node) -> bool:
	return a.is_greater_than(b)


func _match_back(m: BilliardMatch) -> void:
	if m.game_over_modal.visible:
		m._on_menu_pressed()
	elif m.pause_modal.visible:
		m._on_resume_pressed()
	else:
		m._on_pause_pressed()
