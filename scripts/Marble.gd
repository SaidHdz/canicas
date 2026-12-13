extends RigidBody3D
class_name Marble

signal marble_collided(marble: Marble, other: Node)
signal marble_impact(marble: Marble, other: Node, contact_pos: Vector3, impact_speed: float)
signal marble_landed(marble: Marble, land_pos: Vector3, impact_speed: float)

const MARBLE_RADIUS := 0.58
const BASE_MASS := 2.2
const MATONA_MASS := 3.4
const ROLLING_DECEL := 3.5
const MUD_EXTRA_DECEL := 16.5
const AIR_GRAVITY := 32.0

## Capas físicas: 1 = paredes, canicas y corcholatas; 4 = obstáculos sólidos (piedras, costales).
## Canica Fantasma quita la capa 4 de su máscara para atravesarlos.
const LAYER_MAIN := 1
const LAYER_SOLID_OBSTACLES := 4
const MAGNET_RADIUS := 3.8
const MAGNET_PULL := 15.0

const STYLES_SHADER := preload("res://assets/shaders/marble_styles.gdshader")
const FLAT_SHADER := preload("res://assets/shaders/marble_flat.gdshader")
## -1 = estilo brilloso de siempre; 0..4 = acabado plano de marble_flat.gdshader
var flat_look: int = -1
const RUBY_SHADER := preload("res://assets/shaders/ruby_gem_marble.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")
const FIRE_SHADER := preload("res://assets/shaders/matona_fire.gdshader")

const STYLE_MODE_MAP := {
	"trebol": 0,
	"cristalina": 1,
	"cromada": 2,
	"lechera": 3,
	"galaxia": 4,
	"ambar": 5,
}

@export var player_id: int = 0
@export var player_name: String = "J1"
@export var marble_color: Color = Color(0.90, 0.14, 0.28)
@export var secondary_color: Color = Color(1.00, 0.62, 0.24)
@export var style_id: String = "rubi"

var is_menu_preview: bool = false
var pit_center: Vector2 = Vector2.ZERO
var pit_radius: float = 1.15
var pit_depth: float = 0.52
var pit_slope_gravity: float = 25.0
var mud_center: Vector2 = Vector2(999.0, 999.0)
var mud_radius: float = 1.85

var has_shield: bool = true:
	set(value):
		has_shield = value
		if is_inside_tree():
			_update_visual_state(false)

var is_matona: bool = false:
	set(value):
		var changed := is_matona != value
		if not changed:
			return
		is_matona = value
		has_left_pit_since_matona = false
		if is_inside_tree():
			_update_mass_and_radius()
			_update_visual_state(is_matona)

var is_active_turn: bool = false:
	set(value):
		if is_active_turn == value:
			return
		is_active_turn = value
		if not is_active_turn:
			clear_aim_charge()
		if is_inside_tree():
			_update_visual_state(false)

var is_eliminated: bool = false
var has_left_pit_since_matona: bool = false
var has_lightning: bool = false
var lightning_turns_left: int = 0
var stun_turns: int = 0
var bombocha_turns_left: int = 0
# Tazos
var deck: Array = []
var adrenaline: int = 0
var brake_armed: bool = false
var magnet_active: bool = false
var ghost_active: bool = false
var blast_armed: bool = false     # Onda Expansiva
var split_armed: bool = false     # Tiro Dividido
var puas_active: bool = false     # Escudo de Púas (dura hasta tu siguiente turno)
var trueque_armed: bool = false   # Trueque
## Clon de Tiro Dividido: empuja y cuenta como golpe del dueño, pero no es jugador.
var is_clone: bool = false
var clone_owner: Marble = null
var _tazo_ring: MeshInstance3D = null
var _tazo_ring_mat: StandardMaterial3D = null
var _size_mult: float = 1.0
var _damage_immunity_timer: float = 0.0
var prev_velocity: Vector3 = Vector3.ZERO

var _hop_y: float = 0.0
var _vel_y: float = 0.0
var _was_inside_pit: bool = false
var _perched_outside: bool = false
var _bypassing_outer_walls: bool = false
var _arena_half_w: float = 8.0
var _arena_half_l: float = 14.4

var _charge_strength: float = 0.0
var _charge_seed: float = 0.0
var _pulse_time: float = 0.0
var _flash_time: float = 0.0
var _surface_mat: ShaderMaterial = null
var _outline_mat: ShaderMaterial = null
var _fire_mat: ShaderMaterial = null
var _lightning_ring: MeshInstance3D = null
var _stun_stars_pivot: Node3D = null
var _shadow_disc: MeshInstance3D = null
var _scale_tween: Tween = null
var _elim_tween: Tween = null
var _squash_tween: Tween = null
var _current_lean: Vector2 = Vector2.ZERO
var _white_flash_end_usec: int = 0
var _ko_flying: bool = false
var _ko_flight_time: float = 0.0
var _ko_vel: Vector3 = Vector3.ZERO
var _ko_explode_cb: Callable = Callable()
var ribbon: RibbonTrail = null
var _white_flash_mat: StandardMaterial3D = null

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var visual: Node3D = $Visual
@onready var deform_pivot: Node3D = $Visual/DeformPivot
@onready var sphere_mesh: MeshInstance3D = $Visual/DeformPivot/SphereMesh
@onready var shield_ring: MeshInstance3D = $Visual/ShieldRing
@onready var active_ring: MeshInstance3D = $Visual/ActiveRing
@onready var matona_ring: MeshInstance3D = $Visual/MatonaRing
@onready var matona_fire: MeshInstance3D = $Visual/MatonaFire
@onready var matona_light: OmniLight3D = $Visual/MatonaLight


