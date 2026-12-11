extends StaticBody3D
class_name Arena

const EARTH_SHADER := preload("res://assets/shaders/earthy_ground.gdshader")
const TOON_SHADER := preload("res://assets/shaders/toon_object.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")
const BOX_OUTLINE_SHADER := preload("res://assets/shaders/box_outline.gdshader")
const FELT_SHADER := preload("res://assets/shaders/felt_table.gdshader")
const RAIL_STRIP_SHADER := preload("res://assets/shaders/rail_strip.gdshader")
const POCKET_SHADER := preload("res://assets/shaders/pocket_disc.gdshader")
const ZONE_SHADER := preload("res://assets/shaders/floor_zone.gdshader")
const RAIL_BLOCK_SHADER := preload("res://assets/shaders/rail_block.gdshader")
const RAIL_BLOCK_OUTLINE := preload("res://assets/shaders/rail_block_outline.gdshader")
const RAIL_BRICKS_SHADER := preload("res://assets/shaders/rail_bricks.gdshader")
const RAIL_BRICKS_OUTLINE := preload("res://assets/shaders/rail_bricks_outline.gdshader")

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
var _outline_cap_mat: ShaderMaterial = null
var _outline_rock_mat: ShaderMaterial = null
var _bottlecap_mats: Array[ShaderMaterial] = []
var _bottlecap_white_mat: ShaderMaterial = null
var _bottlecap_print_mats: Array[ShaderMaterial] = []
var _rock_meshes: Array[ArrayMesh] = []
var _shared_cap_print_mesh: CylinderMesh = null
const CAP_COLORS: Array[Color] = [
	Color(1.0, 0.39, 0.38), Color(1.0, 0.78, 0.16), Color(0.43, 0.71, 0.94), Color(0.59, 0.82, 0.31),
]
var _rock_mat: ShaderMaterial = null
var _brake_bag_mat: ShaderMaterial = null

var _phys_bumper: PhysicsMaterial = null
var _phys_rock: PhysicsMaterial = null
var _phys_brake: PhysicsMaterial = null
var _shared_cap_mesh: CylinderMesh = null
var _crimped_cap_mesh: ArrayMesh = null
var _shared_cap_top_mesh: CylinderMesh = null
var _shared_rock_mesh: SphereMesh = null
var _shared_box_mesh: BoxMesh = null

@onready var floor_mesh: MeshInstance3D = $FloorMesh
@onready var rim_mesh: MeshInstance3D = $RimMesh


const LAWN_SHADER := preload("res://assets/shaders/checker_lawn.gdshader")


## Suelo de fuera de la mesa (nodo BackgroundFloor de la escena): cuadros + cuadrícula de prototipo.
func _style_background_floor() -> void:
	var bg := get_parent().get_node_or_null("BackgroundFloor") as MeshInstance3D
	if bg == null:
		return
	var m := ShaderMaterial.new()
	m.shader = LAWN_SHADER
	m.set_shader_parameter("grid_tex", load("res://assets/textures/grid_512x512/grid_white_512x512.png"))
	bg.set_surface_override_material(0, m)


func _ready() -> void:
	_style_background_floor.call_deferred()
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


## Mesa Chueca: normal del tapete cuando la mesa está inclinada de verdad (Vector3.UP = derecha).
static var tilt_normal := Vector3.UP
static var tilt_pivot := Vector2.ZERO   # punto de la orilla de abajo (no se mueve)


## Altura del tapete inclinado en xz (0 si la mesa está derecha). Gira sobre la orilla de abajo: nunca se hunde.
static func tilt_height(xz: Vector2) -> float:
	if tilt_normal.y > 0.9999:
		return 0.0
	var d := xz - tilt_pivot
	return -(tilt_normal.x * d.x + tilt_normal.z * d.y) / tilt_normal.y


static func sample_ground_height(xz: Vector2, p_radius: float = 1.18, p_depth: float = 0.52, p_center: Vector2 = Vector2.ZERO) -> float:
	var r := xz.distance_to(p_center)
	var h := tilt_height(xz)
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
	if randf() < 0.45:
		mud_radius = randf_range(1.55, 2.2)
		mud_center = _pick_free_spot(placed_spots, mud_radius + 1.0, -half_length + 3.2, half_length - 4.8)
		if mud_center.x < 900.0:
			placed_spots.append({"pos": mud_center, "r": mud_radius + 0.9})
	else:
		mud_center = Vector2(999.0, 999.0)

	_rebuild_floor_for_pit()

	# Tablero limpio (rediseño): pocos obstáculos claros y sin rocas que estorben al apuntar.
	# Corcholatas = bumpers; bolsa = freno. Los bloques nuevos (rompibles, portales...) vienen después.
	var total_obs := randi_range(2, 3)
	var bags := 0
	for _i in range(total_obs):
		if randf() < 0.30 and bags == 0:
			var spot := _pick_free_spot(placed_spots, 1.75, -half_length + 3.0, half_length - 4.6)
			if spot.x < 900.0:
				bags += 1
				placed_spots.append({"pos": spot, "r": 2.10})
				_spawn_brake_bag(spot)
		else:
			var spot := _pick_free_spot(placed_spots, 2.2, -half_length + 2.8, half_length - 4.4)
			if spot.x < 900.0:
				placed_spots.append({"pos": spot, "r": 2.4})
				_spawn_corcholata(spot)

	return pit_center


