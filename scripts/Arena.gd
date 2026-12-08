extends StaticBody3D
class_name Arena

const EARTH_SHADER := preload("res://assets/shaders/earthy_ground.gdshader")
const TOON_SHADER := preload("res://assets/shaders/toon_object.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")
const BOX_OUTLINE_SHADER := preload("res://assets/shaders/box_outline.gdshader")

# Enlarged lengthened vertical court (19.2m x 38.8m playable court!)
@export var half_width: float = 9.6
@export var half_length: float = 19.4
@export var pit_radius: float = 1.18
@export var pit_depth: float = 0.52
@export var wall_height: float = 2.6
@export var box_thickness: float = 1.45

var pit_center: Vector2 = Vector2.ZERO
var mud_center: Vector2 = Vector2(999.0, 999.0)
var mud_radius: float = 1.85
var obstacle_descriptors: Array[Dictionary] = []
var active_powerups: Array = []

var _earth_mat: ShaderMaterial = null
var _boxes_container: Node3D = null
var _obstacles_container: Node3D = null
var powerups_container: Node3D = null

var _outline_round_mat: ShaderMaterial = null
var _outline_box_mat: ShaderMaterial = null
var _bottlecap_mats: Array[ShaderMaterial] = []
var _bottlecap_white_mat: ShaderMaterial = null
var _rock_mat: ShaderMaterial = null
var _brake_bag_mat: ShaderMaterial = null

var _phys_bumper: PhysicsMaterial = null
var _phys_rock: PhysicsMaterial = null
var _phys_brake: PhysicsMaterial = null
var _shared_cap_mesh: CylinderMesh = null
var _shared_cap_top_mesh: CylinderMesh = null
var _shared_rock_mesh: SphereMesh = null
var _shared_box_mesh: BoxMesh = null

@onready var floor_mesh: MeshInstance3D = $FloorMesh
@onready var rim_mesh: MeshInstance3D = $RimMesh


func _ready() -> void:
	var wall_phys := PhysicsMaterial.new()
	wall_phys.bounce = 0.88
	wall_phys.friction = 0.02
	physics_material_override = wall_phys

	if rim_mesh:
		rim_mesh.visible = false

	_obstacles_container = Node3D.new()
	_obstacles_container.name = "ObstaclesContainer"
	add_child(_obstacles_container)

	powerups_container = Node3D.new()
	powerups_container.name = "PowerUpsContainer"
	add_child(powerups_container)

	_init_shared_obstacle_materials()
	_build_collision_walls()
	_init_floor_template()
	_build_surrounding_boxes()
	_rebuild_floor_for_pit()


static func sample_ground_height(xz: Vector2, p_radius: float = 1.18, p_depth: float = 0.52, p_center: Vector2 = Vector2.ZERO) -> float:
	var r := xz.distance_to(p_center)
	var h := 0.0
	if r < p_radius:
		var t := r / p_radius
		h -= p_depth * 0.5 * (1.0 + cos(PI * t))
	var lip := exp(-pow((r - p_radius * 1.06) / 0.20, 2.0)) * 0.05
	return h + lip


func is_point_in_mud(xz: Vector2) -> bool:
	return xz.distance_to(mud_center) < mud_radius