func _ready() -> void:
	axis_lock_linear_y = true
	lock_rotation = true
	gravity_scale = 0.0
	mass = MATONA_MASS if is_matona else BASE_MASS
	linear_damp = 0.48
	continuous_cd = true

	# Unique per-marble SphereShape3D so Bombocha size-up never mutates other marbles!
	if collision_shape and collision_shape.shape is SphereShape3D:
		collision_shape.shape = (collision_shape.shape as SphereShape3D).duplicate()

	var mat := PhysicsMaterial.new()
	mat.bounce = 0.92
	mat.friction = 0.015
	physics_material_override = mat

	if is_menu_preview:
		contact_monitor = false
		set_physics_process(false)
	else:
		contact_monitor = true
		max_contacts_reported = 6
		body_entered.connect(_on_body_entered)
		# Flat solid ribbon trail replaces the old particle trail
		ribbon = RibbonTrail.new()
		ribbon.name = "RibbonTrail"
		ribbon.target = self
		add_child(ribbon)

	_build_status_visuals()
	_setup_fire_shader()
	_apply_player_appearance()
	_update_visual_state(false)


func _build_status_visuals() -> void:
	if not visual or is_menu_preview:
		return
	# Lightweight grounded contact shadow disc (saves real-time 3D shadow map pass on mobile!)
	_shadow_disc = MeshInstance3D.new()
	_shadow_disc.name = "ContactShadow"
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.56
	disc_mesh.bottom_radius = 0.56
	disc_mesh.height = 0.02
	disc_mesh.radial_segments = 16
	_shadow_disc.mesh = disc_mesh
	_shadow_disc.position = Vector3(0.08, -MARBLE_RADIUS + 0.03, 0.12)
	_shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sh_mat := StandardMaterial3D.new()
	sh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh_mat.albedo_color = Color(0.08, 0.06, 0.09, 0.40)
	_shadow_disc.material_override = sh_mat
	visual.add_child(_shadow_disc)
	# Aura eléctrica del Rayo: chispazos que truenan alrededor (shader en un plano acostado)
	_lightning_ring = MeshInstance3D.new()
	_lightning_ring.name = "LightningRing"
	var l_plane := PlaneMesh.new()
	l_plane.size = Vector2(3.6, 3.6)
	_lightning_ring.mesh = l_plane
	_lightning_ring.position.y = -0.30
	_lightning_ring.visible = false
	_lightning_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l_mat := ShaderMaterial.new()
	l_mat.shader = preload("res://assets/shaders/vfx/vfx_aura_electrica.gdshader")
	l_mat.set_shader_parameter("seed", randf() * 20.0)
	_lightning_ring.material_override = l_mat
	visual.add_child(_lightning_ring)

	# Anillo de color del Tazo armado (Freno / Imán / Fantasma)
	_tazo_ring = MeshInstance3D.new()
	_tazo_ring.name = "TazoRing"
	var t_torus := TorusMesh.new()
	t_torus.inner_radius = 0.92
	t_torus.outer_radius = 1.02
	t_torus.rings = 24
	t_torus.ring_segments = 6
	_tazo_ring.mesh = t_torus
	_tazo_ring.position.y = -0.42
	_tazo_ring.visible = false
	_tazo_ring_mat = StandardMaterial3D.new()
	_tazo_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tazo_ring.material_override = _tazo_ring_mat
	visual.add_child(_tazo_ring)

	# 3 orbiting yellow dizzy stars when stunned by Rayo
	_stun_stars_pivot = Node3D.new()
	_stun_stars_pivot.name = "StunStars"
	_stun_stars_pivot.position.y = 1.15
	_stun_stars_pivot.visible = false
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.14
	star_mesh.height = 0.28
	star_mesh.radial_segments = 4
	star_mesh.rings = 2
	var star_mat := StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.albedo_color = Color(1.0, 0.92, 0.18)
	for i in range(3):
		var star := MeshInstance3D.new()
		star.mesh = star_mesh
		star.material_override = star_mat
		var ang := (TAU * float(i)) / 3.0
		star.position = Vector3(cos(ang) * 0.62, 0.0, sin(ang) * 0.62)
		_stun_stars_pivot.add_child(star)
	visual.add_child(_stun_stars_pivot)


func get_ground_collision_mask() -> int:
	return LAYER_MAIN if ghost_active else (LAYER_MAIN | LAYER_SOLID_OBSTACLES)


## Stats de los Tazos del mazo (colección). Los bots juegan sin ellos.
var tazo_cost_mods: Dictionary = {}
var is_bot: bool = false
## Partida en red: la tiradora del amigo (en el otro teléfono) y el modo espejo del invitado,
## donde la canica no simula física: el host manda dónde va y con qué velocidad (net_vel).
var is_remote: bool = false
var net_mirror: bool = false
var net_vel := Vector3.ZERO
## Tiro del invitado en línea mientras llega al host: la canica se echa para atrás (resortera).
var windup_offset := Vector3.ZERO
## Tazo Tapete Nuevo: sin lodo durante el tiro.
static var mud_off := false


