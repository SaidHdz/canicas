extends Control
## Tarjeta de Dev.Diavlo Studios (igual a la de carga de Godot, así no se nota el cambio).
## Se queda un momento, un toque la salta, y se funde con el menú mientras éste carga en segundo plano.

const NEXT := "res://scenes/menu/Menu.tscn"
const HOLD := 1.4
var _leaving := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ResourceLoader.load_threaded_request(NEXT)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.07, 0.09)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var img := TextureRect.new()
	img.texture = preload("res://assets/ui/splash/boot_splash.png")
	img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(img)
	get_tree().create_timer(HOLD).timeout.connect(_go)
	get_tree().create_timer(8.0).timeout.connect(_go)


func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) \
			or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed):
		get_viewport().set_input_as_handled()
		_go()


func _go() -> void:
	if _leaving:
		return
	_leaving = true
	await RenderingServer.frame_post_draw
	var snap := TextureRect.new()
	snap.texture = ImageTexture.create_from_image(get_viewport().get_texture().get_image())
	snap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	snap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	snap.stretch_mode = TextureRect.STRETCH_SCALE
	snap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.add_child(snap)
	get_tree().root.add_child(layer)
	while ResourceLoader.load_threaded_get_status(NEXT) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var scene: PackedScene = null
	if ResourceLoader.load_threaded_get_status(NEXT) == ResourceLoader.THREAD_LOAD_LOADED:
		scene = ResourceLoader.load_threaded_get(NEXT)
	if scene == null:
		scene = load(NEXT)
	get_tree().change_scene_to_packed(scene)
	var tw := snap.create_tween()
	tw.tween_property(snap, "modulate:a", 0.0, 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(layer.queue_free)