func generate_round_layout(randomize_layout: bool = true) -> Vector2:
	_clear_obstacles()

	if not randomize_layout:
		pit_center = Vector2.ZERO
		mud_center = Vector2(999.0, 999.0)
		mud_radius = 1.85
		_rebuild_floor_for_pit()
		return pit_center

	# Randomize Pozo anywhere in middle/upper court away from walls & South starting Raya
	pit_center = Vector2(
		randf_range(-half_width * 0.56, half_width * 0.56),
		randf_range(-half_length * 0.65, half_length * 0.20)
	)

	var placed_spots: Array[Dictionary] = [
		{"pos": pit_center, "r": pit_radius + 1.85},
		{"pos": Vector2(0.0, half_length - 1.5), "r": 4.2}, # Keep shared South launch Raya clear!
	]

	# Randomly include or skip Mud Trap with randomized radius!
	if randf() < 0.80:
		mud_radius = randf_range(1.55, 2.45)
		mud_center = _pick_free_spot(placed_spots, mud_radius + 1.0, -half_length + 3.2, half_length - 4.8)
		if mud_center.x < 900.0:
			placed_spots.append({"pos": mud_center, "r": mud_radius + 0.9})
	else:
		mud_center = Vector2(999.0, 999.0)

	_rebuild_floor_for_pit()

	# Fully randomized obstacle count (5 to 9) & random mix of Bumpers, Rocks, and Brake Blocks!
	var total_obs := randi_range(5, 9)
	for _i in range(total_obs):
		var roll := randf()
		if roll < 0.42:
			var spot := _pick_free_spot(placed_spots, 1.50, -half_length + 2.8, half_length - 4.4)
			if spot.x < 900.0:
				placed_spots.append({"pos": spot, "r": 1.85})
				_spawn_corcholata(spot)
		elif roll < 0.76:
			var spot := _pick_free_spot(placed_spots, 1.60, -half_length + 2.8, half_length - 4.4)
			if spot.x < 900.0:
				placed_spots.append({"pos": spot, "r": 1.95})
				_spawn_rock(spot)
		else:
			var spot := _pick_free_spot(placed_spots, 1.75, -half_length + 3.0, half_length - 4.6)
			if spot.x < 900.0:
				placed_spots.append({"pos": spot, "r": 2.10})
				_spawn_brake_bag(spot)

	return pit_center


func _pick_free_spot(placed: Array[Dictionary], min_clearance: float, z_min: float, z_max: float) -> Vector2:
	var x_lim := half_width - 2.1
	for _attempt in range(42):
		var cand := Vector2(randf_range(-x_lim, x_lim), randf_range(z_min, z_max))
		var ok := true
		for item in placed:
			var p: Vector2 = item["pos"]
			var r: float = item["r"]
			if cand.distance_to(p) < (r + min_clearance):
				ok = false
				break
		if ok:
			return cand
	return Vector2(999.0, 999.0)


func _clear_obstacles() -> void:
	obstacle_descriptors.clear()
	clear_powerups()
	if not _obstacles_container:
		return
	for ch in _obstacles_container.get_children():
		if ch is CollisionObject3D:
			(ch as CollisionObject3D).collision_layer = 0
			(ch as CollisionObject3D).collision_mask = 0
		_obstacles_container.remove_child(ch)
		ch.queue_free()


func clear_powerups() -> void:
	active_powerups.clear()
	if not powerups_container:
		return
	for ch in powerups_container.get_children():
		if ch is CollisionObject3D:
			(ch as CollisionObject3D).collision_layer = 0
			(ch as CollisionObject3D).collision_mask = 0
		powerups_container.remove_child(ch)
		ch.queue_free()


func pick_powerup_spot(existing_positions: Array[Vector2]) -> Vector2:
	var placed: Array[Dictionary] = [
		{"pos": pit_center, "r": pit_radius + 2.3},
		{"pos": Vector2(0.0, half_length - 1.5), "r": 3.8},
	]
	if mud_center.x < 900.0:
		placed.append({"pos": mud_center, "r": mud_radius + 1.2})
	for obs in obstacle_descriptors:
		placed.append({"pos": obs["pos"], "r": float(obs["radius"]) + 1.85})
	for p in existing_positions:
		placed.append({"pos": p, "r": 1.75})
	return _pick_free_spot(placed, 1.35, -half_length + 3.0, half_length - 4.5)