## Velocidad para lo visual (rodar, flamas): la real, o la que manda el host en modo espejo.
func vis_vel() -> Vector3:
	return net_vel if net_mirror else linear_velocity
var adrenaline_mult: float = 1.0
var shot_power_mult: float = 1.0


func apply_deck_mods(mods: Dictionary) -> void:
	tazo_cost_mods = mods.get("costo", {})
	adrenaline_mult = 1.0 + float(mods.get("carga", 0)) / 100.0
	shot_power_mult = 1.0 + float(mods.get("empuje", 0)) / 100.0
	hole_magnet_mult = 1.0 + float(mods.get("iman", 0)) / 100.0
	coin_luck_mult = 1.0 + float(mods.get("suerte", 0)) / 100.0
	adrenaline = 0


var hole_magnet_mult: float = 1.0
var coin_luck_mult: float = 1.0


func tazo_cost(tazo_id: String) -> int:
	return maxi(10, TazoDB.get_cost(tazo_id) - int(tazo_cost_mods.get(tazo_id, 0)))


func add_adrenaline(amount: int) -> int:
	var before := adrenaline
	if amount > 0:
		amount = int(round(float(amount) * adrenaline_mult))
	adrenaline = clampi(adrenaline + amount, 0, TazoDB.ADRENALINE_MAX)
	return adrenaline - before


func can_afford_tazo(tazo_id: String) -> bool:
	return adrenaline >= tazo_cost(tazo_id)


## Activa un Tazo para el tiro actual. Devuelve false si no se puede usar ahora.
func activate_tazo(tazo_id: String) -> bool:
	if is_eliminated or not can_afford_tazo(tazo_id) or not is_tazo_usable(tazo_id):
		return false
	adrenaline -= tazo_cost(tazo_id)
	match tazo_id:
		"bombocha":
			grant_bombocha()
		"rayo":
			grant_lightning()
		"freno":
			brake_armed = true
		"iman":
			magnet_active = true
		"fantasma":
			set_ghost(true)
		"onda":
			blast_armed = true
		"dividido":
			split_armed = true
		"puas":
			puas_active = true
		"trueque":
			trueque_armed = true
		# "barricada" y "terremoto" afectan la arena: los resuelve Main
	_refresh_tazo_ring()
	return true


## Reglas de cuándo un Tazo tiene sentido (evita gastar Adrenalina en algo inútil).
func is_tazo_usable(tazo_id: String) -> bool:
	match tazo_id:
		"bombocha":
			return bombocha_turns_left <= 0
		"rayo":
			return not has_lightning
		"freno":
			return not brake_armed
		"iman":
			# Una Matona atraída al hoyo se ahogaría: no se permite
			return not magnet_active and not is_matona
		"fantasma":
			return not ghost_active
		"onda":
			return not blast_armed
		"dividido":
			return not split_armed
		"puas":
			# La Matona no puede ser golpeada por la Matona
			return not puas_active and not is_matona
		"trueque":
			return not trueque_armed
		"barricada", "terremoto", "portalito", "traicionero", "pinball", "hidra", "bomba", "cambiazo", "pintura", "abduccion", "relevo", "dados", "petardo", "hoyo_portatil", "humo", "chiras_pelas", "francotirador", "botellazo", \
				"chanfle", "mira_chueca", "hoyo_timido", "pegamento":
			return true
	return false


func set_ghost(on: bool) -> void:
	ghost_active = on
	if collision_mask != 0 and not _bypassing_outer_walls:
		collision_mask = get_ground_collision_mask()
	if sphere_mesh:
		sphere_mesh.transparency = 0.5 if on else 0.0
	_refresh_tazo_ring()


## Freno de Mano: se clava en seco. Devuelve true si se usó.
func use_hand_brake() -> bool:
	if not brake_armed or is_eliminated:
		return false
	brake_armed = false
	linear_velocity = Vector3.ZERO
	prev_velocity = Vector3.ZERO
	_refresh_tazo_ring()
	play_elastic_squash(1.0)
	return true


func _refresh_tazo_ring() -> void:
	if not _tazo_ring:
		return
	var id := ""
	if puas_active:
		id = "puas"
	elif trueque_armed:
		id = "trueque"
	elif blast_armed:
		id = "onda"
	elif split_armed:
		id = "dividido"
	elif ghost_active:
		id = "fantasma"
	elif magnet_active:
		id = "iman"
	elif brake_armed:
		id = "freno"
	_tazo_ring.visible = id != "" and not is_eliminated
	if id != "":
		_tazo_ring_mat.albedo_color = TazoDB.get_color(id)


func get_effective_radius() -> float:
	return MARBLE_RADIUS * _size_mult


func is_perched_outside() -> bool:
	return _perched_outside


func _update_mass_and_radius() -> void:
	var target_mass := 5.2 if bombocha_turns_left > 0 else (MATONA_MASS if is_matona else BASE_MASS)
	set_deferred("mass", target_mass)
	if collision_shape and collision_shape.shape is SphereShape3D:
		(collision_shape.shape as SphereShape3D).set_deferred("radius", get_effective_radius())