## Mesa de billar: sin pozo central, sin lodo ni obstáculos, con hoyos dibujados en el suelo.
func setup_billiard_table(pockets: Array[Vector2], pocket_r: float) -> void:
	_clear_obstacles()
	_skin_pockets = pockets.duplicate()
	_skin_pocket_r = pocket_r
	pit_center = Vector2(999.0, 999.0)
	mud_center = Vector2(999.0, 999.0)
	_rebuild_floor_for_pit()
	if _earth_mat:
		_earth_mat.set_shader_parameter("raya_z", 999.0)
		_earth_mat.set_shader_parameter("pocket_count", pockets.size())
		var arr := PackedVector2Array(pockets)
		while arr.size() < 6:
			arr.append(Vector2(999.0, 999.0))
		_earth_mat.set_shader_parameter("pockets", arr)
		_earth_mat.set_shader_parameter("pocket_radius", pocket_r)


## Superficies del billar: lodo (frena mucho) y hielo (casi no frena). Vector2(999, 999) = sin ella.
func set_table_surfaces(p_mud_center: Vector2, p_mud_r: float, ice_center: Vector2, ice_r: float) -> void:
	mud_center = p_mud_center
	mud_radius = p_mud_r
	_rebuild_floor_for_pit()
	if _earth_mat:
		_earth_mat.set_shader_parameter("ice_center", ice_center)
		_earth_mat.set_shader_parameter("ice_radius", ice_r)


## Actualiza solo los hoyos dibujados (sin tocar obstáculos).
func set_pockets(p_pockets: Array[Vector2], pocket_r: float) -> void:
	_skin_pockets = p_pockets.duplicate()
	_skin_pocket_r = pocket_r
	_build_pocket_discs()
	if _earth_mat == null:
		return
	var arr := PackedVector2Array()
	for i in range(6):
		arr.append(p_pockets[i] if i < p_pockets.size() else Vector2(999, 999))
	_earth_mat.set_shader_parameter("pocket_count", mini(p_pockets.size(), 6))
	_earth_mat.set_shader_parameter("pockets", arr)
	_earth_mat.set_shader_parameter("pocket_radius", pocket_r)


## Look de mesa de billar: fieltro de un color, bandas lisas y fondo de cuadros oscuros del mismo tono.
const TABLE_THEMES := [
	{"felt": Color(0.42, 0.31, 0.58), "rail": Color(0.62, 0.52, 0.80), "bg_a": Color(0.20, 0.15, 0.28), "bg_b": Color(0.16, 0.12, 0.23)},
	{"felt": Color(0.55, 0.27, 0.33), "rail": Color(0.80, 0.70, 0.55), "bg_a": Color(0.30, 0.14, 0.20), "bg_b": Color(0.25, 0.11, 0.17)},
	{"felt": Color(0.22, 0.50, 0.50), "rail": Color(0.72, 0.62, 0.45), "bg_a": Color(0.12, 0.24, 0.22), "bg_b": Color(0.09, 0.19, 0.18)},
	{"felt": Color(0.70, 0.56, 0.36), "rail": Color(0.86, 0.32, 0.28), "bg_a": Color(0.30, 0.24, 0.16), "bg_b": Color(0.25, 0.20, 0.13)},
	{"felt": Color(0.30, 0.52, 0.34), "rail": Color(0.55, 0.36, 0.24), "bg_a": Color(0.14, 0.24, 0.15), "bg_b": Color(0.11, 0.20, 0.12)},
]


