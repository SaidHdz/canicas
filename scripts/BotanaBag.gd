extends Node3D
class_name BotanaBag
## Bolsa de papitas BotoanaZ en 3D con cel-shading y contorno de tinta (estilo del juego).
## Se usará en las Bolsas de Papitas (cofres) del menú.

const BAG_SCENE := preload("res://assets/models/bolsa_botoanaz.glb")
const TOON_SHADER := preload("res://assets/shaders/flat_textured.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")
const LABELS := {
	"chile": preload("res://assets/textures/botanaz/bolsa_frente_chile.png"),
	"queso": preload("res://assets/textures/botanaz/bolsa_frente_queso.png"),
}
const BACK_LABEL := preload("res://assets/textures/botanaz/bolsa_reverso.png")

@export var flavor: String = "chile"
## Tinte por tamaño (la familiar sale dorada)
@export var tint: Color = Color(1, 1, 1)


static func for_kind(kind: String) -> BotanaBag:
	var b := BotanaBag.new()
	match kind:
		"mediana":
			b.flavor = "queso"
		"familiar":
			b.flavor = "chile"
			b.tint = Color(1.0, 0.86, 0.55)
	return b


func _ready() -> void:
	var model := BAG_SCENE.instantiate() as Node3D
	add_child(model)
	for mi in _find_meshes(model):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(mi.mesh.get_surface_count()):
			var is_back := s == 1
			var mat := ShaderMaterial.new()
			mat.shader = TOON_SHADER
			mat.set_shader_parameter("albedo_tex", BACK_LABEL if is_back else LABELS.get(flavor, LABELS["chile"]))
			mat.set_shader_parameter("tint_color", tint)
			var outline := ShaderMaterial.new()
			outline.shader = OUTLINE_SHADER
			outline.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.08, 1.0))
			outline.set_shader_parameter("outline_width", 0.03)
			mat.next_pass = outline
			mi.set_surface_override_material(s, mat)


func _find_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_find_meshes(c))
	return out
