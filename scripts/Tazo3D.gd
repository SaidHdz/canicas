extends Node3D
class_name Tazo3D
## Tazo en 3D (modelos de Blender en assets/models). Plástico, Peluche y Holográfico usan el disco;
## Metal usa la tapa de lata con borde enrollado. El look de cada material lo da tazo.gdshader.

const DISC_SCENE := preload("res://assets/models/tazo_disco.glb")
const LATA_SCENE := preload("res://assets/models/tazo_lata.glb")
const TAZO_SHADER := preload("res://assets/shaders/tazo.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")
const FUR_SHADER := preload("res://assets/shaders/tazo_fur.gdshader")
## Capas de pelo del Peluche (más capas = más denso, más costo)
const FUR_SHELLS := 5
const FUR_LEN := 0.045

const PART_BY_SURFACE := {"TazoFace": 0, "TazoBack": 1, "TazoRim": 2}
## Arte de personajes: PNG 1024x1024 con transparencia (ver assets/tazos/README.md).
const CHARACTERS_DIR := "res://assets/tazos/personajes/"
## Personaje de la marca BotoanaZ: se usa en todo Tazo que aún no tenga arte propio.
const FALLBACK_CHARACTER := "mascota"

var tazo_id: String = "bombocha"
var material_id: String = "plastico"
var character_id: String = ""
var character_texture: Texture2D = null
var _model: Node3D = null


## character_id: nombre del PNG en assets/tazos/personajes/ (por defecto, el id del Tazo).
## Si no existe, usa la mascota de BotoanaZ (y si tampoco existe, un emblema provisional).
func setup(p_tazo_id: String, p_material_id: String = "", p_character_id: String = "") -> void:
	tazo_id = p_tazo_id
	material_id = p_material_id if p_material_id != "" else GameConfig.get_tazo_material(p_tazo_id)
	character_id = p_character_id if p_character_id != "" else p_tazo_id
	character_texture = load_character(character_id)
	if is_inside_tree():
		_build()


static func load_character(id: String) -> Texture2D:
	var path := CHARACTERS_DIR + id + ".png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var fb := CHARACTERS_DIR + FALLBACK_CHARACTER + ".png"
	if ResourceLoader.exists(fb):
		return load(fb) as Texture2D
	return null


func _ready() -> void:
	_build()


func _build() -> void:
	if _model:
		_model.queue_free()
	var scene: PackedScene = LATA_SCENE if material_id == "metal" else DISC_SCENE
	_model = scene.instantiate() as Node3D
	add_child(_model)
	var mode := TazoDB.get_material_mode(material_id)
	var col := TazoDB.get_color(tazo_id)
	for mi in _find_meshes(_model):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(mi.mesh.get_surface_count()):
			var mat := ShaderMaterial.new()
			mat.shader = TAZO_SHADER
			mat.set_shader_parameter("material_mode", mode)
			mat.set_shader_parameter("part", int(PART_BY_SURFACE.get(_surface_name(mi.mesh, s), 0)))
			mat.set_shader_parameter("art_color", col)
			mat.set_shader_parameter("art_color2", col.darkened(0.45).lerp(Color(0.2, 0.3, 0.9), 0.35))
			mat.set_shader_parameter("has_character", character_texture != null)
			if character_texture:
				mat.set_shader_parameter("character_tex", character_texture)
			var part := int(PART_BY_SURFACE.get(_surface_name(mi.mesh, s), 0))
			var last := mat
			if material_id == "peluche" and part != 1:
				for k in FUR_SHELLS:
					var fur := ShaderMaterial.new()
					fur.shader = FUR_SHADER
					fur.set_shader_parameter("part", part)
					fur.set_shader_parameter("shell_t", float(k + 1) / float(FUR_SHELLS))
					fur.set_shader_parameter("fur_len", FUR_LEN)
					fur.set_shader_parameter("art_color", mat.get_shader_parameter("art_color"))
					fur.set_shader_parameter("art_color2", mat.get_shader_parameter("art_color2"))
					fur.set_shader_parameter("has_character", character_texture != null)
					if character_texture:
						fur.set_shader_parameter("character_tex", character_texture)
					last.next_pass = fur
					last = fur
			var outline := ShaderMaterial.new()
			outline.shader = OUTLINE_SHADER
			outline.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.08, 1.0))
			outline.set_shader_parameter("outline_width", 0.03 + (FUR_LEN if material_id == "peluche" else 0.0))
			last.next_pass = outline
			mi.set_surface_override_material(s, mat)


func _surface_name(mesh: Mesh, idx: int) -> String:
	# Godot nombra cada superficie con el material de glTF; si no, usa el orden de Blender
	var n := ""
	if mesh is ArrayMesh:
		n = (mesh as ArrayMesh).surface_get_name(idx)
	if n == "" or not PART_BY_SURFACE.has(n):
		var mat := mesh.surface_get_material(idx)
		if mat and PART_BY_SURFACE.has(mat.resource_name):
			return mat.resource_name
		return ["TazoFace", "TazoBack", "TazoRim"][clampi(idx, 0, 2)]
	return n


func _find_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_find_meshes(c))
	return out


## Animación al activar un Tazo: brinca sobre la canica dando vueltas y se mete en ella.
## Versión exagerada: sube grande girando, se queda flotando con bamboleo y azota la canica.
## on_slam se llama justo al pegar (para sonido/impacto).
func play_activation_big(target: Node3D, base_scale: float, on_slam: Callable) -> void:
	scale = Vector3.ONE * 0.01
	var y0 := position.y
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(self, "scale", Vector3.ONE * base_scale * 1.15, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position:y", y0 + 1.6, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "rotation:x", TAU * 2.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "rotation:y", TAU, 0.75)
	tw.chain().tween_property(self, "scale", Vector3.ONE * base_scale, 0.12)
	# flota un momento con bamboleo para que se vea el dibujo
	tw.chain().tween_method(func(t: float) -> void:
		rotation.z = sin(t * TAU * 2.0) * 0.12 * (1.0 - t)
		position.y = y0 + 1.6 + sin(t * TAU) * 0.12, 0.0, 1.0, 0.5)
	# toma vuelo y azota
	tw.chain().tween_property(self, "position:y", y0 + 2.2, 0.1).set_ease(Tween.EASE_OUT)
	tw.chain().set_parallel(true)
	var end_pos := target.global_position if is_instance_valid(target) else global_position
	tw.tween_property(self, "global_position", end_pos, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector3.ONE * base_scale * 0.6, 0.14)
	tw.chain().tween_callback(func() -> void:
		if on_slam.is_valid():
			on_slam.call())
	tw.chain().tween_property(self, "scale", Vector3(base_scale * 1.3, base_scale * 0.2, base_scale * 1.3), 0.06)
	tw.chain().tween_property(self, "scale", Vector3.ONE * 0.05, 0.14).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)


func play_activation(target: Node3D, base_scale: float = 0.8) -> void:
	scale = Vector3.ONE * 0.01
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(self, "scale", Vector3.ONE * base_scale, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position:y", position.y + 0.9, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "rotation:x", TAU, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "rotation:y", TAU, 0.7)   # vuelta completa: termina mostrando la cara
	tw.chain().tween_interval(0.15)
	tw.chain().set_parallel(true)
	var end_pos := target.global_position if is_instance_valid(target) else global_position
	tw.tween_property(self, "global_position", end_pos, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)