func apply_table_theme(idx: int) -> void:
	var th: Dictionary = TABLE_THEMES[posmod(idx, TABLE_THEMES.size())]
	if _earth_mat:
		_earth_mat.set_shader_parameter("felt_mode", true)
		_earth_mat.set_shader_parameter("felt_color", th["felt"])
		_earth_mat.set_shader_parameter("ink_color", (th["felt"] as Color).darkened(0.75))
	_felt_color = th["felt"]
	_update_skin_colors()
	if _boxes_container:
		var rail: Color = th["rail"]
		set_rail_color(rail)
		var mat_r := _make_box_toon_material(rail, _outline_box_mat)
		var mat_c := _make_box_toon_material(rail.darkened(0.25), _outline_box_mat)
		for c in _boxes_container.get_children():
			if c is MultiMeshInstance3D:
				(c as MultiMeshInstance3D).material_override = mat_c if c.name == "BoxesCorner" else mat_r
	var bg := get_parent().get_node_or_null("BackgroundFloor") as MeshInstance3D
	if bg:
		var m := bg.get_surface_override_material(0) as ShaderMaterial
		if m:
			m.set_shader_parameter("color_a", th["bg_a"])
			m.set_shader_parameter("color_b", th["bg_b"])
			m.set_shader_parameter("square_size", 2.4)
			m.set_shader_parameter("grid_strength", 0.0)
	if christmas:
		_apply_christmas_colors()


func _apply_christmas_colors() -> void:
	var deco = load("res://scripts/billiard/NavidadDeco.gd")
	_felt_color = deco.FELT
	if _skin_felt_mat:
		_skin_felt_mat.set_shader_parameter("felt_color", _felt_color)
	set_rail_color(deco.RAIL)
	var bg := get_parent().get_node_or_null("BackgroundFloor") as MeshInstance3D
	if bg:
		var m := bg.get_surface_override_material(0) as ShaderMaterial
		if m:
			m.set_shader_parameter("color_a", deco.BG_A)
			m.set_shader_parameter("color_b", deco.BG_B)


var _shape_body: StaticBody3D = null


## Mesa con forma de polígono (null o vacío = rectángulo normal).
## Las paredes físicas siguen los lados; la banda la dibuja el shader del piso.
func set_table_shape(poly: Array) -> void:
	if _shape_body and is_instance_valid(_shape_body):
		_shape_body.queue_free()
		_shape_body = null
	var on := poly.size() >= 3
	if _earth_mat:
		_earth_mat.set_shader_parameter("shape_mode", on)
		var arr := PackedVector2Array()
		for i in range(48):
			arr.append(poly[i] if i < poly.size() else Vector2.ZERO)
		_earth_mat.set_shader_parameter("shape_poly", arr)
		_earth_mat.set_shader_parameter("shape_count", mini(poly.size(), 48))
	if not on:
		return
	_shape_body = StaticBody3D.new()
	_shape_body.name = "ShapeWalls"
	_shape_body.collision_layer = collision_layer
	_shape_body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.88
	pm.friction = 0.02
	_shape_body.physics_material_override = pm
	var ctr := Vector2.ZERO
	for p in poly:
		ctr += p
	ctr /= float(poly.size())
	var thick := 1.2
	for i in range(poly.size()):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var mid := (a + b) * 0.5
		var tng := (b - a).normalized()
		var n := Vector2(-tng.y, tng.x)
		if n.dot(ctr - mid) < 0.0:
			n = -n
		var c := mid - n * thick * 0.5
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(a.distance_to(b) + 0.35, 3.0, thick)
		cs.shape = box
		cs.position = Vector3(c.x, 0.8, c.y)
		cs.rotation.y = -atan2(tng.y, tng.x)
		_shape_body.add_child(cs)
	add_child(_shape_body)


# ------------------------------------------------------------------ Banda de bloques vivos (billar)
# Bloques a lo largo del borde que "respiran" y, al chocar, se botan hacia afuera
# con su propio congelado (hit-stop) y regresan con resorte.

var _rail_mmis: Array[MeshInstance3D] = []
var _rail_blocks: Array = []   # {mm, i, base: Transform3D, out: Vector3, off, vel, hold, phase, sq}
var _rail_time: float = 0.0
var _rail_color: Color = Color(0.62, 0.52, 0.80)


## poly vacío = rectángulo de la mesa. Oculta las bardas viejas.
func build_rail_blocks(poly: Array) -> void:
	for m in _rail_mmis:
		if is_instance_valid(m):
			m.queue_free()
	_rail_mmis.clear()
	_rail_blocks.clear()
	_rail_active.clear()
	if _boxes_container:
		_boxes_container.visible = false
	var pts: Array = poly
	if pts.size() < 3:
		pts = [Vector2(-half_width, -half_length), Vector2(half_width, -half_length),
			Vector2(half_width, half_length), Vector2(-half_width, half_length)]
	# Banda "fusión": base + cojín continuos y ladrillos curvos (ver RailBuilder)
	var built := RailBuilder.build(pts)
	var bricks: Array = built["bricks"]
	_brick_img = Image.create(maxi(1, bricks.size()), 1, false, Image.FORMAT_RGBA8)
	_brick_img.fill(Color(0.5, 0.0, 0.0, 1.0))
	_brick_tex = ImageTexture.create_from_image(_brick_img)
	var main := MeshInstance3D.new()
	main.name = "RailBricks"
	main.mesh = built["mesh"]
	main.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(main)
	var ol := MeshInstance3D.new()
	ol.name = "RailBricksInk"
	ol.mesh = built["outline"]
	ol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ol)
	_rail_mmis.append(main)
	_rail_mmis.append(ol)
	for b in bricks:
		var d: Dictionary = b
		d["off"] = 0.0
		d["vel"] = 0.0
		d["hold"] = 0.0
		d["sq"] = 0.0
		_rail_blocks.append(d)
	_apply_rail_materials()
	build_table_skin(pts)


