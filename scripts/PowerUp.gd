extends Area3D
class_name PowerUp

signal picked_up(powerup: PowerUp, marble: Marble)

enum Type { FLAMA, ESCUDO, RAYO, BOMBOCHA }

const TOON_SHADER := preload("res://assets/shaders/toon_object.gdshader")
const OUTLINE_SHADER := preload("res://assets/shaders/toon_outline.gdshader")

var powerup_type: Type = Type.FLAMA
var turns_remaining: int = 4

var _consumed: bool = false
var _time: float = 0.0
var _visual: Node3D = null
var _body_pivot: Node3D = null
var _ring_mesh: MeshInstance3D = null
var _spawn_tween: Tween = null


func setup(p_type: Type, xz: Vector2, p_turns: int = 4) -> void:
	powerup_type = p_type
	turns_remaining = maxi(1, p_turns)
	position = Vector3(xz.x, 0.0, xz.y)
	if is_inside_tree():
		_rebuild_visual()


func _ready() -> void:
	collision_layer = 0
	collision_mask = 3
	monitoring = true
	monitorable = false

	var col := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.92
	col.shape = sph
	col.position.y = 0.65
	add_child(col)

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	body_entered.connect(_on_body_entered)
	_rebuild_visual()
	play_spawn_pop()


func play_spawn_pop() -> void:
	if not _visual:
		return
	if _spawn_tween and _spawn_tween.is_valid():
		_spawn_tween.kill()
	_visual.scale = Vector3.ONE * 0.05
	_spawn_tween = create_tween()
	_spawn_tween.tween_property(_visual, "scale", Vector3.ONE, 0.34).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func advance_turn() -> bool:
	turns_remaining -= 1
	return turns_remaining <= 0


func is_consumed() -> bool:
	return _consumed


func get_accent_color() -> Color:
	match powerup_type:
		Type.FLAMA:
			return Color(1.00, 0.36, 0.08)
		Type.ESCUDO:
			return Color(0.22, 0.92, 1.00)
		Type.RAYO:
			return Color(1.00, 0.92, 0.14)
		Type.BOMBOCHA:
			return Color(0.76, 0.26, 1.00)
		_:
			return Color.WHITE


