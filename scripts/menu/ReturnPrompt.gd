extends Control
class_name ReturnPrompt
## "SALISTE DE LA PARTIDA · TU AMIGO AÚN TE ESPERA": sale en el menú si dejaste una partida en red
## (con SALIR, o porque el sistema cerró la app) y todavía da tiempo de volver.
## NO = ya no vuelves (se le avisa al amigo). ENTRAR = regresas a la mesa tal como va.

const NET_SCENE := "res://scenes/NetBilliard.tscn"

var _panel: PanelContainer
var _sub: Label
var _btns: HBoxContainer
var _busy := false      # tocó ENTRAR y está reconectando
var _dots := 0.0


## Lo abre si hay a dónde volver. Devuelve null si no.
static func open_if_needed(parent: Control) -> ReturnPrompt:
	if Lan.return_left() < 2.0:
		Lan.clear_return()
		return null
	var p := ReturnPrompt.new()
	parent.add_child(p)
	return p


func _ready() -> void:
	add_to_group("menu_modal")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NAVY, 0.84)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiKit.box(Color(0.15, 0.10, 0.21), 22, 22, 4, UiKit.NAVY))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size.x = 600
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	_panel.add_child(v)
	var t := UiKit.label("SALISTE DE LA PARTIDA", 40, UiKit.YELLOW, 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var who := UiKit.label(tr("%s AÚN TE ESPERA") % _who(), 30, UiKit.CREAM, 8)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(who)
	_sub = UiKit.label("", 22, Color.WHITE, 6)
	_sub.add_theme_color_override("font_outline_color", UiBox.INK)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_sub)
	_btns = HBoxContainer.new()
	_btns.add_theme_constant_override("separation", 18)
	_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_btns)
	var no := UiKit.button("NO", UiKit.CORAL, 32, 92)
	no.custom_minimum_size.x = 220
	no.pressed.connect(_on_no)
	_btns.add_child(no)
	var go := UiKit.button("ENTRAR", UiKit.GREEN, 32, 92)
	go.custom_minimum_size.x = 260
	go.pressed.connect(_on_enter)
	_btns.add_child(go)
	Lan.link_changed.connect(_on_link)
	Lan.failed.connect(_on_failed)
	_tick_text()

	_panel.modulate.a = 0.0
	_panel.scale = Vector2.ONE * 0.9
	await get_tree().process_frame
	_panel.pivot_offset = _panel.size * 0.5
	var tw := _panel.create_tween().set_parallel(true)
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)
	tw.tween_property(_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_dots += delta
	_tick_text()


var _left := 0.0


func _tick_text() -> void:
	if _busy:
		_sub.text = tr("ENTRANDO") + ".".repeat(int(_dots * 2.5) % 4)
		return
	_left = Lan.return_left()
	if _left <= 0.0:
		Lan.give_up_return()
		_close()
		return
	_sub.text = tr("LA MESA SIGUE COMO LA DEJASTE · %d S") % int(ceil(_left))


## Nombre del amigo; el "TU AMIGO" de respaldo se traduce (solo para mostrar).
func _who() -> String:
	var n := Lan.return_name()
	return tr(n) if n == "TU AMIGO" else n


func _on_no() -> void:
	Lan.give_up_return()
	_close()


func _on_enter() -> void:
	if _busy:
		return
	_busy = true
	_btns.visible = false
	if Lan.come_back():
		get_tree().change_scene_to_file(NET_SCENE)   # la conexión seguía viva


func _on_link(up: bool) -> void:
	if up and _busy and Lan.resume:
		get_tree().change_scene_to_file(NET_SCENE)


func _on_failed(_reason: String) -> void:
	if not _busy:
		return
	_busy = false
	set_process(false)
	_sub.text = "YA NO SE PUDO VOLVER: LA PARTIDA SE ACABÓ"
	await get_tree().create_timer(1.8).timeout
	_close()


func _close() -> void:
	set_process(false)
	if Lan.link_changed.is_connected(_on_link):
		Lan.link_changed.disconnect(_on_link)
	if Lan.failed.is_connected(_on_failed):
		Lan.failed.disconnect(_on_failed)
	queue_free()
