extends Node3D
class_name BotanaBag
## Bolsa de papitas BotoanaZ en 3D con cel-shading y contorno de tinta (estilo del juego).
## Se usará en las Bolsas de Papitas (cofres) del menú.

const BAG_SCENE := preload("res://assets/models/bolsa_botoanaz.glb")
const TOON_SHADER := preload("res://assets/shaders/toon_object.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")
const LABELS := {
	"chile": preload("res://assets/textures/botanaz/bolsa_frente_chile.png"),
	"queso": preload("res://assets/textures/botanaz/bolsa_frente_queso.png"),
}
const BACK_LABEL := preload("res://assets/textures/botanaz/bolsa_reverso.png")

@export var flavor: String = "chile"


func _ready() -> void:
	var model := BAG_SCENE.instantiate() as Node3D
	add_child(model)
	for mi in _find_meshes(model):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(mi.mesh.get_surface_count()):
			var is_back := s == 1
			var mat := ShaderMaterial.new()
			mat.shader = TOON_SHADER
			mat.set_shader_parameter("use_texture", true)
			mat.set_shader_parameter("albedo_tex", BACK_LABEL if is_back else LABELS.get(flavor, LABELS["chile"]))
			mat.set_shader_parameter("tint_color", Color(1.0, 1.0, 1.0))
			mat.set_shader_parameter("specular_size", 0.07)  # brillo duro de bolsa metalizada
			mat.set_shader_parameter("shadow_tint", 0.62)
			mat.set_shader_parameter("rim_strength", 0.5)
			mat.set_shader_parameter("ink_rim_darkness", 0.25)
			var outline := ShaderMaterial.new()
			outline.shader = OUTLINE_SHADER
			outline.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.08, 1.0))
			outline.set_shader_parameter("outline_width", 0.02)
			mat.next_pass = outline
			mi.set_surface_override_material(s, mat)


func _find_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_find_meshes(c))
	return out