func grant_bombocha() -> void:
	bombocha_turns_left = 1
	_size_mult = 1.40
	_update_mass_and_radius()
	if is_inside_tree():
		_update_visual_state(true)


func grant_lightning() -> void:
	has_lightning = true
	lightning_turns_left = 1   # un solo tiro (antes 2: un Rayo le quitaba 2 turnos al rival)
	if is_inside_tree():
		_update_visual_state(false)


func apply_stun(turns: int = 1) -> void:
	stun_turns = maxi(stun_turns, turns)
	if is_inside_tree():
		_update_visual_state(false)


func consume_stun_turn() -> void:
	stun_turns = maxi(0, stun_turns - 1)
	if is_inside_tree():
		_update_visual_state(false)


func on_owner_turn_finished() -> void:
	var size_changed := false
	if bombocha_turns_left > 0:
		bombocha_turns_left -= 1
		if bombocha_turns_left <= 0:
			_size_mult = 1.0
			size_changed = true
			_update_mass_and_radius()
	if has_lightning and lightning_turns_left > 0:
		lightning_turns_left -= 1
		if lightning_turns_left <= 0:
			has_lightning = false
	# Freno e Imán duran un tiro. Fantasma lo apaga Main (necesita sacar la canica de obstáculos antes).
	brake_armed = false
	magnet_active = false
	blast_armed = false
	split_armed = false
	trueque_armed = false
	_refresh_tazo_ring()
	if is_inside_tree():
		_update_visual_state(size_changed)


## Pure white emissive hit-flash measured in REAL time (unaffected by hitstop time_scale).
func hit_flash_white(duration_sec: float = 0.06) -> void:
	if not sphere_mesh:
		return
	if _white_flash_mat == null:
		_white_flash_mat = StandardMaterial3D.new()
		_white_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_white_flash_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		_white_flash_mat.emission_enabled = true
		_white_flash_mat.emission = Color(1.0, 1.0, 1.0)
		_white_flash_mat.emission_energy_multiplier = 1.6
	sphere_mesh.material_overlay = _white_flash_mat
	_white_flash_end_usec = Time.get_ticks_usec() + int(duration_sec * 1000000.0)


## Cartoon squash (1.2, 0.85, 1.2) that springs back with an elastic tween.
func play_elastic_squash(amount: float = 1.0) -> void:
	if not deform_pivot or is_eliminated:
		return
	var a := clampf(amount, 0.0, 1.0)
	if _squash_tween and _squash_tween.is_valid():
		_squash_tween.kill()
	deform_pivot.scale = Vector3(1.0 + 0.2 * a, 1.0 - 0.15 * a, 1.0 + 0.2 * a)
	_squash_tween = create_tween()
	_squash_tween.tween_property(deform_pivot, "scale", Vector3.ONE, 0.42).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func boost_trail(duration: float = 0.45) -> void:
	if ribbon:
		ribbon.boost(duration)


func setup(p_id: int, p_name: String, p_primary: Color, p_secondary: Color = Color(1.0, 0.85, 0.55), p_style: String = "trebol") -> void:
	player_id = p_id
	player_name = p_name
	marble_color = p_primary
	secondary_color = p_secondary
	style_id = p_style
	has_shield = true
	_damage_immunity_timer = 0.0
	if is_inside_tree():
		_apply_player_appearance()
		_update_visual_state(false)


func apply_style(p_style: String, p_primary: Color, p_secondary: Color) -> void:
	style_id = p_style
	marble_color = p_primary
	secondary_color = p_secondary
	if is_inside_tree():
		_apply_player_appearance()


func configure_arena_bounds(
	half_w: float,
	half_l: float,
	p_pit_radius: float,
	p_pit_depth: float,
	p_pit_center: Vector2 = Vector2.ZERO,
	p_mud_center: Vector2 = Vector2(999.0, 999.0),
	p_mud_radius: float = 1.85
) -> void:
	_arena_half_w = half_w
	_arena_half_l = half_l
	pit_radius = p_pit_radius
	pit_depth = p_pit_depth
	pit_center = p_pit_center
	mud_center = p_mud_center
	mud_radius = p_mud_radius


func can_take_matona_hit() -> bool:
	return not is_eliminated and _damage_immunity_timer <= 0.0


func break_shield() -> void:
	has_shield = false
	_damage_immunity_timer = 0.36
	_flash_time = 1.0
	if _surface_mat:
		_surface_mat.set_shader_parameter("flash_amount", 1.0)


func place_for_opening_throw(outside_xz: Vector2, perch_height: float = 1.65) -> void:
	global_position = Vector3(outside_xz.x, MARBLE_RADIUS + perch_height, outside_xz.y)
	_hop_y = perch_height
	_vel_y = 0.0
	linear_velocity = Vector3.ZERO
	prev_velocity = Vector3.ZERO
	_perched_outside = true
	_bypassing_outer_walls = true
	collision_layer = 0
	collision_mask = 0
	visible = true


func launch_opening_throw(horiz_vel: Vector3, up_vel: float = 2.8) -> void:
	_perched_outside = false
	_bypassing_outer_walls = true
	collision_layer = 2
	collision_mask = 2
	linear_velocity = horiz_vel
	prev_velocity = horiz_vel
	_vel_y = up_vel
	clear_aim_charge()


func is_airborne() -> bool:
	return _perched_outside or _hop_y > 0.04 or absf(_vel_y) > 0.25