var _brick_img: Image
var _brick_tex: ImageTexture


func _apply_rail_materials() -> void:
	if _rail_mmis.size() < 2:
		return
	var m := ShaderMaterial.new()
	m.shader = RAIL_BRICKS_SHADER
	m.set_shader_parameter("tint_color", _rail_color)
	m.set_shader_parameter("cushion_color", _rail_color.darkened(0.55).lerp(Color(0.25, 0.2, 0.35), 0.35))
	m.set_shader_parameter("brick_data", _brick_tex)
	_rail_mmis[0].material_override = m
	var o := ShaderMaterial.new()
	o.shader = RAIL_BRICKS_OUTLINE
	o.set_shader_parameter("outline_width", 0.06)
	o.set_shader_parameter("outline_color", Color(0.07, 0.06, 0.11))
	o.set_shader_parameter("brick_data", _brick_tex)
	_rail_mmis[1].material_override = o


## Golpe en la banda: los ladrillos cercanos se botan hacia afuera, se congelan un instante y regresan.
func hit_rail(pos: Vector3, strength: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	if s < 0.08:
		return
	for d in _rail_blocks:
		var c: Vector2 = d["c"]
		var dist := Vector2(c.x - pos.x, c.y - pos.z).length()
		var reach := 1.6 + 2.2 * s
		if dist > reach:
			continue
		var f := 1.0 - dist / reach
		d["off"] = maxf(float(d["off"]), (0.25 + 0.55 * s) * f)
		d["vel"] = 0.0
		d["sq"] = maxf(float(d["sq"]), 0.35 * s * f)
		d["hold"] = (0.04 + 0.08 * s) * f   # hit-stop propio de cada ladrillo
		if not _rail_active.has(d):
			_rail_active.append(d)


## Solo se mueven los ladrillos que acaban de recibir un golpe (1 px por ladrillo en una textura).
var _rail_active: Array = []


func _process(delta: float) -> void:
	if _rail_active.is_empty() or _brick_img == null:
		return
	# tiempo real: los ladrillos siguen su propio ritmo aunque el juego esté en hit-stop
	var dt := delta / maxf(Engine.time_scale, 0.02)
	dt = minf(dt, 0.05)
	for d in _rail_active.duplicate():
		var hold: float = d["hold"]
		if hold > 0.0:
			d["hold"] = hold - dt
		else:
			var off: float = d["off"]
			var vel: float = d["vel"]
			vel += (-180.0 * off - 11.0 * vel) * dt
			off += vel * dt
			d["off"] = off
			d["vel"] = vel
			d["sq"] = move_toward(float(d["sq"]), 0.0, dt * 2.5)
		var done := absf(float(d["off"])) < 0.002 and absf(float(d["vel"])) < 0.02 and float(d["sq"]) <= 0.0 and float(d["hold"]) <= 0.0
		if done:
			d["off"] = 0.0
			_rail_active.erase(d)
		_brick_img.set_pixel(int(d["i"]), 0, Color(clampf(float(d["off"]) * 0.5 + 0.5, 0.0, 1.0), clampf(float(d["sq"]), 0.0, 1.0), 0.0, 1.0))
	_brick_tex.update(_brick_img)


func set_rail_color(c: Color) -> void:
	_rail_color = c
	_apply_rail_materials()
	_update_skin_colors()
	if _earth_mat:
		_earth_mat.set_shader_parameter("rail_color", c)


func spawn_bumper(xz: Vector2) -> StaticBody3D:
	return _spawn_corcholata(xz)


func clear_table_props() -> void:
	_clear_obstacles()


func get_props_container() -> Node3D:
	return _obstacles_container


func make_prop_material(tint: Color) -> ShaderMaterial:
	return _make_box_toon_material(tint, _outline_box_mat)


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

	_outline_cap_mat = _outline_round_mat.duplicate() as ShaderMaterial
	_outline_cap_mat.set_shader_parameter("radial", true)
	_outline_cap_mat.set_shader_parameter("radial_center_y", 0.2)
	_outline_cap_mat.set_shader_parameter("outline_width", 0.11)
	_outline_rock_mat = _outline_round_mat.duplicate() as ShaderMaterial
	_outline_rock_mat.set_shader_parameter("radial", true)
	_outline_rock_mat.set_shader_parameter("outline_width", 0.07)

	_outline_box_mat = ShaderMaterial.new()
	_outline_box_mat.shader = BOX_OUTLINE_SHADER
	_outline_box_mat.set_shader_parameter("outline_color", Color(0.07, 0.06, 0.11, 1.0))
	_outline_box_mat.set_shader_parameter("outline_width", 0.075)

	# Paleta de marca (coral, amarillo, cielo, lima): corcholatas con estampado al centro
	for c in CAP_COLORS:
		_bottlecap_mats.append(_make_solid_toon(c, 0.14, _outline_cap_mat))
		_bottlecap_print_mats.append(_make_solid_toon(c.darkened(0.08), 0.0, null))
	_bottlecap_white_mat = _make_solid_toon(Color(0.97, 0.93, 0.88), 0.05, null)
	_rock_mat = _make_solid_toon(Color(0.70, 0.67, 0.78), 0.06, _outline_rock_mat)
	_rock_mat.set_shader_parameter("shadow_tint", 0.62)
	_brake_bag_mat = _make_box_toon_material(Color(0.50, 0.60, 0.30, 1.0), _outline_box_mat)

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

	_shared_cap_mesh = null
	_crimped_cap_mesh = _build_crimped_cap_mesh()
	_shared_cap_print_mesh = CylinderMesh.new()
	_shared_cap_print_mesh.top_radius = 0.30
	_shared_cap_print_mesh.bottom_radius = 0.30
	_shared_cap_print_mesh.height = 0.02
	_shared_cap_print_mesh.radial_segments = 20

	_shared_cap_top_mesh = CylinderMesh.new()
	_shared_cap_top_mesh.top_radius = 0.56
	_shared_cap_top_mesh.bottom_radius = 0.56
	_shared_cap_top_mesh.height = 0.05
	_shared_cap_top_mesh.radial_segments = 24

	_shared_rock_mesh = SphereMesh.new()
	_shared_rock_mesh.radius = 1.0
	_shared_rock_mesh.height = 1.35
	_shared_rock_mesh.radial_segments = 9
	_shared_rock_mesh.rings = 5
	for seed in range(4):
		_rock_meshes.append(_build_rock_mesh(seed))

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


func _spawn_corcholata(xz: Vector2) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = Vector3(xz.x, 0.0, xz.y)
	body.rotation.y = randf_range(0.0, TAU)
	body.set_meta("obstacle_type", "bumper")

	var cap_scale := randf_range(0.92, 1.18)
	obstacle_descriptors.append({
		"type": "bumper",
		"pos": xz,
		"radius": 0.88 * cap_scale,
		"node": body,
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

	var ci := randi() % _bottlecap_mats.size()
	var cap_inst := MeshInstance3D.new()
	cap_inst.mesh = _crimped_cap_mesh
	cap_inst.position.y = 0.0
	cap_inst.scale = Vector3(cap_scale, 1.0, cap_scale)
	cap_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cap_inst.material_override = _bottlecap_mats[ci]
	visual_root.add_child(cap_inst)

	var print_inst := MeshInstance3D.new()
	print_inst.mesh = _shared_cap_print_mesh
	print_inst.position.y = 0.465
	print_inst.scale = Vector3(cap_scale, 1.0, cap_scale)
	print_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	print_inst.material_override = _bottlecap_print_mats[ci]
	visual_root.add_child(print_inst)

	var top_inst := MeshInstance3D.new()
	top_inst.mesh = _shared_cap_top_mesh
	top_inst.position.y = 0.43
	top_inst.scale = Vector3(cap_scale, 1.0, cap_scale)
	top_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_inst.material_override = _bottlecap_white_mat
	visual_root.add_child(top_inst)

	_obstacles_container.add_child(body)
	return body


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
	rock_inst.mesh = _rock_meshes[randi() % _rock_meshes.size()] if not _rock_meshes.is_empty() else _shared_rock_mesh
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

	# Bardas en la paleta de la marca (crema / coral, esquinas azul marino)
	var mat_a := _make_box_toon_material(Color(0.97, 0.90, 0.84, 1.0), _outline_box_mat)
	var mat_b := _make_box_toon_material(Color(1.0, 0.47, 0.43, 1.0), _outline_box_mat)
	var mat_corner := _make_box_toon_material(Color(0.30, 0.36, 0.85, 1.0), _outline_box_mat)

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
	m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("shadow_tint", 0.66)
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


# ---------------------------------------------------------------- Mallas de obstáculos

## Corcholata con borde ondulado (las "muelas" de una tapa de refresco), caras planas.
func _build_crimped_cap_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var n := 42
	var h := 0.42
	var ring_b: Array[Vector3] = []
	var ring_t: Array[Vector3] = []
	for i in range(n):
		var a := TAU * float(i) / float(n)
		var r_b := 0.90 if i % 2 == 0 else 0.81
		var r_t := 0.84 if i % 2 == 0 else 0.77
		ring_b.append(Vector3(cos(a) * r_b, 0.0, sin(a) * r_b))
		ring_t.append(Vector3(cos(a) * r_t, h, sin(a) * r_t))
	for i in range(n):
		var j := (i + 1) % n
		st.add_vertex(ring_b[i]); st.add_vertex(ring_t[j]); st.add_vertex(ring_t[i])
		st.add_vertex(ring_b[i]); st.add_vertex(ring_b[j]); st.add_vertex(ring_t[j])
		st.add_vertex(Vector3(0.0, h, 0.0)); st.add_vertex(ring_t[i]); st.add_vertex(ring_t[j])
	st.generate_normals()
	return st.commit()


## Piedra irregular: esfera de pocos polígonos deformada con ruido (caras planas, look cel).
func _build_rock_mesh(seed: int) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 1337 + seed * 97
	noise.frequency = 1.1
	var arrays := _shared_rock_mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for k in range(idx.size()):
		var v := verts[idx[k]]
		var dir := v.normalized() if v.length() > 0.001 else Vector3.UP
		var d := 1.0 + noise.get_noise_3dv(dir * 1.7) * 0.32
		var out := v * d
		out.y = maxf(out.y, -0.3)  # base aplanada, asentada en la tierra
		st.add_vertex(out)
	st.generate_normals()
	return st.commit()


# ---------------------------------------------------------------- Piel de la mesa (mallas reales)
# Antes el piso calculaba la forma de la mesa pixel por pixel (48 lados por pixel en toda la
# pantalla). Ahora la forma es geometría: fieltro + banda plana + hoyos en MultiMesh. Mucho más
# barato en el celular.

const SKIN_RAIL_W := 1.0
const SKIN_EDGE_SHADOW := 0.35
var _skin_root: Node3D = null
var _skin_felt_mat: ShaderMaterial = null
var _skin_rail_mat: ShaderMaterial = null
var _skin_pocket_mat: ShaderMaterial = null
var _skin_pocket_mmi: MultiMeshInstance3D = null
var _skin_cap_mmis: Array[MultiMeshInstance3D] = []   # hoyos recortados en la banda (donde la banda los tapa)
var _skin_cap_mat: ShaderMaterial = null
var _skin_cap_mat_hi: ShaderMaterial = null
var _skin_poly := PackedVector2Array()
## Mesa "navidad": tapete nevado, ladrillos de galleta y fondo nevado (lo pone BilliardMatch)
var christmas := false
## Copias del hoyo encima de la banda (ver RailBuilder): [altura, desde, hasta] (distancia a la orilla)
const SKIN_CAPS := [[0.64, 0.0, 0.32], [1.13, 0.32, 99.0]]
var _skin_pockets: Array[Vector2] = []
var _skin_pocket_r: float = 1.1
var _skin_lids: Dictionary = {}       # índice de hoyo -> 0..1
var _felt_color: Color = Color(0.40, 0.30, 0.55)
var _zones_root: Node3D = null


## pts: contorno de la mesa (mismo que usan las paredes).
func build_table_skin(pts: Array) -> void:
	if _skin_root and is_instance_valid(_skin_root):
		_skin_root.queue_free()
	_skin_root = Node3D.new()
	_skin_root.name = "TableSkin"
	add_child(_skin_root)
	if floor_mesh:
		floor_mesh.visible = false
	var poly := PackedVector2Array(pts)
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	_skin_poly = poly
	_skin_felt_mat = ShaderMaterial.new()
	_skin_felt_mat.shader = FELT_SHADER
	_skin_rail_mat = ShaderMaterial.new()
	_skin_rail_mat.shader = RAIL_STRIP_SHADER
	_skin_rail_mat.set_shader_parameter("width", SKIN_RAIL_W)
	var felt := MeshInstance3D.new()
	felt.mesh = _felt_mesh(poly)
	felt.material_override = _skin_felt_mat
	felt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin_root.add_child(felt)
	var rail := MeshInstance3D.new()
	rail.mesh = _ring_mesh(poly, _offset_pts(poly, -SKIN_RAIL_W), true)
	rail.material_override = _skin_rail_mat
	rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin_root.add_child(rail)
	_skin_pocket_mat = ShaderMaterial.new()
	_skin_pocket_mat.shader = POCKET_SHADER
	_skin_pocket_mmi = null
	var fp := PackedVector2Array()
	for k in mini(poly.size(), 64):
		fp.append(poly[k])
	_skin_cap_mat = ShaderMaterial.new()
	_skin_cap_mat.shader = POCKET_SHADER
	_skin_cap_mat.set_shader_parameter("cap", true)
	_skin_cap_mat.set_shader_parameter("felt_poly", fp)
	_skin_cap_mat.set_shader_parameter("felt_n", fp.size())
	_skin_cap_mat_hi = _skin_cap_mat.duplicate()
	_skin_cap_mat.set_shader_parameter("band_min", SKIN_CAPS[0][1])
	_skin_cap_mat.set_shader_parameter("band_max", SKIN_CAPS[0][2])
	_skin_cap_mat_hi.set_shader_parameter("band_min", SKIN_CAPS[1][1])
	_skin_cap_mat_hi.set_shader_parameter("band_max", SKIN_CAPS[1][2])
	_skin_cap_mmis.clear()
	_build_pocket_discs()
	_update_skin_colors()


## Esquinas recorridas hacia adentro (d > 0) o hacia afuera (d < 0), con inglete.
func _offset_pts(poly: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in range(n):
		var a := poly[(i - 1 + n) % n]
		var b := poly[i]
		var c := poly[(i + 1) % n]
		var e1 := (b - a).normalized()
		var e2 := (c - b).normalized()
		# polígono antihorario: la normal hacia adentro es la izquierda del lado
		var n1 := Vector2(-e1.y, e1.x)
		var n2 := Vector2(-e2.y, e2.x)
		var m := n1 + n2
		var k := 1.0 + n1.dot(n2)
		if k < 0.2:
			m = n1 + n2 if m.length() > 0.01 else n1
			k = 0.2
		out.append(b + m * (d / k))
	return out


func _felt_mesh(poly: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := _offset_pts(poly, SKIN_EDGE_SHADOW)
	var idx := Geometry2D.triangulate_polygon(inner)
	var ring_ok := idx.size() >= 3
	if not ring_ok:
		inner = poly
		idx = Geometry2D.triangulate_polygon(poly)
	st.set_normal(Vector3.UP)
	st.set_color(Color.WHITE)
	for k in idx:
		st.add_vertex(Vector3(inner[k].x, 0.0, inner[k].y))
	if ring_ok:
		# franja del borde: de 0.82 (pegado a la banda) a 1.0 (adentro)
		var n := poly.size()
		for i in range(n):
			var j := (i + 1) % n
			var o1 := Vector3(poly[i].x, 0.0, poly[i].y)
			var o2 := Vector3(poly[j].x, 0.0, poly[j].y)
			var i1 := Vector3(inner[i].x, 0.0, inner[i].y)
			var i2 := Vector3(inner[j].x, 0.0, inner[j].y)
			var dark := Color(0.82, 0.82, 0.82)
			st.set_color(dark); st.add_vertex(o1)
			st.set_color(dark); st.add_vertex(o2)
			st.set_color(Color.WHITE); st.add_vertex(i2)
			st.set_color(dark); st.add_vertex(o1)
			st.set_color(Color.WHITE); st.add_vertex(i2)
			st.set_color(Color.WHITE); st.add_vertex(i1)
	return st.commit()


## Franja entre dos contornos (mismo número de puntos). UV.x: 0 en `a`, 1 en `b`.
func _ring_mesh(a: PackedVector2Array, b: PackedVector2Array, _flat: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var n := a.size()
	for i in range(n):
		var j := (i + 1) % n
		var quad := [[a[i], 0.0], [a[j], 0.0], [b[j], 1.0], [a[i], 0.0], [b[j], 1.0], [b[i], 1.0]]
		for q in quad:
			var v: Vector2 = q[0]
			st.set_uv(Vector2(float(q[1]), 0.0))
			st.add_vertex(Vector3(v.x, -0.005, v.y))
	return st.commit()


func _build_pocket_discs() -> void:
	if _skin_root == null or not is_instance_valid(_skin_root):
		return
	if _skin_pocket_mmi and is_instance_valid(_skin_pocket_mmi):
		_skin_pocket_mmi.queue_free()
	var half := _skin_pocket_r * 1.12 + 0.3
	var quad := PlaneMesh.new()
	quad.size = Vector2(half * 2.0, half * 2.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = _skin_pockets.size()
	for i in range(_skin_pockets.size()):
		var pk := _skin_pockets[i]
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(pk.x, 0.01, pk.y)))
		mm.set_instance_custom_data(i, Color(float(_skin_lids.get(i, 0.0)), 0, 0, 0))
	_skin_pocket_mmi = MultiMeshInstance3D.new()
	_skin_pocket_mmi.multimesh = mm
	_skin_pocket_mmi.material_override = _skin_pocket_mat
	_skin_pocket_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin_root.add_child(_skin_pocket_mmi)
	_skin_pocket_mat.set_shader_parameter("radius", _skin_pocket_r)
	_skin_pocket_mat.set_shader_parameter("half_size", half)
	_build_pocket_caps(quad, half)


## Copias de los hoyos a la altura de la banda, solo para los que la banda tapa (se ven recortados).
func _build_pocket_caps(quad: Mesh, half: float) -> void:
	for m in _skin_cap_mmis:
		if is_instance_valid(m):
			m.queue_free()
	_skin_cap_mmis.clear()
	if _skin_cap_mat == null or _skin_poly.size() < 3:
		return
	var reach := _skin_pocket_r * 1.12 + 0.17
	var idx: Array[int] = []
	for i in range(_skin_pockets.size()):
		var pk := _skin_pockets[i]
		var inside := Geometry2D.is_point_in_polygon(pk, _skin_poly)
		var near := 99.0
		for k in range(_skin_poly.size()):
			var cp := Geometry2D.get_closest_point_to_segment(pk, _skin_poly[k], _skin_poly[(k + 1) % _skin_poly.size()])
			near = minf(near, cp.distance_to(pk))
		if not inside or near < reach:
			idx.append(i)
	if idx.is_empty():
		return
	for c in range(SKIN_CAPS.size()):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = idx.size()
		for j in range(idx.size()):
			var pk := _skin_pockets[idx[j]]
			mm.set_instance_transform(j, Transform3D(Basis.IDENTITY, Vector3(pk.x, float(SKIN_CAPS[c][0]), pk.y)))
			mm.set_instance_custom_data(j, Color(float(_skin_lids.get(idx[j], 0.0)), 0, 0, 0))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "PocketCaps%d" % c
		mmi.multimesh = mm
		mmi.material_override = _skin_cap_mat if c == 0 else _skin_cap_mat_hi
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.set_meta("idx", idx)
		_skin_root.add_child(mmi)
		_skin_cap_mmis.append(mmi)
	for cm in [_skin_cap_mat, _skin_cap_mat_hi]:
		cm.set_shader_parameter("radius", _skin_pocket_r)
		cm.set_shader_parameter("half_size", half)


## Tapa de un hoyo (0 abierto, 1 cerrado) para los hoyos que parpadean.
func set_pocket_lid(i: int, amount: float) -> void:
	_skin_lids[i] = amount
	if _skin_pocket_mmi and is_instance_valid(_skin_pocket_mmi) and i < _skin_pocket_mmi.multimesh.instance_count:
		_skin_pocket_mmi.multimesh.set_instance_custom_data(i, Color(amount, 0, 0, 0))
	for cm in _skin_cap_mmis:
		if is_instance_valid(cm):
			var idx: Array = cm.get_meta("idx", [])
			var j := idx.find(i)
			if j >= 0:
				cm.multimesh.set_instance_custom_data(j, Color(amount, 0, 0, 0))


func clear_pocket_lids() -> void:
	_skin_lids.clear()


func _update_skin_colors() -> void:
	var ink := _felt_color.darkened(0.75)
	if _skin_felt_mat:
		_skin_felt_mat.set_shader_parameter("felt_color", _felt_color)
	if _skin_rail_mat:
		_skin_rail_mat.set_shader_parameter("rail_color", _rail_color)
		_skin_rail_mat.set_shader_parameter("ink_color", ink)
	for pm in [_skin_pocket_mat, _skin_cap_mat, _skin_cap_mat_hi]:
		if pm:
			pm.set_shader_parameter("lip_color", _felt_color * 0.7)
			pm.set_shader_parameter("ink_color", ink)


## Zona del piso (hielo, aceite o banda transportadora). angle: hacia dónde empuja la banda.
func add_floor_zone(kind: int, center: Vector2, size: Vector2, angle: float) -> MeshInstance3D:
	if _zones_root == null or not is_instance_valid(_zones_root):
		_zones_root = Node3D.new()
		_zones_root.name = "FloorZones"
		add_child(_zones_root)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = ZONE_SHADER
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("ink_color", _felt_color.darkened(0.75))
	m.set_shader_parameter("seed", randf())
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(center.x, 0.006, center.y)
	mi.rotation.y = -angle
	_zones_root.add_child(mi)
	return mi


## Tapete Nuevo: esconde (o regresa) lodo, hielo y zonas del piso mientras dura el tiro.
func set_surfaces_hidden(on: bool, ice_r: float) -> void:
	if _zones_root and is_instance_valid(_zones_root):
		_zones_root.visible = not on
	if _earth_mat:
		_earth_mat.set_shader_parameter("mud_radius", 0.0 if on else mud_radius)
		_earth_mat.set_shader_parameter("ice_radius", 0.0 if on else ice_r)


func clear_floor_zones() -> void:
	if _zones_root and is_instance_valid(_zones_root):
		for c in _zones_root.get_children():
			c.queue_free()