func _init_shared_obstacle_materials() -> void:
	_outline_round_mat = ShaderMaterial.new()
	_outline_round_mat.shader = OUTLINE_SHADER
	_outline_round_mat.set_shader_parameter("outline_color", Color(0.07, 0.06, 0.11, 1.0))
	_outline_round_mat.set_shader_parameter("outline_width", 0.048)

	_outline_box_mat = ShaderMaterial.new()
	_outline_box_mat.shader = BOX_OUTLINE_SHADER
	_outline_box_mat.set_shader_parameter("outline_color", Color(0.07, 0.06, 0.11, 1.0))
	_outline_box_mat.set_shader_parameter("outline_width", 0.048)

	_bottlecap_mats = [
		_make_solid_toon(Color(0.90, 0.18, 0.20), 0.16, _outline_round_mat), # Classic Red Cola Cap
		_make_solid_toon(Color(0.95, 0.72, 0.14), 0.16, _outline_round_mat), # Gold Soda Cap
		_make_solid_toon(Color(0.18, 0.52, 0.92), 0.16, _outline_round_mat), # Cobalt Blue Cap
	]
	_bottlecap_white_mat = _make_solid_toon(Color(0.96, 0.94, 0.88), 0.05, null)
	_rock_mat = _make_solid_toon(Color(0.50, 0.47, 0.46), 0.0, _outline_round_mat)
	_brake_bag_mat = _make_box_toon_material(Color(0.42, 0.46, 0.28, 1.0), _outline_box_mat)

	# Shared PhysicsMaterials & Meshes (reused every round with zero GPU RID churn)
	_phys_bumper = PhysicsMaterial.new()
	_phys_bumper.bounce = 1.0
	_phys_bumper.friction = 0.0

	_phys_rock = PhysicsMaterial.new()
	_phys_rock.bounce = 0.78
	_phys_rock.friction = 0.05

	_phys_brake = PhysicsMaterial.new()
	_phys_brake.bounce = 0.12
	_phys_brake.friction = 0.65

	_shared_cap_mesh = CylinderMesh.new()
	_shared_cap_mesh.top_radius = 0.80
	_shared_cap_mesh.bottom_radius = 0.90
	_shared_cap_mesh.height = 0.42
	_shared_cap_mesh.radial_segments = 14

	_shared_cap_top_mesh = CylinderMesh.new()
	_shared_cap_top_mesh.top_radius = 0.56
	_shared_cap_top_mesh.bottom_radius = 0.56
	_shared_cap_top_mesh.height = 0.05
	_shared_cap_top_mesh.radial_segments = 14

	_shared_rock_mesh = SphereMesh.new()
	_shared_rock_mesh.radius = 1.0
	_shared_rock_mesh.height = 1.35
	_shared_rock_mesh.radial_segments = 7
	_shared_rock_mesh.rings = 4

	_shared_box_mesh = BoxMesh.new()
	_shared_box_mesh.size = Vector3.ONE


func _make_solid_toon(col: Color, spec: float, out_mat: ShaderMaterial) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON_SHADER
	if out_mat != null:
		m.next_pass = out_mat
	m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("tint_color", col)
	m.set_shader_parameter("specular_size", spec)
	m.set_shader_parameter("shadow_tint", 0.54)
	return m


func _spawn_corcholata(xz: Vector2) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, 0.0, xz.y)
	body.rotation.y = randf_range(0.0, TAU)
	body.set_meta("obstacle_type", "bumper")

	var cap_scale := randf_range(0.92, 1.18)
	obstacle_descriptors.append({
		"type": "bumper",
		"pos": xz,
		"radius": 0.88 * cap_scale,
	})

	body.physics_material_override = _phys_bumper

	var col := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = 0.88 * cap_scale
	cyl_shape.height = 1.4
	col.shape = cyl_shape
	col.position.y = 0.45
	body.add_child(col)

	var visual_root := Node3D.new()
	visual_root.name = "BumperVisual"
	body.add_child(visual_root)

	var cap_inst := MeshInstance3D.new()
	cap_inst.mesh = _shared_cap_mesh
	cap_inst.position.y = 0.21
	cap_inst.scale = Vector3(cap_scale, 1.0, cap_scale)
	cap_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cap_inst.material_override = _bottlecap_mats[randi() % _bottlecap_mats.size()]
	visual_root.add_child(cap_inst)

	var top_inst := MeshInstance3D.new()
	top_inst.mesh = _shared_cap_top_mesh
	top_inst.position.y = 0.43
	top_inst.scale = Vector3(cap_scale, 1.0, cap_scale)
	top_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_inst.material_override = _bottlecap_white_mat
	visual_root.add_child(top_inst)

	_obstacles_container.add_child(body)