func add_vertical_hop(vy: float) -> void:
	_vel_y = maxf(_vel_y, vy)


func _align_deform_pivot(flat_dir: Vector3) -> void:
	if not deform_pivot or flat_dir.length_squared() < 0.0001:
		return
	# al voltear el pivote, la canica de adentro se contra-gira para no "brincar" de orientación
	var old_y := deform_pivot.rotation.y
	deform_pivot.rotation = Vector3(0.0, atan2(-flat_dir.x, -flat_dir.z), 0.0)
	if sphere_mesh:
		sphere_mesh.basis = Basis(Vector3.UP, old_y - deform_pivot.rotation.y) * sphere_mesh.basis


func set_aim_charge(world_dir: Vector3, strength: float) -> void:
	_charge_strength = clampf(strength, 0.0, 1.0)
	if deform_pivot and world_dir.length_squared() > 0.001:
		var flat_dir := Vector3(world_dir.x, 0.0, world_dir.z).normalized()
		_align_deform_pivot(flat_dir)
		var compress := 1.0 - 0.18 * _charge_strength
		var widen := 1.0 + 0.11 * _charge_strength
		deform_pivot.scale = Vector3(widen, widen, compress)


func clear_aim_charge() -> void:
	_charge_strength = 0.0
	if visual and not is_eliminated:
		visual.position = Vector3.ZERO


func _setup_fire_shader() -> void:
	if matona_fire and _fire_mat == null:
		_fire_mat = ShaderMaterial.new()
		_fire_mat.shader = FIRE_SHADER
		matona_fire.material_override = _fire_mat


func _apply_player_appearance() -> void:
	if not sphere_mesh:
		return

	if _outline_mat == null:
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = OUTLINE_SHADER
		_outline_mat.set_shader_parameter("outline_width", 0.052)

	var dark_tint := marble_color.darkened(0.84)
	dark_tint.a = 1.0
	_outline_mat.set_shader_parameter("outline_color", dark_tint)

	if _surface_mat == null:
		_surface_mat = ShaderMaterial.new()
		_surface_mat.next_pass = _outline_mat

	var target_shader: Shader = RUBY_SHADER if style_id == "rubi" else STYLES_SHADER
	# Skins planas en todo el juego (GameConfig.marble_look >= 0): la skin sale del estilo
	var eff_look := flat_look
	if eff_look < 0 and GameConfig.marble_look >= 0:
		eff_look = GameConfig.style_look(style_id)
	if eff_look >= 0:
		target_shader = FLAT_SHADER
	if _surface_mat.shader != target_shader:
		_surface_mat.shader = target_shader

	if eff_look >= 0:
		_surface_mat.set_shader_parameter("look", eff_look)
		_surface_mat.set_shader_parameter("eyes_3d", GameConfig.style_deco(style_id) == "ojotes")
		_surface_mat.set_shader_parameter("primary_color", marble_color)
		_surface_mat.set_shader_parameter("secondary_color", secondary_color)
		_outline_mat.set_shader_parameter("outline_width", 0.035)
		_outline_mat.set_shader_parameter("outline_color", Color(0.05, 0.04, 0.10))
	elif style_id == "rubi":
		_surface_mat.set_shader_parameter("primary_color", marble_color)
		_surface_mat.set_shader_parameter("secondary_color", secondary_color)
		_surface_mat.set_shader_parameter("facet_density", 3.8)
		_surface_mat.set_shader_parameter("halftone_scale", 95.0)
	else:
		var mode: int = int(STYLE_MODE_MAP.get(style_id, 0))
		_surface_mat.set_shader_parameter("style_mode", mode)
		_surface_mat.set_shader_parameter("primary_color", marble_color)
		_surface_mat.set_shader_parameter("secondary_color", secondary_color)

	_update_matona_shader_glow()
	sphere_mesh.material_override = _surface_mat
	_apply_deco()
	if ribbon and eff_look < 0:
		ribbon.trail_color = marble_color.lerp(Color.WHITE, 0.18)


var _deco: Node3D = null
var _deco_key := ""


## Espinas / púas / cuernos de las skins con relieve: cuelgan de la esfera (ruedan con ella) y no
## tienen colisión, así que no cambian cómo choca la canica.
func _apply_deco() -> void:
	var kind := GameConfig.style_deco(style_id)
	var key := "%s:%s:%s" % [kind, marble_color.to_html(), secondary_color.to_html()]
	if key == _deco_key:
		return
	_deco_key = key
	if _deco and is_instance_valid(_deco):
		_deco.queue_free()
	_deco = null
	if kind != "":
		_deco = MarbleDeco.build(kind, MARBLE_RADIUS, marble_color, secondary_color)
		sphere_mesh.add_child(_deco)


## Cambia a acabado plano (o de vuelta con -1) y vuelve a pintar.
func set_flat_look(look: int) -> void:
	flat_look = look
	_apply_player_appearance()


func _update_matona_shader_glow() -> void:
	if _surface_mat:
		var glow := Color(1.0, 0.42, 0.06, 0.85) if is_matona else Color(1.0, 0.42, 0.06, 0.0)
		_surface_mat.set_shader_parameter("matona_glow", glow)


