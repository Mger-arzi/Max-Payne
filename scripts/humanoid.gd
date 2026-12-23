extends Node3D
## Временная фигура из блоков с процедурной анимацией (заменим моделью на этапе 3).
## Вперёд — это -Z. Начало координат в ступнях.

const HIP := 0.9
const ARM := 0.58

var body := Node3D.new()
var arm_r := Node3D.new()
var arm_l := Node3D.new()
var leg_r := Node3D.new()
var leg_l := Node3D.new()
var muzzle := Marker3D.new()
var render_layers := 1
var airborne := false
var blocked := false     # ствол упёрся в стену, оружие поднято вверх
var _tuck := 0.0
var _phase := 0.0
var _kick := 0.0


func build(coat: Color, shirt: Color, long_coat: bool) -> void:
	add_child(body)
	body.position.y = HIP
	var skin := Color(0.78, 0.6, 0.48)
	var dark := Color(0.09, 0.09, 0.11)
	_box(body, Vector3(0.46, 0.6, 0.26), Vector3(0, 0.3, 0), coat)
	_box(body, Vector3(0.14, 0.42, 0.02), Vector3(0, 0.36, -0.135), shirt)
	_box(body, Vector3(0.05, 0.36, 0.02), Vector3(0, 0.35, -0.15), Color(0.35, 0.05, 0.06))
	_box(body, Vector3(0.23, 0.26, 0.24), Vector3(0, 0.76, 0), skin)
	_box(body, Vector3(0.25, 0.1, 0.26), Vector3(0, 0.9, 0.01), Color(0.12, 0.08, 0.06))
	_box(body, Vector3(0.25, 0.2, 0.06), Vector3(0, 0.79, 0.115), Color(0.12, 0.08, 0.06))
	if long_coat:
		_box(body, Vector3(0.5, 0.5, 0.06), Vector3(0, -0.22, 0.14), coat)
		_box(body, Vector3(0.06, 0.5, 0.26), Vector3(0.25, -0.22, 0.02), coat)
		_box(body, Vector3(0.06, 0.5, 0.26), Vector3(-0.25, -0.22, 0.02), coat)
	for pair in [[arm_r, 1.0], [arm_l, -1.0]]:
		var arm: Node3D = pair[0]
		var side: float = pair[1]
		body.add_child(arm)
		arm.position = Vector3(0.29 * side, 0.52, 0)
		_box(arm, Vector3(0.13, 0.5, 0.14), Vector3(0, -0.22, 0), coat)
		_box(arm, Vector3(0.1, 0.12, 0.1), Vector3(0, -0.53, 0), skin)
	for pair in [[leg_r, 1.0], [leg_l, -1.0]]:
		var leg: Node3D = pair[0]
		var side: float = pair[1]
		body.add_child(leg)
		leg.position = Vector3(0.12 * side, 0, 0)
		_box(leg, Vector3(0.17, 0.82, 0.19), Vector3(0, -0.41, 0), dark)
		_box(leg, Vector3(0.16, 0.09, 0.3), Vector3(0, -0.85, -0.05), Color(0.04, 0.03, 0.03))
	var metal := Color(0.16, 0.16, 0.18)
	_box(arm_r, Vector3(0.045, 0.24, 0.06), Vector3(0, -0.68, -0.03), metal)
	_box(arm_r, Vector3(0.04, 0.06, 0.13), Vector3(0, -0.6, 0.04), metal)
	arm_r.add_child(muzzle)
	muzzle.position = Vector3(0, -0.84, -0.03)


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.75
	mesh.material = m
	mi.mesh = mesh
	mi.position = pos
	mi.layers = render_layers
	parent.add_child(mi)


func kick() -> void:
	_kick = 0.22


## aim — направление взгляда в мире; lie_dir — куда падаем головой (Vector3.ZERO, если стоим).
func animate(delta: float, vel: Vector3, aim: Vector3, aiming: bool, lie_dir := Vector3.ZERO) -> void:
	var flat := Vector3(aim.x, 0, aim.z).normalized()
	var lying := lie_dir != Vector3.ZERO
	var target := Basis.looking_at(flat)
	if lying:
		# Прыжок вперёд — грудью вниз, назад — на спину, вбок — боком к цели.
		var along := flat.dot(lie_dir)
		var chest := ((flat - lie_dir * along) * (1.0 - absf(along)) + Vector3.DOWN * along).normalized()
		target = Basis(lie_dir.cross(-chest), lie_dir, -chest)
	body.basis = body.basis.orthonormalized().slerp(target, 1.0 - exp(-delta * 14.0)).orthonormalized()

	var ground := Vector3(vel.x, 0, vel.z)
	var speed := ground.length()
	_phase += speed * delta * 2.1
	var local := body.basis.inverse() * ground / 5.5
	var swing := sin(_phase) * 0.8
	var blend := 1.0 - exp(-delta * 16.0)
	var hip := 0.32 if lying else HIP + absf(cos(_phase)) * 0.05 * minf(speed / 5.0, 1.0)
	body.position.y = lerpf(body.position.y, hip, blend)
	var pose := Vector3(-local.z * swing, 0, local.x * swing * 0.7)
	var pose_l := -pose
	if lying:
		pose = Vector3(-0.12, 0, 0)
		pose_l = Vector3(0.12, 0, 0)
	elif airborne:
		pose = Vector3(0.75, 0, 0)
		pose_l = Vector3(-0.35, 0, 0)
	leg_r.rotation = leg_r.rotation.lerp(pose, blend)
	leg_l.rotation = leg_l.rotation.lerp(pose_l, blend)

	_kick = move_toward(_kick, 0.0, delta * 1.6)
	if aiming:
		var shoulder := arm_r.global_position
		var q := PhysicsRayQueryParameters3D.create(shoulder, shoulder + aim * 1.0, 1)
		blocked = not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
		_tuck = move_toward(_tuck, 1.0 if blocked else 0.0, delta * 8.0)
		var world_dir := (aim * (1.0 - _tuck) + (Vector3.UP + flat * 0.12) * _tuck).normalized()
		var dir := (body.basis.inverse() * world_dir).normalized()
		dir = (dir + Vector3.UP * _kick).normalized()
		_point(arm_r, dir)
		_point(arm_l, (arm_r.position + dir * ARM - arm_l.position).normalized())
	else:
		arm_r.rotation = arm_r.rotation.lerp(-pose * 0.6 + Vector3(0.15, 0, 0.08), blend)
		arm_l.rotation = arm_l.rotation.lerp(pose * 0.6 + Vector3(0.15, 0, -0.08), blend)


func _point(arm: Node3D, dir: Vector3) -> void:
	if dir.dot(Vector3.DOWN) > -0.999:
		arm.basis = Basis(Quaternion(Vector3.DOWN, dir))


func go_limp() -> void:
	for limb: Node3D in [arm_r, arm_l, leg_r, leg_l]:
		var t := create_tween()
		t.tween_property(limb, "rotation", Vector3(randf_range(-0.7, 0.9), 0, randf_range(-0.7, 0.7)), 0.35)