func _spawn_rock(xz: Vector2) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, 0.0, xz.y)
	body.rotation.y = randf_range(0.0, TAU)
	body.set_meta("obstacle_type", "rock")
	body.physics_material_override = _phys_rock
	body.collision_layer = Marble.LAYER_SOLID_OBSTACLES # Canica Fantasma los atraviesa
	body.collision_mask = 0

	var r_rad := randf_range(0.82, 1.16)
	obstacle_descriptors.append({
		"type": "rock",
		"pos": xz,
		"radius": r_rad * 0.94,
	})
	var col := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = r_rad * 0.92
	cyl_shape.height = 1.6
	col.shape = cyl_shape
	col.position.y = 0.5
	body.add_child(col)

	var rock_inst := MeshInstance3D.new()
	rock_inst.mesh = _shared_rock_mesh
	rock_inst.position.y = r_rad * 0.36
	rock_inst.scale = Vector3(r_rad * randf_range(0.95, 1.16), r_rad * randf_range(0.68, 0.86), r_rad * randf_range(0.86, 1.12))
	rock_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rock_inst.material_override = _rock_mat
	body.add_child(rock_inst)

	_obstacles_container.add_child(body)


func _spawn_brake_bag(xz: Vector2) -> void:
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, 0.0, xz.y)
	body.rotation.y = randf_range(-0.85, 0.85)
	body.set_meta("obstacle_type", "brake")
	body.physics_material_override = _phys_brake
	body.collision_layer = Marble.LAYER_SOLID_OBSTACLES
	body.collision_mask = 0

	var bag_size := Vector3(randf_range(1.8, 2.5), 0.78, randf_range(1.05, 1.35))
	obstacle_descriptors.append({
		"type": "brake",
		"pos": xz,
		"radius": maxf(bag_size.x, bag_size.z) * 0.54,
		"half_extents": Vector2(bag_size.x * 0.5, bag_size.z * 0.5),
		"rot": body.rotation.y,
	})
	var col := CollisionShape3D.new()
	var b_shape := BoxShape3D.new()
	b_shape.size = Vector3(bag_size.x, 1.6, bag_size.z)
	col.shape = b_shape
	col.position.y = 0.5
	body.add_child(col)

	var bag_inst := MeshInstance3D.new()
	bag_inst.name = "BrakeVisual"
	bag_inst.mesh = _shared_box_mesh
	bag_inst.position.y = bag_size.y * 0.5 - 0.05
	bag_inst.scale = bag_size
	bag_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bag_inst.material_override = _brake_bag_mat
	body.add_child(bag_inst)

	_obstacles_container.add_child(body)


func _build_collision_walls() -> void:
	var wt := box_thickness
	var wall_defs := [
		{"pos": Vector3(half_width + wt * 0.5, 0.8, 0.0), "size": Vector3(wt, wall_height, half_length * 2.0 + wt * 2.0)},
		{"pos": Vector3(-half_width - wt * 0.5, 0.8, 0.0), "size": Vector3(wt, wall_height, half_length * 2.0 + wt * 2.0)},
		{"pos": Vector3(0.0, 0.8, -half_length - wt * 0.5), "size": Vector3(half_width * 2.0 + wt * 2.0, wall_height, wt)},
		{"pos": Vector3(0.0, 0.8, half_length + wt * 0.5), "size": Vector3(half_width * 2.0 + wt * 2.0, wall_height, wt)},
	]
	for wd in wall_defs:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = wd["size"]
		col.shape = box
		col.position = wd["pos"]
		add_child(col)

	var bevel_size := Vector3(1.1, wall_height, 0.6)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var col := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = bevel_size
			col.shape = b
			col.position = Vector3(sx * (half_width - 0.18), 0.8, sz * (half_length - 0.18))
			col.rotation.y = PI * 0.25 if (sx * sz > 0.0) else -PI * 0.25
			add_child(col)


