extends RigidBody3D
class_name Dice3D
## Dado físico del Tazo DADOS (modelo de Blender): se avienta, gira, rebota con peso y se
## asienta. El resultado sale de la cara que quedó arriba. No toca las canicas.

const LAYER_DICE := 32
const SCALE := 1.15
const GRAV := 75.0
const PIPS_SCN := preload("res://assets/models/dado_puntos.glb")
const ARROW_SCN := preload("res://assets/models/dado_flecha.glb")
# caras en ejes locales (Godot): puntos de cada cara
const PIP_FACES := [[Vector3.UP, 1], [Vector3.DOWN, 2], [Vector3.RIGHT, 3], [Vector3.LEFT, 1],
	[Vector3.FORWARD, 2], [Vector3.BACK, 3]]
# flechas: [normal de la cara, hacia dónde apunta la flecha en esa cara]
const ARROW_FACES := [[Vector3.UP, Vector3.FORWARD], [Vector3.DOWN, Vector3.BACK], [Vector3.RIGHT, Vector3.UP],
	[Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.UP], [Vector3.BACK, Vector3.UP]]

var kind := "puntos"
var done := false
var value := 1
var on_clack: Callable
var _age := 0.0
var _still := 0.0
var _clack_cd := 0.0


static func create(p_kind: String, mat_maker: Callable) -> Dice3D:
	var d := Dice3D.new()
	d.kind = p_kind
	var vis: Node3D = (ARROW_SCN if p_kind == "flecha" else PIPS_SCN).instantiate()
	vis.scale = Vector3.ONE * SCALE
	d.add_child(vis)
	var accent := Color(0.08, 0.05, 0.12) if p_kind == "flecha" else Color(0.9, 0.18, 0.22)
	for mi in vis.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(m.mesh.get_surface_count()):
			var col := Color(0.97, 0.94, 0.87) if s == 0 else accent
			m.set_surface_override_material(s, mat_maker.call(col))
	return d


func _ready() -> void:
	mass = 2.5
	collision_layer = LAYER_DICE
	collision_mask = LAYER_DICE | 1 | 4
	continuous_cd = true
	gravity_scale = 0.0
	linear_damp = 0.6
	angular_damp = 1.6
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.22
	pm.friction = 0.95
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 2.0 * SCALE * 0.97
	cs.shape = box
	add_child(cs)
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_hit)


## Lo avienta desde `from` hacia `to` girando como loco.
func throw(from: Vector3, to: Vector3) -> void:
	global_position = from + Vector3(0, 2.2, 0)
	rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	linear_velocity = flat.normalized() * clampf(flat.length() * 1.6, 7.0, 13.0) + Vector3(0, 10.0, 0)
	angular_velocity = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)).normalized() * randf_range(16.0, 24.0)


func _physics_process(delta: float) -> void:
	if done:
		return
	_age += delta
	_clack_cd -= delta
	apply_central_force(Vector3(0, -GRAV * mass, 0))
	if linear_velocity.length() < 0.25 and angular_velocity.length() < 0.35 and _age > 0.5:
		_still += delta
	else:
		_still = 0.0
	if _still > 0.2 or _age > 4.0 or global_position.y < -4.0:
		_finish()


func _on_hit(_b: Node) -> void:
	var sp := linear_velocity.length()
	if _clack_cd > 0.0 or sp < 1.5 or not on_clack.is_valid():
		return
	_clack_cd = 0.08
	on_clack.call(clampf(sp / 12.0, 0.25, 1.0))


func _finish() -> void:
	done = true
	var faces := ARROW_FACES if kind == "flecha" else PIP_FACES
	var best := 0
	var best_y := -2.0
	for i in range(faces.size()):
		var y := (global_basis * (faces[i][0] as Vector3)).y
		if y > best_y:
			best_y = y
			best = i
	if kind == "flecha":
		var v := global_basis * (faces[best][1] as Vector3)
		var a := atan2(v.z, v.x) + PI * 0.5
		value = posmod(roundi(a / (PI * 0.25)), 8)
	else:
		value = int(faces[best][1])
	freeze = true
	# brinquito de "¡ya!"
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 1.15, 0.08)
	tw.tween_property(self, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func vanish() -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
