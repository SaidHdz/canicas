extends Area3D
class_name Hole

signal marble_captured(marble: Marble)
signal matona_drowned(marble: Marble)

@export var pit_radius: float = 1.15
@export var pit_depth: float = 0.52
@export var settle_radius: float = 0.68
@export var max_capture_speed: float = 4.2
@export var slope_gravity: float = 24.0

var capture_enabled: bool = true
var capture_locked_this_shot: bool = false
var _inside_pit_ids: Dictionary = {}

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var pit_mesh: MeshInstance3D = $PitMesh
@onready var rim_mesh: MeshInstance3D = $RimMesh


func _ready() -> void:
	if pit_mesh:
		pit_mesh.visible = false
	if rim_mesh:
		rim_mesh.visible = false


## Muerte súbita: cambia el tamaño del pozo (la forma se duplica para no tocar la del .tscn).
func set_pit_size(radius: float, settle: float) -> void:
	pit_radius = radius
	settle_radius = settle
	if collision_shape and collision_shape.shape is CylinderShape3D:
		if not collision_shape.has_meta("own_shape"):
			collision_shape.shape = collision_shape.shape.duplicate()
			collision_shape.set_meta("own_shape", true)
		(collision_shape.shape as CylinderShape3D).radius = radius


## Una canica que ya estaba quieta dentro del pozo no se corona sola al crecer el pozo.
func mark_inside(m: Marble) -> void:
	_inside_pit_ids[m.get_instance_id()] = true


func reset_for_round() -> void:
	capture_enabled = true
	capture_locked_this_shot = false
	_inside_pit_ids.clear()


func reset_shot_lock() -> void:
	capture_locked_this_shot = false
	for body in get_overlapping_bodies():
		if body is Marble and is_instance_valid(body) and body.is_inside_tree():
			var m := body as Marble
			if not m.is_eliminated and m.linear_velocity.length() < 0.05:
				var d := Vector2(m.global_position.x, m.global_position.z).distance_to(Vector2(global_position.x, global_position.z))
				if d <= settle_radius:
					_inside_pit_ids[m.get_instance_id()] = true


func _physics_process(_delta: float) -> void:
	if not capture_enabled or not is_inside_tree():
		return

	var hole_xz := Vector2(global_position.x, global_position.z)
	var bodies := get_overlapping_bodies()

	# Clean up lock entries for marbles that left the pit or were freed
	var still_present: Dictionary = {}
	for body in bodies:
		if body is Marble and is_instance_valid(body) and body.is_inside_tree():
			var m := body as Marble
			var d := Vector2(m.global_position.x, m.global_position.z).distance_to(hole_xz)
			if d < pit_radius * 0.95:
				still_present[m.get_instance_id()] = true
	for old_id in _inside_pit_ids.keys():
		if not still_present.has(old_id):
			_inside_pit_ids.erase(old_id)

	var best_capture_candidate: Marble = null
	var best_dist := 99999.0

	for body in bodies:
		if not (body is Marble) or not is_instance_valid(body) or not body.is_inside_tree():
			continue
		var marble := body as Marble
		if marble.is_eliminated or marble.is_airborne() or marble.is_clone:
			continue

		var m_xz := Vector2(marble.global_position.x, marble.global_position.z)
		var dist := m_xz.distance_to(hole_xz)
		if dist > settle_radius or marble.linear_velocity.length() > max_capture_speed:
			continue

		if marble.is_matona:
			if marble.has_left_pit_since_matona:
				# Ya no elimina: solo le quita la Matona. Se marca como "dentro del pozo"
				# y se bloquea el tiro para que no se vuelva a coronar al instante.
				_inside_pit_ids[marble.get_instance_id()] = true
				capture_locked_this_shot = true
				matona_drowned.emit(marble)
		elif not capture_locked_this_shot and not _inside_pit_ids.has(marble.get_instance_id()):
			if dist < best_dist:
				best_dist = dist
				best_capture_candidate = marble

	# Crown at most ONE marble per shot, preventing 2-marble infinite ping-pong!
	if best_capture_candidate != null:
		capture_locked_this_shot = true
		_inside_pit_ids[best_capture_candidate.get_instance_id()] = true
		marble_captured.emit(best_capture_candidate)