func _init_floor_template() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2((half_width + box_thickness) * 2.0, (half_length + box_thickness) * 2.0)
	plane.subdivide_width = 44
	plane.subdivide_depth = 80

	_earth_mat = ShaderMaterial.new()
	_earth_mat.shader = EARTH_SHADER
	_earth_mat.set_shader_parameter("pit_radius", pit_radius)
	_earth_mat.set_shader_parameter("pit_depth", pit_depth)
	_earth_mat.set_shader_parameter("raya_z", half_length - 2.6)
	var grid_path := "res://assets/textures/grid_512x512/grid_white_512x512.png"
	if ResourceLoader.exists(grid_path):
		_earth_mat.set_shader_parameter("grid_tex", load(grid_path))
	if floor_mesh:
		floor_mesh.mesh = plane
		floor_mesh.material_override = _earth_mat
		floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		floor_mesh.position = Vector3.ZERO


func _rebuild_floor_for_pit() -> void:
	# Pozo & mud displacement happens in earthy_ground.gdshader vertex() with ZERO per-round ArrayMesh rebuild!
	if _earth_mat:
		_earth_mat.set_shader_parameter("pit_center", pit_center)
		_earth_mat.set_shader_parameter("pit_radius", pit_radius)
		_earth_mat.set_shader_parameter("pit_depth", pit_depth)
		_earth_mat.set_shader_parameter("mud_center", mud_center)
		_earth_mat.set_shader_parameter("mud_radius", mud_radius)


func _build_surrounding_boxes() -> void:
	_boxes_container = Node3D.new()
	_boxes_container.name = "BorderBoxes"
	add_child(_boxes_container)

	var mat_a := _make_box_toon_material(Color(0.56, 0.40, 0.28, 1.0), _outline_box_mat)
	var mat_b := _make_box_toon_material(Color(0.42, 0.40, 0.52, 1.0), _outline_box_mat)
	var mat_corner := _make_box_toon_material(Color(0.32, 0.27, 0.40, 1.0), _outline_box_mat)

	var xf_a: Array[Transform3D] = []
	var xf_b: Array[Transform3D] = []
	var xf_c: Array[Transform3D] = []

	var bt := box_thickness
	var corner_h := 1.48
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var pos := Vector3(sx * (half_width + bt * 0.5), corner_h * 0.5 - 0.15, sz * (half_length + bt * 0.5))
			xf_c.append(Transform3D(Basis.from_scale(Vector3(bt, corner_h, bt)), pos))

	var x_span := half_width * 2.0
	var x_count := 10
	var x_step := x_span / float(x_count)
	for i in range(x_count):
		var cx := -half_width + x_step * (float(i) + 0.5)
		var bh := 1.16 if (i % 2 == 0) else 1.28
		var target := xf_a if (i % 2 == 0) else xf_b
		var sz := Vector3(x_step - 0.06, bh, bt)
		target.append(Transform3D(Basis.from_scale(sz), Vector3(cx, bh * 0.5 - 0.15, -half_length - bt * 0.5)))
		target.append(Transform3D(Basis.from_scale(sz), Vector3(cx, bh * 0.5 - 0.15, half_length + bt * 0.5)))

	var z_span := half_length * 2.0
	var z_count := 18
	var z_step := z_span / float(z_count)
	for i in range(z_count):
		var cz := -half_length + z_step * (float(i) + 0.5)
		var bh := 1.26 if (i % 2 == 0) else 1.14
		var target := xf_b if (i % 2 == 0) else xf_a
		var sz := Vector3(bt, bh, z_step - 0.06)
		target.append(Transform3D(Basis.from_scale(sz), Vector3(-half_width - bt * 0.5, bh * 0.5 - 0.15, cz)))
		target.append(Transform3D(Basis.from_scale(sz), Vector3(half_width + bt * 0.5, bh * 0.5 - 0.15, cz)))

	_spawn_box_multimesh("BoxesA", xf_a, mat_a)
	_spawn_box_multimesh("BoxesB", xf_b, mat_b)
	_spawn_box_multimesh("BoxesCorner", xf_c, mat_corner)