func _update_visual_state(crowned_matona: bool) -> void:
	if shield_ring:
		shield_ring.visible = has_shield and (not is_menu_preview)
	if matona_ring:
		matona_ring.visible = is_matona
	if matona_fire:
		matona_fire.visible = is_matona or _burn_t > 0.0
	if matona_light:
		matona_light.visible = is_matona
	if active_ring:
		active_ring.visible = is_active_turn
	if _lightning_ring:
		_lightning_ring.visible = has_lightning and (not is_menu_preview)
	if _stun_stars_pivot:
		_stun_stars_pivot.visible = stun_turns > 0 and (not is_menu_preview)

	_update_matona_shader_glow()

	var base_scale := Vector3.ONE * (_size_mult * (1.10 if is_matona else 1.0))
	if _scale_tween and _scale_tween.is_valid():
		_scale_tween.kill()
	if crowned_matona and visual and not is_eliminated:
		_scale_tween = create_tween()
		visual.scale = base_scale * 1.28
		_scale_tween.tween_property(visual, "scale", base_scale, 0.28).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	elif visual and not is_eliminated:
		visual.scale = base_scale


func _physics_process(delta: float) -> void:
	if is_eliminated or is_menu_preview or net_mirror:
		return

	if _damage_immunity_timer > 0.0:
		_damage_immunity_timer = maxf(0.0, _damage_immunity_timer - delta)

	if _perched_outside:
		linear_velocity = Vector3.ZERO
		prev_velocity = Vector3.ZERO
		return

	var xz := Vector2(global_position.x, global_position.z)

	var eff_r := get_effective_radius()
	if _bypassing_outer_walls:
		if absf(xz.x) < (_arena_half_w - eff_r * 1.15) and absf(xz.y) < (_arena_half_l - eff_r * 1.15):
			_bypassing_outer_walls = false
			collision_layer = LAYER_MAIN
			collision_mask = get_ground_collision_mask()

	var ground_y := 0.0
	if not _bypassing_outer_walls:
		ground_y = Arena.sample_ground_height(xz, pit_radius, pit_depth, pit_center)

	if _hop_y > 0.0 or _vel_y != 0.0:
		_vel_y -= AIR_GRAVITY * delta
		_hop_y += _vel_y * delta
		if _hop_y <= 0.0:
			var impact_vy := absf(_vel_y)
			_hop_y = 0.0
			if _bypassing_outer_walls:
				_bypassing_outer_walls = false
				collision_layer = LAYER_MAIN
				collision_mask = get_ground_collision_mask()
			if impact_vy > 2.4:
				_vel_y = impact_vy * 0.36
				play_impact_squash(Vector3(0.0, 0.0, 1.0), clampf(impact_vy / 14.0, 0.2, 0.85))
				marble_landed.emit(self, Vector3(xz.x, ground_y, xz.y), impact_vy)
			else:
				_vel_y = 0.0

	global_position.y = ground_y + eff_r + _hop_y

	if _hop_y <= 0.02:
		var rel_pit := xz - pit_center
		var r := rel_pit.length()
		var inside_pit := r < pit_radius

		if is_matona and not has_left_pit_since_matona and r > pit_radius * 1.18:
			has_left_pit_since_matona = true

		if inside_pit and r > 0.001:
			var r_dir := rel_pit / r
			var slope_pull := pit_slope_gravity * sin(PI * (r / pit_radius))
			linear_velocity += Vector3(-r_dir.x, 0.0, -r_dir.y) * (slope_pull * delta)

			if r < pit_radius * 0.65:
				linear_velocity = linear_velocity.move_toward(Vector3.ZERO, 3.2 * delta)

		if _was_inside_pit and not inside_pit and r > 0.001:
			var radial_out_speed := Vector2(linear_velocity.x, linear_velocity.z).dot(rel_pit.normalized())
			if radial_out_speed > 5.0:
				_vel_y = clampf(radial_out_speed * 0.22, 1.3, 3.1)

		_was_inside_pit = inside_pit

		# Imán de Pozo: tirón hacia el hoyo cuando pasas cerca (no si eres Matona)
		if magnet_active and not is_matona and r > pit_radius * 0.5 and r < MAGNET_RADIUS:
			var to_pit := -rel_pit / r
			var pull := MAGNET_PULL * (1.0 - r / MAGNET_RADIUS) + 3.0
			linear_velocity += Vector3(to_pit.x, 0.0, to_pit.y) * (pull * delta)

		# Extra heavy braking when rolling through the Mud patch!
		var decel := ROLLING_DECEL
		if xz.distance_to(mud_center) < mud_radius and not mud_off:
			decel += MUD_EXTRA_DECEL

		var speed := linear_velocity.length()
		if speed > 0.001:
			linear_velocity = linear_velocity.move_toward(Vector3.ZERO, decel * delta)

	prev_velocity = linear_velocity


## En llamas (hornilla de La Estufa): fuego encima unos segundos, inclinado según la velocidad.
var _burn_t := 0.0


func set_burning(sec: float) -> void:
	_burn_t = maxf(_burn_t, sec)
	if matona_fire:
		matona_fire.visible = true
	if ribbon:
		ribbon.trail_color = Color(1.0, 0.5, 0.12, 0.95)


func is_burning() -> bool:
	return _burn_t > 0.0


