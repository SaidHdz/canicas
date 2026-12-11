extends CanvasLayer
## Transición entre partidas (autoload `Transition`): los cuadros del fondo del menú tapan la pantalla en
## diagonal (de abajo a la derecha hacia arriba a la izquierda), sale un consejo tonto mientras carga, y se
## destapan en el mismo orden. La partida de billar espera a `revealed` para dejar caer la mesa.
##   Transition.go_to("res://scenes/Billiard.tscn")   cambia de escena
##   Transition.cover_then(start_round)                 lo mismo pero sin cambiar de escena (OTRA PARTIDA)

signal revealed

const SHADER := preload("res://assets/shaders/transition_squares.gdshader")
const COVER_T := 0.55     # en cuánto se tapa (y se destapa) la pantalla
const TIP_MIN_T := 1.5    # lo mínimo que se queda el consejo, aunque cargue rápido
const TIPS := [
	"Mete las canicas en los hoyos. De nada.",
	"Si no le pegas a nada, no pasa nada.",
	"Las canicas son redondas. Úsalo a tu favor.",
	"Tirar más fuerte hace que la canica vaya más fuerte.",
	"Meter tu tiradora es malo. Muy malo.",
	"El bot no tiene sentimientos. Todavía.",
	"Si pierdes, intenta ganar.",
	"Los hoyos no muerden. Casi nunca.",
	"Apuntar ayuda bastante.",
	"La mesa no se mueve. Bueno, a veces sí.",
	"Tu rival también quiere ganar. Qué raro.",
	"Los Tazos sirven más si los usas.",
	"Respirar entre tiros es opcional, pero se recomienda.",
	"Ninguna canica salió lastimada en este juego. Bueno, algunas.",
	"Si la canica entra, cuenta.",
	"Las canicas de tu color son tuyas. Quién lo diría.",
	"Practica. O no. Tú sabrás.",
	"Echarle la culpa al lag también es una estrategia.",
	"El 100% de los tiros que no haces no entran.",
	"Cuando dudes, tira.",
]

var busy := false
var _rect: ColorRect
var _mat: ShaderMaterial
var _box: VBoxContainer
var _tip: Label
var _last_tip := -1


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP   # mientras tapa, no se pica nada abajo
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)
	_box = VBoxContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", 14)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.visible = false
	add_child(_box)
	var head := UiKit.label("CONSEJO DE PRO", 30, UiKit.YELLOW, 10)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(head)
	_tip = UiKit.label("", 40, UiKit.CREAM, 12)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size = Vector2(600, 0)
	_box.add_child(_tip)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter("size_px", vp)
	_box.custom_minimum_size = Vector2(minf(620.0, vp.x - 60.0), 0)
	_tip.custom_minimum_size.x = _box.custom_minimum_size.x
	_box.reset_size()
	_box.position = (vp - _box.size) * 0.5


## Tapa, cambia de escena mientras se ve el consejo y destapa.
func go_to(path: String) -> void:
	if busy:
		return
	ResourceLoader.load_threaded_request(path)
	await _cover()
	var t0 := Time.get_ticks_msec()
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var ps := ResourceLoader.load_threaded_get(path) as PackedScene
	await _wait_until(t0)
	if ps:
		get_tree().change_scene_to_packed(ps)
	else:
		get_tree().change_scene_to_file(path)
	# que la escena nueva arme todo (su _ready) antes de destaparla
	await get_tree().process_frame
	await get_tree().process_frame
	await _reveal()


## Tapa, corre `work` (p. ej. armar otra ronda) mientras se ve el consejo y destapa.
func cover_then(work: Callable) -> void:
	if busy:
		return
	await _cover()
	var t0 := Time.get_ticks_msec()
	if work.is_valid():
		work.call()
	await get_tree().process_frame
	await _wait_until(t0)
	await _reveal()


func _wait_until(t0: int) -> void:
	while Time.get_ticks_msec() - t0 < int(TIP_MIN_T * 1000.0):
		await get_tree().process_frame


func _cover() -> void:
	busy = true
	_layout()
	_mat.set_shader_parameter("phase", 0.0)
	_rect.visible = true
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void: _mat.set_shader_parameter("phase", v), 0.0, 1.0, COVER_T)
	await tw.finished
	_show_tip()


func _show_tip() -> void:
	var i := randi() % TIPS.size()
	if i == _last_tip:
		i = (i + 1) % TIPS.size()
	_last_tip = i
	_tip.text = String(TIPS[i])
	_box.visible = true
	_box.modulate.a = 0.0
	_layout()
	_box.scale = Vector2.ONE * 0.9
	_box.pivot_offset = _box.size * 0.5
	var tw := create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(_box, "modulate:a", 1.0, 0.18)
	tw.tween_property(_box, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _reveal() -> void:
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_box, "modulate:a", 0.0, 0.15)
	tw.tween_callback(func() -> void: _box.visible = false)
	tw.tween_method(func(v: float) -> void: _mat.set_shader_parameter("phase", v), 1.0, 2.0, COVER_T)
	await tw.finished
	_rect.visible = false
	busy = false
	revealed.emit()