func _rebuild_visual() -> void:
	if not _visual:
		return
	for ch in _visual.get_children():
		_visual.remove_child(ch)
		ch.queue_free()

	var accent := get_accent_color()

	var out_mat := ShaderMaterial.new()
	out_mat.shader = OUTLINE_SHADER
	out_mat.set_shader_parameter("outline_color", Color(0.06, 0.05, 0.10, 1.0))
	out_mat.set_shader_parameter("outline_width", 0.055)

	var mat := ShaderMaterial.new()
	mat.shader = TOON_SHADER
	mat.next_pass = out_mat
	mat.set_shader_parameter("use_texture", false)
	mat.set_shader_parameter("tint_color", accent)
	mat.set_shader_parameter("specular_size", 0.25)
	mat.set_shader_parameter("shadow_tint", 0.56)

	# Crisp colored ground ring so type is unmistakable from overhead
	_ring_mesh = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.68
	torus.outer_radius = 0.86
	torus.rings = 24
	torus.ring_segments = 8
	_ring_mesh.mesh = torus
	_ring_mesh.position.y = 0.08
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = accent
	_ring_mesh.material_override = ring_mat
	_visual.add_child(_ring_mesh)

	_body_pivot = Node3D.new()
	_body_pivot.position.y = 0.78
	_visual.add_child(_body_pivot)

	match powerup_type:
		Type.FLAMA:
			var flame_mesh := SphereMesh.new()
			flame_mesh.radius = 0.42
			flame_mesh.height = 0.88
			flame_mesh.radial_segments = 7
			flame_mesh.rings = 3
			var mi := MeshInstance3D.new()
			mi.mesh = flame_mesh
			mi.scale = Vector3(0.88, 1.35, 0.88)
			mi.material_override = mat
			_body_pivot.add_child(mi)

			var core := MeshInstance3D.new()
			var c_mesh := SphereMesh.new()
			c_mesh.radius = 0.25
			c_mesh.height = 0.54
			c_mesh.radial_segments = 6
			c_mesh.rings = 3
			core.mesh = c_mesh
			core.position.y = -0.06
			var core_mat := StandardMaterial3D.new()
			core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			core_mat.albedo_color = Color(1.0, 0.94, 0.38)
			core.material_override = core_mat
			_body_pivot.add_child(core)

		Type.ESCUDO:
			var shield_torus := TorusMesh.new()
			shield_torus.inner_radius = 0.32
			shield_torus.outer_radius = 0.52
			shield_torus.rings = 16
			shield_torus.ring_segments = 8
			var mi := MeshInstance3D.new()
			mi.mesh = shield_torus
			mi.rotation_degrees.x = 76.0
			mi.material_override = mat
			_body_pivot.add_child(mi)

			var boss := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.24
			bm.height = 0.48
			bm.radial_segments = 10
			bm.rings = 5
			boss.mesh = bm
			boss.scale = Vector3(1.0, 1.0, 0.55)
			var wmat := StandardMaterial3D.new()
			wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			wmat.albedo_color = Color(0.86, 0.98, 1.0)
			boss.material_override = wmat
			_body_pivot.add_child(boss)

		Type.RAYO:
			for part_idx in range(2):
				var bar := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(0.24, 0.56, 0.24)
				bar.mesh = box
				bar.material_override = mat
				if part_idx == 0:
					bar.position = Vector3(-0.08, 0.16, 0.0)
					bar.rotation_degrees.z = -24.0
				else:
					bar.position = Vector3(0.08, -0.16, 0.0)
					bar.rotation_degrees.z = 24.0
				_body_pivot.add_child(bar)

		Type.BOMBOCHA:
			var big := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 0.48
			sp.height = 0.96
			sp.radial_segments = 16
			sp.rings = 8
			big.mesh = sp
			big.material_override = mat
			_body_pivot.add_child(big)

			var belt := MeshInstance3D.new()
			var bt := TorusMesh.new()
			bt.inner_radius = 0.44
			bt.outer_radius = 0.54
			bt.rings = 16
			bt.ring_segments = 6
			belt.mesh = bt
			belt.rotation_degrees.x = 18.0
			var belt_mat := StandardMaterial3D.new()
			belt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			belt_mat.albedo_color = Color(1.0, 0.92, 0.36)
			belt.material_override = belt_mat
			_body_pivot.add_child(belt)


func _process(delta: float) -> void:
	if _consumed:
		return
	_time += delta
	if _body_pivot:
		_body_pivot.rotate_y(delta * 2.1)
		_body_pivot.position.y = 0.78 + sin(_time * 4.2) * 0.12
	if _ring_mesh:
		var pulse := 1.0 + 0.08 * sin(_time * 5.0)
		_ring_mesh.scale = Vector3(pulse, 1.0, pulse)
	if _visual:
		if turns_remaining <= 1:
			_visual.visible = sin(_time * 22.0) >= -0.15
		elif not _visual.visible:
			_visual.visible = true


func _on_body_entered(body: Node) -> void:
	if _consumed or not is_inside_tree():
		return
	if body is Marble:
		var m := body as Marble
		if m.is_eliminated or m.is_clone or m.is_airborne() or m.is_perched_outside():
			return
		_consumed = true
		set_deferred("monitoring", false)
		picked_up.emit(self, m)
		if _spawn_tween and _spawn_tween.is_valid():
			_spawn_tween.kill()
		if _visual:
			_spawn_tween = create_tween()
			_spawn_tween.tween_property(_visual, "scale", Vector3.ONE * 0.04, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			_spawn_tween.chain().tween_callback(queue_free)
		else:
			queue_free()