func _spawn_box_multimesh(node_name: String, transforms: Array[Transform3D], mat: ShaderMaterial) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _shared_box_mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boxes_container.add_child(mmi)


func _make_box_toon_material(tint: Color, outline_mat: ShaderMaterial) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON_SHADER
	m.next_pass = outline_mat
	m.set_shader_parameter("specular_size", 0.0)
	m.set_shader_parameter("rim_strength", 0.14)
	m.set_shader_parameter("ink_rim_darkness", 0.22)
	m.set_shader_parameter("shadow_tint", 0.54)
	m.set_shader_parameter("uv_scale", Vector2(1.0, 1.0))
	var tex_path := "res://assets/textures/checker_512x512/checker_white_512x512.png"
	if ResourceLoader.exists(tex_path):
		m.set_shader_parameter("use_texture", true)
		m.set_shader_parameter("albedo_tex", load(tex_path))
	else:
		m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("tint_color", tint)
	return m


# ---------------------------------------------------------------- Barricada (Tazo)

const BARRICADE_RADIUS := 0.85
var _barricade_mat: ShaderMaterial = null


## true si cabe un obstáculo de radio r en xz sin pisar paredes, hoyo, lodo, obstáculos ni canicas.
func is_spot_free_for_obstacle(xz: Vector2, r: float, marble_positions: Array[Vector2]) -> bool:
	if absf(xz.x) > half_width - r - 0.3 or absf(xz.y) > half_length - r - 0.3:
		return false
	if xz.distance_to(pit_center) < pit_radius + r + 0.6:
		return false
	for obs in obstacle_descriptors:
		if xz.distance_to(obs["pos"]) < float(obs["radius"]) + r + 0.2:
			return false
	for p in marble_positions:
		if xz.distance_to(p) < Marble.MARBLE_RADIUS + r + 0.15:
			return false
	return true


func spawn_barricade(xz: Vector2) -> StaticBody3D:
	if _barricade_mat == null:
		_barricade_mat = _make_solid_toon(Color(0.44, 0.48, 0.90), 0.0, _outline_round_mat)
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, 0.0, xz.y)
	body.rotation.y = randf_range(0.0, TAU)
	body.set_meta("obstacle_type", "rock")
	body.physics_material_override = _phys_rock
	body.collision_layer = Marble.LAYER_SOLID_OBSTACLES
	body.collision_mask = 0

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = BARRICADE_RADIUS
	cyl.height = 1.6
	col.shape = cyl
	col.position.y = 0.5
	body.add_child(col)

	var vis := MeshInstance3D.new()
	vis.name = "BarricadeVisual"
	vis.mesh = _shared_rock_mesh
	vis.position.y = 0.32
	vis.scale = Vector3(0.95, 0.9, 0.95)
	vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vis.material_override = _barricade_mat
	body.add_child(vis)

	obstacle_descriptors.append({"type": "rock", "pos": xz, "radius": BARRICADE_RADIUS, "node": body, "temp": true})
	_obstacles_container.add_child(body)

	# Pop de aparición
	vis.scale = Vector3(0.95, 0.05, 0.95)
	var tw := vis.create_tween()
	tw.tween_property(vis, "scale", Vector3(0.95, 0.9, 0.95), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return body


func remove_obstacle(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	for i in range(obstacle_descriptors.size() - 1, -1, -1):
		if obstacle_descriptors[i].get("node") == body:
			obstacle_descriptors.remove_at(i)
	if body is CollisionObject3D:
		(body as CollisionObject3D).collision_layer = 0
	var vis := body.get_node_or_null("BarricadeVisual") as Node3D
	if vis:
		var tw := vis.create_tween()
		tw.tween_property(vis, "scale", Vector3(0.95, 0.02, 0.95), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(body.queue_free)
	else:
		body.queue_free()
