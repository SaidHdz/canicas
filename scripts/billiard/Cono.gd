class_name Cono
extends Node3D
## Cono de la vergüenza: el que perdió lo trae puesto en su tiradora durante la revancha; si gana se le
## cae. Sigue a la canica sin girar con ella (la canica rueda, el cono no) y se ladea tantito al moverse.

const ORANGE := Color(1.0, 0.45, 0.10)
const WHITE := Color(0.96, 0.94, 0.90)
const INK := Color(0.07, 0.06, 0.11)
const TOON := preload("res://assets/shaders/toon_object.gdshader")
const OUTLINE := preload("res://assets/shaders/toon_outline.gdshader")
const BOX_OUTLINE := preload("res://assets/shaders/box_outline.gdshader")

var target: Marble = null
var _lean := Vector3.ZERO
var _gone := false
var _pivot: Node3D


static func put_on(m: Marble) -> Cono:
	var c := Cono.new()
	c.target = m
	m.get_parent().add_child(c)
	c.global_position = m.global_position
	return c


func _ready() -> void:
	top_level = true
	_pivot = Node3D.new()
	add_child(_pivot)
	var r := 0.58   # radio de la canica (BilliardMatch.R)
	# base cuadrada negra
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(r * 1.5, r * 0.16, r * 1.5)
	base.mesh = bm
	base.material_override = _mat(Color(0.16, 0.13, 0.18), "box")
	base.position.y = r * 0.07
	_pivot.add_child(base)
	# cono naranja con franja blanca
	var h := r * 2.5
	var parts := [[0.0, 0.42, ORANGE], [0.42, 0.62, WHITE], [0.62, 1.0, ORANGE]]
	for pt in parts:
		var a: float = pt[0]
		var b: float = pt[1]
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.bottom_radius = lerpf(r * 0.66, r * 0.1, a)
		cm.top_radius = lerpf(r * 0.66, r * 0.1, b)
		cm.height = h * (b - a)
		cm.radial_segments = 20
		cm.rings = 1
		cm.cap_top = b >= 1.0
		cm.cap_bottom = false
		mi.mesh = cm
		mi.material_override = _mat(pt[2], "round")
		mi.position.y = r * 0.14 + h * (a + b) * 0.5
		_pivot.add_child(mi)
	scale = Vector3.ONE * 0.05
	create_tween().tween_property(self, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _mat(c: Color, outline: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("specular_size", 0.0)
	m.set_shader_parameter("rim_strength", 0.14)
	m.set_shader_parameter("ink_rim_darkness", 0.22)
	m.set_shader_parameter("use_texture", false)
	m.set_shader_parameter("shadow_tint", 0.66)
	m.set_shader_parameter("tint_color", c)
	var o := ShaderMaterial.new()
	o.shader = BOX_OUTLINE if outline == "box" else OUTLINE
	o.set_shader_parameter("outline_color", INK)
	o.set_shader_parameter("outline_width", 0.06 if outline == "box" else 0.05)
	m.next_pass = o
	return m


func _process(delta: float) -> void:
	if _gone:
		return
	if target == null or not is_instance_valid(target):
		queue_free()
		return
	var on := target.visible and target.visual != null and target.visual.visible and not target.is_eliminated
	visible = on
	if not on:
		return
	var r := 0.58
	# encima de la canica, un poco hacia arriba de la pantalla (la cámara ve casi desde arriba)
	global_position = target.global_position + Vector3(0, r * 0.7, -r * 0.35) * target.visual.scale.y
	# se ladea hacia atrás de donde va, como si le diera el aire (y siempre un poquito hacia la cámara)
	var v := target.linear_velocity
	var want := Vector3(clampf(v.z * 0.035, -0.5, 0.5), 0.0, clampf(-v.x * 0.035, -0.5, 0.5))
	_lean = _lean.lerp(want, clampf(delta * 8.0, 0.0, 1.0))
	# muy ladeado hacia arriba de la pantalla: desde arriba se ve como triángulo (cono), no como aros
	_pivot.rotation = Vector3(-1.0 + _lean.x, 0.0, _lean.z)


## Se le cae el cono (ganó la revancha): sale volando dando vueltas y desaparece.
func knock_off() -> void:
	if _gone:
		return
	_gone = true
	var start := global_position
	var side := Vector3(randf_range(-1.0, 1.0), 0, randf_range(-0.4, 0.6)).normalized() * 3.2
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(k: float) -> void:
		global_position = start + side * k + Vector3(0, sin(k * PI) * 3.0, 0), 0.0, 1.0, 0.7)
	tw.tween_property(_pivot, "rotation:z", 9.0, 0.7)
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.25).set_delay(0.5)
	tw.chain().tween_callback(queue_free)