func _tick_burn(delta: float) -> void:
	if _burn_t <= 0.0:
		return
	_burn_t -= delta
	if _fire_mat:
		var target_lean := Vector2(-vis_vel().x, vis_vel().z) * 0.055
		_current_lean = _current_lean.lerp(target_lean.limit_length(0.95), clampf(delta * 10.0, 0.0, 1.0))
		_fire_mat.set_shader_parameter("flame_lean", _current_lean)
	if _burn_t <= 0.0:
		_burn_t = 0.0
		if matona_fire:
			matona_fire.visible = is_matona
		if ribbon:
			ribbon.trail_color = Color(1, 1, 1, 0.85)


func _process(delta: float) -> void:
	_tick_burn(delta)
	if _white_flash_end_usec > 0 and Time.get_ticks_usec() >= _white_flash_end_usec:
		_white_flash_end_usec = 0
		if sphere_mesh:
			sphere_mesh.material_overlay = null

	if _ko_flying:
		_ko_flight_time += delta
		# During the 0.48s 0.05x freeze (_ko_flight_time < 0.022 game-sec) it trembles furiously in place;
		# once normal speed returns, it rockets up and out off-screen before exploding!
		if _ko_flight_time < 0.022:
			if visual:
				var seed_f := Time.get_ticks_msec() * 0.12
				visual.position = Vector3(sin(seed_f * 2.1) * 0.22, cos(seed_f * 1.7) * 0.14, cos(seed_f * 2.5) * 0.22)
		else:
			if visual:
				visual.position = Vector3.ZERO
			global_position += _ko_vel * delta
			if sphere_mesh:
				sphere_mesh.rotate_x(delta * 26.0)
				sphere_mesh.rotate_z(delta * 19.0)
			if _ko_flight_time >= 0.36:
				_ko_flying = false
				visible = false
				var cb := _ko_explode_cb
				_ko_explode_cb = Callable()
				if cb.is_valid():
					cb.call(global_position, marble_color)
				queue_free()
		return

	if is_eliminated:
		return

	var vv := vis_vel()
	var speed := vv.length()
	if not is_menu_preview and speed > 0.02 and sphere_mesh:
		var roll_axis := Vector3.UP.cross(vv.normalized())
		if roll_axis.length_squared() > 0.0001:
			# el eje está en coordenadas del mundo, pero rotate() gira en el espacio del padre
			# (DeformPivot, que se voltea hacia los choques): hay que pasarlo a su espacio o
			# la canica rueda de lado / al revés después de un golpe
			var pb := sphere_mesh.get_parent_node_3d().global_basis.orthonormalized()
			var la := (pb.inverse() * roll_axis).normalized()
			sphere_mesh.rotate(la, (speed * delta) / get_effective_radius())

	if _lightning_ring and _lightning_ring.visible:
		_lightning_ring.rotate_y(delta * 5.2)
	if _stun_stars_pivot and _stun_stars_pivot.visible:
		_stun_stars_pivot.rotate_y(delta * 4.5)

	var squash_running := _squash_tween != null and _squash_tween.is_valid() and _squash_tween.is_running()
	if _charge_strength > 0.01:
		_charge_seed += delta * 65.0
		if _charge_strength > 0.12 and visual:
			# Tension tremble grows the harder you pull
			var jitter_amp := (_charge_strength - 0.12) * 0.07
			visual.position = windup_offset + Vector3(sin(_charge_seed * 1.7) * jitter_amp, 0.0, cos(_charge_seed * 2.3) * jitter_amp)
	else:
		if deform_pivot and not squash_running:
			deform_pivot.scale = deform_pivot.scale.lerp(Vector3.ONE, clampf(delta * 18.0, 0.0, 1.0))
		if visual:
			visual.position = visual.position.lerp(Vector3.ZERO, clampf(delta * 20.0, 0.0, 1.0))

	if _flash_time > 0.0 and _surface_mat:
		_flash_time = maxf(0.0, _flash_time - delta * 9.0)
		_surface_mat.set_shader_parameter("flash_amount", _flash_time)

	if is_active_turn or is_matona:
		_pulse_time += delta * 5.5
		if is_active_turn and active_ring:
			var s := 1.0 + 0.14 * sin(_pulse_time)
			active_ring.scale = Vector3(s, 1.0, s)
		if is_matona:
			if matona_ring:
				matona_ring.rotate_y(delta * 2.5)
			if matona_light:
				matona_light.light_energy = 0.85 + 0.22 * sin(_pulse_time * 1.7)
			if _fire_mat:
				var target_lean := Vector2(-vis_vel().x, vis_vel().z) * 0.055
				target_lean = target_lean.limit_length(0.95)
				_current_lean = _current_lean.lerp(target_lean, clampf(delta * 10.0, 0.0, 1.0))
				_fire_mat.set_shader_parameter("flame_lean", _current_lean)


func play_launch_squash(dir: Vector3, strength: float) -> void:
	_charge_strength = 0.0
	if visual and not is_eliminated:
		visual.position = Vector3.ZERO
	if not deform_pivot or dir.length_squared() < 0.001:
		return
	var flat_dir := Vector3(dir.x, 0.0, dir.z).normalized()
	_align_deform_pivot(flat_dir)
	var stretch := 1.0 + 0.34 * clampf(strength, 0.0, 1.0)
	var squash := 1.0 / sqrt(stretch)
	deform_pivot.scale = Vector3(squash, squash, stretch)


func play_impact_squash(normal: Vector3, intensity: float) -> void:
	if is_eliminated:
		return
	if deform_pivot and normal.length_squared() > 0.001:
		var flat_n := Vector3(normal.x, 0.0, normal.z).normalized()
		if flat_n.length_squared() > 0.001:
			_align_deform_pivot(flat_n)
			var sq := clampf(intensity, 0.0, 1.0)
			deform_pivot.scale = Vector3(1.0 + 0.34 * sq, 1.0 + 0.20 * sq, 1.0 - 0.36 * sq)
	_flash_time = clampf(intensity, 0.30, 1.0)
	if _surface_mat:
		_surface_mat.set_shader_parameter("flash_amount", _flash_time)


func _on_body_entered(body: Node) -> void:
	if is_eliminated or is_menu_preview or not is_inside_tree() or not is_instance_valid(body) or not body.is_inside_tree():
		return
	marble_collided.emit(self, body)

	var other_vel := Vector3.ZERO
	var contact_pos := global_position
	var normal := Vector3.FORWARD

	if body is Marble:
		var other_m := body as Marble
		if other_m.is_eliminated:
			return
		other_vel = other_m.prev_velocity
		contact_pos = (global_position + other_m.global_position) * 0.5
		var diff := global_position - other_m.global_position
		normal = diff.normalized() if diff.length_squared() > 0.0001 else Vector3.FORWARD
	elif body is Node3D and body.has_meta("obstacle_type"):
		var obs_pos := (body as Node3D).global_position
		var diff_obs := Vector3(global_position.x - obs_pos.x, 0.0, global_position.z - obs_pos.z)
		normal = diff_obs.normalized() if diff_obs.length_squared() > 0.0001 else Vector3.FORWARD
		contact_pos = global_position - normal * MARBLE_RADIUS
	else:
		normal = -prev_velocity.normalized() if prev_velocity.length_squared() > 0.01 else Vector3.FORWARD
		contact_pos = global_position - normal * MARBLE_RADIUS

	var rel_speed := (prev_velocity - other_vel).length()
	var intensity := clampf(rel_speed / 22.0, 0.0, 1.0)
	if rel_speed > 1.2:
		play_impact_squash(normal, intensity)
		marble_impact.emit(self, body, contact_pos, rel_speed)


## Smash Bros KO blast: freezes cleanly during 0.05x slow-mo, then rockets up & off-screen and explodes.
func launch_smash_ko(fly_horiz_dir: Vector3, on_sky_explode: Callable = Callable()) -> void:
	if is_eliminated:
		return
	is_eliminated = true
	is_active_turn = false
	if ribbon:
		ribbon.clear_trail()
		ribbon.target = null
	if _squash_tween and _squash_tween.is_valid():
		_squash_tween.kill()
	if _scale_tween and _scale_tween.is_valid():
		_scale_tween.kill()
	if _elim_tween and _elim_tween.is_valid():
		_elim_tween.kill()

	linear_velocity = Vector3.ZERO
	set_physics_process(false)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	set_deferred("freeze", true)
	collision_shape.set_deferred("disabled", true)

	if shield_ring:
		shield_ring.visible = false
	if active_ring:
		active_ring.visible = false
	if matona_ring:
		matona_ring.visible = false
	if matona_fire:
		matona_fire.visible = false
	if matona_light:
		matona_light.visible = false
	if _lightning_ring:
		_lightning_ring.visible = false
	if _stun_stars_pivot:
		_stun_stars_pivot.visible = false
	if _tazo_ring:
		_tazo_ring.visible = false
	if _shadow_disc:
		_shadow_disc.visible = false

	hit_flash_white(0.14)
	var flat_dir := Vector3(fly_horiz_dir.x, 0.0, fly_horiz_dir.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3(0.4, 0.0, -1.0)
	_ko_vel = flat_dir.normalized() * 34.0 + Vector3(0.0, 26.0, 0.0)
	_ko_flight_time = 0.0
	_ko_explode_cb = on_sky_explode
	_ko_flying = true


func eliminate(drowned_in_pit: bool = false) -> void:
	if is_eliminated:
		return
	is_eliminated = true
	is_active_turn = false
	if ribbon:
		ribbon.clear_trail()
		ribbon.target = null
	if _squash_tween and _squash_tween.is_valid():
		_squash_tween.kill()
	linear_velocity = Vector3.ZERO
	if _shadow_disc:
		_shadow_disc.visible = false
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	set_deferred("freeze", true)
	collision_shape.set_deferred("disabled", true)

	if _scale_tween and _scale_tween.is_valid():
		_scale_tween.kill()
	if _elim_tween and _elim_tween.is_valid():
		_elim_tween.kill()

	var min_safe_scale := Vector3.ONE * 0.04
	_elim_tween = create_tween()
	_elim_tween.set_parallel(true)
	if drowned_in_pit:
		_elim_tween.tween_property(visual, "position:y", -0.85, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		_elim_tween.tween_property(visual, "scale", min_safe_scale, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		_elim_tween.tween_property(visual, "position:y", 1.7, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_elim_tween.tween_property(visual, "scale", min_safe_scale, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_elim_tween.chain().tween_callback(func() -> void:
		visible = false
		queue_free()
	)
